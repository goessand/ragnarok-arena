--!strict
-- Remotes da progressão (baús, níveis, relíquias). Dono: João.
--
-- Request (cliente -> servidor):
--   { kind = "open", chest = string }                  -- abre um baú guardado (Config/Progression.CHESTS)
--   { kind = "upgrade", item = string }                -- sobe o nível de uma arma (Config/Progression.UPGRADES)
--   { kind = "equip", weapon = string, relic = string? } -- equipa a relíquia na arma; relic nil = arma normal
--   { kind = "refresh" }                               -- pede o inventário de novo (ao abrir a tela)
--
-- Inventory (servidor -> dono), sempre que o perfil muda e ao entrar:
--   { silver: number, fragments: { [string]: number }, itemLevels: { [string]: number },
--     chests: { [string]: number }, relics: { [string]: boolean }, equipped: { [string]: string },
--     cosmetics: { [string]: boolean }, cosmeticsEquipped: { [string]: string } }
--
-- Result (servidor -> dono), para a tela mostrar o que aconteceu:
--   { kind = "chest", chest = string, silver = number, fragments = { { item = string, amount = number } },
--     converted = number, unlocked = { string } }      -- converted = Prata vinda de fragmento que sobrou;
--                                                       -- unlocked = relíquias liberadas por este baú
--   { kind = "earned", chests = { string } }           -- baús ganhos no fim da partida
--   { kind = "upgrade", item = string, level = number }
--   { kind = "error", message = string }               -- pedido recusado (sem saldo, sem baú...)

local Remotes = require(script.Parent)

local AREA = "Progression"

return {
	Request = Remotes.event(AREA, "Request"),
	Inventory = Remotes.event(AREA, "Inventory"),
	Result = Remotes.event(AREA, "Result"),
}
