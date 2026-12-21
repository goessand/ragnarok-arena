--!strict
-- Remotes do combate. Dono: João.
--
-- Action (cliente -> servidor): pedido de ação do jogador. Argumento: uma tabela.
--   { kind = "attack", weapon = "Axe" | "Bow" | "Spear", target = Vector3, charge = number (0 a 1) }
--   { kind = "block", active = boolean }
--   { kind = "dodge" }
--   { kind = "equip", weapon = "Axe" | "Bow" | "Spear" }
--   { kind = "item", item = "Mead" | "Horn" | "Rune" }   -- usa um item de consumo do kit
--
-- Windup (servidor -> todos): aviso de ataque, para animação e efeito.
--   (character: Model, weapon: string, duration: number)
--
-- Hit (servidor -> todos): um acerto aconteceu.
--   (victim: Model, damage: number, position: Vector3, kind: "hit" | "block" | "backstab", attacker: Model?)
--   attacker é nil para dano sem atacante (a nevasca não usa este remote hoje).
--
-- Dodge (servidor -> dono): esquiva aprovada, o cliente aplica o movimento.
--   ()

local Remotes = require(script.Parent)

local AREA = "Combat"

return {
	Action = Remotes.event(AREA, "Action"),
	Windup = Remotes.event(AREA, "Windup"),
	Hit = Remotes.event(AREA, "Hit"),
	Dodge = Remotes.event(AREA, "Dodge"),
}
