local SoundService = game:GetService("SoundService")

local Effects = {}

-- built in textures, ship with every client so they always load
local tex = {
	sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	fire = "rbxasset://textures/particles/fire_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
	sparks = "rbxasset://textures/particles/fire_sparks_main.dds",
	shock = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	core = "rbxasset://textures/particles/explosion01_core_main.dds",
	implode = "rbxasset://textures/particles/explosion01_implosion_main.dds",
	vortex = "rbxasset://textures/particles/forcefield_vortex_main.dds",
	glow = "rbxasset://textures/particles/forcefield_glow_main.dds",
}

local function ns(a, b)
	return NumberSequence.new(a, b or a)
end
local function cs(a, b)
	return ColorSequence.new(a, b or a)
end
local function nr(a, b)
	return NumberRange.new(a, b or a)
end

local crimson = Color3.fromRGB(200, 30, 45)
local cream = Color3.fromRGB(255, 240, 220)
local orange = Color3.fromRGB(255, 140, 40)
local grey = Color3.fromRGB(120, 115, 110)
local cyan = Color3.fromRGB(90, 200, 255)

-- emit > 0 means burst, 0 means stays on for the event duration
Effects.presets = {
	{ name = "Impact Burst", emitters = {
		{ tex = tex.sparks, color = cs(cream, orange), size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) }), life = nr(0.2, 0.4), speed = nr(18, 30), spread = 180, emit = 25, light = 1 },
		{ tex = tex.glow, color = cs(cream), size = ns(4, 0), life = nr(0.15), speed = nr(0), spread = 0, emit = 1, light = 1, trans = ns(0.2, 1) },
	} },
	{ name = "Sparks", emitters = {
		{ tex = tex.sparks, color = cs(Color3.fromRGB(255, 220, 120), orange), size = ns(0.25, 0), life = nr(0.3, 0.6), speed = nr(12, 22), spread = 60, emit = 30, light = 1, accel = Vector3.new(0, -40, 0) },
	} },
	{ name = "Slash", emitters = {
		{ tex = tex.shock, color = cs(cream, crimson), size = ns(1, 5), life = nr(0.18), speed = nr(0), spread = 0, emit = 1, light = 1, trans = ns(0, 1), rot = nr(0, 360), orient = Enum.ParticleOrientation.VelocityPerpendicular },
		{ tex = tex.sparks, color = cs(cream), size = ns(0.3, 0), life = nr(0.2, 0.35), speed = nr(10, 20), spread = 25, emit = 12, light = 1 },
	} },
	{ name = "Shockwave", emitters = {
		{ tex = tex.shock, color = cs(cream), size = ns(1, 14), life = nr(0.35), speed = nr(0), spread = 0, emit = 1, light = 0.6, trans = ns(0.1, 1), orient = Enum.ParticleOrientation.VelocityPerpendicular, dir = Enum.NormalId.Top },
	} },
	{ name = "Explosion", emitters = {
		{ tex = tex.core, color = cs(Color3.fromRGB(255, 230, 160), orange), size = ns(3, 9), life = nr(0.4, 0.6), speed = nr(2, 6), spread = 180, emit = 6, light = 1, trans = ns(0, 1) },
		{ tex = tex.smoke, color = cs(grey), size = ns(4, 10), life = nr(1, 1.6), speed = nr(4, 9), spread = 180, emit = 10, light = 0, trans = ns(0.3, 1) },
		{ tex = tex.sparks, color = cs(orange), size = ns(0.4, 0), life = nr(0.5, 0.9), speed = nr(25, 40), spread = 180, emit = 30, light = 1, accel = Vector3.new(0, -30, 0) },
	} },
	{ name = "Smoke Puff", emitters = {
		{ tex = tex.smoke, color = cs(Color3.fromRGB(200, 195, 190)), size = ns(1.5, 5), life = nr(0.8, 1.3), speed = nr(2, 5), spread = 180, emit = 12, light = 0, trans = ns(0.4, 1), drag = 3 },
	} },
	{ name = "Dust Kick", emitters = {
		{ tex = tex.smoke, color = cs(Color3.fromRGB(170, 150, 120)), size = ns(0.8, 3), life = nr(0.5, 0.9), speed = nr(6, 10), spread = 70, emit = 14, light = 0, trans = ns(0.5, 1), drag = 5, dir = Enum.NormalId.Top },
	} },
	{ name = "Fire", emitters = {
		{ tex = tex.fire, color = cs(Color3.fromRGB(255, 200, 80), crimson), size = ns(2, 0.5), life = nr(0.5, 0.9), speed = nr(3, 6), spread = 15, rate = 40, light = 1, trans = ns(0.2, 1), dir = Enum.NormalId.Top },
	} },
	{ name = "Aura", emitters = {
		{ tex = tex.glow, color = cs(crimson), size = ns(3, 5), life = nr(0.6, 1), speed = nr(0.5, 1.5), spread = 180, rate = 18, light = 1, trans = ns(0.6, 1), rot = nr(0, 360), rotSpeed = nr(-60, 60) },
		{ tex = tex.sparkle, color = cs(cream), size = ns(0.3, 0), life = nr(0.6, 1), speed = nr(2, 4), spread = 30, rate = 20, light = 1, dir = Enum.NormalId.Top },
	} },
	{ name = "Energy Charge", emitters = {
		{ tex = tex.implode, color = cs(cyan, cream), size = ns(6, 0.5), life = nr(0.5), speed = nr(0), spread = 0, rate = 6, light = 1, trans = ns(0.4, 0) },
		{ tex = tex.sparkle, color = cs(cyan), size = ns(0.4, 0), life = nr(0.4, 0.6), speed = nr(-12, -8), spread = 180, rate = 40, light = 1 },
	} },
	{ name = "Magic Swirl", emitters = {
		{ tex = tex.vortex, color = cs(Color3.fromRGB(170, 90, 255), cream), size = ns(2, 6), life = nr(0.6, 0.8), speed = nr(0), spread = 0, rate = 5, light = 1, trans = ns(0.3, 1), rot = nr(0, 360), rotSpeed = nr(180, 280) },
	} },
	{ name = "Glow Flash", emitters = {
		{ tex = tex.glow, color = cs(cream), size = ns(2, 10), life = nr(0.2), speed = nr(0), spread = 0, emit = 2, light = 1, trans = ns(0, 1) },
	} },
}

Effects.presetNames = {}
for _, p in Effects.presets do
	table.insert(Effects.presetNames, p.name)
end

-- built in sounds, also ship with every client
Effects.sounds = {
	{ name = "Sword Slash", id = "rbxasset://sounds/swordslash.wav" },
	{ name = "Sword Lunge", id = "rbxasset://sounds/swordlunge.wav" },
	{ name = "Unsheath", id = "rbxasset://sounds/unsheath.wav" },
	{ name = "Jump", id = "rbxasset://sounds/action_jump.mp3" },
	{ name = "Land", id = "rbxasset://sounds/action_jump_land.mp3" },
	{ name = "Footsteps", id = "rbxasset://sounds/action_footsteps_plastic.mp3" },
	{ name = "Splash", id = "rbxasset://sounds/impact_water.mp3" },
	{ name = "Hit / Collide", id = "rbxasset://sounds/collide.wav" },
	{ name = "Rocket Shot", id = "rbxasset://sounds/Rocket shot.wav" },
	{ name = "Ping", id = "rbxasset://sounds/electronicpingshort.wav" },
	{ name = "Click", id = "rbxasset://sounds/button.wav" },
	{ name = "Oof", id = "rbxasset://sounds/uuhhh.mp3" },
}
Effects.soundNames = {}
for _, s in Effects.sounds do
	table.insert(Effects.soundNames, s.name)
end

function Effects.soundId(name)
	for _, s in Effects.sounds do
		if s.name == name then
			return s.id
		end
	end
	return nil
end

function Effects.buildPreset(name)
	local preset
	for _, p in Effects.presets do
		if p.name == name then
			preset = p
		end
	end
	if not preset then
		return nil
	end
	local att = Instance.new("Attachment")
	att.Name = name
	for i, e in preset.emitters do
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Emitter" .. i
		pe.Enabled = false
		pe.Texture = e.tex
		pe.Color = e.color
		pe.Size = e.size
		pe.Lifetime = e.life
		pe.Speed = e.speed
		pe.SpreadAngle = Vector2.new(e.spread, e.spread)
		pe.Rate = e.rate or 0
		pe.LightEmission = e.light or 0
		pe.Transparency = e.trans or ns(0, 1)
		pe.Rotation = e.rot or nr(0)
		pe.RotSpeed = e.rotSpeed or nr(0)
		pe.Drag = e.drag or 0
		pe.Acceleration = e.accel or Vector3.zero
		pe.Orientation = e.orient or Enum.ParticleOrientation.FacingCamera
		pe.EmissionDirection = e.dir or Enum.NormalId.Front
		pe.LockedToPart = (e.rate or 0) > 0
		pe:SetAttribute("EmitCount", e.emit or 0)
		pe.Parent = att
	end
	return att
end

-- grabs every emitter out of a creator store model
function Effects.fromStore(assetId)
	local ok, objects = pcall(function()
		return game:GetObjects("rbxassetid://" .. assetId)
	end)
	if not ok or not objects then
		return nil, "couldn't load that asset (is it a free public model?)"
	end
	local att = Instance.new("Attachment")
	att.Name = "Store_" .. assetId
	local n = 0
	for _, obj in objects do
		local all = obj:GetDescendants()
		table.insert(all, obj)
		for _, d in all do
			if d:IsA("ParticleEmitter") then
				local pe = d:Clone()
				for _, c in pe:GetChildren() do
					c:Destroy()
				end
				pe:SetAttribute("EmitCount", pe:GetAttribute("EmitCount") or 0)
				pe.Enabled = false
				pe.Parent = att
				n += 1
			end
		end
		obj:Destroy()
	end
	if n == 0 then
		att:Destroy()
		return nil, "no particle emitters in that asset"
	end
	return att
end

-- editor preview (runtime has its own copy in KineticPlayer)
function Effects.fire(template, part, duration)
	local fx = template:Clone()
	fx.Parent = part
	local maxLife = 0
	for _, pe in fx:GetDescendants() do
		if pe:IsA("ParticleEmitter") then
			maxLife = math.max(maxLife, pe.Lifetime.Max)
			local count = pe:GetAttribute("EmitCount") or 0
			if count > 0 then
				pe:Emit(count)
			else
				pe.Enabled = true
			end
		end
	end
	task.delay(duration, function()
		for _, pe in fx:GetDescendants() do
			if pe:IsA("ParticleEmitter") then
				pe.Enabled = false
			end
		end
	end)
	task.delay(duration + maxLife + 0.1, function()
		fx:Destroy()
	end)
	return fx
end

local previewSound
function Effects.playSound(id, volume, pitch)
	if previewSound then
		previewSound:Destroy()
	end
	local s = Instance.new("Sound")
	s.Archivable = false
	s.SoundId = id
	s.Volume = volume or 0.5
	s.PlaybackSpeed = pitch or 1
	previewSound = s
	SoundService:PlayLocalSound(s)
end

return Effects
