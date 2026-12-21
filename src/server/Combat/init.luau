--!strict
-- Combate autoritativo. Dono: João.
-- Jogadores e bots passam pelas mesmas funções, com as mesmas regras.
--
-- API pública:
--   Combat.start()
--   Combat.register(character: Model, team: TeamName, player: Player?)  -- player nil = bot
--   Combat.unregister(character: Model)
--   Combat.equip(character, weapon: WeaponName)
--   Combat.requestAttack(character, weapon: WeaponName, target: Vector3, charge: number): boolean
--   Combat.setBlocking(character, active: boolean)
--   Combat.requestDodge(character, direction: Vector3?): boolean
--   Combat.canAttack(character, weapon: WeaponName, charge: number): boolean
--   Combat.isAlive(character): boolean
--   Combat.getTeam(character): TeamName?
--   Combat.getFighters(): { Model }
--   Combat.getAxeDrop(character): BasePart?
--   Combat.onWindup(callback: (attacker: Model, weapon: WeaponName, isThrow: boolean, duration: number) -> ())

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local CombatRemotes = require(Shared.Remotes.Combat)
local Types = require(Shared.Types)
local Projectiles = require(script.Projectiles)

type TeamName = Types.TeamName
type WeaponName = Types.WeaponName

type Fighter = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	team: TeamName,
	player: Player?,
	weapon: WeaponName,
	stamina: number,
	blocking: boolean,
	lastBlockAt: number,
	guardBrokenUntil: number,
	invulnerableUntil: number,
	dodgeReadyAt: number,
	busyUntil: number,
	attackToken: number,
	cooldowns: { [string]: number },
	axeInHand: boolean,
	axeDrop: BasePart?,
	axeDroppedAt: number,
	lastRequestAt: number,
}

local Combat = {}

local fighters: { [Model]: Fighter } = {}
local windupCallbacks: { (Model, WeaponName, boolean, number) -> () } = {}

local WEAPONS: { [string]: WeaponName } = { Axe = "Axe", Bow = "Bow", Spear = "Spear" }
local SHOULDER_OFFSET = Vector3.new(0, 1.5, 0)

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-4 then
		return Vector3.zero
	end
	return f.Unit
end

local function isFiniteVector(v: Vector3): boolean
	for _, n in { v.X, v.Y, v.Z } do
		if n ~= n or n == math.huge or n == -math.huge then
			return false
		end
	end
	return true
end

local function alive(f: Fighter): boolean
	return f.humanoid.Health > 0 and f.character.Parent ~= nil
end

local function syncAttributes(f: Fighter)
	local c = f.character
	c:SetAttribute("Stamina", math.floor(f.stamina + 0.5))
	c:SetAttribute("Blocking", f.blocking)
	c:SetAttribute("AxeInHand", f.axeInHand)
	c:SetAttribute("Weapon", f.weapon)
	c:SetAttribute("DodgeReadyAt", f.dodgeReadyAt)
end

local function updateWalkSpeed(f: Fighter)
	local speed = CombatConfig.WALK_SPEED
	if f.blocking then
		speed *= CombatConfig.Shield.walkSpeedMultiplier
	end
	f.humanoid.WalkSpeed = speed
end

local function teammatesOf(f: Fighter): { Instance }
	local list: { Instance } = {}
	for character, other in fighters do
		if other.team == f.team then
			table.insert(list, character)
		end
	end
	return list
end

---------------------------------------------------------------------------
-- Dano
---------------------------------------------------------------------------

local function applyDamage(victim: Fighter, attacker: Fighter, baseDamage: number, fromPosition: Vector3, hitPosition: Vector3)
	if not alive(victim) or victim.team == attacker.team then
		return
	end
	local t = now()
	if t < victim.invulnerableUntil then
		return -- esquivou
	end

	local toAttacker = flat(fromPosition - victim.root.Position)
	local facing = flat(victim.root.CFrame.LookVector)
	local dot = facing:Dot(toAttacker)

	if victim.blocking and dot > CombatConfig.Shield.frontDot then
		victim.stamina -= baseDamage * CombatConfig.Shield.staminaPerDamage
		victim.lastBlockAt = t
		if victim.stamina <= 0 then
			victim.stamina = 0
			victim.blocking = false
			victim.guardBrokenUntil = t + CombatConfig.Shield.guardBreakTime
			updateWalkSpeed(victim)
		end
		syncAttributes(victim)
		CombatRemotes.Hit:FireAllClients(victim.character, 0, hitPosition, "block")
		return
	end

	local damage = baseDamage
	local kind = "hit"
	if dot < CombatConfig.BACKSTAB_DOT then
		damage *= CombatConfig.BACKSTAB_MULTIPLIER
		kind = "backstab"
	end
	victim.humanoid:TakeDamage(damage)
	CombatRemotes.Hit:FireAllClients(victim.character, damage, hitPosition, kind)
end

---------------------------------------------------------------------------
-- Machado no chão
---------------------------------------------------------------------------

local function clearAxeDrop(f: Fighter)
	local drop = f.axeDrop
	if drop ~= nil then
		drop:Destroy()
	end
	f.axeDrop = nil
	f.axeInHand = true
	syncAttributes(f)
end

local function dropAxe(f: Fighter, position: Vector3)
	-- Procura o chão embaixo de onde o machado parou.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { Projectiles.getFolder() }
	for character in fighters do
		table.insert(exclude, character)
	end
	params.FilterDescendantsInstances = exclude
	local ground = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -60, 0), params)
	local restAt = if ground ~= nil then ground.Position + Vector3.new(0, 0.6, 0) else position

	local part = Instance.new("Part")
	part.Name = "MachadoNoChao"
	part.Size = Vector3.new(0.4, 1.2, 1.6)
	part.Color = Color3.fromRGB(120, 85, 55)
	part.Material = Enum.Material.Wood
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CFrame = CFrame.new(restAt) * CFrame.Angles(0, math.random() * math.pi * 2, math.rad(80))
	part:SetAttribute("Owner", f.character.Name)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 90)
	light.Range = 6
	light.Brightness = 1.5
	light.Parent = part
	part.Parent = Projectiles.getFolder()

	f.axeDrop = part
	f.axeDroppedAt = os.clock()
end

---------------------------------------------------------------------------
-- Ataques
---------------------------------------------------------------------------

local function fireWindup(f: Fighter, weapon: WeaponName, isThrow: boolean, duration: number)
	CombatRemotes.Windup:FireAllClients(f.character, weapon, duration)
	for _, callback in windupCallbacks do
		task.spawn(callback, f.character, weapon, isThrow, duration)
	end
end

local function resolveMelee(f: Fighter, damage: number, range: number)
	local origin = f.root.Position
	local look = flat(f.root.CFrame.LookVector)
	local best: Fighter? = nil
	local bestDistance = math.huge
	for _, other in fighters do
		if other ~= f and other.team ~= f.team and alive(other) then
			local offset = other.root.Position - origin
			local distance = offset.Magnitude
			if distance <= range and distance < bestDistance and look:Dot(flat(offset)) > 0.5 then
				best = other
				bestDistance = distance
			end
		end
	end
	if best ~= nil then
		applyDamage(best, f, damage, origin, best.root.Position)
	end
end

local function launch(f: Fighter, kind: Projectiles.Kind, target: Vector3, speed: number, gravityScale: number, damage: number)
	local origin = f.root.Position + SHOULDER_OFFSET + flat(f.root.CFrame.LookVector) * 1.5
	local direction = target - origin
	if direction.Magnitude < 0.1 then
		direction = f.root.CFrame.LookVector
	end
	Projectiles.spawn({
		kind = kind,
		origin = origin,
		velocity = direction.Unit * speed,
		gravityScale = gravityScale,
		exclude = teammatesOf(f),
		onHitCharacter = function(character: Model, position: Vector3, fromPosition: Vector3)
			local victim = fighters[character]
			if victim ~= nil then
				applyDamage(victim, f, damage, fromPosition, position)
			end
			if kind == "Axe" and fighters[f.character] == f then
				dropAxe(f, position)
			end
		end,
		onHitWorld = function(position: Vector3, normal: Vector3?)
			if kind == "Axe" then
				if fighters[f.character] == f then
					dropAxe(f, position)
				end
			elseif normal ~= nil then
				Projectiles.stick(kind, position, direction)
			end
		end,
	})
end

-- Diz se o ataque pedido pode sair agora (sem executar).
function Combat.canAttack(character: Model, weapon: WeaponName, charge: number): boolean
	local f = fighters[character]
	if f == nil or not alive(f) or f.weapon ~= weapon or f.blocking then
		return false
	end
	local t = now()
	if t < f.busyUntil then
		return false
	end
	local isThrow = charge >= CombatConfig.CHARGE_THROW_THRESHOLD
	if weapon == "Axe" then
		return f.axeInHand and t >= (f.cooldowns.Axe or 0)
	elseif weapon == "Bow" then
		return t >= (f.cooldowns.Bow or 0)
	else
		local key = if isThrow then "SpearThrow" else "Spear"
		return t >= (f.cooldowns[key] or 0)
	end
end

-- Executa um ataque. target = ponto mirado no mundo; charge = 0 a 1.
function Combat.requestAttack(character: Model, weapon: WeaponName, target: Vector3, charge: number): boolean
	if not Combat.canAttack(character, weapon, charge) then
		return false
	end
	local f = fighters[character]
	local t = now()
	charge = math.clamp(charge, 0, 1)
	local isThrow = charge >= CombatConfig.CHARGE_THROW_THRESHOLD
	f.attackToken += 1
	local token = f.attackToken

	local function afterWindup(duration: number, action: () -> ())
		f.busyUntil = t + duration
		fireWindup(f, weapon, isThrow, duration)
		task.delay(duration, function()
			if fighters[character] == f and f.attackToken == token and alive(f) then
				action()
			end
		end)
	end

	if weapon == "Axe" then
		local cfg = CombatConfig.Weapons.Axe
		if isThrow then
			f.cooldowns.Axe = t + cfg.throwWindup
			afterWindup(cfg.throwWindup, function()
				f.axeInHand = false
				syncAttributes(f)
				launch(f, "Axe", target, cfg.throwSpeed, cfg.throwGravityScale, cfg.throwDamage)
			end)
		else
			f.cooldowns.Axe = t + cfg.meleeCooldown
			afterWindup(cfg.meleeWindup, function()
				resolveMelee(f, cfg.meleeDamage, cfg.meleeRange)
			end)
		end
	elseif weapon == "Bow" then
		local cfg = CombatConfig.Weapons.Bow
		f.cooldowns.Bow = t + cfg.cooldown
		local damage = cfg.minDamage + (cfg.maxDamage - cfg.minDamage) * charge
		local speed = cfg.minSpeed + (cfg.maxSpeed - cfg.minSpeed) * charge
		fireWindup(f, weapon, true, 0)
		launch(f, "Arrow", target, speed, cfg.gravityScale, damage)
	else
		local cfg = CombatConfig.Weapons.Spear
		if isThrow then
			f.cooldowns.SpearThrow = t + cfg.throwCooldown
			afterWindup(cfg.throwWindup, function()
				launch(f, "Spear", target, cfg.throwSpeed, cfg.throwGravityScale, cfg.throwDamage)
			end)
		else
			f.cooldowns.Spear = t + cfg.meleeCooldown
			afterWindup(cfg.meleeWindup, function()
				resolveMelee(f, cfg.meleeDamage, cfg.meleeRange)
			end)
		end
	end
	return true
end

---------------------------------------------------------------------------
-- Escudo, esquiva e troca de arma
---------------------------------------------------------------------------

function Combat.setBlocking(character: Model, active: boolean)
	local f = fighters[character]
	if f == nil or not alive(f) then
		return
	end
	if active and (now() < f.guardBrokenUntil or f.stamina <= 0) then
		active = false
	end
	if f.blocking == active then
		return
	end
	f.blocking = active
	if active then
		f.attackToken += 1 -- erguer o escudo cancela o ataque em preparo
		f.busyUntil = 0
	end
	updateWalkSpeed(f)
	syncAttributes(f)
end

-- Empurra um personagem controlado pelo servidor (bots) na direção da esquiva.
local function dash(root: BasePart, direction: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.PlaneVelocity = Vector2.new(direction.X, direction.Z) * CombatConfig.Dodge.speed
	velocity.MaxForce = 1e6
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.Parent = root
	task.delay(CombatConfig.Dodge.duration, function()
		velocity:Destroy()
		attachment:Destroy()
	end)
end

-- direction: direção horizontal da esquiva (bots). Para jogadores o cliente move o personagem.
function Combat.requestDodge(character: Model, direction: Vector3?): boolean
	local f = fighters[character]
	if f == nil or not alive(f) then
		return false
	end
	local t = now()
	if t < f.dodgeReadyAt then
		return false
	end
	f.dodgeReadyAt = t + CombatConfig.Dodge.cooldown
	f.invulnerableUntil = t + CombatConfig.Dodge.invulnerableTime
	f.attackToken += 1 -- a esquiva cancela o ataque em preparo
	f.busyUntil = 0
	if f.blocking then
		f.blocking = false
		updateWalkSpeed(f)
	end
	syncAttributes(f)

	local player = f.player
	if player ~= nil then
		CombatRemotes.Dodge:FireClient(player)
	else
		local d = flat(direction or -f.root.CFrame.LookVector)
		if d.Magnitude < 0.5 then
			d = -flat(f.root.CFrame.LookVector)
		end
		dash(f.root, d)
	end
	return true
end

function Combat.equip(character: Model, weapon: WeaponName)
	local f = fighters[character]
	if f == nil or f.weapon == weapon or now() < f.busyUntil then
		return
	end
	f.weapon = weapon
	syncAttributes(f)
end

---------------------------------------------------------------------------
-- Registro e consultas
---------------------------------------------------------------------------

function Combat.register(character: Model, team: TeamName, player: Player?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	assert(humanoid ~= nil and root ~= nil and root:IsA("BasePart"), "personagem sem Humanoid ou HumanoidRootPart")

	humanoid.MaxHealth = CombatConfig.MAX_HEALTH
	humanoid.Health = CombatConfig.MAX_HEALTH
	humanoid.WalkSpeed = CombatConfig.WALK_SPEED

	local f: Fighter = {
		character = character,
		humanoid = humanoid,
		root = root,
		team = team,
		player = player,
		weapon = "Axe",
		stamina = CombatConfig.Stamina.max,
		blocking = false,
		lastBlockAt = 0,
		guardBrokenUntil = 0,
		invulnerableUntil = 0,
		dodgeReadyAt = 0,
		busyUntil = 0,
		attackToken = 0,
		cooldowns = {},
		axeInHand = true,
		axeDrop = nil,
		axeDroppedAt = 0,
		lastRequestAt = 0,
	}
	fighters[character] = f
	character:SetAttribute("Team", team)
	character:SetAttribute("IsBot", player == nil)
	syncAttributes(f)

	humanoid.Died:Connect(function()
		f.blocking = false
		syncAttributes(f)
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			Combat.unregister(character)
		end
	end)
end

function Combat.unregister(character: Model)
	local f = fighters[character]
	if f == nil then
		return
	end
	local drop = f.axeDrop
	if drop ~= nil then
		drop:Destroy()
	end
	fighters[character] = nil
end

function Combat.isAlive(character: Model): boolean
	local f = fighters[character]
	return f ~= nil and alive(f)
end

function Combat.getTeam(character: Model): TeamName?
	local f = fighters[character]
	return if f ~= nil then f.team else nil
end

function Combat.getFighters(): { Model }
	local list = {}
	for character in fighters do
		table.insert(list, character)
	end
	return list
end

function Combat.getAxeDrop(character: Model): BasePart?
	local f = fighters[character]
	return if f ~= nil then f.axeDrop else nil
end

function Combat.onWindup(callback: (Model, WeaponName, boolean, number) -> ())
	table.insert(windupCallbacks, callback)
end

---------------------------------------------------------------------------
-- Pedidos do cliente (validação)
---------------------------------------------------------------------------

local function onAction(player: Player, request: unknown)
	local character = player.Character
	if character == nil or typeof(request) ~= "table" then
		return
	end
	local f = fighters[character]
	if f == nil then
		return
	end
	local clock = os.clock()
	if clock - f.lastRequestAt < CombatConfig.MIN_ACTION_INTERVAL then
		return
	end
	f.lastRequestAt = clock

	local data = request :: { [string]: unknown }
	local kind = data.kind
	if kind == "attack" then
		local weapon = if typeof(data.weapon) == "string" then WEAPONS[data.weapon :: string] else nil
		local target = data.target
		local charge = data.charge
		if weapon == nil or typeof(target) ~= "Vector3" or typeof(charge) ~= "number" then
			return
		end
		local targetVector = target :: Vector3
		local chargeNumber = charge :: number
		if not isFiniteVector(targetVector) or chargeNumber ~= chargeNumber then
			return
		end
		if (targetVector - f.root.Position).Magnitude > CombatConfig.MAX_AIM_DISTANCE then
			return
		end
		Combat.requestAttack(character, weapon, targetVector, math.clamp(chargeNumber, 0, 1))
	elseif kind == "block" then
		if typeof(data.active) == "boolean" then
			Combat.setBlocking(character, data.active :: boolean)
		end
	elseif kind == "dodge" then
		Combat.requestDodge(character, nil)
	elseif kind == "equip" then
		local weapon = if typeof(data.weapon) == "string" then WEAPONS[data.weapon :: string] else nil
		if weapon ~= nil then
			Combat.equip(character, weapon)
		end
	end
end

---------------------------------------------------------------------------
-- Laço por frame: estamina e machado no chão
---------------------------------------------------------------------------

local function step(dt: number)
	local t = now()
	local clock = os.clock()
	for _, f in fighters do
		if not alive(f) then
			continue
		end
		local stamina = CombatConfig.Stamina
		if not f.blocking and f.stamina < stamina.max and t - f.lastBlockAt > stamina.regenDelay then
			local before = math.floor(f.stamina)
			f.stamina = math.min(stamina.max, f.stamina + stamina.regenPerSecond * dt)
			if math.floor(f.stamina) ~= before then
				f.character:SetAttribute("Stamina", math.floor(f.stamina + 0.5))
			end
		end

		local drop = f.axeDrop
		if drop ~= nil then
			local close = (drop.Position - f.root.Position).Magnitude <= CombatConfig.Weapons.Axe.pickupRadius
			local expired = clock - f.axeDroppedAt > CombatConfig.Weapons.Axe.autoReturnTime
			if close or expired then
				clearAxeDrop(f)
			end
		end
	end
end

function Combat.start()
	Projectiles.start()
	CombatRemotes.Action.OnServerEvent:Connect(onAction)
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(function(player)
		local character = player.Character
		if character ~= nil then
			Combat.unregister(character)
		end
	end)
end

return Combat
