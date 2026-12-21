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
--   Combat.setKit(character, items: { string })        -- itens de Config/Kit comprados para a rodada
--   Combat.hasItem(character, item: string): boolean
--   Combat.useItem(character, item: string): boolean    -- Mead, Horn ou Rune
--   Combat.isDowned(character): boolean                 -- caído, esperando um aliado reerguer
--   Combat.isStanding(character): boolean               -- vivo e de pé
--   Combat.applyEnvironmentDamage(character, amount: number)  -- dano sem atacante (nevasca)
--   Combat.clearWorld()                                   -- apaga runas ao trocar de rodada
--   Combat.setEnabled(value: boolean)                     -- falso = ninguém anda nem ataca (fase de compra)
--   Combat.setModifiers(character, mods: Modifiers?)      -- bônus e fraquezas de nível e relíquia (Progression)
--   Combat.setSprint(character, active: boolean)           -- corrida (Shift), gasta estamina
--   Combat.requestSlide(character): boolean                -- deslize (C)
--
-- Atributos novos no personagem: Sprinting (boolean), SlideUntil (number, GetServerTimeNow).
-- Armas visíveis em character.Gear (ver Gear.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local CombatRemotes = require(Shared.Remotes.Combat)
local KitConfig = require(Shared.Config.Kit)
local MatchConfig = require(Shared.Config.Match)
local Types = require(Shared.Types)
local Projectiles = require(script.Projectiles)
local Gear = require(script.Gear)
local DevLog = require(script.DevLog)

type TeamName = Types.TeamName
type WeaponName = Types.WeaponName

-- Bônus e fraquezas vindos da progressão (níveis e relíquias). Campo ausente = sem efeito.
export type Modifiers = {
	damage: { [string]: number }?, -- multiplicador de dano por arma ("Axe", "Bow", "Spear")
	projectileSpeed: { [string]: number }?, -- multiplicador da velocidade do arremesso/flecha por arma
	blockStamina: number?, -- multiplicador da estamina gasta ao bloquear
	maxHealthBonus: number?, -- vida máxima a mais (pode ser negativa)
	dodgeCooldownBonus: number?, -- segundos a mais na recarga da esquiva
	walkSpeed: number?, -- multiplicador da velocidade de andar
}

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
	kit: { [string]: number },
	downed: boolean,
	downedAt: number,
	reviveProgress: number,
	lastDamagedAt: number,
	healUntil: number,
	healPerSecond: number,
	speedBoostUntil: number,
	rootedUntil: number,
	mods: Modifiers,
	sprintHeld: boolean, -- o jogador está segurando Shift
	sprinting: boolean, -- correndo de fato (tem estamina e está se mexendo)
	sprintLocked: boolean, -- estamina zerou: só volta a correr depois de recuperar
	slideReadyAt: number,
	lastStaminaUseAt: number,
}

type Rune = {
	part: BasePart,
	team: TeamName,
	expiresAt: number,
}

local Combat = {}

local fighters: { [Model]: Fighter } = {}
local windupCallbacks: { (Model, WeaponName, boolean, number) -> () } = {}
local runes: { Rune } = {}
local enabled = true -- falso na fase de compra: ninguém anda nem ataca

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

local function damageMult(f: Fighter, weapon: string): number
	local list = f.mods.damage
	return if list ~= nil then list[weapon] or 1 else 1
end

local function speedMult(f: Fighter, weapon: string): number
	local list = f.mods.projectileSpeed
	return if list ~= nil then list[weapon] or 1 else 1
end

local function maxHealthOf(f: Fighter): number
	local bonus = if (f.kit.Mail or 0) > 0 then KitConfig.MAIL_BONUS_HEALTH else 0
	return math.max(1, CombatConfig.MAX_HEALTH + bonus + (f.mods.maxHealthBonus or 0))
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

local function standing(f: Fighter): boolean
	return alive(f) and not f.downed
end

local function kitString(f: Fighter): string
	local names = {}
	for name, count in f.kit do
		for _ = 1, count do
			table.insert(names, name)
		end
	end
	table.sort(names, function(a, b)
		local itemA, itemB = KitConfig.ITEMS[a], KitConfig.ITEMS[b]
		return (if itemA then itemA.order else 99) < (if itemB then itemB.order else 99)
	end)
	return table.concat(names, ",")
end

local function syncAttributes(f: Fighter)
	local c = f.character
	c:SetAttribute("Stamina", math.floor(f.stamina + 0.5))
	c:SetAttribute("Blocking", f.blocking)
	c:SetAttribute("AxeInHand", f.axeInHand)
	c:SetAttribute("Weapon", f.weapon)
	c:SetAttribute("DodgeReadyAt", f.dodgeReadyAt)
	c:SetAttribute("Kit", kitString(f))
	c:SetAttribute("Downed", f.downed)
	c:SetAttribute("ReviveProgress", f.reviveProgress)
	c:SetAttribute("Sprinting", f.sprinting)
	Gear.refresh(c, f.weapon, f.kit, f.axeInHand)
end

local function fireEffect(f: Fighter, effect: string)
	CombatRemotes.Effect:FireAllClients(f.character, effect)
end

local function updateWalkSpeed(f: Fighter)
	local t = now()
	local speed = CombatConfig.WALK_SPEED
	if not enabled then
		speed = 0
	elseif f.downed then
		speed = MatchConfig.Downed.WALK_SPEED
	elseif t < f.rootedUntil then
		speed = 0
	else
		if f.blocking then
			speed *= CombatConfig.Shield.walkSpeedMultiplier
		elseif f.sprinting and t >= f.busyUntil then
			speed *= CombatConfig.Sprint.multiplier
		end
		if t < f.speedBoostUntil then
			speed *= KitConfig.HORN_SPEED_MULTIPLIER
		end
		speed *= f.mods.walkSpeed or 1
	end
	if f.humanoid.WalkSpeed ~= speed then
		f.humanoid.WalkSpeed = speed
	end
	local jump = if not enabled or f.downed or t < f.rootedUntil then 0 else CombatConfig.JUMP_HEIGHT
	if f.humanoid.JumpHeight ~= jump then
		f.humanoid.JumpHeight = jump
	end
end

local function hasTeammateStanding(f: Fighter): boolean
	for _, other in fighters do
		if other ~= f and other.team == f.team and standing(other) then
			return true
		end
	end
	return false
end

local function goDown(f: Fighter)
	f.downed = true
	f.downedAt = now()
	f.reviveProgress = 0
	f.blocking = false
	f.attackToken += 1
	f.busyUntil = 0
	f.healUntil = 0
	f.humanoid.Health = 1
	f.sprinting = false
	updateWalkSpeed(f)
	syncAttributes(f)
	fireEffect(f, "Downed")
end

local function getUp(f: Fighter)
	f.downed = false
	f.reviveProgress = 0
	f.humanoid.Health = MatchConfig.Downed.REVIVE_HEALTH
	updateWalkSpeed(f)
	syncAttributes(f)
end

-- Tira vida respeitando a regra de cair: o golpe que mataria deixa caído se ainda há aliado de pé.
local function hurt(f: Fighter, damage: number)
	f.lastDamagedAt = now()
	if f.downed then
		f.humanoid.Health = 0 -- caído que apanha é finalizado
		return
	end
	if damage >= f.humanoid.Health and hasTeammateStanding(f) then
		goDown(f)
		return
	end
	f.humanoid:TakeDamage(damage)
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

	if victim.blocking and not victim.downed and dot > CombatConfig.Shield.frontDot then
		victim.stamina -= baseDamage * CombatConfig.Shield.staminaPerDamage * (victim.mods.blockStamina or 1)
		victim.lastBlockAt = t
		if victim.stamina <= 0 then
			victim.stamina = 0
			victim.blocking = false
			victim.guardBrokenUntil = t + CombatConfig.Shield.guardBreakTime
			updateWalkSpeed(victim)
		end
		syncAttributes(victim)
		CombatRemotes.Hit:FireAllClients(victim.character, 0, hitPosition, "block", attacker.character)
		return
	end

	local damage = baseDamage
	local kind = "hit"
	if dot < CombatConfig.BACKSTAB_DOT then
		damage *= CombatConfig.BACKSTAB_MULTIPLIER
		kind = "backstab"
	end
	hurt(victim, damage)
	-- Bots são do servidor: o empurrão do golpe é aplicado aqui. Jogadores se empurram no cliente.
	if victim.player == nil and standing(victim) then
		local away = flat(victim.root.Position - fromPosition)
		victim.root.AssemblyLinearVelocity += away * CombatConfig.Feel.hurtPush + Vector3.new(0, 4, 0)
	end
	CombatRemotes.Hit:FireAllClients(victim.character, damage, hitPosition, kind, attacker.character)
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
	CombatRemotes.Windup:FireAllClients(f.character, weapon, duration, isThrow)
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
	if not enabled or f == nil or not standing(f) or f.weapon ~= weapon or f.blocking then
		return false
	end
	if weapon ~= "Axe" and (f.kit[weapon] or 0) <= 0 then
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
			if fighters[character] == f and f.attackToken == token and standing(f) then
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
				launch(f, "Axe", target, cfg.throwSpeed * speedMult(f, "Axe"), cfg.throwGravityScale, cfg.throwDamage * damageMult(f, "Axe"))
			end)
		else
			f.cooldowns.Axe = t + cfg.meleeCooldown
			afterWindup(cfg.meleeWindup, function()
				resolveMelee(f, cfg.meleeDamage * damageMult(f, weapon), cfg.meleeRange)
			end)
		end
	elseif weapon == "Bow" then
		local cfg = CombatConfig.Weapons.Bow
		f.cooldowns.Bow = t + cfg.cooldown
		local damage = (cfg.minDamage + (cfg.maxDamage - cfg.minDamage) * charge) * damageMult(f, "Bow")
		local speed = (cfg.minSpeed + (cfg.maxSpeed - cfg.minSpeed) * charge) * speedMult(f, "Bow")
		fireWindup(f, weapon, true, 0)
		launch(f, "Arrow", target, speed, cfg.gravityScale, damage)
	else
		local cfg = CombatConfig.Weapons.Spear
		if isThrow then
			f.cooldowns.SpearThrow = t + cfg.throwCooldown
			afterWindup(cfg.throwWindup, function()
				launch(f, "Spear", target, cfg.throwSpeed * speedMult(f, "Spear"), cfg.throwGravityScale, cfg.throwDamage * damageMult(f, "Spear"))
			end)
		else
			f.cooldowns.Spear = t + cfg.meleeCooldown
			afterWindup(cfg.meleeWindup, function()
				resolveMelee(f, cfg.meleeDamage * damageMult(f, weapon), cfg.meleeRange)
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
	if f == nil or not standing(f) then
		return
	end
	if active and ((f.kit.Shield or 0) <= 0 or now() < f.guardBrokenUntil or f.stamina <= 0) then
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
	if not enabled or f == nil or not standing(f) then
		return false
	end
	local t = now()
	if t < f.dodgeReadyAt or t < f.rootedUntil then
		return false
	end
	f.dodgeReadyAt = t + CombatConfig.Dodge.cooldown + (f.mods.dodgeCooldownBonus or 0)
	f.invulnerableUntil = t + CombatConfig.Dodge.invulnerableTime
	f.attackToken += 1 -- a esquiva cancela o ataque em preparo
	f.busyUntil = 0
	if f.blocking then
		f.blocking = false
		updateWalkSpeed(f)
	end
	syncAttributes(f)
	fireEffect(f, "Dodge")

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

-- Liga ou desliga a corrida (Shift). A estamina é gasta no laço por frame.
function Combat.setSprint(character: Model, active: boolean)
	local f = fighters[character]
	if f == nil then
		return
	end
	f.sprintHeld = active
	if not active then
		f.sprintLocked = false
	end
end

-- Deslize (C): impulso curto para a frente. Para jogadores o cliente aplica o movimento.
function Combat.requestSlide(character: Model): boolean
	local f = fighters[character]
	if not enabled or f == nil or not standing(f) or f.blocking then
		return false
	end
	local t = now()
	local cfg = CombatConfig.Slide
	if t < f.slideReadyAt or t < f.rootedUntil or f.stamina < cfg.staminaCost then
		return false
	end
	f.slideReadyAt = t + cfg.cooldown
	f.stamina -= cfg.staminaCost
	f.lastStaminaUseAt = t
	f.character:SetAttribute("SlideUntil", t + cfg.duration)
	syncAttributes(f)
	fireEffect(f, "Slide")
	local player = f.player
	if player ~= nil then
		CombatRemotes.Slide:FireClient(player)
	else
		-- Bot: o servidor é dono do corpo e aplica o impulso aqui.
		local direction = flat(f.root.CFrame.LookVector)
		local attachment = Instance.new("Attachment")
		attachment.Parent = f.root
		local velocity = Instance.new("LinearVelocity")
		velocity.Attachment0 = attachment
		velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		velocity.PrimaryTangentAxis = Vector3.xAxis
		velocity.SecondaryTangentAxis = Vector3.zAxis
		velocity.MaxForce = 4e5
		velocity.RelativeTo = Enum.ActuatorRelativeTo.World
		velocity.PlaneVelocity = Vector2.new(direction.X, direction.Z) * cfg.speed
		velocity.Parent = f.root
		local started = os.clock()
		local connection: RBXScriptConnection? = nil
		connection = RunService.Heartbeat:Connect(function()
			local alpha = (os.clock() - started) / cfg.duration
			if alpha >= 1 or velocity.Parent == nil then
				if connection ~= nil then
					connection:Disconnect()
				end
				velocity:Destroy()
				attachment:Destroy()
				return
			end
			local speed = cfg.speed + (cfg.endSpeed - cfg.speed) * alpha
			velocity.PlaneVelocity = Vector2.new(direction.X, direction.Z) * speed
		end)
	end
	return true
end

function Combat.equip(character: Model, weapon: WeaponName)
	local f = fighters[character]
	if f == nil or f.weapon == weapon or now() < f.busyUntil then
		return
	end
	if weapon ~= "Axe" and (f.kit[weapon] or 0) <= 0 then
		return
	end
	f.weapon = weapon
	syncAttributes(f)
	fireEffect(f, "Equip")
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
		kit = {},
		downed = false,
		downedAt = 0,
		reviveProgress = 0,
		lastDamagedAt = 0,
		healUntil = 0,
		healPerSecond = 0,
		speedBoostUntil = 0,
		rootedUntil = 0,
		mods = {},
		sprintHeld = false,
		sprinting = false,
		sprintLocked = false,
		slideReadyAt = 0,
		lastStaminaUseAt = 0,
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

function Combat.isDowned(character: Model): boolean
	local f = fighters[character]
	return f ~= nil and alive(f) and f.downed
end

function Combat.isStanding(character: Model): boolean
	local f = fighters[character]
	return f ~= nil and standing(f)
end

function Combat.hasItem(character: Model, item: string): boolean
	local f = fighters[character]
	return f ~= nil and (f.kit[item] or 0) > 0
end

-- Define o kit da rodada. Itens que não existem em Config/Kit são ignorados.
function Combat.setKit(character: Model, items: { string })
	local f = fighters[character]
	if f == nil then
		return
	end
	f.kit = {}
	for _, item in items do
		if KitConfig.ITEMS[item] ~= nil then
			f.kit[item] = (f.kit[item] or 0) + 1
		end
	end
	local maxHealth = maxHealthOf(f)
	f.humanoid.MaxHealth = maxHealth
	f.humanoid.Health = maxHealth
	if f.weapon ~= "Axe" and (f.kit[f.weapon] or 0) <= 0 then
		f.weapon = "Axe"
	end
	syncAttributes(f)
end

-- Bônus de nível e relíquia do jogador. Chame logo depois do register; vale até o personagem sair.
function Combat.setModifiers(character: Model, mods: Modifiers?)
	local f = fighters[character]
	if f == nil then
		return
	end
	f.mods = mods or {}
	local maxHealth = maxHealthOf(f)
	f.humanoid.MaxHealth = maxHealth
	f.humanoid.Health = maxHealth
	updateWalkSpeed(f)
	syncAttributes(f)
end

function Combat.applyEnvironmentDamage(character: Model, amount: number)
	local f = fighters[character]
	if f == nil or not alive(f) then
		return
	end
	if f.downed then
		-- Caído na nevasca sangra mais rápido em vez de morrer na hora.
		f.downedAt -= amount * 0.5
		return
	end
	hurt(f, amount)
end

local function groundBelow(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { Projectiles.getFolder() }
	for character in fighters do
		table.insert(exclude, character)
	end
	params.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(position, Vector3.new(0, -20, 0), params)
	return if result ~= nil then result.Position else position - Vector3.new(0, 3, 0)
end

-- Usa um item de consumo do kit. Devolve se usou.
function Combat.useItem(character: Model, item: string): boolean
	local f = fighters[character]
	if not enabled or f == nil or not standing(f) or (f.kit[item] or 0) <= 0 then
		return false
	end
	local t = now()
	if item == "Mead" then
		if f.humanoid.Health >= f.humanoid.MaxHealth or t < f.healUntil then
			return false
		end
		f.healUntil = t + KitConfig.MEAD_DURATION
		f.healPerSecond = KitConfig.MEAD_HEAL / KitConfig.MEAD_DURATION
		fireEffect(f, "Mead")
	elseif item == "Horn" then
		for _, other in fighters do
			if other.team == f.team and standing(other) and (other.root.Position - f.root.Position).Magnitude <= KitConfig.HORN_RADIUS then
				other.speedBoostUntil = t + KitConfig.HORN_DURATION
				updateWalkSpeed(other)
			end
		end
	elseif item == "Rune" then
		local part = Instance.new("Part")
		part.Name = "Runa"
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(0.2, 4, 4)
		part.CFrame = CFrame.new(groundBelow(f.root.Position) + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(120, 200, 255)
		part.Transparency = 0.75
		part.Parent = Projectiles.getFolder()
		table.insert(runes, { part = part, team = f.team, expiresAt = t + KitConfig.RUNE_LIFETIME })
	else
		return false
	end
	f.kit[item] -= 1
	if f.kit[item] <= 0 then
		f.kit[item] = nil
	end
	syncAttributes(f)
	return true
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
	elseif kind == "sprint" then
		if typeof(data.active) == "boolean" then
			Combat.setSprint(character, data.active :: boolean)
		end
	elseif kind == "slide" then
		Combat.requestSlide(character)
	elseif kind == "item" then
		if typeof(data.item) == "string" and KitConfig.ITEMS[data.item :: string] ~= nil then
			Combat.useItem(character, data.item :: string)
		end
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

		-- Caído: sangra até morrer ou até um aliado reerguer.
		if f.downed then
			local downed = MatchConfig.Downed
			if t - f.downedAt >= downed.BLEEDOUT_TIME or not hasTeammateStanding(f) then
				f.humanoid.Health = 0
				continue
			end
			local helping = false
			for _, other in fighters do
				if other ~= f and other.team == f.team and standing(other)
					and t - other.lastDamagedAt > downed.REVIVE_INTERRUPT
					and (other.root.Position - f.root.Position).Magnitude <= downed.REVIVE_RADIUS
				then
					helping = true
					break
				end
			end
			local before = f.reviveProgress
			if helping then
				f.reviveProgress = math.min(1, f.reviveProgress + dt / downed.REVIVE_TIME)
			end
			if f.reviveProgress >= 1 then
				getUp(f)
			elseif math.floor(f.reviveProgress * 20) ~= math.floor(before * 20) then
				f.character:SetAttribute("ReviveProgress", f.reviveProgress)
			end
			continue
		end

		-- Hidromel
		if t < f.healUntil then
			f.humanoid.Health = math.min(f.humanoid.MaxHealth, f.humanoid.Health + f.healPerSecond * dt)
		end

		-- Velocidade (corno, runa, escudo)
		updateWalkSpeed(f)

		-- Runas inimigas
		for index = #runes, 1, -1 do
			local rune = runes[index]
			if rune.team ~= f.team then
				local offset = rune.part.Position - f.root.Position
				if Vector3.new(offset.X, 0, offset.Z).Magnitude <= KitConfig.RUNE_TRIGGER_RADIUS and math.abs(offset.Y) < 5 then
					f.rootedUntil = t + KitConfig.RUNE_ROOT_TIME
					updateWalkSpeed(f)
					rune.part:Destroy()
					table.remove(runes, index)
				end
			end
		end

		-- Corrida: só conta se está se mexendo de verdade, sem escudo e com estamina.
		local stamina = CombatConfig.Stamina
		local velocity = f.root.AssemblyLinearVelocity
		local moving = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 4
		if f.sprintLocked and f.stamina >= CombatConfig.Sprint.minStaminaToStart then
			f.sprintLocked = false
		end
		local sprinting = f.sprintHeld and not f.sprintLocked and not f.blocking and moving and f.stamina > 0
		if sprinting then
			f.stamina = math.max(0, f.stamina - CombatConfig.Sprint.staminaPerSecond * dt)
			f.lastStaminaUseAt = t
			if f.stamina <= 0 then
				f.sprintLocked = true
				sprinting = false
			end
			f.character:SetAttribute("Stamina", math.floor(f.stamina + 0.5))
		end
		if sprinting ~= f.sprinting then
			f.sprinting = sprinting
			f.character:SetAttribute("Sprinting", sprinting)
			updateWalkSpeed(f)
		end

		local resting = t - f.lastBlockAt > stamina.regenDelay and t - f.lastStaminaUseAt > stamina.regenDelay
		if not f.blocking and not sprinting and f.stamina < stamina.max and resting then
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

	for index = #runes, 1, -1 do
		if t >= runes[index].expiresAt then
			runes[index].part:Destroy()
			table.remove(runes, index)
		end
	end
end

-- Liga ou desliga o combate (a partida desliga na fase de compra).
function Combat.setEnabled(value: boolean)
	enabled = value
end

-- Apaga as runas (troca de rodada).
function Combat.clearWorld()
	for _, rune in runes do
		rune.part:Destroy()
	end
	table.clear(runes)
end

function Combat.start()
	DevLog.start()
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
