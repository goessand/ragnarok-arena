--!strict
-- Mira no centro da tela e carga do clique (atributo Charge do LocalPlayer). Dono: rk.
-- Os quatro traços fecham enquanto a carga sobe. Machado e lança mostram quando a carga
-- já passou do mínimo para virar arremesso.

local TweenService = game:GetService("TweenService")

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Crosshair = {}

local GAP_OPEN = 14 -- distância dos traços ao centro sem carga, em pixels
local GAP_CLOSED = 5
local TICK_LENGTH = 8

export type Crosshair = {
	update: (snapshot: State.Snapshot) -> (),
	hitMarker: (kind: string) -> (), -- "hit", "backstab" ou "block"
}

local HIT_MARKER_TIME = 0.25

local THROWABLE: { [string]: boolean } = { Axe = true, Spear = true }

function Crosshair.new(parent: Instance): Crosshair
	local root = Build.group(parent, "Mira", UDim2.fromOffset(120, 120), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))

	local dot = Build.frame(root, "Ponto", UDim2.fromOffset(4, 4), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	dot.BackgroundColor3 = Theme.TEXT
	dot.BackgroundTransparency = 0
	Build.corner(dot, 2)
	Build.stroke(dot, Color3.new(0, 0, 0), 1, 0.5)

	-- Traços: cima, baixo, esquerda, direita
	local directions = { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) }
	local ticks: { Frame } = {}
	for i, direction in directions do
		local vertical = direction.X == 0
		local tick = Build.frame(
			root,
			"Traco" .. i,
			if vertical then UDim2.fromOffset(2, TICK_LENGTH) else UDim2.fromOffset(TICK_LENGTH, 2),
			UDim2.fromScale(0.5, 0.5),
			Vector2.new(0.5, 0.5)
		)
		tick.BackgroundColor3 = Theme.TEXT
		tick.BackgroundTransparency = 0.1
		Build.stroke(tick, Color3.new(0, 0, 0), 1, 0.6)
		ticks[i] = tick
	end

	-- Barra de carga com marca no mínimo para arremesso
	local charge = Build.bar(root, "Carga", UDim2.fromOffset(64, 5), UDim2.new(0.5, 0, 0.5, 24), Theme.CHARGE, Vector2.new(0.5, 0))
	local mark = Instance.new("Frame")
	mark.Name = "MinimoArremesso"
	mark.Size = UDim2.new(0, 2, 1, 0)
	mark.BackgroundColor3 = Theme.TEXT
	mark.BorderSizePixel = 0
	mark.ZIndex = 3
	mark.Parent = charge.back
	local hint = Build.label(root, "Dica", "", UDim2.fromOffset(120, 16), UDim2.new(0.5, 0, 0.5, 32), 12, Vector2.new(0.5, 0))

	-- Marcador de acerto: um X em volta do centro quando o meu golpe acerta
	local marks: { Frame } = {}
	for i, angle in { 45, 135, 225, 315 } do
		local radians = math.rad(angle)
		local marker = Build.frame(
			root,
			"Acerto" .. i,
			UDim2.fromOffset(2, 9),
			UDim2.new(0.5, math.cos(radians) * 11, 0.5, math.sin(radians) * 11),
			Vector2.new(0.5, 0.5)
		)
		marker.Rotation = angle + 90
		marker.BackgroundColor3 = Theme.TEXT
		marker.BackgroundTransparency = 1
		marks[i] = marker
	end
	local markInfo = TweenInfo.new(HIT_MARKER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	return {
		hitMarker = function(kind: string)
			local color = if kind == "backstab" then Theme.DANGER elseif kind == "block" then Theme.SHIELD else Theme.TEXT
			for _, marker in marks do
				marker.BackgroundColor3 = color
				marker.BackgroundTransparency = 0
				TweenService:Create(marker, markInfo, { BackgroundTransparency = 1 }):Play()
			end
		end,

		update = function(snapshot: State.Snapshot)
			root.Visible = snapshot.hasCharacter and not snapshot.downed
			if not root.Visible then
				return
			end

			local amount = snapshot.charge
			local gap = GAP_OPEN + (GAP_CLOSED - GAP_OPEN) * amount
			local color = if amount > 0 then Theme.CHARGE else Theme.TEXT
			for i, direction in directions do
				local tick = ticks[i]
				tick.Position = UDim2.new(0.5, direction.X * (gap + TICK_LENGTH / 2), 0.5, direction.Y * (gap + TICK_LENGTH / 2))
				tick.BackgroundColor3 = color
			end

			local throwable = THROWABLE[snapshot.weapon] == true
			charge.back.Visible = amount > 0
			charge.set(amount)
			mark.Visible = throwable
			mark.Position = UDim2.fromScale(snapshot.chargeThreshold, 0)

			if amount <= 0 then
				hint.Text = ""
			elseif snapshot.weapon == "Bow" then
				hint.Text = if amount >= 1 then "TIRO MÁXIMO" else "tensionando"
			elseif throwable and snapshot.weapon == "Axe" and not snapshot.axeInHand then
				hint.Text = ""
			elseif throwable then
				hint.Text = if amount >= snapshot.chargeThreshold then "ARREMESSO" else "golpe"
			end
			hint.TextColor3 = if amount >= 1 then Theme.CHARGE else Theme.TEXT
		end,
	}
end

return Crosshair
