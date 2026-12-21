--!strict
-- Dados do jogador salvos no DataStore. Dono: João.
-- Único módulo que lê e grava o DataStore (UpdateAsync + pcall, com trava de sessão).
--
-- API pública:
--   Data.start()
--   Data.waitFor(player, timeout: number?): boolean    -- true quando o perfil carregou
--   Data.get(player): Profile?                         -- só leitura; para mudar use Data.update
--   Data.update(player, change: (Profile) -> ())       -- muda o perfil e marca para salvar
--   Data.getRank(player): number
--   Data.isNovice(player): boolean
--   Data.recordMatch(player, won: boolean, rankDelta: number)
--   Data.grantPurchaseOnce(player, purchaseId: string, grant: (Profile) -> boolean): boolean
--       -- entrega de compra Robux sem duplicar: aplica a entrega numa cópia do perfil e grava junto
--       -- com o PurchaseId no mesmo UpdateAsync. true = já tinha sido entregue, ou entregou e salvou.
--       -- grant devolve false para desistir (nada muda). Responda PurchaseGranted só com true.
--   Data.hasCosmetic(player, id: string): boolean
--   Data.setCosmeticEquipped(player, slot: string, id: string?): boolean
--       -- veste (id) ou tira (nil) o cosmético do slot ("Elmo", "Capa", "Escudo", "Machado").
--       -- Recusa (false) se o jogador não tem o cosmético ou se ele não é desse slot (Config/Shop).
--   Data.onChanged(callback: (Player, Profile) -> ())   -- chamado depois de cada mudança no perfil
--
-- Publica no Player: Rating (o rank, lido pela fila do rk), MatchesPlayed, Wins, Silver, DataLoaded.
-- Sem acesso ao DataStore (Studio sem "Enable Studio Access to API Services"), usa um perfil
-- novo em memória e não salva nada.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DataConfig = require(ReplicatedStorage.Shared.Config.Data)
local ShopConfig = require(ReplicatedStorage.Shared.Config.Shop)

export type Profile = {
	version: number,
	rank: number,
	matches: number,
	wins: number,
	losses: number,
	silver: number, -- moeda do jogo (etapa 4, mexida só pelo Progression)
	fragments: { [string]: number }, -- etapa 4
	itemLevels: { [string]: number }, -- etapa 4: nível de cada arma (ausente = 1)
	chests: { [string]: number }, -- baús guardados por tipo (Config/Progression.CHESTS)
	relics: { [string]: boolean }, -- relíquias liberadas
	equipped: { [string]: string }, -- arma -> relíquia equipada
	cosmetics: { [string]: boolean }, -- cosméticos comprados (catálogo em Config/Shop, do rk)
	cosmeticsEquipped: { [string]: string }, -- slot -> id do cosmético vestido
	purchases: { string }, -- últimos PurchaseId entregues (evita entrega dupla)
	matchesSinceChest: number,
	lastDailyWinDay: number, -- dia UTC (os.time() // 86400) da última vitória diária premiada
}

type Session = {
	profile: Profile,
	dirty: boolean,
	offline: boolean, -- true = DataStore indisponível, não salva
	loaded: BindableEvent,
	isLoaded: boolean,
	granting: boolean, -- gravando uma compra: mudanças esperam na fila e o autosave não grava
	pending: { (Profile) -> () },
}

type Stored = {
	profile: Profile?,
	lock: { jobId: string, time: number }?,
}

local Data = {}

local sessions: { [Player]: Session } = {}
local changedCallbacks: { (Player, Profile) -> () } = {}
local grantNow: (Player, Session, string, (Profile) -> boolean) -> boolean
local store: DataStore? = nil

local function newProfile(): Profile
	return {
		version = 1,
		rank = DataConfig.START_RANK,
		matches = 0,
		wins = 0,
		losses = 0,
		silver = 0,
		fragments = {},
		itemLevels = {},
		chests = {},
		relics = {},
		equipped = {},
		cosmetics = {},
		cosmeticsEquipped = {},
		purchases = {},
		matchesSinceChest = 0,
		lastDailyWinDay = 0,
	}
end

-- Completa campos que faltam (perfis antigos) sem perder o que já existe.
local function reconcile(saved: { [string]: any }): Profile
	local profile = newProfile() :: any
	for key, value in saved do
		if profile[key] ~= nil and typeof(profile[key]) == typeof(value) then
			profile[key] = value
		end
	end
	return profile :: Profile
end

local function keyFor(player: Player): string
	return DataConfig.KEY_PREFIX .. player.UserId
end

local function publish(player: Player, session: Session)
	local profile = session.profile
	player:SetAttribute("Rating", profile.rank)
	player:SetAttribute("MatchesPlayed", profile.matches)
	player:SetAttribute("Wins", profile.wins)
	player:SetAttribute("Silver", profile.silver)
	player:SetAttribute("DataLoaded", session.isLoaded)
end

local function notifyChanged(player: Player, profile: Profile)
	for _, callback in changedCallbacks do
		task.spawn(callback, player, profile)
	end
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

-- Lê o perfil e põe a trava desta sessão. Devolve nil se outro servidor ainda está com ele.
local function tryLoad(player: Player): (boolean, Profile?)
	local dataStore = store
	if dataStore == nil then
		return false, nil
	end
	local result: Profile? = nil
	local locked = false
	local ok, err = pcall(function()
		dataStore:UpdateAsync(keyFor(player), function(old: Stored?): Stored?
			local stored: Stored = old or {}
			local lock = stored.lock
			if lock ~= nil and lock.jobId ~= game.JobId and os.time() - lock.time < DataConfig.SESSION_LOCK_TIMEOUT then
				locked = true
				return nil -- não muda nada
			end
			result = if stored.profile ~= nil then reconcile(stored.profile :: any) else newProfile()
			return { profile = result, lock = { jobId = game.JobId, time = os.time() } }
		end)
	end)
	if not ok then
		warn("[Data] erro ao carregar", player.UserId, err)
		return false, nil
	end
	if locked then
		return true, nil
	end
	return true, result
end

local function save(player: Player, release: boolean)
	local session = sessions[player]
	local dataStore = store
	if session == nil or session.offline or dataStore == nil or not session.isLoaded then
		return
	end
	if not session.dirty and not release then
		return
	end
	while session.granting do
		task.wait(0.1) -- uma compra está gravando: espera para não gravar o perfil sem ela
	end
	local profile = session.profile
	local ok, err = pcall(function()
		dataStore:UpdateAsync(keyFor(player), function(old: Stored?): Stored?
			local stored: Stored = old or {}
			local lock = stored.lock
			if lock ~= nil and lock.jobId ~= game.JobId then
				return nil -- outro servidor assumiu: não sobrescreve
			end
			return {
				profile = profile,
				lock = if release then nil else { jobId = game.JobId, time = os.time() },
			}
		end)
	end)
	if ok then
		session.dirty = false
	else
		warn("[Data] erro ao salvar", player.UserId, err)
	end
end

local function onPlayerAdded(player: Player)
	local loaded = Instance.new("BindableEvent")
	local session: Session = {
		profile = newProfile(),
		dirty = false,
		offline = store == nil,
		loaded = loaded,
		isLoaded = false,
		granting = false,
		pending = {},
	}
	sessions[player] = session

	if not session.offline then
		local profile: Profile? = nil
		for attempt = 1, DataConfig.LOAD_RETRIES do
			local reached, value = tryLoad(player)
			if value ~= nil then
				profile = value
				break
			end
			if not reached and attempt == DataConfig.LOAD_RETRIES then
				break
			end
			task.wait(DataConfig.RETRY_DELAY * attempt)
		end
		if profile == nil then
			-- Não deu para carregar com segurança: joga sem salvar para não apagar o perfil.
			warn("[Data] perfil indisponível, jogando sem salvar:", player.UserId)
			session.offline = true
		else
			session.profile = profile
		end
	end

	if sessions[player] ~= session then
		return -- saiu enquanto carregava
	end
	session.isLoaded = true
	publish(player, session)
	loaded:Fire()
	notifyChanged(player, session.profile)
end

local function onPlayerRemoving(player: Player)
	save(player, true)
	local session = sessions[player]
	if session ~= nil then
		session.loaded:Destroy()
	end
	sessions[player] = nil
end

function Data.waitFor(player: Player, timeout: number?): boolean
	local session = sessions[player]
	if session == nil then
		return false
	end
	if session.isLoaded then
		return true
	end
	local limit = timeout or 30
	local done = false
	local connection = session.loaded.Event:Connect(function()
		done = true
	end)
	local startedAt = os.clock()
	while not done and os.clock() - startedAt < limit and sessions[player] == session do
		task.wait(0.1)
	end
	connection:Disconnect()
	return session.isLoaded
end

function Data.get(player: Player): Profile?
	local session = sessions[player]
	return if session ~= nil and session.isLoaded then session.profile else nil
end

function Data.update(player: Player, change: (Profile) -> ())
	local session = sessions[player]
	if session == nil or not session.isLoaded then
		return
	end
	if session.granting then
		table.insert(session.pending, change) -- aplica depois que a compra gravar
		return
	end
	change(session.profile)
	session.dirty = true
	publish(player, session)
	notifyChanged(player, session.profile)
end

function Data.onChanged(callback: (Player, Profile) -> ())
	table.insert(changedCallbacks, callback)
end

function Data.hasCosmetic(player: Player, id: string): boolean
	local profile = Data.get(player)
	return profile ~= nil and profile.cosmetics[id] == true
end

function Data.setCosmeticEquipped(player: Player, slot: string, id: string?): boolean
	local profile = Data.get(player)
	if profile == nil then
		return false
	end
	local slotExists = false
	for _, cosmetic in ShopConfig.Cosmetics do
		if cosmetic.slot == slot then
			slotExists = true
		end
		if id ~= nil and cosmetic.id == id and cosmetic.slot ~= slot then
			return false
		end
	end
	if not slotExists or (id ~= nil and profile.cosmetics[id] ~= true) then
		return false
	end
	if profile.cosmeticsEquipped[slot] == id then
		return true
	end
	Data.update(player, function(p)
		p.cosmeticsEquipped[slot] = id
	end)
	return true
end

function Data.grantPurchaseOnce(player: Player, purchaseId: string, grant: (Profile) -> boolean): boolean
	local session = sessions[player]
	if session == nil or not session.isLoaded then
		return false
	end
	while session.granting do
		task.wait(0.1) -- uma compra de cada vez
	end
	if sessions[player] ~= session then
		return false
	end
	if table.find(session.profile.purchases, purchaseId) ~= nil then
		return true -- já entregue
	end
	session.granting = true
	local result = grantNow(player, session, purchaseId, grant)
	session.granting = false
	-- Mudanças que chegaram durante a gravação.
	local pending = session.pending
	session.pending = {}
	if #pending > 0 and sessions[player] == session then
		for _, change in pending do
			change(session.profile)
		end
		session.dirty = true
		publish(player, session)
		notifyChanged(player, session.profile)
	end
	return result
end

grantNow = function(player: Player, session: Session, purchaseId: string, grant: (Profile) -> boolean): boolean
	local copy: Profile = deepCopy(session.profile)
	local ok, granted = pcall(grant, copy)
	if not ok then
		warn("[Data] erro na entrega da compra", player.UserId, granted)
		return false
	end
	if not granted then
		return false
	end
	table.insert(copy.purchases, purchaseId)
	while #copy.purchases > DataConfig.MAX_PURCHASE_IDS do
		table.remove(copy.purchases, 1)
	end

	local dataStore = store
	if session.offline or dataStore == nil then
		-- Sem DataStore só entrega no Studio (teste de compra); em produção espera o Roblox tentar de novo.
		if not RunService:IsStudio() then
			return false
		end
	else
		local saved = false
		local saveOk, err = pcall(function()
			dataStore:UpdateAsync(keyFor(player), function(old: Stored?): Stored?
				local stored: Stored = old or {}
				local lock = stored.lock
				if lock ~= nil and lock.jobId ~= game.JobId then
					saved = false
					return nil -- outro servidor assumiu o perfil
				end
				saved = true
				return { profile = copy, lock = { jobId = game.JobId, time = os.time() } }
			end)
		end)
		if not saveOk or not saved then
			warn("[Data] compra não gravada, o Roblox tenta de novo:", player.UserId, err)
			return false
		end
	end
	if sessions[player] ~= session then
		return true -- gravou, mas o jogador saiu no meio
	end
	session.profile = copy
	session.dirty = session.offline -- gravado agora (ou offline no Studio)
	publish(player, session)
	notifyChanged(player, copy)
	return true
end

function Data.getRank(player: Player): number
	local profile = Data.get(player)
	return if profile ~= nil then profile.rank else DataConfig.START_RANK
end

function Data.isNovice(player: Player): boolean
	local profile = Data.get(player)
	return profile == nil or profile.matches < DataConfig.NOVICE_MATCHES
end

function Data.recordMatch(player: Player, won: boolean, rankDelta: number)
	Data.update(player, function(profile)
		profile.matches += 1
		if won then
			profile.wins += 1
		else
			profile.losses += 1
		end
		profile.rank = math.max(DataConfig.MIN_RANK, profile.rank + rankDelta)
	end)
end

function Data.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DataConfig.STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[Data] DataStore indisponível (no Studio, ative o acesso a API Services). Jogando sem salvar.")
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(DataConfig.AUTOSAVE_INTERVAL)
			for player in sessions do
				task.spawn(save, player, false)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local startedAt = os.clock()
		while pending > 0 and os.clock() - startedAt < 25 do
			task.wait(0.1)
		end
	end)
end

return Data
