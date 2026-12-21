--!strict
-- Mapa Ponte de Gelo: rio congelado cortando o vale de leste a oeste, com três travessias. Dono: rk.
-- O rio fica 3 abaixo do chão, com margens em rampa por toda a volta (ninguém fica preso lá embaixo).
-- Três rotas entre as bases (Corvos ao norte, Lobos ao sul):
--   Oeste:  ponte em arco alta (topo a 9 de altura), boa para arco e lança, mas exposta.
--   Centro: ponte de pedra larga no nível do chão, com muretas e duas estátuas como cobertura.
--   Leste:  atravessar pelo gelo do rio, entre blocos de gelo, por baixo de quem está nas pontes.
--
-- API pública:
--   PonteDeGelo.build(): Arena   -- contrato no CLAUDE.md; o model fica em workspace com o nome "PonteDeGelo"

local Lighting = game:GetService("Lighting")

local Pieces = require(script.Parent.Pieces)

local PonteDeGelo = {}

local MAP_NAME = "PonteDeGelo"

local SNOW = Color3.fromRGB(236, 241, 246)
local ICE = Color3.fromRGB(165, 205, 235)
local ICE_DEEP = Color3.fromRGB(120, 170, 210)
local STONE = Color3.fromRGB(110, 114, 122)
local STONE_DARK = Color3.fromRGB(78, 82, 92)
local WOOD = Color3.fromRGB(104, 74, 48)

local RIVER_HALF = 12 -- metade da largura do leito (z de -12 a 12)
local RIVER_DEPTH = 3
local BANK = 6 -- largura da margem inclinada

-- O chão comum tem buraco no rio: montamos o terreno em faixas em vez de usar Pieces.ground só para o piso.
local function buildRiver(model: Model)
	local river = Pieces.group(model, "Rio")
	local span = Pieces.HALF * 2 + 10
	-- Leito de gelo
	Pieces.block(river, "Leito", Vector3.new(span, 1, RIVER_HALF * 2), CFrame.new(0, -RIVER_DEPTH - 0.5, 0), ICE_DEEP, Enum.Material.Glacier)
	-- Margens em cunha, do leito até o chão, dos dois lados
	for _, side in { -1, 1 } do
		local z = side * (RIVER_HALF + BANK / 2)
		Pieces.wedge(
			river,
			if side < 0 then "MargemNorte" else "MargemSul",
			Vector3.new(span, RIVER_DEPTH, BANK),
			Vector3.new(0, -RIVER_DEPTH / 2, z),
			Vector3.new(0, 0, -side),
			SNOW,
			Enum.Material.Snow
		)
		-- Calço embaixo da margem, para não ter vão entre a margem e o chão
		Pieces.block(river, "BaseMargem", Vector3.new(span, 1, BANK), CFrame.new(0, -RIVER_DEPTH - 0.5, z), SNOW, Enum.Material.Snow)
	end
	-- Blocos de gelo no leste do rio (rota de baixo)
	for i, spot in { Vector3.new(30, 0, -5), Vector3.new(44, 0, 6), Vector3.new(58, 0, -4), Vector3.new(66, 0, 7) } do
		Pieces.grounded(river, "BlocoDeGelo" .. i, Vector3.new(5, 4, 4), spot.X, spot.Z, i * 35, ICE, Enum.Material.Ice, -RIVER_DEPTH)
	end
end

local function buildGround(model: Model)
	local HALF = Pieces.HALF
	local span = HALF * 2 + 10
	local landDepth = span / 2 - RIVER_HALF - BANK
	local ground = Pieces.group(model, "Terreno")
	for _, side in { -1, 1 } do
		local z = side * (RIVER_HALF + BANK + landDepth / 2)
		Pieces.block(ground, if side < 0 then "ChaoNorte" else "ChaoSul", Vector3.new(span, 4, landDepth), CFrame.new(0, -2, z), SNOW, Enum.Material.Snow)
	end
	-- Fundo sólido embaixo de tudo (segurança)
	Pieces.block(ground, "Fundo", Vector3.new(span, 2, span), CFrame.new(0, -RIVER_DEPTH - 2, 0), STONE_DARK, Enum.Material.Slate)
end

-- Ponte de pedra larga no centro, no nível do chão.
local function buildCenterBridge(model: Model)
	local bridge = Pieces.group(model, "PonteDePedra")
	local width = 14
	local length = (RIVER_HALF + BANK) * 2
	Pieces.block(bridge, "Tabuleiro", Vector3.new(width, 1, length), CFrame.new(0, -0.5, 0), STONE, Enum.Material.Cobblestone)
	for _, side in { -1, 1 } do
		Pieces.block(bridge, "Mureta", Vector3.new(1, 2.5, length - 6), CFrame.new(side * (width / 2 - 0.5), 1.25, 0), STONE_DARK, Enum.Material.Cobblestone)
	end
	-- Pilares no leito (decorativos, também cobertura para quem passa por baixo)
	for _, x in { -5, 5 } do
		Pieces.block(bridge, "Pilar", Vector3.new(3, RIVER_DEPTH - 1, 4), CFrame.new(x, -RIVER_DEPTH + (RIVER_DEPTH - 1) / 2, 0), STONE_DARK, Enum.Material.Slate)
	end
	-- Estátuas de guerreiro nas cabeceiras (cobertura)
	for i, z in { -RIVER_HALF - BANK - 6, RIVER_HALF + BANK + 6 } do
		local statue = Pieces.group(bridge, "Estatua" .. i)
		Pieces.grounded(statue, "Pedestal", Vector3.new(5, 2, 5), -3 * (if i == 1 then 1 else -1), z, 0, STONE_DARK, Enum.Material.Slate)
		Pieces.grounded(statue, "Corpo", Vector3.new(3, 7, 2.5), -3 * (if i == 1 then 1 else -1), z, 0, STONE, Enum.Material.Slate, 2)
	end
end

-- Ponte em arco alta no oeste.
local function buildArch(model: Model)
	local arch = Pieces.group(model, "PonteEmArco")
	local x = -45
	local top = 9
	local width = 6
	local deckHalf = 6
	Pieces.block(arch, "Topo", Vector3.new(width, 1, deckHalf * 2), CFrame.new(x, top - 0.5, 0), WOOD, Enum.Material.WoodPlanks)
	-- Pilares de gelo segurando o topo
	for _, z in { -deckHalf + 1, deckHalf - 1 } do
		Pieces.block(arch, "Pilar", Vector3.new(width, top - 1 + RIVER_DEPTH, 2), CFrame.new(x, (top - 1 - RIVER_DEPTH) / 2, z), ICE, Enum.Material.Ice)
	end
	-- Rampas dos dois lados, saindo do chão firme além das margens
	local foot = RIVER_HALF + BANK + 14
	Pieces.ramp(arch, "RampaNorte", Vector3.new(x, 0, -foot), Vector3.new(x, top, -deckHalf), width, WOOD, Enum.Material.WoodPlanks, ICE)
	Pieces.ramp(arch, "RampaSul", Vector3.new(x, 0, foot), Vector3.new(x, top, deckHalf), width, WOOD, Enum.Material.WoodPlanks, ICE)
	-- Onde as rampas passam por cima do rio, o calço começa no chão (y = 0): preenche até o leito
	-- para ninguém entrar no vão embaixo dela
	local fillLength = RIVER_HALF + BANK - deckHalf
	for _, side in { -1, 1 } do
		Pieces.block(
			arch,
			"EnchimentoRampa",
			Vector3.new(width, RIVER_DEPTH, fillLength),
			CFrame.new(x, -RIVER_DEPTH / 2, side * (deckHalf + fillLength / 2)),
			ICE,
			Enum.Material.Ice
		)
	end
	-- Corrimãos baixos no topo
	for _, side in { -1, 1 } do
		Pieces.block(arch, "Corrimao", Vector3.new(0.5, 1.5, deckHalf * 2), CFrame.new(x + side * (width / 2 - 0.25), top + 0.75, 0), WOOD, Enum.Material.Wood)
	end
end

local function buildCover(model: Model)
	local cover = Pieces.group(model, "Cobertura")
	local rocks = {
		{ -22, -34, 15 },
		{ 22, -30, -20 },
		{ -24, 32, -10 },
		{ 24, 34, 25 },
		{ -62, -30, 0 },
		{ -62, 30, 0 },
		{ 50, -36, 40 },
		{ 52, 36, -30 },
	}
	for i, spot in rocks do
		Pieces.grounded(cover, "Pedra" .. i, Vector3.new(7, 5, 4), spot[1], spot[2], spot[3], STONE, Enum.Material.Slate)
	end
end

local function buildBase(model: Model, team: "Corvos" | "Lobos", sideZ: number)
	local base = Pieces.teamBase(model, team, sideZ, WOOD)
	local front = sideZ * (Pieces.SPAWN_Z - 14)
	Pieces.grounded(base, "Cobertura1", Vector3.new(8, 5, 3), -14, front, 0, ICE, Enum.Material.Ice)
	Pieces.grounded(base, "Cobertura2", Vector3.new(8, 5, 3), 14, front, 0, ICE, Enum.Material.Ice)
end

local function setLighting()
	Lighting.ClockTime = 16.5
	Lighting.Brightness = 2.2
	Lighting.Ambient = Color3.fromRGB(100, 115, 140)
	Lighting.OutdoorAmbient = Color3.fromRGB(160, 175, 200)
	Lighting.FogColor = Color3.fromRGB(210, 222, 238)
	Lighting.FogEnd = 450
	Pieces.atmosphere("AtmosferaPonte", 0.28, Color3.fromRGB(210, 222, 238), Color3.fromRGB(150, 170, 200), 1.2)
end

function PonteDeGelo.build(): Pieces.Arena
	Pieces.clear(MAP_NAME)
	local model = Instance.new("Model")
	model.Name = MAP_NAME

	-- Contorno igual aos outros mapas, mas o piso fica escondido embaixo do rio e do terreno em faixas
	Pieces.ground(model, STONE_DARK, Enum.Material.Slate, { Color3.fromRGB(90, 96, 108), Color3.fromRGB(70, 76, 88) }, Enum.Material.Slate, 28)
	local flatFloor = model:FindFirstChild("Terreno")
	local chao = if flatFloor ~= nil then flatFloor:FindFirstChild("Chao") else nil
	if chao ~= nil then
		chao:Destroy()
	end
	buildGround(model)
	buildRiver(model)
	buildCenterBridge(model)
	buildArch(model)
	buildCover(model)
	buildBase(model, "Corvos", -1)
	buildBase(model, "Lobos", 1)

	model.Parent = workspace
	setLighting()
	return { model = model, spawns = Pieces.spawns() }
end

return PonteDeGelo
