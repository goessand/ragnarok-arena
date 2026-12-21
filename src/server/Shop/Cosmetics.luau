--!strict
-- Cosméticos no personagem: só aparência, nada de vantagem. Dono: rk.
-- Cada cosmético de Config/Shop.Cosmetics vira peças soldadas ao corpo, sem colisão, sem massa e fora dos
-- raycasts (CanQuery falso), para não mudar a hitbox nem o combate do João.
--
-- Qual cosmético vestir em cada slot:
--   * profile.cosmeticsEquipped[slot] quando o Data tiver esse campo (issue #19);
--   * senão, o primeiro cosmético comprado de cada slot (pela ordem do catálogo).
-- Escudo e Machado dependem do modelo da arma (área do João): ficam sem visual até combinarmos um gancho.
--
-- API pública (usada pelo Shop):
--   Cosmetics.start()
--   Cosmetics.equippedFor(profile): { [string]: string }   -- slot -> id
--   Cosmetics.apply(player)                                -- veste o personagem atual de novo

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.Shop)
local Data = require(script.Parent.Parent.Data)

type Profile = Data.Profile
type Builder = (folder: Folder, character: Model) -> ()

local Cosmetics = {}

local FOLDER_NAME = "Cosmeticos"

local lastLook: { [Player]: string } = {}
local started = false

---------------------------------------------------------------------------
-- Peças
---------------------------------------------------------------------------

local function bodyPart(character: Model, names: { string }): BasePart?
	for _, name in names do
		local part = character:FindFirstChild(name)
		if part ~= nil and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

-- Peça decorativa soldada a `anchor` na posição relativa `offset`.
local function piece(
	folder: Folder,
	anchor: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.CFrame = anchor.CFrame * offset
	part.Parent = folder
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
	return part
end

local IRON = Color3.fromRGB(58, 60, 66)
local FEATHER = Color3.fromRGB(18, 18, 22)
local FUR = Color3.fromRGB(122, 118, 110)
local FUR_DARK = Color3.fromRGB(84, 80, 74)

local BUILDERS: { [string]: Builder } = {
	-- Elmo de ferro com duas asas negras de corvo
	ElmoCorvo = function(folder, character)
		local head = bodyPart(character, { "Head" })
		if head == nil then
			return
		end
		piece(folder, head, "Elmo", Vector3.new(1.35, 0.75, 1.35), CFrame.new(0, 0.3, 0), IRON, Enum.Material.Metal, Enum.PartType.Cylinder)
			.CFrame = head.CFrame * CFrame.new(0, 0.32, 0) * CFrame.Angles(0, 0, math.rad(90))
		piece(folder, head, "Nasal", Vector3.new(0.14, 0.55, 0.12), CFrame.new(0, 0.05, -0.66), IRON, Enum.Material.Metal)
		for _, side in { -1, 1 } do
			for index = 1, 3 do
				local length = 1.0 - (index - 1) * 0.22
				piece(
					folder,
					head,
					"Pena" .. index,
					Vector3.new(0.08, 0.28, length),
					CFrame.new(side * 0.72, 0.35 + index * 0.14, 0.15) * CFrame.Angles(math.rad(-35 - index * 8), 0, side * math.rad(-20)),
					FEATHER,
					Enum.Material.SmoothPlastic
				)
			end
		end
	end,

	-- Capa de pele de lobo nas costas, com a gola nos ombros
	CapaLobo = function(folder, character)
		local torso = bodyPart(character, { "UpperTorso", "Torso" })
		if torso == nil then
			return
		end
		local back = torso.Size.Z / 2
		piece(folder, torso, "Capa", Vector3.new(1.9, 2.6, 0.12), CFrame.new(0, -0.55, back + 0.1) * CFrame.Angles(math.rad(6), 0, 0), FUR, Enum.Material.Fabric)
		piece(folder, torso, "Gola", Vector3.new(2.3, 0.45, 1.25), CFrame.new(0, torso.Size.Y / 2 - 0.05, 0.05), FUR_DARK, Enum.Material.Fabric)
	end,
}

---------------------------------------------------------------------------
-- Escolha e aplicação
---------------------------------------------------------------------------

function Cosmetics.equippedFor(profile: Profile): { [string]: string }
	local owned = profile.cosmetics
	local result: { [string]: string } = {}
	local chosen = (profile :: any).cosmeticsEquipped
	if typeof(chosen) == "table" then
		for _, cosmetic in ShopConfig.Cosmetics do
			if chosen[cosmetic.slot] == cosmetic.id and owned[cosmetic.id] == true then
				result[cosmetic.slot] = cosmetic.id
			end
		end
		return result
	end
	local sorted: { ShopConfig.Cosmetic } = table.clone(ShopConfig.Cosmetics)
	table.sort(sorted, function(a, b)
		return a.order < b.order
	end)
	for _, cosmetic in sorted do
		if owned[cosmetic.id] == true and result[cosmetic.slot] == nil then
			result[cosmetic.slot] = cosmetic.id
		end
	end
	return result
end

-- Texto que muda só quando o visual muda (evita refazer as peças a cada mudança do perfil).
local function lookKey(equipped: { [string]: string }): string
	local parts: { string } = {}
	for slot, id in equipped do
		table.insert(parts, slot .. "=" .. id)
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

local function dress(character: Model, equipped: { [string]: string })
	local old = character:FindFirstChild(FOLDER_NAME)
	if old ~= nil then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, id in equipped do
		local builder = BUILDERS[id]
		if builder ~= nil then
			local ok, err = pcall(builder, folder, character)
			if not ok then
				warn("[Cosmetics] erro ao vestir", id, err)
			end
		end
	end
	folder.Parent = character
end

function Cosmetics.apply(player: Player)
	local character = player.Character
	local profile = Data.get(player)
	if character == nil or profile == nil then
		return
	end
	local equipped = Cosmetics.equippedFor(profile)
	lastLook[player] = lookKey(equipped)
	dress(character, equipped)
end

local function onCharacter(player: Player, character: Model)
	-- Espera o corpo montar e o perfil carregar
	character:WaitForChild("Head", 10)
	if not Data.waitFor(player) or player.Character ~= character then
		return
	end
	Cosmetics.apply(player)
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	local character = player.Character
	if character ~= nil then
		task.spawn(onCharacter, player, character)
	end
end

function Cosmetics.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastLook[player] = nil
	end)
	-- Comprou ou trocou: veste de novo só se o visual mudou
	Data.onChanged(function(player, profile)
		local key = lookKey(Cosmetics.equippedFor(profile))
		if lastLook[player] ~= key then
			Cosmetics.apply(player)
		end
	end)
end

return Cosmetics
