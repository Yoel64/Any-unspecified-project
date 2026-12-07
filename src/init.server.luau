local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Theme = require(script.Theme)
local Ui = require(script.Ui)
local Easing = require(script.Easing)
local AnimData = require(script.AnimData)
local Store = require(script.Store)
local Rig = require(script.Rig)
local Exporter = require(script.Exporter)
local Gizmo = require(script.Gizmo)
local Timeline = require(script.Timeline)

local new = Ui.new

local toolbar = plugin:CreateToolbar("Kinetic")
local openButton = toolbar:CreateButton("Kinetic Animator", "Open Kinetic Animator", "")
openButton.ClickableWhenViewportHidden = true

local info = DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Bottom, false, false, 980, 340, 720, 260)
local okAsync, asyncWidget = pcall(function()
	return plugin:CreateDockWidgetPluginGuiAsync("KineticAnimator", info)
end)
local widget = okAsync and asyncWidget or plugin:CreateDockWidgetPluginGui("KineticAnimator", info)
widget.Title = "Kinetic Animator"
widget.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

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
	selKey = nil,
	defStyle = "Cubic",
	defDir = "InOut",
	clipboard = nil,
}

local gizmo = Gizmo.new()
local timeline
local refreshInspector, updateTransport

-- layout
local root = new("Frame", {
	BackgroundColor3 = Theme.bg,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(1, 1),
	Parent = widget,
})
Ui.overlay = new("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 40,
	Parent = root,
})

local topBar = new("Frame", {
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = Theme.glass,
	BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 0, 40),
	Parent = root,
}, { Ui.padding(10, 0), Ui.list(Enum.FillDirection.Horizontal, 6) })
new("Frame", {
	BackgroundColor3 = Theme.crimson,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 0, 0, 40),
	Size = UDim2.new(1, 0, 0, 1),
	Parent = root,
})

local hintBar = new("TextLabel", {
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = Theme.glass,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 0, 1, -22),
	Size = UDim2.new(1, 0, 0, 22),
	Text = "",
	TextColor3 = Theme.creamDim,
	TextSize = 11,
	FontFace = Theme.font,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = root,
}, { Ui.padding(10, 0) })

local body = new("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 41),
	Size = UDim2.new(1, 0, 1, -63),
	Parent = root,
}, { Ui.padding(8, 8) })

local timelineHolder = new("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -248, 1, 0),
	Parent = body,
})
local inspector = new("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.new(1, -240, 0, 0),
	Size = UDim2.new(0, 240, 1, 0),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = Theme.crimson,
	Parent = body,
}, { new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })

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
local function applyPose()
	for _, j in state.joints do
		j.motor.Transform = AnimData.sample(state.anim.tracks[j.name], state.time) or CFrame.identity
	end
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

local function resetRig()
	for _, j in state.joints do
		if j.motor.Parent then
			j.motor.Transform = CFrame.identity
		end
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
	state.selKey = nil
	gizmo:set(name and state.jointByName[name] or nil)
	timeline:rebuild()
	refreshInspector()
end

local function loadRig(model)
	resetRig()
	state.rig = model
	state.joints, state.root = {}, nil
	state.jointByName, state.jointByPart = {}, {}
	state.selJoint, state.selKey = nil, nil
	gizmo:set(nil)
	if model then
		state.joints, state.root = Rig.getJoints(model)
		for _, j in state.joints do
			state.jointByName[j.name] = j
			state.jointByPart[j.part1] = j
		end
		state.anim = Store.load(model) or AnimData.new()
		plugin:Activate(true)
		flash("loaded " .. model.Name .. "  |  click a body part to pose it")
	else
		state.anim = AnimData.new()
	end
	state.time = 0
	refreshAll()
end

local function autoKey()
	local j = state.jointByName[state.selJoint]
	if not j then
		return
	end
	commit("Pose", function()
		state.selKey = AnimData.setKey(state.anim, j.name, state.time, j.motor.Transform, state.defStyle, state.defDir)
	end)
end

gizmo.onCommit = autoKey

-- playback
local playConn
local function stopLoop()
	if playConn then
		playConn:Disconnect()
		playConn = nil
	end
end
local function play(on)
	state.playing = on
	stopLoop()
	if on and state.rig then
		if state.time >= state.anim.length then
			state.time = 0
		end
		playConn = RunService.PreRender:Connect(function(dt)
			local t = state.time + dt * state.speed
			local len = state.anim.length
			if t >= len then
				if state.anim.loop then
					t %= len
				else
					t = len
					state.playing = false
					stopLoop()
				end
			end
			setTime(t)
		end)
	end
	updateTransport()
end

gizmo.onChange = function()
	if state.playing then
		play(false)
	end
end

-- world clicking picks parts
local mouse = plugin:GetMouse()
mouse.Button1Up:Connect(function()
	gizmo:release()
end)
mouse.Button1Down:Connect(function()
	if not state.rig or gizmo.hovering then
		return
	end
	local target = mouse.Target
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
	if j then
		selectJoint(j.name)
	end
end)

widget.WindowFocused:Connect(function()
	if state.rig then
		plugin:Activate(true)
	end
end)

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

local logo = add(new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X }, {
	Ui.list(Enum.FillDirection.Horizontal, 4),
}))
local l1 = Ui.label("KINETIC", 15, Theme.cream, true)
l1.Parent = logo
local l2 = Ui.label("ANIMATOR", 15, Theme.crimson, true)
l2.LayoutOrder = 1
l2.Parent = logo
spacer(10)

add((Ui.dropdown(Rig.spawnKinds, "Spawn Rig", "spawn a fresh rig in front of the camera", function(kind)
	local rec = ChangeHistoryService:TryBeginRecording("Kinetic: Spawn " .. kind)
	local ok, model = pcall(Rig.spawn, kind)
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	if ok and model then
		Selection:Set({ model })
		loadRig(model)
	else
		warn("[kinetic] spawn failed: " .. tostring(model))
		flash("spawn failed, check output")
	end
end, 110)))

add(Ui.button("Use Selected", "ghost", "animate the rig you have selected in the explorer or world", function()
	local sel = Selection:Get()[1]
	local model = sel and Rig.find(sel)
	if model then
		loadRig(model)
	else
		flash("that's not a rig. for normal parts use Make Animatable")
	end
end))

add(Ui.button("Make Animatable", "ghost", "turns selected parts or a model into something you can animate (plays in game with no extra scripts)", function()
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
	local rec = ChangeHistoryService:TryBeginRecording("Kinetic: Make Animatable")
	local model = Rig.makeAnimatable(items)
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	if model then
		Selection:Set({ model })
		loadRig(model)
	end
end))

local rigLabel = add(Ui.label("no rig", 12, Theme.creamDim))
spacer(14)

local startBtn = add(Ui.button("|<", "ghost", "jump to start", function()
	play(false)
	setTime(0)
end, 30))
local playBtn = add(Ui.button("Play", "primary", "play / pause the animation", function()
	play(not state.playing)
end, 62))
add(Ui.button("Stop", "ghost", "stop and go back to the start", function()
	play(false)
	setTime(0)
end, 50))
local timeLabel = add(Ui.label("0.00s", 12, Theme.cream, true))
timeLabel.AutomaticSize = Enum.AutomaticSize.None
timeLabel.Size = UDim2.fromOffset(52, 40)
timeLabel.TextXAlignment = Enum.TextXAlignment.Center

local lengthBox = add(new("TextBox", {
	BackgroundColor3 = Theme.panel2,
	BackgroundTransparency = Theme.glass,
	Size = UDim2.fromOffset(52, 24),
	Text = "2",
	PlaceholderText = "length",
	TextColor3 = Theme.cream,
	TextSize = 12,
	FontFace = Theme.font,
	ClearTextOnFocus = false,
}, { Ui.corner(4), Ui.stroke(Theme.line) }))
Ui.hint(lengthBox, "animation length in seconds")
lengthBox.FocusLost:Connect(function()
	local n = tonumber(lengthBox.Text)
	if n and n > 0 and state.rig then
		commit("Length", function()
			state.anim.length = math.max(n, AnimData.lastKeyTime(state.anim), 1 / state.anim.fps)
			state.time = math.min(state.time, state.anim.length)
		end)
	end
	lengthBox.Text = string.format("%g", state.anim.length)
end)

add((Ui.dropdown({ "0.25x", "0.5x", "1x", "2x" }, "1x", "preview speed (doesn't change the export)", function(v)
	state.speed = tonumber(v:sub(1, -2))
end, 56)))

spacer(10)
add(Ui.button("Export", "accent", "makes a KeyframeSequence in ServerStorage and opens the upload window", function()
	if not state.rig then
		flash("load a rig first")
		return
	end
	play(false)
	local isR7 = state.rig:GetAttribute("KineticRig") == "R7"
	local kfs = isR7 and Exporter.buildR6(state.anim, state.joints, state.root.Name)
		or Exporter.build(state.anim, state.joints, state.root.Name)
	kfs.Name = state.rig.Name .. "_Anim"
	local rec = ChangeHistoryService:TryBeginRecording("Kinetic: Export")
	local folder = ServerStorage:FindFirstChild("KineticExports")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "KineticExports"
		folder.Parent = ServerStorage
	end
	kfs.Parent = folder
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	Selection:Set({ kfs })
	plugin:SaveSelectedToRoblox()
	flash(isR7 and "exported (baked to r6 so it works on normal r6 characters)" or "exported to ServerStorage.KineticExports")
end))

updateTransport = function()
	playBtn.Text = state.playing and "Pause" or "Play"
	timeLabel.Text = string.format("%.2fs", state.time)
	rigLabel.Text = state.rig and (state.rig.Name .. "  [" .. tostring(state.rig:GetAttribute("KineticRig") or "Rig") .. "]") or "no rig"
	if not lengthBox:IsFocused() then
		lengthBox.Text = string.format("%g", state.anim.length)
	end
end

-- inspector
local jointSec = Ui.section("Joint", inspector, 1)
local jointName = Ui.label("nothing selected", 13, Theme.cream, true)
jointName.Size = UDim2.new(1, 0, 0, 16)
jointName.AutomaticSize = Enum.AutomaticSize.None
jointName.Parent = jointSec
local keyRow = Ui.row(jointSec, 1)

local function needJoint()
	local j = state.jointByName[state.selJoint]
	if not j then
		flash("pick a joint first (click a body part or a row)")
	end
	return j
end

Ui.button("Key Joint", "primary", "save the selected joint's pose at the playhead", function()
	local j = needJoint()
	if j then
		autoKey()
	end
end).Parent = keyRow
Ui.button("Key All", "ghost", "save every joint's pose at the playhead", function()
	if not state.rig then
		return
	end
	commit("Key All", function()
		for _, j in state.joints do
			AnimData.setKey(state.anim, j.name, state.time, j.motor.Transform, state.defStyle, state.defDir)
		end
	end)
end).Parent = keyRow
Ui.button("Delete Key", "ghost", "delete the selected key (or right click a key)", function()
	if state.selKey and state.selJoint then
		local joint, key = state.selJoint, state.selKey
		commit("Delete Key", function()
			AnimData.removeKey(state.anim, joint, key)
			state.selKey = nil
		end)
	else
		flash("select a key first")
	end
end).Parent = keyRow
Ui.button("Reset Joint", "ghost", "put the selected joint back to its rest pose and key it", function()
	local j = needJoint()
	if j then
		j.motor.Transform = CFrame.identity
		autoKey()
	end
end).Parent = keyRow

local easeSec = Ui.section("Easing", inspector, 2)
local easeInfo = Ui.label("default for new keys", 11, Theme.creamDim)
easeInfo.Size = UDim2.new(1, 0, 0, 14)
easeInfo.AutomaticSize = Enum.AutomaticSize.None
easeInfo.Parent = easeSec
local easeRow = Ui.row(easeSec, 1)

local function setEase(field, v)
	if state.selKey then
		local key = state.selKey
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
local dirDrop, setDirText = Ui.dropdown(Easing.directions, state.defDir, "which end of the motion the easing applies to", function(v)
	setEase("dir", v)
end)
dirDrop.Parent = easeRow

local poseSec = Ui.section("Pose", inspector, 3)
local poseRow = Ui.row(poseSec, 1)
Ui.button("Copy Pose", "ghost", "copy the whole rig's pose at the playhead", function()
	if not state.rig then
		return
	end
	state.clipboard = {}
	for _, j in state.joints do
		state.clipboard[j.name] = j.motor.Transform
	end
	flash("pose copied")
end).Parent = poseRow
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
end).Parent = poseRow

local toolSec = Ui.section("Tools", inspector, 4)
local toolRow = Ui.row(toolSec, 1)
local rotBtn, moveBtn
rotBtn = Ui.button("Rotate", "ghost", "rotate rings on the selected part", function()
	gizmo:setMode("Rotate")
	Ui.setActive(rotBtn, true)
	Ui.setActive(moveBtn, false)
end)
moveBtn = Ui.button("Move", "ghost", "move arrows on the selected part", function()
	gizmo:setMode("Move")
	Ui.setActive(rotBtn, false)
	Ui.setActive(moveBtn, true)
end)
rotBtn.Parent = toolRow
moveBtn.Parent = toolRow
Ui.setActive(rotBtn, true)
local snapDrop = Ui.dropdown({ "Snap Off", "5", "15", "45" }, "Snap Off", "rotation snap in degrees", function(v)
	gizmo.snap = tonumber(v) or 0
end)
snapDrop.Parent = toolRow

local animSec = Ui.section("Animation", inspector, 5)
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

refreshInspector = function()
	jointName.Text = state.selJoint or "nothing selected"
	local key = state.selKey
	easeInfo.Text = key and string.format("key at %.2fs", key.t) or "default for new keys"
	setStyleText(key and key.style or state.defStyle)
	setDirText(key and key.dir or state.defDir)
	Ui.setActive(loopBtn, state.anim.loop)
	setPrioText(state.anim.priority)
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
	selectKey = function(joint, key)
		state.selJoint = joint
		state.selKey = key
		gizmo:set(state.jointByName[joint])
		play(false)
		setTime(key.t)
		timeline:rebuild()
		refreshInspector()
	end,
	moveKey = function(joint, key, t, final)
		if final then
			commit("Move Key", function()
				AnimData.settle(state.anim, joint, key)
			end)
			setTime(key.t)
		else
			key.t = t
			AnimData.sort(state.anim.tracks[joint])
			timeline:rebuild()
			applyPose()
		end
	end,
	deleteKey = function(joint, key)
		commit("Delete Key", function()
			AnimData.removeKey(state.anim, joint, key)
			if state.selKey == key then
				state.selKey = nil
			end
		end)
	end,
})

-- undo/redo reloads from the saved string
local function reload()
	if state.rig and state.rig.Parent then
		state.anim = Store.load(state.rig) or AnimData.new()
		state.selKey = nil
		state.time = math.min(state.time, state.anim.length)
		refreshAll()
	elseif state.rig then
		loadRig(nil)
	end
end
ChangeHistoryService.OnUndo:Connect(reload)
ChangeHistoryService.OnRedo:Connect(reload)

-- open / close
openButton.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	openButton:SetActive(widget.Enabled)
	if not widget.Enabled then
		play(false)
		resetRig()
		gizmo:set(nil)
		plugin:Deactivate()
	elseif state.rig then
		selectJoint(state.selJoint)
		applyPose()
	end
end)
openButton:SetActive(widget.Enabled)

plugin.Unloading:Connect(function()
	stopLoop()
	resetRig()
	gizmo:destroy()
end)

refreshAll()
