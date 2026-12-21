--!strict
-- Salão do lobby: um salão viking com fogueira no meio, onde os jogadores esperam a fila. Dono: rk.
--
-- API pública:
--   Hall.build(): Model   -- monta em workspace com o nome "SalaoDoLobby" (apaga a cópia anterior)

local Lighting = game:GetService("Lighting")

local Hall = {}

local NAME = "SalaoDoLobby"
local LENGTH = 90
local WIDTH = 44
local WALL_HEIGHT = 14

local WOOD = Color3.fromRGB(104, 74, 48)
local WOOD_DARK = Color3.fromRGB(66, 46, 31)
local STONE = Color3.fromRGB(96, 100, 108)
local FIRE = Color3.fromRGB(255, 140, 50)

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function Hall.build(): Model
	local existing = workspace:FindFirstChild(NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil then
		baseplate:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = NAME

	local halfL, halfW = LENGTH / 2, WIDTH / 2
	block(model, "Piso", Vector3.new(WIDTH, 2, LENGTH), CFrame.new(0, -1, 0), WOOD, Enum.Material.WoodPlanks)

	-- Paredes de troncos e telhado em duas águas
	block(model, "ParedeL", Vector3.new(2, WALL_HEIGHT, LENGTH), CFrame.new(halfW + 1, WALL_HEIGHT / 2, 0), WOOD_DARK, Enum.Material.Wood)
	block(model, "ParedeO", Vector3.new(2, WALL_HEIGHT, LENGTH), CFrame.new(-halfW - 1, WALL_HEIGHT / 2, 0), WOOD_DARK, Enum.Material.Wood)
	block(model, "ParedeN", Vector3.new(WIDTH + 4, WALL_HEIGHT, 2), CFrame.new(0, WALL_HEIGHT / 2, -halfL - 1), WOOD_DARK, Enum.Material.Wood)
	block(model, "ParedeS", Vector3.new(WIDTH + 4, WALL_HEIGHT, 2), CFrame.new(0, WALL_HEIGHT / 2, halfL + 1), WOOD_DARK, Enum.Material.Wood)
	local roofAngle = math.rad(30)
	local roofWidth = (halfW + 3) / math.cos(roofAngle)
	local roofRise = math.tan(roofAngle) * (halfW + 3) / 2
	for _, side in { -1, 1 } do
		block(
			model,
			if side < 0 then "TelhadoO" else "TelhadoL",
			Vector3.new(roofWidth, 1.5, LENGTH + 6),
			CFrame.new(side * (halfW + 3) / 2, WALL_HEIGHT + roofRise, 0) * CFrame.Angles(0, 0, side * -roofAngle),
			WOOD_DARK,
			Enum.Material.WoodPlanks
		)
	end

	-- Pilares ao longo do salão
	for _, z in { -30, -10, 10, 30 } do
		for _, x in { -halfW + 6, halfW - 6 } do
			block(model, "Pilar", Vector3.new(2, WALL_HEIGHT + 4, 2), CFrame.new(x, (WALL_HEIGHT + 4) / 2, z), WOOD, Enum.Material.Wood)
		end
	end

	-- Fogueira comprida no meio
	block(model, "Lareira", Vector3.new(8, 1, 24), CFrame.new(0, 0.5, 0), STONE, Enum.Material.Cobblestone)
	local embers = block(model, "Brasas", Vector3.new(5, 0.4, 20), CFrame.new(0, 1.2, 0), FIRE, Enum.Material.Neon)
	embers.CanCollide = false
	local fire = Instance.new("Fire")
	fire.Size = 8
	fire.Heat = 12
	fire.Color = FIRE
	fire.SecondaryColor = Color3.fromRGB(255, 220, 120)
	fire.Parent = embers
	local light = Instance.new("PointLight")
	light.Color = FIRE
	light.Range = 40
	light.Brightness = 2
	light.Parent = embers

	-- Bancos dos dois lados da fogueira
	for _, x in { -9, 9 } do
		block(model, "Banco", Vector3.new(3, 2, 26), CFrame.new(x, 1, 0), WOOD, Enum.Material.WoodPlanks)
	end

	-- Estandartes dos dois times no fundo
	type Banner = { team: string, x: number, color: Color3 }
	local banners: { Banner } = {
		{ team = "Corvos", x = -10, color = Color3.fromRGB(60, 90, 160) },
		{ team = "Lobos", x = 10, color = Color3.fromRGB(170, 60, 50) },
	}
	for _, data in banners do
		local banner = block(model, "Estandarte" .. data.team, Vector3.new(6, 10, 0.3), CFrame.new(data.x, 8, -halfL + 0.4), data.color, Enum.Material.Fabric)
		banner.CanCollide = false
	end

	-- Nascimento perto da porta (sul)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Nascimento"
	spawn.Size = Vector3.new(10, 1, 6)
	spawn.CFrame = CFrame.new(0, 0.5, halfL - 8)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Parent = model

	model.Parent = workspace

	Lighting.ClockTime = 20
	Lighting.Ambient = Color3.fromRGB(70, 55, 45)
	Lighting.OutdoorAmbient = Color3.fromRGB(60, 55, 60)

	return model
end

return Hall
