--!strict
-- Armas (teclas 1, 2 e 3) e recarga da esquiva (Q), embaixo no centro. Dono: rk.
-- Mostra a arma na mão e avisa quando o machado ficou no chão depois de arremessado.

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Weapons = {}

local SLOT_SIZE = 64
local SLOT_GAP = 8
local ORDER = { "Axe", "Bow", "Spear" }

export type Weapons = {
	update: (snapshot: State.Snapshot) -> (),
}

type Slot = {
	frame: Frame,
	stroke: UIStroke,
	name: TextLabel,
	warning: TextLabel,
}

function Weapons.new(parent: Instance): Weapons
	local width = #ORDER * SLOT_SIZE + (#ORDER - 1) * SLOT_GAP
	local root = Build.group(
		parent,
		"Armas",
		UDim2.fromOffset(width, SLOT_SIZE + 26),
		UDim2.new(0.5, 0, 1, -Theme.EDGE_PADDING),
		Vector2.new(0.5, 1)
	)

	local slots: { [string]: Slot } = {}
	for i, weapon in ORDER do
		local frame = Build.frame(root, weapon, UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE), UDim2.fromOffset((i - 1) * (SLOT_SIZE + SLOT_GAP), 0))
		Build.corner(frame, 6)
		local stroke = Build.stroke(frame, Theme.EDGE, 1, 0.7)

		local key = Build.label(frame, "Tecla", tostring(i), UDim2.fromOffset(16, 16), UDim2.fromOffset(4, 2), 13, nil, Theme.FONT_NUMBER)
		key.TextColor3 = Theme.TEXT_MUTED
		local name = Build.label(frame, "Nome", Theme.WEAPON_LABELS[weapon] or weapon, UDim2.new(1, -4, 0, 20), UDim2.new(0.5, 0, 0.5, 4), 14, Vector2.new(0.5, 0.5), Theme.FONT_TITLE)
		local warning = Build.label(frame, "Aviso", "", UDim2.new(1, -4, 0, 14), UDim2.new(0.5, 0, 1, -4), 10, Vector2.new(0.5, 1))
		warning.TextColor3 = Theme.DANGER

		slots[weapon] = { frame = frame, stroke = stroke, name = name, warning = warning }
	end

	-- Esquiva
	local dodge = Build.bar(root, "Esquiva", UDim2.new(1, 0, 0, 6), UDim2.new(0, 0, 1, -6), Theme.SHIELD)
	local dodgeLabel = Build.label(root, "EsquivaTexto", "", UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 1, -8), 12, Vector2.new(0, 1))

	return {
		update = function(snapshot: State.Snapshot)
			root.Visible = snapshot.hasCharacter and not snapshot.downed
			if not root.Visible then
				return
			end

			for weapon, slot in slots do
				local active = snapshot.weapon == weapon
				slot.stroke.Transparency = if active then 0 else 0.7
				slot.stroke.Thickness = if active then 2 else 1
				slot.frame.BackgroundTransparency = if active then 0.15 else Theme.PANEL_TRANSPARENCY
				slot.name.TextColor3 = if active then Theme.EDGE else Theme.TEXT
			end

			local axe = slots.Axe
			if not snapshot.axeInHand then
				axe.warning.Text = "NO CHÃO"
				axe.name.TextTransparency = 0.5
			else
				axe.warning.Text = ""
				axe.name.TextTransparency = 0
			end

			if snapshot.dodgeLeft > 0 then
				dodge.set(1 - snapshot.dodgeLeft / snapshot.dodgeCooldown)
				dodge.fill.BackgroundColor3 = Theme.TEXT_MUTED
				dodgeLabel.Text = string.format("Q  esquiva em %.1f s", snapshot.dodgeLeft)
				dodgeLabel.TextColor3 = Theme.TEXT_MUTED
			else
				dodge.set(1)
				dodge.fill.BackgroundColor3 = Theme.SHIELD
				dodgeLabel.Text = "Q  esquiva pronta"
				dodgeLabel.TextColor3 = Theme.TEXT
			end
		end,
	}
end

return Weapons
