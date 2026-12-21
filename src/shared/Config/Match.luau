--!strict
-- Números da partida. Dono: João.

local MatchConfig = {
	TEAM_SIZE = 3,
	ROUNDS_TO_WIN = 5,
	PREPARE_TIME = 20, -- fase de compra de kit
	ROUND_TIME = 150,
	END_ROUND_TIME = 4,
	END_MATCH_TIME = 10,
	WAIT_FOR_PLAYERS_TIME = 20, -- servidor da partida espera os jogadores do matchmaker por até isto
	-- Enquanto o lobby do rk não existe, a partida roda em qualquer servidor (Studio incluído).
	-- Com o lobby pronto, vira false: a partida só roda no servidor reservado.
	RUN_OUTSIDE_MATCH_SERVER = true,
	LOBBY_PLACE_ID = 0, -- 0 = o lobby é o mesmo place (volta para game.PlaceId)

	Storm = {
		START_AFTER = 60, -- segundos de combate até a nevasca começar
		START_RADIUS = 90,
		END_RADIUS = 12,
		SHRINK_TIME = 75, -- segundos para ir do raio inicial ao final
		DAMAGE_PER_SECOND = 6,
		TICK = 0.5,
	},

	Downed = {
		BLEEDOUT_TIME = 15, -- caído sem ajuda por este tempo morre
		WALK_SPEED = 3,
		REVIVE_RADIUS = 6,
		REVIVE_TIME = 4,
		REVIVE_HEALTH = 35,
		REVIVE_INTERRUPT = 0.5, -- quem reergue e toma dano para de reerguer por este tempo
	},
}

return MatchConfig
