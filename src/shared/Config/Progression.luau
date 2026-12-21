--!strict
-- Progressão: baús, fragmentos, níveis de item e relíquias. Dono: João.
-- As telas de baú e inventário (rk) leem nomes, chances e custos daqui; nada fica fixo na tela.
--
-- Regras do design:
--   * Baús ganhos jogando (ou comprados na loja) dão Prata e fragmentos.
--   * Fragmentos de arma sobem o nível da arma (1 a 5). Cada nível dá um pouco de força.
--   * Fragmentos de relíquia liberam a relíquia (versão mais forte da arma, sempre com uma fraqueza).
--     Relíquias também saem de baú ganho jogando: dá para ter tudo sem pagar.
--   * Teto de MAX_POWER (15%) somando nível e relíquia; na ranqueada o bônus cai pela metade.

export type DropEntry = {
	item: string, -- chave de UPGRADES ou de RELICS
	amount: number, -- fragmentos por sorteio
	weight: number, -- peso do sorteio
}

export type Chest = {
	label: string,
	order: number,
	rolls: number, -- quantos sorteios de fragmentos
	silver: { number }, -- { mínimo, máximo }
	drops: { DropEntry },
}

-- Força de uma relíquia. "power" entra no teto; a fraqueza não.
export type Relic = {
	label: string,
	weapon: string, -- arma que ela substitui (chave de UPGRADES)
	description: string, -- texto da vantagem e da fraqueza, para a tela
	fragmentsToUnlock: number,
	power: number, -- bônus da relíquia (0,12 = +12%)
	weakness: {
		projectileSpeed: number?, -- multiplicador do arremesso/flecha da arma
		maxHealthBonus: number?,
		dodgeCooldownBonus: number?,
		walkSpeed: number?,
	},
}

-- Uma chance já calculada, para a tela do baú mostrar (regra do Roblox para baú pago).
export type Odds = {
	item: string,
	label: string,
	amount: number,
	chance: number, -- 0 a 100, por sorteio
}

local Progression = {}

Progression.MAX_LEVEL = 5
Progression.MAX_POWER = 0.15 -- teto de vantagem somando nível e relíquia
Progression.RANKED_FACTOR = 0.5 -- na ranqueada o bônus vale a metade
Progression.SILVER_PER_EXTRA_FRAGMENT = 2 -- fragmento que sobra (arma no máximo, relíquia liberada) vira Prata
Progression.MAX_CHESTS = 20 -- baús guardados de cada tipo; o que passa vira Prata
Progression.SILVER_PER_EXTRA_CHEST = 25

-- O que sobe de nível. "power" por nível acima do 1. O escudo transforma o bônus em menos estamina gasta.
Progression.UPGRADES = {
	Axe = { label = "Machado", order = 1, powerPerLevel = 0.025 },
	Bow = { label = "Arco", order = 2, powerPerLevel = 0.025 },
	Spear = { label = "Lança", order = 3, powerPerLevel = 0.025 },
	Shield = { label = "Escudo", order = 4, powerPerLevel = 0.025 },
} :: { [string]: { label: string, order: number, powerPerLevel: number } }

-- Custo para chegar a cada nível: LEVEL_COST[n] = custo do nível n-1 para o n.
Progression.LEVEL_COST = {
	[2] = { fragments = 10, silver = 100 },
	[3] = { fragments = 25, silver = 250 },
	[4] = { fragments = 50, silver = 500 },
	[5] = { fragments = 100, silver = 1000 },
} :: { [number]: { fragments: number, silver: number } }

Progression.RELICS = {
	ThorAxe = {
		label = "Machado de Thor",
		weapon = "Axe",
		description = "+12% de dano com o machado. Fraqueza: arremesso 15% mais lento.",
		fragmentsToUnlock = 60,
		power = 0.12,
		weakness = { projectileSpeed = 0.85 },
	},
	OdinBow = {
		label = "Arco de Odin",
		weapon = "Bow",
		description = "+12% de dano com o arco. Fraqueza: -10 de vida máxima.",
		fragmentsToUnlock = 60,
		power = 0.12,
		weakness = { maxHealthBonus = -10 },
	},
	Gungnir = {
		label = "Gungnir",
		weapon = "Spear",
		description = "+12% de dano com a lança. Fraqueza: esquiva recarrega 0,5 s mais devagar.",
		fragmentsToUnlock = 60,
		power = 0.12,
		weakness = { dodgeCooldownBonus = 0.5 },
	},
	YggdrasilShield = {
		label = "Escudo de Yggdrasil",
		weapon = "Shield",
		description = "Bloquear gasta 12% menos estamina. Fraqueza: anda 5% mais devagar.",
		fragmentsToUnlock = 60,
		power = 0.12,
		weakness = { walkSpeed = 0.95 },
	},
} :: { [string]: Relic }

Progression.CHESTS = {
	Comum = {
		label = "Baú de Madeira",
		order = 1,
		rolls = 2,
		silver = { 20, 40 },
		drops = {
			{ item = "Axe", amount = 4, weight = 25 },
			{ item = "Bow", amount = 4, weight = 25 },
			{ item = "Spear", amount = 4, weight = 25 },
			{ item = "Shield", amount = 4, weight = 25 },
		},
	},
	Raro = {
		label = "Baú de Ferro",
		order = 2,
		rolls = 3,
		silver = { 50, 90 },
		drops = {
			{ item = "Axe", amount = 8, weight = 22 },
			{ item = "Bow", amount = 8, weight = 22 },
			{ item = "Spear", amount = 8, weight = 22 },
			{ item = "Shield", amount = 8, weight = 22 },
			{ item = "ThorAxe", amount = 5, weight = 3 },
			{ item = "OdinBow", amount = 5, weight = 3 },
			{ item = "Gungnir", amount = 5, weight = 3 },
			{ item = "YggdrasilShield", amount = 5, weight = 3 },
		},
	},
	Epico = {
		label = "Baú de Prata",
		order = 3,
		rolls = 4,
		silver = { 100, 160 },
		drops = {
			{ item = "Axe", amount = 12, weight = 17.5 },
			{ item = "Bow", amount = 12, weight = 17.5 },
			{ item = "Spear", amount = 12, weight = 17.5 },
			{ item = "Shield", amount = 12, weight = 17.5 },
			{ item = "ThorAxe", amount = 10, weight = 7.5 },
			{ item = "OdinBow", amount = 10, weight = 7.5 },
			{ item = "Gungnir", amount = 10, weight = 7.5 },
			{ item = "YggdrasilShield", amount = 10, weight = 7.5 },
		},
	},
	Lendario = {
		label = "Baú do Valhalla",
		order = 4,
		rolls = 5,
		silver = { 200, 300 },
		drops = {
			{ item = "Axe", amount = 20, weight = 12.5 },
			{ item = "Bow", amount = 20, weight = 12.5 },
			{ item = "Spear", amount = 20, weight = 12.5 },
			{ item = "Shield", amount = 20, weight = 12.5 },
			{ item = "ThorAxe", amount = 20, weight = 12.5 },
			{ item = "OdinBow", amount = 20, weight = 12.5 },
			{ item = "Gungnir", amount = 20, weight = 12.5 },
			{ item = "YggdrasilShield", amount = 20, weight = 12.5 },
		},
	},
} :: { [string]: Chest }

-- Baús ganhos jogando.
Progression.Rewards = {
	WIN_CHEST = "Comum", -- toda vitória
	EVERY_N_MATCHES = 3, -- a cada N partidas (ganhando ou perdendo)
	EVERY_N_CHEST = "Comum",
	DAILY_WIN_CHEST = "Raro", -- primeira vitória do dia (dia UTC)
}

-- Chances de cada baú por sorteio, calculadas dos pesos. A tela do baú pago mostra isto.
local function computeOdds(): { [string]: { Odds } }
	local result: { [string]: { Odds } } = {}
	for chestId, chest in Progression.CHESTS do
		local total = 0
		for _, entry in chest.drops do
			total += entry.weight
		end
		local list: { Odds } = {}
		for _, entry in chest.drops do
			local upgrade = Progression.UPGRADES[entry.item]
			local relic = Progression.RELICS[entry.item]
			local label = if upgrade ~= nil then upgrade.label elseif relic ~= nil then relic.label else entry.item
			table.insert(list, {
				item = entry.item,
				label = label,
				amount = entry.amount,
				chance = math.floor(entry.weight / total * 1000 + 0.5) / 10,
			})
		end
		result[chestId] = list
	end
	return result
end

Progression.CHEST_ODDS = computeOdds()

return Progression
