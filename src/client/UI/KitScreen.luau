--!strict
-- Tela de compra de kit, aberta na fase "Preparando". Dono: rk.
-- Os pontos são do time (workspace PointsCorvos/PointsLobos). Nomes, preços, descrições e limites
-- vêm de src/shared/Config/Kit.luau; a tela só pede pelo remote Match_Kit e o servidor decide.
-- Também mostra o kit dos aliados, para o time não comprar tudo igual.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local KitConfig = require(Shared.Config.Kit)
local MatchConfig = require(Shared.Config.Match)
local MatchRemotes = require(Shared.Remotes.Match)

local Build = require(script.Parent.Build)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local KitScreen = {}

local WIDTH = 560
local ROW_HEIGHT = 44
local HEADER_HEIGHT = 64
local TEAM_HEIGHT = 96
local BUTTON_SIZE = 30

export type KitScreen = {
	update: (snapshot: State.Snapshot) -> (),
	setFighters: (fighters: { State.Fighter }) -> (),
}

type Row = {
	item: string,
	info: KitConfig.Item,
	frame: Frame,
	owned: TextLabel,
	buy: TextButton,
	sell: TextButton,
}

local function sortedItems(): { string }
	local names: { string } = {}
	for name in KitConfig.ITEMS do
		table.insert(names, name)
	end
	table.sort(names, function(a: string, b: string): boolean
		return KitConfig.ITEMS[a].order < KitConfig.ITEMS[b].order
	end)
	return names
end

local function button(parent: Instance, name: string, text: string, position: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = text
	b.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
	b.Position = position
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.BackgroundColor3 = Theme.PANEL
	b.BackgroundTransparency = 0.1
	b.BorderSizePixel = 0
	b.Font = Theme.FONT_NUMBER
	b.TextSize = 20
	b.TextColor3 = Theme.TEXT
	b.AutoButtonColor = true
	b.Parent = parent
	Build.corner(b, 4)
	Build.stroke(b, Theme.EDGE, 1, 0.4)
	return b
end

local function setEnabled(b: TextButton, enabled: boolean)
	b.Active = enabled
	b.AutoButtonColor = enabled
	b.TextTransparency = if enabled then 0 else 0.7
	b.BackgroundTransparency = if enabled then 0.1 else 0.6
end

function KitScreen.new(parent: Instance): KitScreen
	local items = sortedItems()
	local height = HEADER_HEIGHT + #items * ROW_HEIGHT + TEAM_HEIGHT + 16

	-- Fundo clicável com Modal: solta o mouse da mira enquanto a tela está aberta.
	local panel = Instance.new("TextButton")
	panel.Name = "CompraDeKit"
	panel.Text = ""
	panel.AutoButtonColor = false
	panel.Modal = true
	panel.Size = UDim2.fromOffset(WIDTH, height)
	panel.Position = UDim2.fromScale(0.5, 0.52)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = Theme.PANEL
	panel.BackgroundTransparency = 0.12
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = parent
	Build.corner(panel, 8)
	Build.stroke(panel, Theme.EDGE, 2, 0.2)

	local title = Build.label(panel, "Titulo", "COMPRA DE KIT", UDim2.fromOffset(300, 30), UDim2.fromOffset(16, 10), 26, nil, Theme.FONT_TITLE)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Theme.EDGE
	local hint = Build.label(panel, "Dica", "Machado e esquiva são sempre grátis. Os pontos são do time.", UDim2.fromOffset(380, 16), UDim2.fromOffset(16, 40), 12)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextColor3 = Theme.TEXT_MUTED

	local pointsLabel = Build.label(panel, "Pontos", "", UDim2.fromOffset(170, 30), UDim2.new(1, -16, 0, 8), 24, Vector2.new(1, 0), Theme.FONT_NUMBER)
	pointsLabel.TextXAlignment = Enum.TextXAlignment.Right
	local timerLabel = Build.label(panel, "Tempo", "", UDim2.fromOffset(170, 16), UDim2.new(1, -16, 0, 40), 13, Vector2.new(1, 0))
	timerLabel.TextXAlignment = Enum.TextXAlignment.Right
	timerLabel.TextColor3 = Theme.TEXT_MUTED

	-- Uma linha por item
	local rows: { Row } = {}
	for i, item in items do
		local info = KitConfig.ITEMS[item]
		local frame = Build.frame(panel, item, UDim2.new(1, -24, 0, ROW_HEIGHT - 6), UDim2.fromOffset(12, HEADER_HEIGHT + (i - 1) * ROW_HEIGHT))
		frame.BackgroundTransparency = 0.5
		Build.corner(frame, 5)

		local name = Build.label(frame, "Nome", info.label, UDim2.fromOffset(200, 18), UDim2.fromOffset(10, 3), 16, nil, Theme.FONT_TITLE)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local description = Build.label(frame, "Descricao", info.description, UDim2.fromOffset(330, 14), UDim2.fromOffset(10, 21), 12)
		description.TextXAlignment = Enum.TextXAlignment.Left
		description.TextColor3 = Theme.TEXT_MUTED
		description.TextTruncate = Enum.TextTruncate.AtEnd

		local cost = Build.label(frame, "Preco", string.format("%d pts", info.cost), UDim2.fromOffset(60, 20), UDim2.new(1, -150, 0.5, 0), 15, Vector2.new(1, 0.5), Theme.FONT_NUMBER)
		cost.TextXAlignment = Enum.TextXAlignment.Right
		cost.TextColor3 = Theme.EDGE
		local owned = Build.label(frame, "Tenho", "", UDim2.fromOffset(34, 20), UDim2.new(1, -80, 0.5, 0), 15, Vector2.new(1, 0.5), Theme.FONT_NUMBER)

		local sell = button(frame, "Devolver", "−", UDim2.new(1, -46, 0.5, 0))
		local buy = button(frame, "Comprar", "+", UDim2.new(1, -8, 0.5, 0))
		sell.Activated:Connect(function()
			if sell.Active then
				MatchRemotes.Kit:FireServer({ kind = "sell", item = item })
			end
		end)
		buy.Activated:Connect(function()
			if buy.Active then
				MatchRemotes.Kit:FireServer({ kind = "buy", item = item })
			end
		end)

		table.insert(rows, { item = item, info = info, frame = frame, owned = owned, buy = buy, sell = sell })
	end

	-- Kit do time
	local teamTop = HEADER_HEIGHT + #items * ROW_HEIGHT + 4
	local teamTitle = Build.label(panel, "TituloTime", "KIT DO TIME", UDim2.fromOffset(200, 18), UDim2.fromOffset(16, teamTop), 14, nil, Theme.FONT_TITLE)
	teamTitle.TextXAlignment = Enum.TextXAlignment.Left
	teamTitle.TextColor3 = Theme.EDGE
	local teamList = Build.label(panel, "ListaTime", "", UDim2.new(1, -32, 0, TEAM_HEIGHT - 26), UDim2.fromOffset(16, teamTop + 22), 13)
	teamList.TextXAlignment = Enum.TextXAlignment.Left
	teamList.TextYAlignment = Enum.TextYAlignment.Top
	teamList.TextWrapped = true
	teamList.RichText = true

	local myTeam: string? = nil
	local stateStartedAt = os.clock()
	local lastState = ""

	local function kitText(kit: { [string]: number }): string
		local parts: { string } = {}
		for _, item in items do
			local count = kit[item]
			if count ~= nil and count > 0 then
				local label = KitConfig.ITEMS[item].label
				table.insert(parts, if count > 1 then string.format("%s x%d", label, count) else label)
			end
		end
		return if #parts > 0 then table.concat(parts, ", ") else "nada ainda (leva o kit padrão)"
	end

	return {
		update = function(snapshot: State.Snapshot)
			if snapshot.roundState ~= lastState then
				lastState = snapshot.roundState
				stateStartedAt = os.clock()
			end
			myTeam = snapshot.team
			panel.Visible = snapshot.roundState == "Preparando" and snapshot.hasCharacter
			if not panel.Visible then
				return
			end

			pointsLabel.Text = string.format("%d pontos", snapshot.teamPoints)
			-- PhaseEndsAt do servidor; sem ele, estima pelo tempo da fase na config
			local left = snapshot.phaseLeft or math.max(MatchConfig.PREPARE_TIME - (os.clock() - stateStartedAt), 0)
			timerLabel.Text = string.format("a luta começa em %d s", math.ceil(left))

			for _, row in rows do
				local count = snapshot.kit[row.item] or 0
				row.owned.Text = string.format("%d/%d", count, row.info.maxPerPlayer)
				row.owned.TextColor3 = if count > 0 then Theme.TEXT else Theme.TEXT_MUTED
				row.frame.BackgroundTransparency = if count > 0 then 0.25 else 0.5
				setEnabled(row.buy, count < row.info.maxPerPlayer and snapshot.teamPoints >= row.info.cost)
				setEnabled(row.sell, count > 0)
			end
		end,

		setFighters = function(fighters: { State.Fighter })
			if not panel.Visible or myTeam == nil then
				return
			end
			local lines: { string } = {}
			for _, fighter in fighters do
				if fighter.team == myTeam then
					local who = if fighter.isMe then "Você" else fighter.name
					table.insert(lines, string.format("<b>%s:</b> %s", who, kitText(fighter.kit)))
				end
			end
			teamList.Text = table.concat(lines, "\n")
		end,
	}
end

return KitScreen
