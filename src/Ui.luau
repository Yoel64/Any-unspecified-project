local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent.Theme)

local Ui = {}
Ui.overlay = nil
Ui.onHint = nil
-- set by the plugin so folds remember open / closed
Ui.store = nil

local quick = TweenInfo.new(0.12)
local base = setmetatable({}, { __mode = "k" })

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

local function tween(inst, props)
	TweenService:Create(inst, quick, props):Play()
end
Ui.tween = tween

function Ui.corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 5) })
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

function Ui.gradient(a, b, rot)
	return new("UIGradient", {
		Color = ColorSequence.new(a, b),
		Rotation = rot or 90,
	})
end

-- tiled noise on top of a glass panel
function Ui.grain(parent, z)
	if Theme.grain == "" then
		return nil
	end
	return new("ImageLabel", {
		Name = "Grain",
		BackgroundTransparency = 1,
		Image = Theme.grain,
		ImageTransparency = Theme.grainFade,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(128, 128),
		Size = UDim2.fromScale(1, 1),
		ZIndex = z or 30,
		Active = false,
		Parent = parent,
	}, { Ui.corner(8) })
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

-- primary = cream, accent = crimson, ghost = see through
local styles = {
	primary = { bg = Theme.cream, t = 0, text = Theme.crimsonDark, stroke = Theme.cream, st = 0.2 },
	accent = { bg = Theme.crimson2, t = 0, text = Theme.cream, stroke = Theme.redHint, st = 0.25 },
	ghost = { bg = Theme.cream, t = 0.94, text = Theme.cream, stroke = Theme.cream, st = 0.86 },
}

function Ui.button(text, style, hint, onClick, width)
	local s = styles[style or "ghost"]
	local btn = new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = s.bg,
		BackgroundTransparency = s.t,
		Text = text,
		TextColor3 = s.text,
		TextSize = 12,
		FontFace = Theme.fontSemi,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(0, width or 0, 0, 24),
		AutomaticSize = width and Enum.AutomaticSize.None or Enum.AutomaticSize.X,
	}, {
		Ui.corner(6),
		Ui.stroke(s.stroke, s.st),
		Ui.padding(9, 0),
	})
	if style == "primary" then
		Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(226, 208, 192)).Parent = btn
	elseif style == "accent" then
		Ui.gradient(Color3.fromRGB(255, 225, 225), Color3.fromRGB(200, 170, 170)).Parent = btn
	end
	base[btn] = s
	btn.MouseEnter:Connect(function()
		if btn:GetAttribute("Active") then
			return
		end
		if s.t > 0 then
			tween(btn, { BackgroundTransparency = s.t - 0.07 })
		else
			tween(btn, { BackgroundColor3 = s.bg:Lerp(Color3.new(1, 1, 1), 0.12) })
		end
	end)
	btn.MouseLeave:Connect(function()
		if btn:GetAttribute("Active") then
			return
		end
		tween(btn, { BackgroundTransparency = s.t, BackgroundColor3 = s.bg })
	end)
	if hint then
		Ui.hint(btn, hint)
	end
	if onClick then
		btn.Activated:Connect(onClick)
	end
	return btn
end

-- lit up look for on/off buttons
function Ui.setActive(btn, on)
	local s = base[btn] or styles.ghost
	btn:SetAttribute("Active", on)
	btn.BackgroundColor3 = on and Theme.crimson2 or s.bg
	btn.BackgroundTransparency = on and 0.35 or s.t
	btn.TextColor3 = on and Theme.cream or s.text
	local st = btn:FindFirstChildWhichIsA("UIStroke")
	if st then
		st.Color = on and Theme.redHint or s.stroke
		st.Transparency = on and 0.2 or s.st
	end
end

-- label on the left, switch on the right
function Ui.toggle(text, on, hint, onChange)
	local row = new("TextButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, 24),
	})
	local l = Ui.label(text, 12, Theme.creamDim)
	l.Size = UDim2.new(1, -40, 1, 0)
	l.AutomaticSize = Enum.AutomaticSize.None
	l.Parent = row
	local track = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(28, 15),
		BorderSizePixel = 0,
		Parent = row,
	}, { Ui.corner(8) })
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(11, 11),
		BorderSizePixel = 0,
		Parent = track,
	}, { Ui.corner(6) })
	local value = on
	local function set(v, instant)
		value = v
		local props = {
			BackgroundColor3 = v and Theme.crimson2 or Theme.cream,
			BackgroundTransparency = v and 0 or 0.86,
		}
		local kp = {
			Position = UDim2.new(0, v and 15 or 2, 0.5, 0),
			BackgroundColor3 = v and Theme.cream or Theme.creamDim,
		}
		if instant then
			for k, x in props do
				(track :: any)[k] = x
			end
			for k, x in kp do
				(knob :: any)[k] = x
			end
		else
			tween(track, props)
			tween(knob, kp)
		end
	end
	set(on, true)
	row.Activated:Connect(function()
		set(not value)
		onChange(value)
	end)
	if hint then
		Ui.hint(row, hint)
	end
	return row, set
end

-- pill of options, one lit
function Ui.segmented(options, current, hint, onPick, labels)
	local frame = new("Frame", {
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 0.45,
		Size = UDim2.new(1, 0, 0, 26),
	}, {
		Ui.corner(7),
		Ui.stroke(Theme.cream, 0.9),
		Ui.padding(2, 2),
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local btns = {}
	local function set(v)
		for opt, b in btns do
			local on = opt == v
			b.BackgroundTransparency = on and 0.88 or 1
			b.TextColor3 = on and Theme.cream or Theme.creamDim
			b.Line.Visible = on
		end
	end
	for i, opt in options do
		local b = new("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Theme.cream,
			BackgroundTransparency = 1,
			Size = UDim2.new(1 / #options, -2 * (#options - 1) / #options, 1, 0),
			Text = labels and labels[i] or opt,
			RichText = labels ~= nil,
			TextSize = 12,
			FontFace = Theme.fontSemi,
			TextColor3 = Theme.creamDim,
			LayoutOrder = i,
			Parent = frame,
		}, {
			Ui.corner(5),
			new("Frame", {
				Name = "Line",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 1),
				Size = UDim2.new(1, -8, 0, 2),
				BackgroundColor3 = Theme.crimson2,
				BorderSizePixel = 0,
				Visible = false,
			}),
		})
		btns[opt] = b
		b.Activated:Connect(function()
			set(opt)
			onPick(opt)
		end)
	end
	set(current)
	if hint then
		Ui.hint(frame, hint)
	end
	return frame, set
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

-- options are strings, "-" is a divider
function Ui.openMenu(anchor, options, onPick)
	Ui.closeMenu()
	local ov = Ui.overlayFor(anchor)
	local rowH, divH = 24, 9
	local total = 0
	for _, opt in options do
		total += opt == "-" and divH or rowH
	end
	local h = math.min(total + 8, 320)
	local w = math.max(anchor.AbsoluteSize.X, 160)
	local x = anchor.AbsolutePosition.X - ov.AbsolutePosition.X
	local y = anchor.AbsolutePosition.Y - ov.AbsolutePosition.Y + anchor.AbsoluteSize.Y + 3
	if y + h > ov.AbsoluteSize.Y then
		y = anchor.AbsolutePosition.Y - ov.AbsolutePosition.Y - h - 3
	end
	x = math.clamp(x, 0, math.max(ov.AbsoluteSize.X - w, 0))

	local blocker = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 50,
		Parent = ov,
	})
	-- the box and the list are separate so nothing extra ends up in the list layout
	local box = new("Frame", {
		Position = UDim2.fromOffset(x, math.max(y, 0)),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		ZIndex = 51,
		Parent = blocker,
	}, { Ui.corner(8), Ui.stroke(Theme.crimson2, 0.45) })
	local list = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.fromOffset(0, total + 8),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.crimson2,
		ZIndex = 52,
		Parent = box,
	}, {
		Ui.padding(4, 4),
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	for i, opt in options do
		if opt == "-" then
			new("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, divH),
				LayoutOrder = i,
				ZIndex = 53,
				Parent = list,
			}, {
				new("Frame", {
					BackgroundColor3 = Theme.cream,
					BackgroundTransparency = 0.88,
					BorderSizePixel = 0,
					Position = UDim2.new(0, 6, 0.5, 0),
					Size = UDim2.new(1, -12, 0, 1),
					ZIndex = 53,
				}),
			})
			continue
		end
		local row = new("TextButton", {
			AutoButtonColor = false,
			Size = UDim2.new(1, 0, 0, rowH),
			BackgroundColor3 = Theme.crimson2,
			BackgroundTransparency = 1,
			Text = opt,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.cream,
			TextSize = 12,
			FontFace = Theme.font,
			LayoutOrder = i,
			ZIndex = 53,
			Parent = list,
		}, { Ui.corner(5), Ui.padding(8, 0) })
		row.MouseEnter:Connect(function()
			row.BackgroundTransparency = 0.45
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

-- little down arrow on the right of a button, the font has no proper one
function Ui.chevron(parent)
	-- sits in the right padding so text never runs under it
	local pad = parent:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingRight = UDim.new(0, 20)
	end
	return new("TextLabel", {
		Name = "Chevron",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, pad and 14 or -4, 0.5, 0),
		Size = UDim2.fromOffset(10, 10),
		Rotation = 90,
		Text = "▶",
		TextColor3 = Theme.creamMute,
		TextSize = 7,
		FontFace = Theme.fontBold,
		ZIndex = parent.ZIndex + 1,
		Parent = parent,
	})
end

function Ui.dropdown(options, current, hint, onPick, width)
	local btn = Ui.button(current, "ghost", hint, nil, width)
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.TextTruncate = Enum.TextTruncate.AtEnd
	Ui.chevron(btn)
	local function set(v)
		btn.Text = v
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

-- folding section, returns body, setSummary, outer
function Ui.section(title, parent, order, startOpen)
	local key = "fold_" .. title
	local open = startOpen == true
	if Ui.store then
		local saved = Ui.store.get(key)
		if saved ~= nil then
			open = saved
		end
	end

	local outer = new("Frame", {
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 0.55,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 0,
		Parent = parent,
	}, {
		Ui.corner(8),
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local stroke = Ui.stroke(Theme.cream, 0.9)
	stroke.Parent = outer

	local head = new("TextButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = 0,
		Parent = outer,
	}, { Ui.padding(10, 0) })
	local chev = new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 12, 1, 0),
		Text = "▶",
		TextColor3 = Theme.crimson2,
		TextSize = 8,
		FontFace = Theme.fontBold,
		Parent = head,
	})
	local name = Ui.label(title, 12, Theme.cream, true)
	name.Position = UDim2.fromOffset(16, 0)
	name.Parent = head
	local summary = new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.6, 0, 1, 0),
		Text = "",
		TextColor3 = Theme.creamMute,
		TextSize = 11,
		FontFace = Theme.font,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = head,
	})

	local body = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = outer,
	}, {
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingBottom = UDim.new(0, 10),
		}),
		new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local function show()
		body.Visible = open
		chev.Rotation = open and 90 or 0
		stroke.Color = open and Theme.crimson2 or Theme.cream
		stroke.Transparency = open and 0.6 or 0.9
		outer.BackgroundTransparency = open and 0.62 or 0.55
	end
	show()
	head.MouseEnter:Connect(function()
		name.TextColor3 = Color3.new(1, 1, 1)
	end)
	head.MouseLeave:Connect(function()
		name.TextColor3 = Theme.cream
	end)
	head.Activated:Connect(function()
		open = not open
		show()
		if Ui.store then
			Ui.store.set(key, open)
		end
	end)

	local function setSummary(text)
		summary.Text = text or ""
	end
	return body, setSummary, outer
end

-- wrapping two column grid of buttons
function Ui.row(parent, order, cols)
	cols = cols or 2
	return new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 0,
		Parent = parent,
	}, {
		new("UIGridLayout", {
			CellSize = UDim2.new(1 / cols, -5 * (cols - 1) / cols, 0, 24),
			CellPadding = UDim2.fromOffset(5, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

-- small grey caption inside a section
function Ui.caption(parent, text, order)
	local l = Ui.label(text, 11, Theme.creamMute)
	l.Size = UDim2.new(1, 0, 0, 14)
	l.AutomaticSize = Enum.AutomaticSize.None
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.LayoutOrder = order or 0
	l.Parent = parent
	return l
end

function Ui.textbox(placeholder, hint, onCommit, width)
	local box = new("TextBox", {
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 0.4,
		Size = UDim2.new(0, width or 60, 0, 24),
		Text = "",
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.creamMute,
		TextColor3 = Theme.cream,
		TextSize = 12,
		FontFace = Theme.font,
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, { Ui.corner(6), Ui.stroke(Theme.cream, 0.9), Ui.padding(7, 0) })
	local st = box:FindFirstChildWhichIsA("UIStroke")
	box.Focused:Connect(function()
		st.Color = Theme.crimson2
		st.Transparency = 0.2
	end)
	box.FocusLost:Connect(function()
		st.Color = Theme.cream
		st.Transparency = 0.9
	end)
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
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = order or 0,
		Parent = parent,
	})
	local l = Ui.label(label, 12, Theme.creamDim)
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

-- x / y / z number box with a coloured letter
function Ui.axisBox(letter, color, hint, onCommit)
	local box = Ui.textbox("", hint, onCommit)
	box.FontFace = Theme.mono
	box.TextSize = 11
	box.TextXAlignment = Enum.TextXAlignment.Left
	box:FindFirstChildWhichIsA("UIPadding").PaddingLeft = UDim.new(0, 18)
	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-12, 0),
		Size = UDim2.new(0, 10, 1, 0),
		Text = letter,
		TextColor3 = color,
		TextSize = 11,
		FontFace = Theme.fontBold,
		Parent = box,
	})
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
