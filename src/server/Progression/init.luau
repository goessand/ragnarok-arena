--!strict
-- Progressão: baús, fragmentos, níveis de arma, relíquias e Prata. Dono: João.
-- Único lugar que muda Prata, fragmentos, baús e níveis. Os números ficam em Config/Progression.
--
-- API pública:
--   Progression.start()
--   -- Para a Loja (rk), dentro do grant de Data.grantPurchaseOnce:
--   Progression.addSilver(profile, amount: number)
--   Progression.addChest(profile, chestId: string, count: number?)    -- guarda baús para abrir depois
--   Progression.openChest(profile, chestId: string): ChestResult?     -- abre na hora; nil se o baú não existe
--   Progression.showChestResult(player, result: ChestResult)          -- manda o resultado para a tela do dono
--   -- Para a Partida:
--   Progression.rewardMatch(player, won: boolean): { string }         -- dá os baús do fim da partida
--       -- (o retorno vem vazio se uma compra estiver gravando; os baús chegam depois, com o Result "earned")
--   Progression.modifiersFor(player, ranked: boolean, kit: { string }): Combat.Modifiers
--   -- Consultas:
--   Progression.getLevel(profile, item: string): number
--   Progression.powerOf(profile, weapon: string, ranked: boolean): number  -- 0 a MAX_POWER (já com metade na ranqueada)
--
-- Remotes: src/shared/Remotes/Progression.luau (Request, Inventory, Result).
-- Publica no Player: Silver (pelo Data).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ProgressionConfig = require(Shared.Config.Progression)
local ProgressionRemotes = require(Shared.Remotes.Progression)
local Data = require(script.Parent.Data)
local Combat = require(script.Parent.Combat)

type Profile = Data.Profile

export type ChestResult = {
	kind: "chest",
	chest: string,
	silver: number,
	fragments: { { item: string, amount: number } },
	converted: number, -- Prata vinda de fragmentos que sobraram
	unlocked: { string }, -- relíquias liberadas por este baú
}

local Progression = {}

local REQUEST_COOLDOWN = 0.2
local lastRequestAt: { [Player]: number } = {}
local random = Random.new()

---------------------------------------------------------------------------
-- Regras puras sobre o perfil (usadas pelo servidor e pela Loja)
---------------------------------------------------------------------------

function Progression.getLevel(profile: Profile, item: string): number
	return math.clamp(profile.itemLevels[item] or 1, 1, ProgressionConfig.MAX_LEVEL)
end

function Progression.addSilver(profile: Profile, amount: number)
	if amount ~= amount or math.abs(amount) == math.huge then
		return
	end
	profile.silver = math.max(0, profile.silver + math.floor(amount))
end

function Progression.addChest(profile: Profile, chestId: string, count: number?)
	if ProgressionConfig.CHESTS[chestId] == nil then
		return
	end
	local current = profile.chests[chestId] or 0
	local wanted = current + (count or 1)
	local kept = math.min(wanted, ProgressionConfig.MAX_CHESTS)
	profile.chests[chestId] = kept
	if wanted > kept then
		Progression.addSilver(profile, (wanted - kept) * ProgressionConfig.SILVER_PER_EXTRA_CHEST)
	end
end

-- Fragmentos que ainda servem para a arma chegar ao nível máximo.
local function fragmentsStillUseful(profile: Profile, item: string): number
	local needed = 0
	for level = Progression.getLevel(profile, item) + 1, ProgressionConfig.MAX_LEVEL do
		needed += ProgressionConfig.LEVEL_COST[level].fragments
	end
	return math.max(0, needed - (profile.fragments[item] or 0))
end

-- Soma fragmentos. O que sobra vira Prata; relíquia completa é liberada na hora.
-- Devolve (Prata convertida, relíquia liberada?).
local function addFragments(profile: Profile, item: string, amount: number): (number, boolean)
	local relic = ProgressionConfig.RELICS[item]
	local useful: number
	if relic ~= nil then
		useful = if profile.relics[item] == true then 0 else math.max(0, relic.fragmentsToUnlock - (profile.fragments[item] or 0))
	elseif ProgressionConfig.UPGRADES[item] ~= nil then
		useful = fragmentsStillUseful(profile, item)
	else
		return 0, false
	end
	local kept = math.min(amount, useful)
	local converted = (amount - kept) * ProgressionConfig.SILVER_PER_EXTRA_FRAGMENT
	if kept > 0 then
		profile.fragments[item] = (profile.fragments[item] or 0) + kept
	end
	Progression.addSilver(profile, converted)

	if relic ~= nil and profile.relics[item] ~= true and (profile.fragments[item] or 0) >= relic.fragmentsToUnlock then
		profile.relics[item] = true
		profile.fragments[item] = nil
		return converted, true
	end
	return converted, false
end

local function roll(chest: ProgressionConfig.Chest): ProgressionConfig.DropEntry
	local total = 0
	for _, entry in chest.drops do
		total += entry.weight
	end
	local pick = random:NextNumber() * total
	for _, entry in chest.drops do
		pick -= entry.weight
		if pick <= 0 then
			return entry
		end
	end
	return chest.drops[#chest.drops]
end

function Progression.openChest(profile: Profile, chestId: string): ChestResult?
	local chest = ProgressionConfig.CHESTS[chestId]
	if chest == nil then
		return nil
	end
	local result: ChestResult = {
		kind = "chest",
		chest = chestId,
		silver = random:NextInteger(chest.silver[1], chest.silver[2]),
		fragments = {},
		converted = 0,
		unlocked = {},
	}
	Progression.addSilver(profile, result.silver)
	for _ = 1, chest.rolls do
		local entry = roll(chest)
		table.insert(result.fragments, { item = entry.item, amount = entry.amount })
		local converted, unlocked = addFragments(profile, entry.item, entry.amount)
		result.converted += converted
		if unlocked then
			table.insert(result.unlocked, entry.item)
		end
	end
	return result
end

-- Bônus da arma (nível + relíquia equipada), com teto e metade na ranqueada.
function Progression.powerOf(profile: Profile, weapon: string, ranked: boolean): number
	local upgrade = ProgressionConfig.UPGRADES[weapon]
	if upgrade == nil then
		return 0
	end
	local power = (Progression.getLevel(profile, weapon) - 1) * upgrade.powerPerLevel
	local relicId = profile.equipped[weapon]
	local relic = if relicId ~= nil then ProgressionConfig.RELICS[relicId] else nil
	if relic ~= nil and relic.weapon == weapon and profile.relics[relicId :: string] == true then
		power += relic.power
	end
	power = math.min(power, ProgressionConfig.MAX_POWER)
	if ranked then
		power *= ProgressionConfig.RANKED_FACTOR
	end
	return power
end

---------------------------------------------------------------------------
-- Partida
---------------------------------------------------------------------------

function Progression.modifiersFor(player: Player, ranked: boolean, kit: { string }): Combat.Modifiers
	local profile = Data.get(player)
	if profile == nil then
		return {}
	end
	local has: { [string]: boolean } = { Axe = true } -- o machado está sempre na mão
	for _, item in kit do
		has[item] = true
	end

	local damage: { [string]: number } = {}
	local projectileSpeed: { [string]: number } = {}
	local mods: Combat.Modifiers = { damage = damage, projectileSpeed = projectileSpeed }
	for weapon in ProgressionConfig.UPGRADES do
		if not has[weapon] then
			continue
		end
		local power = Progression.powerOf(profile, weapon, ranked)
		if weapon == "Shield" then
			mods.blockStamina = 1 - power
		else
			damage[weapon] = 1 + power
		end
		-- A fraqueza da relíquia vale inteira, mesmo na ranqueada.
		local relicId = profile.equipped[weapon]
		local relic = if relicId ~= nil then ProgressionConfig.RELICS[relicId] else nil
		if relic ~= nil and relic.weapon == weapon and profile.relics[relicId :: string] == true then
			local weakness = relic.weakness
			if weakness.projectileSpeed ~= nil then
				projectileSpeed[weapon] = weakness.projectileSpeed
			end
			if weakness.maxHealthBonus ~= nil then
				mods.maxHealthBonus = (mods.maxHealthBonus or 0) + weakness.maxHealthBonus
			end
			if weakness.dodgeCooldownBonus ~= nil then
				mods.dodgeCooldownBonus = (mods.dodgeCooldownBonus or 0) + weakness.dodgeCooldownBonus
			end
			if weakness.walkSpeed ~= nil then
				mods.walkSpeed = (mods.walkSpeed or 1) * weakness.walkSpeed
			end
		end
	end
	return mods
end

function Progression.rewardMatch(player: Player, won: boolean): { string }
	local earned: { string } = {}
	local rewards = ProgressionConfig.Rewards
	Data.update(player, function(profile)
		profile.matchesSinceChest += 1
		if won then
			table.insert(earned, rewards.WIN_CHEST)
			local today = os.time() // 86400
			if profile.lastDailyWinDay ~= today then
				profile.lastDailyWinDay = today
				table.insert(earned, rewards.DAILY_WIN_CHEST)
			end
		end
		if profile.matchesSinceChest >= rewards.EVERY_N_MATCHES then
			profile.matchesSinceChest = 0
			table.insert(earned, rewards.EVERY_N_CHEST)
		end
		for _, chestId in earned do
			Progression.addChest(profile, chestId)
		end
		if #earned > 0 then
			ProgressionRemotes.Result:FireClient(player, { kind = "earned", chests = earned })
		end
	end)
	return earned
end

---------------------------------------------------------------------------
-- Pedidos do cliente
---------------------------------------------------------------------------

function Progression.showChestResult(player: Player, result: ChestResult)
	ProgressionRemotes.Result:FireClient(player, result)
end

local function refuse(player: Player, message: string)
	ProgressionRemotes.Result:FireClient(player, { kind = "error", message = message })
end

local function inventoryOf(profile: Profile)
	return {
		silver = profile.silver,
		fragments = profile.fragments,
		itemLevels = profile.itemLevels,
		chests = profile.chests,
		relics = profile.relics,
		equipped = profile.equipped,
		cosmetics = profile.cosmetics,
		cosmeticsEquipped = profile.cosmeticsEquipped,
	}
end

local function sendInventory(player: Player, profile: Profile)
	if player.Parent == Players then
		ProgressionRemotes.Inventory:FireClient(player, inventoryOf(profile))
	end
end

local function openStored(player: Player, chestId: string)
	Data.update(player, function(profile)
		if (profile.chests[chestId] or 0) <= 0 then
			refuse(player, "Você não tem esse baú.")
			return
		end
		profile.chests[chestId] -= 1
		if profile.chests[chestId] <= 0 then
			profile.chests[chestId] = nil
		end
		local result = Progression.openChest(profile, chestId)
		if result ~= nil then
			Progression.showChestResult(player, result)
		end
	end)
end

local function upgrade(player: Player, item: string)
	Data.update(player, function(profile)
		local level = Progression.getLevel(profile, item)
		if level >= ProgressionConfig.MAX_LEVEL then
			refuse(player, "Nível máximo.")
			return
		end
		local cost = ProgressionConfig.LEVEL_COST[level + 1]
		if (profile.fragments[item] or 0) < cost.fragments or profile.silver < cost.silver then
			refuse(player, "Faltam fragmentos ou Prata.")
			return
		end
		profile.fragments[item] -= cost.fragments
		if profile.fragments[item] <= 0 then
			profile.fragments[item] = nil
		end
		Progression.addSilver(profile, -cost.silver)
		profile.itemLevels[item] = level + 1
		ProgressionRemotes.Result:FireClient(player, { kind = "upgrade", item = item, level = level + 1 })
	end)
end

local function equip(player: Player, weapon: string, relicId: string?)
	Data.update(player, function(profile)
		if relicId == nil then
			profile.equipped[weapon] = nil
			return
		end
		local relic = ProgressionConfig.RELICS[relicId]
		if relic == nil or relic.weapon ~= weapon or profile.relics[relicId] ~= true then
			refuse(player, "Relíquia não liberada.")
			return
		end
		profile.equipped[weapon] = relicId
	end)
end

local function onRequest(player: Player, request: unknown)
	if type(request) ~= "table" then
		return
	end
	local t = os.clock()
	if t - (lastRequestAt[player] or 0) < REQUEST_COOLDOWN then
		return
	end
	lastRequestAt[player] = t
	local req = request :: { [string]: unknown }
	local kind = req.kind

	if kind == "open" then
		local chest = req.chest
		if type(chest) == "string" and ProgressionConfig.CHESTS[chest] ~= nil then
			openStored(player, chest)
		end
	elseif kind == "upgrade" then
		local item = req.item
		if type(item) == "string" and ProgressionConfig.UPGRADES[item] ~= nil then
			upgrade(player, item)
		end
	elseif kind == "equip" then
		local weapon, relic = req.weapon, req.relic
		if type(weapon) == "string" and ProgressionConfig.UPGRADES[weapon] ~= nil and (relic == nil or type(relic) == "string") then
			equip(player, weapon, relic :: string?)
		end
	elseif kind == "refresh" then
		local profile = Data.get(player)
		if profile ~= nil then
			sendInventory(player, profile)
		end
	end
end

function Progression.start()
	Data.onChanged(sendInventory)
	ProgressionRemotes.Request.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		lastRequestAt[player] = nil
	end)
end

return Progression
