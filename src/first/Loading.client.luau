-- Loading screen: covers the screen while you join, fly between servers, or step through a portal,
-- and holds your character still until the ground under it has actually loaded - you appear in the
-- world exactly as the screen lifts, never falling through half-streamed terrain.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
ReplicatedFirst:RemoveDefaultLoadingScreen()

local TIPS = {
	"Hold a direction while you swing: your run carries straight into the combo.",
	"Press Q just as a monster strikes - a perfect dodge makes your next hit a critical.",
	"Inside a camp's green ring, nothing can hurt you.",
	"The Cache Warden guards a new hidden cache every day.",
	"Six old wayshrines are hidden in the Thornwild. Find them all for Sky Shards.",
	"Glowcaps light up after dusk - the Glowcap Hollow is best seen at night.",
	"Somewhere, a coin in the fountain at night does something special...",
	"Crops keep growing while you're away. Come back tomorrow for a full harvest!",
}

---------------------------------------------------------------------------------------------------
-- The screen
local function build(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "NimbaraLoading"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local bg = Instance.new("Frame")
	bg.Name = "Bg"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.BorderSizePixel = 0
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 58, 112)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(92, 120, 186)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(236, 176, 150)),
	})
	grad.Parent = bg
	bg.Parent = gui
	-- soft drifting clouds
	for i = 1, 7 do
		local c = Instance.new("Frame")
		c.Name = "Cloud"
		c.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		c.BackgroundTransparency = 0.82 - (i % 3) * 0.04
		c.BorderSizePixel = 0
		local w = 0.18 + (i % 4) * 0.06
		c.Size = UDim2.fromScale(w, w * 0.22)
		c.Position = UDim2.fromScale((i * 0.37) % 1.2 - 0.2, 0.12 + (i * 0.13) % 0.75)
		c:SetAttribute("Speed", 0.012 + (i % 3) * 0.006)
		Instance.new("UICorner", c).CornerRadius = UDim.new(1, 0)
		c.Parent = bg
	end
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.4)
	title.Size = UDim2.fromScale(0.6, 0.14)
	title.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	title.TextScaled = true
	title.Text = "NIMBARA"
	title.TextColor3 = Color3.fromRGB(255, 248, 236)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(40, 50, 90)
	st.Thickness = 3
	st.Transparency = 0.3
	st.Parent = title
	title.Parent = bg
	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.AnchorPoint = Vector2.new(0.5, 0.5)
	sub.Position = UDim2.fromScale(0.5, 0.5)
	sub.Size = UDim2.fromScale(0.6, 0.045)
	sub.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	sub.TextScaled = true
	sub.Text = "Loading..."
	sub.TextColor3 = Color3.fromRGB(230, 236, 255)
	sub.Parent = bg
	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.AnchorPoint = Vector2.new(0.5, 0.5)
	barBack.Position = UDim2.fromScale(0.5, 0.58)
	barBack.Size = UDim2.fromScale(0.34, 0.014)
	barBack.BackgroundColor3 = Color3.fromRGB(24, 30, 60)
	barBack.BackgroundTransparency = 0.35
	barBack.BorderSizePixel = 0
	Instance.new("UICorner", barBack).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 220, 150)
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	fill.Parent = barBack
	barBack.Parent = bg
	local tip = Instance.new("TextLabel")
	tip.Name = "Tip"
	tip.BackgroundTransparency = 1
	tip.AnchorPoint = Vector2.new(0.5, 1)
	tip.Position = UDim2.fromScale(0.5, 0.92)
	tip.Size = UDim2.fromScale(0.7, 0.035)
	tip.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
	tip.TextScaled = true
	tip.Text = TIPS[math.random(1, #TIPS)]
	tip.TextColor3 = Color3.fromRGB(240, 236, 250)
	tip.TextTransparency = 0.1
	tip.Parent = bg
	return gui
end

local gui = build()
-- the same screen shows while a teleport to another server is in flight
pcall(function()
	TeleportService:SetTeleportGui(build())
end)
gui.Parent = player:WaitForChild("PlayerGui")
local bg = gui.Bg
local fill = bg.BarBack.Fill

local shown = true
local progress, shownProgress = 0, 0
local anim = RunService.RenderStepped:Connect(function(dt)
	if not gui.Enabled then
		return
	end
	shownProgress += (progress - shownProgress) * math.min(1, dt * 6)
	fill.Size = UDim2.fromScale(shownProgress, 1)
	for _, c in bg:GetChildren() do
		if c.Name == "Cloud" then
			local x = c.Position.X.Scale + (c:GetAttribute("Speed") or 0.01) * dt
			if x > 1.1 then
				x = -0.4
			end
			c.Position = UDim2.fromScale(x, c.Position.Y.Scale)
		end
	end
end)
_ = anim

local function setAlpha(a: number, time: number)
	-- a = 0 fully shown, 1 fully hidden
	local info = TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	TweenService:Create(bg, info, { BackgroundTransparency = a }):Play()
	for _, d in bg:GetDescendants() do
		if d:IsA("TextLabel") then
			TweenService:Create(d, info, { TextTransparency = if a >= 1 then 1 elseif d.Name == "Tip" then 0.1 else 0 }):Play()
		elseif d:IsA("UIStroke") then
			TweenService:Create(d, info, { Transparency = if a >= 1 then 1 else 0.3 }):Play()
		elseif d:IsA("Frame") and d.Name == "Cloud" then
			TweenService:Create(d, info, { BackgroundTransparency = if a >= 1 then 1 else 0.8 }):Play()
		elseif d:IsA("Frame") then
			TweenService:Create(d, info, { BackgroundTransparency = if a >= 1 then 1 elseif d.Name == "BarBack" then 0.35 else 0 }):Play()
		end
	end
	task.wait(time)
end

---------------------------------------------------------------------------------------------------
-- Holding the character still until its ground is there
local held: BasePart? = nil
local function root(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function hold()
	local r = root()
	if r then
		r.Anchored = true
		r.AssemblyLinearVelocity = Vector3.zero
		held = r
	end
end
local function release()
	if held and held.Parent then
		held.Anchored = false
		held.AssemblyLinearVelocity = Vector3.zero
	end
	held = nil
end
local function groundLoaded(r: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	params.RespectCanCollide = true
	return workspace:Raycast(r.Position, Vector3.new(0, -60, 0), params) ~= nil
end
-- Region lighting blends in over a second or two after you arrive (the Thornwild's mist thickens, the
-- Moonveil fog closes in). Watch the fog, atmosphere and colour grades and call the light settled only
-- once they have stopped moving for a moment, so the screen never lifts onto the wrong sky. Values are
-- compared a few tenths of a second apart: the hub's ambience jitters every frame but goes nowhere.
local Lighting = game:GetService("Lighting")
local lightChangedAt = os.clock()
local LIGHT_RATE = { 0.05, 0.25, 0.25, 0.05 } -- per second: density, haze, fog end / 400, grades
local lastLight: { number }? = nil
local lastLightAt = 0
local function lightNow(): { number }
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local grade = 0
	for _, c in Lighting:GetChildren() do
		if c:IsA("ColorCorrectionEffect") and c.Enabled then
			grade += c.Brightness + c.Contrast + math.abs(c.Saturation)
		end
	end
	return { if atm then atm.Density else 0, if atm then atm.Haze else 0, math.min(Lighting.FogEnd, 4000) / 400, grade }
end
task.spawn(function()
	while true do
		local now = lightNow()
		local t = os.clock()
		if lastLight then
			local dt = math.max(0.05, t - lastLightAt)
			for i, v in now do
				if math.abs(v - lastLight[i]) / dt > LIGHT_RATE[i] then
					lightChangedAt = t
					break
				end
			end
		end
		lastLight, lastLightAt = now, t
		task.wait(0.15)
	end
end)
local function lightSettled(): boolean
	return os.clock() - lightChangedAt > 0.45
end

-- Gate the reveal on the destination, local lighting and nearby art, with bounded waits.
local function waitForGround(limit: number, from: number, to: number)
	local t0 = os.clock()
	local target = nil
	local streamed, warmed = false, false
	local lastCount, stableAt = -1, t0
	local overlap = OverlapParams.new()
	overlap.MaxParts = 256
	while os.clock() - t0 < limit do
		local r = root()
		if r then
			if not r.Anchored then hold() end
			if not target or (target - r.Position).Magnitude > 24 then
				target = r.Position
				local at = target
				streamed, warmed, lastCount = not workspace.StreamingEnabled, false, -1
				overlap.FilterDescendantsInstances = {player.Character}
				if not streamed then
					task.spawn(function()
						local ok = pcall(function() player:RequestStreamAroundAsync(at, 6) end)
						if target == at then streamed = ok end
					end)
				end
			end
			local parts = workspace:GetPartBoundsInRadius(r.Position, 95, overlap)
			local visible = {}
			for _,part in parts do
				if part.Anchored and part.Transparency < 1 then table.insert(visible,part) end
			end
			if #visible ~= lastCount then
				lastCount = #visible
				stableAt = os.clock()
			end
			local lit = player:GetAttribute("LocalAmbienceReady") == true and lightSettled()
			local elapsed = os.clock() - t0
			if not groundLoaded(r) then
				bg.Sub.Text = "Loading ground..."
				stableAt = os.clock()
			elseif not lit then
				bg.Sub.Text = "Setting the lighting..."
			elseif not streamed or (#visible == 0 and elapsed < 4) or (os.clock()-stableAt < .6 and elapsed < 6) then
				bg.Sub.Text = "Loading nearby scenery..."
			else
				bg.Sub.Text = "Finishing the view..."
				local at = target
				local assets = {game:GetService("Lighting")}
				table.sort(visible, function(a,b)
					return (a.Position-at).Magnitude < (b.Position-at).Magnitude
				end)
				for _,part in visible do
					if part:IsA("MeshPart") or part:FindFirstChildOfClass("SpecialMesh") then table.insert(assets,part) end
					if #assets >= 65 then break end
				end
				task.spawn(function()
					local ok = pcall(function() game:GetService("ContentProvider"):PreloadAsync(assets) end)
					if target == at then warmed = ok end
				end)
				repeat task.wait(.1) until warmed or os.clock()-t0 >= limit
				RunService.RenderStepped:Wait()
				RunService.RenderStepped:Wait()
				if warmed and root() == r and (r.Position-at).Magnitude < 24 and groundLoaded(r) then return true end
			end
		end
		progress = from + (to-from)*math.min(.98,(os.clock()-t0)/limit)
		task.wait(.18)
	end
	warn("Nimbara loading deadline reached",target,streamed,warmed,lastCount)
	bg.Sub.Text = "Still streaming nearby scenery..."
	return false
end

local function lift()
	if root() and not groundLoaded(root()) then
		bg.Sub.Text = "Waiting for a safe landing..."
		-- Release the root so island rescue can act. Keep the overlay up during recovery.
		release()
		local deadline = os.clock()+8
		repeat task.wait(.2) until (root() and groundLoaded(root())) or os.clock() >= deadline
	end
	progress = 1
	task.wait(0.25)
	release()
	setAlpha(1, 0.6)
	gui.Enabled = false
	shown = false
end

---------------------------------------------------------------------------------------------------
-- Joining
local start = os.clock()
bg.Sub.Text = if workspace:GetAttribute("ServerMode") == "island" then "Loading your island..." else "Loading the Sky Plaza..."
if not game:IsLoaded() then
	progress = 0.15
	game.Loaded:Wait()
end
progress = 0.45
bg.Sub.Text = if workspace:GetAttribute("ServerMode") == "island" then "Loading your island..." else "Loading the Sky Plaza..."
local t0 = os.clock()
while not root() and os.clock() - t0 < 30 do
	progress = 0.45 + 0.2 * math.min(1, (os.clock() - t0) / 10)
	task.wait(0.1)
end
hold()
-- The character appears on a waiting pad before the save has loaded (a few seconds after a teleport,
-- while the last server lets go of it); the server moves it to its real spot only then. Wait for that
-- move, or the screen lifts over the pad and the world loads in around the player.
if player:GetAttribute("Loaded") ~= true then
	bg.Sub.Text = "Loading your save..."
	local t1 = os.clock()
	while player:GetAttribute("Loaded") ~= true and os.clock() - t1 < 45 do
		progress = 0.55 + 0.1 * math.min(1, (os.clock() - t1) / 15)
		task.wait(0.1)
	end
	-- the server places the character a frame or two after marking the save loaded
	local r = root()
	local from = r and r.Position
	local t2 = os.clock()
	while os.clock() - t2 < 1.5 do
		r = root()
		if r and from and (r.Position - from).Magnitude > 4 then
			break
		end
		task.wait(0.05)
	end
	if root() and not root().Anchored then
		hold()
	end
end
bg.Sub.Text = "Landing..."
waitForGround(20, 0.65, 0.95)
-- a moment longer, so the first look at the world isn't half-drawn
while os.clock() - start < 2.5 do
	task.wait(0.1)
end
lift()

-- a fresh character (respawn) appears where it should, so nothing more is needed there; but if it
-- spawns over unloaded ground, hold it until the ground is in
player.CharacterAdded:Connect(function(char)
	if shown then
		return
	end
	local r = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if r and not groundLoaded(r) then
		gui.Enabled = true
		bg.Sub.Text = "Loading..."
		progress, shownProgress = 0.3, 0.3
		setAlpha(0, 0.01)
		shown = true
		waitForGround(15, 0.3, 0.95)
		lift()
	end
end)

---------------------------------------------------------------------------------------------------
-- Portals: the server says "show" before it moves you and "arrive" once you're there
local remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")
local loading = remotes:WaitForChild("Loading", 30)
if loading then
	loading.OnClientEvent:Connect(function(kind: string, a: any)
		if kind == "show" then
			gui.Enabled = true
			shown = true
			bg.Sub.Text = if type(a) == "string" then "Travelling to " .. a .. "..." else "Travelling..."
			bg.Tip.Text = TIPS[math.random(1, #TIPS)]
			progress, shownProgress = 0.1, 0
			setAlpha(0, 0.35)
			hold()
		elseif kind == "arrive" then
			local t = os.clock()
			local r = root()
			if r and typeof(a) == "CFrame" then
				r.CFrame = a
			end
			progress = 0.55
			waitForGround(12, 0.55, 0.95)
			while os.clock() - t < 0.8 do
				task.wait(0.05)
			end
			lift()
		end
	end)
end
