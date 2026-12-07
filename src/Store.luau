local AnimData = require(script.Parent.AnimData)

-- anim data lives in the rig so studio undo + place saves cover it
local Store = {}
local NAME = "KineticData"

function Store.load(rig)
	local v = rig:FindFirstChild(NAME)
	if v and v:IsA("StringValue") then
		return AnimData.decode(v.Value)
	end
	return nil
end

function Store.save(rig, anim)
	local v = rig:FindFirstChild(NAME)
	if not v then
		v = Instance.new("StringValue")
		v.Name = NAME
		v.Parent = rig
	end
	v.Value = AnimData.encode(anim)
end

return Store
