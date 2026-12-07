--[[
	kinetic animator runtime. lives in ReplicatedStorage.

	local KineticPlayer = require(game.ReplicatedStorage.KineticPlayer)
	local track = KineticPlayer.Play(character, game.ReplicatedStorage.KineticAnims.MyAnim)

	call from a LocalScript for camera + effects. body anim replicates if it's your own character.
	camera is only touched if the animation has camera keys.
]]

local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local KineticPlayer = {}
local cache = setmetatable({}, { __mode = "k" })

local function alpha(style, dir, a)
	if style == "Constant" then
		return 0
	elseif style == "Linear" then
		return a
	end
	return TweenService:GetValue(a, Enum.EasingStyle[style], Enum.EasingDirection[dir])
end

local function sampleCamera(keys, t)
	local first, last = keys[1], keys[#keys]
	if t <= first.t then
		return first.cf, first.fov
	elseif t >= last.t then
		return last.cf, last.fov
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t < b.t then
			local w = alpha(a.style, a.dir, (t - a.t) / (b.t - a.t))
			return a.cf:Lerp(b.cf, w), a.fov + (b.fov - a.fov) * w
		end
	end
	return last.cf, last.fov
end

local function load(folder)
	if cache[folder] then
		return cache[folder]
	end
	local raw = HttpService:JSONDecode(folder:WaitForChild("Data").Value)
	local data = { length = raw.length, events = raw.events or {}, camera = nil }
	if raw.camera and #raw.camera > 0 then
		data.camera = {}
		for _, k in raw.camera do
			table.insert(data.camera, { t = k.t, cf = CFrame.new(table.unpack(k.c)), fov = k.f or 70, style = k.s, dir = k.d })
		end
	end
	cache[folder] = data
	return data
end

local function getAnimator(rig)
	local owner = rig:FindFirstChildOfClass("Humanoid") or rig:FindFirstChildOfClass("AnimationController")
	assert(owner, "kinetic: rig needs a Humanoid or AnimationController")
	return owner:FindFirstChildOfClass("Animator") or owner:WaitForChild("Animator", 5)
end

local function fireEvent(e, rig, folder)
	local part = (e.part and rig:FindFirstChild(e.part, true)) or rig.PrimaryPart
	if not part or not part:IsA("BasePart") then
		return
	end
	if e.kind == "vfx" then
		local vfx = folder:FindFirstChild("VFX")
		local template = vfx and vfx:FindFirstChild(e.name)
		if not template then
			return
		end
		local fx = template:Clone()
		fx.Parent = part
		local maxLife = 0
		for _, pe in fx:GetDescendants() do
			if pe:IsA("ParticleEmitter") then
				maxLife = math.max(maxLife, pe.Lifetime.Max)
				local n = pe:GetAttribute("EmitCount") or 0
				if n > 0 then
					pe:Emit(n)
				else
					pe.Enabled = true
				end
			end
		end
		local dur = e.dur or 0.5
		task.delay(dur, function()
			for _, pe in fx:GetDescendants() do
				if pe:IsA("ParticleEmitter") then
					pe.Enabled = false
				end
			end
		end)
		Debris:AddItem(fx, dur + maxLife + 0.1)
	elseif e.kind == "sfx" then
		local s = Instance.new("Sound")
		s.SoundId = e.id
		s.Volume = e.vol or 0.5
		s.PlaybackSpeed = e.pitch or 1
		s.Parent = part
		s:Play()
		s.Ended:Once(function()
			s:Destroy()
		end)
		Debris:AddItem(s, 15)
	end
end

-- options: speed, fadeTime, camera (false to skip), effects (false to skip)
function KineticPlayer.Play(rig, folder, options)
	options = options or {}
	local data = load(folder)
	local id = folder:GetAttribute("AnimationId")
	assert(id and id ~= "", "kinetic: set the AnimationId attribute on " .. folder:GetFullName())
	if not tostring(id):find("rbxassetid") then
		id = "rbxassetid://" .. id
	end

	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local track = getAnimator(rig):LoadAnimation(anim)
	track:Play(options.fadeTime or 0.1, 1, options.speed or 1)

	local isClient = RunService:IsClient()
	local useCamera = isClient and data.camera ~= nil and options.camera ~= false
	local useEffects = options.effects ~= false and #data.events > 0
	if not (useCamera or useEffects) then
		return track
	end

	local root = rig:FindFirstChild("HumanoidRootPart") or rig.PrimaryPart
	local cam = workspace.CurrentCamera
	local oldType, oldFov
	if useCamera then
		oldType, oldFov = cam.CameraType, cam.FieldOfView
		cam.CameraType = Enum.CameraType.Scriptable
	end

	local last = -1
	local conn
	local function runEvents(from, to)
		for _, e in data.events do
			if e.t > from and e.t <= to then
				fireEvent(e, rig, folder)
			end
		end
	end

	local function step()
		local t = track.TimePosition
		if useCamera and root then
			local cf, fov = sampleCamera(data.camera, t)
			cam.CFrame = root.CFrame * cf
			cam.FieldOfView = fov
		end
		if useEffects then
			if t < last then
				runEvents(last, math.huge)
				last = -1
			end
			runEvents(last, t)
			last = t
		end
	end

	conn = (isClient and RunService.PreRender or RunService.Heartbeat):Connect(step)
	track.Stopped:Once(function()
		-- only flush the tail if it actually reached the end
		if useEffects and last > data.length - 0.1 then
			runEvents(last, data.length)
		end
		conn:Disconnect()
		if useCamera then
			cam.CameraType = oldType
			cam.FieldOfView = oldFov
		end
	end)
	return track
end

return KineticPlayer
