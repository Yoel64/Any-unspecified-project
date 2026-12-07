local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local new = Ui.new
local Timeline = {}
Timeline.__index = Timeline

local NAME_W = 150
local ROW_H = 22
local RULER_H = 22

-- ctx: getState, scrub(t), selectJoint(name), selectKey(joint, key), moveKey(joint, key, t, final), deleteKey(joint, key)
function Timeline.new(parent, ctx)
	local self = setmetatable({ ctx = ctx, rows = {} }, Timeline)

	self.frame = new("Frame", {
		BackgroundColor3 = Theme.panel,
		BackgroundTransparency = Theme.glass,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Parent = parent,
	}, { Ui.corner(5), Ui.stroke(Theme.line, 0.3) })

	local corner = Ui.label("  JOINTS", 10, Theme.redHint, true)
	corner.AutomaticSize = Enum.AutomaticSize.None
	corner.Size = UDim2.fromOffset(NAME_W, RULER_H)
	corner.Parent = self.frame

	self.ruler = new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.panel2,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(NAME_W, 0),
		Size = UDim2.new(1, -NAME_W - 6, 0, RULER_H),
		Parent = self.frame,
	})
	Ui.hint(self.ruler, "click or drag here to scrub through time")

	self.scroll = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, RULER_H),
		Size = UDim2.new(1, 0, 1, -RULER_H),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.crimson,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = self.frame,
	}, { new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }) })

	self.empty = Ui.label("spawn a rig or select one, then hit Use Selected", 13, Theme.creamDim)
	self.empty.AutomaticSize = Enum.AutomaticSize.None
	self.empty.Size = UDim2.new(1, 0, 1, -RULER_H)
	self.empty.Position = UDim2.fromOffset(0, RULER_H)
	self.empty.TextXAlignment = Enum.TextXAlignment.Center
	self.empty.Parent = self.frame

	local laneArea = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(NAME_W, 0),
		Size = UDim2.new(1, -NAME_W - 6, 1, 0),
		ZIndex = 5,
		Parent = self.frame,
	})
	self.laneArea = laneArea
	self.playhead = new("Frame", {
		BackgroundColor3 = Theme.cream,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 2, 1, 0),
		ZIndex = 6,
		Parent = laneArea,
	}, {
		new("Frame", {
			BackgroundColor3 = Theme.crimson,
			Size = UDim2.fromOffset(10, 10),
			Position = UDim2.fromOffset(-4, 0),
			BorderSizePixel = 0,
			ZIndex = 7,
		}, { Ui.corner(2) }),
	})

	self.ruler.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		self.ctx.scrub(self:timeAt(input.Position.X))
		Ui.beginDrag(function(pos)
			self.ctx.scrub(self:timeAt(pos.X))
		end)
	end)
	return self
end

function Timeline:timeAt(x)
	local st = self.ctx.getState()
	local a = (x - self.laneArea.AbsolutePosition.X) / math.max(self.laneArea.AbsoluteSize.X, 1)
	local t = math.clamp(a, 0, 1) * st.anim.length
	return math.round(t * st.anim.fps) / st.anim.fps
end

function Timeline:setPlayhead(t, length)
	self.playhead.Position = UDim2.new(t / length, -1, 0, 0)
end

function Timeline:drawRuler(length)
	for _, c in self.ruler:GetChildren() do
		c:Destroy()
	end
	local step = length <= 3 and 0.25 or length <= 8 and 0.5 or length <= 20 and 1 or 5
	local n = math.floor(length / step + 1e-6)
	for i = 0, n do
		local t = i * step
		local major = math.abs(t - math.round(t)) < 1e-6 or step >= 1
		new("Frame", {
			BackgroundColor3 = major and Theme.creamDim or Theme.line,
			BorderSizePixel = 0,
			Position = UDim2.new(t / length, 0, 1, major and -9 or -5),
			Size = UDim2.new(0, 1, 0, major and 9 or 5),
			Parent = self.ruler,
		})
		if major then
			local l = Ui.label(string.format("%gs", t), 10, Theme.creamDim)
			l.AutomaticSize = Enum.AutomaticSize.None
			l.Size = UDim2.fromOffset(30, 12)
			l.Position = UDim2.new(t / length, 3, 0, 1)
			l.Parent = self.ruler
		end
	end
end

function Timeline:rebuild()
	local st = self.ctx.getState()
	for _, c in self.scroll:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	self.rows = {}
	self.empty.Visible = st.rig == nil
	self.playhead.Visible = st.rig ~= nil
	if not st.rig then
		return
	end
	local length = st.anim.length
	self:drawRuler(length)

	for i, j in st.joints do
		local selected = st.selJoint == j.name
		local row = new("Frame", {
			BackgroundColor3 = selected and Theme.crimsonDark or (i % 2 == 0 and Theme.panel2 or Theme.panel),
			BackgroundTransparency = selected and 0.2 or 0.5,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -6, 0, ROW_H),
			LayoutOrder = i,
			Parent = self.scroll,
		})
		local nameBtn = new("TextButton", {
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(0, NAME_W, 1, 0),
			Text = "  " .. j.name,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = selected and Theme.cream or Theme.creamDim,
			TextSize = 12,
			FontFace = selected and Theme.fontBold or Theme.font,
			Parent = row,
		})
		nameBtn.Activated:Connect(function()
			self.ctx.selectJoint(j.name)
		end)
		local lane = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(NAME_W, 0),
			Size = UDim2.new(1, -NAME_W, 1, 0),
			Parent = row,
		})

		for _, key in st.anim.tracks[j.name] or {} do
			local isSel = st.selKey == key
			local d = new("TextButton", {
				AutoButtonColor = false,
				Text = "",
				BackgroundColor3 = isSel and Theme.cream or Theme.crimson,
				BorderSizePixel = 0,
				Size = UDim2.fromOffset(9, 9),
				Position = UDim2.new(key.t / length, -4, 0.5, -4),
				Rotation = key.style == "Constant" and 0 or 45,
				ZIndex = 3,
				Parent = lane,
			}, { Ui.stroke(isSel and Theme.redHint or Theme.cream, isSel and 0 or 0.6) })
			Ui.hint(d, "drag to move key  |  right click to delete  |  " .. key.style .. " " .. key.dir)
			d.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton2 then
					self.ctx.deleteKey(j.name, key)
				elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
					self.ctx.selectKey(j.name, key)
					local moved = false
					Ui.beginDrag(function(pos)
						local t = self:timeAt(pos.X)
						if t ~= key.t then
							moved = true
							self.ctx.moveKey(j.name, key, t, false)
						end
					end, function()
						if moved then
							self.ctx.moveKey(j.name, key, key.t, true)
						end
					end)
				end
			end)
		end
	end
	self:setPlayhead(st.time, length)
end

return Timeline
