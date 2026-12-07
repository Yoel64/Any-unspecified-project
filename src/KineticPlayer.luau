--[[
	kinetic animator runtime. lives in ReplicatedStorage.

	local KineticPlayer = require(game.ReplicatedStorage.KineticPlayer)
	local track = KineticPlayer.Play(character, game.ReplicatedStorage.KineticAnims.MyAnim, {
		onMarker = function(name) if name == "Hit" then breakRock() end end,
	})

	options: speed, fadeTime, camera (false to skip), effects (false to skip),
	hideTools (default true), reequip (default true), keepProps, onMarker(name, event)

	server call = everyone sees body, props, vfx, sfx. client call = camera + shake too.
]]

local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")

local KineticPlayer = {}
local cache = setmetatable({}, { __mode = "k" })

local function alpha(style, dir, a)
	if style == "Constant" then
		return 0
	elseif style == "Linear" then
		return a
	end
	return TweenService:GetValue(a, Enum.EasingStyle[style or "Linear"], Enum.EasingDirection[dir or "InOut"])
end

local function segment(keys, t)
	local first, last = keys[1], keys[#keys]
	if t <= first.t then
		return first, first, 0
	elseif t >= last.t then
		return last, last, 0
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t < b.t then
			return a, b, alpha(a.s, a.d, (t - a.t) / (b.t - a.t))
		end
	end
	return last, last, 0
end

local function scaleSeq(seq, m)
	local pts = {}
	for _, k in seq.Keypoints do
		table.insert(pts, NumberSequenceKeypoint.new(k.Time, k.Value * m, k.Envelope * m))
	end
	return NumberSequence.new(pts)
end

-- vfx with per event tweaks, used by the plugin preview too
function KineticPlayer.FireVFX(template, part, e)
	e = e or {}
	local fx = template:Clone()
	if fx:IsA("Attachment") and e.offset then
		fx.Position = Vector3.new(table.unpack(e.offset))
	end
	fx.Parent = part
	local size, amount, speed = e.size or 1, e.amount or 1, e.speed or 1
	local maxLife = 0
	for _, pe in fx:GetDescendants() do
		if pe:IsA("ParticleEmitter") then
			if size ~= 1 then
				pe.Size = scaleSeq(pe.Size, size)
			end
			if speed ~= 1 then
				pe.Speed = NumberRange.new(pe.Speed.Min * speed, pe.Speed.Max * speed)
			end
			if e.color then
				pe.Color = ColorSequence.new(Color3.fromRGB(table.unpack(e.color)))
			end
			if e.light then
				pe.LightEmission = e.light
			end
			maxLife = math.max(maxLife, pe.Lifetime.Max)
			local n = pe:GetAttribute("EmitCount") or 0
			if n > 0 then
				pe:Emit(math.max(1, math.round(n * amount)))
			else
				pe.Rate *= amount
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
	task.delay(dur + maxLife + 0.1, function()
		fx:Destroy()
	end)
	return fx
end

-- sound with trim, fades and speed
function KineticPlayer.PlaySound(e, parent, playFn)
	local s = Instance.new("Sound")
	s.Name = "KineticSound"
	s.SoundId = e.id
	local vol = e.vol or 0.5
	local fadeIn, fadeOut = e.fadeIn or 0, e.fadeOut or 0
	s.Volume = fadeIn > 0 and 0 or vol
	s.PlaybackSpeed = e.pitch or 1
	s.Looped = e.loop == true
	s.TimePosition = e.start or 0
	s.Parent = parent
	if playFn then
		playFn(s)
	else
		s:Play()
	end
	if fadeIn > 0 then
		TweenService:Create(s, TweenInfo.new(fadeIn), { Volume = vol }):Play()
	end
	local function finish()
		if fadeOut > 0 then
			TweenService:Create(s, TweenInfo.new(fadeOut), { Volume = 0 }):Play()
			task.wait(fadeOut)
		end
		s:Stop()
		s:Destroy()
	end
	local len = e.len or 0
	if len > 0 then
		task.delay(math.max(len - fadeOut, 0), finish)
	elseif s.Looped then
		task.delay(10, finish)
	else
		task.spawn(function()
			if not s.IsLoaded then
				s.Loaded:Wait()
			end
			local remaining = (s.TimeLength - (e.start or 0)) / math.max(s.PlaybackSpeed, 0.01)
			task.wait(math.max(remaining - fadeOut, 0))
			if s.Parent then
				finish()
			end
		end)
	end
	return s
end

function KineticPlayer.ShakeOffset(strength, k, now, seed)
	local s = strength * k
	return CFrame.new(math.noise(now * 18, seed) * s * 0.15, math.noise(now * 18, seed + 3) * s * 0.15, 0)
		* CFrame.Angles(math.noise(now * 22, seed + 7) * s * 0.012, math.noise(now * 22, seed + 11) * s * 0.012, 0)
end

local function load(folder)
	if cache[folder] then
		return cache[folder]
	end
	local raw = HttpService:JSONDecode(folder:WaitForChild("Data").Value)
	local data = { length = raw.length, root = raw.root, events = raw.events or {}, camera = nil, props = {} }
	if raw.camera and #raw.camera > 0 then
		data.camera = {}
		for _, k in raw.camera do
			table.insert(data.camera, { t = k.t, cf = CFrame.new(table.unpack(k.c)), fov = k.f or 70, s = k.s, d = k.d })
		end
	end
	for _, p in raw.props or {} do
		table.insert(data.props, { name = p.name, model = p.model, c0 = CFrame.new(table.unpack(p.c0)), vis = p.vis or {} })
	end
	cache[folder] = data
	return data
end

local function getAnimator(rig)
	local owner = rig:FindFirstChildOfClass("Humanoid") or rig:FindFirstChildOfClass("AnimationController")
	assert(owner, "kinetic: rig needs a Humanoid or AnimationController")
	return owner:FindFirstChildOfClass("Animator") or owner:WaitForChild("Animator", 5)
end

local function spawnProps(rig, folder, data)
	local made = {}
	local root = rig:FindFirstChild(data.root or "HumanoidRootPart") or rig.PrimaryPart
	local store = folder:FindFirstChild("Props")
	if not (root and store) then
		return made
	end
	for _, p in data.props do
		local template = store:FindFirstChild(p.model)
		if template then
			local model = template:Clone()
			local part = model:FindFirstChild(p.name, true)
			if part then
				part.CFrame = root.CFrame * p.c0
				local m = Instance.new("Motor6D")
				m.Name = p.name
				m.Part0 = root
				m.Part1 = part
				m.C0 = p.c0
				m.Parent = root
				model.Parent = rig
				table.insert(made, { model = model, motor = m, prop = p, scale = 1 })
			else
				model:Destroy()
			end
		end
	end
	return made
end

local function applyLook(item, t)
	local vis = item.prop.vis
	if #vis == 0 then
		return
	end
	local a, b, w = segment(vis, t)
	local sc = (a.sc or 1) + ((b.sc or 1) - (a.sc or 1)) * w
	local tr = (a.tr or 0) + ((b.tr or 0) - (a.tr or 0)) * w
	if math.abs(sc - item.scale) > 1e-3 then
		item.model:ScaleTo(math.max(sc, 0.01))
		item.scale = sc
	end
	for _, part in item.model:GetDescendants() do
		if part:IsA("BasePart") then
			local base = part:GetAttribute("KineticBaseT") or part.Transparency
			part.Transparency = base + (1 - base) * tr
		end
	end
end

function KineticPlayer.Play(rig, folder, options)
	options = options or {}
	local data = load(folder)
	local id = folder:GetAttribute("AnimationId")
	assert(id and id ~= "", "kinetic: set the AnimationId attribute on " .. folder:GetFullName())
	if not tostring(id):find("rbxassetid") then
		id = "rbxassetid://" .. id
	end

	local hum = rig:FindFirstChildOfClass("Humanoid")
	local held = options.hideTools ~= false and hum and rig:FindFirstChildOfClass("Tool")
	if held then
		hum:UnequipTools()
	end
	local props = spawnProps(rig, folder, data)

	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local track = getAnimator(rig):LoadAnimation(anim)
	track:Play(options.fadeTime or 0.1, 1, options.speed or 1)

	local isClient = RunService:IsClient()
	local useCamera = isClient and data.camera ~= nil and options.camera ~= false
	local useEffects = options.effects ~= false
	local root = rig:FindFirstChild(data.root or "HumanoidRootPart") or rig.PrimaryPart
	local cam = workspace.CurrentCamera
	local tag = "Kinetic" .. HttpService:GenerateGUID(false)
	local shakes = {}
	local oldType, oldFov
	if useCamera then
		oldType, oldFov = cam.CameraType, cam.FieldOfView
		cam.CameraType = Enum.CameraType.Scriptable
	end

	local function fire(e)
		local part = (e.part and rig:FindFirstChild(e.part, true)) or root
		if e.kind == "marker" then
			if options.onMarker then
				task.spawn(options.onMarker, e.name, e)
			end
		elseif e.kind == "shake" then
			if isClient then
				table.insert(shakes, { start = os.clock(), dur = e.dur or 0.3, strength = e.strength or 1, seed = math.random() * 100 })
			end
		elseif not (part and part:IsA("BasePart")) then
			return
		elseif e.kind == "vfx" then
			local vfx = folder:FindFirstChild("VFX")
			local template = vfx and vfx:FindFirstChild(e.name)
			if template then
				KineticPlayer.FireVFX(template, part, e)
			end
		elseif e.kind == "sfx" and e.id then
			KineticPlayer.PlaySound(e, part)
		end
	end

	local last = -1
	local function runEvents(from, to)
		if not useEffects then
			return
		end
		for _, e in data.events do
			if e.t > from and e.t <= to then
				fire(e)
			end
		end
	end

	local beat = RunService.Heartbeat:Connect(function()
		local t = track.TimePosition
		if t < last then
			runEvents(last, math.huge)
			last = -1
		end
		runEvents(last, t)
		last = t
		for _, item in props do
			applyLook(item, t)
		end
	end)

	if isClient and (useCamera or #data.events > 0) then
		RunService:BindToRenderStep(tag, Enum.RenderPriority.Camera.Value + 1, function()
			local now = os.clock()
			if useCamera and root then
				local a, b, w = segment(data.camera, track.TimePosition)
				cam.CFrame = root.CFrame * a.cf:Lerp(b.cf, w)
				cam.FieldOfView = a.fov + (b.fov - a.fov) * w
			end
			for i = #shakes, 1, -1 do
				local s = shakes[i]
				local k = 1 - (now - s.start) / s.dur
				if k <= 0 then
					table.remove(shakes, i)
				else
					cam.CFrame *= KineticPlayer.ShakeOffset(s.strength, k, now, s.seed)
				end
			end
		end)
	end

	track.Stopped:Once(function()
		if last > data.length - 0.1 then
			runEvents(last, data.length)
		end
		beat:Disconnect()
		if isClient then
			RunService:UnbindFromRenderStep(tag)
		end
		if useCamera then
			cam.CameraType = oldType
			cam.FieldOfView = oldFov
		end
		if not options.keepProps then
			for _, item in props do
				item.motor:Destroy()
				item.model:Destroy()
			end
		end
		if held and options.reequip ~= false and hum.Health > 0 and held.Parent then
			hum:EquipTool(held)
		end
	end)
	return track
end

return KineticPlayer
