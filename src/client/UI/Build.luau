--!strict
-- Funções pequenas para montar a interface sem repetir propriedades. Dono: rk.

local Theme = require(script.Parent.Theme)

local Build = {}

function Build.frame(parent: Instance, name: string, size: UDim2, position: UDim2, anchor: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.AnchorPoint = anchor or Vector2.zero
	frame.BackgroundColor3 = Theme.PANEL
	frame.BackgroundTransparency = Theme.PANEL_TRANSPARENCY
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

-- Frame sem fundo, só para agrupar.
function Build.group(parent: Instance, name: string, size: UDim2, position: UDim2, anchor: Vector2?): Frame
	local frame = Build.frame(parent, name, size, position, anchor)
	frame.BackgroundTransparency = 1
	return frame
end

function Build.corner(target: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
end

function Build.stroke(target: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = target
	return stroke
end

function Build.label(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2,
	position: UDim2,
	textSize: number,
	anchor: Vector2?,
	font: Enum.Font?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Size = size
	label.Position = position
	label.AnchorPoint = anchor or Vector2.zero
	label.BackgroundTransparency = 1
	label.Font = font or Theme.FONT_TEXT
	label.TextSize = textSize
	label.TextColor3 = Theme.TEXT
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.5
	label.Parent = parent
	return label
end

export type Bar = {
	back: Frame,
	fill: Frame,
	set: (fraction: number) -> (),
}

-- Barra horizontal que enche da esquerda para a direita.
function Build.bar(parent: Instance, name: string, size: UDim2, position: UDim2, color: Color3, anchor: Vector2?): Bar
	local back = Build.frame(parent, name, size, position, anchor)
	back.BackgroundColor3 = Theme.BAR_BACK
	back.BackgroundTransparency = 0.25
	back.ClipsDescendants = true
	Build.corner(back, 3)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	Build.corner(fill, 3)

	return {
		back = back,
		fill = fill,
		set = function(fraction: number)
			fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		end,
	}
end

return Build
