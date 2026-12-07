local Theme = {}

-- main colours
Theme.bg = Color3.fromRGB(17, 16, 16)
Theme.panel = Color3.fromRGB(24, 22, 22)
Theme.panel2 = Color3.fromRGB(33, 30, 30)
Theme.line = Color3.fromRGB(52, 46, 46)
Theme.crimson = Color3.fromRGB(138, 22, 36)
Theme.crimsonDark = Color3.fromRGB(92, 14, 24)
Theme.cream = Color3.fromRGB(241, 233, 219)
Theme.creamDim = Color3.fromRGB(168, 160, 150)
Theme.redHint = Color3.fromRGB(196, 58, 70)

-- panel see-through amount
Theme.glass = 0.12

Theme.font = Font.new("rbxasset://fonts/families/GothamSSm.json")
Theme.fontBold = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

return Theme
