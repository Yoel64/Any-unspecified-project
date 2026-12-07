local CoreGui = game:GetService("CoreGui")

local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local new = Ui.new
local TITLE_H = 26
local EDGE = 6

local Window = {}
Window.__index = Window

local all = {}
local topOrder = 10

local function viewport()
	return workspace.CurrentCamera.ViewportSize
end

-- little crimson tile with a cream keyframe
local function logo(parent)
	local tile = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(15, 15),
		BackgroundColor3 = Theme.crimson2,
		BorderSizePixel = 0,
		Parent = parent,
	}, {
		Ui.corner(4),
		Ui.gradient(Color3.fromRGB(255, 200, 200), Color3.fromRGB(90, 40, 45), 135),
		Ui.stroke(Theme.redHint, 0.4),
	})
	new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		Rotation = 45,
		BackgroundColor3 = Theme.cream,
		BorderSizePixel = 0,
		Parent = tile,
	}, { Ui.corner(1) })
end

-- floating glass window drawn in the viewport
-- defaults: size(vp), pos(vp, size), minSize, accent (second title word in crimson)
function Window.new(plugin, id, title, defaults)
	local self = setmetatable({ id = id, plugin = plugin, minSize = defaults.minSize, minimized = false }, Window)

	local old = CoreGui:FindFirstChild(id)
	if old then
		old:Destroy()
	end

	self.gui = new("ScreenGui", {
		Name = id,
		Enabled = false,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = topOrder,
		Parent = CoreGui,
	})

	self.frame = new("Frame", {
		Name = "Window",
		Active = true,
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = Theme.glass,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = self.gui,
	}, {
		Ui.corner(9),
		Ui.stroke(Theme.crimson2, 0.5, 1),
		Ui.gradient(Color3.fromRGB(255, 245, 240), Color3.fromRGB(190, 180, 180), 90),
	})

	local bar = new("TextButton", {
		Name = "TitleBar",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.panel2,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, TITLE_H),
		Parent = self.frame,
	}, { Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(150, 140, 140), 90) })
	self.titleBar = bar
	Ui.grain(bar, 1)
	new("Frame", {
		BackgroundColor3 = Theme.crimson2,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = bar,
	}, {
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.6),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 0.6),
			}),
		}),
	})
	logo(bar)

	-- title text + anything else (menus) sit in this row
	self.titleRow = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -90, 1, 0),
		Parent = bar,
	}, { Ui.list(Enum.FillDirection.Horizontal, 4) })
	local word = new("TextLabel", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		RichText = true,
		Text = defaults.accent
				and string.format('%s <font color="#B0243A" weight="medium">%s</font>', title, defaults.accent)
			or title,
		TextColor3 = Theme.cream,
		TextSize = 12,
		FontFace = Theme.fontBold,
		LayoutOrder = 0,
		Parent = self.titleRow,
	}, { new("UIPadding", { PaddingRight = UDim.new(0, 10) }) })
	word:SetAttribute("Brand", true)

	local function barButton(text, offset, hot)
		local b = new("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = hot or Theme.cream,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, offset, 0.5, 0),
			Size = UDim2.fromOffset(22, 18),
			Text = text,
			TextColor3 = Theme.creamDim,
			TextSize = 14,
			FontFace = Theme.fontBold,
			Parent = bar,
		}, { Ui.corner(5) })
		b.MouseEnter:Connect(function()
			b.BackgroundTransparency = hot and 0 or 0.88
			b.TextColor3 = Theme.cream
		end)
		b.MouseLeave:Connect(function()
			b.BackgroundTransparency = 1
			b.TextColor3 = Theme.creamDim
		end)
		return b
	end
	local closeBtn = barButton("×", -5, Theme.crimson2)
	local minBtn = barButton("–", -29)
	self.statusSlot = new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -58, 0, 0),
		Size = UDim2.new(0.2, 0, 1, 0),
		Text = "",
		TextColor3 = Theme.creamMute,
		TextSize = 11,
		FontFace = Theme.font,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = bar,
	})

	self.body = new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TITLE_H),
		Size = UDim2.new(1, 0, 1, -TITLE_H),
		Parent = self.frame,
	})

	-- glowing grab bars on the sides, grip in the corner
	local function edge(side)
		local h = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(side == "R" and 1 or 0, 0),
			Position = UDim2.new(side == "R" and 1 or 0, 0, 0, TITLE_H),
			Size = UDim2.new(0, EDGE, 1, -TITLE_H - 16),
			ZIndex = 35,
			Parent = self.frame,
		})
		local glow = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, 3, 0, 34),
			BackgroundColor3 = Theme.crimson2,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			ZIndex = 35,
			Parent = h,
		}, { Ui.corner(2) })
		h.MouseEnter:Connect(function()
			glow.BackgroundTransparency = 0
			glow.BackgroundColor3 = Theme.redHint
		end)
		h.MouseLeave:Connect(function()
			glow.BackgroundTransparency = 0.55
			glow.BackgroundColor3 = Theme.crimson2
		end)
		Ui.hint(h, "drag to make the window wider or narrower")
		return h
	end
	local left, right = edge("L"), edge("R")
	local grip = new("TextButton", {
		Name = "Grip",
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(14, 14),
		ZIndex = 36,
		Parent = self.frame,
	})
	-- grip dots in a little triangle
	for _, d in { { 11, 11 }, { 7, 11 }, { 11, 7 }, { 3, 11 }, { 7, 7 }, { 11, 3 } } do
		new("Frame", {
			BackgroundColor3 = Theme.crimson2,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(d[1] - 1, d[2] - 1),
			Size = UDim2.fromOffset(2, 2),
			ZIndex = 36,
			Parent = grip,
		})
	end

	-- menus and drag catchers live here so they can cover the whole screen
	self.overlay = new("Frame", {
		Name = "Overlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Parent = self.gui,
	})

	-- load saved spot or use defaults
	local saved = plugin:GetSetting(id .. "_win2")
	local vp = viewport()
	local size = defaults.size(vp)
	local pos = defaults.pos(vp, size)
	if type(saved) == "table" and saved.w then
		size = Vector2.new(saved.w, saved.h)
		pos = Vector2.new(saved.x, saved.y)
	end
	self.defaults = defaults
	self.size, self.pos = size, pos
	self:layout()

	local function drag(fn)
		return function(x, y)
			self:focus()
			local start, startPos, startSize = Vector2.new(x, y), self.pos, self.size
			Ui.beginDrag(function(p)
				fn(p - start, startPos, startSize)
				self:layout()
			end, function()
				self:save()
			end, self.overlay)
		end
	end
	bar.MouseButton1Down:Connect(drag(function(d, p0)
		self.pos = p0 + d
	end))
	right.MouseButton1Down:Connect(drag(function(d, _, s0)
		self.size = Vector2.new(math.max(s0.X + d.X, self.minSize.X), s0.Y)
	end))
	left.MouseButton1Down:Connect(drag(function(d, p0, s0)
		local w = math.max(s0.X - d.X, self.minSize.X)
		self.size = Vector2.new(w, s0.Y)
		self.pos = Vector2.new(p0.X + s0.X - w, p0.Y)
	end))
	grip.MouseButton1Down:Connect(drag(function(d, _, s0)
		self.size = Vector2.new(math.max(s0.X + d.X, self.minSize.X), math.max(s0.Y + d.Y, self.minSize.Y))
	end))
	closeBtn.MouseButton1Click:Connect(function()
		self.gui.Enabled = false
	end)
	minBtn.MouseButton1Click:Connect(function()
		self.minimized = not self.minimized
		minBtn.Text = self.minimized and "+" or "–"
		self:layout()
	end)
	self.frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:focus()
		end
	end)

	self.focused = Instance.new("BindableEvent")
	self.Focused = self.focused.Event

	self.vpConn = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		self:layout()
	end)

	table.insert(all, self)
	return self
end

-- keeps it inside the viewport
function Window:layout()
	local vp = viewport()
	local w = math.min(self.size.X, vp.X)
	local h = self.minimized and TITLE_H or math.min(self.size.Y, vp.Y)
	local x = math.clamp(self.pos.X, 0, math.max(vp.X - w, 0))
	local y = math.clamp(self.pos.Y, 0, math.max(vp.Y - h, 0))
	self.pos = Vector2.new(x, y)
	self.frame.Position = UDim2.fromOffset(x, y)
	self.frame.Size = UDim2.fromOffset(w, h)
	self.body.Visible = not self.minimized
end

function Window:save()
	self.plugin:SetSetting(self.id .. "_win2", { x = self.pos.X, y = self.pos.Y, w = self.size.X, h = self.size.Y })
end

-- back to the default spot and size
function Window:reset()
	local vp = viewport()
	self.size = self.defaults.size(vp)
	self.pos = self.defaults.pos(vp, self.size)
	self.minimized = false
	self:layout()
	self:save()
end

function Window:focus()
	topOrder += 1
	self.gui.DisplayOrder = topOrder
	self.focused:Fire()
end

-- true when the mouse is over any open window
function Window.over(x, y)
	for _, w in all do
		if w.gui.Enabled and w.gui.Parent then
			local p, s = w.frame.AbsolutePosition, w.frame.AbsoluteSize
			if x >= p.X and y >= p.Y and x <= p.X + s.X and y <= p.Y + s.Y then
				return true
			end
		end
	end
	return false
end

function Window:destroy()
	if self.vpConn then
		self.vpConn:Disconnect()
	end
	self.gui:Destroy()
	local i = table.find(all, self)
	if i then
		table.remove(all, i)
	end
end

return Window
