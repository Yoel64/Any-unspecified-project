local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local AnimData = require(script.Parent.AnimData)

local new = Ui.new
local Timeline = {}
Timeline.__index = Timeline

local NAME_W = 118
local ROW_H = 18
local RULER_H = 18

local eventColors = {
	vfx = Color3.fromRGB(200, 40, 55),
	sfx = Color3.fromRGB(205, 160, 90),
	attach = Color3.fromRGB(241, 233, 219),
	marker = Color3.fromRGB(110, 200, 150),
	shake = Color3.fromRGB(255, 130, 50),
	plant = Color3.fromRGB(80, 190, 200),
}

-- ctx: getState, scrub(t), selectJoint(name), selectKey(lane, key), moveKey(lane, key, t, final), deleteKey(lane, key)
function Timeline.new(parent, ctx)
	local self = setmetatable({ ctx = ctx }, Timeline)

	self.frame = new("Frame", {
		BackgroundColor3 = Theme.panel,
		BackgroundTransparency = Theme.glass,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Parent = parent,
	}, { Ui.corner(5), Ui.stroke(Theme.line, 0.3) })

	local corner = Ui.label("  TRACKS", 9, Theme.redHint, true)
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
		Size = UDim2.new(1, -NAME_W - 5, 0, RULER_H),
		Parent = self.frame,
	})
	Ui.hint(self.ruler, "click or drag to scrub through time")

	self.scroll = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, RULER_H),
		Size = UDim2.new(1, 0, 1, -RULER_H),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Theme.crimson,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = self.frame,
	}, { new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }) })

	self.empty = Ui.label("spawn a rig or select one, then hit Use Selected", 12, Theme.creamDim)
	self.empty.AutomaticSize = Enum.AutomaticSize.None
	self.empty.Size = UDim2.new(1, 0, 1, -RULER_H)
	self.empty.Position = UDim2.fromOffset(0, RULER_H)
	self.empty.TextXAlignment = Enum.TextXAlignment.Center
	self.empty.Parent = self.frame

	self.laneArea = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(NAME_W, 0),
		Size = UDim2.new(1, -NAME_W - 5, 1, 0),
		ZIndex = 5,
		Parent = self.frame,
	})
	self.playhead = new("Frame", {
		BackgroundColor3 = Theme.cream,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 1, 1, 0),
		ZIndex = 6,
		Parent = self.laneArea,
	}, {
		new("Frame", {
			BackgroundColor3 = Theme.crimson,
			Size = UDim2.fromOffset(9, 9),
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
	return AnimData.snap(st.anim, math.clamp(a, 0, 1) * st.anim.length)
end

function Timeline:setPlayhead(t, length)
	self.playhead.Position = UDim2.new(t / length, 0, 0, 0)
end

function Timeline:drawRuler(length)
	for _, c in self.ruler:GetChildren() do
		c:Destroy()
	end
	local step = length <= 3 and 0.25 or length <= 8 and 0.5 or length <= 20 and 1 or 5
	for i = 0, math.floor(length / step + 1e-6) do
		local t = i * step
		local major = step >= 1 or math.abs(t * 2 - math.round(t * 2)) < 1e-6
		new("Frame", {
			BackgroundColor3 = major and Theme.creamDim or Theme.line,
			BorderSizePixel = 0,
			Position = UDim2.new(t / length, 0, 1, major and -7 or -4),
			Size = UDim2.new(0, 1, 0, major and 7 or 4),
			Parent = self.ruler,
		})
		if major then
			local l = Ui.label(string.format("%gs", t), 9, Theme.creamDim)
			l.AutomaticSize = Enum.AutomaticSize.None
			l.Size = UDim2.fromOffset(30, 10)
			l.Position = UDim2.new(t / length, 3, 0, 1)
			l.Parent = self.ruler
		end
	end
end

function Timeline:lanes(st)
	local lanes = {
		{ id = "@camera", label = "Camera", keys = st.anim.tracks["@camera"] or {}, special = true },
		{ id = "@events", label = "Events", keys = st.anim.events, special = true },
	}
	for _, j in st.joints do
		local isProp = st.anim.props[j.name] ~= nil
		table.insert(lanes, { id = j.name, label = isProp and ("[prop] " .. j.name) or j.name, keys = st.anim.tracks[j.name] or {} })
		if isProp then
			table.insert(lanes, { id = "@vis:" .. j.name, label = "   look", keys = st.anim.props[j.name].vis, special = true })
		end
	end
	return lanes
end

function Timeline:keyButton(lane, key, length, st)
	local isSel = st.selKey == key
	local isEvent = lane.id == "@events"
	local color = Theme.crimson
	if lane.id == "@camera" then
		color = Theme.creamDim
	elseif lane.id:sub(1, 5) == "@vis:" then
		color = Color3.fromRGB(150, 110, 200)
	elseif isEvent then
		color = eventColors[key.kind] or Theme.crimson
	end
	local d = new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = isSel and Theme.cream or color,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.new(key.t / length, -4, 0.5, -4),
		Rotation = ((isEvent and key.kind ~= "attach" and key.kind ~= "plant") or key.style == "Constant") and 0 or 45,
		ZIndex = 3,
	}, {
		Ui.stroke(isSel and Theme.redHint or Theme.cream, isSel and 0 or 0.65),
		(isEvent and key.kind ~= "attach" and key.kind ~= "plant") and Ui.corner(4) or nil,
	})
	local info
	if isEvent then
		info = key.kind .. ": " .. tostring(key.name)
	elseif lane.id:sub(1, 5) == "@vis:" then
		info = string.format("scale %g  transparency %g", key.sc, key.tr)
	else
		info = key.style .. " " .. key.dir
	end
	Ui.hint(d, string.format("%.2fs  |  %s  |  drag to move, right click to delete", key.t, info))
	d.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			self.ctx.deleteKey(lane.id, key)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			self.ctx.selectKey(lane.id, key)
			local moved = false
			Ui.beginDrag(function(pos)
				local t = self:timeAt(pos.X)
				if t ~= key.t then
					moved = true
					self.ctx.moveKey(lane.id, key, t, false)
				end
			end, function()
				if moved then
					self.ctx.moveKey(lane.id, key, key.t, true)
				end
			end)
		end
	end)
	return d
end

function Timeline:rebuild()
	local st = self.ctx.getState()
	for _, c in self.scroll:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	self.empty.Visible = st.rig == nil
	self.playhead.Visible = st.rig ~= nil
	if not st.rig then
		return
	end
	local length = st.anim.length
	self:drawRuler(length)

	for i, lane in self:lanes(st) do
		local selected = st.selJoint == lane.id
		local bg = lane.special and Theme.panel2 or (i % 2 == 0 and Theme.panel2 or Theme.panel)
		local row = new("Frame", {
			BackgroundColor3 = selected and Theme.crimsonDark or bg,
			BackgroundTransparency = selected and 0.2 or (lane.special and 0.2 or 0.5),
			BorderSizePixel = 0,
			Size = UDim2.new(1, -5, 0, ROW_H),
			LayoutOrder = i,
			Parent = self.scroll,
		})
		local nameBtn = new("TextButton", {
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(0, NAME_W, 1, 0),
			Text = "  " .. lane.label,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = (selected or lane.special) and Theme.cream or Theme.creamDim,
			TextSize = 11,
			FontFace = (selected or lane.special) and Theme.fontBold or Theme.font,
			Parent = row,
		})
		if not lane.special then
			nameBtn.Activated:Connect(function()
				self.ctx.selectJoint(lane.id)
			end)
		end
		local laneFrame = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(NAME_W, 0),
			Size = UDim2.new(1, -NAME_W, 1, 0),
			Parent = row,
		})
		for _, key in lane.keys do
			self:keyButton(lane, key, length, st).Parent = laneFrame
		end
	end
	self:setPlayhead(st.time, length)
end

return Timeline
