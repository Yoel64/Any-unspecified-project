local Theme = require(script.Parent.Theme)
local CoreGui = game:GetService("CoreGui")

local Gizmo = {}
Gizmo.__index = Gizmo

-- handles sit on an invisible helper so arrows can follow the rig's directions
function Gizmo.new()
	local self = setmetatable({}, Gizmo)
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

	self.arcs = Instance.new("ArcHandles")
	self.arcs.Parent = self.folder
	self.handles = Instance.new("Handles")
	self.handles.Style = Enum.HandlesStyle.Movement
	self.handles.Color3 = Theme.redHint
	self.handles.Parent = self.folder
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

	-- quick tap falls through to whatever limb is behind, hold or drag grabs the handle
	local HOLD, ROT_MIN, MOVE_MIN = 0.2, math.rad(1.5), 0.08
	local function press()
		self.pressAt = os.clock()
	end
	local function ready(amount, min)
		if self.dragging then
			return true
		end
		if not self.pressAt then
			return false
		end
		if math.abs(amount) >= min or os.clock() - self.pressAt >= HOLD then
			self.pressAt = nil
			self:begin(false)
		end
		return self.dragging
	end
	local function lift()
		if self.dragging then
			self:finish()
		elseif self.pressAt then
			local quick = os.clock() - self.pressAt < HOLD
			self.pressAt = nil
			if quick and self.onClickThrough then
				self.onClickThrough()
			end
		end
	end
	self.arcs.MouseButton1Down:Connect(press)
	self.handles.MouseButton1Down:Connect(press)
	self.arcs.MouseButton1Up:Connect(lift)
	self.handles.MouseButton1Up:Connect(lift)
	self.arcs.MouseDrag:Connect(function(axis, angle)
		if not ready(angle, ROT_MIN) then
			return
		end
		if self.snap > 0 then
			local s = math.rad(self.snap)
			angle = math.round(angle / s) * s
		end
		self:rotateBy(self.startAdorn:VectorToWorldSpace(Vector3.FromAxis(axis)), angle)
	end)
	self.handles.MouseDrag:Connect(function(face, dist)
		if not ready(dist, MOVE_MIN) then
			return
		end
		if self.snap > 0 then
			local s = self.snap / 45
			dist = math.round(dist / s) * s
		end
		self:moveBy(self.startAdorn:VectorToWorldSpace(Vector3.FromNormalId(face)) * dist)
	end)
	for _, h in { self.arcs, self.handles, self.sizer } do
		h.MouseEnter:Connect(function()
			self.hovering = true
		end)
		h.MouseLeave:Connect(function()
			self.hovering = false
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

-- moves the helper onto the target, aligned to the rig or the part
function Gizmo:refresh()
	local cf, size = self:targetCF()
	if not cf then
		self.helper.Parent = nil
		self.box.Adornee = nil
		self.arcs.Adornee = nil
		self.handles.Adornee = nil
		self.sizer.Adornee = nil
		self.hovering = false
		return
	end
	if self.space == "Rig" and self.rigRotation then
		cf = CFrame.new(cf.Position) * self.rigRotation()
	end
	self.helper.Size = size
	self.helper.CFrame = cf
	self.helper.Parent = workspace.CurrentCamera
	self.box.Adornee = self.helper
	self.arcs.Adornee = self.mode == "Rotate" and self.helper or nil
	self.handles.Adornee = self.mode == "Move" and self.helper or nil
	self.sizer.Adornee = self.mode == "Resize" and self.joint and self.helper or nil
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
	if not self.moved then
		self:refresh()
		return
	end
	if self.custom then
		self.custom.commit()
	elseif self.onCommit then
		self.onCommit()
	end
end

-- a click with no movement shouldn't key anything
function Gizmo:cancel()
	self.dragging = false
end

function Gizmo:release()
	self:finish()
end

function Gizmo:destroy()
	self.folder:Destroy()
	self.helper:Destroy()
end

return Gizmo
