--!strict
-- Controles e efeitos do combate no cliente. Dono: João.
-- O cliente só pede (Combat_Action) e mostra; o servidor decide acertos e dano.
--
-- API pública:
--   CombatClient.start()
--   CombatClient.getCharge(): number   -- 0 a 1 enquanto o clique está segurado
-- Mesmas ações das teclas, para os botões de toque do rk (src/client/UI/TouchControls):
--   CombatClient.attackPress()              -- começa a carregar (= apertar o clique)
--   CombatClient.attackRelease()            -- solta o golpe (= soltar o clique); toque curto = golpe rápido
--   CombatClient.setBlocking(active: boolean)
--   CombatClient.dodge()
--   CombatClient.equip(weapon: string)      -- "Axe", "Bow" ou "Spear"
--   CombatClient.useItem(item: string)      -- "Mead", "Horn" ou "Rune"
--   CombatClient.setSprinting(active: boolean)
--   CombatClient.slide()
-- No toque a mira continua no centro da tela, com ajuda de mira (Config/Combat.AimAssist).
--
-- Publica no LocalPlayer atributos locais para o HUD (definidos no cliente, não replicam):
--   Charge (number 0 a 1)         -- carga do clique segurado
--   HitConfirmAt (number)          -- os.clock() do último acerto deste jogador
--   HitConfirmKind (string)        -- "hit", "backstab", "block" ou "kill"
--
-- Controles: clique (segurar = arremesso/carga), botão direito = escudo, Q = esquiva,
-- Shift = correr, C = deslizar, 1/2/3 = armas, E/F/R = itens, Ctrl = soltar o mouse.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local CombatRemotes = require(Shared.Remotes.Combat)
local Animator = require(script.Animator)
local Feedback = require(script.Feedback)
local DevLog = require(script.DevLog)

local player = Players.LocalPlayer

local CAMERA_OFFSET = Vector3.new(2, 0.6, 0) -- câmera por cima do ombro direito
local TAP_TIME = 0.15 -- clique mais curto que isso é golpe rápido (carga 0)

local WEAPON_KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.One] = "Axe",
	[Enum.KeyCode.Two] = "Bow",
	[Enum.KeyCode.Three] = "Spear",
}

local ITEM_KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.E] = "Mead",
	[Enum.KeyCode.F] = "Horn",
	[Enum.KeyCode.R] = "Rune",
}

local CombatClient = {}

local pressStartedAt: number? = nil
local mouseFree = false

local function getCharacter(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if character == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, humanoid, root
end

-- Ponto do mundo que está no centro da tela (a mira).
local function aimParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { character }
	local projectiles = workspace:FindFirstChild("Projectiles")
	if projectiles ~= nil then
		table.insert(exclude, projectiles)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

-- Ajuda de mira no toque: o inimigo visível mais perto do centro, dentro de um cone pequeno.
local function assistedTarget(character: Model, origin: Vector3, look: Vector3, params: RaycastParams): Vector3?
	local assist = CombatConfig.AimAssist
	if not UserInputService.TouchEnabled or UserInputService.MouseEnabled then
		return nil
	end
	local myTeam = character:GetAttribute("Team")
	local cosCone = math.cos(math.rad(assist.touchConeDegrees))
	local best: Vector3? = nil
	local bestDot = cosCone
	for _, other in workspace:GetChildren() do
		if other == character or not other:IsA("Model") then
			continue
		end
		local team = other:GetAttribute("Team")
		if team == nil or team == myTeam or other:GetAttribute("Downed") == true then
			continue
		end
		local humanoid = other:FindFirstChildOfClass("Humanoid")
		local root = other:FindFirstChild("HumanoidRootPart")
		if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
			continue
		end
		local point = root.Position + Vector3.new(0, 0.5, 0)
		local offset = point - origin
		if offset.Magnitude > assist.maxDistance then
			continue
		end
		local dot = look:Dot(offset.Unit)
		if dot > bestDot then
			local hit = workspace:Raycast(origin, offset, params)
			if hit == nil or hit.Instance:IsDescendantOf(other) then
				best = point
				bestDot = dot
			end
		end
	end
	return best
end

local function aimTarget(character: Model): Vector3
	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	local direction = camera.CFrame.LookVector * CombatConfig.MAX_AIM_DISTANCE * 0.9
	local params = aimParams(character)
	local assisted = assistedTarget(character, origin, camera.CFrame.LookVector, params)
	if assisted ~= nil then
		return assisted
	end
	local result = workspace:Raycast(origin, direction, params)
	return if result ~= nil then result.Position else origin + direction
end

-- Previsão local: o golpe começa a animar e soar no clique, sem esperar o servidor.
-- O servidor continua decidindo o dano; o aviso dele para o próprio jogador só não repete a animação.
local localCooldowns: { [string]: number } = {}
local predictedAt = -math.huge

local function predictAttack(character: Model, weapon: string, charge: number): boolean
	if character:GetAttribute("Blocking") == true or character:GetAttribute("Downed") == true then
		return false
	end
	if workspace:GetAttribute("RoundState") == "Preparando" then
		return false
	end
	local now = os.clock()
	local isThrow = charge >= CombatConfig.CHARGE_THROW_THRESHOLD
	local weapons = CombatConfig.Weapons
	local key: string
	local windup: number
	local cooldown: number
	if weapon == "Axe" then
		if character:GetAttribute("AxeInHand") ~= true then
			return false
		end
		key = "Axe"
		windup = if isThrow then weapons.Axe.throwWindup else weapons.Axe.meleeWindup
		cooldown = if isThrow then weapons.Axe.throwWindup else weapons.Axe.meleeCooldown
	elseif weapon == "Bow" then
		key, windup, cooldown = "Bow", 0, weapons.Bow.cooldown
	elseif weapon == "Spear" then
		key = if isThrow then "SpearThrow" else "Spear"
		windup = if isThrow then weapons.Spear.throwWindup else weapons.Spear.meleeWindup
		cooldown = if isThrow then weapons.Spear.throwCooldown else weapons.Spear.meleeCooldown
	else
		return false
	end
	if now < (localCooldowns[key] or 0) then
		return false
	end
	localCooldowns[key] = now + cooldown
	predictedAt = now
	local throw = isThrow or weapon == "Bow"
	Animator.playAttack(character, weapon, windup, throw)
	local sound = if weapon == "Bow" then "BowShoot" elseif throw then "Throw" else "Swing"
	task.delay(windup, function()
		Feedback.playSound(sound, nil)
	end)
	return true
end

function CombatClient.getCharge(): number
	local started = pressStartedAt
	if started == nil then
		return 0
	end
	return math.clamp((os.clock() - started) / CombatConfig.MAX_CHARGE_TIME, 0, 1)
end

local function sendAttack()
	local character = getCharacter()
	local started = pressStartedAt
	pressStartedAt = nil
	if character == nil or started == nil then
		return
	end
	local held = os.clock() - started
	local charge = if held < TAP_TIME then 0 else math.clamp(held / CombatConfig.MAX_CHARGE_TIME, 0, 1)
	local weapon = character:GetAttribute("Weapon")
	if typeof(weapon) ~= "string" then
		return
	end
	predictAttack(character, weapon, charge)
	CombatRemotes.Action:FireServer({
		kind = "attack",
		weapon = weapon,
		target = aimTarget(character),
		charge = charge,
	})
end

-- Esquiva aprovada pelo servidor: empurra o personagem na direção em que o jogador anda.
local function onDodge()
	local _, humanoid, root = getCharacter()
	if humanoid == nil or root == nil then
		return
	end
	local direction = humanoid.MoveDirection
	if direction.Magnitude < 0.1 then
		direction = -root.CFrame.LookVector
	end
	direction = Vector3.new(direction.X, 0, direction.Z).Unit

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

-- Deslize aprovado pelo servidor: impulso para a frente que perde força aos poucos.
local function onSlide()
	local _, humanoid, root = getCharacter()
	if humanoid == nil or root == nil then
		return
	end
	local direction = humanoid.MoveDirection
	if direction.Magnitude < 0.1 then
		direction = root.CFrame.LookVector
	end
	direction = Vector3.new(direction.X, 0, direction.Z).Unit
	local cfg = CombatConfig.Slide

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.MaxForce = 4e5
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.PlaneVelocity = Vector2.new(direction.X, direction.Z) * cfg.speed
	velocity.Parent = root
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

-- Aviso de ataque: animação, som no momento do golpe e o atacante brilha em laranja.
local function onWindup(attacker: Model, weapon: string, duration: number, isThrow: boolean?)
	if typeof(attacker) ~= "Instance" or not attacker:IsA("Model") or typeof(weapon) ~= "string" then
		return
	end
	local throw = isThrow == true or weapon == "Bow"
	if attacker == player.Character and os.clock() - predictedAt < 0.6 then
		return -- o próprio jogador já viu e ouviu o golpe no clique
	end
	Animator.playAttack(attacker, weapon, duration, throw)
	local sound = if weapon == "Bow" then "BowShoot" elseif throw then "Throw" else "Swing"
	task.delay(duration, function()
		local root = attacker:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			Feedback.playSound(sound, root.Position)
		end
	end)
	if duration <= 0 then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 150, 40)
	highlight.FillTransparency = 0.6
	highlight.OutlineColor = Color3.fromRGB(255, 200, 80)
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = attacker
	task.delay(math.max(duration, 0.15), function()
		highlight:Destroy()
	end)
end

-- Acerto: som, estilhaços, tremida, empurrão e confirmação para a mira.
local function onHitFeel(victim: Model, damage: number, position: Vector3, kind: string, attacker: Model?)
	local me = player.Character
	local sound = if kind == "block" then "Block" elseif kind == "backstab" then "Backstab" else "Hit"
	Feedback.playSound(sound, position)
	Feedback.burst(position, kind)
	local feel = CombatConfig.Feel

	if typeof(victim) == "Instance" and victim:IsA("Model") and kind ~= "block" then
		Animator.flinch(victim)
		if victim == me then
			local scale = math.clamp(damage / 30, 0.4, 2)
			Feedback.shake(feel.hurtShake * scale)
			Feedback.hurtFlash(0.5 * scale)
			-- Empurrão para longe de quem bateu (o personagem é do cliente, então o cliente empurra).
			local root = (me :: Model):FindFirstChild("HumanoidRootPart")
			if root ~= nil and root:IsA("BasePart") and attacker ~= nil then
				local from = attacker:FindFirstChild("HumanoidRootPart")
				if from ~= nil and from:IsA("BasePart") then
					local away = root.Position - from.Position
					away = Vector3.new(away.X, 0, away.Z)
					if away.Magnitude > 0.1 then
						root.AssemblyLinearVelocity += away.Unit * feel.hurtPush + Vector3.new(0, 4, 0)
					end
				end
			end
		end
	elseif victim == me then
		Feedback.shake(feel.attackShake)
	end

	if attacker ~= nil and attacker == me then
		Feedback.shake(feel.attackShake)
		Animator.hitStop(attacker, feel.hitStop)
		player:SetAttribute("HitConfirmAt", os.clock())
		player:SetAttribute("HitConfirmKind", kind)
		-- Derrubou ou matou: confirmação mais forte.
		task.delay(0.12, function()
			if typeof(victim) ~= "Instance" or not victim:IsA("Model") then
				return
			end
			local humanoid = victim:FindFirstChildOfClass("Humanoid")
			if (humanoid ~= nil and humanoid.Health <= 0) or victim:GetAttribute("Downed") == true then
				player:SetAttribute("HitConfirmAt", os.clock())
				player:SetAttribute("HitConfirmKind", "kill")
				Feedback.playSound("Kill", nil)
				Feedback.burst(position, "kill")
			end
		end)
	end
end

-- Som de ações que não são golpe (trocar arma, esquiva, deslize, hidromel, cair).
local function onEffect(character: Model, effect: string)
	if typeof(character) ~= "Instance" or not character:IsA("Model") or typeof(effect) ~= "string" then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		Feedback.playSound(effect, root.Position)
	end
end

-- Número de dano flutuando onde o golpe acertou.
local function onHit(victim: Model, damage: number, position: Vector3, kind: string, attacker: Model?)
	if typeof(position) ~= "Vector3" or typeof(damage) ~= "number" or typeof(kind) ~= "string" then
		return
	end
	onHitFeel(victim, damage, position, kind, attacker)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position
	anchor.Parent = workspace

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 40)
	gui.StudsOffset = Vector3.new(0, 2, 0)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextStrokeTransparency = 0.3
	if kind == "block" then
		label.Text = "Bloqueado"
		label.TextColor3 = Color3.fromRGB(170, 200, 255)
	elseif kind == "backstab" then
		label.Text = string.format("%d nas costas!", math.floor(damage + 0.5))
		label.TextColor3 = Color3.fromRGB(255, 80, 60)
	else
		label.Text = tostring(math.floor(damage + 0.5))
		label.TextColor3 = Color3.fromRGB(255, 230, 120)
	end
	label.Parent = gui
	task.delay(0.8, function()
		anchor:Destroy()
	end)
end

-- Ações públicas: as teclas e os botões de toque do rk passam por aqui.
function CombatClient.attackPress()
	if getCharacter() == nil or pressStartedAt ~= nil then
		return
	end
	pressStartedAt = os.clock()
end

function CombatClient.attackRelease()
	if pressStartedAt ~= nil then
		sendAttack()
	end
end

function CombatClient.setBlocking(active: boolean)
	if active and getCharacter() == nil then
		return
	end
	CombatRemotes.Action:FireServer({ kind = "block", active = active })
end

function CombatClient.dodge()
	if getCharacter() ~= nil then
		CombatRemotes.Action:FireServer({ kind = "dodge" })
	end
end

function CombatClient.equip(weapon: string)
	if getCharacter() ~= nil then
		CombatRemotes.Action:FireServer({ kind = "equip", weapon = weapon })
	end
end

function CombatClient.useItem(item: string)
	if getCharacter() ~= nil then
		CombatRemotes.Action:FireServer({ kind = "item", item = item })
	end
end

function CombatClient.setSprinting(active: boolean)
	CombatRemotes.Action:FireServer({ kind = "sprint", active = active })
end

function CombatClient.slide()
	if getCharacter() ~= nil then
		CombatRemotes.Action:FireServer({ kind = "slide" })
	end
end

local function onInputBegan(input: InputObject, processed: boolean)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.LeftControl then
		mouseFree = not mouseFree
		return
	end
	local weapon = WEAPON_KEYS[input.KeyCode]
	local item = ITEM_KEYS[input.KeyCode]
	if item ~= nil then
		CombatClient.useItem(item)
	elseif weapon ~= nil then
		CombatClient.equip(weapon)
	elseif input.KeyCode == Enum.KeyCode.Q then
		CombatClient.dodge()
	elseif input.KeyCode == Enum.KeyCode.LeftShift then
		CombatClient.setSprinting(true)
	elseif input.KeyCode == Enum.KeyCode.C then
		CombatClient.slide()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not mouseFree then
		CombatClient.attackPress()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		CombatClient.setBlocking(true)
	end
end

local function onInputEnded(input: InputObject, _processed: boolean)
	if input.KeyCode == Enum.KeyCode.LeftShift then
		CombatClient.setSprinting(false)
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		CombatClient.attackRelease()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		CombatClient.setBlocking(false)
	end
end

-- Câmera por cima do ombro e personagem virado para onde a câmera olha.
local lastCharge = -1
local mouseLocked = false -- se fomos nós que prendemos o mouse no centro

local function onRenderStep(dt: number)
	local charge = CombatClient.getCharge()
	if charge ~= lastCharge then
		lastCharge = charge
		player:SetAttribute("Charge", charge)
		Animator.setLocalCharge(charge)
	end
	local shake = Feedback.cameraShakeOffset(dt)

	local character, humanoid, root = getCharacter()
	-- No lobby (ou sem time) não há câmera de ombro nem mouse preso.
	local inLobby = workspace:GetAttribute("ServerKind") == "Lobby"
		or (character ~= nil and character:GetAttribute("Team") == nil)
	if humanoid == nil or root == nil or inLobby then
		if humanoid ~= nil then
			humanoid.AutoRotate = true
			humanoid.CameraOffset = shake
		end
		-- Solta o mouse só uma vez, ao sair da mira. Forçar Default a cada quadro anulava o
		-- giro de câmera com o botão direito, que a câmera padrão faz prendendo o mouse.
		if mouseLocked then
			mouseLocked = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		return
	end
	humanoid.AutoRotate = false
	humanoid.CameraOffset = CAMERA_OFFSET + shake
	-- Na compra de kit o mouse fica solto para a tela do rk.
	local shopping = workspace:GetAttribute("RoundState") == "Preparando"
	-- No toque não há mouse para prender: a câmera gira arrastando o dedo.
	local wantLocked = UserInputService.MouseEnabled and not (mouseFree or shopping)
	if wantLocked then
		mouseLocked = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif mouseLocked then
		mouseLocked = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	local look = workspace.CurrentCamera.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 0.01 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flatLook.Unit)
	end
end

function CombatClient.start()
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	CombatRemotes.Dodge.OnClientEvent:Connect(onDodge)
	CombatRemotes.Windup.OnClientEvent:Connect(onWindup)
	CombatRemotes.Hit.OnClientEvent:Connect(onHit)
	CombatRemotes.Slide.OnClientEvent:Connect(onSlide)
	CombatRemotes.Effect.OnClientEvent:Connect(onEffect)
	-- Shift é a corrida: desliga a trava de câmera do Shift padrão do Roblox.
	pcall(function()
		player.DevEnableMouseLock = false
	end)
	Animator.start()
	task.spawn(DevLog.start)
	RunService:BindToRenderStep("CombatCamera", Enum.RenderPriority.Camera.Value + 1, onRenderStep)
end

return CombatClient
