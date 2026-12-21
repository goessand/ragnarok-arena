--!strict
-- Números do combate. Dono: João. Ajuste aqui depois de testar, nunca no código.

local CombatConfig = {
	MAX_HEALTH = 100,
	BACKSTAB_MULTIPLIER = 1.5, -- dano extra ao acertar pelas costas
	BACKSTAB_DOT = -0.3, -- quão "atrás" o atacante precisa estar (produto escalar)
	CHARGE_THROW_THRESHOLD = 0.3, -- carga mínima (0 a 1) para virar arremesso em vez de golpe
	MAX_CHARGE_TIME = 1.0, -- segundos segurando o clique para carga máxima
	MIN_ACTION_INTERVAL = 0.05, -- limite de pedidos por segundo vindos do cliente
	MAX_AIM_DISTANCE = 600, -- ponto de mira mais longe aceito

	Weapons = {
		Axe = {
			meleeDamage = 30,
			meleeRange = 7,
			meleeWindup = 0.3,
			meleeCooldown = 0.7,
			throwDamage = 45,
			throwWindup = 0.25,
			throwSpeed = 75,
			throwGravityScale = 0.35,
			pickupRadius = 4,
			autoReturnTime = 10, -- segurança: volta sozinho se ninguém buscar
		},
		Bow = {
			minDamage = 35,
			maxDamage = 55,
			minSpeed = 80,
			maxSpeed = 150,
			gravityScale = 0.45, -- queda de flecha estilo Tribes
			cooldown = 0.8,
		},
		Spear = {
			meleeDamage = 25,
			meleeRange = 10,
			meleeWindup = 0.25,
			meleeCooldown = 0.6,
			throwDamage = 40,
			throwWindup = 0.25,
			throwSpeed = 95,
			throwGravityScale = 0.3,
			throwCooldown = 2.5,
		},
	},

	Shield = {
		frontDot = 0.3, -- ataque vindo da frente além deste valor é bloqueado
		staminaPerDamage = 0.6, -- estamina gasta por ponto de dano bloqueado
		guardBreakTime = 1.5, -- escudo fica abaixado quando a estamina zera
		walkSpeedMultiplier = 0.6,
	},

	Stamina = {
		max = 100,
		regenPerSecond = 18,
		regenDelay = 0.8, -- espera depois de bloquear antes de regenerar
	},

	Dodge = {
		speed = 55, -- velocidade do rolamento (cerca de 4 studs em 0,15 s, mais o deslize)
		duration = 0.18,
		invulnerableTime = 0.3,
		cooldown = 3,
	},

	Projectile = {
		lifetime = 6,
		arrowStickTime = 4,
		radius = 0.6, -- raio da bolinha usada para detectar acerto
	},

	WALK_SPEED = 16,
	JUMP_HEIGHT = 7.2,
}

return CombatConfig
