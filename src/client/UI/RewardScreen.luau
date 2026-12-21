--!strict
-- O que saiu do baú, baús ganhos na partida e nível novo de arma. Dono: rk.
-- Lê o remote Result do Progression do João (via Progress):
--   chest   -> janela com Prata, fragmentos, Prata de fragmentos que sobraram e relíquias liberadas
--   earned  -> aviso curto no topo: "Baú ganho: ..."
--   upgrade -> aviso curto: "Machado subiu para o nível 3"
-- Baús abertos em sequência entram numa fila e aparecem um de cada vez.
--
-- API pública:
--   RewardScreen.start()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ProgressionConfig = require(ReplicatedStorage.Shared.Config.Progression)

local Build = require(script.Parent.Build)
local Progress = require(script.Parent.Progress)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer

local RewardScreen = {}

local TOAST_TIME = 4
local WIDTH = 420

local started = false

local function itemLabel(item: string): string
	local upgrade = ProgressionConfig.UPGRADES[item]
	if upgrade ~= nil then
		return upgrade.label
	end
	local relic = ProgressionConfig.RELICS[item]
	if relic ~= nil then
		return relic.label .. " (relíquia)"
	end
	return item
end

local function chestLabel(chestId: any): string
	local chest = if typeof(chestId) == "string" then ProgressionConfig.CHESTS[chestId] else nil
	return if chest ~= nil then chest.label else "Baú"
end

-- Texto da janela do baú a partir do Result { kind = "chest", ... }.
local function chestLines(result: Progress.Result): { string }
	local lines: { string } = {}
	if typeof(result.silver) == "number" and result.silver > 0 then
		table.insert(lines, string.format("+%d de Prata", result.silver))
	end
	-- Junta fragmentos iguais (o mesmo item pode sair em mais de um sorteio)
	local order: { string } = {}
	local totals: { [string]: number } = {}
	if typeof(result.fragments) == "table" then
		for _, entry in result.fragments do
			if typeof(entry) == "table" and typeof(entry.item) == "string" and typeof(entry.amount) == "number" then
				if totals[entry.item] == nil then
					table.insert(order, entry.item)
					totals[entry.item] = 0
				end
				totals[entry.item] += entry.amount
			end
		end
	end
	for _, item in order do
		table.insert(lines, string.format("%s  ×%d fragmentos", itemLabel(item), totals[item]))
	end
	if typeof(result.converted) == "number" and result.converted > 0 then
		table.insert(lines, string.format("+%d de Prata (fragmentos que sobraram)", result.converted))
	end
	if typeof(result.unlocked) == "table" then
		for _, relicId in result.unlocked do
			if typeof(relicId) == "string" then
				table.insert(lines, "Relíquia liberada: " .. itemLabel(relicId):gsub(" %(relíquia%)", ""))
			end
		end
	end
	return lines
end

function RewardScreen.start()
	if started then
		return
	end
	started = true

	local screen = Instance.new("ScreenGui")
	screen.Name = "Recompensas"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 12 -- acima da loja e do inventário
	screen.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Parent = screen
	local camera = workspace.CurrentCamera
	if camera ~= nil then
		local function refresh()
			scale.Scale = math.clamp(camera.ViewportSize.Y / Theme.BASE_HEIGHT, Theme.MIN_SCALE, Theme.MAX_SCALE)
		end
		refresh()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
	end

	-- Janela do baú (Modal: solta o mouse até fechar)
	local window = Instance.new("TextButton")
	window.Name = "Bau"
	window.Text = ""
	window.AutoButtonColor = false
	window.Modal = true
	window.Visible = false
	window.Size = UDim2.fromOffset(WIDTH, 300)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.BackgroundColor3 = Theme.PANEL
	window.BackgroundTransparency = 0.02
	window.BorderSizePixel = 0
	window.Parent = screen
	Build.corner(window, 8)
	Build.stroke(window, Theme.EDGE, 2, 0.1)
	local title = Build.label(window, "Titulo", "", UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 12), 28, nil, Theme.FONT_TITLE)
	title.TextColor3 = Theme.EDGE
	local body = Build.label(window, "Itens", "", UDim2.new(1, -40, 1, -110), UDim2.fromOffset(20, 54), 17)
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextWrapped = true
	body.LineHeight = 1.25
	local ok = Instance.new("TextButton")
	ok.Name = "Ok"
	ok.Text = "OK"
	ok.Size = UDim2.fromOffset(140, 40)
	ok.Position = UDim2.new(0.5, 0, 1, -14)
	ok.AnchorPoint = Vector2.new(0.5, 1)
	ok.BackgroundColor3 = Theme.EDGE
	ok.BorderSizePixel = 0
	ok.Font = Theme.FONT_TITLE
	ok.TextSize = 22
	ok.TextColor3 = Theme.PANEL
	ok.Parent = window
	Build.corner(ok, 6)
	local windowScale = Instance.new("UIScale")
	windowScale.Parent = window

	local queue: { Progress.Result } = {}
	local function showNext()
		local result = table.remove(queue, 1)
		if result == nil then
			window.Visible = false
			return
		end
		title.Text = chestLabel(result.chest)
		local lines = chestLines(result)
		body.Text = if #lines > 0 then table.concat(lines, "\n") else "Vazio."
		window.Size = UDim2.fromOffset(WIDTH, math.max(220, 130 + #lines * 24))
		window.Visible = true
		windowScale.Scale = 0.85
		TweenService:Create(windowScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	ok.Activated:Connect(showNext)

	-- Aviso curto no topo (não prende o mouse; aparece também na partida)
	local toast = Build.frame(screen, "Aviso", UDim2.fromOffset(460, 40), UDim2.new(0.5, 0, 0, 96), Vector2.new(0.5, 0))
	toast.Visible = false
	Build.corner(toast, 6)
	Build.stroke(toast, Theme.EDGE, 1, 0.3)
	local toastText = Build.label(toast, "Texto", "", UDim2.new(1, -16, 1, 0), UDim2.fromOffset(8, 0), 17, nil, Theme.FONT_TITLE)
	toastText.TextColor3 = Theme.EDGE
	local toastToken = 0
	local function showToast(text: string)
		toastToken += 1
		local token = toastToken
		toastText.Text = text
		toast.Visible = true
		task.delay(TOAST_TIME, function()
			if toastToken == token then
				toast.Visible = false
			end
		end)
	end

	Progress.onResult(function(result)
		if result.kind == "chest" then
			table.insert(queue, result)
			if not window.Visible then
				showNext()
			end
		elseif result.kind == "earned" and typeof(result.chests) == "table" then
			local names: { string } = {}
			for _, chestId in result.chests do
				table.insert(names, chestLabel(chestId))
			end
			if #names > 0 then
				showToast("Baú ganho: " .. table.concat(names, ", ") .. ". Abra no inventário.")
			end
		elseif result.kind == "upgrade" and typeof(result.item) == "string" and typeof(result.level) == "number" then
			showToast(string.format("%s subiu para o nível %d", itemLabel(result.item), result.level))
		end
	end)
end

return RewardScreen
