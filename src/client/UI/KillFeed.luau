--!strict
-- Lista de quem derrubou quem, no canto de cima à direita. Dono: rk.
-- Guarda o último atacante de cada vítima (remote Combat_Hit, 5º argumento) e anuncia quando a
-- vítima cai (vida 0 ou atributo Downed).

local TweenService = game:GetService("TweenService")

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local KillFeed = {}

local WIDTH = 320
local LINE_HEIGHT = 24
local MAX_LINES = 5
local SHOW_TIME = 6
local ATTACKER_MEMORY = 10 -- segundos que um acerto ainda conta como "quem derrubou"

export type KillFeed = {
	noteHit: (victim: Model, attacker: Model?) -> (),
	setFighters: (fighters: { State.Fighter }, myTeam: string?) -> (),
}

type LastHit = { attacker: Model, at: number }

function KillFeed.new(parent: Instance): KillFeed
	local root = Build.group(
		parent,
		"Abates",
		UDim2.fromOffset(WIDTH, LINE_HEIGHT * MAX_LINES),
		UDim2.new(1, -Theme.EDGE_PADDING, 0, Theme.EDGE_PADDING),
		Vector2.new(1, 0)
	)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root

	local lastHit: { [Model]: LastHit } = {}
	local wasAlive: { [Model]: boolean } = {}
	local names: { [Model]: string } = {}
	local teams: { [Model]: string } = {}
	local order = 0

	local function colorOf(model: Model): Color3
		return Theme.TEAM_COLORS[teams[model] or ""] or Theme.TEXT
	end

	local function push(victim: Model, attacker: Model?)
		order += 1
		local line = Build.frame(root, "Linha" .. order, UDim2.fromOffset(WIDTH, LINE_HEIGHT - 4), UDim2.fromOffset(0, 0))
		line.LayoutOrder = -order -- mais novo em cima
		line.AutomaticSize = Enum.AutomaticSize.X
		line.Size = UDim2.fromOffset(0, LINE_HEIGHT - 4)
		Build.corner(line, 4)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 8)
		padding.PaddingRight = UDim.new(0, 8)
		padding.Parent = line

		local function hex(color: Color3): string
			return color:ToHex()
		end
		local victimText = string.format('<font color="#%s">%s</font>', hex(colorOf(victim)), names[victim] or victim.Name)
		local text = if attacker ~= nil
			then string.format('<font color="#%s">%s</font>  derrubou  %s', hex(colorOf(attacker)), names[attacker] or attacker.Name, victimText)
			else string.format("%s  caiu", victimText)
		local label = Build.label(line, "Texto", text, UDim2.fromOffset(0, LINE_HEIGHT - 4), UDim2.fromOffset(0, 0), 14)
		label.RichText = true
		label.AutomaticSize = Enum.AutomaticSize.X

		task.delay(SHOW_TIME, function()
			local fade = TweenInfo.new(0.4)
			TweenService:Create(line, fade, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(label, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.delay(0.4, function()
				line:Destroy()
			end)
		end)

		local lines: { Instance } = {}
		for _, child in root:GetChildren() do
			if child:IsA("Frame") then
				table.insert(lines, child)
			end
		end
		if #lines > MAX_LINES then
			table.sort(lines, function(a: Instance, b: Instance): boolean
				return (a :: Frame).LayoutOrder > (b :: Frame).LayoutOrder
			end)
			for i = MAX_LINES + 1, #lines do
				lines[i]:Destroy()
			end
		end
	end

	return {
		noteHit = function(victim: Model, attacker: Model?)
			if attacker ~= nil and attacker ~= victim then
				lastHit[victim] = { attacker = attacker, at = os.clock() }
			end
		end,

		setFighters = function(fighters: { State.Fighter }, _myTeam: string?)
			local seen: { [Model]: boolean } = {}
			for _, fighter in fighters do
				local model = fighter.model
				seen[model] = true
				names[model] = fighter.name
				teams[model] = fighter.team
				if wasAlive[model] == true and not fighter.alive then
					local hit = lastHit[model]
					local attacker = if hit ~= nil and os.clock() - hit.at <= ATTACKER_MEMORY then hit.attacker else nil
					push(model, attacker)
					lastHit[model] = nil
				end
				wasAlive[model] = fighter.alive
			end
			-- Esquece quem saiu do mapa (personagens trocam a cada rodada)
			for model in wasAlive do
				if not seen[model] then
					wasAlive[model] = nil
					lastHit[model] = nil
					names[model] = nil
					teams[model] = nil
				end
			end
		end,
	}
end

return KillFeed
