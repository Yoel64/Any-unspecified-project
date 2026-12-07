local AnimData = require(script.Parent.AnimData)
local Rig = require(script.Parent.Rig)

local Exporter = {}
local BAKE_FPS = 60

-- styles roblox plays the same as preview, everything else gets baked
local native = {
	Linear = Enum.PoseEasingStyle.Linear,
	Constant = Enum.PoseEasingStyle.Constant,
}

local function r(t)
	return math.round(t * 10000) / 10000
end

local function bakeTrack(track)
	local out = {}
	for i, k in track do
		table.insert(out, { t = r(k.t), cf = k.cf, style = native[k.style] or Enum.PoseEasingStyle.Linear })
		local nxt = track[i + 1]
		if nxt and not native[k.style] then
			local step = 1 / BAKE_FPS
			local s = k.t + step
			while s < nxt.t - step * 0.5 do
				table.insert(out, { t = r(s), cf = AnimData.sample(track, s), style = Enum.PoseEasingStyle.Linear })
				s += step
			end
		end
	end
	return out
end

local function buildSequence(anim, parentOf, rootName, tracks)
	local kfs = Instance.new("KeyframeSequence")
	kfs.Loop = anim.loop
	kfs.Priority = Enum.AnimationPriority[anim.priority]

	local byTime = {}
	local times = {}
	for joint, list in tracks do
		for _, k in list do
			if not byTime[k.t] then
				byTime[k.t] = {}
				table.insert(times, k.t)
			end
			byTime[k.t][joint] = k
		end
	end
	table.sort(times)

	local endTime = r(anim.length)
	if #times == 0 or times[#times] < endTime - 1e-4 then
		table.insert(times, endTime)
		byTime[endTime] = byTime[endTime] or {}
	end

	for _, t in times do
		local kf = Instance.new("Keyframe")
		kf.Time = t
		local rootPose = Instance.new("Pose")
		rootPose.Name = rootName
		rootPose.Weight = 0
		rootPose.Parent = kf
		local poses = { [rootName] = rootPose }

		local function getPose(name)
			if poses[name] then
				return poses[name]
			end
			local parent = parentOf[name] and getPose(parentOf[name]) or rootPose
			local p = Instance.new("Pose")
			p.Name = name
			p.Weight = 0
			p.Parent = parent
			poses[name] = p
			return p
		end

		for joint, k in byTime[t] do
			if parentOf[joint] then
				local p = getPose(joint)
				p.CFrame = k.cf
				p.Weight = 1
				p.EasingStyle = k.style
				p.EasingDirection = Enum.PoseEasingDirection.In
			end
		end
		kf.Parent = kfs
	end
	return kfs
end

function Exporter.build(anim, joints, rootName)
	local parentOf = {}
	for _, j in joints do
		parentOf[j.name] = j.parent
	end
	local tracks = {}
	for joint, track in anim.tracks do
		if parentOf[joint] then
			tracks[joint] = bakeTrack(track)
		end
	end
	return buildSequence(anim, parentOf, rootName, tracks)
end

-- r7 to r6: solve world pose every frame then fit it onto r6 joints
function Exporter.buildR6(anim, joints, rootName)
	local spec = Rig.r6Spec()
	local parentOf = {}
	for _, j in spec.joints do
		parentOf[j.name] = j.parent
	end

	local tracks = {}
	local step = 1 / BAKE_FPS
	local t = 0
	while t <= anim.length + 1e-6 do
		local world = Rig.solveWorld(joints, rootName, function(name)
			return AnimData.sample(anim.tracks[name], t) or CFrame.identity
		end)
		world[spec.rootName] = world[spec.rootName] or world[rootName]
		for _, j in spec.joints do
			local p0, p1 = world[j.parent], world[j.name]
			if p0 and p1 then
				tracks[j.name] = tracks[j.name] or {}
				table.insert(tracks[j.name], {
					t = r(t),
					cf = (p0 * j.c0):Inverse() * p1 * j.c1,
					style = Enum.PoseEasingStyle.Linear,
				})
			end
		end
		t += step
	end
	return buildSequence(anim, parentOf, spec.rootName, tracks)
end

return Exporter
