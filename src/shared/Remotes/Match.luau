--!strict
-- Remotes da partida. Dono: João.
--
-- Kit (cliente -> servidor): comprar ou devolver um item na fase "Preparando".
--   { kind = "buy" | "sell", item = string }   -- item = chave de Config/Kit.ITEMS
--   O resultado aparece nos atributos: workspace PointsCorvos/PointsLobos e personagem Kit.

local Remotes = require(script.Parent)

local AREA = "Match"

return {
	Kit = Remotes.event(AREA, "Kit"),
}
