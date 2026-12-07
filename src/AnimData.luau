local HttpService = game:GetService("HttpService")
local Easing = require(script.Parent.Easing)

local AnimData = {}
local EPS = 1e-4

function AnimData.new()
	return { length = 2, fps = 30, loop = true, priority = "Action", tracks = {}, events = {}, animId = "" }
end

function AnimData.snap(anim, t)
	return math.round(t * anim.fps) / anim.fps
end

-- "@events" is the vfx/sfx lane, everything else is a cframe track
function AnimData.list(anim, lane)
	if lane == "@events" then
		return anim.events
	end
	return anim.tracks[lane]
end

function AnimData.keyAt(anim, joint, t)
	local track = anim.tracks[joint]
	if not track then
		return nil
	end
	for _, k in track do
		if math.abs(k.t - t) < EPS then
			return k
		end
	end
	return nil
end

function AnimData.sort(track)
	table.sort(track, function(a, b)
		return a.t < b.t
	end)
end

function AnimData.setKey(anim, joint, t, cf, style, dir)
	local key = AnimData.keyAt(anim, joint, t)
	if key then
		key.cf = cf
		return key
	end
	local track = anim.tracks[joint]
	if not track then
		track = {}
		anim.tracks[joint] = track
	end
	key = { t = t, cf = cf, style = style or "Cubic", dir = dir or "InOut" }
	table.insert(track, key)
	AnimData.sort(track)
	return key
end

function AnimData.removeKey(anim, joint, key)
	local track = AnimData.list(anim, joint)
	if not track then
		return
	end
	local i = table.find(track, key)
	if i then
		table.remove(track, i)
	end
	if #track == 0 and joint ~= "@events" then
		anim.tracks[joint] = nil
	end
end

function AnimData.addEvent(anim, event)
	table.insert(anim.events, event)
	AnimData.sort(anim.events)
	return event
end

-- after dragging a key, drop any other key sitting on the same frame
function AnimData.settle(anim, joint, moved)
	local track = AnimData.list(anim, joint)
	if not track then
		return
	end
	if joint == "@events" then
		AnimData.sort(track)
		return
	end
	for i = #track, 1, -1 do
		local k = track[i]
		if k ~= moved and math.abs(k.t - moved.t) < EPS then
			table.remove(track, i)
		end
	end
	AnimData.sort(track)
end

-- returns the two keys around t and the eased blend
function AnimData.segment(track, t)
	if not track or #track == 0 then
		return nil
	end
	if t <= track[1].t then
		return track[1], track[1], 0
	end
	local last = track[#track]
	if t >= last.t then
		return last, last, 0
	end
	for i = 1, #track - 1 do
		local a, b = track[i], track[i + 1]
		if t < b.t then
			return a, b, Easing.alpha(a.style, a.dir, (t - a.t) / (b.t - a.t))
		end
	end
	return last, last, 0
end

function AnimData.sample(track, t)
	local a, b, alpha = AnimData.segment(track, t)
	if not a then
		return nil
	end
	return a.cf:Lerp(b.cf, alpha)
end

function AnimData.sampleCamera(track, t)
	local a, b, alpha = AnimData.segment(track, t)
	if not a then
		return nil
	end
	return a.cf:Lerp(b.cf, alpha), (a.fov or 70) + ((b.fov or 70) - (a.fov or 70)) * alpha
end

function AnimData.lastKeyTime(anim)
	local m = anim.events[#anim.events] and anim.events[#anim.events].t or 0
	for _, track in anim.tracks do
		local k = track[#track]
		if k and k.t > m then
			m = k.t
		end
	end
	return m
end

function AnimData.encode(anim)
	local out = {
		v = 2,
		length = anim.length,
		fps = anim.fps,
		loop = anim.loop,
		priority = anim.priority,
		animId = anim.animId,
		tracks = {},
		events = anim.events,
	}
	for joint, track in anim.tracks do
		local list = table.create(#track)
		for i, k in track do
			list[i] = { t = k.t, c = { k.cf:GetComponents() }, s = k.style, d = k.dir, f = k.fov }
		end
		out.tracks[joint] = list
	end
	return HttpService:JSONEncode(out)
end

function AnimData.decode(str)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, str)
	if not ok or type(data) ~= "table" then
		return nil
	end
	local anim = AnimData.new()
	anim.length = data.length or anim.length
	anim.fps = data.fps or anim.fps
	anim.loop = data.loop ~= false
	anim.priority = data.priority or anim.priority
	anim.animId = data.animId or ""
	if type(data.events) == "table" then
		for _, e in data.events do
			if type(e) == "table" and type(e.t) == "number" then
				table.insert(anim.events, e)
			end
		end
		AnimData.sort(anim.events)
	end
	for joint, list in data.tracks or {} do
		local track = {}
		for _, k in list do
			table.insert(track, { t = k.t, cf = CFrame.new(table.unpack(k.c)), style = k.s or "Cubic", dir = k.d or "InOut", fov = k.f })
		end
		if #track > 0 then
			AnimData.sort(track)
			anim.tracks[joint] = track
		end
	end
	return anim
end

return AnimData
