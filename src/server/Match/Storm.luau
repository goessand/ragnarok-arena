--!strict
-- Nevasca que fecha o mapa e empurra os times para o confronto. Dono: João.
--
-- API pública:
--   Storm.begin(center: Vector3)   -- começa a fechar a partir do raio inicial
--   Storm.stop()
--
-- Publica no workspace: StormActive (boolean), StormCenter (Vector3), StormRadius (number).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchConfig = require(ReplicatedStorage.Shared.Config.Match)
local Combat = require(script.Parent.Parent.Combat)

local Storm = {}

local running = 0 -- número da nevasca atual; muda a cada begin/stop para encerrar o laço antigo
local wall: Part? = nil

local function publish(active: boolean, center: Vector3, radius: number)
	workspace:SetAttribute("StormActive", active)
	workspace:SetAttribute("StormCenter", center)
	workspace:SetAttribute("StormRadius", radius)
end

local function makeWall(): Part
	local part = Instance.new("Part")
	part.Name = "ParedeDaNevasca"
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = Color3.fromRGB(220, 235, 255)
	part.Transparency = 0.2
	part.Parent = workspace
	return part
end

function Storm.stop()
	running += 1
	local current = wall
	if current ~= nil then
		current:Destroy()
		wall = nil
	end
	publish(false, Vector3.zero, 0)
end

function Storm.begin(center: Vector3)
	Storm.stop()
	running += 1
	local id = running
	local cfg = MatchConfig.Storm
	local part = makeWall()
	wall = part
	local startedAt = os.clock()

	task.spawn(function()
		while running == id do
			local progress = math.clamp((os.clock() - startedAt) / cfg.SHRINK_TIME, 0, 1)
			local radius = cfg.START_RADIUS + (cfg.END_RADIUS - cfg.START_RADIUS) * progress
			publish(true, center, radius)
			part.Size = Vector3.new(120, radius * 2, radius * 2)
			part.CFrame = CFrame.new(center + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.rad(90))

			for _, character in Combat.getFighters() do
				local root = character:FindFirstChild("HumanoidRootPart")
				if root ~= nil and root:IsA("BasePart") and Combat.isAlive(character) then
					local offset = root.Position - center
					if Vector3.new(offset.X, 0, offset.Z).Magnitude > radius then
						Combat.applyEnvironmentDamage(character, cfg.DAMAGE_PER_SECOND * cfg.TICK)
					end
				end
			end
			task.wait(cfg.TICK)
		end
	end)
end

return Storm
