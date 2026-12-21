--!strict
-- Mapa Aldeia em Chamas: vila viking à noite, com casas pegando fogo. Dono: rk.
-- Três rotas entre as bases (Corvos ao norte, Lobos ao sul):
--   Oeste:  vielas entre casas compridas, curtas e fechadas, boas para machado.
--   Centro: praça do poço com uma torre de vigia (plataforma a 8 de altura, rampa dos dois lados).
--   Leste:  paliçada com passarela em cima (altura 6), subida por rampas perto de cada base.
--
-- API pública:
--   Aldeia.build(): Arena   -- contrato no CLAUDE.md; o model fica em workspace com o nome "Aldeia"

local Lighting = game:GetService("Lighting")

local Pieces = require(script.Parent.Pieces)

local Aldeia = {}

local MAP_NAME = "Aldeia"

local MUD = Color3.fromRGB(78, 64, 50)
local WOOD = Color3.fromRGB(104, 74, 48)
local WOOD_DARK = Color3.fromRGB(62, 43, 29)
local THATCH = Color3.fromRGB(120, 98, 58)
local CHARRED = Color3.fromRGB(38, 32, 28)
local STONE = Color3.fromRGB(96, 96, 100)
local FIRE = Color3.fromRGB(255, 120, 40)

-- Casa comprida: corpo sólido (cobertura total) e telhado de duas águas. `burning` põe fogo no telhado.
local function house(parent: Instance, name: string, x: number, z: number, length: number, alongZ: boolean, burning: boolean)
	local group = Pieces.group(parent, name)
	local width = 10
	local wallHeight = 6
	local size = if alongZ then Vector3.new(width, wallHeight, length) else Vector3.new(length, wallHeight, width)
	Pieces.block(group, "Corpo", size, CFrame.new(x, wallHeight / 2, z), WOOD_DARK, Enum.Material.WoodPlanks)
	-- Telhado: duas placas inclinadas
	local roofAngle = math.rad(35)
	local slope = (width / 2 + 1) / math.cos(roofAngle)
	local rise = math.tan(roofAngle) * (width / 2 + 1) / 2
	for _, side in { -1, 1 } do
		local offset = side * (width / 2 + 1) / 2
		local cframe = if alongZ
			then CFrame.new(x + offset, wallHeight + rise, z) * CFrame.Angles(0, 0, -side * roofAngle)
			else CFrame.new(x, wallHeight + rise, z + offset) * CFrame.Angles(side * roofAngle, 0, 0)
		local roofSize = if alongZ then Vector3.new(slope, 0.8, length + 2) else Vector3.new(length + 2, 0.8, slope)
		local roof = Pieces.block(group, "Telhado", roofSize, cframe, if burning then CHARRED else THATCH, Enum.Material.Grass)
		if burning and side == 1 then
			local flame = Pieces.decor(Pieces.block(group, "Chama", Vector3.new(2, 1, 2), roof.CFrame * CFrame.new(0, 1, 0), FIRE, Enum.Material.Neon))
			flame.Transparency = 1
			Pieces.fire(flame, 9, FIRE)
			Pieces.smoke(flame, Color3.fromRGB(40, 36, 34))
		end
	end
end

-- Rota oeste: vielas entre casas.
local function buildWest(model: Model)
	local west = Pieces.group(model, "Vielas")
	house(west, "Casa1", -60, -30, 22, true, false)
	house(west, "Casa2", -36, -38, 14, true, true)
	house(west, "Casa3", -60, 6, 16, true, true)
	house(west, "Casa4", -38, 2, 18, true, false)
	house(west, "Casa5", -58, 34, 18, true, false)
	house(west, "Casa6", -36, 38, 14, true, true)
	-- Carroças e barris nas vielas
	Pieces.grounded(west, "Carroca", Vector3.new(4, 3, 7), -48, -14, 10, WOOD, Enum.Material.WoodPlanks)
	Pieces.grounded(west, "Barris", Vector3.new(3, 3, 3), -47, 22, 0, WOOD, Enum.Material.Wood)
end

-- Rota do centro: praça do poço e torre de vigia.
local function buildCenter(model: Model)
	local center = Pieces.group(model, "Praca")
	Pieces.block(center, "Calcamento", Vector3.new(36, 0.2, 36), CFrame.new(0, 0.1, 0), STONE, Enum.Material.Cobblestone)
	-- Poço no meio
	local well = Pieces.grounded(center, "Poco", Vector3.new(6, 3, 6), 0, 0, 0, STONE, Enum.Material.Cobblestone)
	well.Shape = Enum.PartType.Block

	-- Torre de vigia a leste do poço: plataforma a 8 de altura sobre quatro pernas, rampa norte e sul
	local towerX, height = 12, 8
	local tower = Pieces.group(center, "Torre")
	Pieces.block(tower, "Plataforma", Vector3.new(10, 1, 10), CFrame.new(towerX, height - 0.5, 0), WOOD, Enum.Material.WoodPlanks)
	for _, corner in { Vector3.new(-4, 0, -4), Vector3.new(4, 0, -4), Vector3.new(-4, 0, 4), Vector3.new(4, 0, 4) } do
		Pieces.block(tower, "Perna", Vector3.new(1.2, height - 1, 1.2), CFrame.new(towerX + corner.X, (height - 1) / 2, corner.Z), WOOD_DARK, Enum.Material.Wood)
	end
	-- Parapeitos só na metade leste do norte e do sul, para as rampas (lado oeste) chegarem livres
	for _, side in { -1, 1 } do
		Pieces.block(tower, "Parapeito", Vector3.new(6, 2.5, 0.6), CFrame.new(towerX + 2, height + 1.25, side * 4.7), WOOD_DARK, Enum.Material.WoodPlanks)
	end
	Pieces.block(tower, "ParapeitoLeste", Vector3.new(0.6, 2.5, 10), CFrame.new(towerX + 4.7, height + 1.25, 0), WOOD_DARK, Enum.Material.WoodPlanks)
	-- Rampas pelo lado oeste da plataforma, uma subindo de cada base
	Pieces.ramp(tower, "RampaNorte", Vector3.new(towerX - 3, 0, -22), Vector3.new(towerX - 3, height, -5), 4, WOOD, Enum.Material.WoodPlanks, WOOD_DARK)
	Pieces.ramp(tower, "RampaSul", Vector3.new(towerX - 3, 0, 22), Vector3.new(towerX - 3, height, 5), 4, WOOD, Enum.Material.WoodPlanks, WOOD_DARK)

	-- Fogueira grande caída e cobertura em volta da praça
	local bonfire = Pieces.grounded(center, "Fogueira", Vector3.new(5, 1, 5), -12, 0, 20, CHARRED, Enum.Material.Wood)
	Pieces.fire(bonfire, 12, FIRE)
	for i, spot in { Vector3.new(-18, 0, -20), Vector3.new(18, 0, 22), Vector3.new(-16, 0, 20), Vector3.new(20, 0, -22) } do
		Pieces.grounded(center, "Caixotes" .. i, Vector3.new(5, 4, 4), spot.X, spot.Z, i * 25, WOOD, Enum.Material.WoodPlanks)
	end
end

-- Rota leste: paliçada com passarela em cima.
local function buildEast(model: Model)
	local east = Pieces.group(model, "Palicada")
	local x = 58
	local height = 6
	local length = 76
	-- Muro de troncos (corpo) com a passarela por cima
	Pieces.block(east, "Muro", Vector3.new(6, height, length), CFrame.new(x, height / 2, 0), WOOD_DARK, Enum.Material.Wood)
	Pieces.block(east, "Passarela", Vector3.new(8, 0.6, length), CFrame.new(x - 1, height + 0.3, 0), WOOD, Enum.Material.WoodPlanks)
	-- Pontas dos troncos do lado de fora (leste) servem de parapeito
	for i = 1, 19 do
		local z = -length / 2 + (i - 0.5) * (length / 19)
		Pieces.block(east, "Ponta" .. i, Vector3.new(1.6, 3, 3.6), CFrame.new(x + 2.4, height + 1.5, z), WOOD_DARK, Enum.Material.Wood)
	end
	-- Rampas de subida perto das bases (pelo lado de dentro)
	Pieces.ramp(east, "RampaNorte", Vector3.new(x - 2, 0, -length / 2 - 14), Vector3.new(x - 2, height, -length / 2), 6, WOOD, Enum.Material.WoodPlanks, WOOD_DARK)
	Pieces.ramp(east, "RampaSul", Vector3.new(x - 2, 0, length / 2 + 14), Vector3.new(x - 2, height, length / 2), 6, WOOD, Enum.Material.WoodPlanks, WOOD_DARK)
	-- Cobertura no chão entre a praça e o muro
	Pieces.grounded(east, "Carroca", Vector3.new(4, 3, 7), 38, -10, -15, WOOD, Enum.Material.WoodPlanks)
	house(east, "Celeiro", 38, 18, 12, false, true)
end

local function buildBase(model: Model, team: "Corvos" | "Lobos", sideZ: number)
	local base = Pieces.teamBase(model, team, sideZ, WOOD)
	local front = sideZ * (Pieces.SPAWN_Z - 14)
	Pieces.grounded(base, "Cobertura1", Vector3.new(8, 5, 3), -14, front, 0, WOOD, Enum.Material.WoodPlanks)
	Pieces.grounded(base, "Cobertura2", Vector3.new(8, 5, 3), 14, front, 0, WOOD, Enum.Material.WoodPlanks)
	-- Cerca baixa atrás
	Pieces.block(base, "Cerca", Vector3.new(30, 3, 1), CFrame.new(0, 1.5, sideZ * (Pieces.SPAWN_Z + 10)), WOOD_DARK, Enum.Material.Wood)
end

local function setLighting()
	Lighting.ClockTime = 0.5
	Lighting.Brightness = 1
	Lighting.Ambient = Color3.fromRGB(70, 50, 45)
	Lighting.OutdoorAmbient = Color3.fromRGB(95, 70, 70)
	Lighting.FogColor = Color3.fromRGB(60, 35, 30)
	Lighting.FogEnd = 300
	Pieces.atmosphere("AtmosferaAldeia", 0.38, Color3.fromRGB(120, 70, 50), Color3.fromRGB(90, 50, 40), 2)
end

function Aldeia.build(): Pieces.Arena
	Pieces.clear(MAP_NAME)
	local model = Instance.new("Model")
	model.Name = MAP_NAME

	Pieces.ground(model, MUD, Enum.Material.Mud, { Color3.fromRGB(40, 44, 40), Color3.fromRGB(52, 56, 50) }, Enum.Material.Slate, 24)
	buildWest(model)
	buildCenter(model)
	buildEast(model)
	buildBase(model, "Corvos", -1)
	buildBase(model, "Lobos", 1)

	model.Parent = workspace
	setLighting()
	return { model = model, spawns = Pieces.spawns() }
end

return Aldeia
