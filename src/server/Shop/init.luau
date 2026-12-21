--!strict
-- Loja Robux no servidor: entrega das compras. Dono: rk.
-- A tela fica em src/client/Shop; o catálogo (preços e IDs, provisórios) em Config/Shop.
--
-- Regras:
--   * Toda entrega passa por MarketplaceService.ProcessReceipt e por Data.grantPurchaseOnce (do João), que
--     grava a entrega junto com o PurchaseId: a mesma compra nunca é entregue duas vezes.
--   * Prata e baús só mudam pelo Progression (addSilver, openChest). Cosmético: profile.cosmetics[id] = true.
--   * Se o jogador não está neste servidor ou o perfil não gravou, responde NotProcessedYet e o Roblox
--     tenta de novo depois (no próximo servidor em que ele entrar).
--
-- API pública:
--   Shop.start()
--   Shop.hasPass(player, passId: string): boolean   -- passId = id em Config/Shop.Passes
--
-- Cosméticos no personagem: src/server/Shop/Cosmetics.luau.
-- Publica no Player: Pass_<passId> (boolean) para cada passe de Config/Shop.Passes com gamePassId > 0.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.Shop)
local Data = require(script.Parent.Data)
local Progression = require(script.Parent.Progression)
local Cosmetics = require(script.Cosmetics)

type Profile = Data.Profile

-- O que fazer com cada Developer Product: muda o perfil (cópia) e devolve false para desistir.
-- afterGrant roda só depois que a entrega gravou (por exemplo, mostrar o que saiu do baú).
type Handler = {
	id: string,
	grant: (player: Player, profile: Profile) -> boolean,
	afterGrant: ((player: Player) -> ())?,
}

local Shop = {}

local handlers: { [number]: Handler } = {}
local passOwned: { [Player]: { [string]: boolean } } = {}
local started = false

local function register(productId: number, handler: Handler)
	if productId <= 0 then
		return -- produto ainda não criado no Creator Dashboard
	end
	if handlers[productId] ~= nil then
		warn("[Shop] productId repetido em Config/Shop:", productId, handlers[productId].id, handler.id)
		return
	end
	handlers[productId] = handler
end

local function buildHandlers()
	for _, pack in ShopConfig.SilverPacks do
		register(pack.productId, {
			id = pack.id,
			grant = function(_player, profile)
				Progression.addSilver(profile, pack.silver)
				return true
			end,
		})
	end

	for _, chest in ShopConfig.Chests do
		-- O resultado do sorteio fica guardado até a entrega gravar; só então a tela recebe.
		local lastResult: { [Player]: Progression.ChestResult } = {}
		register(chest.productId, {
			id = chest.id,
			grant = function(player, profile)
				local result = Progression.openChest(profile, chest.chestId)
				if result == nil then
					warn("[Shop] baú desconhecido em Config/Shop:", chest.chestId)
					return false
				end
				lastResult[player] = result
				return true
			end,
			afterGrant = function(player)
				local result = lastResult[player]
				lastResult[player] = nil
				if result ~= nil then
					Progression.showChestResult(player, result)
				end
			end,
		})
	end

	for _, cosmetic in ShopConfig.Cosmetics do
		register(cosmetic.productId, {
			id = cosmetic.id,
			grant = function(_player, profile)
				profile.cosmetics[cosmetic.id] = true
				return true
			end,
		})
	end
end

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local handler = handlers[receipt.ProductId]
	if handler == nil then
		-- Produto que este servidor não conhece (catálogo antigo ou ID errado): tenta de novo mais tarde.
		warn("[Shop] produto sem entrega:", receipt.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if player == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	Data.waitFor(player)
	if player.Parent ~= Players then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local granted = false
	local ok, delivered = pcall(Data.grantPurchaseOnce, player, tostring(receipt.PurchaseId), function(profile: Profile): boolean
		granted = handler.grant(player, profile)
		return granted
	end)
	if not ok then
		warn("[Shop] erro na entrega:", handler.id, delivered)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not delivered then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- granted falso aqui = compra que já tinha sido entregue antes (grantPurchaseOnce não chamou o grant)
	if granted and handler.afterGrant ~= nil then
		handler.afterGrant(player)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

---------------------------------------------------------------------------
-- Game Passes (compra única, o Roblox guarda a posse)
---------------------------------------------------------------------------

local function setPass(player: Player, passId: string, owned: boolean)
	local owns = passOwned[player]
	if owns == nil then
		owns = {}
		passOwned[player] = owns
	end
	owns[passId] = owned
	player:SetAttribute("Pass_" .. passId, owned)
end

local function checkPasses(player: Player)
	for _, pass in ShopConfig.Passes do
		if pass.gamePassId > 0 then
			local ok, owned = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.gamePassId)
			if player.Parent ~= Players then
				return
			end
			setPass(player, pass.id, ok and owned == true)
		end
	end
end

local function onPassPurchased(player: Player, gamePassId: number, purchased: boolean)
	if not purchased then
		return
	end
	for _, pass in ShopConfig.Passes do
		if pass.gamePassId == gamePassId and pass.gamePassId > 0 then
			setPass(player, pass.id, true)
		end
	end
end

function Shop.hasPass(player: Player, passId: string): boolean
	local owns = passOwned[player]
	return owns ~= nil and owns[passId] == true
end

function Shop.start()
	if started then
		return
	end
	started = true
	buildHandlers()
	Cosmetics.start()
	-- Em todo servidor (lobby e partida): o Roblox pode reenviar um recibo pendente em qualquer um.
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassPurchased)
	Players.PlayerAdded:Connect(checkPasses)
	for _, player in Players:GetPlayers() do
		task.spawn(checkPasses, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		passOwned[player] = nil
	end)
end

return Shop
