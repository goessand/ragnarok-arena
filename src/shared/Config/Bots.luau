--!strict
-- Números dos bots. Dono: João.

export type Difficulty = {
	reactionTime: number, -- segundos até reagir a um aviso de ataque
	aimError: number, -- desvio da mira em studs a cada 50 studs de distância
	defendChance: number, -- chance de bloquear ou esquivar quando vê o aviso
	thinkInterval: number,
}

local BotsConfig = {
	NAMES = { "Ragnar", "Bjorn", "Ivar", "Lagertha", "Ulf", "Sigrid", "Harald", "Astrid", "Leif", "Freydis" },
	SIGHT_RANGE = 140,
	BOW_MIN_RANGE = 25, -- abaixo disso o bot prefere corpo a corpo
	SPEAR_THROW_RANGE = { 14, 45 },
	AXE_THROW_RANGE = { 9, 35 },
	RETREAT_HEALTH = 30,
	RETURN_HEALTH = 60,
	STRAFE_CHANGE_TIME = { 0.6, 1.4 },
	FLANK_DISTANCE = 9,
	DEFAULT_DIFFICULTY = "Medio",
	DOWNED_TARGET_PENALTY = 40, -- inimigo caído conta como se estivesse este tanto mais longe
	REVIVE_SEARCH_RANGE = 45, -- distância máxima para ir reerguer um aliado
	REVIVE_SAFE_DISTANCE = 15, -- não vai reerguer se um inimigo estiver mais perto que isto
	STORM_MARGIN = 6, -- começa a fugir da nevasca a esta distância da borda

	Difficulties = {
		Facil = { reactionTime = 0.6, aimError = 6, defendChance = 0.25, thinkInterval = 0.25 },
		Medio = { reactionTime = 0.4, aimError = 3.5, defendChance = 0.5, thinkInterval = 0.15 },
		Dificil = { reactionTime = 0.25, aimError = 1.5, defendChance = 0.75, thinkInterval = 0.1 },
	} :: { [string]: Difficulty },
}

return BotsConfig
