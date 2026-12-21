--!strict
-- Animações de combate feitas por código (sem asset de animação). Dono: João.
-- Roda em cada cliente para todos os personagens por perto: mexe no C0 dos ombros, da cintura e
-- da raiz por cima da animação padrão do Roblox. Mudança de C0 no cliente não replica, então cada
-- cliente anima todo mundo a partir dos remotes e atributos do combate.
--
-- API (uso interno do Combat do cliente):
--   Animator.start()
--   Animator.playAttack(character, weapon, windup, isThrow)  -- windup em segundos (0 = sai na hora)
--   Animator.flinch(character)                               -- tranco de quem apanhou
--   Animator.hitStop(character, seconds)                     -- congela o golpe um instante ao acertar
--   Animator.setLocalCharge(charge)                          -- 0 a 1, braço sobe enquanto segura o clique

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Animator = {}

local MAX_DISTANCE = 200 -- não anima quem está longe
local STRIKE_TIME = 0.12 -- golpe propriamente dito, depois da preparação
local RECOVER_TIME = 0.28
local FLINCH_TIME = 0.22
local SMOOTH = 22 -- quanto maior, mais rápido a pose segue o alvo

type Pose = { right: CFrame, left: CFrame, waist: CFrame, root: CFrame }

type Action = {
	weapon: string,
	isThrow: boolean,
	windup: number,
	startedAt: number,
}

type Rig = {
	rightShoulder: Motor6D?,
	leftShoulder: Motor6D?,
	waist: Motor6D?,
	root: Motor6D?,
	base: { [Motor6D]: CFrame },
	current: Pose,
	action: Action?,
	flinchAt: number,
	frozenUntil: number,
	frozenTime: number,
}

local rigs: { [Model]: Rig } = {}
local localCharge = 0

local I = CFrame.identity

local function rx(deg: number): CFrame
	return CFrame.Angles(math.rad(deg), 0, 0)
end
local function ry(deg: number): CFrame
	return CFrame.Angles(0, math.rad(deg), 0)
end
local function rz(deg: number): CFrame
	return CFrame.Angles(0, 0, math.rad(deg))
end

local function pose(right: CFrame?, left: CFrame?, waist: CFrame?, root: CFrame?): Pose
	return { right = right or I, left = left or I, waist = waist or I, root = root or I }
end

local function lerpPose(a: Pose, b: Pose, alpha: number): Pose
	return {
		right = a.right:Lerp(b.right, alpha),
		left = a.left:Lerp(b.left, alpha),
		waist = a.waist:Lerp(b.waist, alpha),
		root = a.root:Lerp(b.root, alpha),
	}
end

-- Ângulos no espaço do tronco: rx(+) ergue o braço para a frente (90 = reto para a frente,
-- 180 = para cima). Na cintura, rx(-) inclina o tronco para a frente.
local HOLD: { [string]: Pose } = {
	Axe = pose(rx(25)),
	Spear = pose(rx(35) * ry(10)),
	Bow = pose(rx(80) * ry(-10), rx(88) * ry(25)),
}

-- Poses de cada ataque: preparação (windup) e golpe (strike).
local MELEE: { [string]: { windup: Pose, strike: Pose } } = {
	Axe = {
		windup = pose(rx(160) * rz(-25), rx(20), ry(25)),
		strike = pose(rx(35) * rz(15), rx(10), ry(-30) * rx(-12)),
	},
	Spear = {
		windup = pose(CFrame.new(0, 0, 0.6) * rx(80), rx(30), ry(30)),
		strike = pose(CFrame.new(0, 0, -0.9) * rx(95), rx(15), ry(-25) * rx(-10)),
	},
}

local THROW: Pose = pose(rx(200), rx(40), ry(30) * rx(8))
local THROW_STRIKE: Pose = pose(rx(70), rx(10), ry(-25) * rx(-15))
local BOW_DRAWN: Pose = pose(rx(85) * ry(-60), rx(90) * ry(25), ry(15))
local BOW_RELEASE: Pose = pose(rx(95) * ry(-20), rx(90) * ry(25))
local BLOCK_LEFT = rx(40) * ry(-35)
local SPRINT_WAIST = rx(-12)
local DOWNED: Pose = pose(rx(10), rx(10), rx(-30), CFrame.new(0, -1.4, 0))
local SLIDE: Pose = pose(rx(40), rx(60) * rz(20), rx(18), CFrame.new(0, -1.3, 0) * rx(-8))

local function findMotor(character: Model, partName: string, motorName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	local motor = if part ~= nil then part:FindFirstChild(motorName) else nil
	if motor ~= nil and motor:IsA("Motor6D") then
		return motor
	end
	return nil
end

local function makeRig(character: Model): Rig?
	local rig: Rig = {
		rightShoulder = findMotor(character, "RightUpperArm", "RightShoulder") or findMotor(character, "Torso", "Right Shoulder"),
		leftShoulder = findMotor(character, "LeftUpperArm", "LeftShoulder") or findMotor(character, "Torso", "Left Shoulder"),
		waist = findMotor(character, "UpperTorso", "Waist"),
		root = findMotor(character, "LowerTorso", "Root") or findMotor(character, "HumanoidRootPart", "RootJoint"),
		base = {},
		current = pose(),
		action = nil,
		flinchAt = -1,
		frozenUntil = 0,
		frozenTime = 0,
	}
	if rig.rightShoulder == nil then
		return nil
	end
	for _, motor in { rig.rightShoulder, rig.leftShoulder, rig.waist, rig.root } do
		if motor ~= nil then
			rig.base[motor] = motor.C0
		end
	end
	return rig
end

local function getRig(character: Model): Rig?
	local rig = rigs[character]
	if rig ~= nil then
		return rig
	end
	local created = makeRig(character)
	if created ~= nil then
		rigs[character] = created
		character.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				rigs[character] = nil
			end
		end)
	end
	return created
end

-- Gira o C0 em volta da própria junta, no espaço da peça de cima (tronco/raiz).
local function apply(motor: Motor6D?, base: CFrame?, offset: CFrame)
	if motor == nil or base == nil then
		return
	end
	local pivot = CFrame.new(base.Position)
	motor.C0 = pivot * offset * pivot:Inverse() * base
end

-- Pose alvo de um personagem neste instante.
local function targetPose(character: Model, rig: Rig, t: number, isLocal: boolean): (Pose, number)
	local weapon = character:GetAttribute("Weapon")
	local weaponName = if typeof(weapon) == "string" then weapon else "Axe"
	local target = HOLD[weaponName] or pose()
	local smooth = SMOOTH

	if character:GetAttribute("Downed") == true then
		return DOWNED, 8
	end

	local slideUntil = character:GetAttribute("SlideUntil")
	if typeof(slideUntil) == "number" and workspace:GetServerTimeNow() < slideUntil then
		return SLIDE, 30
	end

	-- Carga do clique (só o próprio jogador sabe): o braço vai subindo.
	if isLocal and localCharge > 0 and rig.action == nil then
		local prep = if weaponName == "Bow" then BOW_DRAWN else (MELEE[weaponName] and MELEE[weaponName].windup or THROW)
		if weaponName ~= "Bow" and localCharge > 0.3 then
			prep = THROW
		end
		target = lerpPose(target, prep, math.clamp(localCharge * 1.4, 0, 1))
	end

	local action = rig.action
	if action ~= nil then
		local elapsed = t - action.startedAt
		local strikePose: Pose
		local windPose: Pose
		if action.weapon == "Bow" then
			windPose, strikePose = BOW_DRAWN, BOW_RELEASE
		elseif action.isThrow then
			windPose, strikePose = THROW, THROW_STRIKE
		else
			local melee = MELEE[action.weapon] or MELEE.Axe
			windPose, strikePose = melee.windup, melee.strike
		end
		if elapsed < action.windup then
			target = lerpPose(target, windPose, math.clamp(elapsed / math.max(action.windup, 0.01) * 1.6, 0, 1))
			smooth = 30
		elseif elapsed < action.windup + STRIKE_TIME then
			target = strikePose
			smooth = 60
		elseif elapsed < action.windup + STRIKE_TIME + RECOVER_TIME then
			target = lerpPose(strikePose, target, (elapsed - action.windup - STRIKE_TIME) / RECOVER_TIME)
		else
			rig.action = nil
		end
	end

	-- Escudo erguido: braço esquerdo na frente do peito.
	if character:GetAttribute("Blocking") == true then
		target = { right = target.right, left = BLOCK_LEFT, waist = target.waist, root = target.root }
	end

	-- Corrida: tronco inclinado para a frente.
	if character:GetAttribute("Sprinting") == true and rig.action == nil then
		target = { right = target.right, left = target.left, waist = target.waist * SPRINT_WAIST, root = target.root }
	end

	-- Tranco de quem apanhou.
	local sinceFlinch = t - rig.flinchAt
	if sinceFlinch >= 0 and sinceFlinch < FLINCH_TIME then
		local k = math.sin(sinceFlinch / FLINCH_TIME * math.pi)
		target = { right = target.right, left = target.left, waist = target.waist * rx(14 * k) * ry(-8 * k), root = target.root }
	end

	return target, smooth
end

local function step(dt: number)
	local localCharacter = Players.LocalPlayer.Character
	local camera = workspace.CurrentCamera
	local origin = if camera ~= nil then camera.CFrame.Position else Vector3.zero
	local clock = os.clock()

	for character, rig in rigs do
		local primary = character.PrimaryPart
		if primary == nil or (primary.Position - origin).Magnitude > MAX_DISTANCE then
			continue
		end
		-- Hit stop: o tempo do personagem para um instante quando o golpe acerta.
		if clock < rig.frozenUntil then
			if rig.action ~= nil then
				rig.action.startedAt += dt
			end
			continue
		end
		local target, smooth = targetPose(character, rig, clock, character == localCharacter)
		local alpha = 1 - math.exp(-smooth * dt)
		rig.current = lerpPose(rig.current, target, alpha)
		apply(rig.rightShoulder, rig.base[rig.rightShoulder :: any], rig.current.right)
		apply(rig.leftShoulder, rig.base[rig.leftShoulder :: any], rig.current.left)
		if rig.waist ~= nil then
			apply(rig.waist, rig.base[rig.waist :: any], rig.current.waist)
			apply(rig.root, rig.base[rig.root :: any], rig.current.root)
		else
			-- R6 não tem cintura: inclinação e altura vão juntas na raiz.
			apply(rig.root, rig.base[rig.root :: any], rig.current.root * rig.current.waist)
		end
	end
end

function Animator.playAttack(character: Model, weapon: string, windup: number, isThrow: boolean)
	local rig = getRig(character)
	if rig == nil then
		return
	end
	rig.action = { weapon = weapon, isThrow = isThrow, windup = math.max(windup, 0), startedAt = os.clock() }
end

function Animator.flinch(character: Model)
	local rig = getRig(character)
	if rig ~= nil then
		rig.flinchAt = os.clock()
	end
end

function Animator.hitStop(character: Model, seconds: number)
	local rig = getRig(character)
	if rig ~= nil then
		rig.frozenUntil = os.clock() + seconds
	end
end

function Animator.setLocalCharge(charge: number)
	localCharge = charge
end

local function track(character: Model)
	-- Espera o corpo montar antes de guardar os C0 originais.
	task.spawn(function()
		local ok = character:WaitForChild("HumanoidRootPart", 10) ~= nil
		if ok and character:GetAttribute("Team") == nil then
			character:GetAttributeChangedSignal("Team"):Wait()
		end
		if ok and character.Parent ~= nil then
			task.wait(0.2)
			getRig(character)
		end
	end)
end

local function watchFolder(folder: Instance)
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") ~= nil then
			track(child)
		end
	end
	folder.ChildAdded:Connect(function(child)
		if child:IsA("Model") then
			task.defer(function()
				if child:FindFirstChildOfClass("Humanoid") ~= nil then
					track(child)
				end
			end)
		end
	end)
end

function Animator.start()
	watchFolder(workspace)
	RunService.Stepped:Connect(function(_, dt)
		step(dt)
	end)
end

return Animator
