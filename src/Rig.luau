local Players = game:GetService("Players")
local StudioService = game:GetService("StudioService")

local Rig = {}

Rig.spawnKinds = { "R6", "R15", "R7", "My Avatar (R6)", "My Avatar (R15)" }

function Rig.isRig(model)
	return model:IsA("Model")
		and (model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildOfClass("AnimationController")) ~= nil
		and model:FindFirstChildWhichIsA("Motor6D", true) ~= nil
end

function Rig.find(inst)
	while inst and inst ~= workspace do
		if inst:IsA("Model") and Rig.isRig(inst) then
			return inst
		end
		inst = inst.Parent
	end
	return nil
end

function Rig.rootPart(model)
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	-- part that drives others but is never driven
	local driven = {}
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Part1 then
			driven[m.Part1] = true
		end
	end
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Part0 and not driven[m.Part0] then
			return m.Part0
		end
	end
	return nil
end

-- motors in parent-first order
function Rig.getJoints(model)
	local root = Rig.rootPart(model)
	local children = {}
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Part0 and m.Part1 and m.Part1:IsDescendantOf(model) then
			children[m.Part0] = children[m.Part0] or {}
			table.insert(children[m.Part0], m)
		end
	end
	local list, queue, seen = {}, { root }, { [root] = true }
	local head = 1
	while head <= #queue do
		local part = queue[head]
		head += 1
		for _, m in children[part] or {} do
			if not seen[m.Part1] then
				seen[m.Part1] = true
				table.insert(list, {
					name = m.Part1.Name,
					parent = part.Name,
					motor = m,
					c0 = m.C0,
					c1 = m.C1,
					part1 = m.Part1,
				})
				table.insert(queue, m.Part1)
			end
		end
	end
	return list, root
end

-- world cframes relative to root, used for retargeting
function Rig.solveWorld(joints, rootName, getTransform)
	local world = { [rootName] = CFrame.identity }
	for _, j in joints do
		local p0 = world[j.parent]
		if p0 then
			world[j.name] = p0 * j.c0 * getTransform(j.name) * j.c1:Inverse()
		end
	end
	return world
end

local function placeInView(model)
	local cam = workspace.CurrentCamera
	local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
	local pos = cam.CFrame.Position + look * 12
	local hit = workspace:Raycast(pos + Vector3.new(0, 50, 0), Vector3.new(0, -500, 0))
	local _, size = model:GetBoundingBox()
	local y = hit and hit.Position.Y + size.Y / 2 or pos.Y
	model:PivotTo(CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(cam.CFrame.Position.X, y, cam.CFrame.Position.Z)))
end

-- split r6 torso from the legs with an invisible hips part
local function toR7(model)
	local hrp = model.HumanoidRootPart
	local torso = model.Torso
	local rootJoint = hrp:FindFirstChild("RootJoint")
	local hips = Instance.new("Part")
	hips.Name = "Hips"
	hips.Size = Vector3.new(1.6, 0.2, 0.8)
	hips.Transparency = 1
	hips.CanCollide = false
	hips.CanQuery = false
	hips.Massless = true
	hips.CFrame = torso.CFrame * CFrame.new(0, -1, 0)
	hips.Parent = model

	rootJoint.Part1 = hips
	rootJoint.C0 = hrp.CFrame:ToObjectSpace(hips.CFrame)
	rootJoint.C1 = CFrame.identity

	local waist = Instance.new("Motor6D")
	waist.Name = "Waist"
	waist.Part0 = hips
	waist.Part1 = torso
	waist.C0 = CFrame.identity
	waist.C1 = torso.CFrame:ToObjectSpace(hips.CFrame)
	waist.Parent = hips

	for _, name in { "Left Hip", "Right Hip" } do
		local hip = torso:FindFirstChild(name)
		if hip then
			hip.C0 = hips.CFrame:ToObjectSpace(torso.CFrame * hip.C0)
			hip.Part0 = hips
			hip.Parent = hips
		end
	end
	model:SetAttribute("KineticRig", "R7")
end

function Rig.spawn(kind)
	local desc = Instance.new("HumanoidDescription")
	if kind:find("Avatar") then
		local ok, result = pcall(function()
			return Players:GetHumanoidDescriptionFromUserId(StudioService:GetUserId())
		end)
		if ok and result then
			desc = result
		else
			warn("[kinetic] couldn't load your avatar, using default")
		end
	end
	local rigType = (kind == "R15" or kind == "My Avatar (R15)") and Enum.HumanoidRigType.R15 or Enum.HumanoidRigType.R6
	local model = Players:CreateHumanoidModelFromDescription(desc, rigType)
	model.Name = "Kinetic_" .. kind:gsub("[^%w]", "")
	model.HumanoidRootPart.Anchored = true
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum and not hum:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = hum
	end
	if kind == "R7" then
		toR7(model)
	end
	model:SetAttribute("KineticRig", model:GetAttribute("KineticRig") or (rigType == Enum.HumanoidRigType.R15 and "R15" or "R6"))
	placeInView(model)
	model.Parent = workspace
	return model
end

local r6Cache
function Rig.r6Spec()
	if not r6Cache then
		local model = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
		local joints, root = Rig.getJoints(model)
		for _, j in joints do
			j.motor = nil
			j.part1 = nil
		end
		r6Cache = { joints = joints, rootName = root.Name }
		model:Destroy()
	end
	return r6Cache
end

-- turn parts/models into a rig that plays as a normal roblox animation
function Rig.makeAnimatable(items)
	local model
	if #items == 1 and items[1]:IsA("Model") then
		model = items[1]
	else
		model = Instance.new("Model")
		model.Name = "KineticProp"
		model.Parent = items[1].Parent
		for _, item in items do
			item.Parent = model
		end
	end

	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return nil
	end

	local root = Instance.new("Part")
	root.Name = "KineticRoot"
	root.Size = Vector3.new(0.5, 0.5, 0.5)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.Anchored = true
	root.CFrame = model:GetPivot()
	root.Parent = model
	model.PrimaryPart = root

	local used = {}
	for _, part in parts do
		-- unique names so each part gets its own track
		local base, name, n = part.Name, part.Name, 1
		while used[name] do
			n += 1
			name = base .. n
		end
		used[name] = true
		part.Name = name

		for _, w in part:GetChildren() do
			if w:IsA("Weld") or w:IsA("WeldConstraint") or w:IsA("Motor6D") then
				w:Destroy()
			end
		end
		part.Anchored = false
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = root
		m.Part1 = part
		m.C0 = root.CFrame:ToObjectSpace(part.CFrame)
		m.Parent = root
	end

	if not model:FindFirstChildOfClass("AnimationController") then
		local ctrl = Instance.new("AnimationController")
		Instance.new("Animator").Parent = ctrl
		ctrl.Parent = model
	end
	model:SetAttribute("KineticRig", "Prop")
	return model
end

return Rig
