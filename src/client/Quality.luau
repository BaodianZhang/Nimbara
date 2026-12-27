--!strict
-- The Graphics setting (Menu > Settings > Graphics): Auto, High, Balanced or Low. Scripts that build
-- scenery near the camera multiply their reach by Quality.scale(), and the little living touches
-- (falling petals, moths) ask Quality.extras(). Low also switches off the heaviest screen effects.
-- The choice lives on the player as the "SettingGraphics" attribute, which the Menu sets.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Quality = {}

local SCALE = { high = 1.15, balanced = 0.8, low = 0.55 }

local autoScale, autoAt = 1, -1
local function auto(): number
	local now = os.clock()
	if now - autoAt < 4 then
		return autoScale
	end
	autoAt = now
	local ok, level = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel.Value
	end)
	level = if ok then level else 0
	if level == 0 then -- Roblox's Automatic: a touch-first device is usually a phone or tablet
		autoScale = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 0.7 else 1
	else
		autoScale = math.clamp(0.45 + level * 0.06, 0.5, 1)
	end
	return autoScale
end

function Quality.mode(): string
	local m = Players.LocalPlayer:GetAttribute("SettingGraphics")
	return if type(m) == "string" and (m == "high" or m == "balanced" or m == "low") then m else "auto"
end

-- how far scenery reaches, as a multiple of each script's own distances
function Quality.scale(): number
	local m = Quality.mode()
	return SCALE[m] or auto()
end

-- petals, moths and other small moving extras: off on Low
function Quality.extras(): boolean
	return Quality.mode() ~= "low"
end

-- Low turns off depth of field and sun rays (they cost the most on weak devices); other modes leave
-- them as the game set them
local stashed: { [Instance]: boolean } = {}
local function applyEffects()
	local low = Quality.mode() == "low"
	for _, e in Lighting:GetChildren() do
		if e:IsA("DepthOfFieldEffect") or e:IsA("SunRaysEffect") then
			if low and e.Enabled then
				stashed[e] = true
				e.Enabled = false
			elseif not low and stashed[e] then
				stashed[e] = nil
				e.Enabled = true
			end
		end
	end
end

local started = false
function Quality.start()
	if started then
		return
	end
	started = true
	Players.LocalPlayer:GetAttributeChangedSignal("SettingGraphics"):Connect(applyEffects)
	Lighting.ChildAdded:Connect(function()
		task.defer(applyEffects)
	end)
	applyEffects()
end

return Quality
