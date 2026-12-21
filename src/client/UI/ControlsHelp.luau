--!strict
-- Painel "Como jogar" com os controles, mostrado na compra de kit da 1ª rodada de cada partida. Dono: rk.
-- Versão teclado e mouse, ou versão toque (UserInputService.TouchEnabled sem teclado).
-- Some sozinho quando o combate começa, ou ao tocar em ENTENDI.

local UserInputService = game:GetService("UserInputService")

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

export type ControlsHelp = {
	update: (snapshot: State.Snapshot) -> (),
}

local ControlsHelp = {}

local KEYBOARD_LINES = {
	{ "Clique", "Golpe rápido" },
	{ "Segurar o clique", "Carregar e arremessar" },
	{ "Botão direito", "Erguer o escudo" },
	{ "Q", "Esquivar" },
	{ "Shift", "Correr (gasta estamina)" },
	{ "C", "Deslizar" },
	{ "1  2  3", "Machado, Arco, Lança (se estiverem no kit)" },
	{ "E  F  R", "Hidromel, Corno, Runa" },
	{ "Ctrl", "Soltar o mouse" },
}

local TOUCH_LINES = {
	{ "ATACAR", "Tocar = golpe rápido; segurar = carregar e arremessar" },
	{ "ESCUDO", "Segurar para bloquear de frente" },
	{ "ESQUIVA", "Pulo rápido para o lado em que você anda" },
	{ "CORRER / DESLIZAR", "Correr gasta estamina; deslizar no meio da corrida" },
	{ "Armas e itens", "Botões acima, à direita (só os do seu kit)" },
	{ "Mira", "Arraste o dedo para girar; a mira puxa para o inimigo perto do centro" },
}

function ControlsHelp.new(parent: Instance): ControlsHelp
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local lines = if touch then TOUCH_LINES else KEYBOARD_LINES
	local rowHeight = 24
	local height = 70 + #lines * rowHeight + 50

	-- Fora do centro, para não cobrir a compra de kit. No toque vai à esquerda (a direita é dos botões).
	local width = if touch then 400 else 520
	local panel = if touch
		then Build.frame(parent, "ComoJogar", UDim2.fromOffset(width, height), UDim2.new(0, Theme.EDGE_PADDING, 0.55, 0), Vector2.new(0, 0.5))
		else Build.frame(parent, "ComoJogar", UDim2.fromOffset(width, height), UDim2.new(1, -Theme.EDGE_PADDING, 0.5, 0), Vector2.new(1, 0.5))
	panel.Visible = false
	Build.corner(panel, 8)
	Build.stroke(panel, Theme.EDGE, 2, 0.3)
	local title = Build.label(panel, "Titulo", "COMO JOGAR", UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 10), 24, nil, Theme.FONT_TITLE)
	title.TextColor3 = Theme.EDGE
	for index, line in lines do
		local y = 50 + (index - 1) * rowHeight
		local key = Build.label(panel, "Tecla" .. index, line[1], UDim2.fromOffset(if touch then 150 else 170, rowHeight), UDim2.fromOffset(14, y), if touch then 13 else 15, nil, Theme.FONT_NUMBER)
		key.TextXAlignment = Enum.TextXAlignment.Left
		key.TextColor3 = Theme.EDGE
		local what = Build.label(panel, "Acao" .. index, line[2], UDim2.new(1, if touch then -180 else -200, 0, rowHeight), UDim2.fromOffset(if touch then 170 else 190, y), if touch then 12 else 14)
		what.TextXAlignment = Enum.TextXAlignment.Left
		what.TextWrapped = true
	end

	local ok = Instance.new("TextButton")
	ok.Name = "Entendi"
	ok.Text = "ENTENDI"
	ok.Size = UDim2.fromOffset(140, 34)
	ok.Position = UDim2.new(0.5, 0, 1, -10)
	ok.AnchorPoint = Vector2.new(0.5, 1)
	ok.BackgroundColor3 = Theme.EDGE
	ok.BorderSizePixel = 0
	ok.Font = Theme.FONT_TITLE
	ok.TextSize = 18
	ok.TextColor3 = Theme.PANEL
	ok.Parent = panel
	Build.corner(ok, 6)

	-- Fechado nesta partida? Volta a aparecer quando outra partida começar (rodada 1 de novo).
	local dismissedRound1 = false
	ok.Activated:Connect(function()
		dismissedRound1 = true
		panel.Visible = false
	end)

	return {
		update = function(snapshot)
			if snapshot.round ~= 1 then
				dismissedRound1 = false
			end
			panel.Visible = not dismissedRound1
				and snapshot.serverKind ~= "Lobby"
				and snapshot.round == 1
				and snapshot.roundState == "Preparando"
		end,
	}
end

return ControlsHelp
