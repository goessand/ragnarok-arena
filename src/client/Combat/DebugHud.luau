--!strict
-- HUD PROVISÓRIO para testar o combate. Dono: João.
-- O HUD de verdade é do rk, em src/client/UI, lendo os atributos listados no CLAUDE.md.
-- Quando ele existir, tire a chamada DebugHud.start de src/client/Combat/init.luau.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local DebugHud = {}

local WEAPON_NAMES: { [string]: string } = { Axe = "Machado", Bow = "Arco", Spear = "Lança" }

local function label(parent: Instance, name: string, position: UDim2, size: UDim2, anchor: Vector2): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Position = position
	text.Size = size
	text.AnchorPoint = anchor
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.TextSize = 18
	text.Parent = parent
	return text
end

local function num(value: unknown): number
	return if typeof(value) == "number" then value else 0
end

function DebugHud.start(getCharge: () -> number)
	local gui = Instance.new("ScreenGui")
	gui.Name = "DebugHudCombate"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")

	local crosshair = label(gui, "Mira", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(20, 20), Vector2.new(0.5, 0.5))
	crosshair.Text = "+"
	crosshair.TextSize = 24

	local chargeBack = Instance.new("Frame")
	chargeBack.AnchorPoint = Vector2.new(0.5, 0)
	chargeBack.Position = UDim2.new(0.5, 0, 0.5, 18)
	chargeBack.Size = UDim2.fromOffset(60, 5)
	chargeBack.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	chargeBack.BackgroundTransparency = 0.4
	chargeBack.BorderSizePixel = 0
	chargeBack.Parent = gui
	local chargeFill = Instance.new("Frame")
	chargeFill.Size = UDim2.fromScale(0, 1)
	chargeFill.BackgroundColor3 = Color3.fromRGB(255, 190, 80)
	chargeFill.BorderSizePixel = 0
	chargeFill.Parent = chargeBack

	local status = label(gui, "Status", UDim2.new(0, 16, 1, -16), UDim2.fromOffset(520, 80), Vector2.new(0, 1))
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextYAlignment = Enum.TextYAlignment.Bottom

	local scoreboard = label(gui, "Placar", UDim2.new(0.5, 0, 0, 12), UDim2.fromOffset(420, 30), Vector2.new(0.5, 0))
	scoreboard.TextSize = 22

	local help = label(gui, "Ajuda", UDim2.new(1, -16, 1, -16), UDim2.fromOffset(460, 100), Vector2.new(1, 1))
	help.TextSize = 14
	help.TextXAlignment = Enum.TextXAlignment.Right
	help.TextYAlignment = Enum.TextYAlignment.Bottom
	help.Text = "1 Machado  2 Arco  3 Lança  |  E hidromel  F corno  R runa\nClique: golpe  |  Segure e solte: arremesso ou tiro\nBotão direito: escudo  |  Q: esquiva  |  Ctrl: soltar mouse\nSem tela de compra ainda: o kit padrão da vaga é comprado sozinho"

	RunService.RenderStepped:Connect(function()
		local charge = getCharge()
		chargeBack.Visible = charge > 0
		chargeFill.Size = UDim2.fromScale(charge, 1)

		local round = num(workspace:GetAttribute("Round"))
		local state = workspace:GetAttribute("RoundState") or "-"
		local storm = ""
		if workspace:GetAttribute("StormActive") == true then
			storm = string.format("   |   Nevasca: raio %d", math.floor(num(workspace:GetAttribute("StormRadius"))))
		end
		scoreboard.Text = string.format(
			"Corvos %d  x  %d Lobos   |   Rodada %d (%s)   |   Pontos %d x %d%s",
			num(workspace:GetAttribute("ScoreCorvos")),
			num(workspace:GetAttribute("ScoreLobos")),
			round,
			tostring(state),
			num(workspace:GetAttribute("PointsCorvos")),
			num(workspace:GetAttribute("PointsLobos")),
			storm
		)

		local character = player.Character
		local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
		if character == nil or humanoid == nil then
			status.Text = "Esperando a próxima rodada..."
			return
		end
		local weapon = character:GetAttribute("Weapon")
		local dodgeReadyAt = character:GetAttribute("DodgeReadyAt")
		local dodgeLeft = if typeof(dodgeReadyAt) == "number" then dodgeReadyAt - workspace:GetServerTimeNow() else 0
		if character:GetAttribute("Downed") == true then
			status.Text = string.format(
				"CAÍDO: fique perto de um aliado para ser reerguido (%d%%)",
				math.floor(num(character:GetAttribute("ReviveProgress")) * 100)
			)
			return
		end
		status.Text = string.format(
			"Time %s  |  Vida %d  |  Estamina %d  |  Kit: %s\nArma: %s  |  Machado: %s  |  Esquiva: %s%s",
			tostring(character:GetAttribute("Team") or "-"),
			math.floor(humanoid.Health + 0.5),
			num(character:GetAttribute("Stamina")),
			tostring(character:GetAttribute("Kit") or "-"),
			WEAPON_NAMES[tostring(weapon)] or "-",
			if character:GetAttribute("AxeInHand") == false then "no chão (vá buscar)" else "na mão",
			if dodgeLeft > 0 then string.format("%.1f s", dodgeLeft) else "pronta",
			if character:GetAttribute("Blocking") == true then "  |  ESCUDO" else ""
		)
	end)
end

return DebugHud
