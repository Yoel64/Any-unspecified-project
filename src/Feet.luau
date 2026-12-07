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

-- foot = plate * offset. sink pushes the foot down through its plate
function Feet.offset(state, def)
	local size = state.jointByName[def.foot].part1.Size
	return CFrame.new(0, size.Y / 2 - (state.anim.sink or 0), 0)
end

function Feet.plateSize(state, def)
	local size = state.jointByName[def.foot].part1.Size
	return Vector3.new(size.X + 0.15, 0.04, size.Z + 0.15)
end

function Feet.plateFromFoot(state, def, footWorld)
	return footWorld * Feet.offset(state, def):Inverse()
end

function Feet.footFromPlate(state, def, plate)
	return plate * Feet.offset(state, def)
end

-- the plate is what can't go through the floor
function Feet.clampPlate(state, def, plate)
	if not state.anim.ground then
		return plate, false
	end
	local size = Feet.plateSize(state, def)
	local low = lowestY(plate, Vector3.new(size.X, 0, size.Z))
	local floor = Feet.floor(state)
	if low < floor - 1e-4 then
		return CFrame.new(0, floor - low, 0) * plate, true
	end
	return plate, false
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

-- put a planted foot's plate flat on the floor, keeping where it faces
function Feet.flatten(state, def, footWorld)
	local floor = Feet.floor(state)
	local plate = Feet.plateFromFoot(state, def, footWorld)
	if def.single then
		local size = Feet.plateSize(state, def)
		local lift = floor - lowestY(plate, Vector3.new(size.X, 0, size.Z))
		return Feet.footFromPlate(state, def, CFrame.new(0, lift, 0) * plate)
	end
	local look = plate.LookVector * Vector3.new(1, 0, 1)
	look = look.Magnitude > 1e-3 and look.Unit or Vector3.new(0, 0, -1)
	local pos = Vector3.new(plate.Position.X, floor, plate.Position.Z)
	return Feet.footFromPlate(state, def, CFrame.lookAt(pos, pos + look))
end

-- solves one leg so the foot lands on target (root space), writes into pose
local function solveLeg(state, def, pose, target)
	if not pose[def.foot] then
		return
	end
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
		-- twist the leg round its length so the foot keeps facing where it was planted
		local axis = want - pivot
		if axis.Magnitude > 1e-4 then
			axis = axis.Unit
			local have = newWorld.LookVector - axis * newWorld.LookVector:Dot(axis)
			local need = target.LookVector - axis * target.LookVector:Dot(axis)
			if have.Magnitude > 1e-3 and need.Magnitude > 1e-3 then
				have, need = have.Unit, need.Unit
				local angle = math.atan2(axis:Dot(have:Cross(need)), have:Dot(need))
				newWorld = rotateAbout(newWorld, pivot, CFrame.fromAxisAngle(axis, angle))
			end
		end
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
				if fw then
					local plate, moved = Feet.clampPlate(state, def, Feet.plateFromFoot(state, def, fw))
					if moved then
						target = Feet.footFromPlate(state, def, plate)
					end
				end
			end
			if target then
				solveLeg(state, def, pose, target)
			end
		end
	end
end

Feet.solveLeg = solveLeg

function Feet.footWorld(state, pose, foot)
	local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
		return pose[n]
	end)
	return world[foot]
end

local function plain(name, parent)
	local p = parent:FindFirstChild(name)
	if not p then
		p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = parent
	end
	return p
end

-- plates stick to the feet and can be grabbed to drag the leg
function Feet.drawPlates(state, folder, pose)
	local floor = Feet.floor(state)
	local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
		return pose[n]
	end)
	for _, def in Feet.list(state) do
		local fw = world[def.foot]
		local plate = plain(def.side .. "Plate", folder)
		if fw then
			local planted = Feet.plantAt(state.anim, def.foot, state.time) ~= nil
			plate.CanQuery = true
			plate.Material = Enum.Material.Neon
			plate.Color = planted and Color3.fromRGB(200, 30, 45) or Color3.fromRGB(241, 233, 219)
			plate.Transparency = 0.55
			plate.Size = Feet.plateSize(state, def)
			plate.CFrame = state.root.CFrame * Feet.plateFromFoot(state, def, fw)
			plate:SetAttribute("Foot", def.foot)
		end
	end
	local ground = plain("Floor", folder)
	ground.CanQuery = false
	ground.Material = Enum.Material.ForceField
	ground.Color = Color3.fromRGB(138, 22, 36)
	ground.Transparency = state.anim.ground and 0.5 or 0.9
	ground.Size = Vector3.new(6, 0.02, 6)
	ground.CFrame = state.root.CFrame * CFrame.new(0, floor - 0.01, 0)
end

return Feet
