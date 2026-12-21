--!strict
-- Remotes do combate. Dono: João.
--
-- Action (cliente -> servidor): pedido de ação do jogador. Argumento: uma tabela.
--   { kind = "attack", weapon = "Axe" | "Bow" | "Spear", target = Vector3, charge = number (0 a 1) }
--   { kind = "block", active = boolean }
--   { kind = "dodge" }
--   { kind = "equip", weapon = "Axe" | "Bow" | "Spear" }
--   { kind = "item", item = "Mead" | "Horn" | "Rune" }   -- usa um item de consumo do kit
--   { kind = "sprint", active = boolean }                -- Shift segurado
--   { kind = "slide" }                                    -- deslize (C)
--
-- Windup (servidor -> todos): aviso de ataque, para animação e efeito.
--   (character: Model, weapon: string, duration: number, isThrow: boolean)
--   duration 0 = sai na hora (arco).
--
-- Hit (servidor -> todos): um acerto aconteceu.
--   (victim: Model, damage: number, position: Vector3, kind: "hit" | "block" | "backstab", attacker: Model?)
--   attacker é nil para dano sem atacante (a nevasca não usa este remote hoje).
--
-- Dodge (servidor -> dono): esquiva aprovada, o cliente aplica o movimento.
--   ()
--
-- Slide (servidor -> dono): deslize aprovado, o cliente aplica o movimento.
--   ()
--
-- Effect (servidor -> todos): efeito de som/visual de uma ação que não é golpe.
--   (character: Model, effect: "Equip" | "Dodge" | "Slide" | "Mead" | "Downed")
--
-- DevLog (servidor -> todos, só no Studio): erros e avisos do servidor para a tela de teste.
--   (message: string, isError: boolean)

local Remotes = require(script.Parent)

local AREA = "Combat"

return {
	Action = Remotes.event(AREA, "Action"),
	Windup = Remotes.event(AREA, "Windup"),
	Hit = Remotes.event(AREA, "Hit"),
	Dodge = Remotes.event(AREA, "Dodge"),
	Slide = Remotes.event(AREA, "Slide"),
	Effect = Remotes.event(AREA, "Effect"),
	DevLog = Remotes.event(AREA, "DevLog"),
}
