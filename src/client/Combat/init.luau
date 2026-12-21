--!strict
-- Controles e efeitos do combate no cliente. Dono: João.
-- O cliente só pede (Combat_Action) e mostra; o servidor decide acertos e dano.
--
-- API pública:
--   CombatClient.start()
--   CombatClient.getCharge(): number   -- 0 a 1 enquanto o clique está segurado
--
-- Publica no LocalPlayer o atributo local "Charge" (0 a 1) para o HUD. Ele é definido no cliente,
-- então só existe na máquina do próprio jogador, que é onde o HUD roda.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local CombatRemotes = require(Shared.Remotes.Combat)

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
local function aimTarget(character: Model): Vector3
	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	local direction = camera.CFrame.LookVector * CombatConfig.MAX_AIM_DISTANCE * 0.9
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { character }
	local projectiles = workspace:FindFirstChild("Projectiles")
	if projectiles ~= nil then
		table.insert(exclude, projectiles)
	end
	params.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(origin, direction, params)
	return if result ~= nil then result.Position else origin + direction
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

-- Aviso de ataque: o atacante brilha em laranja enquanto prepara o golpe.
local function onWindup(attacker: Model, _weapon: string, duration: number)
	if typeof(attacker) ~= "Instance" or not attacker:IsA("Model") then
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

-- Número de dano flutuando onde o golpe acertou.
local function onHit(_victim: Model, damage: number, position: Vector3, kind: string)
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

local function onInputBegan(input: InputObject, processed: boolean)
	if processed then
		return
	end
	local character = getCharacter()
	if input.KeyCode == Enum.KeyCode.LeftControl then
		mouseFree = not mouseFree
		return
	end
	if character == nil then
		return
	end
	local weapon = WEAPON_KEYS[input.KeyCode]
	local item = ITEM_KEYS[input.KeyCode]
	if item ~= nil then
		CombatRemotes.Action:FireServer({ kind = "item", item = item })
	elseif weapon ~= nil then
		CombatRemotes.Action:FireServer({ kind = "equip", weapon = weapon })
	elseif input.KeyCode == Enum.KeyCode.Q then
		CombatRemotes.Action:FireServer({ kind = "dodge" })
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not mouseFree then
		pressStartedAt = os.clock()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		CombatRemotes.Action:FireServer({ kind = "block", active = true })
	end
end

local function onInputEnded(input: InputObject, _processed: boolean)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		sendAttack()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		CombatRemotes.Action:FireServer({ kind = "block", active = false })
	end
end

-- Câmera por cima do ombro e personagem virado para onde a câmera olha.
local lastCharge = -1
local mouseLocked = false -- se fomos nós que prendemos o mouse no centro

local function onRenderStep()
	local charge = CombatClient.getCharge()
	if charge ~= lastCharge then
		lastCharge = charge
		player:SetAttribute("Charge", charge)
	end

	local character, humanoid, root = getCharacter()
	-- No lobby (ou sem time) não há câmera de ombro nem mouse preso.
	local inLobby = workspace:GetAttribute("ServerKind") == "Lobby"
		or (character ~= nil and character:GetAttribute("Team") == nil)
	if humanoid == nil or root == nil or inLobby then
		if humanoid ~= nil then
			humanoid.AutoRotate = true
			humanoid.CameraOffset = Vector3.zero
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
	humanoid.CameraOffset = CAMERA_OFFSET
	-- Na compra de kit o mouse fica solto para a tela do rk.
	local shopping = workspace:GetAttribute("RoundState") == "Preparando"
	local wantLocked = not (mouseFree or shopping)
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
	RunService:BindToRenderStep("CombatCamera", Enum.RenderPriority.Camera.Value + 1, onRenderStep)
end

return CombatClient
