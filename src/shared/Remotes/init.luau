--!strict
-- Ponto único para criar e achar RemoteEvents.
-- Cada área declara os seus remotes em src/shared/Remotes/<Área>.luau usando Remotes.event.
-- Arquivo comum: mudanças só por PR revisado pelo outro desenvolvedor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "RemoteEvents"

local Remotes = {}

local function getFolder(): Instance
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if folder == nil then
			local created = Instance.new("Folder")
			created.Name = FOLDER_NAME
			created.Parent = ReplicatedStorage
			folder = created
		end
		return folder :: Instance
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

-- Devolve o RemoteEvent "<area>_<name>". No servidor cria se não existir; no cliente espera aparecer.
function Remotes.event(area: string, name: string): RemoteEvent
	local fullName = area .. "_" .. name
	local folder = getFolder()
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(fullName)
		if existing ~= nil and existing:IsA("RemoteEvent") then
			return existing
		end
		local remote = Instance.new("RemoteEvent")
		remote.Name = fullName
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(fullName) :: RemoteEvent
end

return Remotes
