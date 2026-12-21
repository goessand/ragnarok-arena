--!strict
-- Lobby: salão onde os jogadores esperam e entram na fila global. Dono: rk.
-- Só roda em servidor de lobby (ver Matchmaking.serverKind). A fila em si fica no Matchmaking.
--
-- API pública:
--   Lobby.start()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LobbyRemotes = require(ReplicatedStorage.Shared.Remotes.Lobby)
local Matchmaking = require(script.Parent.Matchmaking)
local Hall = require(script.Hall)

local Lobby = {}

local started = false

local function onQueueRequest(player: Player, request: unknown)
	if typeof(request) ~= "table" then
		return
	end
	local kind = (request :: { [string]: unknown }).kind
	if kind == "join" then
		Matchmaking.join(player)
	elseif kind == "leave" then
		Matchmaking.leave(player)
	end
end

function Lobby.start()
	if started or Matchmaking.serverKind() ~= "Lobby" then
		return
	end
	started = true
	Hall.build()
	Players.CharacterAutoLoads = true
	for _, player in Players:GetPlayers() do
		if player.Character == nil then
			task.spawn(function()
				player:LoadCharacterAsync()
			end)
		end
	end
	LobbyRemotes.Queue.OnServerEvent:Connect(onQueueRequest)
end

return Lobby
