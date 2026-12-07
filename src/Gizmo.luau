local Theme = require(script.Parent.Theme)
local CoreGui = game:GetService("CoreGui")

local Gizmo = {}
Gizmo.__index = Gizmo

-- crimson shades so the axes still read apart, arrows all use the old red
local AXES = {
	{ dir = Vector3.xAxis, color = Color3.fromRGB(205, 64, 82) },
	{ dir = Vector3.yAxis, color = Color3.fromRGB(150, 28, 46) },
	{ dir = Vector3.zAxis, color = Color3.fromRGB(232, 120, 128) },
}
local GHOST = 0.96 -- see-through copy on top so hidden handles stay grabbable
local HOLD, PIXELS = 0.2, 4 -- tap vs grab
local WHITE = Color3.new(1, 1, 1)

-- cframe at pos with its Z axis along dir (cones, cylinders and rings all face Z)
local function facing(pos, dir)
	local up = math.abs(dir.Y) > 0.99 and Vector3.zAxis or Vector3.yAxis
	return CFrame.lookAt(pos, pos + dir, up)
end

local function planeHit(ray, point, normal)
	local denom = ray.Direction:Dot(normal)
	if math.abs(denom) < 1e-4 then
		return nil
	end
	local t = (point - ray.Origin):Dot(normal) / denom
	return t > 0 and ray.Origin + ray.Direction * t or nil
end

-- how far along the axis line the mouse ray passes closest
local function axisParam(ray, origin, dir)
	local w = origin - ray.Origin
	local b = dir:Dot(ray.Direction)
	local denom = 1 - b * b
	if denom < 1e-4 then
		return nil
	end
	return (b * ray.Direction:Dot(w) - dir:Dot(w)) / denom
end

-- arrows / rings are drawn by us so they sit on top of the rig and stay grabbable
function Gizmo.new(mouse)
	local self = setmetatable({}, Gizmo)
	self.mouse = mouse
	self.folder = Instance.new("Folder")
	self.folder.Name = "KineticGizmo"
	self.folder.Parent = CoreGui

	self.helper = Instance.new("Part")
	self.helper.Name = "KineticHandle"
	self.helper.Anchored = true
	self.helper.CanCollide = false
	self.helper.CanQuery = false
	self.helper.CanTouch = false
	self.helper.Transparency = 1
	self.helper.Archivable = false

	self.box = Instance.new("SelectionBox")
	self.box.Color3 = Theme.crimson
	self.box.LineThickness = 0.025
	self.box.SurfaceTransparency = 0.9
	self.box.SurfaceColor3 = Theme.crimson
	self.box.Parent = self.folder

	-- resize stays on roblox handles, props only
	self.sizer = Instance.new("Handles")
	self.sizer.Style = Enum.HandlesStyle.Resize
	self.sizer.Color3 = Theme.cream
	self.sizer.Parent = self.folder

	self.mode = "Rotate"
	self.space = "Rig"
	self.snap = 0
	self.hovering = false
	self.joint = nil
	self.custom = nil
	self.dragging = false

	-- set by the plugin
	self.frames = nil -- function(joint) -> base world (parent * c0), part world
	self.rigRotation = nil
	self.onChange = nil
	self.onCommit = nil
	self.onBegin = nil
	self.ikBegin = nil
	self.ikMove = nil
	self.onClickThrough = nil -- quick tap on a handle, pick what's behind it
	self.resizeBegin = nil -- function(joint) -> true if it can be resized
	self.resizeMove = nil -- function(dist)
	self.resizeCommit = nil

	self.handles = {}
	local terrain = workspace.Terrain
	-- each piece: normal one that hides behind parts, plus an almost invisible twin on top for clicking
	local function adorn(class, color)
		local pair = {}
		for i, onTop in { false, true } do
			local a = Instance.new(class)
			a.AlwaysOnTop = onTop
			a.ZIndex = onTop and 4 or 1
			a.Archivable = false
			a.Color3 = color
			a.Transparency = onTop and GHOST or 0
			a.Adornee = terrain
			a.Visible = false
			a.Parent = self.folder
			pair[i] = a
		end
		return pair
	end
	local function handle(kind, axis, sign, color, parts)
		local h = { kind = kind, axis = axis, sign = sign, color = color, parts = parts, over = 0 }
		local function hovered()
			local any = false
			for _, o in self.handles do
				if o.over > 0 then
					any = true
				end
			end
			self.hovering = any
		end
		for _, pair in parts do
			for _, a in pair do
				-- counts so moving between the twins doesn't flicker
				a.MouseEnter:Connect(function()
					h.over += 1
					self.hover = h
					hovered()
					self:paint()
				end)
				a.MouseLeave:Connect(function()
					h.over = math.max(h.over - 1, 0)
					if h.over == 0 and self.hover == h then
						self.hover = nil
					end
					hovered()
					self:paint()
				end)
				a.MouseButton1Down:Connect(function()
					self:press(h)
				end)
				a.MouseButton1Up:Connect(function()
					self:release()
				end)
			end
		end
		table.insert(self.handles, h)
		return h
	end
	for i, ax in AXES do
		for _, sign in { 1, -1 } do
			handle("move", i, sign, Theme.redHint, {
				adorn("CylinderHandleAdornment", Theme.redHint),
				adorn("ConeHandleAdornment", Theme.redHint),
			})
		end
		local ring = adorn("CylinderHandleAdornment", ax.color)
		handle("rotate", i, 1, ax.color, { ring })
	end
	handle("free", 0, 1, Theme.cream, { adorn("BoxHandleAdornment", Theme.cream) })

	self.sizer.MouseButton1Down:Connect(function()
		self.resizing = self.joint ~= nil and self.resizeBegin ~= nil and self.resizeBegin(self.joint) == true
	end)
	self.sizer.MouseDrag:Connect(function(_, dist)
		if self.resizing then
			self.resizeMove(dist)
		end
	end)
	self.sizer.MouseButton1Up:Connect(function()
		if self.resizing then
			self.resizing = false
			self.resizeCommit()
			self:refresh()
		end
	end)
	self.sizer.MouseEnter:Connect(function()
		self.hovering = true
	end)
	self.sizer.MouseLeave:Connect(function()
		self.hovering = false
	end)

	if mouse then
		mouse.Move:Connect(function()
			self:track()
		end)
	end
	return self
end

function Gizmo:targetCF()
	if self.custom then
		return self.custom.part.CFrame, self.custom.part.Size
	end
	local j = self.joint
	if not j then
		return nil
	end
	local _, partWorld = self.frames(j)
	return partWorld, j.part1.Size
end

function Gizmo:showHandles(kind)
	for _, h in self.handles do
		local on = kind ~= nil and (h.kind == kind or (kind == "move" and h.kind == "free"))
		for _, pair in h.parts do
			pair[1].Visible = on
			pair[2].Visible = on
		end
		if not on then
			h.over = 0
			if self.hover == h then
				self.hover = nil
			end
		end
	end
	self.hovering = self.hover ~= nil
end

function Gizmo:paint()
	local active = self.drag and self.drag.h
	for _, h in self.handles do
		local lit = h == self.hover or h == active
		local faded = active ~= nil and h ~= active
		local color = lit and h.color:Lerp(WHITE, 0.45) or h.color
		for _, pair in h.parts do
			pair[1].Color3 = color
			pair[1].Transparency = faded and 0.85 or (h.kind == "rotate" and 0.1 or 0)
			pair[2].Color3 = color
			pair[2].Transparency = faded and 1 or (lit and 0.8 or GHOST)
		end
	end
end

-- sizes / places every handle around self.origin, scaled to the part like roblox's own
local function both(pair, prop, value)
	pair[1][prop] = value
	pair[2][prop] = value
end

function Gizmo:layout(size)
	local o, rot = self.origin, self.rot
	local u = math.max(size.X, size.Y, size.Z) * 0.55 + 0.35
	self.unit = u
	for _, h in self.handles do
		if h.kind == "move" then
			local d = rot:VectorToWorldSpace(AXES[h.axis].dir) * h.sign
			local shaft, tip = h.parts[1], h.parts[2]
			both(shaft, "Height", u * 0.7)
			both(shaft, "Radius", u * 0.022)
			both(shaft, "CFrame", facing(o + d * u * 0.55, d))
			both(tip, "Height", u * 0.24)
			both(tip, "Radius", u * 0.07)
			both(tip, "CFrame", facing(o + d * u * 0.9, d))
		elseif h.kind == "rotate" then
			local ring = h.parts[1]
			both(ring, "Radius", u)
			both(ring, "InnerRadius", u * 0.965)
			both(ring, "Height", u * 0.015)
			both(ring, "CFrame", facing(o, rot:VectorToWorldSpace(AXES[h.axis].dir)))
		else
			local cube = h.parts[1]
			both(cube, "Size", Vector3.one * u * 0.13)
			both(cube, "CFrame", CFrame.new(o) * rot)
		end
	end
end

-- moves the helper onto the target, aligned to the rig or the part
function Gizmo:refresh()
	local cf, size = self:targetCF()
	if not cf then
		self.helper.Parent = nil
		self.box.Adornee = nil
		self.sizer.Adornee = nil
		self.origin = nil
		self:showHandles(nil)
		return
	end
	if self.space == "Rig" and self.rigRotation then
		cf = CFrame.new(cf.Position) * self.rigRotation()
	end
	self.helper.Size = size
	self.helper.CFrame = cf
	self.helper.Parent = workspace.CurrentCamera
	-- outline hugs the real part so it turns with it
	self.box.Adornee = self.custom and self.custom.part or self.joint.part1
	self.sizer.Adornee = self.mode == "Resize" and self.joint and self.helper or nil

	-- rotation spins around the joint, so the rings sit there
	local origin = cf.Position
	if self.mode == "Rotate" and self.joint then
		local base = self.frames(self.joint)
		origin = (base * self.joint.pose).Position
	end
	self.origin = origin
	self.rot = cf.Rotation
	self:layout(size)
	if self.mode == "Rotate" then
		self:showHandles("rotate")
	elseif self.mode == "Move" then
		self:showHandles("move")
	else
		self:showHandles(nil)
	end
	self:paint()
end

function Gizmo:set(joint)
	self.custom = nil
	self.joint = joint
	self:refresh()
end

-- drag something that isn't a joint (foot plates). handlers: part, begin, move, rotate, commit
function Gizmo:setCustom(handlers)
	self.joint = nil
	self.custom = handlers
	self:refresh()
end

function Gizmo:setMode(mode)
	self.mode = mode
	self:refresh()
end

function Gizmo:setSpace(space)
	self.space = space
	self:refresh()
end

-- press on a handle: wait to see if it's a tap or a grab
function Gizmo:press(h)
	if self.dragging or not self.origin then
		return
	end
	local m = self.mouse
	local ray = m.UnitRay
	local o = self.origin
	local p = { h = h, kind = h.kind, x = m.X, y = m.Y, at = os.clock(), o = o }
	if h.kind == "move" then
		p.dir = self.rot:VectorToWorldSpace(AXES[h.axis].dir) * h.sign
		p.t0 = axisParam(ray, o, p.dir) or 0
	elseif h.kind == "free" then
		p.n = workspace.CurrentCamera.CFrame.LookVector
		p.s0 = planeHit(ray, o, p.n)
	else
		p.n = self.rot:VectorToWorldSpace(AXES[h.axis].dir)
		p.total = 0
		-- ring seen edge-on, fall back to sideways mouse movement
		if math.abs(ray.Direction:Dot(p.n)) > 0.12 then
			local hit = planeHit(ray, o, p.n)
			p.last = hit and hit - o
		end
		p.x0 = m.X
	end
	self.pending = p
end

function Gizmo:track()
	local m = self.mouse
	local p = self.pending
	if p then
		local far = math.abs(m.X - p.x) + math.abs(m.Y - p.y) >= PIXELS
		if not far and os.clock() - p.at < HOLD then
			return
		end
		self.pending = nil
		self:begin(false)
		if not self.dragging then
			return
		end
		self.drag = p
		self:paint()
	end
	local d = self.drag
	if not (d and self.dragging) then
		return
	end
	local ray = m.UnitRay
	if d.kind == "move" then
		local t = axisParam(ray, d.o, d.dir)
		if not t then
			return
		end
		local dist = t - d.t0
		if self.snap > 0 then
			local s = self.snap / 45
			dist = math.round(dist / s) * s
		end
		self:moveBy(d.dir * dist)
	elseif d.kind == "free" then
		local hit = d.s0 and planeHit(ray, d.o, d.n)
		if hit then
			self:moveBy(hit - d.s0)
		end
	else
		local angle
		if d.last then
			local hit = planeHit(ray, d.o, d.n)
			if not hit then
				return
			end
			local v = hit - d.o
			if v.Magnitude < 1e-3 then
				return
			end
			d.total += math.atan2(d.n:Dot(d.last:Cross(v)), d.last:Dot(v))
			d.last = v
			angle = d.total
		else
			angle = (m.X - d.x0) * 0.012
		end
		if self.snap > 0 then
			local s = math.rad(self.snap)
			angle = math.round(angle / s) * s
		end
		self:rotateBy(d.n, angle)
	end
end

function Gizmo:begin(free)
	if not (self.custom or self.joint) then
		return
	end
	self.startAdorn = self.helper.CFrame
	self.dragging = true
	self.moved = false
	if self.custom then
		self.custom.begin()
		return
	end
	local j = self.joint
	self.start = j.pose
	self.startBase = self.frames(j)
	if self.onBegin then
		self.onBegin(j)
	end
	if self.ikBegin then
		self.ikBegin(j, free)
	end
end

function Gizmo:changed()
	if self.onChange then
		self.onChange()
	end
	self:refresh()
end

function Gizmo:moveBy(delta)
	if not self.dragging then
		return
	end
	self.moved = self.moved or delta.Magnitude > 0
	if self.custom then
		self.custom.move(delta)
		self:refresh()
		return
	end
	local j = self.joint
	if not (self.ikMove and self.ikMove(j, delta)) then
		j.pose = CFrame.new(self.startBase:VectorToObjectSpace(delta)) * self.start
	end
	self:changed()
end

function Gizmo:rotateBy(worldAxis, angle)
	if not self.dragging then
		return
	end
	self.moved = self.moved or angle ~= 0
	if self.custom then
		self.custom.rotate(worldAxis, angle)
		self:refresh()
		return
	end
	local frame = self.startBase * self.start
	self.joint.pose = self.start * CFrame.fromAxisAngle(frame:VectorToObjectSpace(worldAxis), angle)
	self:changed()
end

function Gizmo:finish()
	if not self.dragging then
		return
	end
	self.dragging = false
	self.drag = nil
	if not self.moved then
		self:refresh()
		return
	end
	if self.custom then
		self.custom.commit()
	elseif self.onCommit then
		self.onCommit()
	end
	self:refresh()
end

-- a click with no movement shouldn't key anything
function Gizmo:cancel()
	self.dragging = false
	self.drag = nil
	self:paint()
end

-- mouse up anywhere: end the drag, or treat a quick tap as a click on what's behind
function Gizmo:release()
	local p = self.pending
	self.pending = nil
	if self.dragging then
		self:finish()
	elseif p and os.clock() - p.at < HOLD and self.onClickThrough then
		self.onClickThrough()
	end
end

function Gizmo:destroy()
	self.folder:Destroy()
	self.helper:Destroy()
end

return Gizmo
