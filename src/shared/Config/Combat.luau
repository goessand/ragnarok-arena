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

	-- Corrida (Shift segurado): gasta a mesma estamina do escudo.
	Sprint = {
		multiplier = 1.45, -- velocidade de andar vezes isto
		staminaPerSecond = 16,
		minStaminaToStart = 15, -- com a estamina zerada, só volta a correr depois de recuperar isto
	},

	-- Deslize (C), como no Tribes: impulso para a frente, corpo abaixado.
	Slide = {
		speed = 46, -- velocidade no começo do deslize
		endSpeed = 18, -- velocidade no fim (perde força aos poucos)
		duration = 0.55,
		cooldown = 1.6,
		staminaCost = 12,
	},

	-- Ajuda de mira no toque (celular/tablet sem mouse): puxa a mira para o inimigo visível mais perto
	-- do centro da tela dentro deste cone.
	AimAssist = {
		touchConeDegrees = 9,
		maxDistance = 140,
	},

	-- Sensação de impacto (só visual, no cliente).
	Feel = {
		hurtShake = 0.5, -- tremida da câmera de quem apanha (studs) num golpe de 30 de dano
		attackShake = 0.12, -- tremida de quem acerta
		hurtPush = 14, -- empurrão em quem apanha corpo a corpo (studs/s)
		hitStop = 0.07, -- pausa curta na animação de quem acerta, em segundos
	},

	-- Sons (asset ids públicos da Loja do Criador; "" = sem som). Volume e tom em Sounds.mix.
	Sounds = {
		Swing = "rbxassetid://12222216", -- swordslash.wav (Roblox)
		Throw = "rbxassetid://9126229255", -- Whoosh By Fast Airy Swooshing Whipping Thuds
		BowShoot = "rbxassetid://9113166206", -- Arrow Out Whooshing Pass By 1
		Hit = "rbxassetid://9113502506", -- Body Hits 8
		Backstab = "rbxassetid://9116197520", -- Knife Stab 1
		Block = "rbxassetid://9119072660", -- Shield Clang As Hit Metal Sword Hubcap 1
		Kill = "rbxassetid://9113542363", -- Bone Cracks 10
		Equip = "rbxassetid://12222225", -- unsheath.wav (Roblox)
		Dodge = "rbxassetid://12222200", -- swoosh.wav (Roblox)
		Slide = "rbxassetid://9119317209", -- Snow Scrape Multiple Short Slides Crispy 7
		Stick = "rbxassetid://9113162983", -- Arrow In And Hit 4
		Mead = "rbxassetid://9114172109", -- Drinking Cu Gulping 6
		Downed = "rbxassetid://9113475819", -- Body Fall Master 28
		mix = {
			Swing = { volume = 0.6, pitch = 0.9 },
			Throw = { volume = 0.7, pitch = 1 },
			BowShoot = { volume = 0.7, pitch = 1.1 },
			Hit = { volume = 0.9, pitch = 1 },
			Backstab = { volume = 1, pitch = 0.9 },
			Block = { volume = 0.7, pitch = 1 },
			Kill = { volume = 1, pitch = 1 },
			Equip = { volume = 0.4, pitch = 1.1 },
			Dodge = { volume = 0.5, pitch = 1 },
			Slide = { volume = 0.6, pitch = 1 },
			Stick = { volume = 0.5, pitch = 1 },
			Mead = { volume = 0.6, pitch = 1 },
			Downed = { volume = 0.8, pitch = 1 },
		},
	},

	WALK_SPEED = 16,
	JUMP_HEIGHT = 7.2,
}

return CombatConfig
