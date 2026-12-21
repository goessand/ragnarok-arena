--!strict
-- Armas visíveis no personagem. Dono: João. Uso interno do Combat.
-- A arma ativa fica na mão; as outras do kit ficam nas costas ou na cintura. O escudo fica no
-- antebraço esquerdo. Funciona em R15 e R6. É só visual: não tem colisão nem muda a hitbox.
--
-- Estrutura criada no personagem:
--   character.Gear (Folder)
--     Axe, Bow, Spear, Shield (Model, PrimaryPart "Handle", com uma Weld "Grip" no Handle)
-- Para cosméticos de arma (rk): solde as peças novas no Handle do Model da arma e deixe as peças
-- originais com Transparency 1 e o atributo "Hidden" = true. Este módulo só mexe na Transparency
-- das peças que não têm "Hidden" = true.

local Gear = {}

type Slot = "Hand" | "LeftHand" | "Back" | "Hip" | "Arm"

local WOOD = Color3.fromRGB(110, 78, 50)
local DARK_WOOD = Color3.fromRGB(80, 55, 35)
local IRON = Color3.fromRGB(150, 150, 158)
local LEATHER = Color3.fromRGB(70, 45, 30)

local function part(name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	if shape ~= nil then
		p.Shape = shape
	end
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	return p
end

-- Solda "child" em "handle" na posição relativa dada (no espaço do Handle).
local function attach(model: Model, handle: BasePart, child: BasePart, offset: CFrame)
	child.CFrame = handle.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = child
	weld.Parent = child
	child.Parent = model
end

-- Cada arma: cabo no eixo Y do Handle, ponta para +Y. grip = onde a mão segura (no espaço do Handle).
local function buildAxe(): (Model, CFrame)
	local model = Instance.new("Model")
	model.Name = "Axe"
	local handle = part("Handle", Vector3.new(0.22, 2.6, 0.22), WOOD, Enum.Material.Wood, Enum.PartType.Cylinder)
	-- Cylinder tem o eixo em X: gira para ficar em Y.
	handle.Size = Vector3.new(2.6, 0.22, 0.22)
	handle.CFrame = CFrame.Angles(0, 0, math.rad(90))
	handle.Parent = model
	model.PrimaryPart = handle
	local axis = CFrame.Angles(0, 0, math.rad(-90)) -- volta para o espaço "cabo em Y"
	attach(model, handle, part("Lamina", Vector3.new(0.12, 0.8, 0.9), IRON, Enum.Material.Metal), axis * CFrame.new(0, 1.0, -0.45))
	attach(model, handle, part("Fio", Vector3.new(0.08, 1.05, 0.12), Color3.fromRGB(200, 200, 210), Enum.Material.Metal), axis * CFrame.new(0, 1.0, -0.92))
	attach(model, handle, part("Couro", Vector3.new(0.26, 0.5, 0.26), LEATHER, Enum.Material.Fabric), axis * CFrame.new(0, -0.9, 0))
	return model, axis * CFrame.new(0, -0.85, 0)
end

local function buildSpear(): (Model, CFrame)
	local model = Instance.new("Model")
	model.Name = "Spear"
	local handle = part("Handle", Vector3.new(6.5, 0.2, 0.2), DARK_WOOD, Enum.Material.Wood, Enum.PartType.Cylinder)
	handle.CFrame = CFrame.Angles(0, 0, math.rad(90))
	handle.Parent = model
	model.PrimaryPart = handle
	local axis = CFrame.Angles(0, 0, math.rad(-90))
	local tip = Instance.new("WedgePart")
	tip.Name = "Ponta"
	tip.Size = Vector3.new(0.12, 0.9, 0.35)
	tip.Color = IRON
	tip.Material = Enum.Material.Metal
	tip.CanCollide = false
	tip.CanQuery = false
	tip.CanTouch = false
	tip.Massless = true
	tip.CastShadow = false
	attach(model, handle, tip, axis * CFrame.new(0, 3.65, 0))
	local tip2 = tip:Clone()
	attach(model, handle, tip2, axis * CFrame.new(0, 3.65, 0) * CFrame.Angles(0, math.rad(180), 0))
	attach(model, handle, part("Amarra", Vector3.new(0.26, 0.3, 0.26), LEATHER, Enum.Material.Fabric), axis * CFrame.new(0, 3.1, 0))
	return model, axis * CFrame.new(0, -0.6, 0)
end

local function buildBow(): (Model, CFrame)
	local model = Instance.new("Model")
	model.Name = "Bow"
	local handle = part("Handle", Vector3.new(0.2, 0.6, 0.25), LEATHER, Enum.Material.Fabric)
	handle.Parent = model
	model.PrimaryPart = handle
	-- Dois braços do arco curvados para trás (+Z) e a corda.
	attach(model, handle, part("BracoCima", Vector3.new(0.14, 1.9, 0.18), WOOD, Enum.Material.Wood), CFrame.new(0, 1.15, 0.25) * CFrame.Angles(math.rad(-18), 0, 0))
	attach(model, handle, part("BracoBaixo", Vector3.new(0.14, 1.9, 0.18), WOOD, Enum.Material.Wood), CFrame.new(0, -1.15, 0.25) * CFrame.Angles(math.rad(18), 0, 0))
	attach(model, handle, part("Corda", Vector3.new(0.04, 4.1, 0.04), Color3.fromRGB(230, 225, 210), Enum.Material.Fabric), CFrame.new(0, 0, 0.62))
	return model, CFrame.new()
end

local function buildShield(): (Model, CFrame)
	local model = Instance.new("Model")
	model.Name = "Shield"
	-- Escudo redondo viking: disco de madeira com aro e umbo de ferro. Face para -Z.
	local handle = part("Handle", Vector3.new(0.2, 3.2, 3.2), WOOD, Enum.Material.WoodPlanks, Enum.PartType.Cylinder)
	handle.CFrame = CFrame.Angles(0, math.rad(90), 0)
	handle.Parent = model
	model.PrimaryPart = handle
	local face = CFrame.Angles(0, math.rad(-90), 0) -- espaço com a face para -Z
	attach(model, handle, part("Aro", Vector3.new(0.24, 3.35, 3.35), IRON, Enum.Material.Metal, Enum.PartType.Cylinder), CFrame.new(0.01, 0, 0))
	local paint = part("Pintura", Vector3.new(0.22, 3.0, 3.0), Color3.fromRGB(150, 40, 35), Enum.Material.WoodPlanks, Enum.PartType.Cylinder)
	attach(model, handle, paint, CFrame.new(0.02, 0, 0))
	attach(model, handle, part("Umbo", Vector3.new(0.7, 0.7, 0.7), IRON, Enum.Material.Metal, Enum.PartType.Ball), face * CFrame.new(0, 0, -0.15))
	return model, face
end

local BUILDERS: { [string]: () -> (Model, CFrame) } = {
	Axe = buildAxe,
	Spear = buildSpear,
	Bow = buildBow,
	Shield = buildShield,
}

-- Onde fica cada arma guardada, no espaço da parte do corpo.
local HOLSTER: { [string]: { slot: Slot, offset: CFrame } } = {
	Axe = { slot = "Hip", offset = CFrame.new(0.95, -0.15, 0.25) * CFrame.Angles(math.rad(180), 0, math.rad(-12)) },
	Bow = { slot = "Back", offset = CFrame.new(0, 0, 0.75) * CFrame.Angles(0, 0, math.rad(40)) },
	Spear = { slot = "Back", offset = CFrame.new(0, 0, 0.6) * CFrame.Angles(0, 0, math.rad(-35)) },
	Shield = { slot = "Arm", offset = CFrame.new(0, 0, 0) },
}

-- Mão: cabo apontando para a frente com o braço solto (vira para cima ao erguer o braço).
local HAND_OFFSET = CFrame.new(0, -0.25, 0) * CFrame.Angles(math.rad(-90), 0, 0)
-- Arco na mão esquerda: em pé quando o braço aponta para a frente.
local BOW_HAND_OFFSET = CFrame.new(0, -0.25, 0) * CFrame.Angles(math.rad(-90), 0, 0)
-- Escudo no antebraço esquerdo, com a face para fora (frente do braço).
local SHIELD_ARM_OFFSET = CFrame.new(0, 0, -0.4)

local function bodyPart(character: Model, slot: Slot): BasePart?
	local names: { string }
	if slot == "Hand" then
		names = { "RightHand", "Right Arm" }
	elseif slot == "LeftHand" then
		names = { "LeftHand", "Left Arm" }
	elseif slot == "Arm" then
		names = { "LeftLowerArm", "Left Arm" }
	elseif slot == "Back" then
		names = { "UpperTorso", "Torso" }
	else
		names = { "LowerTorso", "Torso" }
	end
	for _, name in names do
		local found = character:FindFirstChild(name)
		if found ~= nil and found:IsA("BasePart") then
			return found
		end
	end
	return nil
end

local function isR6(character: Model): boolean
	return character:FindFirstChild("Torso") ~= nil and character:FindFirstChild("UpperTorso") == nil
end

local function setVisible(model: Model, visible: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Hidden") ~= true then
			d.Transparency = if visible then 0 else 1
		end
	end
end

local function ensure(character: Model, weapon: string): (Model?, CFrame?)
	local folder = character:FindFirstChild("Gear")
	if folder == nil then
		local created = Instance.new("Folder")
		created.Name = "Gear"
		created.Parent = character
		folder = created
	end
	local existing = (folder :: Instance):FindFirstChild(weapon)
	if existing ~= nil and existing:IsA("Model") then
		local grip = existing:GetAttribute("GripOffset")
		return existing, if typeof(grip) == "CFrame" then grip else CFrame.new()
	end
	local builder = BUILDERS[weapon]
	if builder == nil then
		return nil, nil
	end
	local model, grip = builder()
	model:SetAttribute("GripOffset", grip)
	local handle = model.PrimaryPart :: BasePart
	local weld = Instance.new("Weld")
	weld.Name = "Grip"
	weld.Part1 = handle
	weld.C1 = grip
	weld.Parent = handle
	model.Parent = folder
	return model, grip
end

local function place(character: Model, model: Model, slot: Slot, offset: CFrame)
	local handle = model.PrimaryPart
	local target = bodyPart(character, slot)
	if handle == nil or target == nil then
		return
	end
	local weld = handle:FindFirstChild("Grip")
	if weld == nil or not weld:IsA("Weld") then
		return
	end
	local c0 = offset
	if isR6(character) and (slot == "Hand" or slot == "LeftHand") then
		c0 = CFrame.new(0, -0.85, 0) * offset -- no R6 a "mão" é a ponta do braço inteiro
	elseif isR6(character) and slot == "Hip" then
		c0 = CFrame.new(0, -0.7, 0) * offset
	elseif isR6(character) and slot == "Arm" then
		c0 = CFrame.new(0, -0.4, 0) * offset
	end
	if weld.Part0 ~= target or weld.C0 ~= c0 then
		weld.Part0 = target
		weld.C0 = c0
	end
end

-- Atualiza as armas visíveis. kit = itens do kit (contagem), weapon = arma ativa.
function Gear.refresh(character: Model, weapon: string, kit: { [string]: number }, axeInHand: boolean)
	if character.Parent == nil then
		return
	end
	for name in BUILDERS do
		local owned = name == "Axe" or (kit[name] or 0) > 0
		local folder = character:FindFirstChild("Gear")
		if not owned then
			local model = if folder ~= nil then folder:FindFirstChild(name) else nil
			if model ~= nil and model:IsA("Model") then
				setVisible(model, false)
			end
			continue
		end
		local model = ensure(character, name)
		if model == nil then
			continue
		end
		if name == "Shield" then
			place(character, model, "Arm", SHIELD_ARM_OFFSET)
		elseif name == weapon and name == "Bow" then
			place(character, model, "LeftHand", BOW_HAND_OFFSET)
		elseif name == weapon then
			place(character, model, "Hand", HAND_OFFSET)
		else
			local holster = HOLSTER[name]
			place(character, model, holster.slot, holster.offset)
		end
		setVisible(model, not (name == "Axe" and not axeInHand))
	end
end

return Gear
