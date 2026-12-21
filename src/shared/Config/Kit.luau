--!strict
-- Kits por pontos. Dono: João.
-- A tela de compra (rk) lê nomes, preços e descrições daqui; nada fica fixo na tela.

export type Item = {
	cost: number,
	label: string,
	description: string,
	order: number, -- ordem de exibição
	maxPerPlayer: number,
	consumable: boolean,
}

local Kit = {
	TEAM_POINTS = 30, -- pontos do time por rodada
	LOSS_BONUS = 4, -- quem perdeu a rodada anterior
	LOSS_STREAK_BONUS = 8, -- quem perdeu as duas anteriores

	ITEMS = {
		Bow = { cost = 6, label = "Arco", description = "Ataque à distância, flecha com queda", order = 1, maxPerPlayer = 1, consumable = false },
		Spear = { cost = 5, label = "Lança", description = "Alcance médio e arremesso", order = 2, maxPerPlayer = 1, consumable = false },
		Shield = { cost = 6, label = "Escudo", description = "Bloqueia golpes de frente", order = 3, maxPerPlayer = 1, consumable = false },
		Mail = { cost = 5, label = "Cota de malha", description = "+20 de vida", order = 4, maxPerPlayer = 1, consumable = false },
		Horn = { cost = 4, label = "Corno de guerra", description = "+20% de velocidade ao time por 5 s", order = 5, maxPerPlayer = 1, consumable = true },
		Mead = { cost = 3, label = "Hidromel", description = "Cura 40 de vida em 2 s", order = 6, maxPerPlayer = 2, consumable = true },
		Rune = { cost = 4, label = "Runa de armadilha", description = "Prende quem pisa por 1,5 s", order = 7, maxPerPlayer = 2, consumable = true },
	} :: { [string]: Item },

	-- Efeitos dos itens
	MAIL_BONUS_HEALTH = 20,
	MEAD_HEAL = 40,
	MEAD_DURATION = 2,
	HORN_SPEED_MULTIPLIER = 1.2,
	HORN_DURATION = 5,
	HORN_RADIUS = 40, -- aliados dentro deste raio recebem o bônus
	RUNE_ROOT_TIME = 1.5,
	RUNE_TRIGGER_RADIUS = 3,
	RUNE_LIFETIME = 30,

	-- Kit automático de quem não comprou nada (e dos bots), na ordem das vagas do time.
	DEFAULT_LOADOUTS = {
		{ "Bow", "Mead" },
		{ "Shield", "Mail" },
		{ "Spear", "Rune" },
	},
	BOT_EXTRA_ITEM = "Mead", -- bots gastam os pontos que sobram nisto
}

return Kit
