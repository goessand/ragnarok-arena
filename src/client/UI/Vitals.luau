--!strict
-- Vida e estamina, no canto de baixo à esquerda. Dono: rk.
-- A barra de vida tem um rastro claro que desce devagar, para mostrar quanto dano você levou.

local UserInputService = game:GetService("UserInputService")

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Vitals = {}

local WIDTH = 320
local TRAIL_SPEED = 0.6 -- fração da barra por segundo

export type Vitals = {
	update: (snapshot: State.Snapshot, dt: number) -> (),
}

local TOUCH_TOP = 110 -- abaixo dos botões do Roblox no topo da tela

function Vitals.new(parent: Instance): Vitals
	local panel = Build.frame(
		parent,
		"Vitais",
		UDim2.fromOffset(WIDTH, 78),
		-- No toque o canto de baixo à esquerda é do analógico do Roblox: a vida sobe para baixo da barra do topo
		if UserInputService.TouchEnabled then UDim2.new(0, Theme.EDGE_PADDING, 0, TOUCH_TOP) else UDim2.new(0, Theme.EDGE_PADDING, 1, -Theme.EDGE_PADDING),
		if UserInputService.TouchEnabled then Vector2.zero else Vector2.new(0, 1)
	)
	Build.corner(panel, 6)
	local edge = Build.stroke(panel, Theme.EDGE, 1, 0.6)

	local teamLabel = Build.label(panel, "Time", "", UDim2.fromOffset(WIDTH - 20, 18), UDim2.fromOffset(10, 6), 14, nil, Theme.FONT_TITLE)
	teamLabel.TextXAlignment = Enum.TextXAlignment.Left

	local shieldLabel = Build.label(panel, "Escudo", "", UDim2.fromOffset(160, 18), UDim2.new(1, -10, 0, 6), 13, Vector2.new(1, 0))
	shieldLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- Vida: fundo, rastro e preenchimento
	local health = Build.bar(panel, "Vida", UDim2.fromOffset(WIDTH - 20, 20), UDim2.fromOffset(10, 28), Theme.HEALTH)
	local trail = Instance.new("Frame")
	trail.Name = "Rastro"
	trail.Size = UDim2.fromScale(1, 1)
	trail.BackgroundColor3 = Theme.HEALTH_TRAIL
	trail.BackgroundTransparency = 0.3
	trail.BorderSizePixel = 0
	trail.ZIndex = 1
	trail.Parent = health.back
	health.fill.ZIndex = 2
	local healthText = Build.label(health.back, "Numero", "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 15, nil, Theme.FONT_NUMBER)
	healthText.ZIndex = 3

	-- Estamina
	local stamina = Build.bar(panel, "Estamina", UDim2.fromOffset(WIDTH - 20, 10), UDim2.fromOffset(10, 56), Theme.STAMINA)

	local trailFraction = 1
	local pulse = 0

	return {
		update = function(snapshot: State.Snapshot, dt: number)
			panel.Visible = snapshot.hasCharacter or snapshot.downed
			if not panel.Visible then
				trailFraction = 1
				return
			end

			local team = snapshot.team or ""
			teamLabel.Text = Theme.TEAM_LABELS[team] or ""
			teamLabel.TextColor3 = Theme.TEAM_COLORS[team] or Theme.TEXT

			local fraction = math.clamp(snapshot.health / snapshot.maxHealth, 0, 1)
			health.set(fraction)
			if trailFraction < fraction then
				trailFraction = fraction -- curou: o rastro acompanha na hora
			else
				trailFraction = math.max(fraction, trailFraction - TRAIL_SPEED * dt)
			end
			trail.Size = UDim2.fromScale(trailFraction, 1)
			healthText.Text = tostring(math.ceil(snapshot.health))

			if fraction <= Theme.LOW_HEALTH and fraction > 0 then
				pulse += dt * 6
				health.fill.BackgroundColor3 = Theme.HEALTH:Lerp(Theme.HEALTH_LOW, (math.sin(pulse) + 1) / 2)
				edge.Color = Theme.DANGER
			else
				pulse = 0
				health.fill.BackgroundColor3 = Theme.HEALTH
				edge.Color = Theme.EDGE
			end

			local staminaFraction = math.clamp(snapshot.stamina / snapshot.staminaMax, 0, 1)
			stamina.set(staminaFraction)
			stamina.fill.BackgroundColor3 = if staminaFraction <= 0 then Theme.STAMINA_EMPTY else Theme.STAMINA

			if snapshot.stamina <= 0 then
				shieldLabel.Text = "GUARDA QUEBRADA"
				shieldLabel.TextColor3 = Theme.DANGER
			elseif snapshot.blocking then
				shieldLabel.Text = "ESCUDO ERGUIDO"
				shieldLabel.TextColor3 = Theme.SHIELD
			else
				shieldLabel.Text = ""
			end
		end,
	}
end

return Vitals
