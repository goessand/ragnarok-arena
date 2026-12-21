--!strict
-- Mapas da arena. Dono: rk.
-- Cada mapa é um módulo nesta pasta com build(): Arena (contrato no CLAUDE.md).
--
-- API pública:
--   Worlds.NAMES: { string }              -- mapas prontos, na ordem de rotação
--   Worlds.build(name: string?): Arena    -- monta o mapa (o primeiro da lista se faltar o nome)
--                                         -- e apaga o mapa montado antes, se for outro

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

export type Arena = {
	model: Model,
	spawns: { [Types.TeamName]: { CFrame } },
}

type MapModule = {
	build: () -> Arena,
}

local MAPS: { [string]: MapModule } = {
	Fiorde = require(script.Fiorde) :: MapModule,
}

local Worlds = {}

Worlds.NAMES = { "Fiorde" }

local current: Model? = nil

function Worlds.build(name: string?): Arena
	local chosen = name or Worlds.NAMES[1]
	local map = MAPS[chosen]
	assert(map ~= nil, "Mapa desconhecido: " .. tostring(chosen))
	local previous = current
	if previous ~= nil and previous.Parent ~= nil and previous.Name ~= chosen then
		previous:Destroy()
	end
	local arena = map.build()
	current = arena.model
	return arena
end

return Worlds
