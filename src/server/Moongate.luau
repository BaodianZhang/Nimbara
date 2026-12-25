-- Moongate (server): a pair of broken moon gates on Moonveil, linked to each other (task 019; user idea 2026-12-24,
-- moved to the rebuilt island 2026-12-25 when the old map was retired).
--
-- One gate stands on the arrival plateau by the path out of the arrival circle, its twin at the foot of the moon
-- hill where the shrine path and the wolf meadow trail part.
-- Each ring carries five sigils, all dark. Moonveil's beasts drop Moon Shards (MoonveilWildlife); each sigil wakes
-- for Moongate.PER shards offered at either altar. The restoring is each player's own: data.moonveil.gate counts
-- their lit sigils (saved, and carried over from the old island's gate), the player attribute MoongateSigils
-- mirrors it, and every client lights its own copy of both gates (Moongate.client). With all five lit, each gate
-- carries that player to the other.
-- The models are built here at server start (seated on the terrain under them), so they are the same on every
-- Moonveil server and nothing is stored in the place. Moongate.build(cf, name, open) also makes a preview in
-- Studio Edit for FitCheck. Falls off the island are Moonveil.luau's backstop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Moongate = {}

Moongate.SIGILS = 5
Moongate.PER = 5 -- Moon Shards per sigil
Moongate.ITEM = "MoonShard"

-- where the two gates stand (world XZ) and the point each one faces
local GATES = {
	{ name = "Moongate", at = Vector3.new(1240, 0, 977), face = Vector3.new(1236, 0, 1022) }, -- north of the path out of the arrival
	{ name = "ShrineGate", at = Vector3.new(1552, 0, 928), face = Vector3.new(1565, 0, 945) }, -- the moon hill's foot, by the fork
}

local STONE = Color3.fromRGB(150, 156, 176) -- moonlit blue-grey, the new island's stone
local STONE_DARK = Color3.fromRGB(104, 110, 134)
local TRIM = Color3.fromRGB(206, 204, 222)
local MOSS = Color3.fromRGB(96, 136, 88)
local SIGIL_DIM = Color3.fromRGB(70, 76, 104)
local GLOW = Color3.fromRGB(190, 214, 255)

local function part(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.Slate
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- a disc lying flat (cylinder axis up)
local function disc(model: Model, name: string, d: number, h: number, at: Vector3, color: Color3, mat: Enum.Material?): Part
	return part(model, name, Vector3.new(h, d, d), CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)), color, mat, Enum.PartType.Cylinder)
end

-- a ring of blocks in the gate's plane (local XY), centred at height cy
local function ring(model: Model, name: string, r: number, cy: number, thick: number, depth: number, n: number, color: Color3, mat: Enum.Material?, z: number?)
	local L = 2 * r * math.sin(math.pi / n) * 1.06
	for i = 0, n - 1 do
		local a = (i + 0.5) / n * 2 * math.pi
		local cf = CFrame.new(math.cos(a) * r, cy + math.sin(a) * r, z or 0) * CFrame.Angles(0, 0, a)
		part(model, name, Vector3.new(thick, L, depth), cf, color, mat)
	end
end

-- Builds the gate at `cf` (cf.Position = ground under the centre; the gate faces cf.LookVector).
function Moongate.build(cf: CFrame, name: string, open: boolean): Model
	local m = Instance.new("Model")
	m.Name = name
	local R, H = 6.6, 1.6 -- ring radius, dais height
	local cy = H + R + 0.75 -- ring centre: its bottom rests on the dais
	-- dais: a stone footing that steps down into a slope, three soft tiers and a moss skirt, so it grows out of
	-- the ground
	disc(m, "Footing", 19.6, 3, Vector3.new(0, -1.5, 0), STONE_DARK:Lerp(MOSS, 0.18))
	disc(m, "Dais", 19, 0.8, Vector3.new(0, 0.4, 0), STONE_DARK)
	disc(m, "Dais", 16.5, 0.6, Vector3.new(0, 1.1, 0), STONE)
	disc(m, "DaisTrim", 16.9, 0.12, Vector3.new(0, 1.46, 0), TRIM, Enum.Material.Marble)
	disc(m, "Dais", 13, 0.2, Vector3.new(0, 1.5, 0), STONE)
	for i = 1, 14 do
		local a = i / 14 * 2 * math.pi + 0.2
		local s = 1.0 + (i % 3) * 0.3 -- half sunk into the ground at the dais edge
		local p = part(m, "Moss", Vector3.new(s, s, s), CFrame.new(math.cos(a) * 9.4, 0.1, math.sin(a) * 9.4), MOSS, Enum.Material.Grass, Enum.PartType.Ball)
		p.CanCollide = false
	end
	-- the ring: main stones, a pale outer trim and an inner groove that glows when the gate is open
	ring(m, "Ring", R, cy, 1.5, 1.7, 26, STONE)
	ring(m, "RingTrim", R + 0.95, cy, 0.4, 1.2, 26, TRIM, Enum.Material.Marble)
	ring(m, "Groove", R - 0.82, cy, 0.18, 1.0, 26, if open then GLOW else SIGIL_DIM, if open then Enum.Material.Neon else Enum.Material.SmoothPlastic)
	for _, g in m:GetChildren() do
		if g.Name == "Groove" then
			(g :: BasePart).CanCollide = false -- inlaid trim inside the ring, out of reach: the ring is the solid
		end
	end
	-- crescent crest on top
	for i = -2, 2 do
		-- seated on the trim (its outer face is at R + 1.15), tapering to the tips
		local a = math.pi / 2 + i * 0.16
		local t = 0.5 - math.abs(i) * 0.08
		local rr = R + 1.15 + t / 2
		part(m, "Crest", Vector3.new(t, 1.1 - math.abs(i) * 0.2, 0.7), CFrame.new(math.cos(a) * rr, cy + math.sin(a) * rr, 0) * CFrame.Angles(0, 0, a), TRIM, Enum.Material.Marble)
	end
	-- five sigil sockets on the ring's face, both sides
	for i = 1, Moongate.SIGILS do
		local a = math.rad(90 + (i - 3) * 52) -- along the upper arc: 0, +-52, +-104 degrees from the top
		local at = Vector3.new(math.cos(a) * R, cy + math.sin(a) * R, 0)
		for _, side in { -1, 1 } do
			local face = CFrame.new(at + Vector3.new(0, 0, side * 0.9)) * CFrame.Angles(0, math.rad(90), 0)
			local frame = part(m, "Socket", Vector3.new(0.2, 1.5, 1.5), face, TRIM, Enum.Material.Marble, Enum.PartType.Cylinder)
			frame.CanCollide = false
			local s = part(m, "Sigil" .. i, Vector3.new(0.24, 1.0, 1.0), face, if open then GLOW else SIGIL_DIM, if open then Enum.Material.Neon else Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
			s.CanCollide = false
		end
	end
	-- the portal surface (shown by each client once that player has opened the gate)
	local portal = part(m, "Portal", Vector3.new(0.15, 2 * (R - 0.95), 2 * (R - 0.95)), CFrame.new(0, cy, 0) * CFrame.Angles(0, math.rad(90), 0), GLOW, Enum.Material.Neon, Enum.PartType.Cylinder)
	portal.CanCollide = false
	portal.CanQuery = false
	portal.Transparency = if open then 0.35 else 1
	local light = Instance.new("PointLight")
	light.Name = "PortalLight"
	light.Color = GLOW
	light.Range = 16
	light.Brightness = if open then 1.2 else 0
	light.Parent = portal
	-- offering altar in front: a short pillar with a basin
	local front = -4.6
	part(m, "AltarFoot", Vector3.new(2.2, 0.5, 2.2), CFrame.new(0, H + 0.25, front), STONE_DARK)
	part(m, "AltarPillar", Vector3.new(1.4, 1.8, 1.4), CFrame.new(0, H + 1.4, front), STONE)
	local altar = disc(m, "Altar", 2.4, 0.5, Vector3.new(0, H + 2.53, front), TRIM, Enum.Material.Marble) -- seated into the pillar
	local bowl = disc(m, "AltarBowl", 1.5, 0.12, Vector3.new(0, H + 2.86, front), if open then GLOW else SIGIL_DIM, if open then Enum.Material.Neon else Enum.Material.SmoothPlastic)
	bowl.CanCollide = false
	-- two small lanterns either side
	local B2 = 1.46 -- top of the middle tier's trim, where the lanterns stand
	for _, sx in { -1, 1 } do
		local x = sx * 7.6
		part(m, "LanternPost", Vector3.new(0.9, 2.6, 0.9), CFrame.new(x, B2 + 1.3, -2.2), STONE)
		local g = part(m, "LanternGlow", Vector3.new(0.8, 0.8, 0.8), CFrame.new(x, B2 + 3.0, -2.2), Color3.fromRGB(255, 214, 150), Enum.Material.Neon)
		part(m, "LanternCap", Vector3.new(1.7, 0.35, 1.7), CFrame.new(x, B2 + 3.55, -2.2), TRIM, Enum.Material.Marble)
		local pl = Instance.new("PointLight") -- (the glow is solid: the cap rests on it)
		pl.Color = Color3.fromRGB(255, 214, 150)
		pl.Range = 13
		pl.Brightness = 1.2
		pl.Parent = g
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GatePrompt"
	prompt.ObjectText = if open then "Return Gate" else "Moongate"
	prompt.ActionText = if open then "Step through" else "Offer Moon Shards"
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = altar
	m:SetAttribute("AlwaysOpen", open)
	-- everything above was laid out about the origin; move it onto the ground at cf
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.CFrame = cf * p.CFrame
		end
	end
	m.WorldPivot = cf
	return m
end

-- the gate's ground: 17 terrain samples under its dais; it sits 60% of the way from the lowest to the highest, so
-- the uphill edge beds into the slope and the stone footing under the dais shows on the downhill side
local function seat(at: Vector3, face: Vector3): CFrame
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	rp.IgnoreWater = false
	local low, high = math.huge, -math.huge
	for i = 0, 16 do
		local off = if i == 0 then Vector3.zero else Vector3.new(math.cos(i * math.pi / 8), 0, math.sin(i * math.pi / 8)) * 9.5
		local hit = workspace:Raycast(Vector3.new(at.X + off.X, 600, at.Z + off.Z), Vector3.new(0, -500, 0), rp)
		if hit then
			low = math.min(low, hit.Position.Y)
			high = math.max(high, hit.Position.Y)
		end
	end
	local y = if low < math.huge then low + (high - low) * 0.6 - 0.15 else 195
	local p = Vector3.new(at.X, y, at.Z)
	return CFrame.lookAt(p, Vector3.new(face.X, y, face.Z))
end

-- standing in front of a gate's altar, facing away from it (out of the portal)
local function front(gate: Model): CFrame
	local cf = gate.WorldPivot
	local stand = cf * CFrame.new(0, 3.5, -9)
	return CFrame.lookAt(stand.Position, stand.Position + cf.LookVector)
end

local function travel(pl: Player, to: CFrame)
	local char = pl.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then
		return
	end
	pl:SetAttribute("MoongateTravel", workspace:GetServerTimeNow()) -- the client fades its screen
	task.wait(0.35)
	if char.Parent then
		char:PivotTo(to)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

function Moongate.init(hosted: boolean)
	if not hosted then
		return
	end
	local Progress = require(script.Parent.Progress)
	local DataService = require(script.Parent.DataService)
	local folder = Instance.new("Folder")
	folder.Name = "Moongate"
	local gates = {}
	local plants = workspace:FindFirstChild("MoonveilNew") and workspace.MoonveilNew:FindFirstChild("Plants")
	for i, g in GATES do
		local cf = seat(g.at, g.face)
		gates[i] = Moongate.build(cf, g.name, false)
		gates[i].Parent = folder
		-- clear the meadow grass and flowers under the dais (they would poke through the stone)
		if plants then
			for _, d in plants:GetDescendants() do
				if d:IsA("BasePart") and ((d.Position - cf.Position) * Vector3.new(1, 0, 1)).Magnitude < 11.5 then
					d:Destroy()
				end
			end
		end
	end
	folder.Parent = workspace

	local function lit(pl: Player): number
		local data = DataService.get(pl)
		return if data and data.moonveil then data.moonveil.gate or 0 else 0
	end
	local function mirror(pl: Player)
		pl:SetAttribute("MoongateSigils", lit(pl))
	end
	local function watch(pl: Player)
		task.spawn(function()
			for _ = 1, 60 do
				if DataService.get(pl) then
					break
				end
				task.wait(0.5)
			end
			if pl.Parent then
				mirror(pl)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, pl in Players:GetPlayers() do
		watch(pl)
	end

	local busy: { [Player]: boolean } = {}
	for i, gate in gates do
		local other = gates[3 - i]
		gate.Altar.GatePrompt.Triggered:Connect(function(pl)
			if busy[pl] then
				return
			end
			local root = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local data = DataService.get(pl)
			if not data or not root or (root.Position - gate.Altar.Position).Magnitude > 14 then
				return
			end
			busy[pl] = true
			data.moonveil = data.moonveil or {}
			local n = data.moonveil.gate or 0
			if n >= Moongate.SIGILS then
				pcall(function()
					pl:RequestStreamAroundAsync(other.WorldPivot.Position, 4)
				end)
				travel(pl, front(other))
			elseif Progress.take(pl, { [Moongate.ITEM] = Moongate.PER }) then
				n += 1
				data.moonveil.gate = n
				mirror(pl)
				if n >= Moongate.SIGILS then
					Progress.notify(pl, "The fifth sigil wakes. The Moongates are open: each now carries you to the other.", "reward")
				else
					Progress.notify(pl, string.format("A sigil wakes on the Moongates. (%d of %d)", n, Moongate.SIGILS), "reward")
				end
			else
				Progress.notify(pl, string.format("Each sigil needs %d Moon Shards. Moonveil's beasts carry them.", Moongate.PER), "info")
			end
			busy[pl] = nil
		end)
	end
	Players.PlayerRemoving:Connect(function(pl)
		busy[pl] = nil
	end)
end

return Moongate
