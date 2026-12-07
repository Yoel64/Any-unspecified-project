local Players = game:GetService("Players")
local StudioService = game:GetService("StudioService")

local Rig = {}

local GRID = "rbxassetid://12796647774"
local RIG_COLOR = Color3.fromRGB(116, 116, 122) -- rig colour here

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
				-- rest c0, the live one holds the pose while editing
				local base = m:GetAttribute("KineticC0")
				table.insert(list, {
					name = m.Part1.Name,
					parent = part.Name,
					motor = m,
					c0 = typeof(base) == "CFrame" and base or m.C0,
					pose = CFrame.identity,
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

-- lands on whatever the camera is aiming at, upright, feet on the surface
local function placeInView(model)
	local cam = workspace.CurrentCamera
	local camCF = cam.CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { cam }

	local spot
	local hit = workspace:Raycast(camCF.Position, camCF.LookVector * 120, params)
	if hit and hit.Normal.Y > 0.5 then
		spot = hit.Position
	else
		local flat = camCF.LookVector * Vector3.new(1, 0, 1)
		flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
		local ahead = camCF.Position + flat * 12
		local down = workspace:Raycast(ahead + Vector3.new(0, 20, 0), Vector3.new(0, -500, 0), params)
		spot = down and down.Position or ahead
	end

	model:PivotTo(CFrame.new(spot))
	local box, size = model:GetBoundingBox()
	local bottom = box.Position.Y - size.Y / 2
	model:PivotTo(model:GetPivot() + Vector3.new(0, spot.Y - bottom, 0))
end

-- texture objects only, putting the grid in a mesh texture makes it see-through
local function addGrid(part)
	for _, face in Enum.NormalId:GetEnumItems() do
		local tex = Instance.new("Texture")
		tex.Name = "KineticGrid"
		tex.Texture = GRID
		tex.Face = face
		tex.StudsPerTileU = 1
		tex.StudsPerTileV = 1
		tex.Parent = part
	end
end

-- r6 head stays round: no grid (meshes can't draw it), just matte in the grid's overall colour
local HEAD_COLOR = Color3.fromRGB(88, 92, 104) -- head colour here
local HEAD_SIZE = Vector3.new(2, 1, 1)
local function roundHead(model)
	local head = model:FindFirstChild("Head")
	if not (head and head:IsA("Part")) then
		return
	end
	for _, t in head:GetChildren() do
		if t.Name == "KineticGrid" then
			t:Destroy()
		end
	end
	-- undo the block head an older build made
	if not head:FindFirstChildOfClass("SpecialMesh") then
		local scale = HEAD_SIZE / head.Size
		for _, m in model:GetDescendants() do
			if m:IsA("Motor6D") and m.Part1 == head then
				m.C1 = CFrame.new(m.C1.Position * scale) * m.C1.Rotation
			end
		end
		head.Size = HEAD_SIZE
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Head
		mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
		mesh.Parent = head
	end
	head.Color = HEAD_COLOR
	head.Material = Enum.Material.SmoothPlastic
	head.Reflectance = 0
end

-- baseplate look: grey parts with the grid on every face
local function gridSkin(model)
	local bodyColors = model:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		bodyColors:Destroy()
	end
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part.Transparency >= 1 then
			continue
		end
		part.Color = RIG_COLOR
		part.Material = Enum.Material.SmoothPlastic
		addGrid(part)
	end
	roundHead(model)
end

-- older kinetic rigs had the grid in the mesh texture (invisible head), fix those
function Rig.repairSkin(model)
	for _, d in model:GetDescendants() do
		local part
		if d:IsA("SpecialMesh") and d.TextureId == GRID then
			d.TextureId = ""
			part = d.Parent
		elseif d:IsA("MeshPart") and d.TextureID == GRID then
			d.TextureID = ""
			part = d
		end
		if part and part:IsA("BasePart") and not part:FindFirstChild("KineticGrid") then
			addGrid(part)
		end
	end
	if model:FindFirstChild("KineticGrid", true) then
		roundHead(model)
	end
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
	if not kind:find("Avatar") then
		gridSkin(model)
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
