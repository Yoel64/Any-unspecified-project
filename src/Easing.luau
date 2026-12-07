local TweenService = game:GetService("TweenService")

local Easing = {}

Easing.styles = { "Linear", "Constant", "Sine", "Quad", "Cubic", "Quart", "Quint", "Exponential", "Circular", "Back", "Elastic", "Bounce" }
Easing.directions = { "In", "Out", "InOut" }

function Easing.alpha(style, dir, a)
	if style == "Constant" then
		return 0
	elseif style == "Linear" then
		return a
	end
	return TweenService:GetValue(a, Enum.EasingStyle[style], Enum.EasingDirection[dir])
end

return Easing
