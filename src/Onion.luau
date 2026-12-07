local AnimData = require(script.Parent.AnimData)
local Rig = require(script.Parent.Rig)

local Onion = {}
Onion.__index = Onion

Onion.palette = {
	Crimson = Color3.fromRGB(170, 30, 45),
	Cream = Color3.fromRGB(241, 233, 219),
	Blue = Color3.fromRGB(70, 140, 255),
	Green = Color3.fromRGB(70, 210, 120),
	Purple = Color3.fromRGB(160, 90, 255),
	Orange = Color3.fromRGB(255, 150, 50),
	White = Color3.new(1, 1, 1),
}
Onion.paletteNames = { "Crimson", "Cream", "Blue", "Green", "Purple", "Orange", "White" }

function Onion.new()
	return setmetatable({
		enabled = false,
		before = 2,
		after = 2,
		step = "Keys",
		beforeColor = Onion.palette.Crimson,
		afterColor = Onion.palette.Blue,
		opacity = 0.75,
		slots = {},
		folder = nil,
	}, Onion)
end

function Onion:clear()
	if self.folder then
		self.folder:Destroy()
	end
	self.folder = nil
	self.slots = {}
end

local function ghostOf(part)
	local g = part:Clone()
	for _, c in g:GetChildren() do
		if not c:IsA("DataModelMesh") then
			c:Destroy()
		end
	end
	g.Anchored = true
	g.CanCollide = false
	g.CanQuery = false
	g.CanTouch = false
	g.CastShadow = false
	g.Material = Enum.Material.SmoothPlastic
	if g:IsA("MeshPart") then
		g.TextureID = ""
	end
	for _, m in g:GetChildren() do
		if m:IsA("SpecialMesh") then
			m.TextureId = ""
		end
	end
	return g
end

-- builds pooled ghost parts once per rig so scrubbing just moves them
function Onion:build(state)
	self:clear()
	if not (self.enabled and state.rig) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "KineticOnion"
	folder.Archivable = false
	self.folder = folder

	local total = self.before + self.after
	for s = 1, total do
		local isBefore = s <= self.before
		local depth = isBefore and (self.before - s + 1) or (s - self.before)
		local count = isBefore and self.before or self.after
		local slot = { before = isBefore, depth = depth, parts = {}, names = {} }
		local fade = self.opacity + (1 - self.opacity) * ((depth - 1) / math.max(count, 1))
		for _, j in state.joints do
			if j.part1.Transparency < 1 then
				local g = ghostOf(j.part1)
				g.Color = isBefore and self.beforeColor or self.afterColor
				g.Transparency = math.min(fade, 0.97)
				g.Parent = folder
				table.insert(slot.parts, g)
				table.insert(slot.names, j.name)
			end
		end
		table.insert(self.slots, slot)
	end
	folder.Parent = workspace.CurrentCamera
end

local function keyTimes(anim)
	local seen, list = {}, {}
	for name, track in anim.tracks do
		if name:sub(1, 1) ~= "@" then
			for _, k in track do
				local r = math.round(k.t * 1000)
				if not seen[r] then
					seen[r] = true
					table.insert(list, k.t)
				end
			end
		end
	end
	table.sort(list)
	return list
end

function Onion:timeFor(slot, state)
	local t = state.time
	if self.step == "Keys" then
		local times = keyTimes(state.anim)
		if slot.before then
			local found = 0
			for i = #times, 1, -1 do
				if times[i] < t - 1e-4 then
					found += 1
					if found == slot.depth then
						return times[i]
					end
				end
			end
		else
			local found = 0
			for _, kt in times do
				if kt > t + 1e-4 then
					found += 1
					if found == slot.depth then
						return kt
					end
				end
			end
		end
		return nil
	end
	local step = tonumber(self.step) or 0.1
	local st = slot.before and t - step * slot.depth or t + step * slot.depth
	if st < -1e-4 or st > state.anim.length + 1e-4 then
		return nil
	end
	return st
end

function Onion:update(state)
	if not self.folder then
		return
	end
	if state.playing then
		self.folder.Parent = nil
		return
	end
	self.folder.Parent = workspace.CurrentCamera
	local rootCF = state.root.CFrame
	local parts, cfs = {}, {}
	for _, slot in self.slots do
		local t = self:timeFor(slot, state)
		local hidden = t == nil
		local world
		if not hidden then
			world = Rig.solveWorld(state.joints, state.root.Name, function(name)
				return AnimData.sample(state.anim.tracks[name], t) or CFrame.identity
			end)
		end
		for i, g in slot.parts do
			table.insert(parts, g)
			-- park hidden ghosts far away instead of reparenting
			table.insert(cfs, hidden and CFrame.new(0, -1e5, 0) or rootCF * world[slot.names[i]])
		end
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

return Onion
