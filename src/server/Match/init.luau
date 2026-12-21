--!strict
-- Partida: monta os times (jogadores + bots), roda as rodadas e conta o placar. Dono: João.
-- Etapa 2: compra de kit por pontos na fase "Preparando", nevasca e time que não tem ninguém de pé perde.
--
-- Etapa 3: só roda no servidor de partida (Matchmaking.isMatchServer, do rk). Pega os times de
-- Matchmaking.getMatchInfo(), grava partida e rank no Data e devolve todos com Matchmaking.returnToLobby.
--
-- API pública:
--   Match.start()
--
-- Publica no workspace: Round, ScoreCorvos, ScoreLobos, RoundState, PhaseEndsAt, PointsCorvos, PointsLobos.
-- Publica no personagem (via Combat): Kit, Downed, ReviveProgress.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local KitConfig = require(Shared.Config.Kit)
local MatchConfig = require(Shared.Config.Match)
local MatchRemotes = require(Shared.Remotes.Match)
local Types = require(Shared.Types)
local Combat = require(script.Parent.Combat)
local Bots = require(script.Parent.Bots)
local Data = require(script.Parent.Data)
local Rank = require(script.Parent.Data.Rank)
local Matchmaking = require(script.Parent.Matchmaking)
local Progression = require(script.Parent.Progression)
local Storm = require(script.Storm)
local Worlds = require(script.Parent.Worlds)

type TeamName = Types.TeamName
type RoundState = Types.RoundState

local Match = {}

local TEAMS: { TeamName } = { "Corvos", "Lobos" }
local OTHER: { [TeamName]: TeamName } = { Corvos = "Lobos", Lobos = "Corvos" }

local arena: Worlds.Arena
local mapName: string
local roster: { [TeamName]: { Model } } = { Corvos = {}, Lobos = {} }
local score: { [TeamName]: number } = { Corvos = 0, Lobos = 0 }
local lossStreak: { [TeamName]: number } = { Corvos = 0, Lobos = 0 }
local points: { [TeamName]: number } = { Corvos = 0, Lobos = 0 }
local purchases: { [Model]: { string } } = {} -- itens comprados por personagem nesta rodada
local roundState: RoundState = "Preparando"
local playerTeams: { [Player]: TeamName } = {} -- time de cada jogador humano nesta partida

local matchInfo: Matchmaking.MatchInfo? = nil -- nil no Studio: times divididos aqui mesmo

local function assignedTeam(player: Player): TeamName?
	local info = matchInfo
	if info == nil then
		return nil
	end
	if table.find(info.teams.Corvos, player.UserId) ~= nil then
		return "Corvos"
	elseif table.find(info.teams.Lobos, player.UserId) ~= nil then
		return "Lobos"
	end
	return nil
end

-- duration = segundos até a fase acabar (publica PhaseEndsAt para o relógio do HUD).
local function setState(state: RoundState, duration: number)
	roundState = state
	workspace:SetAttribute("PhaseEndsAt", workspace:GetServerTimeNow() + duration)
	workspace:SetAttribute("RoundState", state)
end

local function publishScore(round: number)
	workspace:SetAttribute("Round", round)
	workspace:SetAttribute("ScoreCorvos", score.Corvos)
	workspace:SetAttribute("ScoreLobos", score.Lobos)
end

local function publishPoints()
	workspace:SetAttribute("PointsCorvos", points.Corvos)
	workspace:SetAttribute("PointsLobos", points.Lobos)
end

local function arenaCenter(): Vector3
	local sum = Vector3.zero
	local count = 0
	for _, team in TEAMS do
		for _, cframe in arena.spawns[team] do
			sum += cframe.Position
			count += 1
		end
	end
	local center = sum / math.max(count, 1)
	return Vector3.new(center.X, 0, center.Z)
end

---------------------------------------------------------------------------
-- Kit
---------------------------------------------------------------------------

local function countOf(list: { string }, item: string): number
	local count = 0
	for _, name in list do
		if name == item then
			count += 1
		end
	end
	return count
end

local function tryBuy(character: Model, item: string): boolean
	local team = Combat.getTeam(character)
	local info = KitConfig.ITEMS[item]
	local list = purchases[character]
	if team == nil or info == nil or list == nil then
		return false
	end
	if points[team] < info.cost or countOf(list, item) >= info.maxPerPlayer then
		return false
	end
	points[team] -= info.cost
	table.insert(list, item)
	Combat.setKit(character, list)
	publishPoints()
	return true
end

local function trySell(character: Model, item: string): boolean
	local team = Combat.getTeam(character)
	local info = KitConfig.ITEMS[item]
	local list = purchases[character]
	if team == nil or info == nil or list == nil then
		return false
	end
	local index = table.find(list, item)
	if index == nil then
		return false
	end
	table.remove(list, index)
	points[team] += info.cost
	Combat.setKit(character, list)
	publishPoints()
	return true
end

local function onKitRequest(player: Player, request: unknown)
	if roundState ~= "Preparando" or typeof(request) ~= "table" then
		return
	end
	local character = player.Character
	if character == nil or purchases[character] == nil then
		return
	end
	local data = request :: { [string]: unknown }
	local item = data.item
	if typeof(item) ~= "string" or KitConfig.ITEMS[item :: string] == nil then
		return
	end
	if data.kind == "buy" then
		tryBuy(character, item :: string)
	elseif data.kind == "sell" then
		trySell(character, item :: string)
	end
end

-- No fim da compra: quem não comprou nada (jogador ausente e bots) leva o kit padrão da vaga,
-- e os bots gastam o que sobrar.
local function finishShopping()
	for _, team in TEAMS do
		for slot, character in roster[team] do
			local list = purchases[character]
			if list ~= nil and #list == 0 then
				local loadout = KitConfig.DEFAULT_LOADOUTS[(slot - 1) % #KitConfig.DEFAULT_LOADOUTS + 1]
				for _, item in loadout do
					tryBuy(character, item)
				end
			end
		end
		for _, character in roster[team] do
			if character:GetAttribute("IsBot") == true then
				local bought = true
				while bought do
					bought = tryBuy(character, KitConfig.BOT_EXTRA_ITEM)
				end
			end
		end
	end
end

-- Bônus de nível e relíquia de cada jogador, conforme o kit que levou (bots não têm).
local function applyProgression()
	local ranked = matchInfo ~= nil and matchInfo.ranked
	for _, team in TEAMS do
		for _, character in roster[team] do
			local player = Players:GetPlayerFromCharacter(character)
			if player ~= nil then
				Combat.setModifiers(character, Progression.modifiersFor(player, ranked, purchases[character] or {}))
			end
		end
	end
end

---------------------------------------------------------------------------
-- Rodadas
---------------------------------------------------------------------------

-- Divide os jogadores entre os times, equilibrando, e completa com bots.
local function buildTeams()
	Bots.clear()
	Combat.clearWorld()
	roster = { Corvos = {}, Lobos = {} }
	purchases = {}
	local humans: { [TeamName]: number } = { Corvos = 0, Lobos = 0 }

	for _, player in Players:GetPlayers() do
		local team: TeamName
		if matchInfo ~= nil then
			local assigned = assignedTeam(player)
			if assigned == nil then
				continue -- não faz parte desta partida
			end
			team = assigned
		else
			team = playerTeams[player] or (if humans.Corvos <= humans.Lobos then "Corvos" else "Lobos")
		end
		if humans[team] >= MatchConfig.TEAM_SIZE then
			continue -- partida cheia: fica de fora até a próxima rodada
		end
		playerTeams[player] = team
		local slot = humans[team] + 1
		humans[team] = slot
		player:LoadCharacterAsync()
		local character = player.Character
		if character ~= nil then
			character:PivotTo(arena.spawns[team][slot])
			Combat.register(character, team, player)
			table.insert(roster[team], character)
			purchases[character] = {}
		end
	end

	for _, team in TEAMS do
		for slot = humans[team] + 1, MatchConfig.TEAM_SIZE do
			local bot = Bots.spawn(team, arena.spawns[team][slot], nil)
			table.insert(roster[team], bot)
			purchases[bot] = {}
		end
	end
end

local function standingCount(team: TeamName): number
	local count = 0
	for _, character in roster[team] do
		if Combat.isStanding(character) then
			count += 1
		end
	end
	return count
end

local function totalHealth(team: TeamName): number
	local total = 0
	for _, character in roster[team] do
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil and Combat.isStanding(character) then
			total += humanoid.Health
		end
	end
	return total
end

local function playRound(round: number): TeamName?
	publishScore(round)
	setState("Preparando", MatchConfig.PREPARE_TIME)
	Storm.stop()
	for _, team in TEAMS do
		local bonus = 0
		if lossStreak[team] >= 2 then
			bonus = KitConfig.LOSS_STREAK_BONUS
		elseif lossStreak[team] == 1 then
			bonus = KitConfig.LOSS_BONUS
		end
		points[team] = KitConfig.TEAM_POINTS + bonus
	end
	publishPoints()
	Combat.setEnabled(false)
	buildTeams()
	task.wait(MatchConfig.PREPARE_TIME)
	finishShopping()
	applyProgression()

	setState("Combate", MatchConfig.ROUND_TIME)
	Combat.setEnabled(true)
	local startedAt = os.clock()
	local stormStarted = false
	while os.clock() - startedAt < MatchConfig.ROUND_TIME do
		if not stormStarted and os.clock() - startedAt >= MatchConfig.Storm.START_AFTER then
			stormStarted = true
			Storm.begin(arenaCenter())
		end
		for _, team in TEAMS do
			if standingCount(team) == 0 then
				return OTHER[team]
			end
		end
		task.wait(0.25)
	end

	-- Tempo acabou: vence quem tiver mais vida somada.
	local corvos, lobos = totalHealth("Corvos"), totalHealth("Lobos")
	if corvos == lobos then
		return nil
	end
	return if corvos > lobos then "Corvos" else "Lobos"
end

-- Grava partida e rank de cada humano. Rank só muda na ranqueada.
local function finishMatch(winner: TeamName)
	local ranks: { [TeamName]: { number } } = { Corvos = {}, Lobos = {} }
	for player, team in playerTeams do
		if player.Parent == Players then
			table.insert(ranks[team], Data.getRank(player))
		end
	end
	local winDelta, loseDelta = 0, 0
	if matchInfo ~= nil and matchInfo.ranked then
		winDelta, loseDelta = Rank.delta(ranks[winner], ranks[OTHER[winner]])
	end
	for player, team in playerTeams do
		if player.Parent == Players then
			local won = team == winner
			Data.recordMatch(player, won, if won then winDelta else loseDelta)
			Progression.rewardMatch(player, won)
		end
	end
end

-- No servidor da partida, espera os jogadores listados pelo matchmaker (ou o tempo acabar).
local function waitForPlayers()
	local info = matchInfo
	if info == nil then
		return
	end
	local expected = #info.teams.Corvos + #info.teams.Lobos
	local startedAt = os.clock()
	while os.clock() - startedAt < MatchConfig.WAIT_FOR_PLAYERS_TIME do
		local arrived = 0
		for _, player in Players:GetPlayers() do
			if assignedTeam(player) ~= nil then
				arrived += 1
			end
		end
		if arrived >= expected then
			return
		end
		task.wait(0.5)
	end
end

local function runMatches()
	while true do
		score = { Corvos = 0, Lobos = 0 }
		lossStreak = { Corvos = 0, Lobos = 0 }
		local round = 0
		while score.Corvos < MatchConfig.ROUNDS_TO_WIN and score.Lobos < MatchConfig.ROUNDS_TO_WIN do
			round += 1
			local winner = playRound(round)
			Storm.stop()
			if winner ~= nil then
				score[winner] += 1
				lossStreak[winner] = 0
				lossStreak[OTHER[winner]] += 1
			end
			publishScore(round)
			local matchOver = score.Corvos >= MatchConfig.ROUNDS_TO_WIN or score.Lobos >= MatchConfig.ROUNDS_TO_WIN
			setState("Fim", MatchConfig.END_ROUND_TIME + (if matchOver then MatchConfig.END_MATCH_TIME else 0))
			task.wait(MatchConfig.END_ROUND_TIME)
		end
		local winner: TeamName = if score.Corvos >= MatchConfig.ROUNDS_TO_WIN then "Corvos" else "Lobos"
		finishMatch(winner)
		task.wait(MatchConfig.END_MATCH_TIME)
		if matchInfo ~= nil then
			Matchmaking.returnToLobby(Players:GetPlayers())
			return
		end
		playerTeams = {}
		-- No Studio as partidas se repetem no mesmo servidor: troca de mapa a cada uma.
		mapName = Worlds.random(mapName)
		arena = Worlds.build(mapName)
	end
end

function Match.start()
	if not Matchmaking.isMatchServer() then
		return -- servidor de lobby: quem cuida é o Lobby do rk
	end
	Players.CharacterAutoLoads = false
	-- O template vazio do Studio vem com um Baseplate que atravessaria o mapa.
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil then
		baseplate:Destroy()
	end
	mapName = Worlds.random(nil)
	arena = Worlds.build(mapName)
	MatchRemotes.Kit.OnServerEvent:Connect(onKitRequest)
	-- Não trava o init.server: o resto (sistemas do rk) inicia logo em seguida.
	task.spawn(function()
		-- Espera o primeiro jogador entrar (no Studio, quem apertou Play).
		if #Players:GetPlayers() == 0 then
			Players.PlayerAdded:Wait()
		end
		matchInfo = Matchmaking.getMatchInfo() -- pode esperar alguns segundos; nil no Studio
		waitForPlayers()
		for _, player in Players:GetPlayers() do
			Data.waitFor(player, 10)
		end
		runMatches()
	end)
end

return Match
