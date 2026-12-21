--!strict
-- Mapa Templo de Odin: ruínas de pedra num planalto, ao entardecer. Dono: rk.
-- Três rotas entre as bases (Corvos ao norte, Lobos ao sul):
--   Oeste:  colunata, uma fileira de colunas e muros baixos; muita cobertura, pouca altura.
--   Centro: o templo, plataforma a 6 de altura com escadarias norte e sul, colunas e o altar de Odin.
--   Leste:  muralha arruinada com sacada a 10 de altura (rampa dos dois lados) e a estátua do corvo.
--
-- API pública:
--   Templo.build(): Arena   -- contrato no CLAUDE.md; o model fica em workspace com o nome "Templo"

local Lighting = game:GetService("Lighting")

local Pieces = require(script.Parent.Pieces)

local Templo = {}

local MAP_NAME = "Templo"

local GRASS = Color3.fromRGB(96, 110, 78)
local STONE = Color3.fromRGB(150, 146, 136)
local STONE_DARK = Color3.fromRGB(104, 100, 94)
local GOLD = Color3.fromRGB(214, 170, 92)
local WOOD = Color3.fromRGB(104, 74, 48)

local function column(parent: Instance, name: string, x: number, z: number, height: number, base: number?)
	local part = Pieces.block(
		parent,
		name,
		Vector3.new(height, 2.4, 2.4),
		CFrame.new(x, (base or 0) + height / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		STONE,
		Enum.Material.Marble
	)
	part.Shape = Enum.PartType.Cylinder
	Pieces.block(parent, name .. "Base", Vector3.new(3.4, 0.8, 3.4), CFrame.new(x, (base or 0) + 0.4, z), STONE_DARK, Enum.Material.Slate)
	return part
end

-- Centro: o templo.
local function buildTemple(model: Model)
	local temple = Pieces.group(model, "Templo")
	local height = 6
	local size = 26
	Pieces.block(temple, "Plataforma", Vector3.new(size, height, size), CFrame.new(0, height / 2, 0), STONE_DARK, Enum.Material.Slate)
	Pieces.block(temple, "Piso", Vector3.new(size, 0.2, size), CFrame.new(0, height + 0.1, 0), STONE, Enum.Material.Marble)
	-- Escadarias (rampas largas) norte e sul
	local edge = size / 2
	Pieces.ramp(temple, "EscadaNorte", Vector3.new(0, 0, -edge - 14), Vector3.new(0, height, -edge), 12, STONE, Enum.Material.Slate, STONE_DARK)
	Pieces.ramp(temple, "EscadaSul", Vector3.new(0, 0, edge + 14), Vector3.new(0, height, edge), 12, STONE, Enum.Material.Slate, STONE_DARK)
	-- Colunas nos cantos (duas caídas, uma de pé em cada canto oposto)
	for i, corner in { Vector3.new(-10, 0, -10), Vector3.new(10, 0, 10) } do
		column(temple, "Coluna" .. i, corner.X, corner.Z, 12, height)
	end
	for i, corner in { Vector3.new(10, 0, -10), Vector3.new(-10, 0, 10) } do
		local fallen = Pieces.block(
			temple,
			"ColunaCaida" .. i,
			Vector3.new(10, 2.4, 2.4),
			CFrame.new(corner.X, height + 1.2, corner.Z) * CFrame.Angles(0, math.rad(45 + i * 90), 0),
			STONE,
			Enum.Material.Marble
		)
		fallen.Shape = Enum.PartType.Cylinder
	end
	-- Altar de Odin no meio, com fogo
	local altar = Pieces.block(temple, "Altar", Vector3.new(6, 3, 4), CFrame.new(0, height + 1.5, 0), STONE_DARK, Enum.Material.Slate)
	local brazier = Pieces.decor(Pieces.block(temple, "Braseiro", Vector3.new(3, 0.6, 2), altar.CFrame * CFrame.new(0, 1.8, 0), GOLD, Enum.Material.Neon))
	Pieces.fire(brazier, 6, Color3.fromRGB(255, 160, 60))
end

-- Oeste: colunata.
local function buildColonnade(model: Model)
	local colonnade = Pieces.group(model, "Colunata")
	for i, z in { -36, -24, -12, 0, 12, 24, 36 } do
		if i % 3 ~= 0 then
			column(colonnade, "Coluna" .. i, -48, z, 14)
		else
			Pieces.grounded(colonnade, "Destrocos" .. i, Vector3.new(4, 2, 5), -48, z, i * 20, STONE, Enum.Material.Marble)
		end
	end
	-- Muros baixos (meia altura) para cobertura agachada
	for i, spot in { Vector3.new(-58, 0, -18), Vector3.new(-38, 0, -2), Vector3.new(-58, 0, 16), Vector3.new(-36, 0, 30) } do
		Pieces.grounded(colonnade, "Mureta" .. i, Vector3.new(2, 3.5, 9), spot.X, spot.Z, 0, STONE_DARK, Enum.Material.Cobblestone)
	end
end

-- Leste: muralha com sacada e estátua do corvo.
local function buildWall(model: Model)
	local wall = Pieces.group(model, "Muralha")
	local x = 56
	local height = 10
	local length = 40
	Pieces.block(wall, "Muro", Vector3.new(8, height, length), CFrame.new(x, height / 2, 0), STONE_DARK, Enum.Material.Slate)
	Pieces.block(wall, "Sacada", Vector3.new(10, 0.6, length), CFrame.new(x - 1, height + 0.3, 0), STONE, Enum.Material.Marble)
	-- Ameias do lado de dentro (oeste), com vãos para atirar
	for i = 1, 6 do
		local z = -length / 2 + (i - 0.5) * (length / 6)
		Pieces.block(wall, "Ameia" .. i, Vector3.new(1, 2.5, 3.5), CFrame.new(x - 5.5, height + 1.55, z), STONE, Enum.Material.Slate)
	end
	-- Rampas nas pontas da muralha, chegando nas pontas da sacada
	Pieces.ramp(wall, "RampaNorte", Vector3.new(x + 1, 0, -length / 2 - 22), Vector3.new(x + 1, height, -length / 2), 8, STONE, Enum.Material.Slate, STONE_DARK)
	Pieces.ramp(wall, "RampaSul", Vector3.new(x + 1, 0, length / 2 + 22), Vector3.new(x + 1, height, length / 2), 8, STONE, Enum.Material.Slate, STONE_DARK)

	-- Estátua do corvo de Odin entre o templo e a muralha
	local raven = Pieces.group(wall, "EstatuaCorvo")
	Pieces.grounded(raven, "Pedestal", Vector3.new(7, 3, 7), 34, 0, 0, STONE_DARK, Enum.Material.Slate)
	Pieces.grounded(raven, "Corpo", Vector3.new(4, 5, 6), 34, 0, 0, Color3.fromRGB(40, 40, 46), Enum.Material.Slate, 3)
	Pieces.grounded(raven, "Cabeca", Vector3.new(3, 3, 3), 34, -3.5, 0, Color3.fromRGB(40, 40, 46), Enum.Material.Slate, 7)
	Pieces.decor(Pieces.block(raven, "Bico", Vector3.new(1, 1, 2.5), CFrame.new(34, 8.5, -6), GOLD, Enum.Material.Metal))

	-- Pedras soltas no caminho
	for i, spot in { Vector3.new(40, 0, -30), Vector3.new(42, 0, 28) } do
		Pieces.grounded(wall, "Bloco" .. i, Vector3.new(6, 4, 5), spot.X, spot.Z, i * 30, STONE, Enum.Material.Slate)
	end
end

local function buildBase(model: Model, team: "Corvos" | "Lobos", sideZ: number)
	local base = Pieces.teamBase(model, team, sideZ, WOOD)
	local front = sideZ * (Pieces.SPAWN_Z - 14)
	Pieces.grounded(base, "Cobertura1", Vector3.new(8, 5, 3), -14, front, 0, STONE, Enum.Material.Slate)
	Pieces.grounded(base, "Cobertura2", Vector3.new(8, 5, 3), 14, front, 0, STONE, Enum.Material.Slate)
end

local function setLighting()
	Lighting.ClockTime = 18
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(110, 90, 80)
	Lighting.OutdoorAmbient = Color3.fromRGB(170, 140, 120)
	Lighting.FogColor = Color3.fromRGB(230, 180, 140)
	Lighting.FogEnd = 450
	Pieces.atmosphere("AtmosferaTemplo", 0.3, Color3.fromRGB(240, 190, 150), Color3.fromRGB(170, 110, 90), 1.4)
end

function Templo.build(): Pieces.Arena
	Pieces.clear(MAP_NAME)
	local model = Instance.new("Model")
	model.Name = MAP_NAME

	Pieces.ground(model, GRASS, Enum.Material.Grass, { Color3.fromRGB(120, 116, 108), Color3.fromRGB(98, 94, 88) }, Enum.Material.Slate, 22)
	buildTemple(model)
	buildColonnade(model)
	buildWall(model)
	buildBase(model, "Corvos", -1)
	buildBase(model, "Lobos", 1)

	model.Parent = workspace
	setLighting()
	return { model = model, spawns = Pieces.spawns() }
end

return Templo
