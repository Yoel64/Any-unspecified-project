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
		if self.custom then
			startPart = self.custom.part.CFrame
			start = true
			self.custom.begin()
			return
		end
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
		if start and self.custom then
			self.custom.commit()
		elseif start and self.onCommit then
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
		if self.snap > 0 then
			local s = math.rad(self.snap)
			angle = math.round(angle / s) * s
		end
		if self.custom and start then
			self.custom.rotate(startPart:VectorToWorldSpace(Vector3.FromAxis(axis)), angle)
			return
		end
		local j = self.joint
		if not (j and start) then
			return
		end
		-- part axis into joint space so it spins around the joint pivot
		local jointAxis = j.motor.C1:VectorToObjectSpace(Vector3.FromAxis(axis))
		j.motor.Transform = start * CFrame.fromAxisAngle(jointAxis, angle)
		if self.onChange then
			self.onChange()
		end
	end)

	self.handles.MouseDrag:Connect(function(face, dist)
		if self.snap > 0 then
			local s = self.snap / 45
			dist = math.round(dist / s) * s
		end
		if self.custom and start then
			self.custom.move(startPart:VectorToWorldSpace(Vector3.FromNormalId(face)) * dist)
			return
		end
		local j = self.joint
		if not (j and start) then
			return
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
	self.custom = nil
	self.joint = joint
	self:adorn(joint and joint.part1)
end

-- drag something that isn't a joint (foot plates). handlers: part, begin, move, rotate, commit
function Gizmo:setCustom(handlers)
	self.joint = nil
	self.custom = handlers
	self:adorn(handlers.part)
end

function Gizmo:adorn(part)
	self.box.Adornee = part
	self.arcs.Adornee = self.mode == "Rotate" and part or nil
	self.handles.Adornee = self.mode == "Move" and part or nil
	if not part then
		self.hovering = false
	end
end

function Gizmo:setMode(mode)
	self.mode = mode
	self:adorn(self.custom and self.custom.part or (self.joint and self.joint.part1))
end

function Gizmo:destroy()
	self.folder:Destroy()
end

return Gizmo
