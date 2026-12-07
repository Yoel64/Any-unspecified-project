local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local AnimData = require(script.Parent.AnimData)

local new = Ui.new
local Timeline = {}
Timeline.__index = Timeline

local NAME_W = 168
local ROW_H = 22
local RULER_H = 22

local eventColors = {
	vfx = Color3.fromRGB(220, 80, 40),
	sfx = Color3.fromRGB(70, 140, 220),
	attach = Color3.fromRGB(150, 90, 220),
	marker = Color3.fromRGB(90, 190, 130),
	shake = Color3.fromRGB(230, 140, 50),
	plant = Color3.fromRGB(70, 180, 190),
}

-- ctx: getState, scrub(t), selectJoint(name), selectKey(lane, key), moveKey(lane, key, t, final), deleteKey(lane, key), onZoom(z)
function Timeline.new(parent, ctx)
	local self = setmetatable({ ctx = ctx, zoom = 1, view0 = 0, collapsed = {} }, Timeline)

	self.frame = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Parent = parent,
	})

	-- left column background + header
	new("Frame", {
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Size = UDim2.new(0, NAME_W, 1, 0),
		Parent = self.frame,
	})
	new("Frame", {
		BackgroundColor3 = Theme.cream,
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(NAME_W, 0),
		Size = UDim2.new(0, 1, 1, 0),
		ZIndex = 2,
		Parent = self.frame,
	})
	local head = new("TextLabel", {
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(NAME_W, RULER_H),
		Text = "TRACKS",
		TextColor3 = Theme.creamMute,
		TextSize = 12,
		FontFace = Theme.fontBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = self.frame,
	}, { Ui.padding(10, 0) })
	head:SetAttribute("x", 0)

	self.ruler = new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(NAME_W + 1, 0),
		Size = UDim2.new(1, -NAME_W - 7, 0, RULER_H),
		ClipsDescendants = true,
		Parent = self.frame,
	})
	Ui.hint(self.ruler, "click or drag to scrub  ·  scroll to pan when zoomed")

	self.scroll = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, RULER_H),
		Size = UDim2.new(1, 0, 1, -RULER_H),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.crimson2,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = self.frame,
	}, { new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }) })

	self.empty = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(NAME_W, RULER_H),
		Size = UDim2.new(1, -NAME_W, 1, -RULER_H),
		Parent = self.frame,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	new("Frame", {
		Size = UDim2.fromOffset(12, 12),
		Rotation = 45,
		BackgroundColor3 = Theme.crimson2,
		BorderSizePixel = 0,
		LayoutOrder = 0,
		Parent = self.empty,
	}, { Ui.corner(2), Ui.stroke(Theme.cream, 0.4) })
	local e1 = Ui.label("No rig loaded", 14, Theme.cream, true)
	e1.Size = UDim2.fromOffset(0, 18)
	e1.LayoutOrder = 1
	e1.Parent = self.empty
	local e2 = Ui.label("open the rig picker up top to spawn one, or select a rig and hit Use Selected", 12, Theme.creamMute)
	e2.Size = UDim2.fromOffset(0, 16)
	e2.LayoutOrder = 2
	e2.Parent = self.empty

	self.laneArea = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(NAME_W + 1, 0),
		Size = UDim2.new(1, -NAME_W - 7, 1, 0),
		ClipsDescendants = true,
		ZIndex = 5,
		Parent = self.frame,
	})
	self.playhead = new("Frame", {
		BackgroundColor3 = Theme.crimson2,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 2, 1, 0),
		ZIndex = 6,
		Parent = self.laneArea,
	}, {
		new("Frame", {
			BackgroundColor3 = Theme.crimson2,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(12, 11),
			BorderSizePixel = 0,
			ZIndex = 7,
		}, { Ui.corner(3), Ui.stroke(Theme.redHint, 0.2) }),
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
	self.frame.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel and self.zoom > 1 then
			local st = self.ctx.getState()
			local span = st.anim.length / self.zoom
			self:setView(self.view0 - input.Position.Z * span * 0.15)
		end
	end)
	return self
end

-- visible window of time
function Timeline:span(length)
	return length / self.zoom
end

function Timeline:xOf(t, length)
	return (t - self.view0) / self:span(length)
end

function Timeline:timeAt(x)
	local st = self.ctx.getState()
	local len = st.anim.length
	local a = (x - self.laneArea.AbsolutePosition.X) / math.max(self.laneArea.AbsoluteSize.X, 1)
	return AnimData.snap(st.anim, math.clamp(self.view0 + a * self:span(len), 0, len))
end

function Timeline:setView(v0)
	local len = self.ctx.getState().anim.length
	local v = math.clamp(v0, 0, math.max(len - self:span(len), 0))
	if math.abs(v - self.view0) > 1e-6 then
		self.view0 = v
		self:rebuild()
	end
end

function Timeline:setZoom(z)
	local st = self.ctx.getState()
	self.zoom = math.clamp(z, 1, 16)
	local span = self:span(st.anim.length)
	self.view0 = st.time - span / 2
	self.view0 = math.clamp(self.view0, 0, math.max(st.anim.length - span, 0))
	self:rebuild()
end

function Timeline:setPlayhead(t, length)
	local span = self:span(length)
	if self.zoom > 1 and (t < self.view0 or t > self.view0 + span) then
		self:setView(t - span * 0.1)
	end
	local x = self:xOf(t, length)
	self.playhead.Position = UDim2.new(x, 0, 0, 0)
	self.playhead.Visible = x >= -0.001 and x <= 1.001 and self.ctx.getState().rig ~= nil
end

function Timeline:drawRuler(length)
	for _, c in self.ruler:GetChildren() do
		c:Destroy()
	end
	local span = self:span(length)
	local step = span <= 1 and 0.1 or span <= 3 and 0.25 or span <= 8 and 0.5 or span <= 20 and 1 or 5
	local first = math.floor(self.view0 / step)
	local last = math.ceil((self.view0 + span) / step)
	for i = first, last do
		local t = i * step
		if t < -1e-6 or t > length + 1e-6 then
			continue
		end
		local x = self:xOf(t, length)
		local major = i % 2 == 0
		new("Frame", {
			BackgroundColor3 = Theme.cream,
			BackgroundTransparency = major and 0.7 or 0.85,
			BorderSizePixel = 0,
			Position = UDim2.new(x, 0, 1, major and -6 or -3),
			Size = UDim2.new(0, 1, 0, major and 6 or 3),
			Parent = self.ruler,
		})
		if major then
			new("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.new(x, 4, 0, 2),
				Size = UDim2.fromOffset(44, 13),
				Text = string.format("%.1fs", t),
				TextColor3 = Theme.creamMute,
				TextSize = 12,
				FontFace = Theme.mono,
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = self.ruler,
			})
		end
	end
end

-- lanes grouped into scene / body / props
function Timeline:groups(st)
	local scene = {
		{ id = "@camera", label = "Camera", keys = st.anim.tracks["@camera"] or {}, special = true, tag = Theme.tag.camera },
		{ id = "@events", label = "Events", keys = st.anim.events, special = true, tag = Theme.tag.events },
	}
	local body, props = {}, {}
	for _, j in st.joints do
		local p = st.anim.props[j.name]
		if p then
			table.insert(props, { id = j.name, label = j.name, keys = st.anim.tracks[j.name] or {}, tag = Theme.tag.prop })
			table.insert(props, { id = "@vis:" .. j.name, label = "   look", keys = p.vis, special = true, tag = Theme.tag.prop })
		else
			table.insert(body, { id = j.name, label = j.name, keys = st.anim.tracks[j.name] or {}, tag = Theme.tag.body })
		end
	end
	local out = { { name = "SCENE", lanes = scene }, { name = "BODY", lanes = body } }
	if #props > 0 then
		table.insert(out, { name = "PROPS", lanes = props })
	end
	return out
end

function Timeline:keyDrag(lane, key, gui)
	gui.InputBegan:Connect(function(input)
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
end

function Timeline:eventPill(lane, e, length, st)
	local sel = st.selKey == e
	local c = eventColors[e.kind] or Theme.crimson2
	local pill = new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = c,
		BackgroundTransparency = sel and 0 or 0.25,
		Position = UDim2.new(self:xOf(e.t, length), 0, 0, 1),
		Size = UDim2.fromOffset(0, ROW_H - 2),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = tostring(e.name),
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 12,
		FontFace = Theme.fontBold,
		ZIndex = 3,
	}, {
		Ui.corner(4),
		Ui.padding(5, 0),
		Ui.stroke(sel and Theme.cream or c:Lerp(Color3.new(1, 1, 1), 0.35), sel and 0 or 0.3),
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 0.55),
			}),
		}),
	})
	Ui.hint(pill, string.format("%.2fs  ·  %s %s  ·  drag to move, right click to delete", e.t, e.kind, tostring(e.name)))
	self:keyDrag(lane, e, pill)
	return pill
end

function Timeline:keyDiamond(lane, key, length, st, laneSel)
	local isSel = st.selKey == key
	local isCam = lane.id == "@camera"
	local isVis = lane.id:sub(1, 5) == "@vis:"
	local size = (isSel or laneSel) and 12 or 9
	local color = laneSel and Theme.cream or Theme.creamDim
	if isVis then
		color = Theme.tag.prop
	end
	local d = new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = isSel and Theme.crimson2 or color,
		BackgroundTransparency = (isCam and not isSel) and 1 or 0,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		Position = UDim2.new(self:xOf(key.t, length), 0, 0.5, 0),
		Rotation = key.style == "Constant" and 0 or 45,
		ZIndex = 4,
	}, {
		Ui.corner(2),
		Ui.stroke(isSel and Theme.cream or (isCam and Theme.cream or Color3.new(0, 0, 0)), isSel and 0 or (isCam and 0.1 or 0.5), isSel and 2 or (isCam and 2 or 1)),
	})
	local info
	if isVis then
		info = string.format("scale %g  transparency %g", key.sc, key.tr)
	else
		info = key.style .. " " .. key.dir
	end
	Ui.hint(d, string.format("%.2fs  ·  %s  ·  drag to move, right click to delete", key.t, info))
	self:keyDrag(lane, key, d)
	return d
end

-- line between keys, red when eased on the picked lane
function Timeline:segments(laneFrame, lane, length, laneSel)
	local keys = lane.keys
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		local x0, x1 = self:xOf(a.t, length), self:xOf(b.t, length)
		if x1 < 0 or x0 > 1 then
			continue
		end
		local eased = a.style ~= "Linear" and a.style ~= "Constant"
		new("Frame", {
			BackgroundColor3 = (laneSel and eased) and Theme.crimson2 or Theme.cream,
			BackgroundTransparency = laneSel and (eased and 0.15 or 0.6) or 0.85,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(x0, 0, 0.5, 0),
			Size = UDim2.new(x1 - x0, 0, 0, laneSel and 2 or 1),
			ZIndex = 2,
			Parent = laneFrame,
		})
	end
end

function Timeline:rebuild()
	local st = self.ctx.getState()
	for _, c in self.scroll:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	self.empty.Visible = st.rig == nil
	if not st.rig then
		self.playhead.Visible = false
		for _, c in self.ruler:GetChildren() do
			c:Destroy()
		end
		return
	end
	local length = st.anim.length
	self.view0 = math.clamp(self.view0, 0, math.max(length - self:span(length), 0))
	self:drawRuler(length)

	local order = 0
	for _, group in self:groups(st) do
		order += 1
		local closed = self.collapsed[group.name]
		local gRow = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			BackgroundColor3 = Theme.ink,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -6, 0, ROW_H),
			LayoutOrder = order,
			Parent = self.scroll,
		})
		new("TextLabel", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 14, 0.5, 0),
			Size = UDim2.fromOffset(10, 10),
			Rotation = closed and 0 or 90,
			Text = "▶",
			TextColor3 = Theme.crimson2,
			TextSize = 8,
			FontFace = Theme.fontBold,
			Parent = gRow,
		})
		new("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0, NAME_W - 26, 1, 0),
			Position = UDim2.fromOffset(24, 0),
			Text = group.name,
			TextColor3 = Theme.creamMute,
			TextSize = 12,
			FontFace = Theme.fontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = gRow,
		})
		if closed then
			new("TextLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.new(0, NAME_W - 10, 1, 0),
				Text = tostring(#group.lanes),
				TextColor3 = Theme.creamMute,
				TextSize = 12,
				FontFace = Theme.font,
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = gRow,
			})
		end
		gRow.Activated:Connect(function()
			self.collapsed[group.name] = not self.collapsed[group.name]
			self:rebuild()
		end)
		if closed then
			continue
		end

		for _, lane in group.lanes do
			order += 1
			local selected = st.selJoint == lane.id
			local row = new("Frame", {
				BackgroundColor3 = Theme.crimson2,
				BackgroundTransparency = selected and 0.82 or 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -6, 0, ROW_H),
				LayoutOrder = order,
				Parent = self.scroll,
			})
			new("Frame", {
				BackgroundColor3 = Theme.cream,
				BackgroundTransparency = 0.97,
				BorderSizePixel = 0,
				Position = UDim2.new(0, 0, 1, -1),
				Size = UDim2.new(1, 0, 0, 1),
				Parent = row,
			})
			local nameBtn = new("TextButton", {
				AutoButtonColor = false,
				BackgroundColor3 = Theme.crimson2,
				BackgroundTransparency = selected and 0.55 or 1,
				BorderSizePixel = 0,
				Size = UDim2.new(0, NAME_W, 1, 0),
				Text = lane.label,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = selected and Theme.cream or Theme.creamDim,
				TextSize = 14,
				FontFace = selected and Theme.fontSemi or Theme.font,
				Parent = row,
			}, {
				new("UIPadding", { PaddingLeft = UDim.new(0, 28), PaddingRight = UDim.new(0, 6) }),
				new("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(1, 0.9),
					}),
				}),
			})
			new("Frame", {
				BackgroundColor3 = selected and Theme.crimson2 or lane.tag,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, -17, 0.5, 0),
				Size = UDim2.fromOffset(9, 9),
				Parent = nameBtn,
			}, { Ui.corner(2) })
			if selected then
				new("Frame", {
					BackgroundColor3 = Theme.crimson2,
					BorderSizePixel = 0,
					Size = UDim2.new(0, 2, 1, 0),
					Parent = row,
				})
			end
			if not lane.special then
				nameBtn.Activated:Connect(function()
					self.ctx.selectJoint(lane.id)
				end)
				nameBtn.MouseEnter:Connect(function()
					if st.selJoint ~= lane.id then
						nameBtn.TextColor3 = Theme.cream
					end
				end)
				nameBtn.MouseLeave:Connect(function()
					if st.selJoint ~= lane.id then
						nameBtn.TextColor3 = Theme.creamDim
					end
				end)
			end
			local laneFrame = new("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(NAME_W + 1, 0),
				Size = UDim2.new(1, -NAME_W - 1, 1, 0),
				ClipsDescendants = true,
				Parent = row,
			})
			if lane.id == "@events" then
				for _, e in lane.keys do
					local x = self:xOf(e.t, length)
					if x >= -0.2 and x <= 1 then
						self:eventPill(lane, e, length, st).Parent = laneFrame
					end
				end
			else
				self:segments(laneFrame, lane, length, selected)
				for _, key in lane.keys do
					local x = self:xOf(key.t, length)
					if x >= -0.02 and x <= 1.02 then
						self:keyDiamond(lane, key, length, st, selected).Parent = laneFrame
					end
				end
			end
		end
	end
	self:setPlayhead(st.time, length)
end

return Timeline
