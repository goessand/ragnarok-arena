--!strict
-- Vida dos aliados, no canto de cima à esquerda. Dono: rk.
-- Aliado caído (atributo Downed, etapa 2) aparece com o progresso para reerguer.

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Allies = {}

local WIDTH = 200
local ROW_HEIGHT = 34
local MAX_ROWS = 5

export type Allies = {
	setFighters: (fighters: { State.Fighter }, myTeam: string?) -> (),
}

type Row = {
	frame: Frame,
	name: TextLabel,
	bar: Build.Bar,
	status: TextLabel,
}

function Allies.new(parent: Instance): Allies
	local root = Build.group(
		parent,
		"Aliados",
		UDim2.fromOffset(WIDTH, ROW_HEIGHT * MAX_ROWS),
		UDim2.fromOffset(Theme.EDGE_PADDING, Theme.EDGE_PADDING)
	)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root

	local rows: { Row } = {}
	for i = 1, MAX_ROWS do
		local frame = Build.frame(root, "Aliado" .. i, UDim2.fromOffset(WIDTH, ROW_HEIGHT - 4), UDim2.fromOffset(0, 0))
		frame.LayoutOrder = i
		frame.Visible = false
		Build.corner(frame, 4)
		local name = Build.label(frame, "Nome", "", UDim2.new(1, -70, 0, 14), UDim2.fromOffset(8, 2), 12)
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local status = Build.label(frame, "Estado", "", UDim2.fromOffset(60, 14), UDim2.new(1, -8, 0, 2), 11, Vector2.new(1, 0))
		status.TextXAlignment = Enum.TextXAlignment.Right
		local bar = Build.bar(frame, "Vida", UDim2.new(1, -16, 0, 8), UDim2.fromOffset(8, 18), Theme.HEALTH)
		rows[i] = { frame = frame, name = name, bar = bar, status = status }
	end

	return {
		setFighters = function(fighters: { State.Fighter }, myTeam: string?)
			local index = 0
			if myTeam ~= nil then
				for _, fighter in fighters do
					if fighter.team ~= myTeam or fighter.isMe or index >= MAX_ROWS then
						continue
					end
					index += 1
					local row = rows[index]
					row.frame.Visible = true
					row.name.Text = fighter.name
					row.name.TextTransparency = if fighter.alive then 0 else 0.5
					if fighter.downed then
						row.bar.set(fighter.reviveProgress)
						row.bar.fill.BackgroundColor3 = Theme.EDGE
						row.status.Text = "CAÍDO"
						row.status.TextColor3 = Theme.DANGER
					elseif fighter.health <= 0 then
						row.bar.set(0)
						row.status.Text = "fora"
						row.status.TextColor3 = Theme.TEXT_MUTED
					else
						local fraction = fighter.health / fighter.maxHealth
						row.bar.set(fraction)
						row.bar.fill.BackgroundColor3 = if fraction <= Theme.LOW_HEALTH then Theme.HEALTH_LOW else Theme.HEALTH
						row.status.Text = tostring(math.ceil(fighter.health))
						row.status.TextColor3 = Theme.TEXT_MUTED
					end
				end
			end
			for i = index + 1, MAX_ROWS do
				rows[i].frame.Visible = false
			end
		end,
	}
end

return Allies
