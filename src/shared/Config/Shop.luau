--!strict
-- Catálogo da loja. Dono: rk.
-- PREÇOS PROVISÓRIOS: os valores em Robux e os IDs são decisão do Riky e do João. Os IDs (productId,
-- gamePassId) vêm do Creator Dashboard depois que os produtos forem criados; com 0, a tela mostra "Em breve".
-- A entrega (Prata, baú, cosmético) é feita pelo Data/Progression do João (issue #14).

export type Product = {
	id: string,
	label: string,
	description: string,
	robux: number,
	productId: number, -- Developer Product (compra repetível)
	order: number,
}

export type SilverPack = Product & { silver: number }

export type Chest = Product & { chestId: string }

export type Cosmetic = Product & { slot: string } -- "Elmo", "Capa", "Escudo", "Machado"

export type Pass = {
	id: string,
	label: string,
	description: string,
	robux: number,
	gamePassId: number, -- Game Pass (compra única)
	order: number,
}

local Shop = {
	PRICES_ARE_PROVISIONAL = true,

	SilverPacks = {
		{ id = "PrataPequena", label = "Bolsa de Prata", description = "500 de Prata", silver = 500, robux = 49, productId = 0, order = 1 },
		{ id = "PrataMedia", label = "Baú de Prata", description = "1.200 de Prata (+20%)", silver = 1200, robux = 99, productId = 0, order = 2 },
		{ id = "PrataGrande", label = "Tesouro de Prata", description = "6.500 de Prata (+30%)", silver = 6500, robux = 399, productId = 0, order = 3 },
	} :: { SilverPack },

	Chests = {
		{ id = "BauGuerreiro", label = "Baú do Guerreiro", description = "Fragmentos de itens. Veja as chances.", chestId = "Guerreiro", robux = 75, productId = 0, order = 1 },
	} :: { Chest },

	Cosmetics = {
		{ id = "ElmoCorvo", label = "Elmo do Corvo", description = "Elmo com asas negras", slot = "Elmo", robux = 149, productId = 0, order = 1 },
		{ id = "CapaLobo", label = "Capa de Lobo", description = "Pele de lobo cinzento", slot = "Capa", robux = 199, productId = 0, order = 2 },
		{ id = "EscudoRunico", label = "Escudo Rúnico", description = "Runas que brilham ao bloquear", slot = "Escudo", robux = 249, productId = 0, order = 3 },
		{ id = "MachadoGelo", label = "Machado de Gelo", description = "Lâmina de gelo azul", slot = "Machado", robux = 249, productId = 0, order = 4 },
	} :: { Cosmetic },

	Passes = {
		{ id = "PasseTemporada", label = "Passe da Temporada", description = "Recompensas extras por nível na temporada", robux = 399, gamePassId = 0, order = 1 },
	} :: { Pass },
}

return Shop
