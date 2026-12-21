--!strict
-- Sons, faíscas e tremida de câmera do combate. Dono: João. Só visual, no cliente.
--
-- API (uso interno do Combat do cliente):
--   Feedback.playSound(name, position?)    -- nome de Config/Combat.Sounds; sem posição = som "na cabeça"
--   Feedback.burst(position, kind)         -- faíscas/estilhaços no ponto do acerto
--   Feedback.shake(amount)                 -- tremida de câmera (studs)
--   Feedback.cameraShakeOffset(): Vector3  -- deslocamento atual, somado ao CameraOffset
--   Feedback.hurtFlash(strength)           -- tela pisca vermelho em quem apanhou

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)

local Feedback = {}

local SOUNDS = CombatConfig.Sounds :: { [string]: any }
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local shakeAmount = 0
local shakeSeed = math.random() * 1000
local flash: ColorCorrectionEffect? = nil

local soundTemplates: { [string]: Sound } = {}

local function template(name: string): Sound?
	local cached = soundTemplates[name]
	if cached ~= nil then
		return cached
	end
	local id = SOUNDS[name]
	if typeof(id) ~= "string" or id == "" then
		return nil
	end
	local mix = (SOUNDS.mix :: { [string]: { volume: number, pitch: number } })[name]
	local sound = Instance.new("Sound")
	sound.Name = "Combate_" .. name
	sound.SoundId = id
	sound.Volume = if mix ~= nil then mix.volume else 0.7
	sound.PlaybackSpeed = if mix ~= nil then mix.pitch else 1
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = 140
	sound.Parent = SoundService
	soundTemplates[name] = sound
	return sound
end

function Feedback.playSound(name: string, position: Vector3?)
	local base = template(name)
	if base == nil then
		return
	end
	local sound = base:Clone()
	-- Pequena variação de tom para não soar repetido.
	sound.PlaybackSpeed = base.PlaybackSpeed * (0.92 + math.random() * 0.16)
	if position == nil then
		sound.Parent = SoundService
		sound:Play()
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		task.delay(6, function()
			sound:Destroy()
		end)
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	sound.Parent = attachment
	sound:Play()
	task.delay(6, function()
		attachment:Destroy()
	end)
end

local BURST: { [string]: { color: ColorSequence, count: number, speed: number, size: number } } = {
	hit = { color = ColorSequence.new(Color3.fromRGB(190, 30, 25), Color3.fromRGB(90, 10, 10)), count = 14, speed = 14, size = 0.35 },
	backstab = { color = ColorSequence.new(Color3.fromRGB(230, 40, 30), Color3.fromRGB(110, 10, 10)), count = 26, speed = 18, size = 0.45 },
	block = { color = ColorSequence.new(Color3.fromRGB(255, 230, 140), Color3.fromRGB(255, 150, 40)), count = 18, speed = 22, size = 0.25 },
	kill = { color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 30, 25)), count = 32, speed = 20, size = 0.5 },
}

function Feedback.burst(position: Vector3, kind: string)
	local style = BURST[kind] or BURST.hit
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARK_TEXTURE
	emitter.Color = style.color
	emitter.LightEmission = if kind == "block" then 1 else 0.2
	emitter.Size = NumberSequence.new(style.size, 0)
	emitter.Lifetime = NumberRange.new(0.25, 0.5)
	emitter.Speed = NumberRange.new(style.speed * 0.5, style.speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -40, 0)
	emitter.Drag = 4
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(style.count)
	if kind == "block" then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 120)
		light.Range = 10
		light.Brightness = 3
		light.Parent = attachment
		TweenService:Create(light, TweenInfo.new(0.2), { Brightness = 0 }):Play()
	end
	task.delay(1, function()
		attachment:Destroy()
	end)
end

function Feedback.shake(amount: number)
	shakeAmount = math.max(shakeAmount, amount)
end

-- Chamado a cada quadro pela câmera do combate. Decai sozinho.
function Feedback.cameraShakeOffset(dt: number): Vector3
	if shakeAmount < 0.005 then
		shakeAmount = 0
		return Vector3.zero
	end
	local t = os.clock() * 28
	local offset = Vector3.new(
		math.noise(t, shakeSeed, 0),
		math.noise(shakeSeed, t, 0),
		math.noise(0, shakeSeed, t) * 0.5
	) * shakeAmount * 2
	shakeAmount *= math.exp(-dt * 9)
	return offset
end

function Feedback.hurtFlash(strength: number)
	local effect = flash
	if effect == nil or effect.Parent == nil then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "CombateDano"
		created.Parent = Lighting
		flash = created
		effect = created
	end
	local cc = effect :: ColorCorrectionEffect
	local s = math.clamp(strength, 0, 1)
	cc.TintColor = Color3.new(1, 1 - 0.45 * s, 1 - 0.45 * s)
	cc.Saturation = -0.2 * s
	TweenService:Create(cc, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		TintColor = Color3.new(1, 1, 1),
		Saturation = 0,
	}):Play()
end

return Feedback
