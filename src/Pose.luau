local Rig = require(script.Parent.Rig)

local Pose = {}
local STOP = { Torso = true, UpperTorso = true, LowerTorso = true, Hips = true, HumanoidRootPart = true }

function Pose.counterpart(name)
	return (name:gsub("Left", "<L>"):gsub("Right", "Left"):gsub("<L>", "Right"))
end

-- reflect across the rig's own yz plane
local function mirror(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local function transformOf(state)
	return function(name)
		return state.jointByName[name].motor.Transform
	end
end

-- mode: Flip, LtoR, RtoL. returns name -> new transform
function Pose.mirror(state, mode)
	local world = Rig.solveWorld(state.joints, state.root.Name, transformOf(state))
	local solved = { [state.root.Name] = CFrame.identity }
	local out = {}
	for _, j in state.joints do
		local other = Pose.counterpart(j.name)
		local src
		if mode == "Flip" then
			src = world[other] and other or j.name
		elseif mode == "LtoR" and j.name:find("Right") and world[other] then
			src = other
		elseif mode == "RtoL" and j.name:find("Left") and world[other] then
			src = other
		end
		local parentWorld = solved[j.parent]
		if src and parentWorld then
			local target = mirror(world[src])
			out[j.name] = (parentWorld * j.c0):Inverse() * target * j.c1
			solved[j.name] = target
		elseif parentWorld then
			solved[j.name] = parentWorld * j.c0 * j.motor.Transform * j.c1:Inverse()
		end
	end
	return out
end

function Pose.ikChain(state, name)
	local list = {}
	local j = state.jointByName[name]
	while j and #list < 3 do
		table.insert(list, j)
		if STOP[j.parent] then
			break
		end
		j = state.jointByName[j.parent]
	end
	return list
end

local function tipOffset(j)
	local n = j.part1.Name
	if n:find("Hand") or n:find("Foot") then
		return Vector3.zero
	end
	return Vector3.new(0, -j.part1.Size.Y / 2, 0)
end

function Pose.ikTip(state, chain)
	local world = Rig.solveWorld(state.joints, state.root.Name, transformOf(state))
	return state.root.CFrame * (world[chain[1].name] * CFrame.new(tipOffset(chain[1]))).Position
end

-- ccd, good enough for limbs and stays stable
function Pose.ikSolve(state, chain, targetWorld)
	local target = state.root.CFrame:PointToObjectSpace(targetWorld)
	local off = tipOffset(chain[1])
	local getT = transformOf(state)
	for _ = 1, 12 do
		for _, j in chain do
			local world = Rig.solveWorld(state.joints, state.root.Name, getT)
			local parentWorld = world[j.parent]
			if parentWorld then
				local tip = (world[chain[1].name] * CFrame.new(off)).Position
				local frame = parentWorld * j.c0 * j.motor.Transform
				local a, b = tip - frame.Position, target - frame.Position
				if a.Magnitude > 1e-4 and b.Magnitude > 1e-4 then
					local axis = a:Cross(b)
					if axis.Magnitude > 1e-6 then
						local angle = math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1))
						angle = math.min(angle, math.rad(25))
						j.motor.Transform *= CFrame.fromAxisAngle(frame:VectorToObjectSpace(axis.Unit), angle)
					end
				end
			end
		end
		local world = Rig.solveWorld(state.joints, state.root.Name, getT)
		if ((world[chain[1].name] * CFrame.new(off)).Position - target).Magnitude < 0.01 then
			break
		end
	end
end

return Pose
