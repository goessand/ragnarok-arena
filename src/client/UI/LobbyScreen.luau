--!strict
-- Tela do lobby: botão de jogar, busca de partida com tempo de espera e cancelar. Dono: rk.
-- Aparece só em servidor de lobby (workspace ServerKind == "Lobby"). Lê os atributos QueueState e
-- QueueSince do jogador e pede pelo remote Lobby_Queue; o servidor decide. Mostra também o rank e o
-- histórico do jogador (atributos Rating, MatchesPlayed, Wins e DataLoaded do Data).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LobbyRemotes = require(ReplicatedStorage.Shared.Remotes.Lobby)

local Shop = require(script.Parent.Parent.Shop)
local InventoryScreen = require(script.Parent.InventoryScreen)

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer

local LobbyScreen = {}

export type LobbyScreen = {
	update: (snapshot: State.Snapshot) -> (),
}

local MESSAGES: { [string]: string } = {
	Procurando = "Procurando partida",
	Encontrada = "Partida encontrada! Entrando...",
	Erro = "Não deu para entrar na fila. Tente de novo.",
}

function LobbyScreen.new(parent: Instance): LobbyScreen
	local root = Build.group(parent, "Lobby", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0))
	root.Visible = false

	local title = Build.label(root, "Titulo", "RAGNARÖK ARENA", UDim2.fromOffset(800, 80), UDim2.new(0.5, 0, 0, 40), 64, Vector2.new(0.5, 0), Theme.FONT_TITLE)
	title.TextColor3 = Theme.EDGE
	title.TextStrokeTransparency = 0.2
	local subtitle = Build.label(root, "Subtitulo", "3 contra 3  ·  machado, arco, lança e escudo", UDim2.fromOffset(800, 24), UDim2.new(0.5, 0, 0, 118), 18, Vector2.new(0.5, 0))
	subtitle.TextColor3 = Theme.TEXT_MUTED

	-- Rank e histórico, publicados pelo Data do João no Player (Rating, MatchesPlayed, Wins)
	local profile = Build.label(root, "Perfil", "", UDim2.fromOffset(800, 22), UDim2.new(0.5, 0, 0, 148), 17, Vector2.new(0.5, 0), Theme.FONT_NUMBER)
	profile.TextColor3 = Theme.EDGE

	-- Painel de baixo: botão principal e estado da fila
	local panel = Build.frame(root, "Painel", UDim2.fromOffset(420, 120), UDim2.new(0.5, 0, 1, -Theme.EDGE_PADDING * 2), Vector2.new(0.5, 1))
	Build.corner(panel, 8)
	Build.stroke(panel, Theme.EDGE, 2, 0.3)

	local status = Build.label(panel, "Estado", "", UDim2.new(1, -24, 0, 24), UDim2.fromOffset(12, 10), 18)
	local detail = Build.label(panel, "Detalhe", "", UDim2.new(1, -24, 0, 16), UDim2.fromOffset(12, 34), 13)
	detail.TextColor3 = Theme.TEXT_MUTED

	-- Modal solta o mouse enquanto o lobby está na tela
	local button = Instance.new("TextButton")
	button.Name = "Jogar"
	button.Size = UDim2.new(1, -24, 0, 50)
	button.Position = UDim2.new(0, 12, 1, -12)
	button.AnchorPoint = Vector2.new(0, 1)
	button.BackgroundColor3 = Theme.EDGE
	button.BorderSizePixel = 0
	button.Font = Theme.FONT_TITLE
	button.TextSize = 28
	button.TextColor3 = Theme.PANEL
	button.Modal = true
	button.Parent = panel
	Build.corner(button, 6)

	-- Botões da loja e do inventário, acima do painel
	local function sideButton(name: string, text: string, offsetX: number, onClick: () -> ())
		local sb = Instance.new("TextButton")
		sb.Name = name
		sb.Text = text
		sb.Size = UDim2.fromOffset(200, 40)
		sb.Position = UDim2.new(0.5, offsetX, 1, -Theme.EDGE_PADDING * 2 - 132)
		sb.AnchorPoint = Vector2.new(0.5, 1)
		sb.BackgroundColor3 = Theme.PANEL
		sb.BackgroundTransparency = 0.1
		sb.BorderSizePixel = 0
		sb.Font = Theme.FONT_TITLE
		sb.TextSize = 22
		sb.TextColor3 = Theme.EDGE
		sb.Parent = root
		Build.corner(sb, 6)
		Build.stroke(sb, Theme.EDGE, 1, 0.3)
		sb.Activated:Connect(function()
			onClick()
		end)
	end
	sideButton("Loja", "LOJA", -105, function()
		if InventoryScreen.isOpen() then
			InventoryScreen.toggle()
		end
		Shop.toggle()
	end)
	sideButton("Inventario", "INVENTÁRIO", 105, function()
		if Shop.isOpen() then
			Shop.toggle()
		end
		InventoryScreen.toggle()
	end)

	local searching = false
	button.Activated:Connect(function()
		LobbyRemotes.Queue:FireServer({ kind = if searching then "leave" else "join" })
	end)

	return {
		update = function(snapshot: State.Snapshot)
			root.Visible = snapshot.serverKind == "Lobby"
			if not root.Visible then
				return
			end

			local rating = player:GetAttribute("Rating")
			if player:GetAttribute("DataLoaded") == true and typeof(rating) == "number" then
				local matches = player:GetAttribute("MatchesPlayed")
				local wins = player:GetAttribute("Wins")
				profile.Text = string.format(
					"Rank %d   ·   %d partidas   ·   %d vitórias",
					math.floor(rating + 0.5),
					if typeof(matches) == "number" then matches else 0,
					if typeof(wins) == "number" then wins else 0
				)
			else
				profile.Text = "Carregando seu perfil..."
			end

			local queueState = player:GetAttribute("QueueState")
			local state = if typeof(queueState) == "string" then queueState else "Parado"
			searching = state == "Procurando"

			if searching then
				local since = player:GetAttribute("QueueSince")
				local waited = if typeof(since) == "number" then math.max(workspace:GetServerTimeNow() - since, 0) else 0
				status.Text = string.format("%s  %d:%02d", MESSAGES.Procurando, math.floor(waited / 60), math.floor(waited % 60))
				detail.Text = "Depois de um tempo a partida completa com bots (fora da ranqueada)"
				button.Text = "CANCELAR"
				button.BackgroundColor3 = Theme.PANEL
				button.TextColor3 = Theme.TEXT
				button.Active = true
			elseif state == "Encontrada" then
				status.Text = MESSAGES.Encontrada
				detail.Text = ""
				button.Text = "..."
				button.Active = false
			else
				status.Text = MESSAGES[state] or "Pronto para a batalha?"
				detail.Text = "Fila global: você joga com gente de rank parecido"
				button.Text = "JOGAR"
				button.BackgroundColor3 = Theme.EDGE
				button.TextColor3 = Theme.PANEL
				button.Active = true
			end
		end,
	}
end

return LobbyScreen
