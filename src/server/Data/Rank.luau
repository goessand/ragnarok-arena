--!strict
-- Cálculo de rank (Elo por média do time). Dono: João. Sem estado: só contas.

local DataConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Data)

local Rank = {}

-- Chance esperada do time A ganhar do time B.
function Rank.expected(ratingA: number, ratingB: number): number
	return 1 / (1 + 10 ^ ((ratingB - ratingA) / 400))
end

local function average(list: { number }): number
	if #list == 0 then
		return DataConfig.START_RANK
	end
	local sum = 0
	for _, value in list do
		sum += value
	end
	return sum / #list
end

-- Devolve quanto o rank de cada lado muda. winners/losers = ranks dos humanos de cada time.
-- Times só de bots contam como START_RANK.
function Rank.delta(winners: { number }, losers: { number }): (number, number)
	local winAverage, loseAverage = average(winners), average(losers)
	local change = DataConfig.ELO_K * (1 - Rank.expected(winAverage, loseAverage))
	local rounded = math.max(1, math.floor(change + 0.5))
	return rounded, -rounded
end

return Rank
