local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent.Theme)

local Ui = {}
Ui.overlay = nil
Ui.onHint = nil

local hoverTween = TweenInfo.new(0.12)
local baseColors = setmetatable({}, { __mode = "k" })

local function new(class, props, children)
	local inst = Instance.new(class)
	local parent
	if props then
		for k, v in props do
			if k == "Parent" then
				parent = v
			else
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end
Ui.new = new

function Ui.corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 4) })
end

function Ui.stroke(color, transparency, thickness)
	return new("UIStroke", {
		Color = color,
		Transparency = transparency or 0,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Ui.padding(x, y)
	y = y or x
	return new("UIPadding", {
		PaddingLeft = UDim.new(0, x),
		PaddingRight = UDim.new(0, x),
		PaddingTop = UDim.new(0, y),
		PaddingBottom = UDim.new(0, y),
	})
end

function Ui.list(dir, gap)
	return new("UIListLayout", {
		FillDirection = dir or Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, gap or 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
end

function Ui.hint(gui, text)
	gui.MouseEnter:Connect(function()
		if Ui.onHint then
			Ui.onHint(text)
		end
	end)
	gui.MouseLeave:Connect(function()
		if Ui.onHint then
			Ui.onHint(nil)
		end
	end)
end

function Ui.label(text, size, color, bold)
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size or 13,
		TextColor3 = color or Theme.cream,
		FontFace = bold and Theme.fontBold or Theme.font,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
end

-- styles: primary (cream), accent (crimson), ghost (dark)
local styles = {
	primary = { bg = Theme.cream, text = Theme.bg, stroke = Theme.redHint, strokeT = 0.35 },
	accent = { bg = Theme.crimson, text = Theme.cream, stroke = Theme.redHint, strokeT = 0.5 },
	ghost = { bg = Theme.panel2, text = Theme.cream, stroke = Theme.line, strokeT = 0 },
}

function Ui.button(text, style, hint, onClick, width)
	local s = styles[style or "ghost"]
	local btn = new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = s.bg,
		BackgroundTransparency = style == "ghost" and Theme.glass or 0,
		Text = text,
		TextColor3 = s.text,
		TextSize = 12,
		FontFace = Theme.fontBold,
		Size = UDim2.new(0, width or 0, 0, 24),
		AutomaticSize = width and Enum.AutomaticSize.None or Enum.AutomaticSize.X,
	}, {
		Ui.corner(4),
		Ui.stroke(s.stroke, s.strokeT),
		Ui.padding(9, 0),
	})
	baseColors[btn] = { bg = s.bg, text = s.text }
	btn.MouseEnter:Connect(function()
		if btn:GetAttribute("Active") then
			return
		end
		TweenService:Create(btn, hoverTween, { BackgroundColor3 = baseColors[btn].bg:Lerp(Theme.redHint, 0.18) }):Play()
	end)
	btn.MouseLeave:Connect(function()
		if btn:GetAttribute("Active") then
			return
		end
		TweenService:Create(btn, hoverTween, { BackgroundColor3 = baseColors[btn].bg }):Play()
	end)
	if hint then
		Ui.hint(btn, hint)
	end
	if onClick then
		btn.Activated:Connect(onClick)
	end
	return btn
end

-- toggle look for mode buttons
function Ui.setActive(btn, on)
	local base = baseColors[btn]
	btn:SetAttribute("Active", on)
	btn.BackgroundColor3 = on and Theme.crimson or base.bg
	btn.TextColor3 = on and Theme.cream or base.text
end

local openMenu

function Ui.closeMenu()
	if openMenu then
		openMenu:Destroy()
		openMenu = nil
	end
end

-- each window has its own overlay so menus open in the right place
function Ui.overlayFor(gui)
	local w = gui:FindFirstAncestorWhichIsA("LayerCollector")
	return w and w:FindFirstChild("Overlay") or Ui.overlay
end

function Ui.openMenu(anchor, options, onPick)
	Ui.closeMenu()
	local ov = Ui.overlayFor(anchor)
	local rowH = 22
	local h = math.min(#options * rowH, 220)
	local w = math.max(anchor.AbsoluteSize.X, 130)
	local x = anchor.AbsolutePosition.X - ov.AbsolutePosition.X
	local y = anchor.AbsolutePosition.Y - ov.AbsolutePosition.Y + anchor.AbsoluteSize.Y + 2
	if y + h > ov.AbsoluteSize.Y then
		y = anchor.AbsolutePosition.Y - ov.AbsolutePosition.Y - h - 2
	end
	x = math.clamp(x, 0, math.max(ov.AbsoluteSize.X - w, 0))

	local blocker = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 50,
		Parent = ov,
	})
	local list = new("ScrollingFrame", {
		Position = UDim2.fromOffset(x, math.max(y, 0)),
		Size = UDim2.fromOffset(w, h),
		CanvasSize = UDim2.fromOffset(0, #options * rowH),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.crimson,
		BackgroundColor3 = Theme.panel2,
		BorderSizePixel = 0,
		ZIndex = 51,
		Parent = blocker,
	}, { Ui.corner(4), Ui.stroke(Theme.crimson, 0.4) })

	for i, opt in options do
		local row = new("TextButton", {
			AutoButtonColor = false,
			Position = UDim2.fromOffset(0, (i - 1) * rowH),
			Size = UDim2.new(1, 0, 0, rowH),
			BackgroundColor3 = Theme.crimson,
			BackgroundTransparency = 1,
			Text = "  " .. opt,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.cream,
			TextSize = 12,
			FontFace = Theme.font,
			ZIndex = 52,
			Parent = list,
		})
		row.MouseEnter:Connect(function()
			row.BackgroundTransparency = 0.3
		end)
		row.MouseLeave:Connect(function()
			row.BackgroundTransparency = 1
		end)
		row.Activated:Connect(function()
			Ui.closeMenu()
			onPick(opt)
		end)
	end
	blocker.Activated:Connect(Ui.closeMenu)
	openMenu = blocker
end

function Ui.dropdown(options, current, hint, onPick, width)
	local btn = Ui.button(current .. "  v", "ghost", hint, nil, width)
	btn.TextXAlignment = Enum.TextXAlignment.Left
	local function set(v)
		btn.Text = v .. "  v"
	end
	btn.Activated:Connect(function()
		local opts = type(options) == "function" and options() or options
		Ui.openMenu(btn, opts, function(v)
			set(v)
			onPick(v)
		end)
	end)
	return btn, set
end

function Ui.section(title, parent, order)
	local frame = new("Frame", {
		BackgroundColor3 = Theme.panel,
		BackgroundTransparency = Theme.glass,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 0,
		Parent = parent,
	}, {
		Ui.corner(5),
		Ui.stroke(Theme.line, 0.3),
		Ui.padding(8, 7),
		new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local head = Ui.label(string.upper(title), 10, Theme.redHint, true)
	head.Size = UDim2.new(1, 0, 0, 12)
	head.AutomaticSize = Enum.AutomaticSize.None
	head.LayoutOrder = -1
	head.Parent = frame
	return frame
end

-- wrapping row of buttons inside a section
function Ui.row(parent, order)
	return new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 0,
		Parent = parent,
	}, {
		new("UIGridLayout", {
			CellSize = UDim2.new(0.5, -3, 0, 24),
			CellPadding = UDim2.fromOffset(5, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

function Ui.textbox(placeholder, hint, onCommit, width)
	local box = new("TextBox", {
		BackgroundColor3 = Theme.panel2,
		BackgroundTransparency = Theme.glass,
		Size = UDim2.new(0, width or 60, 0, 24),
		Text = "",
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.creamDim,
		TextColor3 = Theme.cream,
		TextSize = 12,
		FontFace = Theme.font,
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, { Ui.corner(4), Ui.stroke(Theme.line), Ui.padding(6, 0) })
	if hint then
		Ui.hint(box, hint)
	end
	if onCommit then
		box.FocusLost:Connect(function()
			onCommit(box.Text, box)
		end)
	end
	return box
end

-- label + textbox row for editing a value
function Ui.field(parent, label, value, hint, onCommit, order)
	local row = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = order or 0,
		Parent = parent,
	})
	local l = Ui.label(label, 11, Theme.creamDim)
	l.AutomaticSize = Enum.AutomaticSize.None
	l.Size = UDim2.new(0.45, 0, 1, 0)
	l.Parent = row
	local box = Ui.textbox("", hint, onCommit)
	box.Text = value
	box.Position = UDim2.fromScale(0.45, 0)
	box.Size = UDim2.new(0.55, 0, 1, 0)
	box.Parent = row
	return box
end

-- full screen catcher so drags keep tracking anywhere on screen
function Ui.beginDrag(onMove, onEnd, parent)
	local catcher = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 100,
		Parent = parent or Ui.overlay,
	})
	local done = false
	local function finish()
		if done then
			return
		end
		done = true
		catcher:Destroy()
		if onEnd then
			onEnd()
		end
	end
	catcher.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			onMove(Vector2.new(input.Position.X, input.Position.Y))
		end
	end)
	catcher.MouseButton1Up:Connect(finish)
	catcher.MouseLeave:Connect(finish)
end

return Ui
