--!strict
-- Números do lobby e da fila global. Dono: rk.

local MatchmakingConfig = {
	PLAYERS_PER_TEAM = 3,
	DEFAULT_RATING = 1000, -- usado enquanto o Data não publica o atributo Rating no jogador
	WAIT_FOR_DATA = 8, -- segundos que a fila espera o DataLoaded antes de usar o rank padrão

	-- Faixa de rank aceita numa partida: começa estreita e abre com o tempo de espera
	RATING_WINDOW_START = 100,
	RATING_WINDOW_GROWTH = 50, -- a cada RATING_WINDOW_STEP segundos esperando
	RATING_WINDOW_STEP = 10,
	RATING_WINDOW_MAX = 1000,

	BOT_FILL_AFTER = 45, -- segundos na fila até aceitar completar a partida com bots
	MIN_HUMANS_WITH_BOTS = 1,

	-- Laços e validades (segundos)
	MATCHMAKER_INTERVAL = 3, -- de quanto em quanto tempo o servidor líder monta partidas
	ASSIGNMENT_POLL = 2, -- de quanto em quanto tempo cada lobby procura partida para os seus jogadores
	QUEUE_ENTRY_TTL = 120, -- entrada some da fila se o servidor parar de renovar
	QUEUE_REFRESH = 30, -- cada lobby renova as entradas dos seus jogadores
	LEADER_TTL = 10, -- trava do líder do matchmaker
	ASSIGNMENT_TTL = 120,
	MATCH_INFO_TTL = 3600,
	QUEUE_READ_LIMIT = 200, -- entradas lidas por rodada do matchmaker

	JOIN_COOLDOWN = 1, -- segundos entre pedidos de entrar/sair da fila
	TELEPORT_RETRIES = 3,

	-- No Studio não há teleporte nem servidor reservado. "Match" roda a partida direto (teste de combate);
	-- "Lobby" abre o lobby e simula a fila sem teleportar.
	STUDIO_SERVER_KIND = "Match",
	STUDIO_FAKE_MATCH_AFTER = 5,
}

return MatchmakingConfig
