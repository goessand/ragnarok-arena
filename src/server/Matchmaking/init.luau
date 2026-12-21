--!strict
-- Fila global entre todos os servidores (MemoryStore) e partidas em servidor reservado. Dono: rk.
--
-- Como funciona:
--   - Servidor público = lobby. Servidor reservado (criado pelo matchmaker) = partida.
--   - Cada lobby grava os seus jogadores na fila "FilaGlobal". Um lobby por vez é o líder (trava com
--     validade) e monta as partidas: reserva um servidor, grava a partida em "Partidas" e a vaga de cada
--     jogador em "Atribuicoes". Cada lobby procura as vagas dos seus jogadores e teleporta.
--   - A partida lê quem joga em qual time com getMatchInfo(). No fim, returnToLobby() leva todos de volta.
--
-- API pública:
--   Matchmaking.start()
--   Matchmaking.serverKind(): "Lobby" | "Match"
--   Matchmaking.isMatchServer(): boolean
--   Matchmaking.join(player: Player): boolean          -- entra na fila (só no lobby)
--   Matchmaking.leave(player: Player)
--   Matchmaking.getMatchInfo(): MatchInfo?            -- no servidor de partida; nil no Studio ou sem dados. Pode esperar.
--   Matchmaking.returnToLobby(players: { Player })    -- teleporta de volta para um lobby
--
-- Publica: workspace ServerKind ("Lobby" | "Match"); no jogador (Player) QueueState e QueueSince.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local MatchmakingConfig = require(ReplicatedStorage.Shared.Config.Matchmaking)
local Matchmaker = require(script.Matchmaker)

type Entry = Matchmaker.Entry

export type ServerKind = "Lobby" | "Match"

export type MatchInfo = {
	matchId: string,
	ranked: boolean, -- falso quando a partida tem bots
	createdAt: number, -- os.time()
	teams: {
		Corvos: { number }, -- UserIds
		Lobos: { number },
	},
	ratings: { [string]: number }, -- UserId (texto) -> rank na hora da fila
}

type Assignment = {
	matchId: string,
	accessCode: string,
}

-- Estados publicados no atributo QueueState do jogador
local STATE_IDLE = "Parado"
local STATE_SEARCHING = "Procurando"
local STATE_FOUND = "Encontrada"
local STATE_ERROR = "Erro"

local Matchmaking = {}

local isStudio = RunService:IsStudio()
-- Lugar não publicado (arquivo aberto no Studio) não tem MemoryStore: GetSortedMap dá erro e derrubaria o
-- servidor inteiro ao carregar este módulo. Nesse caso usa um mapa que falha em cada chamada; todas as
-- chamadas já ficam dentro de pcall, então a fila só mostra "Erro" e o resto do jogo roda.
local function sortedMap(name: string): MemoryStoreSortedMap
	local ok, map = pcall(function()
		return MemoryStoreService:GetSortedMap(name)
	end)
	if ok then
		return map
	end
	warn("[Matchmaking] MemoryStore indisponível (publique o lugar para usar a fila):", map)
	local function unavailable(): any
		error("MemoryStore indisponível")
	end
	return (setmetatable({}, {
		__index = function()
			return unavailable
		end,
	}) :: any) :: MemoryStoreSortedMap
end

local queueMap = sortedMap("FilaGlobal")
local assignmentMap = sortedMap("Atribuicoes")
local matchMap = sortedMap("Partidas")
local leaderMap = sortedMap("LiderDaFila")

local queued: { [Player]: Entry } = {}
local lastRequestAt: { [Player]: number } = {}
local cachedMatchInfo: MatchInfo? = nil
local started = false

local function warnf(format: string, ...: any)
	warn("[Matchmaking] " .. string.format(format, ...))
end

local function setState(player: Player, state: string)
	player:SetAttribute("QueueState", state)
	if state == STATE_SEARCHING then
		player:SetAttribute("QueueSince", workspace:GetServerTimeNow())
	elseif state == STATE_IDLE then
		player:SetAttribute("QueueSince", nil)
	end
end

-- Espera o Data do João publicar o perfil (atributo DataLoaded), para a fila usar o rank de verdade.
local function waitForData(player: Player)
	local deadline = os.clock() + MatchmakingConfig.WAIT_FOR_DATA
	while player.Parent ~= nil and player:GetAttribute("DataLoaded") ~= true and os.clock() < deadline do
		task.wait(0.25)
	end
end

local function ratingOf(player: Player): number
	local rating = player:GetAttribute("Rating")
	if typeof(rating) == "number" and rating == rating and math.abs(rating) ~= math.huge then
		return rating
	end
	return MatchmakingConfig.DEFAULT_RATING
end

function Matchmaking.serverKind(): ServerKind
	if isStudio then
		return if MatchmakingConfig.STUDIO_SERVER_KIND == "Lobby" then "Lobby" else "Match"
	end
	if game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0 then
		return "Match"
	end
	return "Lobby"
end

function Matchmaking.isMatchServer(): boolean
	return Matchmaking.serverKind() == "Match"
end

---------------------------------------------------------------------------
-- Fila (lado do lobby)
---------------------------------------------------------------------------

local function writeEntry(entry: Entry): boolean
	local ok, err = pcall(function()
		queueMap:SetAsync(tostring(entry.userId), entry, MatchmakingConfig.QUEUE_ENTRY_TTL, entry.joinedAt)
	end)
	if not ok then
		warnf("não consegui gravar na fila: %s", tostring(err))
	end
	return ok
end

local function removeEntry(userId: number)
	local ok, err = pcall(function()
		queueMap:RemoveAsync(tostring(userId))
	end)
	if not ok then
		warnf("não consegui tirar da fila: %s", tostring(err))
	end
end

-- No Studio não existe servidor reservado: finge que achou partida e volta ao estado parado.
local function fakeStudioMatch(player: Player)
	task.delay(MatchmakingConfig.STUDIO_FAKE_MATCH_AFTER, function()
		if queued[player] == nil then
			return
		end
		queued[player] = nil
		setState(player, STATE_FOUND)
		task.wait(2)
		if player.Parent ~= nil then
			warnf("Studio: partida simulada para %s (sem teleporte)", player.Name)
			setState(player, STATE_IDLE)
		end
	end)
end

function Matchmaking.join(player: Player): boolean
	if Matchmaking.serverKind() ~= "Lobby" or queued[player] ~= nil then
		return false
	end
	local now = os.clock()
	if now - (lastRequestAt[player] or -math.huge) < MatchmakingConfig.JOIN_COOLDOWN then
		return false
	end
	lastRequestAt[player] = now

	local entry: Entry = {
		userId = player.UserId,
		rating = ratingOf(player),
		joinedAt = os.time(),
		jobId = game.JobId,
	}
	queued[player] = entry
	setState(player, STATE_SEARCHING)

	if isStudio then
		fakeStudioMatch(player)
		return true
	end
	task.spawn(function()
		waitForData(player)
		if queued[player] ~= entry then
			return -- saiu da fila enquanto esperava
		end
		entry.rating = ratingOf(player)
		if not writeEntry(entry) and queued[player] == entry then
			queued[player] = nil
			setState(player, STATE_ERROR)
			task.wait(3)
			if player.Parent ~= nil and queued[player] == nil then
				setState(player, STATE_IDLE)
			end
		end
	end)
	return true
end

function Matchmaking.leave(player: Player)
	local entry = queued[player]
	if entry == nil then
		return
	end
	local now = os.clock()
	if now - (lastRequestAt[player] or -math.huge) < MatchmakingConfig.JOIN_COOLDOWN then
		return
	end
	lastRequestAt[player] = now
	queued[player] = nil
	if player.Parent ~= nil then
		setState(player, STATE_IDLE)
	end
	if not isStudio then
		task.spawn(removeEntry, entry.userId)
	end
end

-- Renova as entradas para não expirarem enquanto o jogador espera.
local function refreshLoop()
	while true do
		task.wait(MatchmakingConfig.QUEUE_REFRESH)
		for _, entry in queued do
			writeEntry(entry)
		end
	end
end

local function teleportGroup(players: { Player }, assignment: Assignment)
	for attempt = 1, MatchmakingConfig.TELEPORT_RETRIES do
		local ok, err = pcall(function()
			TeleportService:TeleportToPrivateServer(game.PlaceId, assignment.accessCode, players, nil, { matchId = assignment.matchId })
		end)
		if ok then
			return
		end
		warnf("teleporte falhou (tentativa %d): %s", attempt, tostring(err))
		task.wait(attempt * 2)
	end
	for _, player in players do
		if player.Parent ~= nil then
			setState(player, STATE_ERROR)
		end
	end
end

-- Procura vaga para os jogadores deste servidor que estão na fila.
local function assignmentLoop()
	while true do
		task.wait(MatchmakingConfig.ASSIGNMENT_POLL)
		local byCode: { [string]: { players: { Player }, assignment: Assignment } } = {}
		for player, entry in queued do
			local ok, value = pcall(function()
				return assignmentMap:GetAsync(tostring(entry.userId))
			end)
			if ok and typeof(value) == "table" and typeof(value.accessCode) == "string" then
				local assignment = value :: Assignment
				queued[player] = nil
				pcall(function()
					assignmentMap:RemoveAsync(tostring(entry.userId))
				end)
				setState(player, STATE_FOUND)
				local group = byCode[assignment.accessCode]
				if group == nil then
					group = { players = {}, assignment = assignment }
					byCode[assignment.accessCode] = group
				end
				table.insert(group.players, player)
			end
		end
		for _, group in byCode do
			task.spawn(teleportGroup, group.players, group.assignment)
		end
	end
end

---------------------------------------------------------------------------
-- Matchmaker (só o lobby líder)
---------------------------------------------------------------------------

local function tryLead(): boolean
	local ok, result = pcall(function()
		return leaderMap:UpdateAsync("matchmaker", function(current: any): any
			if current == nil or current == game.JobId then
				return game.JobId
			end
			return nil -- outro servidor lidera: não muda nada
		end, MatchmakingConfig.LEADER_TTL)
	end)
	return ok and result == game.JobId
end

local function readQueue(): { Entry }
	local ok, items = pcall(function()
		return queueMap:GetRangeAsync(Enum.SortDirection.Ascending, MatchmakingConfig.QUEUE_READ_LIMIT)
	end)
	local entries: { Entry } = {}
	if not ok or typeof(items) ~= "table" then
		return entries
	end
	for _, item in items :: { any } do
		local value = item.value
		if
			typeof(value) == "table"
			and typeof(value.userId) == "number"
			and typeof(value.rating) == "number"
			and typeof(value.joinedAt) == "number"
		then
			table.insert(entries, value :: Entry)
		end
	end
	return entries
end

local function userIds(list: { Entry }): { number }
	local ids = {}
	for _, entry in list do
		table.insert(ids, entry.userId)
	end
	return ids
end

local function createMatch(group: Matchmaker.Group)
	local okReserve, accessCode, privateServerId = pcall(function()
		return TeleportService:ReserveServer(game.PlaceId)
	end)
	if not okReserve then
		warnf("não consegui reservar servidor: %s", tostring(accessCode))
		return
	end

	local ratings: { [string]: number } = {}
	for _, entry in group.players do
		ratings[tostring(entry.userId)] = entry.rating
	end
	local info: MatchInfo = {
		matchId = HttpService:GenerateGUID(false),
		ranked = not group.withBots,
		createdAt = os.time(),
		teams = { Corvos = userIds(group.corvos), Lobos = userIds(group.lobos) },
		ratings = ratings,
	}

	local okSave, err = pcall(function()
		matchMap:SetAsync(privateServerId, info, MatchmakingConfig.MATCH_INFO_TTL)
	end)
	if not okSave then
		warnf("não consegui gravar a partida: %s", tostring(err))
		return
	end
	local assignment: Assignment = { matchId = info.matchId, accessCode = accessCode }
	for _, entry in group.players do
		pcall(function()
			assignmentMap:SetAsync(tostring(entry.userId), assignment, MatchmakingConfig.ASSIGNMENT_TTL)
		end)
		removeEntry(entry.userId)
	end
end

local function matchmakerLoop()
	while true do
		task.wait(MatchmakingConfig.MATCHMAKER_INTERVAL)
		if tryLead() then
			local groups = Matchmaker.build(readQueue(), os.time())
			for _, group in groups do
				createMatch(group)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Servidor de partida
---------------------------------------------------------------------------

function Matchmaking.getMatchInfo(): MatchInfo?
	if cachedMatchInfo ~= nil then
		return cachedMatchInfo
	end
	if isStudio or not Matchmaking.isMatchServer() then
		return nil
	end
	for attempt = 1, 5 do
		local ok, value = pcall(function()
			return matchMap:GetAsync(game.PrivateServerId)
		end)
		if ok and typeof(value) == "table" then
			cachedMatchInfo = value :: MatchInfo
			return cachedMatchInfo
		end
		task.wait(attempt)
	end
	warnf("partida sem dados no MemoryStore (%s)", game.PrivateServerId)
	return nil
end

function Matchmaking.returnToLobby(players: { Player })
	if isStudio or #players == 0 then
		return
	end
	task.spawn(function()
		for attempt = 1, MatchmakingConfig.TELEPORT_RETRIES do
			local ok, err = pcall(function()
				TeleportService:TeleportAsync(game.PlaceId, players)
			end)
			if ok then
				return
			end
			warnf("volta ao lobby falhou (tentativa %d): %s", attempt, tostring(err))
			task.wait(attempt * 2)
		end
	end)
end

---------------------------------------------------------------------------

function Matchmaking.start()
	if started then
		return
	end
	started = true
	local kind = Matchmaking.serverKind()
	workspace:SetAttribute("ServerKind", kind)

	if kind ~= "Lobby" then
		return
	end

	Players.PlayerAdded:Connect(function(player: Player)
		setState(player, STATE_IDLE)
	end)
	for _, player in Players:GetPlayers() do
		setState(player, STATE_IDLE)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local entry = queued[player]
		queued[player] = nil
		lastRequestAt[player] = nil
		if entry ~= nil and not isStudio then
			task.spawn(removeEntry, entry.userId)
		end
	end)

	-- Se a teleportação falhar, o Roblox avisa aqui: o jogador volta para a fila.
	TeleportService.TeleportInitFailed:Connect(function(player: Player)
		if player.Parent ~= nil then
			setState(player, STATE_IDLE)
		end
	end)

	if not isStudio then
		task.spawn(refreshLoop)
		task.spawn(assignmentLoop)
		task.spawn(matchmakerLoop)
	end
end

return Matchmaking
