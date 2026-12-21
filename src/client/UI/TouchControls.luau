--!strict
-- Botões de toque para celular e tablet. Dono: rk.
-- Só aparecem com tela de toque (UserInputService.TouchEnabled) e na fase de combate.
-- Não decidem nada: chamam as funções públicas do src/client/Combat (João), as mesmas das teclas:
--   equip(weapon), useItem(item), dodge(), setBlocking(active), attackPress(), attackRelease(),
--   setSprinting(active), slide()
-- Enquanto uma função não existir no CombatClient, o botão dela fica escondido.
--
-- Layout: o botão de pulo do Roblox fica no canto de baixo à direita, então ATACAR fica à esquerda
-- e acima dele, com BLOQUEAR, ESQUIVA, CORRER e DESLIZAR em volta. As armas e itens ficam numa
-- fileira acima, à direita.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local KitConfig = require(ReplicatedStorage.Shared.Config.Kit)

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

export type TouchControls = {
	update: (snapshot: State.Snapshot) -> (),
}

local TouchControls = {}

local WEAPONS = { "Axe", "Bow", "Spear" }

-- O CombatClient é do João; lido como `any` para os botões aparecerem só quando a função existir.
local function combatClient(): any
	local client = script.Parent.Parent:FindFirstChild("Combat")
	if client == nil or not client:IsA("ModuleScript") then
		return nil
	end
	local ok, module = pcall((require :: any), client)
	return if ok then module else nil
end

local function has(api: any, name: string): boolean
	return typeof(api) == "table" and typeof(api[name]) == "function"
end

local function roundButton(parent: Instance, name: string, text: string, size: number, position: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.Size = UDim2.fromOffset(size, size)
	button.Position = position
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.BackgroundColor3 = Theme.PANEL
	button.BackgroundTransparency = 0.35
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Theme.FONT_TITLE
	button.TextSize = math.floor(size * 0.22)
	button.TextColor3 = Theme.TEXT
	button.TextWrapped = true
	button.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	Build.stroke(button, Theme.EDGE, 2, 0.3)
	return button
end

-- Liga "segurar" (começa ao tocar, termina ao soltar ou arrastar para fora) a duas funções.
local function holdButton(button: TextButton, onDown: () -> (), onUp: () -> ())
	local holding = false
	local function release()
		if holding then
			holding = false
			button.BackgroundTransparency = 0.35
			onUp()
		end
	end
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			holding = true
			button.BackgroundTransparency = 0.1
			onDown()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			release()
		end
	end)
	return release
end

local function tapButton(button: TextButton, onTap: () -> ())
	button.Activated:Connect(function()
		onTap()
	end)
end

function TouchControls.new(parent: Instance): TouchControls
	local root = Build.group(parent, "ControlesToque", UDim2.fromScale(1, 1), UDim2.new())
	root.Visible = false
	local enabled = UserInputService.TouchEnabled
	if not enabled then
		return { update = function(_snapshot) end }
	end

	local api = combatClient()
	local releases: { () -> () } = {}

	-- Ações
	local attack = roundButton(root, "Atacar", "ATACAR", 120, UDim2.new(1, -230, 1, -150))
	attack.BackgroundColor3 = Theme.EDGE
	attack.TextColor3 = Theme.PANEL
	attack.Visible = has(api, "attackPress") and has(api, "attackRelease")
	table.insert(releases, holdButton(attack, function()
		api.attackPress()
	end, function()
		api.attackRelease()
	end))

	local block = roundButton(root, "Bloquear", "ESCUDO", 84, UDim2.new(1, -350, 1, -110))
	block.Visible = has(api, "setBlocking")
	table.insert(releases, holdButton(block, function()
		api.setBlocking(true)
	end, function()
		api.setBlocking(false)
	end))

	local dodge = roundButton(root, "Esquiva", "ESQUIVA", 78, UDim2.new(1, -250, 1, -270))
	dodge.Visible = has(api, "dodge")
	tapButton(dodge, function()
		api.dodge()
	end)

	local sprinting = false
	local sprint = roundButton(root, "Correr", "CORRER", 70, UDim2.new(1, -130, 1, -250))
	sprint.Visible = has(api, "setSprinting")
	tapButton(sprint, function()
		sprinting = not sprinting
		sprint.BackgroundTransparency = if sprinting then 0.05 else 0.35
		api.setSprinting(sprinting)
	end)

	local slide = roundButton(root, "Deslizar", "DESLIZAR", 64, UDim2.new(1, -350, 1, -215))
	slide.TextSize = 13
	slide.Visible = has(api, "slide")
	tapButton(slide, function()
		api.slide()
	end)

	-- Armas e itens: fileira acima, à direita
	local bar = Build.group(root, "Armas", UDim2.fromOffset(420, 64), UDim2.new(1, -24, 1, -340), Vector2.new(1, 1))
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 8)
	layout.Parent = bar

	type Slot = { button: TextButton, item: string, isWeapon: boolean }
	local slots: { Slot } = {}
	local function slot(item: string, label: string, isWeapon: boolean, order: number)
		local button = Instance.new("TextButton")
		button.Name = item
		button.Text = label
		button.LayoutOrder = order
		button.Size = UDim2.fromOffset(64, 64)
		button.BackgroundColor3 = Theme.PANEL
		button.BackgroundTransparency = 0.35
		button.BorderSizePixel = 0
		button.Font = Theme.FONT_TEXT
		button.TextSize = 13
		button.TextWrapped = true
		button.TextColor3 = Theme.TEXT
		button.Parent = bar
		Build.corner(button, 8)
		Build.stroke(button, Theme.EDGE, 1, 0.4)
		button.Activated:Connect(function()
			if not button.Active then
				return
			end
			if isWeapon then
				api.equip(item)
			else
				api.useItem(item)
			end
		end)
		table.insert(slots, { button = button, item = item, isWeapon = isWeapon })
	end
	if has(api, "equip") then
		for index, weapon in WEAPONS do
			slot(weapon, Theme.WEAPON_LABELS[weapon] or weapon, true, index)
		end
	end
	if has(api, "useItem") then
		for index, entry in Theme.ITEM_KEYS do
			slot(entry.item, if KitConfig.ITEMS[entry.item] ~= nil then KitConfig.ITEMS[entry.item].label else entry.item, false, 10 + index)
		end
	end

	return {
		update = function(snapshot)
			local show = snapshot.hasCharacter
				and not snapshot.downed
				and snapshot.serverKind ~= "Lobby"
				and snapshot.roundState == "Combate"
			if root.Visible and not show then
				-- Some no meio de um toque: solta o ataque e o escudo para não ficarem presos
				for _, release in releases do
					release()
				end
			end
			root.Visible = show
			if not show then
				return
			end
			for _, entry in slots do
				local available: boolean
				if entry.isWeapon then
					available = entry.item == "Axe" or (snapshot.kit[entry.item] or 0) > 0
				else
					available = (snapshot.kit[entry.item] or 0) > 0
				end
				local active = entry.isWeapon and snapshot.weapon == entry.item
				entry.button.Visible = available
				entry.button.Active = available
				entry.button.BackgroundColor3 = if active then Theme.EDGE else Theme.PANEL
				entry.button.TextColor3 = if active then Theme.PANEL else Theme.TEXT
			end
			block.TextColor3 = if snapshot.blocking then Theme.SHIELD else Theme.TEXT
		end,
	}
end

return TouchControls
