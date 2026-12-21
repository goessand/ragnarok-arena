--!strict
-- Armas (teclas 1, 2 e 3) e recarga da esquiva (Q), embaixo no centro. Dono: rk.
-- Mostra a arma na mão, apaga as armas que não estão no kit da rodada, avisa quando o machado
-- ficou no chão e mostra os itens de uso (hidromel, corno, runa) com a tecla e a quantidade.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KitConfig = require(ReplicatedStorage.Shared.Config.Kit)

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Weapons = {}

local SLOT_SIZE = 64
local SLOT_GAP = 8
local ORDER = { "Axe", "Bow", "Spear" }
local ITEM_SIZE = 46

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

	-- Itens de uso, à direita das armas
	type ItemSlot = { frame: Frame, count: TextLabel, stroke: UIStroke }
	local items: { [string]: ItemSlot } = {}
	for i, entry in Theme.ITEM_KEYS do
		local info = KitConfig.ITEMS[entry.item]
		local frame = Build.frame(
			root,
			"Item" .. entry.item,
			UDim2.fromOffset(ITEM_SIZE, ITEM_SIZE),
			UDim2.new(1, SLOT_GAP * 2 + (i - 1) * (ITEM_SIZE + SLOT_GAP / 2), 0, SLOT_SIZE - ITEM_SIZE)
		)
		Build.corner(frame, 6)
		local stroke = Build.stroke(frame, Theme.EDGE, 1, 0.7)
		local key = Build.label(frame, "Tecla", entry.key, UDim2.fromOffset(14, 14), UDim2.fromOffset(3, 1), 12, nil, Theme.FONT_NUMBER)
		key.TextColor3 = Theme.TEXT_MUTED
		local name = Build.label(frame, "Nome", if info ~= nil then info.label else entry.item, UDim2.new(1, -4, 0, 24), UDim2.new(0.5, 0, 0.5, 2), 10, Vector2.new(0.5, 0.5))
		name.TextWrapped = true
		local count = Build.label(frame, "Quantidade", "", UDim2.fromOffset(20, 14), UDim2.new(1, -3, 0, 1), 12, Vector2.new(1, 0), Theme.FONT_NUMBER)
		count.TextXAlignment = Enum.TextXAlignment.Right
		items[entry.item] = { frame = frame, count = count, stroke = stroke }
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
				local owned = weapon == "Axe" or (snapshot.kit[weapon] or 0) > 0
				slot.stroke.Transparency = if active then 0 else 0.7
				slot.stroke.Thickness = if active then 2 else 1
				slot.frame.BackgroundTransparency = if active then 0.15 elseif owned then Theme.PANEL_TRANSPARENCY else 0.75
				slot.name.TextColor3 = if active then Theme.EDGE else Theme.TEXT
				slot.name.TextTransparency = if owned then 0 else 0.6
			end

			for item, slot in items do
				local count = snapshot.kit[item] or 0
				slot.frame.Visible = count > 0
				slot.count.Text = if count > 1 then tostring(count) else ""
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
