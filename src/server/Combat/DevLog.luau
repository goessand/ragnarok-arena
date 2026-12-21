--!strict
-- Só no Studio: manda os erros e avisos do servidor para a tela de quem testa. Dono: João.
-- Assim dá para ver o que quebrou sem abrir a janela Output. Fora do Studio não faz nada.

local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatRemotes = require(ReplicatedStorage.Shared.Remotes.Combat)

local DevLog = {}

function DevLog.start()
	if not RunService:IsStudio() then
		return
	end
	LogService.MessageOut:Connect(function(message, messageType)
		if messageType == Enum.MessageType.MessageError or messageType == Enum.MessageType.MessageWarning then
			CombatRemotes.DevLog:FireAllClients("[servidor] " .. string.sub(message, 1, 300), messageType == Enum.MessageType.MessageError)
		end
	end)
end

return DevLog
