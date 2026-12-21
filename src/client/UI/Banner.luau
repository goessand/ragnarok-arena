--!strict
-- Aviso grande no meio da tela quando a fase da rodada muda. Dono: rk.
-- "Rodada 3" na preparação, "Lutem!" no combate e quem venceu no fim (comparando o placar).

local TweenService = game:GetService("TweenService")

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Banner = {}

local SHOW_TIME = 2.2
local FADE_TIME = 0.35

export type Banner = {
	update: (snapshot: State.Snapshot) -> (),
}

function Banner.new(parent: Instance): Banner
	local root = Build.group(parent, "Aviso", UDim2.fromOffset(700, 110), UDim2.fromScale(0.5, 0.18), Vector2.new(0.5, 0.5))
	local title = Build.label(root, "Titulo", "", UDim2.new(1, 0, 0, 64), UDim2.fromOffset(0, 0), 56, nil, Theme.FONT_TITLE)
	title.TextStrokeTransparency = 0.2
	local subtitle = Build.label(root, "Subtitulo", "", UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, 66), 22)
	root.Visible = false

	local lastState = ""
	local lastScores = { Corvos = 0, Lobos = 0 }
	local showId = 0

	local fadeInfo = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local function show(text: string, sub: string, color: Color3)
		showId += 1
		local id = showId
		title.Text = text
		title.TextColor3 = color
		subtitle.Text = sub
		title.TextTransparency = 1
		subtitle.TextTransparency = 1
		root.Visible = true
		TweenService:Create(title, fadeInfo, { TextTransparency = 0 }):Play()
		TweenService:Create(subtitle, fadeInfo, { TextTransparency = 0 }):Play()
		task.delay(SHOW_TIME, function()
			if id ~= showId then
				return
			end
			TweenService:Create(title, fadeInfo, { TextTransparency = 1 }):Play()
			TweenService:Create(subtitle, fadeInfo, { TextTransparency = 1 }):Play()
			task.delay(FADE_TIME, function()
				if id == showId then
					root.Visible = false
				end
			end)
		end)
	end

	return {
		update = function(snapshot: State.Snapshot)
			local scores = { Corvos = snapshot.scoreCorvos, Lobos = snapshot.scoreLobos }
			if snapshot.roundState == lastState then
				-- O servidor publica a fase antes do número da rodada: acompanha a troca.
				if lastState == "Preparando" and root.Visible then
					title.Text = string.format("RODADA %d", snapshot.round)
				end
				return
			end
			lastState = snapshot.roundState

			if snapshot.roundState == "Preparando" then
				show(string.format("RODADA %d", snapshot.round), "Prepare-se", Theme.EDGE)
			elseif snapshot.roundState == "Combate" then
				show("LUTEM!", "", Theme.TEXT)
			elseif snapshot.roundState == "Fim" then
				local winner: string? = nil
				if scores.Corvos > lastScores.Corvos then
					winner = "Corvos"
				elseif scores.Lobos > lastScores.Lobos then
					winner = "Lobos"
				end
				if winner == nil then
					show("EMPATE", "Ninguém leva a rodada", Theme.TEXT_MUTED)
				else
					local matchOver = scores[winner] >= snapshot.roundsToWin
					local mine = snapshot.team == winner
					local text = if matchOver
						then (if mine then "VITÓRIA!" else "DERROTA")
						else Theme.TEAM_LABELS[winner] .. " VENCEM"
					local sub = if matchOver
						then string.format("%s levam a partida", Theme.TEAM_LABELS[winner])
						else string.format("%d x %d", scores.Corvos, scores.Lobos)
					show(text, sub, Theme.TEAM_COLORS[winner])
				end
			end
			-- O placar zera numa partida nova; guardar sempre o último visto.
			lastScores = scores
		end,
	}
end

return Banner
