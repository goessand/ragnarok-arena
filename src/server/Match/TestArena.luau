--!strict
-- Arena cinza para testar o combate. Dono: João.
-- Provisória: na etapa 2 os mapas de verdade do rk (src/server/Worlds) substituem esta arena.
-- Contrato que um mapa precisa cumprir: devolver os pontos de nascimento de cada time.

local Lighting = game:GetService("Lighting")

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

export type Arena = {
	model: Model,
	spawns: { [Types.TeamName]: { CFrame } },
}

local TestArena = {}

local SIZE = 140
local WALL_HEIGHT = 24

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	part.Material = material or Enum.Material.Slate
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function TestArena.build(): Arena
	local existing = workspace:FindFirstChild("ArenaDeTeste")
	if existing ~= nil then
		existing:Destroy()
	end
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil then
		baseplate:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "ArenaDeTeste"

	local stone = Color3.fromRGB(110, 112, 118)
	local dark = Color3.fromRGB(80, 82, 88)
	local wood = Color3.fromRGB(105, 75, 50)
	local snow = Color3.fromRGB(235, 240, 245)

	-- Chão e paredes
	block(model, "Chao", Vector3.new(SIZE, 2, SIZE), CFrame.new(0, -1, 0), snow, Enum.Material.Snow)
	local half = SIZE / 2
	block(model, "ParedeN", Vector3.new(SIZE, WALL_HEIGHT, 2), CFrame.new(0, WALL_HEIGHT / 2, -half), dark)
	block(model, "ParedeS", Vector3.new(SIZE, WALL_HEIGHT, 2), CFrame.new(0, WALL_HEIGHT / 2, half), dark)
	block(model, "ParedeL", Vector3.new(2, WALL_HEIGHT, SIZE), CFrame.new(half, WALL_HEIGHT / 2, 0), dark)
	block(model, "ParedeO", Vector3.new(2, WALL_HEIGHT, SIZE), CFrame.new(-half, WALL_HEIGHT / 2, 0), dark)

	-- Plataforma alta no centro, com duas rampas (o "altar")
	block(model, "Altar", Vector3.new(18, 8, 18), CFrame.new(0, 4, 0), stone)
	local rampAngle = math.atan2(8, 19)
	local rampLength = math.sqrt(8 * 8 + 19 * 19)
	block(model, "RampaL", Vector3.new(rampLength, 1, 10), CFrame.new(18.5, 3.6, 0) * CFrame.Angles(0, 0, -rampAngle), wood, Enum.Material.WoodPlanks)
	block(model, "RampaO", Vector3.new(rampLength, 1, 10), CFrame.new(-18.5, 3.6, 0) * CFrame.Angles(0, 0, rampAngle), wood, Enum.Material.WoodPlanks)

	-- Coberturas: três rotas (esquerda, centro, direita)
	local covers = {
		{ Vector3.new(10, 6, 2), Vector3.new(-40, 3, -18) },
		{ Vector3.new(10, 6, 2), Vector3.new(40, 3, -18) },
		{ Vector3.new(10, 6, 2), Vector3.new(-40, 3, 18) },
		{ Vector3.new(10, 6, 2), Vector3.new(40, 3, 18) },
		{ Vector3.new(2, 6, 12), Vector3.new(-20, 3, -34) },
		{ Vector3.new(2, 6, 12), Vector3.new(20, 3, 34) },
		{ Vector3.new(6, 4, 6), Vector3.new(0, 2, -30) },
		{ Vector3.new(6, 4, 6), Vector3.new(0, 2, 30) },
		{ Vector3.new(14, 10, 4), Vector3.new(-50, 5, 0) },
		{ Vector3.new(14, 10, 4), Vector3.new(50, 5, 0) },
	}
	for i, cover in covers do
		block(model, "Cobertura" .. i, cover[1], CFrame.new(cover[2]), stone)
	end

	-- Bases dos times
	block(model, "BaseCorvos", Vector3.new(30, 0.2, 10), CFrame.new(0, 0.1, -60), Color3.fromRGB(60, 90, 160), Enum.Material.Neon)
	block(model, "BaseLobos", Vector3.new(30, 0.2, 10), CFrame.new(0, 0.1, 60), Color3.fromRGB(170, 60, 50), Enum.Material.Neon)

	model.Parent = workspace

	Lighting.ClockTime = 15
	Lighting.FogColor = Color3.fromRGB(200, 210, 225)
	Lighting.FogEnd = 400

	local function line(z: number, faceZ: number): { CFrame }
		local list = {}
		for _, x in { -10, 0, 10 } do
			table.insert(list, CFrame.lookAt(Vector3.new(x, 4, z), Vector3.new(x, 4, faceZ)))
		end
		return list
	end

	return {
		model = model,
		spawns = {
			Corvos = line(-58, 0),
			Lobos = line(58, 0),
		},
	}
end

return TestArena
