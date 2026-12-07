local CoreGui = game:GetService("CoreGui")
local Theme = require(script.Parent.Theme)

local Gizmo = {}
Gizmo.__index = Gizmo

function Gizmo.new()
	local self = setmetatable({}, Gizmo)
	self.folder = Instance.new("Folder")
	self.folder.Name = "KineticGizmo"
	self.folder.Parent = CoreGui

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

	self.mode = "Rotate"
	self.snap = 0
	self.hovering = false
	self.joint = nil
	self.onChange = nil
	self.onCommit = nil
	self.ikBegin = nil
	self.ikMove = nil

	local start, startPart, startBase
	local function begin()
		local j = self.joint
		if not j then
			return
		end
		start = j.motor.Transform
		startPart = j.part1.CFrame
		startBase = j.motor.Part0.CFrame * j.motor.C0
		if self.mode == "Move" and self.ikBegin then
			self.ikBegin(j)
		end
	end
	local function finish()
		if start and self.onCommit then
			self.onCommit()
		end
		start = nil
	end

	self.release = function()
		finish()
	end
	self.arcs.MouseButton1Down:Connect(begin)
	self.handles.MouseButton1Down:Connect(begin)
	self.arcs.MouseButton1Up:Connect(finish)
	self.handles.MouseButton1Up:Connect(finish)

	self.arcs.MouseDrag:Connect(function(axis, angle)
		local j = self.joint
		if not (j and start) then
			return
		end
		if self.snap > 0 then
			local s = math.rad(self.snap)
			angle = math.round(angle / s) * s
		end
		-- part axis into joint space so it spins around the joint pivot
		local jointAxis = j.motor.C1:VectorToObjectSpace(Vector3.FromAxis(axis))
		j.motor.Transform = start * CFrame.fromAxisAngle(jointAxis, angle)
		if self.onChange then
			self.onChange()
		end
	end)

	self.handles.MouseDrag:Connect(function(face, dist)
		local j = self.joint
		if not (j and start) then
			return
		end
		if self.snap > 0 then
			local s = self.snap / 45
			dist = math.round(dist / s) * s
		end
		local worldDir = startPart:VectorToWorldSpace(Vector3.FromNormalId(face))
		if self.ikMove and self.ikMove(j, worldDir * dist) then
			if self.onChange then
				self.onChange()
			end
			return
		end
		local localDir = startBase:VectorToObjectSpace(worldDir)
		j.motor.Transform = CFrame.new(localDir * dist) * start
		if self.onChange then
			self.onChange()
		end
	end)

	for _, h in { self.arcs, self.handles } do
		h.MouseEnter:Connect(function()
			self.hovering = true
		end)
		h.MouseLeave:Connect(function()
			self.hovering = false
		end)
	end
	return self
end

function Gizmo:set(joint)
	self.joint = joint
	local part = joint and joint.part1
	self.box.Adornee = part
	self.arcs.Adornee = self.mode == "Rotate" and part or nil
	self.handles.Adornee = self.mode == "Move" and part or nil
	if not part then
		self.hovering = false
	end
end

function Gizmo:setMode(mode)
	self.mode = mode
	self:set(self.joint)
end

function Gizmo:destroy()
	self.folder:Destroy()
end

return Gizmo
