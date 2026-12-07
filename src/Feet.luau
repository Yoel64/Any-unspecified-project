local Rig = require(script.Parent.Rig)

local Feet = {}

-- foot defs per rig type. r15 gets the full leg, r6/r7 aims the whole leg
function Feet.list(state)
	local j = state.jointByName
	if j.LeftFoot and j.LeftLowerLeg and j.LeftUpperLeg then
		return {
			{ side = "L", foot = "LeftFoot", lower = "LeftLowerLeg", upper = "LeftUpperLeg" },
			{ side = "R", foot = "RightFoot", lower = "RightLowerLeg", upper = "RightUpperLeg" },
		}
	elseif j["Left Leg"] and j["Right Leg"] then
		return {
			{ side = "L", foot = "Left Leg", single = true },
			{ side = "R", foot = "Right Leg", single = true },
		}
	end
	return {}
end

function Feet.active(anim)
	if anim.ground then
		return true
	end
	for _, e in anim.events do
		if e.kind == "plant" then
			return true
		end
	end
	return false
end

-- latest plant event at or before t for this foot
function Feet.plantAt(anim, foot, t)
	local cur = nil
	for _, e in anim.events do
		if e.t > t + 1e-4 then
			break
		end
		if e.kind == "plant" and e.foot == foot then
			cur = e.on and e or nil
		end
	end
	return cur
end

local function lowestY(cf, size)
	local m = math.huge
	for _, x in { -0.5, 0.5 } do
		for _, z in { -0.5, 0.5 } do
			m = math.min(m, (cf * Vector3.new(size.X * x, -size.Y / 2, size.Z * z)).Y)
		end
	end
	return m
end
Feet.lowestY = lowestY

-- floor height in root space, from the rest pose unless set
function Feet.floor(state)
	if state.anim.floor then
		return state.anim.floor
	end
	local world = Rig.solveWorld(state.joints, state.root.Name, function()
		return CFrame.identity
	end)
	local m = math.huge
	for _, def in Feet.list(state) do
		local j = state.jointByName[def.foot]
		if world[def.foot] then
			m = math.min(m, lowestY(world[def.foot], j.part1.Size))
		end
	end
	return m ~= math.huge and m or 0
end

local function fromTo(a, b)
	if a.Magnitude < 1e-5 or b.Magnitude < 1e-5 then
		return CFrame.identity
	end
	a, b = a.Unit, b.Unit
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-6 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(a:Dot(b), -1, 1)))
end

local function rotateAbout(cf, pivot, rot)
	return CFrame.new(pivot) * rot * CFrame.new(-pivot) * cf
end

-- put a planted foot flat on the floor, keeping where it faces
function Feet.flatten(state, def, footWorld)
	local j = state.jointByName[def.foot]
	local floor = Feet.floor(state)
	if def.single then
		local lift = floor - lowestY(footWorld, j.part1.Size)
		return CFrame.new(0, lift, 0) * footWorld
	end
	local look = footWorld.LookVector * Vector3.new(1, 0, 1)
	look = look.Magnitude > 1e-3 and look.Unit or Vector3.new(0, 0, -1)
	local pos = footWorld.Position
	local flat = CFrame.lookAt(pos, pos + look)
	return flat + Vector3.new(0, floor + j.part1.Size.Y / 2 - pos.Y, 0)
end

-- solves one leg so the foot lands on target (root space), writes into pose
local function solveLeg(state, def, pose, target)
	local J = state.jointByName
	local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
		return pose[n]
	end)
	local foot = J[def.foot]

	if def.single then
		local leg = foot
		local parentWorld = world[leg.parent]
		if not parentWorld then
			return
		end
		local pivot = (parentWorld * leg.c0 * pose[leg.name]).Position
		local tipLocal = Vector3.new(0, -leg.part1.Size.Y / 2, 0)
		local cur = world[leg.name] * tipLocal
		local want = target * tipLocal
		local newWorld = rotateAbout(world[leg.name], pivot, fromTo(cur - pivot, want - pivot))
		pose[leg.name] = (parentWorld * leg.c0):Inverse() * newWorld * leg.c1
		return
	end

	local upper, lower = J[def.upper], J[def.lower]
	local hipFrame = world[upper.parent] and world[upper.parent] * upper.c0
	if not (hipFrame and world[def.upper] and world[def.lower]) then
		return
	end
	local hip = (hipFrame * pose[upper.name]).Position
	local a = (lower.c0.Position - upper.c1.Position).Magnitude
	local b = (foot.c0.Position - lower.c1.Position).Magnitude
	local reach = a + b

	-- if the leg can't reach, tilt the foot up around the toe
	local size = foot.part1.Size
	local toeLocal = Vector3.new(0, -size.Y / 2, -size.Z / 2)
	local toe = target * toeLocal
	local function ankleFor(cf)
		return (cf * foot.c1).Position
	end
	local D = target
	if (ankleFor(D) - hip).Magnitude > reach * 0.999 then
		local axis = target.RightVector
		local best = D
		for deg = 2, 80, 2 do
			local plus = rotateAbout(target, toe, CFrame.fromAxisAngle(axis, math.rad(deg)))
			local minus = rotateAbout(target, toe, CFrame.fromAxisAngle(axis, -math.rad(deg)))
			local dp, dm = (ankleFor(plus) - hip).Magnitude, (ankleFor(minus) - hip).Magnitude
			best = dp < dm and plus or minus
			if math.min(dp, dm) <= reach * 0.999 then
				break
			end
		end
		D = best
	end
	local ankle = ankleFor(D)

	-- two bone ik, knee keeps pointing the way it was posed
	local kneeCur = (world[def.upper] * lower.c0).Position
	local toAnkle = ankle - hip
	local d = math.clamp(toAnkle.Magnitude, 1e-3, reach * 0.999)
	local u = toAnkle.Magnitude > 1e-4 and toAnkle.Unit or Vector3.new(0, -1, 0)
	local cosA = math.clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1)
	local pole = (kneeCur - hip) - u * (kneeCur - hip):Dot(u)
	if pole.Magnitude < 1e-4 then
		pole = (world[upper.parent] or CFrame.identity).LookVector
		pole -= u * pole:Dot(u)
	end
	pole = pole.Magnitude > 1e-4 and pole.Unit or Vector3.new(0, 0, -1)
	local knee = hip + u * (a * cosA) + pole * (a * math.sqrt(1 - cosA * cosA))

	local U = rotateAbout(world[def.upper], hip, fromTo(kneeCur - hip, knee - hip))
	pose[upper.name] = hipFrame:Inverse() * U * upper.c1

	local kneeFrame = U * lower.c0
	local L = U * lower.c0 * pose[lower.name] * lower.c1:Inverse()
	local kneePivot = (kneeFrame * pose[lower.name]).Position
	local ankleCur = (L * foot.c0).Position
	L = rotateAbout(L, kneePivot, fromTo(ankleCur - kneePivot, ankle - kneePivot))
	pose[lower.name] = kneeFrame:Inverse() * L * lower.c1

	local footT = (L * foot.c0):Inverse() * D * foot.c1
	pose[foot.name] = CFrame.new(pose[foot.name].Position) * footT.Rotation
end

-- skip = foot being dragged by hand right now
function Feet.apply(state, pose, t, skip)
	local anim = state.anim
	if not Feet.active(anim) then
		return
	end
	local floor = Feet.floor(state)
	for _, def in Feet.list(state) do
		if def.foot ~= skip then
			local plant = Feet.plantAt(anim, def.foot, t)
			local target
			if plant then
				target = CFrame.new(table.unpack(plant.c))
			elseif anim.ground then
				local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
					return pose[n]
				end)
				local fw = world[def.foot]
				local low = fw and Feet.lowestY(fw, state.jointByName[def.foot].part1.Size)
				if low and low < floor - 1e-3 then
					target = CFrame.new(0, floor - low, 0) * fw
				end
			end
			if target then
				solveLeg(state, def, pose, target)
			end
		end
	end
end

function Feet.footWorld(state, pose, foot)
	local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
		return pose[n]
	end)
	return world[foot]
end

-- see-through plates under each foot
function Feet.drawPlates(state, folder, pose, visible)
	folder:ClearAllChildren()
	if not (visible and state.rig) then
		return
	end
	local floor = Feet.floor(state)
	local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
		return pose[n]
	end)
	for _, def in Feet.list(state) do
		local fw = world[def.foot]
		if fw then
			local size = state.jointByName[def.foot].part1.Size
			local planted = Feet.plantAt(state.anim, def.foot, state.time) ~= nil
			local plate = Instance.new("Part")
			plate.Name = def.side .. "Plate"
			plate.Anchored = true
			plate.CanCollide = false
			plate.CanQuery = false
			plate.CanTouch = false
			plate.CastShadow = false
			plate.Material = Enum.Material.Neon
			plate.Color = planted and Color3.fromRGB(200, 30, 45) or Color3.fromRGB(241, 233, 219)
			plate.Transparency = 0.55
			plate.Size = Vector3.new(size.X + 0.15, 0.04, size.Z + 0.15)
			plate.CFrame = state.root.CFrame * fw * CFrame.new(0, -size.Y / 2 - 0.03, 0)
			plate.Parent = folder
		end
	end
	-- faint floor line so you can see where the ground is
	local ground = Instance.new("Part")
	ground.Name = "Floor"
	ground.Anchored = true
	ground.CanCollide = false
	ground.CanQuery = false
	ground.CastShadow = false
	ground.Material = Enum.Material.ForceField
	ground.Color = Color3.fromRGB(138, 22, 36)
	ground.Transparency = 0.5
	ground.Size = Vector3.new(6, 0.02, 6)
	ground.CFrame = state.root.CFrame * CFrame.new(0, floor - 0.01, 0)
	ground.Parent = folder
end

return Feet
