--!strict
-- Dados do jogador salvos no DataStore. Dono: João.
-- Único módulo que lê e grava o DataStore (UpdateAsync + pcall, com trava de sessão).
--
-- API pública:
--   Data.start()
--   Data.waitFor(player, timeout: number?): boolean    -- true quando o perfil carregou
--   Data.get(player): Profile?                         -- só leitura; para mudar use Data.update
--   Data.update(player, change: (Profile) -> ())       -- muda o perfil e marca para salvar
--   Data.getRank(player): number
--   Data.isNovice(player): boolean
--   Data.recordMatch(player, won: boolean, rankDelta: number)
--
-- Publica no Player: Rating (o rank, lido pela fila do rk), MatchesPlayed, Wins, DataLoaded.
-- Sem acesso ao DataStore (Studio sem "Enable Studio Access to API Services"), usa um perfil
-- novo em memória e não salva nada.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.Data)

export type Profile = {
	version: number,
	rank: number,
	matches: number,
	wins: number,
	losses: number,
	silver: number, -- moeda do jogo (etapa 4, mexida só pelo Progression)
	fragments: { [string]: number }, -- etapa 4
	itemLevels: { [string]: number }, -- etapa 4
}

type Session = {
	profile: Profile,
	dirty: boolean,
	offline: boolean, -- true = DataStore indisponível, não salva
	loaded: BindableEvent,
	isLoaded: boolean,
}

type Stored = {
	profile: Profile?,
	lock: { jobId: string, time: number }?,
}

local Data = {}

local sessions: { [Player]: Session } = {}
local store: DataStore? = nil

local function newProfile(): Profile
	return {
		version = 1,
		rank = DataConfig.START_RANK,
		matches = 0,
		wins = 0,
		losses = 0,
		silver = 0,
		fragments = {},
		itemLevels = {},
	}
end

-- Completa campos que faltam (perfis antigos) sem perder o que já existe.
local function reconcile(saved: { [string]: any }): Profile
	local profile = newProfile() :: any
	for key, value in saved do
		if profile[key] ~= nil and typeof(profile[key]) == typeof(value) then
			profile[key] = value
		end
	end
	return profile :: Profile
end

local function keyFor(player: Player): string
	return DataConfig.KEY_PREFIX .. player.UserId
end

local function publish(player: Player, session: Session)
	local profile = session.profile
	player:SetAttribute("Rating", profile.rank)
	player:SetAttribute("MatchesPlayed", profile.matches)
	player:SetAttribute("Wins", profile.wins)
	player:SetAttribute("DataLoaded", session.isLoaded)
end

-- Lê o perfil e põe a trava desta sessão. Devolve nil se outro servidor ainda está com ele.
local function tryLoad(player: Player): (boolean, Profile?)
	local dataStore = store
	if dataStore == nil then
		return false, nil
	end
	local result: Profile? = nil
	local locked = false
	local ok, err = pcall(function()
		dataStore:UpdateAsync(keyFor(player), function(old: Stored?): Stored?
			local stored: Stored = old or {}
			local lock = stored.lock
			if lock ~= nil and lock.jobId ~= game.JobId and os.time() - lock.time < DataConfig.SESSION_LOCK_TIMEOUT then
				locked = true
				return nil -- não muda nada
			end
			result = if stored.profile ~= nil then reconcile(stored.profile :: any) else newProfile()
			return { profile = result, lock = { jobId = game.JobId, time = os.time() } }
		end)
	end)
	if not ok then
		warn("[Data] erro ao carregar", player.UserId, err)
		return false, nil
	end
	if locked then
		return true, nil
	end
	return true, result
end

local function save(player: Player, release: boolean)
	local session = sessions[player]
	local dataStore = store
	if session == nil or session.offline or dataStore == nil or not session.isLoaded then
		return
	end
	if not session.dirty and not release then
		return
	end
	local profile = session.profile
	local ok, err = pcall(function()
		dataStore:UpdateAsync(keyFor(player), function(old: Stored?): Stored?
			local stored: Stored = old or {}
			local lock = stored.lock
			if lock ~= nil and lock.jobId ~= game.JobId then
				return nil -- outro servidor assumiu: não sobrescreve
			end
			return {
				profile = profile,
				lock = if release then nil else { jobId = game.JobId, time = os.time() },
			}
		end)
	end)
	if ok then
		session.dirty = false
	else
		warn("[Data] erro ao salvar", player.UserId, err)
	end
end

local function onPlayerAdded(player: Player)
	local loaded = Instance.new("BindableEvent")
	local session: Session = {
		profile = newProfile(),
		dirty = false,
		offline = store == nil,
		loaded = loaded,
		isLoaded = false,
	}
	sessions[player] = session

	if not session.offline then
		local profile: Profile? = nil
		for attempt = 1, DataConfig.LOAD_RETRIES do
			local reached, value = tryLoad(player)
			if value ~= nil then
				profile = value
				break
			end
			if not reached and attempt == DataConfig.LOAD_RETRIES then
				break
			end
			task.wait(DataConfig.RETRY_DELAY * attempt)
		end
		if profile == nil then
			-- Não deu para carregar com segurança: joga sem salvar para não apagar o perfil.
			warn("[Data] perfil indisponível, jogando sem salvar:", player.UserId)
			session.offline = true
		else
			session.profile = profile
		end
	end

	if sessions[player] ~= session then
		return -- saiu enquanto carregava
	end
	session.isLoaded = true
	publish(player, session)
	loaded:Fire()
end

local function onPlayerRemoving(player: Player)
	save(player, true)
	local session = sessions[player]
	if session ~= nil then
		session.loaded:Destroy()
	end
	sessions[player] = nil
end

function Data.waitFor(player: Player, timeout: number?): boolean
	local session = sessions[player]
	if session == nil then
		return false
	end
	if session.isLoaded then
		return true
	end
	local limit = timeout or 30
	local done = false
	local connection = session.loaded.Event:Connect(function()
		done = true
	end)
	local startedAt = os.clock()
	while not done and os.clock() - startedAt < limit and sessions[player] == session do
		task.wait(0.1)
	end
	connection:Disconnect()
	return session.isLoaded
end

function Data.get(player: Player): Profile?
	local session = sessions[player]
	return if session ~= nil and session.isLoaded then session.profile else nil
end

function Data.update(player: Player, change: (Profile) -> ())
	local session = sessions[player]
	if session == nil or not session.isLoaded then
		return
	end
	change(session.profile)
	session.dirty = true
	publish(player, session)
end

function Data.getRank(player: Player): number
	local profile = Data.get(player)
	return if profile ~= nil then profile.rank else DataConfig.START_RANK
end

function Data.isNovice(player: Player): boolean
	local profile = Data.get(player)
	return profile == nil or profile.matches < DataConfig.NOVICE_MATCHES
end

function Data.recordMatch(player: Player, won: boolean, rankDelta: number)
	Data.update(player, function(profile)
		profile.matches += 1
		if won then
			profile.wins += 1
		else
			profile.losses += 1
		end
		profile.rank = math.max(DataConfig.MIN_RANK, profile.rank + rankDelta)
	end)
end

function Data.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DataConfig.STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[Data] DataStore indisponível (no Studio, ative o acesso a API Services). Jogando sem salvar.")
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(DataConfig.AUTOSAVE_INTERVAL)
			for player in sessions do
				task.spawn(save, player, false)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local startedAt = os.clock()
		while pending > 0 and os.clock() - startedAt < 25 do
			task.wait(0.1)
		end
	end)
end

return Data
