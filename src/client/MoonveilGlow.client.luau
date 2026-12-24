-- MoonveilGlow (client): the warm lantern flames on the new Moonveil breathe like candles (task 019).
-- Only flame lights: PointLights inside a StoneLantern, StreamBridge or Lantern_* model under MoonveilNew or the
-- Moonwell Sanctum's art (the crystal, shrine and koi glows belong to MoonveilWonders and are never touched).
-- Each light keeps its own brightness as Base and drifts within about +-8% of it on smooth noise, so it never pops or strobes; lights
-- farther than NEAR studs from the camera sit still at Base.

local RunService = game:GetService("RunService")

local NEAR = 160
local camera = workspace.CurrentCamera

local lights: { [PointLight]: { base: number, seed: number, pos: Vector3, live: boolean? } } = {}

local function flame(l: Instance): boolean
	if not l:IsA("PointLight") then
		return false
	end
	local m = l:FindFirstAncestorWhichIsA("Model")
	local n = m and m.Name or ""
	return n == "StoneLantern" or n == "StreamBridge" or n:sub(1, 8) == "Lantern_"
end

local function add(l: Instance)
	if lights[l :: any] or not flame(l) then
		return
	end
	local p = l.Parent
	local pos = if p and p:IsA("BasePart") then p.Position else Vector3.zero
	local base = l:GetAttribute("Base")
	if type(base) ~= "number" then
		base = (l :: PointLight).Brightness
	end
	lights[l :: any] = { base = base, seed = (pos.X * 0.37 + pos.Z * 0.11) % 97, pos = pos }
end

local function watch(island: Instance)
	for _, d in island:GetDescendants() do
		add(d)
	end
	island.DescendantAdded:Connect(add)
	island.DescendantRemoving:Connect(function(d)
		lights[d :: any] = nil
	end)
end

task.spawn(function()
	local island = workspace:WaitForChild("MoonveilNew", 60)
	if island then
		watch(island)
	end
end)

-- the Moonwell Sanctum's lanterns (SanctumArt, client-built when you go down) breathe the same way
workspace.ChildAdded:Connect(function(c)
	if c.Name == "SanctumArt" then
		watch(c)
	end
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local cam = camera.CFrame.Position
	for l, e in lights do
		if (e.pos - cam).Magnitude < NEAR then
			-- two noise octaves: a slow swell and a faint quicker shimmer
			local k = math.noise(now * 0.6, e.seed) * 0.11 + math.noise(now * 2.2, e.seed + 13.7) * 0.04
			l.Brightness = e.base * (1 + k)
			e.live = true
		elseif e.live then
			l.Brightness = e.base
			e.live = false
		end
	end
end)
