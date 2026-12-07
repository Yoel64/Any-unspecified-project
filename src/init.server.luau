local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Theme = require(script.Theme)
local Ui = require(script.Ui)
local Easing = require(script.Easing)
local AnimData = require(script.AnimData)
local Store = require(script.Store)
local Rig = require(script.Rig)
local Exporter = require(script.Exporter)
local Gizmo = require(script.Gizmo)
local Timeline = require(script.Timeline)
local Onion = require(script.Onion)
local Pose = require(script.Pose)
local Effects = require(script.Effects)
local Props = require(script.Props)
local Feet = require(script.Feet)
local KineticPlayer = require(script.KineticPlayer)
local StarterPack = game:GetService("StarterPack")

local VERSION = "1.0.0"
local new = Ui.new

-- paste uploaded icon ids here
local ICON_MAIN = "rbxassetid://102949112341668"
local ICON_TOOLS = "rbxassetid://101082682127728"

local toolbar = plugin:CreateToolbar("Kinetic")
local animButton = toolbar:CreateButton("Kinetic Animator", "Open the timeline", ICON_MAIN)
local toolsButton = toolbar:CreateButton("Kinetic Tools", "Open the tools panel", ICON_TOOLS)
animButton.ClickableWhenViewportHidden = true
toolsButton.ClickableWhenViewportHidden = true

local function makeWidget(id, title, dock, w, h, minW, minH)
	local info = DockWidgetPluginGuiInfo.new(dock, false, false, w, h, minW, minH)
	local ok, widget = pcall(function()
		return plugin:CreateDockWidgetPluginGuiAsync(id, info)
	end)
	if not ok then
		widget = plugin:CreateDockWidgetPluginGui(id, info)
	end
	widget.Title = title
	widget.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return widget
end

local animWidget = makeWidget("KineticAnimator", "Kinetic Animator", Enum.InitialDockState.Bottom, 900, 260, 560, 160)
local toolsWidget = makeWidget("KineticTools", "Kinetic Tools", Enum.InitialDockState.Right, 260, 520, 220, 200)

local state = {
	rig = nil,
	root = nil,
	joints = {},
	jointByName = {},
	jointByPart = {},
	anim = AnimData.new(),
	time = 0,
	playing = false,
	speed = 1,
	selJoint = nil,
	selLane = nil,
	selKey = nil,
	defStyle = "Cubic",
	defDir = "InOut",
	clipboard = nil,
	ikOn = false,
	camView = false,
	savedCam = nil,
	vfxPreset = Effects.presetNames[1],
	vfxDur = 0.5,
	sfxName = Effects.soundNames[1],
	sfxCustom = "",
	sfxVol = 0.5,
	attachTarget = "Right Hand",
	showPlates = true,
	pinFeet = true,
	advanced = false,
	dragPlane = "Camera",
	shakeStrength = 1,
}

local gizmo = Gizmo.new()
gizmo.frames = function(j)
	local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
		return state.jointByName[n].motor.Transform
	end)
	local rootCF = state.root.CFrame
	return rootCF * world[j.parent] * j.c0, rootCF * world[j.name]
end
gizmo.rigRotation = function()
	return state.root.CFrame.Rotation
end
local onion = Onion.new()
local timeline
local refreshInspector, updateTransport

local function makeRoot(widget)
	local root = new("Frame", {
		BackgroundColor3 = Theme.bg,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = widget,
	})
	new("Frame", {
		Name = "Overlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Parent = root,
	})
	return root
end

-- timeline window
local animRoot = makeRoot(animWidget)
Ui.overlay = animRoot.Overlay

local topBar = new("ScrollingFrame", {
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = Theme.glass,
	BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 0, 34),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	ScrollingDirection = Enum.ScrollingDirection.X,
	ScrollBarThickness = 2,
	ScrollBarImageColor3 = Theme.crimson,
	Parent = animRoot,
}, { Ui.padding(8, 0), Ui.list(Enum.FillDirection.Horizontal, 5) })
new("Frame", {
	BackgroundColor3 = Theme.crimson,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 0, 0, 34),
	Size = UDim2.new(1, 0, 0, 1),
	Parent = animRoot,
})

local hintBar = new("TextLabel", {
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = Theme.glass,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 0, 1, -18),
	Size = UDim2.new(1, 0, 0, 18),
	Text = "",
	TextColor3 = Theme.creamDim,
	TextSize = 10,
	FontFace = Theme.font,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = animRoot,
}, { Ui.padding(8, 0) })

local timelineHolder = new("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 35),
	Size = UDim2.new(1, 0, 1, -53),
	Parent = animRoot,
}, { Ui.padding(5, 5) })

-- tools window
local toolsRoot = makeRoot(toolsWidget)
local inspector = new("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(1, 1),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = Theme.crimson,
	Parent = toolsRoot,
}, {
	Ui.padding(6, 6),
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
})

local idleHint = "spawn a rig or select one in the world, then hit Use Selected"
local function setHint(text)
	hintBar.Text = text or idleHint
end
Ui.onHint = setHint
setHint(nil)

local function flash(text)
	setHint(text)
	task.delay(3, function()
		if hintBar.Text == text then
			setHint(nil)
		end
	end)
end

-- core
local function applyCamera()
	if not (state.camView and state.rig) then
		return
	end
	local cf, fov = AnimData.sampleCamera(state.anim.tracks["@camera"], state.time)
	if cf then
		local cam = workspace.CurrentCamera
		cam.CFrame = state.root.CFrame * cf
		cam.FieldOfView = fov
	end
end

local plateFolder = Instance.new("Folder")
plateFolder.Name = "KineticPlates"
plateFolder.Archivable = false

local function drawPlates(pose)
	local show = state.showPlates and state.rig ~= nil and #Feet.list(state) > 0
	plateFolder.Parent = show and workspace.CurrentCamera or nil
	if show then
		Feet.drawPlates(state, plateFolder, pose)
	end
end

local function motorPose()
	local pose = {}
	for _, j in state.joints do
		pose[j.name] = j.motor.Transform
	end
	return pose
end

local function applyPose()
	if not state.rig then
		return
	end
	local pose = Props.poseAt(state, state.time)
	for _, j in state.joints do
		j.motor.Transform = pose[j.name]
	end
	Props.applyLook(state, state.time)
	applyCamera()
	onion:update(state)
	if not state.playing then
		drawPlates(pose)
	end
	gizmo:refresh()
end

-- which foot (if any) the selected joint belongs to
local function footOf(name)
	for _, def in Feet.list(state) do
		if name == def.foot or name == def.lower or name == def.upper then
			return def.foot
		end
	end
	return nil
end

local function refreshAll()
	timeline:rebuild()
	refreshInspector()
	updateTransport()
	applyPose()
end

local function commit(label, fn)
	if not state.rig then
		return
	end
	local rec = ChangeHistoryService:TryBeginRecording("Kinetic: " .. label)
	if fn then
		fn()
	end
	Store.save(state.rig, state.anim)
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	refreshAll()
end

local function record(label, fn)
	local rec = ChangeHistoryService:TryBeginRecording("Kinetic: " .. label)
	local ok, a, b = pcall(fn)
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	if not ok then
		warn("[kinetic] " .. tostring(a))
	end
	return ok, a, b
end

local function resetRig()
	for _, j in state.joints do
		if j.motor.Parent then
			j.motor.Transform = CFrame.identity
		end
	end
	if state.rig and state.rig.Parent then
		Props.resetLook(state)
	end
end

-- re-read joints after props get added / removed
local function rescan()
	state.joints, state.root = Rig.getJoints(state.rig)
	state.jointByName, state.jointByPart = {}, {}
	for _, j in state.joints do
		state.jointByName[j.name] = j
		state.jointByPart[j.part1] = j
	end
end

local function setTime(t)
	state.time = t
	applyPose()
	timeline:setPlayhead(t, state.anim.length)
	updateTransport()
end

local function selectJoint(name)
	state.selJoint = name
	state.selLane = name
	state.selKey = nil
	gizmo:set(name and state.jointByName[name] or nil)
	timeline:rebuild()
	refreshInspector()
end

local function vfxFolder(create)
	local f = state.rig and state.rig:FindFirstChild("KineticVFX")
	if not f and create and state.rig then
		f = Instance.new("Folder")
		f.Name = "KineticVFX"
		f.Parent = state.rig
	end
	return f
end

local function previewEvent(e)
	if not state.rig then
		return
	end
	if e.kind == "vfx" then
		local folder = vfxFolder(false)
		local template = folder and folder:FindFirstChild(e.name)
		local part = (e.part and state.rig:FindFirstChild(e.part, true)) or state.root
		if template and part and part:IsA("BasePart") then
			Effects.fire(template, part, e)
		end
	elseif e.kind == "sfx" then
		Effects.playSound(e)
	elseif e.kind == "marker" then
		flash("marker: " .. tostring(e.name))
	elseif e.kind == "shake" and not state.camView then
		local cam = workspace.CurrentCamera
		local base, start, seed = cam.CFrame, os.clock(), math.random() * 100
		local conn
		conn = RunService.PreRender:Connect(function()
			local k = 1 - (os.clock() - start) / (e.dur or 0.3)
			if k <= 0 then
				cam.CFrame = base
				conn:Disconnect()
				return
			end
			cam.CFrame = base * KineticPlayer.ShakeOffset(e.strength or 1, k, os.clock(), seed)
		end)
	end
end

local function loadRig(model)
	resetRig()
	state.rig = model
	state.joints, state.root = {}, nil
	state.jointByName, state.jointByPart = {}, {}
	state.selJoint, state.selLane, state.selKey = nil, nil, nil
	gizmo:set(nil)
	plateFolder:ClearAllChildren()
	if model then
		rescan()
		state.anim = Store.load(model) or AnimData.new()
		plugin:Activate(true)
		flash("loaded " .. model.Name .. "  |  click a body part to pose it")
	else
		state.anim = AnimData.new()
	end
	state.time = 0
	onion:build(state)
	refreshAll()
end

local function keyJoints(label, names)
	commit(label, function()
		for _, name in names do
			local j = state.jointByName[name]
			if j then
				local k = AnimData.setKey(state.anim, name, state.time, j.motor.Transform, state.defStyle, state.defDir)
				if name == state.selJoint then
					state.selKey = k
					state.selLane = name
				end
			end
		end
	end)
end

-- ik hooks
local ikChain, ikStartTip
gizmo.ikBegin = function(j, free)
	ikChain = nil
	-- dragging a limb by hand always uses ik, top level parts just slide
	if state.ikOn or (free and j.parent ~= state.root.Name) then
		ikChain = Pose.ikChain(state, j.name)
		ikStartTip = Pose.ikTip(state, ikChain)
	end
end
gizmo.ikMove = function(_, offset)
	if not ikChain then
		return false
	end
	Pose.ikSolve(state, ikChain, ikStartTip + offset)
	return true
end
gizmo.onCommit = function()
	local name = state.selJoint
	local prop = name and state.anim.props[name]
	local to = prop and Props.attachedAt(state.anim, name, state.time)
	if to then
		-- moving an attached prop changes how it's held
		local j = state.jointByName[name]
		local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
			return state.jointByName[n].motor.Transform
		end)
		local propWorld = world[j.parent] * j.c0 * j.motor.Transform * j.c1:Inverse()
		commit("Grip", function()
			prop.grip = world[to]:Inverse() * propWorld
		end)
		ikChain = nil
		return
	end
	local wasPinned = pinned
	pinned = nil
	if state.rig and (Feet.active(state.anim) or wasPinned) and state.selJoint then
		local dragged = footOf(state.selJoint)
		local names = { state.selJoint }
		for _, def in Feet.list(state) do
			for _, n in { def.upper, def.lower, def.foot } do
				if n and n ~= state.selJoint then
					table.insert(names, n)
				end
			end
		end
		if ikChain then
			for _, j in ikChain do
				table.insert(names, j.name)
			end
			ikChain = nil
		end
		local plant = dragged and Feet.plantAt(state.anim, dragged, state.time)
		if plant then
			local fw = Feet.footWorld(state, motorPose(), dragged)
			commit("Move Plant", function()
				plant.c = { fw:GetComponents() }
			end)
		end
		keyJoints("Pose", names)
		return
	end
	if ikChain then
		local names = {}
		for _, j in ikChain do
			table.insert(names, j.name)
		end
		ikChain = nil
		keyJoints("IK Pose", names)
	elseif state.selJoint then
		keyJoints("Pose", { state.selJoint })
	end
end

-- playback
local playConn
local function stopLoop()
	if playConn then
		playConn:Disconnect()
		playConn = nil
	end
end

local function fireEvents(from, to)
	for _, e in state.anim.events do
		if e.t > from and e.t <= to then
			previewEvent(e)
		end
	end
end

local function play(on)
	state.playing = on
	stopLoop()
	if on and state.rig then
		if state.time >= state.anim.length then
			state.time = 0
		end
		local last = state.time - 1e-3
		playConn = RunService.PreRender:Connect(function(dt)
			local t = state.time + dt * state.speed
			local len = state.anim.length
			if t >= len then
				fireEvents(last, len)
				last = -1
				if state.anim.loop then
					t %= len
				else
					t = len
					state.playing = false
					stopLoop()
				end
			end
			fireEvents(last, t)
			last = t
			setTime(t)
		end)
	end
	updateTransport()
	if state.rig then
		onion:update(state)
	end
end

-- legs stay put while the body moves
local pinned
gizmo.onBegin = function(j)
	pinned = nil
	if state.pinFeet and not footOf(j.name) and #Feet.list(state) > 0 then
		local pose = motorPose()
		pinned = {}
		for _, def in Feet.list(state) do
			pinned[def.foot] = Feet.footWorld(state, pose, def.foot)
		end
	end
end

gizmo.onChange = function()
	if state.playing then
		play(false)
	end
	if state.rig and (Feet.active(state.anim) or pinned) then
		local pose = motorPose()
		Feet.apply(state, pose, state.time, footOf(state.selJoint))
		if pinned then
			for _, def in Feet.list(state) do
				if pinned[def.foot] and not Feet.plantAt(state.anim, def.foot, state.time) then
					Feet.solveLeg(state, def, pose, pinned[def.foot])
				end
			end
		end
		for _, def in Feet.list(state) do
			for _, n in { def.upper, def.lower, def.foot } do
				local j = n and state.jointByName[n]
				if j then
					j.motor.Transform = pose[n]
				end
			end
		end
		drawPlates(pose)
	end
end

-- foot plates: drag them to move the leg, they can't go through the floor
local function legNames()
	local names = {}
	for _, def in Feet.list(state) do
		for _, n in { def.upper, def.lower, def.foot } do
			if n then
				table.insert(names, n)
			end
		end
	end
	return names
end

local function setPlate(def, plate)
	plate = (Feet.clampPlate(state, def, plate))
	local pose = motorPose()
	Feet.solveLeg(state, def, pose, Feet.footFromPlate(state, def, plate))
	Feet.apply(state, pose, state.time, def.foot)
	for _, n in legNames() do
		state.jointByName[n].motor.Transform = pose[n]
	end
	drawPlates(pose)
end

local function commitPlate(def)
	local fw = Feet.footWorld(state, motorPose(), def.foot)
	local plant = Feet.plantAt(state.anim, def.foot, state.time)
	if plant and fw then
		commit("Move Plant", function()
			plant.c = { fw:GetComponents() }
		end)
	end
	keyJoints("Move Plate", legNames())
end

local plateStart
local function selectPlate(def)
	local part = plateFolder:FindFirstChild(def.side .. "Plate")
	if not part then
		return
	end
	state.selJoint, state.selLane, state.selKey = nil, nil, nil
	gizmo:setCustom({
		part = part,
		begin = function()
			if state.playing then
				play(false)
			end
			plateStart = Feet.plateFromFoot(state, def, Feet.footWorld(state, motorPose(), def.foot))
		end,
		move = function(delta)
			setPlate(def, CFrame.new(state.root.CFrame:VectorToObjectSpace(delta)) * plateStart)
		end,
		rotate = function(axis, angle)
			local a = state.root.CFrame:VectorToObjectSpace(axis)
			local p = plateStart.Position
			setPlate(def, CFrame.new(p) * CFrame.fromAxisAngle(a, angle) * CFrame.new(-p) * plateStart)
		end,
		commit = function()
			commitPlate(def)
		end,
	})
	timeline:rebuild()
	refreshInspector()
	flash(def.side .. " foot plate: drag to move the leg, it stops at the floor")
end

-- picking parts in the world
local mouse = plugin:GetMouse()

-- free drag: grab a part and drag it on a plane
local free
local function dragNormal()
	local r = state.root.CFrame
	if state.advanced and state.dragPlane == "Ground" then
		return r.UpVector
	elseif state.advanced and state.dragPlane == "Front" then
		return r.LookVector
	elseif state.advanced and state.dragPlane == "Side" then
		return r.RightVector
	end
	return workspace.CurrentCamera.CFrame.LookVector
end
local function hitPlane(point, normal)
	local ray = mouse.UnitRay
	local denom = ray.Direction:Dot(normal)
	if math.abs(denom) < 1e-4 then
		return nil
	end
	local t = (point - ray.Origin):Dot(normal) / denom
	return t > 0 and ray.Origin + ray.Direction * t or nil
end
local function startFree()
	local point = gizmo.helper.CFrame.Position
	local normal = dragNormal()
	local hit = hitPlane(point, normal)
	if hit then
		free = { point = point, normal = normal, start = hit, moved = false }
		gizmo:begin(true)
	end
end
mouse.Move:Connect(function()
	if not free then
		return
	end
	local hit = hitPlane(free.point, free.normal)
	if not hit then
		return
	end
	local delta = hit - free.start
	if not free.moved and delta.Magnitude < 0.05 then
		return
	end
	free.moved = true
	gizmo:moveBy(delta)
end)
mouse.Button1Up:Connect(function()
	if free then
		local moved = free.moved
		free = nil
		if moved then
			gizmo:finish()
		else
			gizmo:cancel()
		end
		return
	end
	gizmo:release()
end)
mouse.Button1Down:Connect(function()
	if not state.rig or gizmo.hovering then
		return
	end
	local target = mouse.Target
	if target and target.Parent == plateFolder and target:GetAttribute("Foot") then
		for _, def in Feet.list(state) do
			if def.foot == target:GetAttribute("Foot") then
				selectPlate(def)
				startFree()
			end
		end
		return
	end
	if not target or not target:IsDescendantOf(state.rig) then
		return
	end
	if target.Parent and target.Parent:IsA("Accessory") then
		local weld = target:FindFirstChildWhichIsA("JointInstance")
		if weld then
			target = weld.Part0 == target and weld.Part1 or weld.Part0
		end
	end
	local j = target and state.jointByPart[target]
	if not j then
		local propModel = target:FindFirstAncestorWhichIsA("Model")
		local propName = propModel and propModel:GetAttribute("KineticProp")
		j = propName and state.jointByName[propName]
	end
	if j then
		if state.selJoint ~= j.name or gizmo.custom then
			selectJoint(j.name)
		end
		startFree()
	end
end)

for _, w in { animWidget, toolsWidget } do
	w.WindowFocused:Connect(function()
		if state.rig then
			plugin:Activate(true)
		end
	end)
end

-- top bar
local order = 0
local function add(gui)
	order += 1
	gui.LayoutOrder = order
	gui.Parent = topBar
	return gui
end
local function spacer(w)
	return add(new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(w, 1) }))
end

local logo = add(new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X }, {
	Ui.list(Enum.FillDirection.Horizontal, 3),
}))
Ui.label("KINETIC", 14, Theme.cream, true).Parent = logo
local l2 = Ui.label("ANIMATOR", 14, Theme.crimson, true)
l2.LayoutOrder = 1
l2.Parent = logo
spacer(6)

add((Ui.dropdown(Rig.spawnKinds, "Spawn Rig", "spawn a fresh rig in front of the camera", function(kind)
	local ok, model = record("Spawn " .. kind, function()
		return Rig.spawn(kind)
	end)
	if ok and model then
		Selection:Set({ model })
		loadRig(model)
	else
		flash("spawn failed, check output")
	end
end, 104)))

add(Ui.button("Use Selected", "ghost", "animate the rig you have selected", function()
	local sel = Selection:Get()[1]
	local model = sel and Rig.find(sel)
	if model then
		loadRig(model)
	else
		flash("that's not a rig. for normal parts use Make Animatable")
	end
end))

add(Ui.button("Make Animatable", "ghost", "turns selected parts or a model into an animatable prop (plays in game natively)", function()
	local items = {}
	for _, s in Selection:Get() do
		if s:IsA("BasePart") or s:IsA("Model") then
			table.insert(items, s)
		end
	end
	if #items == 0 then
		flash("select some parts or a model first")
		return
	end
	local existing = #items == 1 and Rig.find(items[1])
	if existing then
		loadRig(existing)
		return
	end
	local ok, model = record("Make Animatable", function()
		return Rig.makeAnimatable(items)
	end)
	if ok and model then
		Selection:Set({ model })
		loadRig(model)
	end
end))

local rigLabel = add(Ui.label("no rig", 11, Theme.creamDim))
spacer(10)

add(Ui.button("|<", "ghost", "jump to start", function()
	play(false)
	setTime(0)
end, 28))
local playBtn = add(Ui.button("Play", "primary", "play / pause", function()
	play(not state.playing)
end, 58))
add(Ui.button("Stop", "ghost", "stop and go back to the start", function()
	play(false)
	setTime(0)
end, 46))
local timeLabel = add(Ui.label("0.00s", 11, Theme.cream, true))
timeLabel.AutomaticSize = Enum.AutomaticSize.None
timeLabel.Size = UDim2.fromOffset(46, 34)
timeLabel.TextXAlignment = Enum.TextXAlignment.Center

local lengthBox = add(Ui.textbox("length", "animation length in seconds", function(text, box)
	local n = tonumber(text)
	if n and n > 0 and state.rig then
		commit("Length", function()
			state.anim.length = math.max(n, AnimData.lastKeyTime(state.anim), 1 / state.anim.fps)
			state.time = math.min(state.time, state.anim.length)
		end)
	end
	box.Text = string.format("%g", state.anim.length)
end, 44))

add((Ui.dropdown({ "0.25x", "0.5x", "1x", "2x" }, "1x", "preview speed (doesn't change the export)", function(v)
	state.speed = tonumber(v:sub(1, -2))
end, 54)))
spacer(6)

-- export: body anim + data + vfx packed into ReplicatedStorage.KineticAnims
local function encodeCamera()
	local out = {}
	for _, k in state.anim.tracks["@camera"] or {} do
		table.insert(out, { t = k.t, c = { k.cf:GetComponents() }, f = k.fov or 70, s = k.style, d = k.dir })
	end
	return out
end

local function export()
	if not state.rig then
		flash("load a rig first")
		return
	end
	play(false)
	local isR7 = state.rig:GetAttribute("KineticRig") == "R7"
	resetRig()
	local kfs = isR7 and Exporter.buildR6(state) or Exporter.build(state)
	local name = state.rig.Name .. "_Anim"
	kfs.Name = name

	local events = {}
	local used = {}
	for _, e in state.anim.events do
		local copy = table.clone(e)
		if isR7 and copy.part == "Hips" then
			copy.part = "Torso"
		end
		if copy.kind == "vfx" then
			used[copy.name] = true
		end
		table.insert(events, copy)
	end

	local pkg
	record("Export", function()
		local root = ReplicatedStorage:FindFirstChild("KineticAnims")
		if not root then
			root = Instance.new("Folder")
			root.Name = "KineticAnims"
			root.Parent = ReplicatedStorage
		end
		pkg = root:FindFirstChild(name)
		if pkg then
			pkg:ClearAllChildren()
		else
			pkg = Instance.new("Folder")
			pkg.Name = name
			pkg.Parent = root
		end
		pkg:SetAttribute("AnimationId", state.anim.animId)
		kfs.Parent = pkg

		local data = Instance.new("StringValue")
		data.Name = "Data"
		data.Value = HttpService:JSONEncode({
			length = state.anim.length,
			root = state.root.Name,
			camera = encodeCamera(),
			events = events,
			props = Props.exportInfo(state),
		})
		data.Parent = pkg

		if next(state.anim.props) then
			local propFolder = Instance.new("Folder")
			propFolder.Name = "Props"
			for name in state.anim.props do
				local model = Props.modelOf(state, name)
				if model then
					local copy = model:Clone()
					for _, d in copy:GetDescendants() do
						if d:IsA("BasePart") then
							d.Anchored = false
						end
					end
					copy.Parent = propFolder
				end
			end
			propFolder.Parent = pkg
		end

		local src = vfxFolder(false)
		if src and next(used) then
			local vfx = Instance.new("Folder")
			vfx.Name = "VFX"
			for templateName in used do
				local t = src:FindFirstChild(templateName)
				if t then
					t:Clone().Parent = vfx
				end
			end
			vfx.Parent = pkg
		end

		local runtime = ReplicatedStorage:FindFirstChild("KineticPlayer")
		if not runtime or runtime:GetAttribute("KineticVersion") ~= VERSION then
			if runtime then
				runtime:Destroy()
			end
			runtime = script.KineticPlayer:Clone()
			runtime:SetAttribute("KineticVersion", VERSION)
			runtime.Parent = ReplicatedStorage
		end
	end)

	applyPose()
	Selection:Set({ kfs })
	plugin:SaveSelectedToRoblox()
	flash("exported to ReplicatedStorage.KineticAnims." .. name .. "  |  paste the uploaded id into Anim ID in Tools")
end
add(Ui.button("Export", "accent", "packs the animation + camera + effects and opens the upload window", export))

updateTransport = function()
	playBtn.Text = state.playing and "Pause" or "Play"
	timeLabel.Text = string.format("%.2fs", state.time)
	rigLabel.Text = state.rig and (state.rig.Name .. " [" .. tostring(state.rig:GetAttribute("KineticRig") or "Rig") .. "]") or "no rig"
	if not lengthBox:IsFocused() then
		lengthBox.Text = string.format("%g", state.anim.length)
	end
end

-- tools panel
local function infoLabel(parent, text, order2)
	local l = Ui.label(text, 11, Theme.creamDim)
	l.Size = UDim2.new(1, 0, 0, 14)
	l.AutomaticSize = Enum.AutomaticSize.None
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.LayoutOrder = order2 or 0
	l.Parent = parent
	return l
end

local function needJoint()
	local j = state.jointByName[state.selJoint]
	if not j then
		flash("pick a joint first (click a body part or a row)")
	end
	return j
end

-- joint
local jointSec = Ui.section("Keys", inspector, 1)
local jointName = infoLabel(jointSec, "nothing selected")
jointName.TextColor3 = Theme.cream
jointName.FontFace = Theme.fontBold
local keyRow = Ui.row(jointSec, 1)
Ui.button("Key Joint", "primary", "save the selected joint's pose at the playhead", function()
	if needJoint() then
		keyJoints("Key Joint", { state.selJoint })
	end
end).Parent = keyRow
Ui.button("Key All", "ghost", "save every joint's pose at the playhead", function()
	local names = {}
	for _, j in state.joints do
		table.insert(names, j.name)
	end
	keyJoints("Key All", names)
end).Parent = keyRow
Ui.button("Delete Key", "ghost", "delete the selected key (or right click it)", function()
	if state.selKey and state.selLane then
		local lane, key = state.selLane, state.selKey
		commit("Delete Key", function()
			AnimData.removeKey(state.anim, lane, key)
			state.selKey = nil
		end)
	else
		flash("select a key first")
	end
end).Parent = keyRow
Ui.button("Reset Joint", "ghost", "put the selected joint back to rest and key it", function()
	local j = needJoint()
	if j then
		j.motor.Transform = CFrame.identity
		keyJoints("Reset Joint", { j.name })
	end
end).Parent = keyRow

-- easing
local easeSec = Ui.section("Easing", inspector, 2)
local easeInfo = infoLabel(easeSec, "default for new keys")
local easeRow = Ui.row(easeSec, 1)
local function setEase(field, v)
	local key = state.selKey
	if key and state.selLane ~= "@events" then
		commit("Easing", function()
			key[field] = v
		end)
	end
	if field == "style" then
		state.defStyle = v
	else
		state.defDir = v
	end
end
local styleDrop, setStyleText = Ui.dropdown(Easing.styles, state.defStyle, "how the motion speeds up / slows down into the next key", function(v)
	setEase("style", v)
end)
styleDrop.Parent = easeRow
local dirDrop, setDirText = Ui.dropdown(Easing.directions, state.defDir, "which end of the motion the easing hits", function(v)
	setEase("dir", v)
end)
dirDrop.Parent = easeRow

-- posing
local poseSec = Ui.section("Posing", inspector, 3)
local poseRow = Ui.row(poseSec, 1)
local rotBtn, moveBtn, ikBtn
local function setMode(mode)
	gizmo:setMode(mode)
	Ui.setActive(rotBtn, mode == "Rotate")
	Ui.setActive(moveBtn, mode == "Move")
end
rotBtn = Ui.button("Rotate", "ghost", "rotate rings on the selected part", function()
	setMode("Rotate")
end)
moveBtn = Ui.button("Move", "ghost", "move arrows on the selected part (with IK on, drags the whole limb)", function()
	setMode("Move")
end)
ikBtn = Ui.button("IK", "ghost", "IK: drag a hand/foot with Move and the arm/leg follows", function()
	state.ikOn = not state.ikOn
	Ui.setActive(ikBtn, state.ikOn)
	if state.ikOn then
		setMode("Move")
	end
	flash(state.ikOn and "IK on: select a hand / foot / arm / leg and drag the arrows" or "IK off")
end)
rotBtn.Parent = poseRow
moveBtn.Parent = poseRow
ikBtn.Parent = poseRow
Ui.dropdown({ "Snap Off", "5", "15", "45" }, "Snap Off", "rotation snap in degrees", function(v)
	gizmo.snap = tonumber(v) or 0
end).Parent = poseRow
Ui.setActive(rotBtn, true)

local dragRow = Ui.row(poseSec, 2)
local spaceBtn, advBtn
spaceBtn = Ui.button("Axes: Rig", "ghost", "arrows follow the character's directions (Rig) or the part's own tilt (Local)", function()
	gizmo:setSpace(gizmo.space == "Rig" and "Local" or "Rig")
	spaceBtn.Text = "Axes: " .. gizmo.space
end)
spaceBtn.Parent = dragRow
local planeDrop
advBtn = Ui.button("Advanced", "ghost", "lock hand dragging to a plane for precise diagonal moves", function()
	state.advanced = not state.advanced
	Ui.setActive(advBtn, state.advanced)
	planeDrop.Visible = state.advanced
end)
advBtn.Parent = dragRow
planeDrop = Ui.dropdown({ "Camera", "Ground", "Front", "Side" }, "Camera", "plane you drag on: Ground = forward/sideways, Front = up/sideways, Side = up/forward", function(v)
	state.dragPlane = v
end)
planeDrop.Visible = false
planeDrop.Parent = dragRow

local mirrorRow = Ui.row(poseSec, 3)
local function doMirror(mode, label)
	if not state.rig then
		return
	end
	local result = Pose.mirror(state, mode)
	commit(label, function()
		for name, cf in result do
			state.jointByName[name].motor.Transform = cf
			AnimData.setKey(state.anim, name, state.time, cf, state.defStyle, state.defDir)
		end
	end)
end
Ui.button("Copy Pose", "ghost", "copy the whole pose at the playhead", function()
	if not state.rig then
		return
	end
	state.clipboard = {}
	for _, j in state.joints do
		state.clipboard[j.name] = j.motor.Transform
	end
	flash("pose copied")
end).Parent = mirrorRow
Ui.button("Paste Pose", "ghost", "paste the copied pose as keys at the playhead", function()
	if not (state.rig and state.clipboard) then
		flash("copy a pose first")
		return
	end
	commit("Paste Pose", function()
		for name, cf in state.clipboard do
			if state.jointByName[name] then
				AnimData.setKey(state.anim, name, state.time, cf, state.defStyle, state.defDir)
			end
		end
	end)
end).Parent = mirrorRow
Ui.button("Mirror Flip", "ghost", "flip the whole pose left <-> right", function()
	doMirror("Flip", "Mirror Flip")
end).Parent = mirrorRow
Ui.button("Left > Right", "ghost", "copy the left side onto the right side", function()
	doMirror("LtoR", "Mirror L>R")
end).Parent = mirrorRow
Ui.button("Right > Left", "ghost", "copy the right side onto the left side", function()
	doMirror("RtoL", "Mirror R>L")
end).Parent = mirrorRow

-- feet
local feetSec = Ui.section("Feet", inspector, 4)
infoLabel(feetSec, "click a plate to drag the foot. plates stop at the floor", 0)
local feetRow = Ui.row(feetSec, 1)
local groundBtn, platesBtn
local function togglePlant(side)
	if not state.rig then
		return
	end
	local def
	for _, d in Feet.list(state) do
		if d.side == side then
			def = d
		end
	end
	if not def then
		flash("this rig has no legs i can plant")
		return
	end
	local planted = Feet.plantAt(state.anim, def.foot, state.time)
	if planted then
		commit("Lift " .. side, function()
			AnimData.addEvent(state.anim, { t = state.time, kind = "plant", foot = def.foot, on = false, name = "lift " .. side })
		end)
		flash(side .. " foot lifted from here on")
	else
		local pose = Props.poseAt(state, state.time)
		local target = Feet.flatten(state, def, Feet.footWorld(state, pose, def.foot))
		commit("Plant " .. side, function()
			AnimData.addEvent(state.anim, {
				t = state.time,
				kind = "plant",
				foot = def.foot,
				on = true,
				c = { target:GetComponents() },
				name = "plant " .. side,
			})
		end)
		flash(side .. " foot planted. move the body and it stays put")
	end
end
Ui.button("Plant L", "primary", "plant / lift the left foot from the playhead on", function()
	togglePlant("L")
end).Parent = feetRow
Ui.button("Plant R", "primary", "plant / lift the right foot from the playhead on", function()
	togglePlant("R")
end).Parent = feetRow
groundBtn = Ui.button("Ground", "ghost", "feet can't go through the floor", function()
	commit("Ground", function()
		state.anim.ground = not state.anim.ground
	end)
end)
groundBtn.Parent = feetRow
platesBtn = Ui.button("Plates", "ghost", "show the foot plates + floor", function()
	state.showPlates = not state.showPlates
	Ui.setActive(platesBtn, state.showPlates)
	applyPose()
end)
platesBtn.Parent = feetRow
Ui.setActive(platesBtn, true)
local floorBox = Ui.textbox("floor", "floor height (studs from the root). blank = auto from the rest pose", function(text)
	if not state.rig then
		return
	end
	commit("Floor", function()
		state.anim.floor = tonumber(text)
	end)
end)
floorBox.Parent = feetRow
local pinBtn
pinBtn = Ui.button("Pin Feet", "ghost", "feet stay where they are while you move / rotate the body", function()
	state.pinFeet = not state.pinFeet
	Ui.setActive(pinBtn, state.pinFeet)
end)
pinBtn.Parent = feetRow
Ui.setActive(pinBtn, true)
local sinkBox = Ui.textbox("sink 0", "how far the foot sinks through its plate in studs (0 = sole sits on the plate)", function(text)
	local n = tonumber(text)
	if n and state.rig then
		commit("Sink", function()
			state.anim.sink = math.clamp(n, -2, 2)
		end)
	end
end)
sinkBox.Parent = feetRow
Ui.button("Floor Here", "ghost", "set the floor to the lowest foot right now", function()
	if not state.rig then
		return
	end
	local pose = motorPose()
	local m = math.huge
	for _, def in Feet.list(state) do
		local fw = Feet.footWorld(state, pose, def.foot)
		if fw then
			m = math.min(m, Feet.lowestY(fw, state.jointByName[def.foot].part1.Size))
		end
	end
	if m ~= math.huge then
		commit("Floor", function()
			state.anim.floor = m
		end)
	end
end).Parent = feetRow

-- onion skin
local onionSec = Ui.section("Onion Skin", inspector, 6)
local onionRow = Ui.row(onionSec, 1)
local onionBtn
local function rebuildOnion()
	onion:build(state)
	if state.rig then
		onion:update(state)
	end
end
onionBtn = Ui.button("Onion Skin", "ghost", "show ghost poses before and after the playhead", function()
	onion.enabled = not onion.enabled
	Ui.setActive(onionBtn, onion.enabled)
	rebuildOnion()
end)
onionBtn.Parent = onionRow
Ui.dropdown({ "Keys", "0.05", "0.1", "0.2", "0.5" }, "Keys", "ghosts at keyframes, or every X seconds", function(v)
	onion.step = v
	rebuildOnion()
end).Parent = onionRow
Ui.dropdown({ "Before 0", "Before 1", "Before 2", "Before 3" }, "Before 2", "how many ghosts before the playhead", function(v)
	onion.before = tonumber(v:match("%d"))
	rebuildOnion()
end).Parent = onionRow
Ui.dropdown({ "After 0", "After 1", "After 2", "After 3" }, "After 2", "how many ghosts after the playhead", function(v)
	onion.after = tonumber(v:match("%d"))
	rebuildOnion()
end).Parent = onionRow

local customBox
local function pickColor(v)
	if v == "Custom" then
		local r, g, b = (customBox.Text or ""):match("(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
		if not r then
			flash("type a colour like 255,80,80 in the box first")
			return nil
		end
		return Color3.fromRGB(math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255))
	end
	return Onion.palette[v]
end
local colorOptions = table.clone(Onion.paletteNames)
table.insert(colorOptions, "Custom")
Ui.dropdown(colorOptions, "Crimson", "colour of the ghosts before the playhead", function(v)
	local c = pickColor(v)
	if c then
		onion.beforeColor = c
		rebuildOnion()
	end
end).Parent = onionRow
Ui.dropdown(colorOptions, "Blue", "colour of the ghosts after the playhead", function(v)
	local c = pickColor(v)
	if c then
		onion.afterColor = c
		rebuildOnion()
	end
end).Parent = onionRow
customBox = Ui.textbox("r,g,b", "custom colour for the Custom option, like 255,80,80")
customBox.Parent = onionRow
Ui.dropdown({ "Light", "Medium", "Strong" }, "Medium", "how visible the ghosts are", function(v)
	onion.opacity = v == "Light" and 0.85 or v == "Medium" and 0.75 or 0.55
	rebuildOnion()
end).Parent = onionRow

-- camera
local camSec = Ui.section("Camera", inspector, 7)
infoLabel(camSec, "line up the viewport, then Key Camera", 0)
local camRow = Ui.row(camSec, 1)
local camViewBtn
Ui.button("Key Camera", "primary", "saves the current viewport camera (and FOV) at the playhead", function()
	if not state.rig then
		flash("load a rig first")
		return
	end
	local cam = workspace.CurrentCamera
	commit("Key Camera", function()
		local k = AnimData.setKey(state.anim, "@camera", state.time, state.root.CFrame:ToObjectSpace(cam.CFrame), state.defStyle, state.defDir)
		k.fov = cam.FieldOfView
		state.selKey, state.selLane = k, "@camera"
	end)
end).Parent = camRow
camViewBtn = Ui.button("Camera View", "ghost", "look through the animated camera while scrubbing / playing", function()
	state.camView = not state.camView
	Ui.setActive(camViewBtn, state.camView)
	local cam = workspace.CurrentCamera
	if state.camView then
		state.savedCam = { cf = cam.CFrame, fov = cam.FieldOfView }
		applyCamera()
	elseif state.savedCam then
		cam.CFrame = state.savedCam.cf
		cam.FieldOfView = state.savedCam.fov
	end
end)
camViewBtn.Parent = camRow

-- vfx
local vfxSec = Ui.section("VFX", inspector, 8)
infoLabel(vfxSec, "attaches to the selected joint (or root)", 0)
local vfxRow = Ui.row(vfxSec, 1)
Ui.dropdown(Effects.presetNames, state.vfxPreset, "built in effect to add", function(v)
	state.vfxPreset = v
end).Parent = vfxRow
Ui.dropdown({ "0.2s", "0.5s", "1s", "2s", "4s" }, "0.5s", "how long looping effects stay on", function(v)
	state.vfxDur = tonumber(v:sub(1, -2))
end).Parent = vfxRow

local function addVfxEvent(templateName)
	commit("Add VFX", function()
		local e = AnimData.addEvent(state.anim, {
			t = state.time,
			kind = "vfx",
			name = templateName,
			part = state.selJoint or state.root.Name,
			dur = state.vfxDur,
		})
		state.selKey, state.selLane = e, "@events"
		previewEvent(e)
	end)
end

Ui.button("Add VFX", "primary", "adds the effect at the playhead", function()
	if not state.rig then
		flash("load a rig first")
		return
	end
	local folder = vfxFolder(true)
	if not folder:FindFirstChild(state.vfxPreset) then
		local ok = record("VFX Template", function()
			Effects.buildPreset(state.vfxPreset).Parent = folder
		end)
		if not ok then
			return
		end
	end
	addVfxEvent(state.vfxPreset)
end).Parent = vfxRow
Ui.button("Preview", "ghost", "replays the selected effect / sound", function()
	if state.selKey and state.selLane == "@events" then
		previewEvent(state.selKey)
	else
		flash("select a VFX / SFX key first")
	end
end).Parent = vfxRow
Ui.textbox("store id", "paste a free Creator Store VFX model id, then press enter", function(text, box)
	local id = text:match("%d+")
	if not id or text == "" or not state.rig then
		return
	end
	local att, err = Effects.fromStore(id)
	if not att then
		flash(err)
		return
	end
	local folder = vfxFolder(true)
	local existing = folder:FindFirstChild(att.Name)
	record("Store VFX", function()
		if existing then
			existing:Destroy()
		end
		att.Parent = folder
	end)
	box.Text = ""
	addVfxEvent(att.Name)
end).Parent = vfxRow
Ui.textbox("texture id", "retexture the selected effect (use your uploaded Kenney CC0 textures)", function(text, box)
	local id = text:match("%d+")
	local e = state.selKey
	if not (id and e and state.selLane == "@events" and e.kind == "vfx") then
		if text ~= "" then
			flash("select a VFX key first")
		end
		return
	end
	local template = vfxFolder(false) and vfxFolder(false):FindFirstChild(e.name)
	if template then
		record("Retexture", function()
			for _, pe in template:GetDescendants() do
				if pe:IsA("ParticleEmitter") then
					pe.Texture = "rbxassetid://" .. id
				end
			end
		end)
		box.Text = ""
		previewEvent(e)
	end
end).Parent = vfxRow

-- sfx
local sfxSec = Ui.section("SFX", inspector, 9)
local sfxRow = Ui.row(sfxSec, 1)
Ui.dropdown(Effects.soundNames, state.sfxName, "built in sound to add", function(v)
	state.sfxName = v
	Effects.playSound({ id = Effects.soundId(v), vol = state.sfxVol })
end).Parent = sfxRow
Ui.dropdown({ "Vol 0.25", "Vol 0.5", "Vol 1", "Vol 2" }, "Vol 0.5", "sound volume", function(v)
	state.sfxVol = tonumber(v:match("[%d%.]+"))
end).Parent = sfxRow
Ui.textbox("sound id", "optional: any audio id (must be public / roblox licensed to play in game)", function(text)
	state.sfxCustom = text:match("%d+") or ""
	if state.sfxCustom ~= "" then
		Effects.playSound({ id = "rbxassetid://" .. state.sfxCustom, vol = state.sfxVol })
	end
end).Parent = sfxRow
Ui.button("Add SFX", "primary", "adds the sound at the playhead (custom id wins if set)", function()
	if not state.rig then
		flash("load a rig first")
		return
	end
	local custom = state.sfxCustom ~= ""
	commit("Add SFX", function()
		local e = AnimData.addEvent(state.anim, {
			t = state.time,
			kind = "sfx",
			name = custom and ("Sound " .. state.sfxCustom) or state.sfxName,
			id = custom and ("rbxassetid://" .. state.sfxCustom) or Effects.soundId(state.sfxName),
			vol = state.sfxVol,
			part = state.selJoint or state.root.Name,
		})
		state.selKey, state.selLane = e, "@events"
		previewEvent(e)
	end)
end).Parent = sfxRow
Ui.button("Add Selected Sound", "accent", "select any Sound (drag one from the Toolbox into the game) and click this", function()
	local sound = Selection:Get()[1]
	if not (sound and sound:IsA("Sound")) then
		flash("select a Sound first (drag one in from the Toolbox, then click it)")
		return
	end
	if not state.rig then
		flash("load a rig first")
		return
	end
	commit("Add Sound", function()
		local e = AnimData.addEvent(state.anim, {
			t = state.time,
			kind = "sfx",
			name = sound.Name,
			id = sound.SoundId,
			vol = sound.Volume,
			pitch = sound.PlaybackSpeed,
			start = sound.TimePosition,
			loop = sound.Looped,
			part = state.selJoint or state.root.Name,
		})
		state.selKey, state.selLane = e, "@events"
		previewEvent(e)
	end)
end).Parent = sfxRow

-- props
local propSec = Ui.section("Props & Tools", inspector, 5)
infoLabel(propSec, "tools / models that move with the animation", 0)
local propRow = Ui.row(propSec, 1)
local function selectedProp()
	local name = state.selJoint
	if name and state.anim.props[name] then
		return name
	end
	flash("select a prop first (click it or its row)")
	return nil
end
local function addProp(source)
	if not state.rig then
		flash("load a rig first")
		return
	end
	local target = Props.partFor(state, state.attachTarget)
	local name, err
	commit("Add Prop", function()
		local ok, a, b = pcall(Props.create, state, source, target)
		if ok then
			name, err = a, b
		else
			err = "couldn't add that: " .. tostring(a)
		end
		rescan()
	end)
	if name then
		onion:build(state)
		selectJoint(name)
		flash("added " .. name .. (target and (" in " .. target) or ""))
	else
		flash(tostring(err))
	end
end
Ui.dropdown(Props.targets, state.attachTarget, "where new props / Attach Here stick to", function(v)
	state.attachTarget = v
end).Parent = propRow
Ui.dropdown(function()
	local names = {}
	for _, t in StarterPack:GetChildren() do
		if t:IsA("Tool") then
			table.insert(names, t.Name)
		end
	end
	if #names == 0 then
		names = { "(no tools in StarterPack)" }
	end
	return names
end, "StarterPack", "add a tool from StarterPack, held like it is in game", function(v)
	local tool = StarterPack:FindFirstChild(v)
	if tool and tool:IsA("Tool") then
		addProp(tool)
	end
end).Parent = propRow
Ui.button("Add Selected", "primary", "add the selected tool / model / part from anywhere as a prop", function()
	local sel = Selection:Get()[1]
	if not (sel and (sel:IsA("Tool") or sel:IsA("Model") or sel:IsA("BasePart"))) then
		flash("select a tool, model or part first")
		return
	end
	if state.rig and sel:IsDescendantOf(state.rig) then
		flash("that's already part of the rig")
		return
	end
	addProp(sel)
end).Parent = propRow
Ui.button("Remove Prop", "ghost", "delete the selected prop from the animation", function()
	local name = selectedProp()
	if name then
		commit("Remove Prop", function()
			Props.remove(state, name)
			rescan()
			state.selJoint, state.selLane, state.selKey = nil, nil, nil
			gizmo:set(nil)
		end)
		onion:build(state)
	end
end).Parent = propRow
Ui.button("Attach Here", "ghost", "from the playhead on, the prop sticks to the Attach To part", function()
	local name = selectedProp()
	local target = name and Props.partFor(state, state.attachTarget)
	if name and not target then
		flash("pick a part in the attach dropdown first")
		return
	end
	if name then
		commit("Attach", function()
			AnimData.addEvent(state.anim, { t = state.time, kind = "attach", prop = name, to = target, name = "attach " .. name })
		end)
	end
end).Parent = propRow
Ui.button("Detach Here", "ghost", "from the playhead on, the prop is free (key it to throw it)", function()
	local name = selectedProp()
	if name then
		local pose = Props.poseAt(state, state.time)
		commit("Detach", function()
			AnimData.setKey(state.anim, name, state.time, pose[name], state.defStyle, state.defDir)
			AnimData.addEvent(state.anim, { t = state.time, kind = "attach", prop = name, to = "", name = "detach " .. name })
		end)
	end
end).Parent = propRow
local lookScale = Ui.textbox("scale 1", "prop scale for Key Look (1 = normal)")
local lookTrans = Ui.textbox("fade 0", "prop transparency for Key Look (0 = solid, 1 = invisible)")
lookScale.Parent = propRow
lookTrans.Parent = propRow
Ui.button("Key Look", "ghost", "key the prop's scale + transparency at the playhead (great for 3d vfx)", function()
	local name = selectedProp()
	if not name then
		return
	end
	local prop = state.anim.props[name]
	local sc = tonumber(lookScale.Text) or 1
	local tr = math.clamp(tonumber(lookTrans.Text) or 0, 0, 1)
	commit("Key Look", function()
		local list = prop.vis
		local key
		for _, k in list do
			if math.abs(k.t - state.time) < 1e-4 then
				key = k
			end
		end
		if key then
			key.sc, key.tr = sc, tr
		else
			key = { t = state.time, sc = sc, tr = tr, style = state.defStyle, dir = state.defDir }
			table.insert(list, key)
			AnimData.sort(list)
		end
		state.selKey, state.selLane = key, "@vis:" .. name
	end)
end).Parent = propRow

-- markers + shake
local evSec = Ui.section("Markers & Shake", inspector, 10)
infoLabel(evSec, "markers call your game code on that frame", 0)
local evRow = Ui.row(evSec, 1)
local markerBox = Ui.textbox("Hit", "marker name your scripts listen for (onMarker)")
markerBox.Parent = evRow
Ui.button("Add Marker", "primary", "adds a named marker at the playhead", function()
	if not state.rig then
		return
	end
	local name = markerBox.Text ~= "" and markerBox.Text or "Hit"
	commit("Add Marker", function()
		state.selKey = AnimData.addEvent(state.anim, { t = state.time, kind = "marker", name = name })
		state.selLane = "@events"
	end)
end).Parent = evRow
Ui.dropdown({ "Light", "Medium", "Heavy" }, "Medium", "camera shake strength", function(v)
	state.shakeStrength = v == "Light" and 0.5 or v == "Medium" and 1 or 2
end).Parent = evRow
Ui.button("Add Shake", "primary", "camera shake at the playhead (players see it in game)", function()
	if not state.rig then
		return
	end
	commit("Add Shake", function()
		local e = AnimData.addEvent(state.anim, { t = state.time, kind = "shake", name = "shake", strength = state.shakeStrength, dur = 0.35 })
		state.selKey, state.selLane = e, "@events"
		previewEvent(e)
	end)
end).Parent = evRow

-- editor for whatever event key is selected
local selSec = Ui.section("Selected Event", inspector, 11)
local selBody = new("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	LayoutOrder = 1,
	Parent = selSec,
}, { new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
local shownEvent

local function numField(e, key, label, default, hint, order, lo, hi)
	Ui.field(selBody, label, tostring(e[key] or default), hint, function(text, box)
		local n = tonumber(text)
		if n then
			if lo then
				n = math.clamp(n, lo, hi)
			end
			commit("Edit Event", function()
				e[key] = n
			end)
			previewEvent(e)
		else
			box.Text = tostring(e[key] or default)
		end
	end, order)
end
local function vecField(e, key, label, hint, order, count)
	local cur = e[key] and table.concat(e[key], ",") or ""
	Ui.field(selBody, label, cur, hint, function(text)
		local nums = {}
		for n in text:gmatch("-?[%d%.]+") do
			table.insert(nums, tonumber(n))
		end
		commit("Edit Event", function()
			e[key] = #nums == count and nums or nil
		end)
		previewEvent(e)
	end, order)
end

local function showEvent()
	local e = state.selLane == "@events" and state.selKey or nil
	if e == shownEvent then
		return
	end
	shownEvent = e
	for _, c in selBody:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	selSec.Visible = e ~= nil
	if not e then
		return
	end
	local title = infoLabel(selBody, string.format("%s  |  %s  |  %.2fs", e.kind, tostring(e.name), e.t), 0)
	title.TextColor3 = Theme.cream
	if e.kind == "sfx" then
		numField(e, "vol", "Volume", 0.5, "0 to 10", 1, 0, 10)
		numField(e, "pitch", "Speed", 1, "playback speed / pitch", 2, 0.05, 5)
		numField(e, "start", "Start at (s)", 0, "skip into the sound", 3, 0, 600)
		numField(e, "len", "Length (s)", 0, "0 = full sound", 4, 0, 600)
		numField(e, "fadeIn", "Fade in (s)", 0, "fade in time", 5, 0, 30)
		numField(e, "fadeOut", "Fade out (s)", 0, "fade out time", 6, 0, 30)
	elseif e.kind == "vfx" then
		numField(e, "size", "Size x", 1, "size multiplier", 1, 0.05, 50)
		numField(e, "amount", "Amount x", 1, "particle amount multiplier", 2, 0.05, 20)
		numField(e, "speed", "Speed x", 1, "particle speed multiplier", 3, 0, 20)
		numField(e, "dur", "Duration (s)", 0.5, "how long looping emitters stay on", 4, 0.05, 30)
		numField(e, "light", "Glow", 1, "light emission 0-1", 5, 0, 1)
		vecField(e, "color", "Colour r,g,b", "blank = original colours", 6, 3)
		vecField(e, "offset", "Offset x,y,z", "studs from the part", 7, 3)
	elseif e.kind == "shake" then
		numField(e, "strength", "Strength", 1, "how hard it shakes", 1, 0, 10)
		numField(e, "dur", "Duration (s)", 0.35, "how long it shakes", 2, 0.05, 5)
	elseif e.kind == "marker" then
		Ui.field(selBody, "Name", tostring(e.name), "what onMarker receives", function(text)
			if text ~= "" then
				commit("Edit Marker", function()
					e.name = text
				end)
			end
		end, 1)
	elseif e.kind == "attach" then
		infoLabel(selBody, e.to ~= "" and ("sticks to " .. e.to) or "free from here", 1)
	elseif e.kind == "plant" then
		infoLabel(selBody, e.on and (e.foot .. " planted from here") or (e.foot .. " lifted from here"), 1)
	end
	if e.part and e.kind ~= "attach" then
		Ui.field(selBody, "On part", e.part, "which part it plays on", function(text)
			if state.rig:FindFirstChild(text, true) then
				commit("Edit Event", function()
					e.part = text
				end)
			end
		end, 9)
	end
	local btns = Ui.row(selBody, 10)
	Ui.button("Preview", "ghost", "play it now", function()
		previewEvent(e)
	end).Parent = btns
	Ui.button("Duplicate", "ghost", "copy it to the playhead", function()
		commit("Duplicate Event", function()
			local copy = table.clone(e)
			copy.t = state.time
			state.selKey = AnimData.addEvent(state.anim, copy)
		end)
	end).Parent = btns
end
selSec.Visible = false

-- animation settings
local animSec = Ui.section("Animation", inspector, 12)
local animRow = Ui.row(animSec, 1)
local loopBtn
loopBtn = Ui.button("Loop", "ghost", "does the exported animation loop", function()
	commit("Loop", function()
		state.anim.loop = not state.anim.loop
	end)
end)
loopBtn.Parent = animRow
local prioDrop, setPrioText = Ui.dropdown({ "Core", "Idle", "Movement", "Action", "Action2", "Action3", "Action4" }, "Action", "animation priority in game", function(v)
	commit("Priority", function()
		state.anim.priority = v
	end)
end)
prioDrop.Parent = animRow
local idBox = Ui.textbox("anim id", "paste the uploaded animation id here so KineticPlayer can play it", function(text)
	if not state.rig then
		return
	end
	local id = text:match("%d+") or ""
	commit("Anim ID", function()
		state.anim.animId = id
		local pkgs = ReplicatedStorage:FindFirstChild("KineticAnims")
		local pkg = pkgs and pkgs:FindFirstChild(state.rig.Name .. "_Anim")
		if pkg then
			pkg:SetAttribute("AnimationId", id)
		end
	end)
	if id ~= "" then
		flash("anim id saved")
	end
end)
idBox.Parent = animRow

refreshInspector = function()
	showEvent()
	jointName.Text = state.selJoint or "nothing selected"
	local key = state.selKey
	local isEvent = state.selLane == "@events"
	if key and isEvent then
		easeInfo.Text = string.format("%s at %.2fs", tostring(key.name), key.t)
	elseif key then
		easeInfo.Text = string.format("%s key at %.2fs", state.selLane == "@camera" and "camera" or "joint", key.t)
	else
		easeInfo.Text = "default for new keys"
	end
	local useKey = key and not isEvent
	setStyleText(useKey and key.style or state.defStyle)
	setDirText(useKey and key.dir or state.defDir)
	Ui.setActive(loopBtn, state.anim.loop)
	Ui.setActive(groundBtn, state.anim.ground == true)
	if not sinkBox:IsFocused() then
		sinkBox.Text = "sink " .. tostring(state.anim.sink or 0)
	end
	if not floorBox:IsFocused() then
		floorBox.Text = state.anim.floor and string.format("%.2f", state.anim.floor) or ""
	end
	setPrioText(state.anim.priority)
	if not idBox:IsFocused() then
		idBox.Text = state.anim.animId or ""
	end
end

-- timeline
timeline = Timeline.new(timelineHolder, {
	getState = function()
		return state
	end,
	scrub = function(t)
		play(false)
		setTime(t)
	end,
	selectJoint = selectJoint,
	selectKey = function(lane, key)
		state.selLane = lane
		state.selKey = key
		if state.jointByName[lane] then
			state.selJoint = lane
			gizmo:set(state.jointByName[lane])
		end
		play(false)
		setTime(key.t)
		timeline:rebuild()
		refreshInspector()
	end,
	moveKey = function(lane, key, t, final)
		if final then
			commit("Move Key", function()
				AnimData.settle(state.anim, lane, key)
			end)
			setTime(key.t)
		else
			key.t = t
			AnimData.sort(AnimData.list(state.anim, lane))
			timeline:rebuild()
			applyPose()
		end
	end,
	deleteKey = function(lane, key)
		commit("Delete Key", function()
			AnimData.removeKey(state.anim, lane, key)
			if state.selKey == key then
				state.selKey = nil
			end
		end)
	end,
})

-- undo/redo reloads from the saved string
local function reload()
	if state.rig and state.rig.Parent then
		rescan()
		state.anim = Store.load(state.rig) or AnimData.new()
		state.selKey = nil
		shownEvent = false
		onion:build(state)
		state.time = math.min(state.time, state.anim.length)
		refreshAll()
	elseif state.rig then
		loadRig(nil)
	end
end
ChangeHistoryService.OnUndo:Connect(reload)
ChangeHistoryService.OnRedo:Connect(reload)

-- open / close
animButton.Click:Connect(function()
	animWidget.Enabled = not animWidget.Enabled
	if animWidget.Enabled then
		toolsWidget.Enabled = true
	end
end)
toolsButton.Click:Connect(function()
	toolsWidget.Enabled = not toolsWidget.Enabled
end)
toolsWidget:GetPropertyChangedSignal("Enabled"):Connect(function()
	toolsButton:SetActive(toolsWidget.Enabled)
end)
animWidget:GetPropertyChangedSignal("Enabled"):Connect(function()
	animButton:SetActive(animWidget.Enabled)
	if not animWidget.Enabled then
		play(false)
		resetRig()
		gizmo:set(nil)
		onion:clear()
		plateFolder.Parent = nil
		if state.camView and state.savedCam then
			workspace.CurrentCamera.CFrame = state.savedCam.cf
			workspace.CurrentCamera.FieldOfView = state.savedCam.fov
		end
		state.camView = false
		Ui.setActive(camViewBtn, false)
		plugin:Deactivate()
	elseif state.rig then
		onion:build(state)
		selectJoint(state.selJoint)
		applyPose()
	end
end)
animButton:SetActive(animWidget.Enabled)
toolsButton:SetActive(toolsWidget.Enabled)

plugin.Unloading:Connect(function()
	stopLoop()
	plateFolder:Destroy()
	resetRig()
	onion:clear()
	gizmo:destroy()
end)

refreshAll()
