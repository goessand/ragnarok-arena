--!strict
-- Lê o estado do jogo que o servidor publica em atributos (lista no CLAUDE.md) e entrega
-- uma foto pronta para a interface desenhar. Dono: rk.
-- A interface só lê: nada aqui muda o jogo.
--
-- API pública:
--   State.read(): Snapshot
--   State.scanFighters(): { Fighter }   -- personagens com o atributo Team no workspace
--   State.parseKit(value): { [item]: quantidade }   -- lê o atributo Kit

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local MatchConfig = require(Shared.Config.Match)

local player = Players.LocalPlayer

export type Fighter = {
	model: Model,
	name: string,
	team: string,
	isBot: boolean,
	isMe: boolean,
	health: number,
	maxHealth: number,
	alive: boolean,
	downed: boolean,
	reviveProgress: number,
	kit: { [string]: number },
}

export type Snapshot = {
	-- Meu personagem
	hasCharacter: boolean,
	team: string?,
	health: number,
	maxHealth: number,
	stamina: number,
	staminaMax: number,
	blocking: boolean,
	axeInHand: boolean,
	weapon: string,
	dodgeLeft: number,
	dodgeCooldown: number,
	charge: number,
	chargeThreshold: number,
	downed: boolean,
	reviveProgress: number,
	kit: { [string]: number }, -- item de Config/Kit -> quantidade
	-- Partida
	round: number,
	roundState: string,
	scoreCorvos: number,
	scoreLobos: number,
	roundsToWin: number,
	phaseLeft: number?, -- segundos até a fase acabar (workspace PhaseEndsAt); nil se o servidor não publicar
	teamSize: number,
	serverKind: string, -- "Lobby" ou "Match" (workspace ServerKind); vazio antes do servidor publicar
	teamPoints: number, -- pontos de kit que sobram para o meu time
	-- Nevasca (etapa 2; fica desligada enquanto o servidor não publicar)
	stormActive: boolean,
	outsideStorm: boolean,
}

local State = {}

local function num(value: unknown, default: number): number
	if typeof(value) == "number" and value == value then
		return value
	end
	return default
end

local function bool(value: unknown, default: boolean): boolean
	if typeof(value) == "boolean" then
		return value
	end
	return default
end

local function str(value: unknown, default: string): string
	if typeof(value) == "string" then
		return value
	end
	return default
end

-- "Bow,Mead,Mead" -> { Bow = 1, Mead = 2 }
function State.parseKit(value: unknown): { [string]: number }
	local counts: { [string]: number } = {}
	if typeof(value) ~= "string" then
		return counts
	end
	for _, item in string.split(value, ",") do
		local name = string.gsub(item, "%s", "")
		if name ~= "" then
			counts[name] = (counts[name] or 0) + 1
		end
	end
	return counts
end

local function humanoidOf(model: Model): Humanoid?
	return model:FindFirstChildOfClass("Humanoid")
end

function State.scanFighters(): { Fighter }
	local list: { Fighter } = {}
	local mine = player.Character
	for _, child in workspace:GetChildren() do
		if not child:IsA("Model") then
			continue
		end
		local team = child:GetAttribute("Team")
		local humanoid = humanoidOf(child)
		if typeof(team) ~= "string" or humanoid == nil then
			continue
		end
		local downed = bool(child:GetAttribute("Downed"), false)
		table.insert(list, {
			model = child,
			name = if humanoid.DisplayName ~= "" then humanoid.DisplayName else child.Name,
			team = team,
			isBot = bool(child:GetAttribute("IsBot"), false),
			isMe = child == mine,
			health = humanoid.Health,
			maxHealth = math.max(humanoid.MaxHealth, 1),
			alive = humanoid.Health > 0 and not downed,
			downed = downed,
			reviveProgress = math.clamp(num(child:GetAttribute("ReviveProgress"), 0), 0, 1),
			kit = State.parseKit(child:GetAttribute("Kit")),
		})
	end
	table.sort(list, function(a: Fighter, b: Fighter): boolean
		return a.name < b.name
	end)
	return list
end

function State.read(): Snapshot
	local character = player.Character
	local humanoid = if character ~= nil then humanoidOf(character) else nil
	local hasCharacter = character ~= nil and humanoid ~= nil and character:GetAttribute("Team") ~= nil

	local snapshot: Snapshot = {
		hasCharacter = false,
		team = nil,
		health = 0,
		maxHealth = CombatConfig.MAX_HEALTH,
		stamina = 0,
		staminaMax = CombatConfig.Stamina.max,
		blocking = false,
		axeInHand = true,
		weapon = "Axe",
		dodgeLeft = 0,
		dodgeCooldown = CombatConfig.Dodge.cooldown,
		charge = math.clamp(num(player:GetAttribute("Charge"), 0), 0, 1),
		chargeThreshold = CombatConfig.CHARGE_THROW_THRESHOLD,
		downed = false,
		reviveProgress = 0,
		kit = {},
		round = num(workspace:GetAttribute("Round"), 0),
		roundState = str(workspace:GetAttribute("RoundState"), ""),
		scoreCorvos = num(workspace:GetAttribute("ScoreCorvos"), 0),
		scoreLobos = num(workspace:GetAttribute("ScoreLobos"), 0),
		roundsToWin = MatchConfig.ROUNDS_TO_WIN,
		phaseLeft = nil,
		teamSize = MatchConfig.TEAM_SIZE,
		serverKind = str(workspace:GetAttribute("ServerKind"), ""),
		teamPoints = 0,
		stormActive = bool(workspace:GetAttribute("StormActive"), false),
		outsideStorm = false,
	}

	local phaseEndsAt = workspace:GetAttribute("PhaseEndsAt")
	if typeof(phaseEndsAt) == "number" and phaseEndsAt == phaseEndsAt then
		snapshot.phaseLeft = math.max(phaseEndsAt - workspace:GetServerTimeNow(), 0)
	end

	if hasCharacter and character ~= nil and humanoid ~= nil then
		snapshot.hasCharacter = humanoid.Health > 0
		local team = str(character:GetAttribute("Team"), "")
		snapshot.team = team
		snapshot.health = math.max(humanoid.Health, 0)
		snapshot.maxHealth = math.max(humanoid.MaxHealth, 1)
		snapshot.stamina = num(character:GetAttribute("Stamina"), snapshot.staminaMax)
		snapshot.blocking = bool(character:GetAttribute("Blocking"), false)
		snapshot.axeInHand = bool(character:GetAttribute("AxeInHand"), true)
		snapshot.weapon = str(character:GetAttribute("Weapon"), "Axe")
		local readyAt = num(character:GetAttribute("DodgeReadyAt"), 0)
		snapshot.dodgeLeft = math.max(readyAt - workspace:GetServerTimeNow(), 0)
		snapshot.downed = bool(character:GetAttribute("Downed"), false)
		snapshot.reviveProgress = math.clamp(num(character:GetAttribute("ReviveProgress"), 0), 0, 1)
		snapshot.kit = State.parseKit(character:GetAttribute("Kit"))
		snapshot.teamPoints = num(workspace:GetAttribute("Points" .. team), 0)

		if snapshot.stormActive then
			local center = workspace:GetAttribute("StormCenter")
			local radius = num(workspace:GetAttribute("StormRadius"), math.huge)
			local root = character:FindFirstChild("HumanoidRootPart")
			if typeof(center) == "Vector3" and root ~= nil and root:IsA("BasePart") then
				local offset = root.Position - center
				snapshot.outsideStorm = Vector3.new(offset.X, 0, offset.Z).Magnitude > radius
			end
		end
	end

	return snapshot
end

return State
