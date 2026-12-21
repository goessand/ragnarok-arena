--!strict
-- Tela da loja (Robux), aberta pelo botão LOJA do lobby. Dono: rk.
-- O cliente só pede a compra ao Roblox (PromptProductPurchase / PromptGamePassPurchase); quem entrega é o
-- servidor (ProcessReceipt no src/server/Shop, com o Data/Progression do João).
-- Baú pago mostra as chances de cada item (regra do Roblox), lidas de Config/Progression quando existir.
--
-- API pública:
--   Shop.start()
--   Shop.toggle()
--   Shop.isOpen(): boolean

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ShopConfig = require(Shared.Config.Shop)

local UI = script.Parent.UI
local Build = require(UI.Build)
local Progress = require(UI.Progress)
local Theme = require(UI.Theme)

local player = Players.LocalPlayer

local Shop = {}

local WIDTH = 760
local HEIGHT = 480
local CARD_WIDTH = 168
local CARD_HEIGHT = 190
local ROBUX_ICON = "rbxasset://textures/ui/common/robux.png"

type Card = {
	label: string,
	description: string,
	robux: number,
	buy: () -> (),
	available: boolean,
	owned: boolean?, -- cosmético já comprado: não vende de novo
	odds: string?,
}

type Tab = { name: string, cards: () -> { Card } }

local gui: ScreenGui? = nil
local started = false

local function chestOdds(chestId: string): string?
	local module = Shared.Config:FindFirstChild("Progression")
	if module == nil or not module:IsA("ModuleScript") then
		return nil
	end
	local config = (require :: any)(module)
	local odds = if typeof(config) == "table" and typeof(config.CHEST_ODDS) == "table" then config.CHEST_ODDS[chestId] else nil
	if typeof(odds) ~= "table" then
		return nil
	end
	-- Formato de Config/Progression.CHEST_ODDS: lista de { item, label, amount, chance (0 a 100, por sorteio) }.
	local lines: { string } = { "Chance de cada sorteio:" }
	for _, entry in odds :: { any } do
		if typeof(entry) == "table" and typeof(entry.label) == "string" and typeof(entry.chance) == "number" then
			table.insert(lines, string.format("%s ×%d: %.1f%%", entry.label, tonumber(entry.amount) or 0, entry.chance))
		end
	end
	if #lines == 1 then
		return nil
	end
	return table.concat(lines, "\n")
end

local function owns(cosmeticId: string): boolean
	local inventory = Progress.inventory()
	return inventory ~= nil and inventory.cosmetics[cosmeticId] == true
end

local function promptProduct(productId: number)
	if productId > 0 then
		MarketplaceService:PromptProductPurchase(player, productId)
	end
end

local function promptPass(gamePassId: number)
	if gamePassId > 0 then
		MarketplaceService:PromptGamePassPurchase(player, gamePassId)
	end
end

local TABS: { Tab } = {
	{
		name = "Prata",
		cards = function(): { Card }
			local cards: { Card } = {}
			for _, pack in ShopConfig.SilverPacks do
				table.insert(cards, {
					label = pack.label,
					description = pack.description,
					robux = pack.robux,
					available = pack.productId > 0,
					buy = function()
						promptProduct(pack.productId)
					end,
				})
			end
			return cards
		end,
	},
	{
		name = "Baús",
		cards = function(): { Card }
			local cards: { Card } = {}
			for _, chest in ShopConfig.Chests do
				local odds = chestOdds(chest.chestId)
				table.insert(cards, {
					label = chest.label,
					description = chest.description,
					robux = chest.robux,
					-- Sem as chances publicadas, o baú pago não pode ser vendido
					available = chest.productId > 0 and odds ~= nil,
					odds = odds or "As chances aparecem aqui quando o baú estiver pronto.",
					buy = function()
						promptProduct(chest.productId)
					end,
				})
			end
			return cards
		end,
	},
	{
		name = "Visual",
		cards = function(): { Card }
			local cards: { Card } = {}
			for _, cosmetic in ShopConfig.Cosmetics do
				table.insert(cards, {
					label = cosmetic.label,
					description = string.format("%s · %s", cosmetic.slot, cosmetic.description),
					robux = cosmetic.robux,
					available = cosmetic.productId > 0,
					owned = owns(cosmetic.id),
					buy = function()
						promptProduct(cosmetic.productId)
					end,
				})
			end
			return cards
		end,
	},
	{
		name = "Passes",
		cards = function(): { Card }
			local cards: { Card } = {}
			for _, pass in ShopConfig.Passes do
				table.insert(cards, {
					label = pass.label,
					description = pass.description,
					robux = pass.robux,
					available = pass.gamePassId > 0,
					buy = function()
						promptPass(pass.gamePassId)
					end,
				})
			end
			return cards
		end,
	},
}

local function makeButton(parent: Instance, name: string, text: string, size: UDim2, position: UDim2, anchor: Vector2?): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.Size = size
	button.Position = position
	button.AnchorPoint = anchor or Vector2.zero
	button.BackgroundColor3 = Theme.PANEL
	button.BackgroundTransparency = 0.1
	button.BorderSizePixel = 0
	button.Font = Theme.FONT_TITLE
	button.TextSize = 18
	button.TextColor3 = Theme.TEXT
	button.Parent = parent
	Build.corner(button, 6)
	Build.stroke(button, Theme.EDGE, 1, 0.4)
	return button
end

local function buildCard(parent: Instance, card: Card, index: number)
	local frame = Build.frame(parent, "Card" .. index, UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), UDim2.fromOffset(0, 0))
	frame.LayoutOrder = index
	Build.corner(frame, 6)
	Build.stroke(frame, Theme.EDGE, 1, 0.6)

	local title = Build.label(frame, "Nome", card.label, UDim2.new(1, -12, 0, 22), UDim2.fromOffset(6, 8), 17, nil, Theme.FONT_TITLE)
	title.TextColor3 = Theme.EDGE
	title.TextWrapped = true
	local description = Build.label(frame, "Descricao", card.description, UDim2.new(1, -12, 0, 60), UDim2.fromOffset(6, 34), 13)
	description.TextWrapped = true
	description.TextYAlignment = Enum.TextYAlignment.Top
	description.TextColor3 = Theme.TEXT_MUTED

	-- Preço: ícone de Robux + número
	local price = Build.group(frame, "Preco", UDim2.new(1, -12, 0, 22), UDim2.new(0, 6, 1, -78))
	local icon = Instance.new("ImageLabel")
	icon.Name = "Robux"
	icon.Image = ROBUX_ICON
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromOffset(20, 20)
	icon.Position = UDim2.fromOffset(0, 1)
	icon.Parent = price
	local amount = Build.label(price, "Valor", tostring(card.robux), UDim2.new(1, -26, 1, 0), UDim2.fromOffset(26, 0), 18, nil, Theme.FONT_NUMBER)
	amount.TextXAlignment = Enum.TextXAlignment.Left

	local odds = card.odds
	if odds ~= nil then
		local oddsButton = makeButton(frame, "Chances", "Ver chances", UDim2.new(1, -12, 0, 20), UDim2.new(0, 6, 1, -52))
		oddsButton.TextSize = 13
		oddsButton.Font = Theme.FONT_TEXT
		local oddsLabel = Build.label(frame, "ListaChances", odds, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4), 13)
		oddsLabel.BackgroundColor3 = Theme.PANEL
		oddsLabel.BackgroundTransparency = 0.02
		oddsLabel.TextWrapped = true
		oddsLabel.ZIndex = 5
		oddsLabel.Visible = false
		oddsButton.Activated:Connect(function()
			oddsLabel.Visible = not oddsLabel.Visible
		end)
		local closeOdds = Instance.new("TextButton")
		closeOdds.Name = "FecharChances"
		closeOdds.Text = ""
		closeOdds.BackgroundTransparency = 1
		closeOdds.Size = UDim2.fromScale(1, 1)
		closeOdds.ZIndex = 6
		closeOdds.Parent = oddsLabel
		closeOdds.Activated:Connect(function()
			oddsLabel.Visible = false
		end)
	end

	local canBuy = card.available and card.owned ~= true
	local buyText = if card.owned == true then "COMPRADO" elseif card.available then "COMPRAR" else "Em breve"
	local buy = makeButton(frame, "Comprar", buyText, UDim2.new(1, -12, 0, 26), UDim2.new(0, 6, 1, -30))
	if canBuy then
		buy.BackgroundColor3 = Theme.EDGE
		buy.TextColor3 = Theme.PANEL
		buy.Activated:Connect(function()
			card.buy()
		end)
	else
		buy.Active = false
		buy.AutoButtonColor = false
		buy.TextTransparency = 0.5
	end
end

local function build(): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = "Loja"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 10
	screen.Enabled = false
	screen.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Parent = screen
	local camera = workspace.CurrentCamera
	if camera ~= nil then
		local function refresh()
			scale.Scale = math.clamp(camera.ViewportSize.Y / Theme.BASE_HEIGHT, Theme.MIN_SCALE, Theme.MAX_SCALE)
		end
		refresh()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
	end

	-- Fundo com Modal: solta o mouse enquanto a loja está aberta
	local panel = Instance.new("TextButton")
	panel.Name = "Painel"
	panel.Text = ""
	panel.AutoButtonColor = false
	panel.Modal = true
	panel.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = Theme.PANEL
	panel.BackgroundTransparency = 0.05
	panel.BorderSizePixel = 0
	panel.Parent = screen
	Build.corner(panel, 8)
	Build.stroke(panel, Theme.EDGE, 2, 0.2)

	local title = Build.label(panel, "Titulo", "LOJA", UDim2.fromOffset(200, 36), UDim2.fromOffset(18, 10), 30, nil, Theme.FONT_TITLE)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Theme.EDGE
	local close = makeButton(panel, "Fechar", "X", UDim2.fromOffset(36, 36), UDim2.new(1, -12, 0, 12), Vector2.new(1, 0))
	close.Activated:Connect(function()
		screen.Enabled = false
	end)

	local note = Build.label(panel, "Aviso", "", UDim2.new(1, -36, 0, 16), UDim2.new(0, 18, 1, -24), 12)
	note.TextXAlignment = Enum.TextXAlignment.Left
	note.TextColor3 = Theme.TEXT_MUTED
	note.Text = "Itens pagos têm sempre uma fraqueza e no máximo 15% de vantagem; todos também saem jogando."

	-- Abas
	local tabBar = Build.group(panel, "Abas", UDim2.new(1, -36, 0, 34), UDim2.fromOffset(18, 56))
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	local content = Instance.new("ScrollingFrame")
	content.Name = "Itens"
	content.Size = UDim2.new(1, -36, 1, -136)
	content.Position = UDim2.fromOffset(18, 100)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ScrollBarThickness = 6
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.CanvasSize = UDim2.new()
	content.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
	grid.CellPadding = UDim2.fromOffset(12, 12)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = content

	local tabButtons: { TextButton } = {}
	local currentTab = 1
	local function show(index: number)
		currentTab = index
		for _, child in content:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for i, card in TABS[index].cards() do
			buildCard(content, card, i)
		end
		for i, button in tabButtons do
			local active = i == index
			button.BackgroundColor3 = if active then Theme.EDGE else Theme.PANEL
			button.TextColor3 = if active then Theme.PANEL else Theme.TEXT
		end
	end
	for i, tab in TABS do
		local button = makeButton(tabBar, tab.name, tab.name, UDim2.fromOffset(120, 34), UDim2.fromOffset(0, 0))
		button.LayoutOrder = i
		button.Activated:Connect(function()
			show(i)
		end)
		tabButtons[i] = button
	end
	show(1)

	-- Prata do jogador e cosméticos comprados vêm do Inventory do Progression
	local silver = Build.label(panel, "Prata", "", UDim2.fromOffset(240, 36), UDim2.new(1, -60, 0, 12), 20, Vector2.new(1, 0), Theme.FONT_NUMBER)
	silver.TextXAlignment = Enum.TextXAlignment.Right
	Progress.onInventory(function(inventory)
		silver.Text = string.format("%d de Prata", inventory.silver)
		if screen.Enabled then
			show(currentTab)
		end
	end)
	return screen
end

function Shop.toggle()
	local screen = gui
	if screen ~= nil then
		screen.Enabled = not screen.Enabled
	end
end

function Shop.isOpen(): boolean
	local screen = gui
	return screen ~= nil and screen.Enabled
end

function Shop.start()
	if started then
		return
	end
	started = true
	gui = build()
	-- Fora do lobby a loja não abre (na partida a tela é da luta)
	workspace:GetAttributeChangedSignal("ServerKind"):Connect(function()
		local screen = gui
		if screen ~= nil and workspace:GetAttribute("ServerKind") ~= "Lobby" then
			screen.Enabled = false
		end
	end)
end

return Shop
