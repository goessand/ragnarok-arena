--!strict
-- Avisos de situação: dano levado (borda vermelha), fora da nevasca, caído esperando ajuda
-- e "esperando a próxima rodada" quando você está fora da luta. Dono: rk.

local TweenService = game:GetService("TweenService")

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Alerts = {}

local FLASH_TIME = 0.45
local EDGE_THICKNESS = 0.12 -- fração da tela

export type Alerts = {
	update: (snapshot: State.Snapshot, dt: number) -> (),
	flashDamage: (blocked: boolean) -> (),
}

function Alerts.new(parent: Instance): Alerts
	-- Borda de dano: quatro faixas com degradê que somem para o centro
	local vignette = Build.group(parent, "BordaDano", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0))
	vignette.ZIndex = 0
	local edges: { Frame } = {}
	type Side = { size: UDim2, position: UDim2, rotation: number }
	local sides: { Side } = {
		{ size = UDim2.new(1, 0, EDGE_THICKNESS, 0), position = UDim2.fromScale(0, 0), rotation = 90 },
		{ size = UDim2.new(1, 0, EDGE_THICKNESS, 0), position = UDim2.fromScale(0, 1 - EDGE_THICKNESS), rotation = -90 },
		{ size = UDim2.new(EDGE_THICKNESS, 0, 1, 0), position = UDim2.fromScale(0, 0), rotation = 0 },
		{ size = UDim2.new(EDGE_THICKNESS, 0, 1, 0), position = UDim2.fromScale(1 - EDGE_THICKNESS, 0), rotation = 180 },
	}
	for i, side in sides do
		local frame = Build.frame(vignette, "Borda" .. i, side.size, side.position)
		frame.BackgroundColor3 = Theme.DANGER
		frame.BackgroundTransparency = 1
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = side.rotation
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Parent = frame
		edges[i] = frame
	end

	local message = Build.label(parent, "Mensagem", "", UDim2.fromOffset(600, 30), UDim2.new(0.5, 0, 1, -150), 22, Vector2.new(0.5, 1), Theme.FONT_TITLE)
	local progress = Build.bar(parent, "Reerguer", UDim2.fromOffset(240, 8), UDim2.new(0.5, 0, 1, -136), Theme.EDGE, Vector2.new(0.5, 1))

	local flashInfo = TweenInfo.new(FLASH_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local stormPulse = 0

	return {
		flashDamage = function(blocked: boolean)
			for _, frame in edges do
				frame.BackgroundColor3 = if blocked then Theme.SHIELD else Theme.DANGER
				frame.BackgroundTransparency = if blocked then 0.6 else 0.25
				TweenService:Create(frame, flashInfo, { BackgroundTransparency = 1 }):Play()
			end
		end,

		update = function(snapshot: State.Snapshot, dt: number)
			progress.back.Visible = false
			if snapshot.downed then
				message.Text = "CAÍDO! Fique perto de um aliado para ser reerguido"
				message.TextColor3 = Theme.DANGER
				progress.back.Visible = true
				progress.set(snapshot.reviveProgress)
			elseif snapshot.hasCharacter and snapshot.outsideStorm then
				stormPulse += dt * 5
				message.Text = "FORA DO CÍRCULO! A nevasca está te congelando"
				message.TextColor3 = Theme.STORM:Lerp(Theme.TEXT, (math.sin(stormPulse) + 1) / 2)
			elseif not snapshot.hasCharacter and snapshot.roundState == "Combate" then
				message.Text = "Você caiu. Esperando a próxima rodada..."
				message.TextColor3 = Theme.TEXT_MUTED
			else
				message.Text = ""
				stormPulse = 0
			end
		end,
	}
end

return Alerts
