--!strict
-- Partida: monta os times (jogadores + bots), roda as rodadas e conta o placar. Dono: João.
-- Versão do protótipo (etapa 1): sem compra de kit, sem nevasca e sem reerguer aliado (etapa 2).
--
-- API pública:
--   Match.start()
--
-- Publica no workspace os atributos Round, ScoreCorvos, ScoreLobos e RoundState (ver CLAUDE.md).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MatchConfig = require(Shared.Config.Match)
local Types = require(Shared.Types)
local Combat = require(script.Parent.Combat)
local Bots = require(script.Parent.Bots)
local TestArena = require(script.TestArena)

type TeamName = Types.TeamName
type RoundState = Types.RoundState

local Match = {}

local TEAMS: { TeamName } = { "Corvos", "Lobos" }
local OTHER: { [TeamName]: TeamName } = { Corvos = "Lobos", Lobos = "Corvos" }

local arena: TestArena.Arena
local roster: { [TeamName]: { Model } } = { Corvos = {}, Lobos = {} }
local score: { [TeamName]: number } = { Corvos = 0, Lobos = 0 }

local function setState(state: RoundState)
	workspace:SetAttribute("RoundState", state)
end

local function publishScore(round: number)
	workspace:SetAttribute("Round", round)
	workspace:SetAttribute("ScoreCorvos", score.Corvos)
	workspace:SetAttribute("ScoreLobos", score.Lobos)
end

-- Divide os jogadores entre os times, equilibrando, e completa com bots.
local function buildTeams()
	Bots.clear()
	roster = { Corvos = {}, Lobos = {} }
	local humans: { [TeamName]: number } = { Corvos = 0, Lobos = 0 }

	for _, player in Players:GetPlayers() do
		local team: TeamName = if humans.Corvos <= humans.Lobos then "Corvos" else "Lobos"
		if humans[team] >= MatchConfig.TEAM_SIZE then
			continue -- partida cheia: fica de fora até a próxima rodada
		end
		local slot = humans[team] + 1
		humans[team] = slot
		player:LoadCharacterAsync()
		local character = player.Character
		if character ~= nil then
			character:PivotTo(arena.spawns[team][slot])
			Combat.register(character, team, player)
			table.insert(roster[team], character)
		end
	end

	for _, team in TEAMS do
		for slot = humans[team] + 1, MatchConfig.TEAM_SIZE do
			local bot = Bots.spawn(team, arena.spawns[team][slot], nil)
			table.insert(roster[team], bot)
		end
	end
end

local function aliveCount(team: TeamName): number
	local count = 0
	for _, character in roster[team] do
		if Combat.isAlive(character) then
			count += 1
		end
	end
	return count
end

local function totalHealth(team: TeamName): number
	local total = 0
	for _, character in roster[team] do
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil and Combat.isAlive(character) then
			total += humanoid.Health
		end
	end
	return total
end

local function playRound(round: number): TeamName?
	setState("Preparando")
	publishScore(round)
	buildTeams()
	task.wait(MatchConfig.PREPARE_TIME)

	setState("Combate")
	local deadline = os.clock() + MatchConfig.ROUND_TIME
	while os.clock() < deadline do
		for _, team in TEAMS do
			if aliveCount(team) == 0 then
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

local function runMatches()
	while true do
		score = { Corvos = 0, Lobos = 0 }
		local round = 0
		while score.Corvos < MatchConfig.ROUNDS_TO_WIN and score.Lobos < MatchConfig.ROUNDS_TO_WIN do
			round += 1
			local winner = playRound(round)
			if winner ~= nil then
				score[winner] += 1
			end
			publishScore(round)
			setState("Fim")
			task.wait(MatchConfig.END_ROUND_TIME)
		end
		task.wait(MatchConfig.END_MATCH_TIME)
	end
end

function Match.start()
	Players.CharacterAutoLoads = false
	arena = TestArena.build()
	-- Espera o primeiro jogador entrar (no Studio, quem apertou Play).
	if #Players:GetPlayers() == 0 then
		Players.PlayerAdded:Wait()
	end
	task.spawn(runMatches)
end

return Match
