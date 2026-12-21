--!strict
-- Bots que completam os times. Dono: João.
-- Usam as mesmas funções do Combat que os jogadores: sem dano extra, sem ver através de parede.
--
-- API pública:
--   Bots.start()
--   Bots.spawn(team: TeamName, at: CFrame, difficulty: string?): Model
--   Bots.clear()
--
-- Estados: Patrulha, Combate, Flanco, Recuo, BuscarMachado, Reerguer (aliado caído),
-- FugirDaNevasca e Caido. Também usam hidromel, corno e runa do kit. A defesa (escudo ou esquiva)
-- é uma reação ao aviso de ataque do inimigo, com tempo de reação conforme a dificuldade.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local BotsConfig = require(Shared.Config.Bots)
local MatchConfig = require(Shared.Config.Match)
local CombatConfig = require(Shared.Config.Combat)
local Types = require(Shared.Types)
local Combat = require(script.Parent.Combat)

type TeamName = Types.TeamName
type WeaponName = Types.WeaponName
type State = "Patrulha" | "Combate" | "Flanco" | "Recuo" | "BuscarMachado" | "Reerguer" | "FugirDaNevasca" | "Caido"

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
	align: AlignOrientation,
	tracks: { [string]: AnimationTrack },
	currentTrack: string?,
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
				if Combat.isDowned(character) then
					distance += BotsConfig.DOWNED_TARGET_PENALTY -- prefere quem ainda está de pé
				end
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

-- Gira o bot para o ponto aos poucos (AlignOrientation), sem teleportar o CFrame.
local function face(brain: Brain, point: Vector3)
	local position = brain.root.Position
	local look = flat(point - position)
	if look.Magnitude > 0.5 then
		brain.align.CFrame = CFrame.lookAt(Vector3.zero, look)
		brain.align.Enabled = true
	end
end

-- Deixa o Humanoid virar sozinho para onde anda (estados sem alvo).
local function freeTurn(brain: Brain)
	freeTurn(brain)
	brain.align.Enabled = false
end

-- Animação de andar/correr/parado, tocada no servidor e replicada para todos.
local function animate(brain: Brain)
	local velocity = brain.root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local name = "idle"
	if brain.humanoid.FloorMaterial == Enum.Material.Air and velocity.Y < -8 then
		name = "fall"
	elseif speed > CombatConfig.WALK_SPEED * 1.15 then
		name = "run"
	elseif speed > 1 then
		name = "walk"
	end
	local track = brain.tracks[name]
	if track ~= nil and (name == "walk" or name == "run") then
		track:AdjustSpeed(math.clamp(speed / CombatConfig.WALK_SPEED, 0.6, 1.6))
	end
	if brain.currentTrack == name then
		return
	end
	local previous = if brain.currentTrack ~= nil then brain.tracks[brain.currentTrack] else nil
	if previous ~= nil then
		previous:Stop(0.2)
	end
	if track ~= nil then
		track:Play(0.2)
	end
	brain.currentTrack = name
end

local function loadTracks(humanoid: Humanoid): { [string]: AnimationTrack }
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		local created = Instance.new("Animator")
		created.Parent = humanoid
		animator = created
	end
	local tracks: { [string]: AnimationTrack } = {}
	for name, id in BotsConfig.ANIMATIONS :: { [string]: string } do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(animation)
		end)
		if ok and track ~= nil then
			track.Looped = name ~= "fall"
			track.Priority = Enum.AnimationPriority.Core
			tracks[name] = track
		end
	end
	return tracks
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

-- Aliado caído mais perto, se houver.
local function downedAlly(brain: Brain): BasePart?
	local best: BasePart? = nil
	local bestDistance = BotsConfig.REVIVE_SEARCH_RANGE
	for _, character in Combat.getFighters() do
		if character ~= brain.character and Combat.getTeam(character) == brain.team and Combat.isDowned(character) then
			local root = rootOf(character)
			if root ~= nil then
				local distance = (root.Position - brain.root.Position).Magnitude
				if distance < bestDistance then
					best = root
					bestDistance = distance
				end
			end
		end
	end
	return best
end

-- Ponto seguro se o bot estiver fora (ou na beira) da nevasca.
local function stormEscape(brain: Brain): Vector3?
	if workspace:GetAttribute("StormActive") ~= true then
		return nil
	end
	local center = workspace:GetAttribute("StormCenter")
	local radius = workspace:GetAttribute("StormRadius")
	if typeof(center) ~= "Vector3" or typeof(radius) ~= "number" then
		return nil
	end
	local offset = brain.root.Position - center
	local flatOffset = Vector3.new(offset.X, 0, offset.Z)
	if flatOffset.Magnitude < radius - BotsConfig.STORM_MARGIN then
		return nil
	end
	return center + flat(flatOffset) * math.max(radius * 0.5, 0)
end

local function useItems(brain: Brain, target: Model?, targetRoot: BasePart?)
	local c = brain.character
	local humanoid = brain.humanoid
	if humanoid.Health < humanoid.MaxHealth * 0.5 and Combat.hasItem(c, "Mead") then
		Combat.useItem(c, "Mead")
	end
	if target ~= nil and targetRoot ~= nil then
		local distance = (targetRoot.Position - brain.root.Position).Magnitude
		if Combat.hasItem(c, "Horn") and distance < 35 then
			Combat.useItem(c, "Horn")
		end
		if Combat.hasItem(c, "Rune") and distance < 14 and random:NextNumber() < 0.3 then
			Combat.useItem(c, "Rune")
		end
	end
end

local function think(brain: Brain)
	local c = brain.character
	local now = os.clock()
	if workspace:GetAttribute("RoundState") ~= "Combate" then
		brain.humanoid:MoveTo(brain.root.Position)
		return
	end
	if Combat.isDowned(c) then
		-- Caído: arrasta-se até o aliado mais perto.
		brain.state = "Caido"
		local closest: BasePart? = nil
		local closestDistance = math.huge
		for _, character in Combat.getFighters() do
			if character ~= c and Combat.getTeam(character) == brain.team and Combat.isStanding(character) then
				local root = rootOf(character)
				if root ~= nil and (root.Position - brain.root.Position).Magnitude < closestDistance then
					closest = root
					closestDistance = (root.Position - brain.root.Position).Magnitude
				end
			end
		end
		if closest ~= nil then
			freeTurn(brain)
			brain.humanoid:MoveTo(closest.Position)
		end
		return
	end
	if now < brain.busyUntil then
		return
	end
	local target, targetRoot = findTarget(brain)
	useItems(brain, target, targetRoot)
	local escape = stormEscape(brain)
	local ally = downedAlly(brain)
	brain.target = target
	local health = brain.humanoid.Health
	local axeInHand = c:GetAttribute("AxeInHand") == true
	local axeDrop = Combat.getAxeDrop(c)

	local enemyClose = targetRoot ~= nil and (targetRoot.Position - brain.root.Position).Magnitude < BotsConfig.REVIVE_SAFE_DISTANCE

	-- Escolha de estado
	if escape ~= nil then
		brain.state = "FugirDaNevasca"
	elseif ally ~= nil and not enemyClose then
		brain.state = "Reerguer"
	elseif health < BotsConfig.RETREAT_HEALTH and target ~= nil then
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

	if brain.state == "FugirDaNevasca" and escape ~= nil then
		freeTurn(brain)
		moveTo(brain, escape)
		return
	elseif brain.state == "Reerguer" and ally ~= nil then
		freeTurn(brain)
		local offset = brain.root.Position - ally.Position
		if offset.Magnitude > MatchConfig.Downed.REVIVE_RADIUS * 0.6 then
			moveTo(brain, ally.Position + flat(offset) * 2)
		else
			brain.humanoid:MoveTo(brain.root.Position) -- fica parado ao lado enquanto reergue
		end
		return
	elseif brain.state == "Patrulha" then
		-- Vai para o centro, onde a luta acontece.
		local goal = Vector3.new(brain.strafeSign * 12, 0, 0)
		moveTo(brain, goal)
		freeTurn(brain)
		return
	elseif brain.state == "BuscarMachado" and axeDrop ~= nil then
		freeTurn(brain)
		moveTo(brain, axeDrop.Position)
		return
	end

	if target == nil or targetRoot == nil then
		return
	end
	brain.humanoid.AutoRotate = false
	face(brain, targetRoot.Position)

	-- Corre para chegar no alvo e às vezes desliza para fechar a distância, como um jogador.
	local gap = (targetRoot.Position - brain.root.Position).Magnitude
	Combat.setSprint(c, gap > BotsConfig.SPRINT_DISTANCE and brain.state ~= "Recuo")
	local slideRange = BotsConfig.SLIDE_RANGE
	if gap > slideRange[1] and gap < slideRange[2] and random:NextNumber() < BotsConfig.SLIDE_CHANCE then
		Combat.requestSlide(c)
	end

	local offset = targetRoot.Position - position
	local distance = offset.Magnitude
	local toTarget = flat(offset)
	local side = Vector3.new(-toTarget.Z, 0, toTarget.X) * brain.strafeSign

	if brain.state == "Recuo" then
		-- Recua de costas para longe do alvo, atirando de arco se der.
		moveTo(brain, position - toTarget * 12 + side * 6)
		if Combat.hasItem(c, "Bow") then
			attack(brain, "Bow", targetRoot, math.clamp(distance / 80, 0.3, 1))
		end
		return
	end

	if brain.state == "Flanco" then
		-- Contorna o escudo: vai para o lado ou para as costas do alvo.
		local targetLook = flat(targetRoot.CFrame.LookVector)
		local flankPoint = targetRoot.Position - targetLook * BotsConfig.FLANK_DISTANCE + side * 4
		moveTo(brain, flankPoint)
		local behind = targetLook:Dot(flat(position - targetRoot.Position)) < 0
		if behind and distance < CombatConfig.Weapons.Spear.meleeRange then
			if axeInHand then
				attack(brain, "Axe", targetRoot, 0)
			elseif Combat.hasItem(c, "Spear") then
				attack(brain, "Spear", targetRoot, 0)
			end
		end
		return
	end

	-- Combate: escolhe a arma pela distância.
	local axeThrow = BotsConfig.AXE_THROW_RANGE
	local spearThrow = BotsConfig.SPEAR_THROW_RANGE
	local hasBow = Combat.hasItem(c, "Bow")
	local hasSpear = Combat.hasItem(c, "Spear")
	if distance > BotsConfig.BOW_MIN_RANGE and not hasBow then
		-- Sem arco: aproxima em zigue-zague e tenta arremessar.
		moveTo(brain, targetRoot.Position - toTarget * 4 + side * 5)
		if axeInHand and distance <= axeThrow[2] and random:NextNumber() < 0.2 then
			attack(brain, "Axe", targetRoot, 1)
		elseif hasSpear and distance <= spearThrow[2] and random:NextNumber() < 0.2 then
			attack(brain, "Spear", targetRoot, 1)
		end
	elseif distance > BotsConfig.BOW_MIN_RANGE then
		-- Distância: arco, andando de lado para não ser alvo fácil.
		moveTo(brain, position + side * 8 + toTarget * (if distance > 50 then 6 else 0))
		if random:NextNumber() < 0.15 and axeInHand and distance <= axeThrow[2] then
			attack(brain, "Axe", targetRoot, 1)
		elseif hasSpear and random:NextNumber() < 0.12 and distance <= spearThrow[2] then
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
		elseif hasSpear and distance <= CombatConfig.Weapons.Spear.meleeRange then
			attack(brain, "Spear", targetRoot, 0)
		elseif axeInHand and distance >= axeThrow[1] and random:NextNumber() < 0.25 then
			attack(brain, "Axe", targetRoot, 1)
		elseif hasSpear and distance >= spearThrow[1] and random:NextNumber() < 0.2 then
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
			local canBlock = typeof(stamina) == "number" and stamina > 30 and Combat.hasItem(character, "Shield")
			if not isThrow and canBlock and random:NextNumber() < 0.6 then
				face(brain, attackerRoot.Position)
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
	-- O Animate de jogador não roda em bot: o servidor toca as animações (ver animate).
	local animateScript = character:FindFirstChild("Animate")
	if animateScript ~= nil then
		animateScript:Destroy()
	end
	local alignAttachment = Instance.new("Attachment")
	alignAttachment.Name = "BotAlign"
	alignAttachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = alignAttachment
	align.Responsiveness = BotsConfig.TURN_RESPONSIVENESS
	align.MaxTorque = 1e6
	align.PrimaryAxisOnly = false
	align.Enabled = false
	align.Parent = root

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
		align = align,
		tracks = loadTracks(humanoid),
		currentTrack = nil,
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
			animate(brain)
			if now >= brain.nextThink then
				brain.nextThink = now + brain.difficulty.thinkInterval
				think(brain)
			end
		end
	end)
end

return Bots
