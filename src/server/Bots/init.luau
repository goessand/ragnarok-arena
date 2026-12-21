--!strict
-- Bots que completam os times. Dono: João.
-- Usam as mesmas funções do Combat que os jogadores: sem dano extra, sem ver através de parede.
--
-- API pública:
--   Bots.start()
--   Bots.spawn(team: TeamName, at: CFrame, difficulty: string?): Model
--   Bots.clear()
--
-- Estados: Patrulha, Combate, Flanco, Recuo, BuscarMachado. A defesa (escudo ou esquiva)
-- é uma reação ao aviso de ataque do inimigo, com tempo de reação conforme a dificuldade.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local BotsConfig = require(Shared.Config.Bots)
local CombatConfig = require(Shared.Config.Combat)
local Types = require(Shared.Types)
local Combat = require(script.Parent.Combat)

type TeamName = Types.TeamName
type WeaponName = Types.WeaponName
type State = "Patrulha" | "Combate" | "Flanco" | "Recuo" | "BuscarMachado"

type Brain = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	team: TeamName,
	difficulty: BotsConfig.Difficulty,
	state: State,
	target: Model?,
	nextThink: number,
	strafeSign: number,
	nextStrafeChange: number,
	busyUntil: number,
	lastPosition: Vector3,
	stuckSince: number,
}

local Bots = {}

local brains: { [Model]: Brain } = {}
local nameIndex = 0
local random = Random.new()

local TEAM_COLORS: { [TeamName]: Color3 } = {
	Corvos = Color3.fromRGB(60, 90, 160),
	Lobos = Color3.fromRGB(170, 60, 50),
}

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-4 then
		return Vector3.zero
	end
	return f.Unit
end

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function hasLineOfSight(brain: Brain, target: Model, targetRoot: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { brain.character }
	local projectiles = workspace:FindFirstChild("Projectiles")
	if projectiles ~= nil then
		table.insert(exclude, projectiles)
	end
	params.FilterDescendantsInstances = exclude
	local origin = brain.root.Position + Vector3.new(0, 1.5, 0)
	local result = workspace:Raycast(origin, targetRoot.Position - origin, params)
	return result == nil or result.Instance:IsDescendantOf(target)
end

local function findTarget(brain: Brain): (Model?, BasePart?)
	local best: Model? = nil
	local bestRoot: BasePart? = nil
	local bestDistance = BotsConfig.SIGHT_RANGE
	for _, character in Combat.getFighters() do
		if Combat.getTeam(character) ~= brain.team and Combat.isAlive(character) then
			local root = rootOf(character)
			if root ~= nil then
				local distance = (root.Position - brain.root.Position).Magnitude
				if distance < bestDistance and hasLineOfSight(brain, character, root) then
					best = character
					bestRoot = root
					bestDistance = distance
				end
			end
		end
	end
	return best, bestRoot
end

local function face(brain: Brain, point: Vector3)
	local position = brain.root.Position
	local look = flat(point - position)
	if look.Magnitude > 0.5 then
		brain.root.CFrame = CFrame.lookAt(position, position + look)
	end
end

-- Mira com antecipação do movimento do alvo e da queda do projétil, mais o erro da dificuldade.
local function aimPoint(brain: Brain, targetRoot: BasePart, speed: number?, gravityScale: number?): Vector3
	local origin = brain.root.Position + Vector3.new(0, 1.5, 0)
	local point = targetRoot.Position
	if speed ~= nil and gravityScale ~= nil then
		local travel = (point - origin).Magnitude / speed
		point += targetRoot.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * travel
		point += Vector3.new(0, 0.5 * workspace.Gravity * gravityScale * travel * travel, 0)
	end
	local distance = (point - origin).Magnitude
	local spread = brain.difficulty.aimError * distance / 50
	local err = Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-0.5, 0.5), random:NextNumber(-1, 1)) * spread
	return point + err
end

local function attack(brain: Brain, weapon: WeaponName, targetRoot: BasePart, charge: number)
	local c = brain.character
	Combat.equip(c, weapon)
	if not Combat.canAttack(c, weapon, charge) then
		return
	end
	local isThrow = charge >= CombatConfig.CHARGE_THROW_THRESHOLD
	local speed: number? = nil
	local gravity: number? = nil
	if weapon == "Bow" then
		local bow = CombatConfig.Weapons.Bow
		speed = bow.minSpeed + (bow.maxSpeed - bow.minSpeed) * charge
		gravity = bow.gravityScale
	elseif weapon == "Axe" and isThrow then
		speed = CombatConfig.Weapons.Axe.throwSpeed
		gravity = CombatConfig.Weapons.Axe.throwGravityScale
	elseif weapon == "Spear" and isThrow then
		speed = CombatConfig.Weapons.Spear.throwSpeed
		gravity = CombatConfig.Weapons.Spear.throwGravityScale
	end
	Combat.requestAttack(c, weapon, aimPoint(brain, targetRoot, speed, gravity), charge)
end

local function moveTo(brain: Brain, point: Vector3)
	brain.humanoid:MoveTo(point)
	local now = os.clock()
	if (brain.root.Position - brain.lastPosition).Magnitude < 0.5 then
		if now - brain.stuckSince > 0.8 then
			brain.humanoid.Jump = true
			brain.stuckSince = now
		end
	else
		brain.stuckSince = now
	end
	brain.lastPosition = brain.root.Position
end

local function think(brain: Brain)
	local c = brain.character
	local now = os.clock()
	if now < brain.busyUntil then
		return
	end
	local target, targetRoot = findTarget(brain)
	brain.target = target
	local health = brain.humanoid.Health
	local axeInHand = c:GetAttribute("AxeInHand") == true
	local axeDrop = Combat.getAxeDrop(c)

	-- Escolha de estado
	if health < BotsConfig.RETREAT_HEALTH and target ~= nil then
		brain.state = "Recuo"
	elseif brain.state == "Recuo" and health < BotsConfig.RETURN_HEALTH and target ~= nil then
		brain.state = "Recuo"
	elseif not axeInHand and axeDrop ~= nil and (targetRoot == nil or (targetRoot.Position - brain.root.Position).Magnitude > 15) then
		brain.state = "BuscarMachado"
	elseif target ~= nil and targetRoot ~= nil then
		local close = (targetRoot.Position - brain.root.Position).Magnitude < 20
		brain.state = if close and target:GetAttribute("Blocking") == true then "Flanco" else "Combate"
	else
		brain.state = "Patrulha"
	end

	if now > brain.nextStrafeChange then
		brain.strafeSign = if random:NextNumber() < 0.5 then -1 else 1
		local range = BotsConfig.STRAFE_CHANGE_TIME
		brain.nextStrafeChange = now + random:NextNumber(range[1], range[2])
	end

	local position = brain.root.Position

	if brain.state == "Patrulha" then
		-- Vai para o centro, onde a luta acontece.
		local goal = Vector3.new(brain.strafeSign * 12, 0, 0)
		moveTo(brain, goal)
		brain.humanoid.AutoRotate = true
		return
	elseif brain.state == "BuscarMachado" and axeDrop ~= nil then
		brain.humanoid.AutoRotate = true
		moveTo(brain, axeDrop.Position)
		return
	end

	if target == nil or targetRoot == nil then
		return
	end
	brain.humanoid.AutoRotate = false
	face(brain, targetRoot.Position)

	local offset = targetRoot.Position - position
	local distance = offset.Magnitude
	local toTarget = flat(offset)
	local side = Vector3.new(-toTarget.Z, 0, toTarget.X) * brain.strafeSign

	if brain.state == "Recuo" then
		-- Recua de costas para longe do alvo, atirando de arco se der.
		moveTo(brain, position - toTarget * 12 + side * 6)
		attack(brain, "Bow", targetRoot, math.clamp(distance / 80, 0.3, 1))
		return
	end

	if brain.state == "Flanco" then
		-- Contorna o escudo: vai para o lado ou para as costas do alvo.
		local targetLook = flat(targetRoot.CFrame.LookVector)
		local flankPoint = targetRoot.Position - targetLook * BotsConfig.FLANK_DISTANCE + side * 4
		moveTo(brain, flankPoint)
		local behind = targetLook:Dot(flat(position - targetRoot.Position)) < 0
		if behind and distance < CombatConfig.Weapons.Spear.meleeRange then
			attack(brain, if axeInHand then "Axe" else "Spear", targetRoot, 0)
		end
		return
	end

	-- Combate: escolhe a arma pela distância.
	local axeThrow = BotsConfig.AXE_THROW_RANGE
	local spearThrow = BotsConfig.SPEAR_THROW_RANGE
	if distance > BotsConfig.BOW_MIN_RANGE then
		-- Distância: arco, andando de lado para não ser alvo fácil.
		moveTo(brain, position + side * 8 + toTarget * (if distance > 50 then 6 else 0))
		if random:NextNumber() < 0.15 and axeInHand and distance <= axeThrow[2] then
			attack(brain, "Axe", targetRoot, 1)
		elseif random:NextNumber() < 0.12 and distance <= spearThrow[2] then
			attack(brain, "Spear", targetRoot, 1)
		else
			local charge = math.clamp(distance / 80, 0.3, 1)
			brain.busyUntil = now + charge * CombatConfig.MAX_CHARGE_TIME * 0.6
			attack(brain, "Bow", targetRoot, charge)
		end
	else
		-- Perto: corpo a corpo, chegando em zigue-zague.
		moveTo(brain, targetRoot.Position - toTarget * 4 + side * 3)
		if axeInHand and distance <= CombatConfig.Weapons.Axe.meleeRange then
			attack(brain, "Axe", targetRoot, 0)
		elseif distance <= CombatConfig.Weapons.Spear.meleeRange then
			attack(brain, "Spear", targetRoot, 0)
		elseif axeInHand and distance >= axeThrow[1] and random:NextNumber() < 0.25 then
			attack(brain, "Axe", targetRoot, 1)
		elseif distance >= spearThrow[1] and random:NextNumber() < 0.2 then
			attack(brain, "Spear", targetRoot, 1)
		end
	end
end

-- Reação ao aviso de ataque de um inimigo: bloquear de frente ou esquivar para o lado.
local function onWindup(attacker: Model, weapon: WeaponName, isThrow: boolean, duration: number)
	local attackerRoot = rootOf(attacker)
	if attackerRoot == nil then
		return
	end
	local attackerTeam = Combat.getTeam(attacker)
	for _, brain in brains do
		if brain.team == attackerTeam or not Combat.isAlive(brain.character) then
			continue
		end
		local offset = brain.root.Position - attackerRoot.Position
		local distance = offset.Magnitude
		local aimedAtMe = flat(attackerRoot.CFrame.LookVector):Dot(flat(offset)) > 0.85
		local inReach = if isThrow then distance < 60 else distance < CombatConfig.Weapons.Spear.meleeRange + 3
		if not aimedAtMe or not inReach then
			continue
		end
		local chance = brain.difficulty.defendChance
		if duration <= 0 then
			chance *= 0.3 -- flecha já saiu: só um bot muito atento escapa
		end
		if random:NextNumber() > chance then
			continue
		end
		local character = brain.character
		task.delay(brain.difficulty.reactionTime, function()
			if not Combat.isAlive(character) then
				return
			end
			local stamina = character:GetAttribute("Stamina")
			local canBlock = typeof(stamina) == "number" and stamina > 30
			if not isThrow and canBlock and random:NextNumber() < 0.6 then
				brain.root.CFrame = CFrame.lookAt(brain.root.Position, brain.root.Position + flat(-offset))
				Combat.setBlocking(character, true)
				brain.busyUntil = os.clock() + 0.7
				task.delay(0.7, function()
					Combat.setBlocking(character, false)
				end)
			else
				local away = flat(offset)
				local side = Vector3.new(-away.Z, 0, away.X) * (if random:NextNumber() < 0.5 then -1 else 1)
				Combat.requestDodge(character, side)
			end
		end)
	end
end

function Bots.spawn(team: TeamName, at: CFrame, difficultyName: string?): Model
	nameIndex += 1
	local names = BotsConfig.NAMES
	local botName = names[(nameIndex - 1) % #names + 1]

	local description = Instance.new("HumanoidDescription")
	local color = TEAM_COLORS[team]
	description.TorsoColor = color
	description.LeftArmColor = color
	description.RightArmColor = color
	description.HeadColor = Color3.fromRGB(234, 184, 146)
	description.LeftLegColor = Color3.fromRGB(70, 60, 50)
	description.RightLegColor = Color3.fromRGB(70, 60, 50)

	local character = Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	character.Name = "[BOT] " .. botName
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayName = "[BOT] " .. botName
	character:PivotTo(at)
	character.Parent = workspace
	local root = rootOf(character) :: BasePart
	root:SetNetworkOwner(nil)

	Combat.register(character, team, nil)

	local difficulty = BotsConfig.Difficulties[difficultyName or BotsConfig.DEFAULT_DIFFICULTY]
	brains[character] = {
		character = character,
		humanoid = humanoid,
		root = root,
		team = team,
		difficulty = difficulty,
		state = "Patrulha",
		target = nil,
		nextThink = 0,
		strafeSign = 1,
		nextStrafeChange = 0,
		busyUntil = 0,
		lastPosition = root.Position,
		stuckSince = os.clock(),
	}
	humanoid.Died:Connect(function()
		brains[character] = nil
		task.delay(3, function()
			character:Destroy()
		end)
	end)
	return character
end

function Bots.clear()
	for character in brains do
		character:Destroy()
	end
	table.clear(brains)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("IsBot") == true then
			child:Destroy()
		end
	end
end

function Bots.start()
	Combat.onWindup(onWindup)
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for _, brain in brains do
			if now >= brain.nextThink then
				brain.nextThink = now + brain.difficulty.thinkInterval
				think(brain)
			end
		end
	end)
end

return Bots
