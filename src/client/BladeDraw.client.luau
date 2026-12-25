--!strict
-- BladeDraw: drawing the blade from the back and putting it away, for every player in view.
-- The sword is worn across the back (Combat.updateHeldWeapon). Pressing draw plays a reach-over-the-
-- shoulder grab, the server moves the blade into the hand a beat later (Combat.draw waits for it), then
-- the arm pulls it out in an arc down into guard while a glint runs along the edge and a few sparks fly
-- (the "shing"). Sheathing is the same move backwards: up over the shoulder, a click of light at the
-- scabbard. Attacks that draw the blade on their own (autoDraw) skip the reach and only get the glint.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Poses = require(script.Parent:WaitForChild("Poses"))

-- reach back over the right shoulder, grip, rip it out in an arc and settle into guard
local DRAW = { dur = 0.5, noTrail = true, keys = {
	{ 0, {} },
	{ 0.3, { ry = -0.35, rp = 2.75, rr = 0.55, rt = 0.4, re = 2.3, xa = 0.4, wy = 0.32, wx = -0.06, by = 0.12, ly = 0.25, lp = 0.2, le = 0.5 }, "out" },
	{ 0.42, { ry = -0.3, rp = 2.85, rr = 0.5, rt = 0.3, re = 2.1, wy = 0.3, by = 0.12, ly = 0.25, lp = 0.2, le = 0.5 }, "smooth" },
	{ 0.72, { ry = 0.55, rp = 1.0, rr = -0.1, rt = -0.4, re = 0.5, xa = -0.4, wy = -0.22, by = -0.08, bd = 0.12, lp = 0.35, le = 0.9, fl = 0.35, fr = -0.25 }, "snap" },
	{ 1, { ry = 0.25, rp = 0.75, re = 0.7, lp = 0.3, le = 0.8, bd = 0.08 }, "smooth" },
} }
-- the reverse: lift the blade up over the shoulder, slide it home, the hand comes back down
local SHEATHE = { dur = 0.55, noTrail = true, keys = {
	{ 0, {} },
	{ 0.4, { ry = -0.3, rp = 2.8, rr = 0.5, rt = 0.35, re = 2.2, wy = 0.3, by = 0.1, lp = 0.15 }, "out" },
	{ 0.62, { ry = -0.32, rp = 2.9, rr = 0.55, rt = 0.4, re = 2.3, wy = 0.32, by = 0.1 }, "smooth" },
	{ 1, {}, "smooth" },
} }

local fx = Instance.new("Folder")
fx.Name = "BladeDrawFx"
fx.Parent = workspace

local live: { any } = {}
RunService.Heartbeat:Connect(function(dt)
	local i = 1
	while i <= #live do
		local e = live[i]
		e.age += dt
		if e.step(e.age) then
			i += 1
		else
			e.done()
			table.remove(live, i)
		end
	end
end)

local function blade(char: Model): (Model?, Attachment?, Attachment?)
	local w = char:FindFirstChild("Weapon")
	if not w or not w:IsA("Model") or not w.PrimaryPart then
		return nil, nil, nil
	end
	local tr = w.PrimaryPart:FindFirstChildOfClass("Trail")
	return w, tr and tr.Attachment0, tr and tr.Attachment1
end

-- a bright line runs from the hilt to the point and leaves a star at the tip
local function glint(char: Model)
	local w, a0, a1 = blade(char)
	if not w or not a0 or not a1 then
		return
	end
	local color = Color3.new(1, 1, 1)
	local streak = Instance.new("Part")
	streak.Anchored, streak.CanCollide, streak.CanQuery, streak.CanTouch, streak.CastShadow = true, false, false, false, false
	streak.Material = Enum.Material.Neon
	streak.Color = color
	streak.Size = Vector3.new(0.08, 0.08, 0.1)
	streak.Parent = fx
	local star = streak:Clone()
	star.Shape = Enum.PartType.Ball
	star.Transparency = 1
	star.Parent = fx
	local light = Instance.new("PointLight")
	light.Range = 7
	light.Brightness = 0
	light.Parent = star
	table.insert(live, {
		age = 0,
		step = function(age)
			if not a0.Parent or not a1.Parent then
				return false
			end
			local p0, p1 = a0.WorldPosition, a1.WorldPosition
			local k = math.clamp(age / 0.16, 0, 1)
			local head = p0:Lerp(p1, k)
			local tail = p0:Lerp(p1, math.max(0, k - 0.35))
			local len = math.max(0.05, (head - tail).Magnitude)
			streak.CFrame = CFrame.lookAt((head + tail) / 2, head + (p1 - p0).Unit * 0.01)
			streak.Size = Vector3.new(0.09, 0.09, len)
			streak.Transparency = if k >= 1 then math.clamp((age - 0.16) / 0.08, 0, 1) else 0
			local s = math.clamp((age - 0.12) / 0.1, 0, 1)
			local pop = if s < 0.4 then s / 0.4 else 1 - (s - 0.4) / 0.6
			star.CFrame = CFrame.new(p1)
			star.Size = Vector3.one * (0.1 + 0.9 * pop)
			star.Transparency = 1 - pop
			light.Brightness = 2.5 * pop
			return age < 0.3
		end,
		done = function()
			streak:Destroy()
			star:Destroy()
		end,
	})
end

local watched: { [Player]: boolean } = {}
local function watch(p: Player)
	if watched[p] then
		return
	end
	watched[p] = true
	local was = p:GetAttribute("Drawn") == true
	p:GetAttributeChangedSignal("Drawn"):Connect(function()
		local now = p:GetAttribute("Drawn") == true
		if now == was then
			return
		end
		was = now
		local char = p.Character
		if not char then
			return
		end
		-- a draw that comes with an attack (autoDraw) is already swinging: only the glint
		local swinging = Poses.playing(char)
		if now then
			if not swinging then
				Poses.play(char, DRAW)
			end
			-- the blade reaches the hand (the server's grip move) a beat in; glint as it clears the back
			local seen = false
			local conn
			conn = char.ChildAdded:Connect(function(c)
				if c.Name == "Weapon" and not seen then
					seen = true
					conn:Disconnect()
					task.delay(0.03, function()
						glint(char)
					end)
				end
			end)
			task.delay(0.6, function()
				if conn.Connected then
					conn:Disconnect()
				end
			end)
		else
			Poses.play(char, SHEATHE)
		end
	end)
end
for _, p in Players:GetPlayers() do
	watch(p)
end
Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(function(p)
	watched[p] = nil
end)
