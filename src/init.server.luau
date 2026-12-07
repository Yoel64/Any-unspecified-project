local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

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
local Window = require(script.Window)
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

-- folds and tabs remember how you left them
Ui.store = {
	get = function(k)
		return plugin:GetSetting("kin_" .. k)
	end,
	set = function(k, v)
		plugin:SetSetting("kin_" .. k, v)
	end,
}

-- floating windows in the viewport
local animWin = Window.new(plugin, "KineticAnimator", "KINETIC", {
	accent = "ANIMATOR",
	minSize = Vector2.new(640, 170),
	size = function(vp)
		return Vector2.new(math.min(980, vp.X - 60), 330)
	end,
	pos = function(vp, size)
		return Vector2.new((vp.X - size.X) / 2, vp.Y - size.Y - 16)
	end,
})
local toolsWin = Window.new(plugin, "KineticTools", "INSPECTOR", {
	minSize = Vector2.new(260, 220),
	size = function(vp)
		return Vector2.new(296, math.min(520, vp.Y - 330))
	end,
	pos = function(vp, size)
		return Vector2.new(vp.X - size.X - 16, 16)
	end,
})
local animWidget = animWin.gui
local toolsWidget = toolsWin.gui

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

local gizmo = Gizmo.new(plugin:GetMouse())
gizmo.frames = function(j)
	local world = Rig.solveWorld(state.joints, state.root.Name, function(n)
		return state.jointByName[n].pose
	end)
	local rootCF = state.root.CFrame
	return rootCF * world[j.parent] * j.c0, rootCF * world[j.name]
end
gizmo.rigRotation = function()
	return state.root.CFrame.Rotation
end
local onion = Onion.new()
local timeline
local refreshInspector, updateTransport, syncTransform, spaceBtn

-- main window: toolbar, timeline, status bar
local TOOL_H, STATUS_H = 36, 22
local animRoot = animWin.body
Ui.overlay = animWin.overlay

local function hairline(parent, top)
	return new("Frame", {
		BackgroundColor3 = Theme.cream,
		BackgroundTransparency = 0.91,
		BorderSizePixel = 0,
		Position = top and UDim2.new() or UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = parent,
	})
end

local toolBar = new("Frame", {
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = Theme.glassPanel,
	BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 0, TOOL_H),
	Parent = animRoot,
})
hairline(toolBar)
Ui.grain(toolBar, 0)
local function toolGroup(anchor, x)
	return new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(anchor, 0),
		Position = UDim2.new(anchor, x, 0, 0),
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = toolBar,
	}, { Ui.list(Enum.FillDirection.Horizontal, 6) })
end
local leftGroup = toolGroup(0, 10)
local midGroup = toolGroup(0.5, 0)
local rightGroup = toolGroup(1, -10)

local statusBar = new("Frame", {
	BackgroundColor3 = Theme.ink,
	BackgroundTransparency = 0.45,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 0, 1, -STATUS_H),
	Size = UDim2.new(1, 0, 0, STATUS_H),
	Parent = animRoot,
})
hairline(statusBar, true)
local hintBar = new("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -190, 1, 0),
	Text = "",
	TextColor3 = Theme.creamMute,
	TextSize = 11,
	FontFace = Theme.font,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = statusBar,
}, { Ui.padding(10, 0) })

-- zoom slider
local zoomTrack = new("TextButton", {
	AutoButtonColor = false,
	Text = "",
	BackgroundColor3 = Theme.cream,
	BackgroundTransparency = 0.85,
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -24, 0.5, 0),
	Size = UDim2.fromOffset(90, 4),
	Parent = statusBar,
}, { Ui.corner(2) })
local zoomFill = new("Frame", {
	BackgroundColor3 = Theme.crimson2,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(0, 1),
	Parent = zoomTrack,
}, { Ui.corner(2) })
local zoomKnob = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.fromOffset(10, 10),
	BackgroundColor3 = Theme.cream,
	BorderSizePixel = 0,
	Parent = zoomTrack,
}, { Ui.corner(5), Ui.stroke(Theme.crimson2, 0, 2) })
new("TextLabel", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -122, 0, 0),
	Size = UDim2.new(0, 40, 1, 0),
	Text = "zoom",
	TextColor3 = Theme.creamMute,
	TextSize = 11,
	FontFace = Theme.font,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = statusBar,
})
Ui.hint(zoomTrack, "zoom the timeline in, scroll over it to pan")

local timelineHolder = new("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, TOOL_H),
	Size = UDim2.new(1, 0, 1, -TOOL_H - STATUS_H),
	Parent = animRoot,
})

-- inspector: tabs, selected card, pages
local toolsRoot = toolsWin.body
local TABS = { "Pose", "Keys", "Feet", "Props", "FX", "Cam" }
local TAB_H, CARD_H = 34, 62
local tabBar = new("Frame", {
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = Theme.glassPanel,
	BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 0, TAB_H),
	Parent = toolsRoot,
}, {
	Ui.padding(5, 4),
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }),
})
hairline(tabBar)
local cardHolder = new("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, TAB_H),
	Size = UDim2.new(1, 0, 0, CARD_H),
	Parent = toolsRoot,
}, { new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 4) }) })
local pageHolder = new("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, TAB_H + CARD_H),
	Size = UDim2.new(1, 0, 1, -TAB_H - CARD_H),
	Parent = toolsRoot,
})

local pages, tabBtns = {}, {}
local currentTab
local function openTab(name)
	currentTab = name
	for n, page in pages do
		local on = n == name
		page.Visible = on
		local b = tabBtns[n]
		b.BackgroundTransparency = on and 0.62 or 1
		b.TextColor3 = on and Theme.cream or Theme.creamMute
		b.Line.Visible = on
	end
	Ui.store.set("tab", name)
end
for i, name in TABS do
	pages[name] = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.crimson2,
		Visible = false,
		Parent = pageHolder,
	}, {
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			PaddingTop = UDim.new(0, 4),
			PaddingBottom = UDim.new(0, 12),
		}),
		new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local b = new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Theme.crimson2,
		BackgroundTransparency = 1,
		Size = UDim2.new(1 / #TABS, -3 * (#TABS - 1) / #TABS, 1, 0),
		Text = name,
		TextColor3 = Theme.creamMute,
		TextSize = 12,
		FontFace = Theme.fontSemi,
		LayoutOrder = i,
		Parent = tabBar,
	}, {
		Ui.corner(6),
		Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(120, 100, 100), 90),
		new("Frame", {
			Name = "Line",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, -10, 0, 2),
			BackgroundColor3 = Theme.redHint,
			BorderSizePixel = 0,
			Visible = false,
		}),
	})
	tabBtns[name] = b
	b.MouseEnter:Connect(function()
		if currentTab ~= name then
			b.TextColor3 = Theme.cream
		end
	end)
	b.MouseLeave:Connect(function()
		if currentTab ~= name then
			b.TextColor3 = Theme.creamMute
		end
	end)
	b.Activated:Connect(function()
		openTab(name)
	end)
end
local savedTab = Ui.store.get("tab")
openTab(table.find(TABS, savedTab or "") and savedTab or "Pose")

-- what you've got picked, always on top
local card = new("Frame", {
	BackgroundColor3 = Theme.crimson2,
	BackgroundTransparency = 0.78,
	Size = UDim2.fromScale(1, 1),
	Parent = cardHolder,
}, {
	Ui.corner(9),
	Ui.stroke(Theme.crimson2, 0.45),
	Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(110, 90, 90), 120),
})
Ui.grain(card, 0)
local cardIcon = new("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 9, 0.5, 0),
	Size = UDim2.fromOffset(30, 30),
	BackgroundColor3 = Theme.ink,
	BackgroundTransparency = 0.35,
	Parent = card,
}, { Ui.corner(7) })
local cardDiamond = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(10, 10),
	Rotation = 45,
	BackgroundColor3 = Theme.cream,
	BorderSizePixel = 0,
	Parent = cardIcon,
}, { Ui.corner(2) })
local cardTitle = new("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(48, 8),
	Size = UDim2.new(1, -124, 0, 18),
	Text = "",
	TextColor3 = Theme.cream,
	TextSize = 15,
	FontFace = Theme.fontBold,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = card,
})
local cardSub = new("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(48, 27),
	Size = UDim2.new(1, -124, 0, 14),
	Text = "",
	TextColor3 = Theme.creamDim,
	TextSize = 11,
	FontFace = Theme.font,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = card,
})

local idleHint = "drag a limb to pose it  ·  scrub the ruler  ·  right click a key to delete it"
local function setHint(text)
	hintBar.Text = text or (state.rig and idleHint or "spawn a rig from the rig picker, or select one and pick Use Selected")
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

-- every menu item and shortcut points in here
local actions = {}
local function run(name)
	local fn = actions[name]
	if fn then
		fn()
	end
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

-- studio doesnt render Transform in edit mode, so the pose gets baked into C0
local function syncMotors()
	for _, j in state.joints do
		local m = j.motor
		if m.Parent then
			local want = j.c0 * j.pose
			if m.C0 ~= want then
				if m:GetAttribute("KineticC0") ~= j.c0 then
					m:SetAttribute("KineticC0", j.c0)
				end
				m.C0 = want
			end
		end
	end
end

local function motorPose()
	local pose = {}
	for _, j in state.joints do
		pose[j.name] = j.pose
	end
	return pose
end

local function applyPose()
	if not state.rig then
		return
	end
	local pose = Props.poseAt(state, state.time)
	for _, j in state.joints do
		j.pose = pose[j.name]
	end
	syncMotors()
	Props.applyLook(state, state.time)
	applyCamera()
	onion:update(state)
	if not state.playing then
		drawPlates(pose)
	end
	gizmo:refresh()
	if syncTransform then
		syncTransform()
	end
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

-- puts the rig back to its rest pose
local function resetRig()
	for _, j in state.joints do
		j.pose = CFrame.identity
		local m = j.motor
		if m.Parent then
			m.C0 = j.c0
			m.Transform = CFrame.identity
			m:SetAttribute("KineticC0", nil)
		end
	end
	if state.rig and state.rig.Parent then
		Props.resetLook(state)
	end
end

-- re-read joints after props get added / removed
local function rescan()
	local old = state.jointByName
	state.joints, state.root = Rig.getJoints(state.rig)
	state.jointByName, state.jointByPart = {}, {}
	for _, j in state.joints do
		j.pose = old[j.name] and old[j.name].pose or CFrame.identity
		state.jointByName[j.name] = j
		state.jointByPart[j.part1] = j
	end
	-- visible parts only, so the invisible root never steals a click
	local visible = {}
	for _, d in state.rig:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.98 then
			table.insert(visible, d)
		end
	end
	state.pickParams = RaycastParams.new()
	state.pickParams.FilterType = Enum.RaycastFilterType.Include
	state.pickParams.FilterDescendantsInstances = visible
end

RunService.PreRender:Connect(function()
	if state.rig then
		syncMotors()
	end
end)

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
		Rig.repairSkin(model)
		rescan()
		state.anim = Store.load(model) or AnimData.new()
		-- studio's blue selection box fights the outline, so drop it
		Selection:Set({})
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
				local k = AnimData.setKey(state.anim, name, state.time, j.pose, state.defStyle, state.defDir)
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
			return state.jointByName[n].pose
		end)
		local propWorld = world[j.parent] * j.c0 * j.pose * j.c1:Inverse()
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
					j.pose = pose[n]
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
		state.jointByName[n].pose = pose[n]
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
-- what a click on this part would grab: joint or foot plate, plus what to outline
local function pickAt(target)
	if not (state.rig and target) then
		return nil
	end
	if target.Parent == plateFolder and target:GetAttribute("Foot") then
		for _, def in Feet.list(state) do
			if def.foot == target:GetAttribute("Foot") then
				return nil, def, target
			end
		end
		return nil
	end
	if not target:IsDescendantOf(state.rig) then
		return nil
	end
	if target.Transparency >= 0.98 and state.pickParams then
		local ray = mouse.UnitRay
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, state.pickParams)
		target = hit and hit.Instance
		if not target then
			return nil
		end
	end
	if target.Parent and target.Parent:IsA("Accessory") then
		local weld = target:FindFirstChildWhichIsA("JointInstance")
		if weld then
			target = weld.Part0 == target and weld.Part1 or weld.Part0
		end
	end
	local j = target and state.jointByPart[target]
	local outline = target
	if not j and target then
		local propModel = target:FindFirstAncestorWhichIsA("Model")
		local propName = propModel and propModel:GetAttribute("KineticProp")
		j = propName and state.jointByName[propName]
		outline = propModel
	end
	return j, nil, j and outline
end

local function clickPick(drag)
	local j, plate = pickAt(mouse.Target)
	if plate then
		selectPlate(plate)
		if drag then
			startFree()
		end
	elseif j then
		if state.selJoint ~= j.name or gizmo.custom then
			selectJoint(j.name)
		end
		-- resize uses its handles only, clicking just picks
		if drag and gizmo.mode ~= "Resize" then
			startFree()
		end
	end
end

mouse.Button1Down:Connect(function()
	if not state.rig or gizmo.hovering or Window.over(mouse.X, mouse.Y) then
		return
	end
	clickPick(true)
end)

-- subtle red outline on whatever a click would grab
local hoverLine = Instance.new("Highlight")
hoverLine.Name = "KineticHover"
hoverLine.Archivable = false
hoverLine.DepthMode = Enum.HighlightDepthMode.Occluded
hoverLine.FillColor = Theme.crimson2
hoverLine.FillTransparency = 0.92
hoverLine.OutlineColor = Theme.crimson2
hoverLine.OutlineTransparency = 0.25

local function updateHover()
	local show
	if state.rig and not free and not gizmo.dragging and not Window.over(mouse.X, mouse.Y) then
		local j, plate, outline = pickAt(mouse.Target)
		if plate or (j and j.name ~= state.selJoint) then
			show = outline
		end
	end
	if hoverLine.Adornee ~= show then
		hoverLine.Adornee = show
		hoverLine.Parent = show and workspace.CurrentCamera or nil
	end
end
mouse.Move:Connect(updateHover)
mouse.Button1Down:Connect(updateHover)
gizmo.onClickThrough = function()
	clickPick(false)
	updateHover()
end

for _, w in { animWin, toolsWin } do
	w.Focused:Connect(function()
		if state.rig then
			plugin:Activate(true)
		end
	end)
end

-- rig actions
local function spawnRig(kind)
	local ok, model = record("Spawn " .. kind, function()
		return Rig.spawn(kind)
	end)
	if ok and model then
		loadRig(model)
	else
		flash("spawn failed, check output")
	end
end
for _, kind in Rig.spawnKinds do
	actions["Spawn " .. kind] = function()
		spawnRig(kind)
	end
end
actions["Use Selected"] = function()
	local sel = Selection:Get()[1]
	local model = sel and Rig.find(sel)
	if model then
		loadRig(model)
	else
		flash("that's not a rig. for normal parts use Make Animatable")
	end
end
actions["Make Animatable"] = function()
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
		loadRig(model)
	end
end
local rigMenu = {}
for _, kind in Rig.spawnKinds do
	table.insert(rigMenu, "Spawn " .. kind)
end
table.insert(rigMenu, "-")
table.insert(rigMenu, "Use Selected")
table.insert(rigMenu, "Make Animatable")

-- menu bar in the title
local menus = {
	{ "File", { "Export", "-", "Reset Window Layout" } },
	{ "Edit", { "Undo", "Redo", "-", "Copy Pose", "Paste Pose", "Mirror Flip", "Left > Right", "Right > Left" } },
	{ "Rig", rigMenu },
	{ "Keys", { "Key Joint", "Key All", "Delete Key", "Reset Joint", "-", "Previous Key", "Next Key" } },
	{ "Camera", { "Key Camera", "Camera View" } },
	{ "Effects", { "Add VFX", "Add SFX", "Add Marker", "Add Shake", "-", "Open Effects Tab" } },
	{ "View", { "Inspector", "Onion Skin", "Foot Plates", "-", "Reset Window Layout" } },
}
for i, m in menus do
	local b = new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Theme.cream,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 0, 0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = m[1],
		TextColor3 = Theme.creamDim,
		TextSize = 12,
		FontFace = Theme.fontSemi,
		LayoutOrder = i,
		Parent = animWin.titleRow,
	}, { Ui.corner(5), Ui.padding(7, 0) })
	b.MouseEnter:Connect(function()
		b.BackgroundTransparency = 0.9
		b.TextColor3 = Theme.cream
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundTransparency = 1
		b.TextColor3 = Theme.creamDim
	end)
	b.Activated:Connect(function()
		Ui.openMenu(b, m[2], run)
	end)
end
actions["Undo"] = function()
	ChangeHistoryService:Undo()
end
actions["Redo"] = function()
	ChangeHistoryService:Redo()
end
actions["Reset Window Layout"] = function()
	animWin:reset()
	toolsWin:reset()
end
actions["Inspector"] = function()
	toolsWidget.Enabled = not toolsWidget.Enabled
end
actions["Open Effects Tab"] = function()
	toolsWidget.Enabled = true
	openTab("FX")
end

-- toolbar: rig picker
local rigChip = Ui.button("", "ghost", "pick a rig: spawn one, use the selected rig, or make parts animatable")
rigChip.RichText = true
rigChip.Size = UDim2.fromOffset(0, 26)
rigChip.Parent = leftGroup
local rigDot = new("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 0, 0.5, 0),
	Size = UDim2.fromOffset(7, 7),
	BackgroundColor3 = Theme.creamMute,
	BorderSizePixel = 0,
	Parent = rigChip,
}, { Ui.corner(4) })
rigChip.LayoutOrder = 1
Ui.chevron(rigChip)
rigChip.Activated:Connect(function()
	Ui.openMenu(rigChip, rigMenu, run)
end)

-- x next to the chip: stop animating, rig goes back to rest
actions["Stop Animating"] = function()
	if state.rig then
		local name = state.rig.Name
		play(false)
		loadRig(nil)
		flash("stopped animating " .. name .. ", it's back in its rest pose")
	end
end
local rigStop = Ui.button("×", "ghost", "stop animating this rig (it goes back to its rest pose, keys stay saved)", actions["Stop Animating"], 26)
rigStop.Size = UDim2.fromOffset(26, 26)
rigStop.TextSize = 16
rigStop.LayoutOrder = 2
rigStop.Visible = false
rigStop.Parent = leftGroup

-- global / local axes, right where you need it
spaceBtn = Ui.button("Global", "ghost", "Global = arrows follow the character's directions, Local = they follow the part's own tilt  (L)", function()
	run("Toggle Space")
end, 64)
spaceBtn.Size = UDim2.fromOffset(64, 26)
spaceBtn.LayoutOrder = 3
spaceBtn.Parent = leftGroup

-- transport
local transport = new("Frame", {
	BackgroundColor3 = Theme.ink,
	BackgroundTransparency = 0.45,
	Size = UDim2.fromOffset(0, 26),
	AutomaticSize = Enum.AutomaticSize.X,
	LayoutOrder = 1,
	Parent = midGroup,
}, { Ui.corner(8), Ui.stroke(Theme.cream, 0.9), Ui.padding(3, 3), Ui.list(Enum.FillDirection.Horizontal, 2) })
local function tbtn(text, hint, fn, order, w)
	local b = new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Theme.cream,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(w or 26, 20),
		Text = text,
		TextColor3 = Theme.creamDim,
		TextSize = 11,
		FontFace = Theme.fontBold,
		LayoutOrder = order,
		Parent = transport,
	}, { Ui.corner(5) })
	b.MouseEnter:Connect(function()
		if not b:GetAttribute("Hot") then
			b.BackgroundTransparency = 0.9
		end
	end)
	b.MouseLeave:Connect(function()
		if not b:GetAttribute("Hot") then
			b.BackgroundTransparency = 1
		end
	end)
	Ui.hint(b, hint)
	b.Activated:Connect(fn)
	return b
end

local function keyTimes()
	local ts = {}
	local lists = {}
	if state.selJoint and state.anim.tracks[state.selJoint] then
		lists = { state.anim.tracks[state.selJoint] }
	else
		for _, list in state.anim.tracks do
			table.insert(lists, list)
		end
		table.insert(lists, state.anim.events)
	end
	for _, list in lists do
		for _, k in list do
			table.insert(ts, k.t)
		end
	end
	return ts
end
local function jumpKey(dir)
	local best
	for _, t in keyTimes() do
		if dir > 0 and t > state.time + 1e-4 and (not best or t < best) then
			best = t
		elseif dir < 0 and t < state.time - 1e-4 and (not best or t > best) then
			best = t
		end
	end
	if best then
		play(false)
		setTime(best)
	end
end
actions["Previous Key"] = function()
	jumpKey(-1)
end
actions["Next Key"] = function()
	jumpKey(1)
end

tbtn("|◀", "jump to the start", function()
	play(false)
	setTime(0)
end, 1)
tbtn("◀", "previous key (selected track, or any track)", actions["Previous Key"], 2)
local playBtn = tbtn("▶", "play / pause  (Space)", function()
	play(not state.playing)
end, 3, 36)
playBtn:SetAttribute("Hot", true)
playBtn.BackgroundColor3 = Theme.cream
playBtn.BackgroundTransparency = 0
playBtn.TextColor3 = Theme.crimson
Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(225, 205, 188)).Parent = playBtn
tbtn("▶", "next key", actions["Next Key"], 4)
tbtn("▶|", "jump to the end", function()
	play(false)
	setTime(state.anim.length)
end, 5)
local loopBtn = tbtn("LOOP", "loop the animation (also loops in game)", function()
	if state.rig then
		commit("Loop", function()
			state.anim.loop = not state.anim.loop
		end)
	end
end, 6, 40)
loopBtn:SetAttribute("Hot", true)
loopBtn.TextSize = 10

-- time readout
local timeLabel = new("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(0, 26),
	AutomaticSize = Enum.AutomaticSize.X,
	Text = "00:00.00",
	TextColor3 = Theme.cream,
	TextSize = 16,
	FontFace = Theme.mono,
	LayoutOrder = 2,
	Parent = midGroup,
}, { new("UIPadding", { PaddingLeft = UDim.new(0, 4) }) })
local lengthBox = Ui.textbox("2.00", "animation length in seconds, type to change", function(text, box)
	local n = tonumber(text:match("[%d%.]+") or "")
	if n and n > 0 and state.rig then
		commit("Length", function()
			state.anim.length = math.max(n, AnimData.lastKeyTime(state.anim), 1 / state.anim.fps)
			state.time = math.min(state.time, state.anim.length)
		end)
	end
	box.Text = string.format("/ %.2f", state.anim.length)
end, 58)
lengthBox.FontFace = Theme.mono
lengthBox.TextColor3 = Theme.creamMute
lengthBox.TextSize = 11
lengthBox.BackgroundTransparency = 1
lengthBox:FindFirstChildWhichIsA("UIStroke").Transparency = 1
lengthBox.LayoutOrder = 3
lengthBox.Parent = midGroup
lengthBox.Focused:Connect(function()
	lengthBox.Text = string.format("%.2f", state.anim.length)
end)
local frameChip = new("TextLabel", {
	BackgroundColor3 = Theme.crimson2,
	BackgroundTransparency = 0.85,
	Size = UDim2.fromOffset(0, 20),
	AutomaticSize = Enum.AutomaticSize.X,
	Text = "F 0",
	TextColor3 = Theme.redHint,
	TextSize = 11,
	FontFace = Theme.mono,
	LayoutOrder = 4,
	Parent = midGroup,
}, { Ui.corner(5), Ui.stroke(Theme.crimson2, 0.55), Ui.padding(7, 0) })

-- right side
local speedDrop = Ui.dropdown({ "0.25x", "0.5x", "1x", "2x" }, "1x", "preview speed (doesn't change the export)", function(v)
	state.speed = tonumber(v:sub(1, -2))
end, 62)
speedDrop.LayoutOrder = 1
speedDrop.Parent = rightGroup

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
actions["Export"] = export
local exportBtn = Ui.button("Export", "accent", "packs the animation + camera + effects and opens the upload window", export, 72)
exportBtn.Size = UDim2.fromOffset(72, 26)
exportBtn.LayoutOrder = 2
exportBtn.Parent = rightGroup

local shownRig
updateTransport = function()
	playBtn.Text = state.playing and "II" or "▶"
	local t = state.time
	timeLabel.Text = string.format("%02d:%05.2f", math.floor(t / 60), t % 60)
	frameChip.Text = "F " .. math.floor(t * state.anim.fps + 0.5)
	if not lengthBox:IsFocused() then
		lengthBox.Text = string.format("/ %.2f", state.anim.length)
	end
	local loopOn = state.rig ~= nil and state.anim.loop
	loopBtn.BackgroundColor3 = Theme.crimson2
	loopBtn.BackgroundTransparency = loopOn and 0.4 or 1
	loopBtn.TextColor3 = loopOn and Theme.cream or Theme.creamMute
	if shownRig ~= (state.rig or false) then
		shownRig = state.rig or false
		if state.rig then
			rigChip.Text = string.format('   <b>%s</b>  <font color="#6F6660">%s</font>', state.rig.Name, tostring(state.rig:GetAttribute("KineticRig") or "Rig"))
			rigDot.BackgroundColor3 = Color3.fromRGB(79, 209, 139)
			animWin.statusSlot.Text = state.rig.Name .. " · autosaved"
		else
			rigChip.Text = '   <b>No rig</b>  <font color="#6F6660">pick</font>'
			rigDot.BackgroundColor3 = Theme.creamMute
			animWin.statusSlot.Text = ""
		end
		rigStop.Visible = state.rig ~= nil
		setHint(nil)
	end
end

-- inspector helpers
local function needJoint()
	local j = state.jointByName[state.selJoint]
	if not j then
		flash("pick a joint first (click a body part or a track)")
	end
	return j
end
local function needRig()
	if not state.rig then
		flash("load a rig first")
	end
	return state.rig ~= nil
end
local function cell(parent, widget)
	widget.Size = UDim2.fromScale(1, 1)
	widget.AutomaticSize = Enum.AutomaticSize.None
	widget.Parent = parent
	return widget
end
local function place(widget, parent, order)
	widget.LayoutOrder = order
	widget.Parent = parent
	return widget
end

-- ============ POSE TAB ============

-- transform
local trBody, trSummary = Ui.section("Transform", pages.Pose, 1, true)
local setModeSeg
local function setMode(v)
	state.ikOn = v == "IK"
	gizmo:setMode(v == "IK" and "Move" or v)
	setModeSeg(v)
	trSummary(v)
	if v == "IK" then
		flash("IK: drag a hand or foot and the whole arm / leg follows")
	elseif v == "Resize" then
		flash("resize works on props and tools (roblox animations can't scale body parts)")
	end
end
local modeSeg
local function keyTag(name, key)
	return string.format('%s <font color="#6F6660" size="10">%s</font>', name, key)
end
modeSeg, setModeSeg = Ui.segmented(
	{ "Rotate", "Move", "Resize", "IK" },
	"Rotate",
	"X rotate · Z move · V resize props · IK drags hands / feet and the limb follows",
	setMode,
	{ keyTag("Rotate", "X"), keyTag("Move", "Z"), keyTag("Resize", "V"), "IK" }
)
place(modeSeg, trBody, 1)
trSummary("Rotate")

local axisColors = { Color3.fromRGB(224, 86, 106), Color3.fromRGB(127, 209, 143), Color3.fromRGB(111, 168, 239) }
local rotBoxes, posBoxes = {}, {}
local function readBoxes()
	local r, p = {}, {}
	for i = 1, 3 do
		r[i] = tonumber(rotBoxes[i].Text:match("-?[%d%.]+") or "") or 0
		p[i] = tonumber(posBoxes[i].Text:match("-?[%d%.]+") or "") or 0
	end
	return r, p
end
local function commitBoxes()
	local j = state.jointByName[state.selJoint]
	if not j then
		return
	end
	local r, p = readBoxes()
	j.pose = CFrame.new(p[1], p[2], p[3]) * CFrame.fromEulerAnglesXYZ(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
	keyJoints("Edit Transform", { j.name })
end
local function axisRow(list, labelText, hint, order)
	Ui.caption(trBody, labelText, order)
	local row = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = order + 1,
		Parent = trBody,
	}, { Ui.list(Enum.FillDirection.Horizontal, 5) })
	for i, letter in { "X", "Y", "Z" } do
		local box = Ui.axisBox(letter, axisColors[i], hint, function()
			commitBoxes()
		end)
		box.Size = UDim2.new(1 / 3, -4, 1, 0)
		box.LayoutOrder = i
		box.Parent = row
		list[i] = box
	end
end
axisRow(rotBoxes, "rotation  °", "type an angle and press enter to key it", 2)
axisRow(posBoxes, "offset  studs", "type an offset and press enter to key it", 4)

syncTransform = function()
	local j = state.jointByName[state.selJoint]
	for i = 1, 3 do
		if rotBoxes[i]:IsFocused() or posBoxes[i]:IsFocused() then
			return
		end
	end
	if not j then
		for i = 1, 3 do
			rotBoxes[i].Text = "-"
			posBoxes[i].Text = "-"
		end
		return
	end
	local cf = j.pose
	local rx, ry, rz = cf:ToEulerAnglesXYZ()
	local r = { rx, ry, rz }
	local p = cf.Position
	local pp = { p.X, p.Y, p.Z }
	for i = 1, 3 do
		rotBoxes[i].Text = string.format("%.1f", math.deg(r[i]))
		posBoxes[i].Text = string.format("%.2f", pp[i])
	end
end

local trRow = Ui.row(trBody, 6)
cell(trRow, (Ui.dropdown({ "Snap Off", "Snap 5°", "Snap 15°", "Snap 45°" }, "Snap Off", "rotation snap", function(v)
	gizmo.snap = tonumber(v:match("%d+") or "") or 0
end)))
cell(trRow, Ui.button("Reset Joint", "ghost", "put the selected joint back to rest and key it", function()
	run("Reset Joint")
end))

-- easing
local easeBody, easeSummary = Ui.section("Easing", pages.Pose, 2)
local easeInfo = Ui.caption(easeBody, "default for new keys", 0)
local easeGrid = new("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	LayoutOrder = 1,
	Parent = easeBody,
}, {
	new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -4, 0, 44),
		CellPadding = UDim2.fromOffset(5, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local easeCards = {}
local shownStyle, shownDir
local function setEase(field, v)
	local key = state.selKey
	if key and state.selLane ~= "@events" and key.style then
		commit("Easing", function()
			key[field] = v
		end)
	end
	if field == "style" then
		state.defStyle = v
	else
		state.defDir = v
	end
	refreshInspector()
end
local DOTS = 10
for i, style in Easing.styles do
	local c = new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 0.45,
		LayoutOrder = i,
		Parent = easeGrid,
	}, { Ui.corner(7), Ui.stroke(Theme.cream, 0.9) })
	local plot = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 7),
		Size = UDim2.fromOffset(30, 16),
		Parent = c,
	})
	local dots = {}
	for d = 1, DOTS do
		dots[d] = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(3, 3),
			BorderSizePixel = 0,
			Parent = plot,
		}, { Ui.corner(2) })
	end
	local name = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 1, -16),
		Size = UDim2.new(1, 0, 0, 13),
		Text = style == "Exponential" and "Expo" or style == "Circular" and "Circ" or style,
		TextSize = 10,
		FontFace = Theme.fontSemi,
		Parent = c,
	})
	easeCards[style] = { card = c, dots = dots, name = name, stroke = c:FindFirstChildWhichIsA("UIStroke") }
	Ui.hint(c, style .. " easing")
	c.Activated:Connect(function()
		setEase("style", style)
	end)
end
local dirSeg, setDirSeg = Ui.segmented(Easing.directions, state.defDir, "which end of the motion the easing hits", function(v)
	setEase("dir", v)
end)
place(dirSeg, easeBody, 2)

local function drawEase(style, dir)
	if style == shownStyle and dir == shownDir then
		return
	end
	shownStyle, shownDir = style, dir
	for s, info in easeCards do
		local on = s == style
		info.card.BackgroundColor3 = on and Theme.crimson2 or Theme.ink
		info.card.BackgroundTransparency = on and 0.72 or 0.45
		info.stroke.Color = on and Theme.redHint or Theme.cream
		info.stroke.Transparency = on and 0.15 or 0.9
		info.name.TextColor3 = on and Theme.cream or Theme.creamMute
		for d, dot in info.dots do
			local a = (d - 1) / (DOTS - 1)
			local y = s == "Constant" and (a >= 1 and 1 or 0) or Easing.alpha(s, dir, a)
			dot.Position = UDim2.fromScale(a, 1 - math.clamp(y, -0.35, 1.35))
			dot.BackgroundColor3 = on and Theme.cream or Theme.creamDim
		end
	end
	setDirSeg(dir)
	easeSummary(style .. " · " .. dir)
end

-- dragging
local dragBody, dragSummary = Ui.section("Dragging", pages.Pose, 3)
local planeDrop
local function spaceName(v)
	return v == "Rig" and "Global" or "Local"
end
local spaceSeg, setSpaceSeg = Ui.segmented({ "Rig", "Local" }, "Rig", "Global = arrows follow the character's directions, Local = they follow the part's own tilt  (L)", function(v)
	actions["Set Space"](v)
end, { "Global", "Local" })
place(spaceSeg, dragBody, 1)
actions["Set Space"] = function(v)
	gizmo:setSpace(v)
	setSpaceSeg(v)
	spaceBtn.Text = spaceName(v)
	Ui.setActive(spaceBtn, v == "Local")
	dragSummary(spaceName(v) .. " axes" .. (state.advanced and " · plane " .. state.dragPlane or ""))
end
actions["Toggle Space"] = function()
	actions["Set Space"](gizmo.space == "Rig" and "Local" or "Rig")
	flash(spaceName(gizmo.space) .. " axes")
end
local advRow = (Ui.toggle("Advanced plane drag", false, "lock hand dragging to a plane for precise diagonal moves", function(v)
	state.advanced = v
	planeDrop.Visible = v
	dragSummary(spaceName(gizmo.space) .. " axes" .. (v and " · plane " .. state.dragPlane or ""))
end))
place(advRow, dragBody, 2)
planeDrop = Ui.dropdown({ "Camera", "Ground", "Front", "Side" }, "Camera", "Ground = forward/sideways, Front = up/sideways, Side = up/forward", function(v)
	state.dragPlane = v
	dragSummary(spaceName(gizmo.space) .. " axes · plane " .. v)
end)
planeDrop.Size = UDim2.new(1, 0, 0, 24)
planeDrop.AutomaticSize = Enum.AutomaticSize.None
planeDrop.Visible = false
place(planeDrop, dragBody, 3)
dragSummary("Rig axes")

-- mirror + copy
local mirBody = Ui.section("Mirror & Copy", pages.Pose, 4)
local function doMirror(mode, label)
	if not state.rig then
		return
	end
	local result = Pose.mirror(state, mode)
	commit(label, function()
		for name, cf in result do
			state.jointByName[name].pose = cf
			AnimData.setKey(state.anim, name, state.time, cf, state.defStyle, state.defDir)
		end
	end)
end
actions["Copy Pose"] = function()
	if not state.rig then
		return
	end
	state.clipboard = {}
	for _, j in state.joints do
		state.clipboard[j.name] = j.pose
	end
	flash("pose copied")
end
actions["Paste Pose"] = function()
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
end
actions["Mirror Flip"] = function()
	doMirror("Flip", "Mirror Flip")
end
actions["Left > Right"] = function()
	doMirror("LtoR", "Mirror L>R")
end
actions["Right > Left"] = function()
	doMirror("RtoL", "Mirror R>L")
end
local mirRow = Ui.row(mirBody, 1)
cell(mirRow, Ui.button("Copy Pose", "ghost", "copy the whole pose at the playhead", actions["Copy Pose"]))
cell(mirRow, Ui.button("Paste Pose", "ghost", "paste the copied pose as keys at the playhead", actions["Paste Pose"]))
cell(mirRow, Ui.button("Flip Pose", "ghost", "flip the whole pose left <-> right", actions["Mirror Flip"]))
cell(mirRow, Ui.button("Left > Right", "ghost", "copy the left side onto the right", actions["Left > Right"]))
cell(mirRow, Ui.button("Right > Left", "ghost", "copy the right side onto the left", actions["Right > Left"]))

-- onion skin
local onionBody, onionSummary = Ui.section("Onion Skin", pages.Pose, 5)
local function rebuildOnion()
	onion:build(state)
	if state.rig then
		onion:update(state)
	end
	onionSummary(onion.enabled and string.format("On · %d / %d", onion.before, onion.after) or "Off")
end
local onionRow, setOnionToggle = Ui.toggle("Show ghosts", onion.enabled, "ghost poses before and after the playhead", function(v)
	onion.enabled = v
	rebuildOnion()
end)
place(onionRow, onionBody, 1)
actions["Onion Skin"] = function()
	onion.enabled = not onion.enabled
	setOnionToggle(onion.enabled)
	rebuildOnion()
end
local onionGrid = Ui.row(onionBody, 2)
cell(onionGrid, (Ui.dropdown({ "At Keys", "Every 0.05s", "Every 0.1s", "Every 0.2s", "Every 0.5s" }, "At Keys", "ghosts at keyframes, or every X seconds", function(v)
	onion.step = v == "At Keys" and "Keys" or v:match("[%d%.]+")
	rebuildOnion()
end)))
cell(onionGrid, (Ui.dropdown({ "Light", "Medium", "Strong" }, "Medium", "how visible the ghosts are", function(v)
	onion.opacity = v == "Light" and 0.85 or v == "Medium" and 0.75 or 0.55
	rebuildOnion()
end)))
cell(onionGrid, (Ui.dropdown({ "Before 0", "Before 1", "Before 2", "Before 3" }, "Before 2", "ghosts before the playhead", function(v)
	onion.before = tonumber(v:match("%d"))
	rebuildOnion()
end)))
cell(onionGrid, (Ui.dropdown({ "After 0", "After 1", "After 2", "After 3" }, "After 2", "ghosts after the playhead", function(v)
	onion.after = tonumber(v:match("%d"))
	rebuildOnion()
end)))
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
cell(onionGrid, (Ui.dropdown(colorOptions, "Crimson", "colour of ghosts before the playhead", function(v)
	local c = pickColor(v)
	if c then
		onion.beforeColor = c
		rebuildOnion()
	end
end)))
cell(onionGrid, (Ui.dropdown(colorOptions, "Blue", "colour of ghosts after the playhead", function(v)
	local c = pickColor(v)
	if c then
		onion.afterColor = c
		rebuildOnion()
	end
end)))
customBox = Ui.field(onionBody, "Custom colour", "", "r,g,b for the Custom option, like 255,80,80", nil, 3)
onionSummary(onion.enabled and string.format("On · %d / %d", onion.before, onion.after) or "Off")

-- ============ KEYS TAB ============

local keysBody = Ui.section("Keys", pages.Keys, 1, true)
actions["Key Joint"] = function()
	if needJoint() then
		keyJoints("Key Joint", { state.selJoint })
	end
end
actions["Key All"] = function()
	local names = {}
	for _, j in state.joints do
		table.insert(names, j.name)
	end
	keyJoints("Key All", names)
end
actions["Delete Key"] = function()
	if state.selKey and state.selLane then
		local lane, key = state.selLane, state.selKey
		commit("Delete Key", function()
			AnimData.removeKey(state.anim, lane, key)
			state.selKey = nil
		end)
	else
		flash("select a key first")
	end
end
actions["Reset Joint"] = function()
	local j = needJoint()
	if j then
		j.pose = CFrame.identity
		keyJoints("Reset Joint", { j.name })
	end
end
local keysRow = Ui.row(keysBody, 1)
cell(keysRow, Ui.button("Key Joint", "primary", "save the selected joint's pose at the playhead  (K)", actions["Key Joint"]))
cell(keysRow, Ui.button("Key All", "ghost", "save every joint's pose at the playhead", actions["Key All"]))
cell(keysRow, Ui.button("Delete Key", "ghost", "delete the selected key (or right click it)", actions["Delete Key"]))
cell(keysRow, Ui.button("Reset Joint", "ghost", "put the selected joint back to rest and key it", actions["Reset Joint"]))
cell(keysRow, Ui.button("◀ Prev Key", "ghost", "jump to the previous key", actions["Previous Key"]))
cell(keysRow, Ui.button("Next Key ▶", "ghost", "jump to the next key", actions["Next Key"]))

local animBody, animSummary = Ui.section("Animation", pages.Keys, 2, true)
local loopRow, setLoopToggle = Ui.toggle("Loop", state.anim.loop, "does the animation loop (in game too)", function(v)
	if state.rig then
		commit("Loop", function()
			state.anim.loop = v
		end)
	end
end)
place(loopRow, animBody, 1)
local prioRow = Ui.row(animBody, 2)
local prioLabel = Ui.label("Priority", 12, Theme.creamDim)
cell(prioRow, prioLabel)
local prioDrop, setPrioText = Ui.dropdown({ "Core", "Idle", "Movement", "Action", "Action2", "Action3", "Action4" }, "Action", "animation priority in game", function(v)
	if state.rig then
		commit("Priority", function()
			state.anim.priority = v
		end)
	end
end)
cell(prioRow, prioDrop)
local lengthField = Ui.field(animBody, "Length (s)", "", "how long the animation is", function(text, box)
	local n = tonumber(text)
	if n and n > 0 and state.rig then
		commit("Length", function()
			state.anim.length = math.max(n, AnimData.lastKeyTime(state.anim), 1 / state.anim.fps)
			state.time = math.min(state.time, state.anim.length)
		end)
	end
	box.Text = string.format("%g", state.anim.length)
end, 3)
local idBox = Ui.field(animBody, "Anim ID", "", "paste the uploaded animation id so KineticPlayer can play it", function(text)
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
end, 4)
idBox.PlaceholderText = "paste after export"

-- ============ FEET TAB ============

local feetBody, feetSummary = Ui.section("Feet", pages.Feet, 1, true)
Ui.caption(feetBody, "click a plate under a foot and drag it to move the leg", 0)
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
local plantRow = Ui.row(feetBody, 1)
cell(plantRow, Ui.button("Plant Left", "primary", "plant / lift the left foot from the playhead on", function()
	togglePlant("L")
end))
cell(plantRow, Ui.button("Plant Right", "primary", "plant / lift the right foot from the playhead on", function()
	togglePlant("R")
end))
local pinRow = Ui.toggle("Pin feet while posing", state.pinFeet, "feet stay where they are while you move / rotate the body", function(v)
	state.pinFeet = v
end)
place(pinRow, feetBody, 2)
local groundRow, setGroundToggle = Ui.toggle("Ground (no clipping)", state.anim.ground == true, "feet can't go through the floor", function(v)
	if state.rig then
		commit("Ground", function()
			state.anim.ground = v
		end)
	end
end)
place(groundRow, feetBody, 3)
local platesRow, setPlatesToggle = Ui.toggle("Show plates", state.showPlates, "show the foot plates + floor", function(v)
	state.showPlates = v
	applyPose()
end)
place(platesRow, feetBody, 4)
actions["Foot Plates"] = function()
	state.showPlates = not state.showPlates
	setPlatesToggle(state.showPlates)
	applyPose()
end
local floorBox = Ui.field(feetBody, "Floor height", "", "studs from the root, blank = auto from the rest pose", function(text)
	if not state.rig then
		return
	end
	commit("Floor", function()
		state.anim.floor = tonumber(text)
	end)
end, 5)
floorBox.PlaceholderText = "auto"
local sinkBox = Ui.field(feetBody, "Sink into plate", "", "how far the foot sinks through its plate in studs (0 = sole sits on it)", function(text)
	local n = tonumber(text)
	if n and state.rig then
		commit("Sink", function()
			state.anim.sink = math.clamp(n, -2, 2)
		end)
	end
end, 6)
local floorRow = Ui.row(feetBody, 7, 1)
cell(floorRow, Ui.button("Set Floor Here", "ghost", "set the floor to the lowest foot right now", function()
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
end))

-- ============ PROPS TAB ============

local propBody = Ui.section("Props & Tools", pages.Props, 1, true)
Ui.caption(propBody, "tools and models that move with the animation", 0)
local function selectedProp()
	local name = state.selJoint
	if name and state.anim.props[name] then
		return name
	end
	flash("select a prop first (click it or its track)")
	return nil
end
local function addProp(source)
	if not needRig() then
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
local stickRow = Ui.row(propBody, 1)
cell(stickRow, Ui.label("Sticks to", 12, Theme.creamDim))
cell(stickRow, (Ui.dropdown(Props.targets, state.attachTarget, "where new props and Attach Here stick to", function(v)
	state.attachTarget = v
end)))
local addRow = Ui.row(propBody, 2)
cell(addRow, (Ui.dropdown(function()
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
end)))
cell(addRow, Ui.button("Add Selected", "primary", "add the selected tool / model / part as a prop", function()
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
end))
cell(addRow, Ui.button("Attach Here", "ghost", "from the playhead on, the prop sticks to the part above", function()
	local name = selectedProp()
	local target = name and Props.partFor(state, state.attachTarget)
	if name and not target then
		flash("pick a part in Sticks to first")
		return
	end
	if name then
		commit("Attach", function()
			AnimData.addEvent(state.anim, { t = state.time, kind = "attach", prop = name, to = target, name = "attach " .. name })
		end)
	end
end))
cell(addRow, Ui.button("Detach Here", "ghost", "from the playhead on, the prop is free (key it to throw it)", function()
	local name = selectedProp()
	if name then
		local pose = Props.poseAt(state, state.time)
		commit("Detach", function()
			AnimData.setKey(state.anim, name, state.time, pose[name], state.defStyle, state.defDir)
			AnimData.addEvent(state.anim, { t = state.time, kind = "attach", prop = name, to = "", name = "detach " .. name })
		end)
	end
end))
cell(addRow, Ui.button("Remove Prop", "ghost", "delete the selected prop from the animation", function()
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
end))

local function keyLook(name, sc, tr)
	local prop = state.anim.props[name]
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
end

-- resize handles key the prop's scale
local sizing
gizmo.resizeBegin = function(j)
	local prop = state.anim.props[j.name]
	if not prop then
		flash("body parts can't be resized in roblox animations, resize works on props / tools")
		return false
	end
	if state.playing then
		play(false)
	end
	local sc, tr = Props.sampleLook(prop, state.time)
	sizing = { name = j.name, sc = sc, tr = tr, base = j.part1.Size.Magnitude / math.max(sc, 0.01), now = sc }
	return true
end
gizmo.resizeMove = function(dist)
	if not sizing then
		return
	end
	local sc = math.max(sizing.sc + dist / math.max(sizing.base * 0.5, 0.1), 0.05)
	if gizmo.snap > 0 then
		sc = math.max(math.round(sc * 10) / 10, 0.1)
	end
	sizing.now = sc
	Props.previewLook(state, sizing.name, sc, sizing.tr)
	setHint(string.format("scale %.2f", sc))
end
gizmo.resizeCommit = function()
	if sizing then
		local s = sizing
		sizing = nil
		keyLook(s.name, s.now, s.tr)
	end
end

local lookBody = Ui.section("Prop Look", pages.Props, 2)
Ui.caption(lookBody, "scale + fade keys, great for 3d vfx props", 0)
local lookScale = Ui.field(lookBody, "Scale", "1", "prop scale for Key Look (1 = normal)", nil, 1)
local lookTrans = Ui.field(lookBody, "Fade", "0", "prop transparency for Key Look (0 = solid, 1 = invisible)", nil, 2)
local lookRow = Ui.row(lookBody, 3, 1)
cell(lookRow, Ui.button("Key Look", "primary", "key the prop's scale + transparency at the playhead", function()
	local name = selectedProp()
	if not name then
		return
	end
	keyLook(name, tonumber(lookScale.Text) or 1, math.clamp(tonumber(lookTrans.Text) or 0, 0, 1))
end))

-- ============ FX TAB ============

local function vfxEventAdd(templateName)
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
actions["Add VFX"] = function()
	if not needRig() then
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
	vfxEventAdd(state.vfxPreset)
end
local vfxBody, vfxSummary = Ui.section("VFX", pages.FX, 1, true)
Ui.caption(vfxBody, "plays on the selected joint (or the root)", 0)
local vfxRow = Ui.row(vfxBody, 1)
cell(vfxRow, (Ui.dropdown(Effects.presetNames, state.vfxPreset, "built in effect to add", function(v)
	state.vfxPreset = v
	vfxSummary(v)
end)))
cell(vfxRow, (Ui.dropdown({ "0.2s", "0.5s", "1s", "2s", "4s" }, "0.5s", "how long looping effects stay on", function(v)
	state.vfxDur = tonumber(v:sub(1, -2))
end)))
cell(vfxRow, Ui.button("Add VFX", "primary", "adds the effect at the playhead", actions["Add VFX"]))
cell(vfxRow, Ui.button("Preview", "ghost", "replays the selected effect / sound", function()
	if state.selKey and state.selLane == "@events" then
		previewEvent(state.selKey)
	else
		flash("select a VFX / SFX key first")
	end
end))
local storeBox = Ui.field(vfxBody, "Creator Store id", "", "paste a free Creator Store VFX model id and press enter", function(text, box)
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
	vfxEventAdd(att.Name)
end, 2)
storeBox.PlaceholderText = "model id"
local texBox = Ui.field(vfxBody, "Retexture", "", "retexture the selected effect with a texture id", function(text, box)
	local id = text:match("%d+")
	local e = state.selKey
	if not (id and e and state.selLane == "@events" and e.kind == "vfx") then
		if text ~= "" then
			flash("select a VFX key first")
		end
		return
	end
	local folder = vfxFolder(false)
	local template = folder and folder:FindFirstChild(e.name)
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
end, 3)
texBox.PlaceholderText = "texture id"
vfxSummary(state.vfxPreset)

actions["Add SFX"] = function()
	if not needRig() then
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
end
local sfxBody, sfxSummary = Ui.section("Sound", pages.FX, 2)
local sfxRow = Ui.row(sfxBody, 1)
cell(sfxRow, (Ui.dropdown(Effects.soundNames, state.sfxName, "built in sound to add", function(v)
	state.sfxName = v
	sfxSummary(v)
	Effects.playSound({ id = Effects.soundId(v), vol = state.sfxVol })
end)))
cell(sfxRow, (Ui.dropdown({ "Vol 0.25", "Vol 0.5", "Vol 1", "Vol 2" }, "Vol 0.5", "sound volume", function(v)
	state.sfxVol = tonumber(v:match("[%d%.]+"))
end)))
cell(sfxRow, Ui.button("Add Sound", "primary", "adds the sound at the playhead (custom id wins if set)", actions["Add SFX"]))
cell(sfxRow, Ui.button("Add Selected", "accent", "select any Sound (drag one in from the Toolbox) and click this", function()
	local sound = Selection:Get()[1]
	if not (sound and sound:IsA("Sound")) then
		flash("select a Sound first (drag one in from the Toolbox, then click it)")
		return
	end
	if not needRig() then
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
end))
local sfxIdBox = Ui.field(sfxBody, "Custom sound id", "", "any audio id (must be public / roblox licensed to play in game)", function(text)
	state.sfxCustom = text:match("%d+") or ""
	if state.sfxCustom ~= "" then
		Effects.playSound({ id = "rbxassetid://" .. state.sfxCustom, vol = state.sfxVol })
	end
end, 2)
sfxIdBox.PlaceholderText = "optional"
sfxSummary(state.sfxName)

local evBody = Ui.section("Markers & Shake", pages.FX, 3)
Ui.caption(evBody, "markers call your game code on that frame", 0)
local markerBox = Ui.field(evBody, "Marker name", "Hit", "the name your scripts listen for (onMarker)", nil, 1)
actions["Add Marker"] = function()
	if not needRig() then
		return
	end
	local name = markerBox.Text ~= "" and markerBox.Text or "Hit"
	commit("Add Marker", function()
		state.selKey = AnimData.addEvent(state.anim, { t = state.time, kind = "marker", name = name })
		state.selLane = "@events"
	end)
end
actions["Add Shake"] = function()
	if not needRig() then
		return
	end
	commit("Add Shake", function()
		local e = AnimData.addEvent(state.anim, { t = state.time, kind = "shake", name = "shake", strength = state.shakeStrength, dur = 0.35 })
		state.selKey, state.selLane = e, "@events"
		previewEvent(e)
	end)
end
local evRow = Ui.row(evBody, 2)
cell(evRow, Ui.button("Add Marker", "primary", "adds a named marker at the playhead", actions["Add Marker"]))
cell(evRow, (Ui.dropdown({ "Light", "Medium", "Heavy" }, "Medium", "camera shake strength", function(v)
	state.shakeStrength = v == "Light" and 0.5 or v == "Medium" and 1 or 2
end)))
cell(evRow, Ui.button("Add Shake", "primary", "camera shake at the playhead (players see it in game)", actions["Add Shake"]))

-- editor for whatever event key is selected
local selBody, selSummary, selOuter = Ui.section("Selected Event", pages.FX, 0, true)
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
	selOuter.Visible = e ~= nil
	if not e then
		return
	end
	selSummary(string.format("%s · %.2fs", e.kind, e.t))
	Ui.caption(selBody, tostring(e.name), 0).TextColor3 = Theme.cream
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
		Ui.caption(selBody, e.to ~= "" and ("sticks to " .. e.to) or "free from here", 1)
	elseif e.kind == "plant" then
		Ui.caption(selBody, e.on and (e.foot .. " planted from here") or (e.foot .. " lifted from here"), 1)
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
	cell(btns, Ui.button("Preview", "ghost", "play it now", function()
		previewEvent(e)
	end))
	cell(btns, Ui.button("Duplicate", "ghost", "copy it to the playhead", function()
		commit("Duplicate Event", function()
			local copy = table.clone(e)
			copy.t = state.time
			state.selKey = AnimData.addEvent(state.anim, copy)
		end)
	end))
end
selOuter.Visible = false

-- ============ CAM TAB ============

local camBody, camSummary = Ui.section("Camera", pages.Cam, 1, true)
Ui.caption(camBody, "line up the viewport, then Key Camera", 0)
actions["Key Camera"] = function()
	if not needRig() then
		return
	end
	local cam = workspace.CurrentCamera
	commit("Key Camera", function()
		local k = AnimData.setKey(state.anim, "@camera", state.time, state.root.CFrame:ToObjectSpace(cam.CFrame), state.defStyle, state.defDir)
		k.fov = cam.FieldOfView
		state.selKey, state.selLane = k, "@camera"
	end)
end
local camRow = Ui.row(camBody, 1, 1)
cell(camRow, Ui.button("Key Camera", "primary", "saves the current viewport camera (and FOV) at the playhead", actions["Key Camera"]))
local function setCamView(on)
	state.camView = on
	local cam = workspace.CurrentCamera
	if on then
		state.savedCam = { cf = cam.CFrame, fov = cam.FieldOfView }
		applyCamera()
	elseif state.savedCam then
		cam.CFrame = state.savedCam.cf
		cam.FieldOfView = state.savedCam.fov
	end
	camSummary(on and "viewing" or "")
end
local camViewRow, setCamViewToggle = Ui.toggle("Look through camera", false, "look through the animated camera while scrubbing / playing", setCamView)
place(camViewRow, camBody, 2)
actions["Camera View"] = function()
	setCamView(not state.camView)
	setCamViewToggle(state.camView)
end
Ui.caption(camBody, "no camera keys = the player's camera is never touched", 3)

-- ============ REFRESH ============

refreshInspector = function()
	showEvent()
	local key = state.selKey
	local isEvent = state.selLane == "@events"
	cardDiamond.BackgroundColor3 = Theme.cream
	if not state.rig then
		cardTitle.Text = "No rig loaded"
		cardSub.Text = "spawn one from the rig picker"
	elseif isEvent and key then
		cardTitle.Text = tostring(key.name)
		cardSub.Text = string.format("%s event at %.2fs", key.kind, key.t)
		cardDiamond.BackgroundColor3 = Theme.redHint
	elseif state.selLane == "@camera" and key then
		cardTitle.Text = "Camera"
		cardSub.Text = string.format("key at %.2fs · %s %s", key.t, key.style, key.dir)
	elseif state.selJoint then
		cardTitle.Text = state.selJoint
		if key then
			cardSub.Text = string.format("key at %.2fs · %s %s", key.t, key.style, key.dir)
		else
			local here = AnimData.keyAt(state.anim, state.selJoint, state.time)
			cardSub.Text = here and "keyed at the playhead" or "not keyed here, drag it or hit Key"
		end
	else
		cardTitle.Text = "Nothing picked"
		cardSub.Text = "click a body part or a track"
	end

	if key and isEvent then
		easeInfo.Text = "events don't ease, showing the default"
	elseif key and key.style then
		easeInfo.Text = string.format("picked key at %.2fs", key.t)
	else
		easeInfo.Text = "default for new keys"
	end
	local useKey = key and not isEvent and key.style
	drawEase(useKey and key.style or state.defStyle, useKey and key.dir or state.defDir)

	setLoopToggle(state.anim.loop == true, true)
	setGroundToggle(state.anim.ground == true, true)
	setPrioText(state.anim.priority)
	animSummary(string.format("%.2fs · %s%s", state.anim.length, state.anim.priority, state.anim.loop and " · loop" or ""))
	feetSummary(state.anim.ground and "ground on" or "ground off")
	if not sinkBox:IsFocused() then
		sinkBox.Text = tostring(state.anim.sink or 0)
	end
	if not floorBox:IsFocused() then
		floorBox.Text = state.anim.floor and string.format("%.2f", state.anim.floor) or ""
	end
	if not lengthField:IsFocused() then
		lengthField.Text = string.format("%g", state.anim.length)
	end
	if not idBox:IsFocused() then
		idBox.Text = state.anim.animId or ""
	end
	syncTransform()
end

-- shortcuts: x rotate, z move, v resize (ctrl / shift combos are left alone)
local shortcutModes = { [Enum.KeyCode.X] = "Rotate", [Enum.KeyCode.Z] = "Move", [Enum.KeyCode.V] = "Resize" }
local shortcutActions = {
	[Enum.KeyCode.Space] = function()
		play(not state.playing)
	end,
	[Enum.KeyCode.K] = actions["Key Joint"],
	[Enum.KeyCode.L] = actions["Toggle Space"],
}
local modKeys = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.LeftAlt, Enum.KeyCode.RightAlt, Enum.KeyCode.LeftMeta, Enum.KeyCode.RightMeta }
UserInputService.InputBegan:Connect(function(input, processed)
	local mode = shortcutModes[input.KeyCode]
	local fn = shortcutActions[input.KeyCode]
	if not (mode or fn) or processed or not (animWidget.Enabled and state.rig) then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end
	for _, k in modKeys do
		if UserInputService:IsKeyDown(k) then
			return
		end
	end
	if mode then
		setMode(mode)
	else
		fn()
	end
end)

-- zoom slider drives the timeline
local function setZoomFrom(x)
	local a = math.clamp((x - zoomTrack.AbsolutePosition.X) / math.max(zoomTrack.AbsoluteSize.X, 1), 0, 1)
	zoomFill.Size = UDim2.fromScale(a, 1)
	zoomKnob.Position = UDim2.fromScale(a, 0.5)
	if timeline then
		timeline:setZoom(1 + a * a * 15)
	end
end
zoomTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		setZoomFrom(input.Position.X)
		Ui.beginDrag(function(p)
			setZoomFrom(p.X)
		end)
	end
end)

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
		if lane == "@events" then
			openTab("FX")
		end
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
		hoverLine.Adornee = nil
		hoverLine.Parent = nil
		onion:clear()
		plateFolder.Parent = nil
		if state.camView and state.savedCam then
			workspace.CurrentCamera.CFrame = state.savedCam.cf
			workspace.CurrentCamera.FieldOfView = state.savedCam.fov
		end
		state.camView = false
		setCamViewToggle(false, true)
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
	hoverLine:Destroy()
	animWin:destroy()
	toolsWin:destroy()
	stopLoop()
	plateFolder:Destroy()
	resetRig()
	onion:clear()
	gizmo:destroy()
end)

refreshAll()
