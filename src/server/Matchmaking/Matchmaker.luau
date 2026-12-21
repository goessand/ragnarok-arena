--!strict
-- Monta partidas a partir das entradas da fila. Só cálculo: não lê nem grava nada. Dono: rk.
--
-- API pública:
--   Matchmaker.window(waited: number): number       -- faixa de rank aceita depois de esperar `waited` s
--   Matchmaker.build(entries, now): { Group }        -- partidas prontas, cada jogador em no máximo uma
--   Matchmaker.split(entries): (Corvos, Lobos)       -- divide em dois times de rank parecido

local MatchmakingConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Matchmaking)

export type Entry = {
	userId: number,
	rating: number,
	joinedAt: number, -- os.time() em que entrou na fila
	jobId: string, -- servidor de lobby onde o jogador está
}

export type Group = {
	players: { Entry },
	withBots: boolean,
	corvos: { Entry },
	lobos: { Entry },
}

local Matchmaker = {}

function Matchmaker.window(waited: number): number
	local steps = math.floor(math.max(waited, 0) / MatchmakingConfig.RATING_WINDOW_STEP)
	return math.min(
		MatchmakingConfig.RATING_WINDOW_START + steps * MatchmakingConfig.RATING_WINDOW_GROWTH,
		MatchmakingConfig.RATING_WINDOW_MAX
	)
end

-- Mais forte primeiro, cada um vai para o time com menos rank somado que ainda tem vaga.
function Matchmaker.split(entries: { Entry }): ({ Entry }, { Entry })
	local sorted = table.clone(entries)
	table.sort(sorted, function(a: Entry, b: Entry): boolean
		return a.rating > b.rating
	end)
	local size = MatchmakingConfig.PLAYERS_PER_TEAM
	local corvos: { Entry }, lobos: { Entry } = {}, {}
	local sumCorvos, sumLobos = 0, 0
	for _, entry in sorted do
		local toCorvos = #lobos >= size or (#corvos < size and sumCorvos <= sumLobos)
		if toCorvos then
			table.insert(corvos, entry)
			sumCorvos += entry.rating
		else
			table.insert(lobos, entry)
			sumLobos += entry.rating
		end
	end
	return corvos, lobos
end

function Matchmaker.build(entries: { Entry }, now: number): { Group }
	local full = MatchmakingConfig.PLAYERS_PER_TEAM * 2
	local waiting = table.clone(entries)
	-- Quem espera há mais tempo escolhe primeiro
	table.sort(waiting, function(a: Entry, b: Entry): boolean
		if a.joinedAt == b.joinedAt then
			return a.userId < b.userId
		end
		return a.joinedAt < b.joinedAt
	end)

	local used: { [number]: boolean } = {}
	local groups: { Group } = {}

	for _, anchor in waiting do
		if used[anchor.userId] then
			continue
		end
		local waited = now - anchor.joinedAt
		local window = Matchmaker.window(waited)

		local candidates: { Entry } = {}
		for _, other in waiting do
			if not used[other.userId] and math.abs(other.rating - anchor.rating) <= window then
				table.insert(candidates, other)
			end
		end
		-- O próprio âncora fica em primeiro (diferença 0), depois os de rank mais perto
		table.sort(candidates, function(a: Entry, b: Entry): boolean
			local da, db = math.abs(a.rating - anchor.rating), math.abs(b.rating - anchor.rating)
			if da == db then
				return a.joinedAt < b.joinedAt
			end
			return da < db
		end)

		local picked: { Entry }? = nil
		local withBots = false
		if #candidates >= full then
			picked = table.move(candidates, 1, full, 1, {})
		elseif waited >= MatchmakingConfig.BOT_FILL_AFTER and #candidates >= MatchmakingConfig.MIN_HUMANS_WITH_BOTS then
			picked = candidates
			withBots = true
		end

		if picked ~= nil then
			for _, entry in picked do
				used[entry.userId] = true
			end
			local corvos, lobos = Matchmaker.split(picked)
			table.insert(groups, { players = picked, withBots = withBots, corvos = corvos, lobos = lobos })
		end
	end

	return groups
end

return Matchmaker
