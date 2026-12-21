--!strict
-- Estado da progressão do jogador local, vindo dos remotes do Progression do João. Dono: rk.
-- Guarda o último Inventory e avisa quem pediu quando ele muda ou quando chega um Result.
--
-- API pública:
--   Progress.start()
--   Progress.inventory(): Inventory?           -- nil até o servidor mandar o primeiro
--   Progress.onInventory(callback)             -- a cada Inventory novo
--   Progress.onResult(callback)                -- a cada Result (chest, earned, upgrade, error)
--   Progress.request(request)                  -- manda um pedido (open, upgrade, equip, refresh)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProgressionRemotes = require(ReplicatedStorage.Shared.Remotes.Progression)

export type Inventory = {
	silver: number,
	fragments: { [string]: number },
	itemLevels: { [string]: number },
	chests: { [string]: number },
	relics: { [string]: boolean },
	equipped: { [string]: string },
	cosmetics: { [string]: boolean },
}

export type Result = { [string]: any } -- formato no topo de src/shared/Remotes/Progression.luau

local Progress = {}

local current: Inventory? = nil
local inventoryCallbacks: { (Inventory) -> () } = {}
local resultCallbacks: { (Result) -> () } = {}
local started = false

local function numberMap(value: any): { [string]: number }
	local map: { [string]: number } = {}
	if typeof(value) == "table" then
		for key, amount in value do
			if typeof(key) == "string" and typeof(amount) == "number" then
				map[key] = amount
			end
		end
	end
	return map
end

local function boolMap(value: any): { [string]: boolean }
	local map: { [string]: boolean } = {}
	if typeof(value) == "table" then
		for key, flag in value do
			if typeof(key) == "string" and flag == true then
				map[key] = true
			end
		end
	end
	return map
end

local function stringMap(value: any): { [string]: string }
	local map: { [string]: string } = {}
	if typeof(value) == "table" then
		for key, text in value do
			if typeof(key) == "string" and typeof(text) == "string" then
				map[key] = text
			end
		end
	end
	return map
end

local function parse(raw: any): Inventory?
	if typeof(raw) ~= "table" then
		return nil
	end
	return {
		silver = if typeof(raw.silver) == "number" then raw.silver else 0,
		fragments = numberMap(raw.fragments),
		itemLevels = numberMap(raw.itemLevels),
		chests = numberMap(raw.chests),
		relics = boolMap(raw.relics),
		equipped = stringMap(raw.equipped),
		cosmetics = boolMap(raw.cosmetics),
	}
end

function Progress.inventory(): Inventory?
	return current
end

function Progress.onInventory(callback: (Inventory) -> ())
	table.insert(inventoryCallbacks, callback)
	local inventory = current
	if inventory ~= nil then
		task.spawn(callback, inventory)
	end
end

function Progress.onResult(callback: (Result) -> ())
	table.insert(resultCallbacks, callback)
end

function Progress.request(request: { [string]: any })
	ProgressionRemotes.Request:FireServer(request)
end

function Progress.start()
	if started then
		return
	end
	started = true
	ProgressionRemotes.Inventory.OnClientEvent:Connect(function(raw: any)
		local inventory = parse(raw)
		if inventory == nil then
			return
		end
		current = inventory
		for _, callback in inventoryCallbacks do
			task.spawn(callback, inventory)
		end
	end)
	ProgressionRemotes.Result.OnClientEvent:Connect(function(raw: any)
		if typeof(raw) ~= "table" or typeof(raw.kind) ~= "string" then
			return
		end
		for _, callback in resultCallbacks do
			task.spawn(callback, raw)
		end
	end)
	Progress.request({ kind = "refresh" })
end

return Progress
