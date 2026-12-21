--!strict
-- Remotes do lobby e da fila. Dono: rk.
--
-- Queue (cliente -> servidor): entrar ou sair da fila global.
--   { kind = "join" | "leave" }
--   O estado aparece em atributos do jogador (Player): QueueState e QueueSince (ver CLAUDE.md).

local Remotes = require(script.Parent)

local AREA = "Lobby"

return {
	Queue = Remotes.event(AREA, "Queue"),
}
