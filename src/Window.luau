local CoreGui = game:GetService("CoreGui")

local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local new = Ui.new
local TITLE_H = 24

local Window = {}
Window.__index = Window

local all = {}
local topOrder = 10

local function viewport()
	return workspace.CurrentCamera.ViewportSize
end

-- floating window drawn in the viewport, like moon / f3x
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
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = self.gui,
	}, { Ui.corner(6), Ui.stroke(Theme.crimsonDark, 0, 1) })

	local bar = new("TextButton", {
		Name = "TitleBar",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, TITLE_H),
		Parent = self.frame,
	})
	new("Frame", {
		BackgroundColor3 = Theme.crimson,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = bar,
	})
	new("Frame", {
		BackgroundColor3 = Theme.crimson,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 9, 0.5, 0),
		Size = UDim2.fromOffset(7, 7),
		Rotation = 45,
		Parent = bar,
	})
	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(24, 0),
		Size = UDim2.new(1, -80, 1, 0),
		Text = title,
		TextColor3 = Theme.cream,
		TextSize = 12,
		FontFace = Theme.fontBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = bar,
	})

	local function barButton(text, offset)
		local b = new("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Theme.panel2,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, offset, 0.5, 0),
			Size = UDim2.fromOffset(20, 18),
			Text = text,
			TextColor3 = Theme.creamDim,
			TextSize = 13,
			FontFace = Theme.fontBold,
			Parent = bar,
		}, { Ui.corner(4) })
		b.MouseEnter:Connect(function()
			b.BackgroundTransparency = 0
			b.TextColor3 = Theme.cream
		end)
		b.MouseLeave:Connect(function()
			b.BackgroundTransparency = 1
			b.TextColor3 = Theme.creamDim
		end)
		return b
	end
	local closeBtn = barButton("×", -4)
	local minBtn = barButton("–", -26)

	self.body = new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TITLE_H),
		Size = UDim2.new(1, 0, 1, -TITLE_H),
		Parent = self.frame,
	})

	local grip = new("TextButton", {
		Name = "Grip",
		AutoButtonColor = false,
		Text = "◢",
		TextColor3 = Theme.crimson,
		TextSize = 10,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(14, 14),
		ZIndex = 30,
		Parent = self.frame,
	})

	-- menus and drag catchers live here so they can cover the whole screen
	self.overlay = new("Frame", {
		Name = "Overlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Parent = self.gui,
	})

	-- load saved spot or use defaults
	local saved = plugin:GetSetting(id .. "_win")
	local vp = viewport()
	local size = defaults.size(vp)
	local pos = defaults.pos(vp, size)
	if type(saved) == "table" and saved.w then
		size = Vector2.new(saved.w, saved.h)
		pos = Vector2.new(saved.x, saved.y)
	end
	self.size, self.pos = size, pos
	self:layout()

	bar.MouseButton1Down:Connect(function(x, y)
		self:focus()
		local start = Vector2.new(x, y) - self.pos
		Ui.beginDrag(function(p)
			self.pos = p - start
			self:layout()
		end, function()
			self:save()
		end, self.overlay)
	end)
	grip.MouseButton1Down:Connect(function(x, y)
		self:focus()
		local start, startSize = Vector2.new(x, y), self.size
		Ui.beginDrag(function(p)
			local d = p - start
			self.size = Vector2.new(math.max(startSize.X + d.X, self.minSize.X), math.max(startSize.Y + d.Y, self.minSize.Y))
			self:layout()
		end, function()
			self:save()
		end, self.overlay)
	end)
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

	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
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
	self.plugin:SetSetting(self.id .. "_win", { x = self.pos.X, y = self.pos.Y, w = self.size.X, h = self.size.Y })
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
	self.gui:Destroy()
	table.remove(all, table.find(all, self))
end

return Window
