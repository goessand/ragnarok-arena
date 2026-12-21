--!strict
-- HUD da luta, tela de compra de kit, tela do lobby, inventário e recompensas. Dono: rk.
-- Só lê o estado que o servidor publica (atributos do CLAUDE.md) e o atributo local Charge;
-- não muda nada no jogo.
--
-- API pública:
--   UI.start()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatRemotes = require(ReplicatedStorage.Shared.Remotes.Combat)

local Alerts = require(script.Alerts)
local ControlsHelp = require(script.ControlsHelp)
local Allies = require(script.Allies)
local Banner = require(script.Banner)
local Crosshair = require(script.Crosshair)
local InventoryScreen = require(script.InventoryScreen)
local LobbyScreen = require(script.LobbyScreen)
local KitScreen = require(script.KitScreen)
local KillFeed = require(script.KillFeed)
local Progress = require(script.Progress)
local RewardScreen = require(script.RewardScreen)
local Scoreboard = require(script.Scoreboard)
local State = require(script.State)
local Theme = require(script.Theme)
local TouchControls = require(script.TouchControls)
local Vitals = require(script.Vitals)
local Weapons = require(script.Weapons)

local player = Players.LocalPlayer

local UI = {}

local started = false

local function createGui(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "HudRagnarok"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- Mantém o tamanho da interface proporcional à altura da tela.
local function keepScaled(gui: ScreenGui)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function refresh()
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local height = camera.ViewportSize.Y
		scale.Scale = math.clamp(height / Theme.BASE_HEIGHT, Theme.MIN_SCALE, Theme.MAX_SCALE)
	end
	refresh()
	local camera = workspace.CurrentCamera
	if camera ~= nil then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
	end
end

function UI.start()
	if started then
		return
	end
	started = true

	-- Progressão (Inventory/Result do João): o inventário e a janela do baú ficam em ScreenGuis próprios
	Progress.start()
	InventoryScreen.start()
	RewardScreen.start()

	local first = State.read()
	local gui = createGui()
	keepScaled(gui)

	local alerts = Alerts.new(gui)
	local allies = Allies.new(gui)
	local banner = Banner.new(gui)
	local crosshair = Crosshair.new(gui)
	local lobbyScreen = LobbyScreen.new(gui)
	local kitScreen = KitScreen.new(gui)
	local killFeed = KillFeed.new(gui)
	local scoreboard = Scoreboard.new(gui, first.roundsToWin, first.teamSize)
	local vitals = Vitals.new(gui)
	local weapons = Weapons.new(gui)
	local touchControls = TouchControls.new(gui)
	local controlsHelp = ControlsHelp.new(gui)

	-- Combat_Hit: (victim, damage, position, kind, attacker?)
	CombatRemotes.Hit.OnClientEvent:Connect(function(victim: unknown, _damage: unknown, _position: unknown, kind: unknown, attacker: unknown)
		if typeof(victim) ~= "Instance" or not victim:IsA("Model") then
			return
		end
		local attackerModel: Model? = if typeof(attacker) == "Instance" and attacker:IsA("Model") then attacker else nil
		local mine = player.Character
		if mine ~= nil and victim == mine then
			alerts.flashDamage(kind == "block")
		elseif mine ~= nil and attackerModel == mine then
			crosshair.hitMarker(if typeof(kind) == "string" then kind else "hit")
		end
		killFeed.noteHit(victim, attackerModel)
	end)

	local sinceScan = math.huge
	RunService.RenderStepped:Connect(function(dt: number)
		local snapshot = State.read()

		sinceScan += dt
		if sinceScan >= Theme.SCAN_INTERVAL then
			sinceScan = 0
			local fighters = State.scanFighters()
			allies.setFighters(fighters, snapshot.team)
			scoreboard.setFighters(fighters)
			kitScreen.setFighters(fighters)
			killFeed.setFighters(fighters, snapshot.team)
		end

		vitals.update(snapshot, dt)
		crosshair.update(snapshot)
		weapons.update(snapshot)
		scoreboard.update(snapshot)
		banner.update(snapshot)
		alerts.update(snapshot, dt)
		lobbyScreen.update(snapshot)
		kitScreen.update(snapshot)
		touchControls.update(snapshot)
		controlsHelp.update(snapshot)
	end)
end

return UI
