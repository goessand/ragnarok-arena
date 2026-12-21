--!strict
-- Tela de inventário: Prata, baús guardados, nível das armas e relíquias. Dono: rk.
-- Aberta pelo botão INVENTÁRIO do lobby. Lê o Inventory do Progression do João (via Progress) e só pede:
-- abrir baú, subir nível e equipar relíquia. Quem decide e muda o perfil é o servidor.
-- Nomes, custos e descrições vêm de Config/Progression; nada fica fixo aqui.
--
-- API pública:
--   InventoryScreen.start()
--   InventoryScreen.toggle()
--   InventoryScreen.isOpen(): boolean

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProgressionConfig = require(ReplicatedStorage.Shared.Config.Progression)

local Build = require(script.Parent.Build)
local Progress = require(script.Parent.Progress)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer

local InventoryScreen = {}

local WIDTH = 820
local HEIGHT = 500
local ROW_HEIGHT = 92

local gui: ScreenGui? = nil
local started = false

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
	button.TextSize = 16
	button.TextColor3 = Theme.TEXT
	button.Parent = parent
	Build.corner(button, 6)
	Build.stroke(button, Theme.EDGE, 1, 0.4)
	return button
end

-- Botão que só funciona quando enabled; o visual mostra o estado.
local function setEnabled(button: TextButton, enabled: boolean, highlight: boolean?)
	button.Active = enabled
	button.AutoButtonColor = enabled
	button.TextTransparency = if enabled then 0 else 0.5
	button.BackgroundColor3 = if enabled and highlight then Theme.EDGE else Theme.PANEL
	button.TextColor3 = if enabled and highlight then Theme.PANEL else Theme.TEXT
end

local function sortedKeys(map: { [string]: any }): { string }
	local keys: { string } = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return map[a].order < map[b].order
	end)
	return keys
end

-- Relíquia de cada arma (a primeira que achar em RELICS).
local function relicFor(weapon: string): (string?, ProgressionConfig.Relic?)
	for relicId, relic in ProgressionConfig.RELICS do
		if relic.weapon == weapon then
			return relicId, relic
		end
	end
	return nil, nil
end

type Refresh = (Progress.Inventory) -> ()

local function buildChests(parent: Instance): Refresh
	local column = Build.group(parent, "Baus", UDim2.new(0, 250, 1, -150), UDim2.fromOffset(18, 100))
	local header = Build.label(column, "Titulo", "BAÚS", UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 0), 18, nil, Theme.FONT_TITLE)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextColor3 = Theme.EDGE

	type Row = { chestId: string, count: TextLabel, open: TextButton }
	local rows: { Row } = {}
	for index, chestId in sortedKeys(ProgressionConfig.CHESTS) do
		local chest = ProgressionConfig.CHESTS[chestId]
		local row = Build.frame(column, chestId, UDim2.new(1, 0, 0, 64), UDim2.fromOffset(0, 30 + (index - 1) * 72))
		Build.corner(row, 6)
		Build.stroke(row, Theme.EDGE, 1, 0.6)
		local name = Build.label(row, "Nome", chest.label, UDim2.new(1, -100, 0, 22), UDim2.fromOffset(10, 8), 16, nil, Theme.FONT_TITLE)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local count = Build.label(row, "Quantidade", "", UDim2.new(1, -100, 0, 18), UDim2.fromOffset(10, 34), 14, nil, Theme.FONT_NUMBER)
		count.TextXAlignment = Enum.TextXAlignment.Left
		count.TextColor3 = Theme.TEXT_MUTED
		local open = makeButton(row, "Abrir", "ABRIR", UDim2.fromOffset(80, 36), UDim2.new(1, -10, 0.5, 0), Vector2.new(1, 0.5))
		open.Activated:Connect(function()
			if open.Active then
				Progress.request({ kind = "open", chest = chestId })
			end
		end)
		table.insert(rows, { chestId = chestId, count = count, open = open })
	end

	return function(inventory)
		for _, row in rows do
			local amount = inventory.chests[row.chestId] or 0
			row.count.Text = string.format("× %d guardado%s", amount, if amount == 1 then "" else "s")
			setEnabled(row.open, amount > 0, true)
		end
	end
end

local function buildWeapons(parent: Instance): Refresh
	local column = Instance.new("ScrollingFrame")
	column.Name = "Armas"
	column.Size = UDim2.new(1, -306, 1, -150)
	column.Position = UDim2.fromOffset(288, 100)
	column.BackgroundTransparency = 1
	column.BorderSizePixel = 0
	column.ScrollBarThickness = 6
	column.AutomaticCanvasSize = Enum.AutomaticSize.Y
	column.CanvasSize = UDim2.new()
	column.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = column

	local header = Build.label(column, "Titulo", "ARMAS E RELÍQUIAS", UDim2.new(1, -10, 0, 22), UDim2.new(), 18, nil, Theme.FONT_TITLE)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextColor3 = Theme.EDGE
	header.LayoutOrder = 0

	local refreshers: { Refresh } = {}
	for index, weapon in sortedKeys(ProgressionConfig.UPGRADES) do
		local upgradeInfo = ProgressionConfig.UPGRADES[weapon]
		local row = Build.frame(column, weapon, UDim2.new(1, -10, 0, ROW_HEIGHT), UDim2.new())
		row.LayoutOrder = index
		Build.corner(row, 6)
		Build.stroke(row, Theme.EDGE, 1, 0.6)

		-- Linha da arma: nome, nível, fragmentos e botão SUBIR
		local name = Build.label(row, "Nome", upgradeInfo.label, UDim2.fromOffset(140, 22), UDim2.fromOffset(10, 6), 17, nil, Theme.FONT_TITLE)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local level = Build.label(row, "Nivel", "", UDim2.fromOffset(110, 22), UDim2.fromOffset(150, 6), 15, nil, Theme.FONT_NUMBER)
		level.TextXAlignment = Enum.TextXAlignment.Left
		level.TextColor3 = Theme.EDGE
		local bar = Build.bar(row, "Fragmentos", UDim2.new(1, -220, 0, 8), UDim2.fromOffset(10, 32), Theme.EDGE)
		local cost = Build.label(row, "Custo", "", UDim2.new(1, -220, 0, 14), UDim2.fromOffset(10, 42), 12)
		cost.TextXAlignment = Enum.TextXAlignment.Left
		cost.TextColor3 = Theme.TEXT_MUTED
		local up = makeButton(row, "Subir", "SUBIR", UDim2.fromOffset(90, 30), UDim2.new(1, -10, 0, 8), Vector2.new(1, 0))
		up.Activated:Connect(function()
			if up.Active then
				Progress.request({ kind = "upgrade", item = weapon })
			end
		end)

		-- Linha da relíquia: nome, vantagem e fraqueza, estado e botão EQUIPAR
		local relicId, relic = relicFor(weapon)
		local relicName = Build.label(row, "Reliquia", "", UDim2.new(1, -120, 0, 16), UDim2.fromOffset(10, 58), 13, nil, Theme.FONT_TEXT)
		relicName.TextXAlignment = Enum.TextXAlignment.Left
		local relicText = Build.label(row, "Descricao", if relic ~= nil then relic.description else "", UDim2.new(1, -120, 0, 14), UDim2.fromOffset(10, 74), 11)
		relicText.TextXAlignment = Enum.TextXAlignment.Left
		relicText.TextColor3 = Theme.TEXT_MUTED
		relicText.TextTruncate = Enum.TextTruncate.AtEnd
		local equip = makeButton(row, "Equipar", "EQUIPAR", UDim2.fromOffset(90, 26), UDim2.new(1, -10, 1, -8), Vector2.new(1, 1))
		equip.TextSize = 13
		local equipped = false
		equip.Activated:Connect(function()
			if equip.Active and relicId ~= nil then
				Progress.request({ kind = "equip", weapon = weapon, relic = if equipped then nil else relicId })
			end
		end)

		table.insert(refreshers, function(inventory)
			local current = math.clamp(inventory.itemLevels[weapon] or 1, 1, ProgressionConfig.MAX_LEVEL)
			level.Text = string.format("Nível %d/%d", current, ProgressionConfig.MAX_LEVEL)
			local have = inventory.fragments[weapon] or 0
			if current >= ProgressionConfig.MAX_LEVEL then
				bar.set(1)
				cost.Text = "Nível máximo. Fragmentos extras viram Prata."
				up.Text = "MÁXIMO"
				setEnabled(up, false)
			else
				local next = ProgressionConfig.LEVEL_COST[current + 1]
				bar.set(have / next.fragments)
				cost.Text = string.format("%d/%d fragmentos · %d de Prata", have, next.fragments, next.silver)
				up.Text = "SUBIR"
				setEnabled(up, have >= next.fragments and inventory.silver >= next.silver, true)
			end

			if relicId == nil or relic == nil then
				relicName.Text = ""
				equip.Visible = false
				return
			end
			equip.Visible = true
			local info = relic :: ProgressionConfig.Relic
			if inventory.relics[relicId] == true then
				equipped = inventory.equipped[weapon] == relicId
				relicName.Text = info.label .. (if equipped then "  ·  equipada" else "  ·  liberada")
				relicName.TextColor3 = Theme.EDGE
				equip.Text = if equipped then "TIRAR" else "EQUIPAR"
				setEnabled(equip, true, not equipped)
			else
				equipped = false
				local fragments = inventory.fragments[relicId] or 0
				relicName.Text = string.format("%s  ·  %d/%d fragmentos", info.label, fragments, info.fragmentsToUnlock)
				relicName.TextColor3 = Theme.TEXT
				equip.Text = "BLOQUEADA"
				setEnabled(equip, false)
			end
		end)
	end

	return function(inventory)
		for _, refresh in refreshers do
			refresh(inventory)
		end
	end
end

local function build(): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = "Inventario"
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

	-- Fundo com Modal: solta o mouse enquanto a tela está aberta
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

	local title = Build.label(panel, "Titulo", "INVENTÁRIO", UDim2.fromOffset(300, 36), UDim2.fromOffset(18, 10), 30, nil, Theme.FONT_TITLE)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Theme.EDGE
	local close = makeButton(panel, "Fechar", "X", UDim2.fromOffset(36, 36), UDim2.new(1, -12, 0, 12), Vector2.new(1, 0))
	close.TextSize = 18
	close.Activated:Connect(function()
		screen.Enabled = false
	end)
	local silver = Build.label(panel, "Prata", "", UDim2.fromOffset(240, 36), UDim2.new(1, -60, 0, 12), 20, Vector2.new(1, 0), Theme.FONT_NUMBER)
	silver.TextXAlignment = Enum.TextXAlignment.Right
	silver.TextColor3 = Theme.TEXT

	local hint = Build.label(panel, "Dica", "Baús saem jogando: um por vitória, um a mais na primeira vitória do dia e um a cada 3 partidas.", UDim2.new(1, -36, 0, 16), UDim2.fromOffset(18, 56), 13)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextColor3 = Theme.TEXT_MUTED
	hint.TextWrapped = true

	local footer = Build.label(panel, "Aviso", "", UDim2.new(1, -36, 0, 18), UDim2.new(0, 18, 1, -28), 14)
	footer.TextXAlignment = Enum.TextXAlignment.Left
	footer.TextColor3 = Theme.TEXT_MUTED
	local defaultFooter = string.format(
		"Nível e relíquia somam no máximo %d%% de vantagem; na ranqueada vale a metade.",
		math.floor(ProgressionConfig.MAX_POWER * 100 + 0.5)
	)
	footer.Text = defaultFooter

	local loading = Build.label(panel, "Carregando", "Carregando o perfil…", UDim2.fromOffset(300, 30), UDim2.fromScale(0.5, 0.5), 20, Vector2.new(0.5, 0.5))
	local refreshChests = buildChests(panel)
	local refreshWeapons = buildWeapons(panel)

	Progress.onInventory(function(inventory)
		loading.Visible = false
		silver.Text = string.format("%d de Prata", inventory.silver)
		refreshChests(inventory)
		refreshWeapons(inventory)
	end)

	-- Pedido recusado: mostra o motivo no rodapé por alguns segundos
	local footerToken = 0
	Progress.onResult(function(result)
		if result.kind ~= "error" or typeof(result.message) ~= "string" then
			return
		end
		footerToken += 1
		local token = footerToken
		footer.Text = result.message
		footer.TextColor3 = Theme.DANGER
		task.delay(3, function()
			if footerToken == token then
				footer.Text = defaultFooter
				footer.TextColor3 = Theme.TEXT_MUTED
			end
		end)
	end)

	return screen
end

function InventoryScreen.toggle()
	local screen = gui
	if screen == nil then
		return
	end
	screen.Enabled = not screen.Enabled
	if screen.Enabled then
		Progress.request({ kind = "refresh" })
	end
end

function InventoryScreen.isOpen(): boolean
	local screen = gui
	return screen ~= nil and screen.Enabled
end

function InventoryScreen.start()
	if started then
		return
	end
	started = true
	gui = build()
	-- Fora do lobby a tela não abre (na partida a tela é da luta)
	workspace:GetAttributeChangedSignal("ServerKind"):Connect(function()
		local screen = gui
		if screen ~= nil and workspace:GetAttribute("ServerKind") ~= "Lobby" then
			screen.Enabled = false
		end
	end)
end

return InventoryScreen
