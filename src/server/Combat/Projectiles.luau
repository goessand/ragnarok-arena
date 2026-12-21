--!strict
-- Projéteis simulados no servidor: machado, flecha e lança, com queda (gravidade).
-- Uso interno do Combat. Quem acerta é decidido aqui, nunca no cliente.

local RunService = game:GetService("RunService")

local CombatConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Combat)

export type Kind = "Axe" | "Arrow" | "Spear"

export type Spec = {
	kind: Kind,
	origin: Vector3,
	velocity: Vector3,
	gravityScale: number,
	exclude: { Instance },
	-- Chamado quando acerta um personagem. Devolve nada.
	onHitCharacter: (character: Model, position: Vector3, fromPosition: Vector3) -> (),
	-- Chamado quando acerta o cenário (ou quando o tempo acaba, com normal nil).
	onHitWorld: (position: Vector3, normal: Vector3?) -> (),
}

type Active = {
	spec: Spec,
	position: Vector3,
	velocity: Vector3,
	bornAt: number,
	part: BasePart,
	params: RaycastParams,
}

local Projectiles = {}

local active: { Active } = {}
local folder: Folder

local LOOKS: { [Kind]: { size: Vector3, color: Color3, material: Enum.Material } } = {
	Axe = { size = Vector3.new(0.4, 1.2, 1.6), color = Color3.fromRGB(120, 85, 55), material = Enum.Material.Wood },
	Arrow = { size = Vector3.new(0.15, 0.15, 2.4), color = Color3.fromRGB(200, 190, 160), material = Enum.Material.Wood },
	Spear = { size = Vector3.new(0.25, 0.25, 4.5), color = Color3.fromRGB(150, 150, 160), material = Enum.Material.Metal },
}

local function makePart(kind: Kind): BasePart
	local look = LOOKS[kind]
	local part = Instance.new("Part")
	part.Name = kind
	part.Size = look.size
	part.Color = look.color
	part.Material = look.material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	-- Rastro para dar para ver de onde veio o arremesso.
	local back = Instance.new("Attachment")
	back.Position = Vector3.new(0, 0, look.size.Z * 0.5)
	back.Parent = part
	local front = Instance.new("Attachment")
	front.Position = Vector3.new(0, 0.3, look.size.Z * 0.5)
	front.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = back
	trail.Attachment1 = front
	trail.Lifetime = 0.25
	trail.MinLength = 0.05
	trail.FaceCamera = true
	trail.LightEmission = 0.4
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 240, 210))
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = part
	part.Parent = folder
	return part
end

local function findCharacter(instance: Instance): Model?
	local model = instance:FindFirstAncestorOfClass("Model")
	while model ~= nil do
		if model:FindFirstChildOfClass("Humanoid") ~= nil then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- Pasta onde ficam os projéteis e os machados no chão (fica fora dos raycasts de combate).
function Projectiles.getFolder(): Folder
	return folder
end

function Projectiles.spawn(spec: Spec)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = table.clone(spec.exclude)
	table.insert(exclude, folder)
	params.FilterDescendantsInstances = exclude

	local part = makePart(spec.kind)
	part.CFrame = CFrame.lookAt(spec.origin, spec.origin + spec.velocity)

	table.insert(active, {
		spec = spec,
		position = spec.origin,
		velocity = spec.velocity,
		bornAt = os.clock(),
		part = part,
		params = params,
	})
end

local function step(dt: number)
	local gravity = Vector3.new(0, -workspace.Gravity, 0)
	local now = os.clock()
	local i = 1
	while i <= #active do
		local p = active[i]
		local acceleration = gravity * p.spec.gravityScale
		local nextVelocity = p.velocity + acceleration * dt
		local displacement = p.velocity * dt + acceleration * (0.5 * dt * dt)
		local finished = false

		local result = workspace:Spherecast(p.position, CombatConfig.Projectile.radius, displacement, p.params)
		if result ~= nil then
			finished = true
			local character = findCharacter(result.Instance)
			if character ~= nil then
				p.spec.onHitCharacter(character, result.Position, p.position)
			else
				p.spec.onHitWorld(result.Position, result.Normal)
			end
		elseif now - p.bornAt > CombatConfig.Projectile.lifetime then
			finished = true
			p.spec.onHitWorld(p.position, nil)
		end

		if finished then
			p.part:Destroy()
			table.remove(active, i)
		else
			p.position += displacement
			p.velocity = nextVelocity
			if p.velocity.Magnitude > 0.01 then
				p.part.CFrame = CFrame.lookAt(p.position, p.position + p.velocity)
			end
			i += 1
		end
	end
end

-- Deixa uma flecha ou lança fincada no cenário por alguns segundos (só visual).
function Projectiles.stick(kind: Kind, position: Vector3, direction: Vector3)
	local part = makePart(kind)
	part.CFrame = CFrame.lookAt(position, position + direction)
	task.delay(CombatConfig.Projectile.arrowStickTime, function()
		part:Destroy()
	end)
end

function Projectiles.start()
	local created = Instance.new("Folder")
	created.Name = "Projectiles"
	created.Parent = workspace
	folder = created
	RunService.Heartbeat:Connect(step)
end

return Projectiles
