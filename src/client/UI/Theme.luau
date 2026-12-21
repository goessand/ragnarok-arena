--!strict
-- Cores, fontes e medidas da interface. Dono: rk.
-- Só aparência: números do jogo (vida, recargas, rodadas) vêm de src/shared/Config.

local Theme = {
	FONT_TITLE = Enum.Font.Fantasy,
	FONT_TEXT = Enum.Font.GothamBold,
	FONT_NUMBER = Enum.Font.GothamBlack,

	TEXT = Color3.fromRGB(240, 236, 226),
	TEXT_MUTED = Color3.fromRGB(160, 156, 148),
	PANEL = Color3.fromRGB(16, 18, 22),
	PANEL_TRANSPARENCY = 0.35,
	EDGE = Color3.fromRGB(214, 170, 92), -- dourado das bordas e destaques
	BAR_BACK = Color3.fromRGB(8, 9, 11),

	HEALTH = Color3.fromRGB(196, 58, 52),
	HEALTH_LOW = Color3.fromRGB(255, 90, 70),
	HEALTH_TRAIL = Color3.fromRGB(255, 220, 200),
	STAMINA = Color3.fromRGB(226, 190, 90),
	STAMINA_EMPTY = Color3.fromRGB(120, 100, 60),
	SHIELD = Color3.fromRGB(130, 175, 225),
	CHARGE = Color3.fromRGB(255, 190, 80),
	DANGER = Color3.fromRGB(255, 80, 60),
	STORM = Color3.fromRGB(170, 210, 255),

	TEAM_COLORS = {
		Corvos = Color3.fromRGB(70, 110, 190),
		Lobos = Color3.fromRGB(190, 70, 55),
	} :: { [string]: Color3 },

	TEAM_LABELS = {
		Corvos = "CORVOS",
		Lobos = "LOBOS",
	} :: { [string]: string },

	WEAPON_LABELS = {
		Axe = "Machado",
		Bow = "Arco",
		Spear = "Lança",
	} :: { [string]: string },

	-- Teclas dos itens de uso (as mesmas do src/client/Combat e do README), na ordem da barra
	ITEM_KEYS = {
		{ item = "Mead", key = "E" },
		{ item = "Horn", key = "F" },
		{ item = "Rune", key = "R" },
	} :: { { item: string, key: string } },

	LOW_HEALTH = 0.3, -- fração da vida abaixo da qual a barra pisca
	BASE_HEIGHT = 1080, -- altura de tela em que a escala da interface é 1
	MIN_SCALE = 0.6,
	MAX_SCALE = 1.25,
	EDGE_PADDING = 24,
	SCAN_INTERVAL = 0.2, -- segundos entre varreduras da lista de lutadores
}

return Theme
