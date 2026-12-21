--!strict
-- Números da partida. Dono: João.

local MatchConfig = {
	TEAM_SIZE = 3,
	ROUNDS_TO_WIN = 5,
	PREPARE_TIME = 5, -- etapa 2: vira a fase de compra de kit (20 s)
	ROUND_TIME = 150,
	END_ROUND_TIME = 4,
	END_MATCH_TIME = 10,
	TEAMS = { "Corvos", "Lobos" },
}

return MatchConfig
