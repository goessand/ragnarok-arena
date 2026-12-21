--!strict
-- Placar no topo: rodadas ganhas de cada time, rodada atual, fase e quem ainda está de pé. Dono: rk.

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Scoreboard = {}

local TEAM_WIDTH = 150
local CENTER_WIDTH = 140
local HEIGHT = 56
local PIP_SIZE = 8
local ALIVE_SIZE = 10

local STATE_LABELS: { [string]: string } = {
	Preparando = "Preparando",
	Combate = "Combate",
	Fim = "Fim da rodada",
}

export type Scoreboard = {
	update: (snapshot: State.Snapshot) -> (),
	setFighters: (fighters: { State.Fighter }) -> (),
}

type TeamBox = {
	score: TextLabel,
	stroke: UIStroke,
	pips: { Frame },
	alive: { Frame },
}

function Scoreboard.new(parent: Instance, roundsToWin: number, teamSize: number): Scoreboard
	local root = Build.group(
		parent,
		"Placar",
		UDim2.fromOffset(TEAM_WIDTH * 2 + CENTER_WIDTH, HEIGHT + 20),
		UDim2.new(0.5, 0, 0, Theme.EDGE_PADDING / 2),
		Vector2.new(0.5, 0)
	)

	local center = Build.frame(root, "Centro", UDim2.fromOffset(CENTER_WIDTH, HEIGHT), UDim2.fromOffset(TEAM_WIDTH, 0))
	Build.stroke(center, Theme.EDGE, 1, 0.5)
	local roundLabel = Build.label(center, "Rodada", "", UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 6), 20, nil, Theme.FONT_TITLE)
	roundLabel.TextColor3 = Theme.EDGE
	local stateLabel = Build.label(center, "Fase", "", UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 32), 13)
	stateLabel.TextColor3 = Theme.TEXT_MUTED

	local function teamBox(team: string, x: number, alignRight: boolean): TeamBox
		local box = Build.frame(root, team, UDim2.fromOffset(TEAM_WIDTH, HEIGHT), UDim2.fromOffset(x, 0))
		box.BackgroundColor3 = Theme.TEAM_COLORS[team]
		box.BackgroundTransparency = 0.25
		local stroke = Build.stroke(box, Theme.EDGE, 2, 1)

		local name = Build.label(box, "Nome", Theme.TEAM_LABELS[team], UDim2.new(1, -60, 0, 20), UDim2.fromOffset(0, 8), 16, nil, Theme.FONT_TITLE)
		local score = Build.label(box, "Pontos", "0", UDim2.fromOffset(50, HEIGHT), UDim2.fromOffset(0, 0), 34, nil, Theme.FONT_NUMBER)
		if alignRight then
			name.Position = UDim2.fromOffset(56, 8)
			name.TextXAlignment = Enum.TextXAlignment.Left
			score.Position = UDim2.fromOffset(6, 0)
		else
			name.Position = UDim2.fromOffset(4, 8)
			name.TextXAlignment = Enum.TextXAlignment.Right
			score.Position = UDim2.new(1, -56, 0, 0)
		end

		-- Lutadores de pé
		local alive: { Frame } = {}
		for i = 1, teamSize do
			local offset = (i - 1) * (ALIVE_SIZE + 4)
			local square = Build.frame(
				box,
				"Vivo" .. i,
				UDim2.fromOffset(ALIVE_SIZE, ALIVE_SIZE),
				if alignRight then UDim2.fromOffset(56 + offset, 34) else UDim2.new(1, -66 - offset, 0, 34),
				if alignRight then Vector2.zero else Vector2.new(1, 0)
			)
			square.BackgroundColor3 = Theme.TEXT
			square.BackgroundTransparency = 0
			Build.corner(square, 2)
			alive[i] = square
		end

		-- Rodadas ganhas, abaixo da caixa
		local pips: { Frame } = {}
		for i = 1, roundsToWin do
			local offset = (i - 1) * (PIP_SIZE + 4) + 6
			local pip = Build.frame(
				root,
				team .. "Rodada" .. i,
				UDim2.fromOffset(PIP_SIZE, PIP_SIZE),
				if alignRight then UDim2.fromOffset(x + offset, HEIGHT + 6) else UDim2.fromOffset(x + TEAM_WIDTH - offset, HEIGHT + 6),
				if alignRight then Vector2.zero else Vector2.new(1, 0)
			)
			pip.Rotation = 45
			Build.stroke(pip, Theme.EDGE, 1, 0.3)
			pips[i] = pip
		end

		return { score = score, stroke = stroke, pips = pips, alive = alive }
	end

	local boxes: { [string]: TeamBox } = {
		Corvos = teamBox("Corvos", 0, false),
		Lobos = teamBox("Lobos", TEAM_WIDTH + CENTER_WIDTH, true),
	}

	return {
		update = function(snapshot: State.Snapshot)
			root.Visible = snapshot.serverKind ~= "Lobby"
			roundLabel.Text = if snapshot.round > 0 then string.format("RODADA %d", snapshot.round) else "RAGNARÖK"
			local stateText = STATE_LABELS[snapshot.roundState] or "Esperando jogadores"
			local left = snapshot.phaseLeft
			if left ~= nil and STATE_LABELS[snapshot.roundState] ~= nil then
				local seconds = math.ceil(left)
				stateText = string.format("%s  %d:%02d", stateText, seconds // 60, seconds % 60)
			end
			stateLabel.Text = stateText
			stateLabel.TextColor3 = if snapshot.roundState == "Combate" and left ~= nil and left <= 10 then Theme.DANGER else Theme.TEXT_MUTED

			local scores: { [string]: number } = { Corvos = snapshot.scoreCorvos, Lobos = snapshot.scoreLobos }
			for team, box in boxes do
				local score = scores[team]
				box.score.Text = tostring(score)
				box.stroke.Transparency = if snapshot.team == team then 0.2 else 1
				for i, pip in box.pips do
					pip.BackgroundColor3 = if i <= score then Theme.EDGE else Theme.BAR_BACK
					pip.BackgroundTransparency = if i <= score then 0 else 0.4
				end
			end
		end,

		setFighters = function(fighters: { State.Fighter })
			local counts: { [string]: number } = { Corvos = 0, Lobos = 0 }
			for _, fighter in fighters do
				if fighter.alive and counts[fighter.team] ~= nil then
					counts[fighter.team] += 1
				end
			end
			for team, box in boxes do
				for i, square in box.alive do
					square.BackgroundTransparency = if i <= counts[team] then 0 else 0.8
				end
			end
		end,
	}
end

return Scoreboard
