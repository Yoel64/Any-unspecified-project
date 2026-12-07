local AnimData = require(script.Parent.AnimData)
local Rig = require(script.Parent.Rig)
local Feet = require(script.Parent.Feet)

local Props = {}

Props.targets = { "Right Hand", "Left Hand", "Torso", "Head", "None" }

-- r15 vs r6 part names
function Props.partFor(state, target)
	local r15 = state.jointByName["RightHand"] ~= nil
	local map = r15 and { ["Right Hand"] = "RightHand", ["Left Hand"] = "LeftHand", Torso = "UpperTorso", Head = "Head" }
		or { ["Right Hand"] = "Right Arm", ["Left Hand"] = "Left Arm", Torso = "Torso", Head = "Head" }
	local name = map[target]
	return name and state.jointByName[name] and name or nil
end

-- latest attach event at or before t wins
function Props.attachedAt(anim, name, t)
	local to = nil
	for _, e in anim.events do
		if e.t > t + 1e-4 then
			break
		end
		if e.kind == "attach" and e.prop == name then
			to = e.to ~= "" and e.to or nil
		end
	end
	return to
end

-- full pose at t, attached props follow their part
function Props.poseAt(state, t)
	local anim = state.anim
	local pose = {}
	for _, j in state.joints do
		pose[j.name] = AnimData.sample(anim.tracks[j.name], t) or CFrame.identity
	end
	Feet.apply(state, pose, t)
	if next(anim.props) == nil then
		return pose
	end
	local world
	for _, j in state.joints do
		local prop = anim.props[j.name]
		local to = prop and Props.attachedAt(anim, j.name, t)
		if to then
			world = world or Rig.solveWorld(state.joints, state.root.Name, function(n)
				return pose[n]
			end)
			local parentWorld = world[j.parent]
			if parentWorld and world[to] then
				pose[j.name] = (parentWorld * j.c0):Inverse() * world[to] * prop.grip * j.c1
			end
		end
	end
	return pose
end

function Props.sampleLook(prop, t)
	local a, b, w = AnimData.segment(prop.vis, t)
	if not a then
		return 1, 0
	end
	return a.sc + (b.sc - a.sc) * w, a.tr + (b.tr - a.tr) * w
end

function Props.modelOf(state, name)
	local j = state.jointByName[name]
	return j and j.part1:FindFirstAncestorWhichIsA("Model")
end

local function setLook(model, sc, tr)
	if model == nil or model:GetAttribute("KineticProp") == nil then
		return
	end
	if math.abs(model:GetScale() - sc) > 1e-3 then
		model:ScaleTo(math.max(sc, 0.01))
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local base = part:GetAttribute("KineticBaseT") or 0
			part.Transparency = base + (1 - base) * tr
		end
	end
end

-- live preview while dragging the resize handles
function Props.previewLook(state, name, sc, tr)
	setLook(Props.modelOf(state, name), sc, tr)
end

function Props.applyLook(state, t)
	for name, prop in state.anim.props do
		if #prop.vis > 0 then
			setLook(Props.modelOf(state, name), Props.sampleLook(prop, t))
		end
	end
end

function Props.resetLook(state)
	for name in state.anim.props do
		setLook(Props.modelOf(state, name), 1, 0)
	end
end

local function gripC0(hand, left)
	local att = hand:FindFirstChild(left and "LeftGripAttachment" or "RightGripAttachment")
	if att then
		return att.CFrame
	end
	return CFrame.new(0, -1, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0)
end

local function uniqueName(state, base)
	base = base:gsub("[^%w_]", "")
	if base == "" then
		base = "Prop"
	end
	local name, n = base, 1
	while state.jointByName[name] or state.rig:FindFirstChild(name, true) do
		n += 1
		name = base .. n
	end
	return name
end

-- clones a tool / model / part into the rig as an animatable prop
function Props.create(state, source, targetPart)
	local rig = state.rig
	local root = state.root
	local clone = source:Clone()
	local tool = clone:IsA("Tool") and clone or nil
	local model
	if clone:IsA("Model") then
		model = clone
	else
		model = Instance.new("Model")
		model.Name = clone.Name
		if tool then
			for _, c in tool:GetChildren() do
				c.Parent = model
			end
			tool:Destroy()
		else
			clone.Parent = model
		end
	end

	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") then
			d:Destroy()
		end
	end
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		model:Destroy()
		return nil, "that has no parts"
	end

	local main = (tool and model:FindFirstChild("Handle")) or (model:IsA("Model") and model.PrimaryPart) or parts[1]
	local name = uniqueName(state, source.Name)
	main.Name = name
	model.Name = name .. "_Prop"
	model.PrimaryPart = main
	model:SetAttribute("KineticProp", name)

	for _, part in parts do
		part:SetAttribute("KineticBaseT", part.Transparency)
		part.Anchored = false
		part.CanCollide = false
		part.Massless = true
		if part ~= main then
			local w = Instance.new("WeldConstraint")
			w.Part0 = main
			w.Part1 = part
			w.Parent = part
		end
	end

	local hand = targetPart and rig:FindFirstChild(targetPart, true)
	local grip
	if hand then
		if tool then
			grip = gripC0(hand, targetPart:find("Left") ~= nil) * source.Grip:Inverse()
		else
			grip = CFrame.new(0, -hand.Size.Y / 2, 0)
		end
		model:PivotTo(hand.CFrame * grip)
	else
		grip = CFrame.identity
		model:PivotTo(root.CFrame * CFrame.new(0, 0, -3))
	end

	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = root
	m.Part1 = main
	m.C0 = root.CFrame:ToObjectSpace(main.CFrame)
	m.Parent = root
	model.Parent = rig

	state.anim.props[name] = { grip = grip, model = model.Name, vis = {} }
	if hand then
		AnimData.addEvent(state.anim, { t = 0, kind = "attach", prop = name, to = targetPart, name = "attach " .. name })
	end
	return name
end

function Props.remove(state, name)
	local model = Props.modelOf(state, name)
	local j = state.jointByName[name]
	if j then
		j.motor:Destroy()
	end
	if model and model:GetAttribute("KineticProp") then
		model:Destroy()
	end
	state.anim.props[name] = nil
	state.anim.tracks[name] = nil
	for i = #state.anim.events, 1, -1 do
		if state.anim.events[i].prop == name then
			table.remove(state.anim.events, i)
		end
	end
end

-- props get exported in their rest look
function Props.exportInfo(state)
	local list = {}
	for name, prop in state.anim.props do
		local j = state.jointByName[name]
		if j then
			local vis = {}
			for _, k in prop.vis do
				table.insert(vis, { t = k.t, sc = k.sc, tr = k.tr, s = k.style, d = k.dir })
			end
			table.insert(list, { name = name, model = prop.model, c0 = { j.c0:GetComponents() }, vis = vis })
		end
	end
	return list
end

return Props
