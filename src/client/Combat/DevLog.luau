--!strict
-- Só no Studio: mostra no canto da tela os últimos erros e avisos do cliente e do servidor. Dono: João.

local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatRemotes = require(ReplicatedStorage.Shared.Remotes.Combat)

local DevLog = {}

local MAX_LINES = 10

function DevLog.start()
	if not RunService:IsStudio() then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DevLog"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 0.4
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.Position = UDim2.fromOffset(8, 60)
	label.Size = UDim2.new(0.55, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextWrapped = true
	label.RichText = false
	label.Font = Enum.Font.Code
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(255, 120, 110)
	label.Text = ""
	label.Visible = false
	label.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local lines: { string } = {}
	local function push(text: string, isError: boolean)
		table.insert(lines, (if isError then "ERRO " else "aviso ") .. text)
		while #lines > MAX_LINES do
			table.remove(lines, 1)
		end
		label.Text = table.concat(lines, "\n")
		label.Visible = true
	end

	LogService.MessageOut:Connect(function(message, messageType)
		if messageType == Enum.MessageType.MessageError or messageType == Enum.MessageType.MessageWarning then
			push("[cliente] " .. string.sub(message, 1, 300), messageType == Enum.MessageType.MessageError)
		end
	end)
	CombatRemotes.DevLog.OnClientEvent:Connect(function(text: unknown, isError: unknown)
		if typeof(text) == "string" then
			push(text, isError == true)
		end
	end)
end

return DevLog
