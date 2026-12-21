--!strict
-- Mapa Fiorde: vale de neve entre penhascos, à beira de um fiorde congelado. Dono: rk.
-- Pequeno, vertical e com três rotas entre as bases (Corvos ao norte, Lobos ao sul):
--   Oeste:  trilha alta no penhasco (altura 10), com muretas para quem joga de arco.
--   Centro: Pedra das Runas, um platô (altura 8) com rampas para as duas bases.
--   Leste:  fiorde congelado, com um drakkar encalhado que dá cobertura e um convés alto.
-- O terreno é feito de peças simples e sem buracos, para os bots (que andam em linha reta e pulam)
-- não ficarem presos.
--
-- API pública:
--   Fiorde.build(): Arena   -- contrato no CLAUDE.md; o model fica em workspace com o nome "Fiorde"

local Lighting = game:GetService("Lighting")

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

export type Arena = {
	model: Model,
	spawns: { [Types.TeamName]: { CFrame } },
}

local Fiorde = {}

local MAP_NAME = "Fiorde"
local HALF = 75 -- metade do lado da área jogável
local BARRIER_HEIGHT = 80
local SPAWN_Z = 62
local SPAWN_HEIGHT = 4
local SPAWN_XS = { -10, 0, 10 }

local CENTER_HEIGHT = 8
local LEDGE_HEIGHT = 10

local SNOW = Color3.fromRGB(236, 241, 246)
local ROCK = Color3.fromRGB(96, 100, 108)
local ROCK_DARK = Color3.fromRGB(70, 74, 82)
local ICE = Color3.fromRGB(170, 205, 230)
local WOOD = Color3.fromRGB(104, 74, 48)
local WOOD_DARK = Color3.fromRGB(72, 50, 34)
local SAIL = Color3.fromRGB(170, 50, 45)
local RUNE = Color3.fromRGB(120, 200, 255)

local TEAM_COLORS: { [Types.TeamName]: Color3 } = {
	Corvos = Color3.fromRGB(60, 90, 160),
	Lobos = Color3.fromRGB(170, 60, 50),
}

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

local function folder(parent: Instance, name: string): Model
	local group = Instance.new("Model")
	group.Name = name
	group.Parent = parent
	return group
end

-- Pedra de cobertura apoiada no chão (y = base), girada em graus no eixo vertical.
local function rock(parent: Instance, name: string, size: Vector3, x: number, z: number, yaw: number, base: number?)
	local y = (base or 0) + size.Y / 2
	block(parent, name, size, CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw), 0), ROCK, Enum.Material.Slate)
end

-- Rampa de `from` (pé) até `to` (topo), com a face de cima passando pelos dois pontos.
local function ramp(parent: Instance, name: string, from: Vector3, to: Vector3, width: number, color: Color3, material: Enum.Material)
	local thickness = 1
	local length = (to - from).Magnitude
	local middle = (from + to) / 2
	local cframe = CFrame.lookAt(middle, to) * CFrame.new(0, -thickness / 2, 0)
	block(parent, name, Vector3.new(width, thickness, length), cframe, color, material)
	-- Calço embaixo da rampa, para não sobrar vão onde alguém fique preso
	local height = to.Y - from.Y
	if height > 2 then
		local wedge = Instance.new("WedgePart")
		wedge.Name = name .. "Calco"
		local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
		wedge.Size = Vector3.new(width, height - thickness, flat.Magnitude)
		local base = Vector3.new(middle.X, from.Y + (height - thickness) / 2, middle.Z)
		-- A face inclinada da WedgePart desce na direção do LookVector: apontar para o pé da rampa.
		wedge.CFrame = CFrame.lookAt(base, base - flat)
		wedge.Anchored = true
		wedge.Color = ROCK_DARK
		wedge.Material = Enum.Material.Slate
		wedge.Parent = parent
	end
end

local function buildGround(model: Model)
	local ground = folder(model, "Terreno")
	block(ground, "Chao", Vector3.new(HALF * 2 + 10, 4, HALF * 2 + 10), CFrame.new(0, -2, 0), SNOW, Enum.Material.Snow)

	-- Penhascos em volta (visual) e paredes invisíveis (ninguém sai, nem pulando)
	local sides = {
		{ Vector3.new(HALF * 2 + 30, 1, 12), Vector3.new(0, 0, -HALF - 6) },
		{ Vector3.new(HALF * 2 + 30, 1, 12), Vector3.new(0, 0, HALF + 6) },
		{ Vector3.new(12, 1, HALF * 2 + 30), Vector3.new(-HALF - 6, 0, 0) },
		{ Vector3.new(12, 1, HALF * 2 + 30), Vector3.new(HALF + 6, 0, 0) },
	}
	local cliffs = folder(ground, "Penhascos")
	for i, side in sides do
		local size, position = side[1], side[2]
		local alongX = size.X > size.Z
		local count = 9
		local span = if alongX then size.X else size.Z
		for j = 1, count do
			local t = (j - 0.5) / count - 0.5
			local height = 26 + ((i * 7 + j * 13) % 5) * 5
			local offset = if alongX then Vector3.new(t * span, 0, 0) else Vector3.new(0, 0, t * span)
			local chunk = if alongX
				then Vector3.new(span / count + 4, height, 14)
				else Vector3.new(14, height, span / count + 4)
			local yaw = ((i + j) % 3 - 1) * 4
			block(
				cliffs,
				string.format("Penhasco%d_%d", i, j),
				chunk,
				CFrame.new(position + offset + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, math.rad(yaw), 0),
				if j % 2 == 0 then ROCK else ROCK_DARK,
				Enum.Material.Slate
			)
		end
		local barrier = block(
			ground,
			"Barreira" .. i,
			Vector3.new(if alongX then size.X else 2, BARRIER_HEIGHT, if alongX then 2 else size.Z),
			CFrame.new(
				if alongX then 0 else math.sign(position.X) * (HALF + 1),
				BARRIER_HEIGHT / 2,
				if alongX then math.sign(position.Z) * (HALF + 1) else 0
			),
			SNOW
		)
		barrier.Transparency = 1
		barrier.CastShadow = false
	end
end

-- Rota oeste: trilha alta no penhasco, de x = -52 até dentro do penhasco (sem vão na parede).
local function buildLedge(model: Model)
	local ledge = folder(model, "TrilhaDoPenhasco")
	local x0, x1 = -HALF - 1, -52
	local width = x1 - x0
	local centerX = (x0 + x1) / 2
	local z0, z1 = -34, 34
	block(
		ledge,
		"Trilha",
		Vector3.new(width, LEDGE_HEIGHT, z1 - z0),
		CFrame.new(centerX, LEDGE_HEIGHT / 2, 0),
		ROCK,
		Enum.Material.Slate
	)
	block(ledge, "NeveDaTrilha", Vector3.new(width, 0.4, z1 - z0), CFrame.new(centerX, LEDGE_HEIGHT + 0.2, 0), SNOW, Enum.Material.Snow)
	local rampX = x1 - 7
	ramp(ledge, "RampaNorte", Vector3.new(rampX, 0, -56), Vector3.new(rampX, LEDGE_HEIGHT, z0), 12, WOOD, Enum.Material.WoodPlanks)
	ramp(ledge, "RampaSul", Vector3.new(rampX, 0, 56), Vector3.new(rampX, LEDGE_HEIGHT, z1), 12, WOOD, Enum.Material.WoodPlanks)

	-- Muretas na borda virada para o centro: cobertura para arqueiros
	for i, z in { -24, -6, 12, 28 } do
		block(
			ledge,
			"Mureta" .. i,
			Vector3.new(2, 3.5, 7),
			CFrame.new(x1 - 1, LEDGE_HEIGHT + 1.75, z),
			ROCK_DARK,
			Enum.Material.Cobblestone
		)
	end

	-- Pedras no caminho de baixo, entre a trilha e o centro
	rock(ledge, "PedraBaixa1", Vector3.new(6, 5, 5), -40, -24, 12)
	rock(ledge, "PedraBaixa2", Vector3.new(5, 6, 7), -36, 4, -20)
	rock(ledge, "PedraBaixa3", Vector3.new(7, 4, 5), -42, 26, 35)
end

-- Rota do centro: Pedra das Runas.
local function buildCenter(model: Model)
	local center = folder(model, "PedraDasRunas")
	local size = 20
	block(center, "Plato", Vector3.new(size, CENTER_HEIGHT, size), CFrame.new(0, CENTER_HEIGHT / 2, 0), ROCK, Enum.Material.Slate)
	block(center, "NeveDoPlato", Vector3.new(size, 0.4, size), CFrame.new(0, CENTER_HEIGHT + 0.2, 0), SNOW, Enum.Material.Snow)
	local edge = size / 2
	ramp(center, "RampaNorte", Vector3.new(0, 0, -edge - 18), Vector3.new(0, CENTER_HEIGHT, -edge), 10, ROCK_DARK, Enum.Material.Cobblestone)
	ramp(center, "RampaSul", Vector3.new(0, 0, edge + 18), Vector3.new(0, CENTER_HEIGHT, edge), 10, ROCK_DARK, Enum.Material.Cobblestone)

	-- Três pedras rúnicas em cima: dão cobertura sem fechar o platô
	local runes = { Vector3.new(-6, 0, -3), Vector3.new(6, 0, -3), Vector3.new(0, 0, 6) }
	for i, offset in runes do
		local stone = block(
			center,
			"PedraRunica" .. i,
			Vector3.new(2.5, 6, 1.5),
			CFrame.new(offset.X, CENTER_HEIGHT + 3, offset.Z) * CFrame.Angles(0, math.rad(i * 40), 0),
			ROCK_DARK,
			Enum.Material.Slate
		)
		local glow = block(
			center,
			"Runa" .. i,
			Vector3.new(0.8, 3, 0.1),
			stone.CFrame * CFrame.new(0, 0.5, -0.8),
			RUNE,
			Enum.Material.Neon
		)
		glow.CanCollide = false
		glow.CanQuery = false
		local light = Instance.new("PointLight")
		light.Color = RUNE
		light.Range = 10
		light.Brightness = 1.2
		light.Parent = glow
	end

	-- Cobertura em volta do platô
	rock(center, "Pedra1", Vector3.new(7, 5, 4), -20, -20, 25)
	rock(center, "Pedra2", Vector3.new(7, 5, 4), 20, 20, 25)
	rock(center, "Pedra3", Vector3.new(4, 4, 6), 18, -22, -15)
	rock(center, "Pedra4", Vector3.new(4, 4, 6), -18, 22, -15)
end

-- Rota leste: fiorde congelado com o drakkar encalhado.
local function buildFjord(model: Model)
	local fjord = folder(model, "FiordeCongelado")
	local x0, x1 = 34, HALF
	local centerX = (x0 + x1) / 2
	local width = x1 - x0
	block(fjord, "Gelo", Vector3.new(width, 0.2, 110), CFrame.new(centerX, 0.1, 0), ICE, Enum.Material.Glacier)
	-- Margens de neve que separam o gelo do vale
	block(fjord, "MargemNorte", Vector3.new(width, 0.6, 8), CFrame.new(centerX, 0.3, -55), SNOW, Enum.Material.Snow)
	block(fjord, "MargemSul", Vector3.new(width, 0.6, 8), CFrame.new(centerX, 0.3, 55), SNOW, Enum.Material.Snow)

	-- Blocos de gelo quebrado
	for i, spot in { Vector3.new(44, 0, -32), Vector3.new(66, 0, -20), Vector3.new(42, 0, 24), Vector3.new(64, 0, 36) } do
		block(
			fjord,
			"BlocoDeGelo" .. i,
			Vector3.new(5, 3.5, 4),
			CFrame.new(spot.X, 1.75, spot.Z) * CFrame.Angles(0, math.rad(i * 30), math.rad(6)),
			ICE,
			Enum.Material.Ice
		)
	end

	-- Drakkar ao longo do fiorde, com convés alto (4) e prancha para subir
	local ship = folder(fjord, "Drakkar")
	local shipX = 56
	local deckHeight = 4
	local hullLength = 30
	local hullWidth = 9
	block(ship, "Casco", Vector3.new(hullWidth, deckHeight, hullLength), CFrame.new(shipX, deckHeight / 2, 0), WOOD_DARK, Enum.Material.WoodPlanks)
	block(ship, "Conves", Vector3.new(hullWidth - 1, 0.4, hullLength), CFrame.new(shipX, deckHeight + 0.2, 0), WOOD, Enum.Material.WoodPlanks)
	-- Amuradas: a do lado do vale tem aberturas onde chegam as pranchas (z = -6 e z = 8)
	local plankZs = { -6, 8 }
	local railX = shipX - hullWidth / 2 + 0.4
	block(ship, "AmuradaLeste", Vector3.new(0.8, 2.5, hullLength - 6), CFrame.new(shipX + hullWidth / 2 - 0.4, deckHeight + 1.25, 0), WOOD_DARK, Enum.Material.WoodPlanks)
	local railStops = { -(hullLength / 2 - 3), plankZs[1] - 2.5, plankZs[1] + 2.5, plankZs[2] - 2.5, plankZs[2] + 2.5, hullLength / 2 - 3 }
	for i = 1, #railStops, 2 do
		local from, to = railStops[i], railStops[i + 1]
		block(ship, "AmuradaOeste" .. i, Vector3.new(0.8, 2.5, to - from), CFrame.new(railX, deckHeight + 1.25, (from + to) / 2), WOOD_DARK, Enum.Material.WoodPlanks)
	end
	-- Proa e popa em cunha
	for _, dir in { -1, 1 } do
		local tip = Instance.new("WedgePart")
		tip.Name = if dir < 0 then "Proa" else "Popa"
		tip.Size = Vector3.new(hullWidth, deckHeight + 3, 6)
		tip.CFrame = CFrame.lookAt(
			Vector3.new(shipX, (deckHeight + 3) / 2, dir * (hullLength / 2 + 3)),
			Vector3.new(shipX, (deckHeight + 3) / 2, 0)
		)
		tip.Anchored = true
		tip.Color = WOOD_DARK
		tip.Material = Enum.Material.WoodPlanks
		tip.Parent = ship
	end
	-- Mastro e vela rasgada
	block(ship, "Mastro", Vector3.new(1.2, 22, 1.2), CFrame.new(shipX, deckHeight + 11, 2), WOOD, Enum.Material.Wood)
	block(ship, "Verga", Vector3.new(12, 0.8, 0.8), CFrame.new(shipX, deckHeight + 19, 2), WOOD, Enum.Material.Wood)
	local sail = block(ship, "Vela", Vector3.new(11, 9, 0.3), CFrame.new(shipX, deckHeight + 14, 2.6) * CFrame.Angles(math.rad(-6), 0, 0), SAIL, Enum.Material.Fabric)
	sail.CanCollide = false
	-- Prancha do lado do vale
	for i, z in plankZs do
		ramp(ship, "Prancha" .. i, Vector3.new(shipX - hullWidth / 2 - 9, 0.2, z), Vector3.new(shipX - hullWidth / 2, deckHeight, z), 4, WOOD, Enum.Material.WoodPlanks)
	end
end

-- Base de cada time: paliçada atrás, estandartes e cobertura na frente do nascimento.
local function buildBase(model: Model, team: Types.TeamName, sideZ: number)
	local base = folder(model, "Base" .. team)
	local color = TEAM_COLORS[team]
	local z = sideZ * SPAWN_Z
	block(base, "Marca", Vector3.new(30, 0.2, 10), CFrame.new(0, 0.1, z), color, Enum.Material.Neon)

	-- Paliçada: troncos lado a lado
	local backZ = sideZ * (SPAWN_Z + 9)
	for i = -7, 7 do
		local height = 9 + (i % 2) * 1.5
		block(base, "Tronco" .. (i + 8), Vector3.new(1.8, height, 1.8), CFrame.new(i * 2, height / 2, backZ), WOOD_DARK, Enum.Material.Wood)
	end
	-- Estandartes
	for _, x in { -16, 16 } do
		block(base, "Poste" .. x, Vector3.new(0.6, 12, 0.6), CFrame.new(x, 6, backZ - sideZ * 2), WOOD, Enum.Material.Wood)
		local flag = block(base, "Estandarte" .. x, Vector3.new(3, 5, 0.2), CFrame.new(x + 1.6 * math.sign(x), 9.5, backZ - sideZ * 2), color, Enum.Material.Fabric)
		flag.CanCollide = false
	end
	-- Cobertura logo à frente (para não nascer na mira do platô)
	local front = sideZ * (SPAWN_Z - 14)
	rock(base, "Cobertura1", Vector3.new(8, 5, 3), -14, front, 0)
	rock(base, "Cobertura2", Vector3.new(8, 5, 3), 14, front, 0)
	block(base, "Caixotes", Vector3.new(4, 4, 4), CFrame.new(0, 2, front + sideZ * 2), WOOD, Enum.Material.WoodPlanks)
end

local function setLighting()
	Lighting.ClockTime = 8.5
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(90, 100, 120)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 165, 185)
	Lighting.FogColor = Color3.fromRGB(195, 208, 225)
	Lighting.FogEnd = 400

	local atmosphere = Lighting:FindFirstChild("AtmosferaFiorde")
	if atmosphere == nil then
		local created = Instance.new("Atmosphere")
		created.Name = "AtmosferaFiorde"
		created.Density = 0.32
		created.Offset = 0.1
		created.Color = Color3.fromRGB(200, 214, 230)
		created.Decay = Color3.fromRGB(120, 135, 160)
		created.Glare = 0
		created.Haze = 1.6
		created.Parent = Lighting
	end
end

-- Neve caindo sobre a área jogável.
local function addSnowfall(model: Model)
	local sky = block(model, "CeuDeNeve", Vector3.new(HALF * 2, 1, HALF * 2), CFrame.new(0, 60, 0), SNOW)
	sky.Transparency = 1
	sky.CanCollide = false
	sky.CanQuery = false
	sky.CanTouch = false
	sky.CastShadow = false
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Neve"
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
	emitter.LightEmission = 0.2
	emitter.Size = NumberSequence.new(0.25)
	emitter.Transparency = NumberSequence.new(0.2)
	emitter.Lifetime = NumberRange.new(10, 14)
	emitter.Rate = 120
	emitter.Speed = NumberRange.new(4, 7)
	emitter.SpreadAngle = Vector2.new(15, 15)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Acceleration = Vector3.new(1.5, 0, 0.5)
	emitter.Parent = sky
end

local function spawnLine(z: number): { CFrame }
	local list = {}
	for _, x in SPAWN_XS do
		table.insert(list, CFrame.lookAt(Vector3.new(x, SPAWN_HEIGHT, z), Vector3.new(x, SPAWN_HEIGHT, 0)))
	end
	return list
end

function Fiorde.build(): Arena
	local existing = workspace:FindFirstChild(MAP_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	for _, leftover in { "ArenaDeTeste", "Baseplate" } do
		local old = workspace:FindFirstChild(leftover)
		if old ~= nil then
			old:Destroy()
		end
	end

	local model = Instance.new("Model")
	model.Name = MAP_NAME

	buildGround(model)
	buildLedge(model)
	buildCenter(model)
	buildFjord(model)
	buildBase(model, "Corvos", -1)
	buildBase(model, "Lobos", 1)
	addSnowfall(model)

	model.Parent = workspace
	setLighting()

	return {
		model = model,
		spawns = {
			Corvos = spawnLine(-SPAWN_Z),
			Lobos = spawnLine(SPAWN_Z),
		},
	}
end

return Fiorde
