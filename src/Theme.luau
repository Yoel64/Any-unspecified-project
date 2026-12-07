local Theme = {}

-- warm blacks, never pure black
Theme.ink = Color3.fromRGB(18, 16, 16)
Theme.bg = Color3.fromRGB(20, 17, 17)
Theme.panel = Color3.fromRGB(28, 24, 24)
Theme.panel2 = Color3.fromRGB(38, 33, 33)
Theme.line = Color3.fromRGB(64, 56, 54)

-- crimson
Theme.crimson = Color3.fromRGB(138, 22, 36)
Theme.crimson2 = Color3.fromRGB(176, 36, 58)
Theme.crimsonDark = Color3.fromRGB(78, 10, 19)
Theme.redHint = Color3.fromRGB(205, 64, 82)

-- creamy reddish white
Theme.cream = Color3.fromRGB(243, 232, 220)
Theme.creamDim = Color3.fromRGB(168, 157, 147)
Theme.creamMute = Color3.fromRGB(111, 102, 96)

-- see through amounts (0 = solid)
Theme.glass = 0.22
Theme.glassPanel = 0.45
Theme.glassSoft = 0.82

-- paste the uploaded grain tile id here
Theme.grain = "rbxassetid://84599264820667"
-- higher = fainter grain
Theme.grainFade = 0.965

Theme.font = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
Theme.fontSemi = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.SemiBold)
Theme.fontBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
Theme.mono = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold)

-- track colours
Theme.tag = {
	camera = Color3.fromRGB(217, 164, 65),
	events = Color3.fromRGB(220, 80, 40),
	body = Color3.fromRGB(168, 157, 147),
	prop = Color3.fromRGB(154, 90, 216),
}

return Theme
