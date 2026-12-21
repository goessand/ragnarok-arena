--!strict
-- Números de dados do jogador e rank. Dono: João.

local DataConfig = {
	STORE_NAME = "Jogadores_v1",
	KEY_PREFIX = "jogador_",
	AUTOSAVE_INTERVAL = 60,
	LOAD_RETRIES = 3,
	RETRY_DELAY = 2,
	SESSION_LOCK_TIMEOUT = 300, -- trava de sessão de outro servidor expira depois disto (segundos)
	MAX_PURCHASE_IDS = 200, -- quantos PurchaseId de compras Robux o perfil guarda para não entregar duas vezes

	START_RANK = 1000,
	MIN_RANK = 0,
	ELO_K = 32,
	NOVICE_MATCHES = 10, -- abaixo disso o jogador é novato e joga a fila de novatos
}

return DataConfig
