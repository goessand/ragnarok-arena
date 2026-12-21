--!strict
-- Peças em comum dos mapas: blocos, rampas sem vão, pedras, fogo, luz e o contorno da arena. Dono: rk.
-- Todo mapa segue o mesmo esqueleto para caber no contrato e na nevasca:
-- área jogável de 150 x 150 com centro em (0, 0), Corvos ao norte (z = -62), Lobos ao sul (z = +62).
--
-- API pública: as funções abaixo, usadas pelos módulos de mapa desta pasta.

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

export type Arena = {
	model: Model,
	spawns: { [Types.TeamName]: { CFrame } },
}

local Pieces = {}

Pieces.HALF = 75 -- metade do lado da área jogável
Pieces.SPAWN_Z = 62
Pieces.SPAWN_HEIGHT = 4
Pieces.SPAWN_XS = { -10, 0, 10 }
Pieces.BARRIER_HEIGHT = 80

Pieces.TEAM_COLORS = {
	Corvos = Color3.fromRGB(60, 90, 160),
	Lobos = Color3.fromRGB(170, 60, 50),
} :: { [Types.TeamName]: Color3 }

function Pieces.block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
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

-- Peça só de enfeite: não colide, não é atingida por projéteis.
function Pieces.decor(part: BasePart): BasePart
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

function Pieces.group(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

-- Bloco apoiado no chão (y = base), girado em graus no eixo vertical.
function Pieces.grounded(
	parent: Instance,
	name: string,
	size: Vector3,
	x: number,
	z: number,
	yaw: number,
	color: Color3,
	material: Enum.Material?,
	base: number?
): Part
	local y = (base or 0) + size.Y / 2
	return Pieces.block(parent, name, size, CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw), 0), color, material)
end

-- Cunha cuja face inclinada desce na direção de `lowSide` (vetor horizontal).
function Pieces.wedge(parent: Instance, name: string, size: Vector3, center: Vector3, lowSide: Vector3, color: Color3, material: Enum.Material): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.CFrame = CFrame.lookAt(center, center + lowSide)
	wedge.Anchored = true
	wedge.Color = color
	wedge.Material = material
	wedge.Parent = parent
	return wedge
end

-- Rampa de `from` (pé) até `to` (topo), com a face de cima passando pelos dois pontos e um calço
-- embaixo para não sobrar vão onde alguém fique preso.
function Pieces.ramp(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	width: number,
	color: Color3,
	material: Enum.Material,
	fillColor: Color3?
)
	local thickness = 1
	local length = (to - from).Magnitude
	local middle = (from + to) / 2
	Pieces.block(parent, name, Vector3.new(width, thickness, length), CFrame.lookAt(middle, to) * CFrame.new(0, -thickness / 2, 0), color, material)
	local height = to.Y - from.Y
	if height > 2 then
		local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
		local base = Vector3.new(middle.X, from.Y + (height - thickness) / 2, middle.Z)
		Pieces.wedge(parent, name .. "Calco", Vector3.new(width, height - thickness, flat.Magnitude), base, -flat, fillColor or color, material)
	end
end

function Pieces.fire(parent: BasePart, size: number, color: Color3)
	local fire = Instance.new("Fire")
	fire.Size = size
	fire.Heat = size * 1.5
	fire.Color = color
	fire.SecondaryColor = Color3.fromRGB(255, 220, 120)
	fire.Parent = parent
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = size * 4
	light.Brightness = 1.5
	light.Shadows = true
	light.Parent = parent
end

function Pieces.smoke(parent: BasePart, color: Color3)
	local smoke = Instance.new("Smoke")
	smoke.Color = color
	smoke.Opacity = 0.15
	smoke.RiseVelocity = 6
	smoke.Size = 6
	smoke.Parent = parent
end

-- Chão, paredões em volta (visual) e paredes invisíveis de 80 de altura.
function Pieces.ground(model: Model, floorColor: Color3, floorMaterial: Enum.Material, wallColors: { Color3 }, wallMaterial: Enum.Material, wallHeight: number)
	local HALF = Pieces.HALF
	local ground = Pieces.group(model, "Terreno")
	Pieces.block(ground, "Chao", Vector3.new(HALF * 2 + 10, 4, HALF * 2 + 10), CFrame.new(0, -2, 0), floorColor, floorMaterial)

	type Side = { alongX: boolean, sign: number }
	local sides: { Side } = {
		{ alongX = true, sign = -1 },
		{ alongX = true, sign = 1 },
		{ alongX = false, sign = -1 },
		{ alongX = false, sign = 1 },
	}
	local walls = Pieces.group(ground, "Contorno")
	local span = HALF * 2 + 30
	local count = 9
	for i, side in sides do
		local offsetOut = side.sign * (HALF + 6)
		for j = 1, count do
			local t = (j - 0.5) / count - 0.5
			local height = wallHeight + ((i * 7 + j * 13) % 5) * 4
			local chunk = if side.alongX then Vector3.new(span / count + 4, height, 14) else Vector3.new(14, height, span / count + 4)
			local position = if side.alongX then Vector3.new(t * span, height / 2, offsetOut) else Vector3.new(offsetOut, height / 2, t * span)
			Pieces.block(
				walls,
				string.format("Parede%d_%d", i, j),
				chunk,
				CFrame.new(position) * CFrame.Angles(0, math.rad(((i + j) % 3 - 1) * 4), 0),
				wallColors[(j % #wallColors) + 1],
				wallMaterial
			)
		end
		local barrierSize = if side.alongX then Vector3.new(span, Pieces.BARRIER_HEIGHT, 2) else Vector3.new(2, Pieces.BARRIER_HEIGHT, span)
		local barrierPos = if side.alongX
			then Vector3.new(0, Pieces.BARRIER_HEIGHT / 2, side.sign * (HALF + 1))
			else Vector3.new(side.sign * (HALF + 1), Pieces.BARRIER_HEIGHT / 2, 0)
		local barrier = Pieces.block(ground, "Barreira" .. i, barrierSize, CFrame.new(barrierPos), floorColor)
		barrier.Transparency = 1
		barrier.CastShadow = false
	end
end

-- Marca colorida no nascimento de cada time e estandartes atrás dela.
function Pieces.teamBase(model: Model, team: Types.TeamName, sideZ: number, poleColor: Color3): Model
	local base = Pieces.group(model, "Base" .. team)
	local color = Pieces.TEAM_COLORS[team]
	local z = sideZ * Pieces.SPAWN_Z
	Pieces.block(base, "Marca", Vector3.new(30, 0.2, 10), CFrame.new(0, 0.1, z), color, Enum.Material.Neon)
	local backZ = sideZ * (Pieces.SPAWN_Z + 7)
	for _, x in { -16, 16 } do
		Pieces.block(base, "Poste" .. x, Vector3.new(0.6, 12, 0.6), CFrame.new(x, 6, backZ), poleColor, Enum.Material.Wood)
		Pieces.decor(Pieces.block(base, "Estandarte" .. x, Vector3.new(3, 5, 0.2), CFrame.new(x + 1.6 * math.sign(x), 9.5, backZ), color, Enum.Material.Fabric))
	end
	return base
end

-- Apaga a cópia anterior do mapa e sobras de outros lugares do Studio.
function Pieces.clear(name: string)
	for _, leftover in { name, "ArenaDeTeste", "Baseplate" } do
		local old = workspace:FindFirstChild(leftover)
		if old ~= nil then
			old:Destroy()
		end
	end
end

function Pieces.spawns(): { [Types.TeamName]: { CFrame } }
	local function line(z: number): { CFrame }
		local list = {}
		for _, x in Pieces.SPAWN_XS do
			table.insert(list, CFrame.lookAt(Vector3.new(x, Pieces.SPAWN_HEIGHT, z), Vector3.new(x, Pieces.SPAWN_HEIGHT, 0)))
		end
		return list
	end
	return { Corvos = line(-Pieces.SPAWN_Z), Lobos = line(Pieces.SPAWN_Z) }
end

-- Troca a atmosfera do mapa anterior pela deste.
function Pieces.atmosphere(name: string, density: number, color: Color3, decay: Color3, haze: number)
	local Lighting = game:GetService("Lighting")
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") then
			child:Destroy()
		end
	end
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = name
	atmosphere.Density = density
	atmosphere.Offset = 0.1
	atmosphere.Color = color
	atmosphere.Decay = decay
	atmosphere.Glare = 0
	atmosphere.Haze = haze
	atmosphere.Parent = Lighting
end

return Pieces
