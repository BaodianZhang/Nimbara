--!strict
-- LockOn: how lock-on looks and how its camera moves. SwordArts (Codex) still decides what is locked
-- (T / middle mouse / R3); this script reads SwordArts.target() and dresses it.
-- Why (the user: "locking onto an enemy looks sloppy"): the old camera lerped the CFrame toward a goal
-- right after Roblox's own camera wrote it, every frame, so the two fought (jitter, drift, a sway when
-- the target moved), and the reticle - two spinning diamonds and a second health bar - sat on the
-- monster's middle, on top of its own bar. Built after the lock-on write-ups in tools/combat/RESEARCH.md
-- (Elden Ring's lock-on UX, critpoints' lock-on camera styles):
--   * while locked the camera is ours (Scriptable): it orbits behind the player on a damped yaw spring
--     toward the line player -> target, keeps the distance and pitch the player had, frames both (the
--     aim point leans 40% toward the target), eases its own position, and pulls in before walls
--   * the marker is a ring of four brackets on the ground under the target that snap shut from wide
--     when the lock lands, breathe slowly and turn, plus a small chevron over its head; the monster's
--     own bar shows its health
--   * unlocking hands the camera back where it is

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local SwordArts = require(script.Parent:WaitForChild("SwordArts"))

local COLOR = Color3.fromRGB(255, 128, 104)
local HOT = Color3.fromRGB(255, 236, 214)
local SEGS = 3 -- straight pieces per bracket arc

local fx = Instance.new("Folder")
fx.Name = "LockOnFx"
fx.Parent = workspace

local current: Model? = nil
local lockedAt = 0
local brackets: { { Part } } = {}
local chevron: BillboardGui? = nil
local camState: any = nil

local function part(color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.new(0.12, 0.05, 0.5)
	p.Parent = fx
	return p
end

local function makeChevron(): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = "LockChevron"
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(34, 26)
	for i, rot in { 38, -38 } do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = COLOR
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.new(0.5, if i == 1 then -6 else 6, 0.5, 0)
		f.Size = UDim2.fromOffset(16, 4)
		f.Rotation = rot
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(40, 16, 14)
		s.Thickness = 1
		s.Transparency = 0.3
		s.Parent = f
		f.Parent = bb
	end
	local sc = Instance.new("UIScale")
	sc.Parent = bb
	return bb
end

local function clear()
	for _, b in brackets do
		for _, p in b do
			p:Destroy()
		end
	end
	brackets = {}
	if chevron then
		chevron:Destroy()
		chevron = nil
	end
end

local function radiusOf(m: Model): number
	local r = m:GetAttribute("Radius")
	if type(r) == "number" then
		return r
	end
	local _, size = m:GetBoundingBox()
	return math.clamp(math.max(size.X, size.Z) * 0.5, 1, 8)
end

local function groundY(m: Model, at: Vector3): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex: { Instance } = { fx, m }
	if player.Character then
		table.insert(ex, player.Character)
	end
	params.FilterDescendantsInstances = ex
	local r = workspace:Raycast(at + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), params)
	return if r then r.Position.Y else at.Y - 2
end

local function begin(m: Model)
	clear()
	lockedAt = os.clock()
	for _ = 1, 4 do
		local b = {}
		for _ = 1, SEGS do
			table.insert(b, part(COLOR))
		end
		table.insert(brackets, b)
	end
	chevron = makeChevron()
	chevron.Adornee = m.PrimaryPart
	local _, size = m:GetBoundingBox()
	chevron.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.5 + 1.6, 0)
	chevron.Parent = player:FindFirstChildOfClass("PlayerGui")
	-- the camera: take over from where it is
	local cam = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if cam and root then
		local focus = root.Position + Vector3.new(0, 2.2, 0)
		local off = cam.CFrame.Position - focus
		local dist = math.clamp(off.Magnitude, 9, 22)
		local pitch = math.clamp(math.asin(math.clamp(off.Unit.Y, -1, 1)), math.rad(8), math.rad(40))
		camState = {
			dist = dist,
			pitch = pitch,
			yaw = math.atan2(off.X, off.Z),
			aim = focus,
			pos = cam.CFrame.Position,
			was = cam.CameraType,
		}
		cam.CameraType = Enum.CameraType.Scriptable
	end
end

local function finish()
	clear()
	local cam = workspace.CurrentCamera
	if cam and camState then
		cam.CameraType = Enum.CameraType.Custom
	end
	camState = nil
end

local function angDiff(a: number, b: number): number
	return (b - a + math.pi) % (2 * math.pi) - math.pi
end

RunService:BindToRenderStep("NimbaraLockOnLook", Enum.RenderPriority.Camera.Value + 3, function(dt)
	local m = SwordArts.target()
	if m ~= current then
		if current then
			finish()
		end
		current = m
		if m then
			begin(m)
		end
	end
	-- the old reticle stays hidden: this script draws the lock now
	local pg = player:FindFirstChildOfClass("PlayerGui")
	local old = pg and pg:FindFirstChild("LockReticle")
	if old and old:IsA("BillboardGui") and old.Enabled then
		old.Enabled = false
	end
	if not m or not m.PrimaryPart then
		return
	end
	local tp = m.PrimaryPart.Position
	local t = os.clock()
	local age = t - lockedAt
	-- the brackets: wide and white when the lock lands, snapping shut in 0.18 s, then breathing
	local r = radiusOf(m) + 0.9
	local close = math.clamp(age / 0.18, 0, 1)
	local e = 1 - (1 - close) ^ 3
	local rr = r * (1.9 - 0.9 * e) * (1 + 0.04 * math.sin(t * 3))
	local y = groundY(m, tp) + 0.08
	local turn = t * 0.6
	local color = HOT:Lerp(COLOR, e)
	for bi, b in brackets do
		local mid = turn + (bi - 1) * math.pi / 2
		local span = math.rad(52)
		for si, p in b do
			local a0 = mid - span / 2 + span * (si - 1) / SEGS
			local a1 = mid - span / 2 + span * si / SEGS
			local p0 = Vector3.new(tp.X + math.cos(a0) * rr, y, tp.Z + math.sin(a0) * rr)
			local p1 = Vector3.new(tp.X + math.cos(a1) * rr, y, tp.Z + math.sin(a1) * rr)
			p.Size = Vector3.new(0.14, 0.05, (p1 - p0).Magnitude + 0.04)
			p.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
			p.Color = color
		end
	end
	if chevron then
		local sc = chevron:FindFirstChildOfClass("UIScale")
		if sc then
			sc.Scale = (1.7 - 0.7 * e) * (1 + 0.06 * math.sin(t * 5))
		end
		local _, size = m:GetBoundingBox()
		chevron.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.5 + 1.5 + 0.18 * math.sin(t * 4), 0)
	end
	-- the camera
	local cam = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not cam or not root or not camState then
		return
	end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		-- something else took the camera (a cutscene): leave it alone this frame
		return
	end
	local focus = root.Position + Vector3.new(0, 2.2, 0)
	local flatTo = (tp - focus) * Vector3.new(1, 0, 1)
	if flatTo.Magnitude > 0.5 then
		local back = -flatTo.Unit
		local want = math.atan2(back.X, back.Z)
		-- a damped spring on the yaw alone: it settles behind you without overshoot or jitter
		camState.yaw += angDiff(camState.yaw, want) * (1 - math.exp(-dt * 6))
	end
	local cp = math.cos(camState.pitch)
	local dir = Vector3.new(math.sin(camState.yaw) * cp, math.sin(camState.pitch), math.cos(camState.yaw) * cp)
	-- the aim leans toward the target so both stay framed; it eases, so a dashing monster doesn't yank it
	local aimWant = focus:Lerp(Vector3.new(tp.X, math.min(tp.Y, focus.Y + 2), tp.Z), 0.4)
	camState.aim = camState.aim:Lerp(aimWant, 1 - math.exp(-dt * 10))
	local posWant = focus + dir * camState.dist
	-- walls: pull in before them
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex: { Instance } = { fx, m }
	if player.Character then
		table.insert(ex, player.Character)
	end
	params.FilterDescendantsInstances = ex
	local hit = workspace:Raycast(focus, posWant - focus, params)
	if hit then
		posWant = hit.Position + (focus - hit.Position).Unit * 0.6
	end
	camState.pos = camState.pos:Lerp(posWant, 1 - math.exp(-dt * 14))
	cam.CFrame = CFrame.lookAt(camState.pos, camState.aim)
end)

player.CharacterAdded:Connect(function()
	if current then
		finish()
		current = nil
	end
end)
