-- ForgeDress (client): dresses invisible marker parts with MeshForge meshes near the camera (task 021).
-- A marker carries Forge = "crystal" | "lotusAltar" | "mossCollar" | "wisteria" plus the recipe's attributes
-- (Palette, Seed, Size, BaseOffset / BaseY; R, H, Ground for a moss collar; Len, Count for wisteria). A
-- marker's Near attribute shortens the build distance for small, numerous details. The server and Edit only
-- hold the markers (with collision and lights); the meshes are made here because EditableMesh content is
-- neither saved with the place nor replicated.
-- Meshes whose recipe has info.sway (wisteria) swing gently from their hanging point: two slow sines and a
-- breeze that comes and goes, eased (no frame ever jumps), only within SWAY_NEAR of the camera.
-- Trees with a SwayPivot attribute (set by TreeDress: the trunk's foot) lean about it in the same breeze,
-- every visible MeshPart that is a direct child of the tree; their collision cells stay still. Wisteria hung
-- on a tree rides on the tree's lean, so a strand never parts from its branch.
-- Meshes are built one per frame inside NEAR studs of the camera and dropped beyond FAR, so a room full
-- of crystals never builds in one hitch and far islands cost nothing.
--
--   local Dress = require(script.Parent.ForgeDress)
--   Dress.start()
--   Dress.parts(marker) -> { [group] = MeshPart } once built (nil before)

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Recipes = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("MeshRecipes"))
local TreeRecipes = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("TreeRecipes"))
local BM = require(ReplicatedStorage.Nimbara:WaitForChild("BlenderMesh"))
local MeshData = ReplicatedStorage.Nimbara:WaitForChild("Meshes")

local Dress = {}

local NEAR, FAR = 180, 240

-- draw distance follows the player's graphics quality, so a phone on low settings dresses far fewer trees and
-- props than a desktop on high (Moonveil's gardens hold a few thousand markers). Re-read every few seconds.
local UserInputService = game:GetService("UserInputService")
local Quality = require(script.Parent:WaitForChild("Quality"))
local function distanceScale(): number -- the Graphics setting (Auto follows Roblox's own quality level)
	return Quality.scale()
end
local SWAY_NEAR = 140
local BUILD_BUDGET = 0.004 -- seconds of each frame spent placing scenery while an area fills in
local TREE_NEAR = 200
local camera = workspace.CurrentCamera
local folder: Folder
local markers: { [BasePart]: any } = {}
local swayRecs = {} -- only the records that sway: the per-frame loop walks these, not every marker (ground cover is static)
local queue: { BasePart } = {}
local trees: { [Model]: any } = {}

local function recipeFor(m: BasePart)
	local kind = m:GetAttribute("Forge")
	if kind == "crystal" then
		local size = m:GetAttribute("Size") or 3
		local count = if size < 1.6 then 4 elseif size < 3.2 then 5 else 6
		return Recipes.crystalCluster(m:GetAttribute("Seed") or 1, m:GetAttribute("Palette") or "moon", size, count),
			m.CFrame * CFrame.new(0, m:GetAttribute("BaseOffset") or 0, 0)
	elseif kind == "lotusAltar" then
		local p = m.Position
		return Recipes.lotusAltar(m:GetAttribute("Size") or 4.2), CFrame.new(p.X, m:GetAttribute("BaseY") or p.Y, p.Z)
	elseif kind == "mossCollar" then
		return TreeRecipes.mossCollar(m:GetAttribute("Seed") or 1, m:GetAttribute("R") or 2, m:GetAttribute("H") or 0.9, m:GetAttribute("Ground")),
			m.CFrame * CFrame.new(0, m:GetAttribute("BaseOffset") or 0, 0)
	elseif kind == "wisteria" then
		return TreeRecipes.wisteria(m:GetAttribute("Seed") or 1, m:GetAttribute("Len") or 4, m:GetAttribute("Palette") or "moon", m:GetAttribute("Count")),
			m.CFrame * CFrame.new(0, m:GetAttribute("BaseOffset") or 0, 0)
	end
	return nil
end

-- Forge = "blender": a model made in Blender (tools/blender/moon_tree.py and friends), drawn from data modules in
-- Nimbara.Meshes. Mesh = base name, Parts = "Bark,Crown" (modules <Mesh>_<part>). One copy of each part is baked
-- per mesh and cloned for every other marker of it (a baked MeshPart clones with its content). SwayAmp (radians)
-- makes the whole model lean about its foot in the shared breeze; Scale (default 1) sizes the model about its foot.
local baked: { [string]: MeshPart } = {}
local failedAt: { [string]: number } = {}
local RETRY = 12 -- seconds before a mesh that found the EditableMesh budget full is tried again
local function blenderPart(name: string): MeshPart?
	local p = baked[name]
	if p and p.Parent ~= nil then
		return p:Clone(), false
	end
	if failedAt[name] and os.clock() - failedAt[name] < RETRY then
		return nil
	end
	local mod = MeshData:FindFirstChild(name)
	if not mod then
		warn("ForgeDress: no mesh data " .. name)
		return nil
	end
	local part, live = BM.build(require(mod), CFrame.identity, nil)
	if live and live.stub then
		-- the budget was full: never keep the empty stand-in as the template; try again in a little while
		part:Destroy()
		failedAt[name] = os.clock()
		return nil
	end
	failedAt[name] = nil
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	local keep = part:Clone()
	keep.Parent = script -- a template kept out of the world, cloned for every other placement
	baked[name] = keep
	return part, true
end

local function buildBlender(m: BasePart, rec)
	local base = m:GetAttribute("Mesh")
	local cf = m.CFrame * CFrame.new(0, m:GetAttribute("BaseOffset") or 0, 0)
	local model = Instance.new("Model")
	model.Name = "Dress_" .. m.Name
	local parts, list = {}, {}
	local missing = 0
	local scale = m:GetAttribute("Scale") or 1
	local single = m:GetAttribute("Parts") == nil -- a one-module model (Bush<Kind><Seed>): no part suffix
	for name in string.gmatch(m:GetAttribute("Parts") or "Main", "[^,]+") do
		local part, fresh = blenderPart(if single then base else base .. "_" .. name)
		if part then
			-- the template sits at the origin; the data's pivot is the model's foot
			local rel = part.CFrame
			if scale ~= 1 then
				part.Size *= scale
				rel = CFrame.new(rel.Position * scale) * rel.Rotation
			end
			part.CFrame = cf * rel
			part.CastShadow = not m:GetAttribute("NoShadow")
			part.Parent = model
			parts[name] = part
			table.insert(list, { part, rel })
		else
			missing += 1
		end
		if fresh then
			task.wait() -- a new bake is heavy: give the frame back; a cached clone is cheap, so carry straight on
		end
	end
	if rec.gone or missing > 0 then
		-- (a part waiting on the mesh budget: leave the marker undressed, so the next scan queues it again; the
		-- parts that did build are cached templates by now, so the retry is cheap)
		model:Destroy()
		return
	end
	model.Parent = folder
	rec.model, rec.parts = model, parts
	local amp = m:GetAttribute("SwayAmp")
	if amp then
		local seed = (m.Position.X * 0.13 + m.Position.Z * 0.071) % (2 * math.pi)
		rec.sway = { pivot = cf, parts = list, cfg = { amp = amp, speed = 0.7, phase = seed } }
		swayRecs[rec] = true
		-- ground cover (ferns, flowers, lilies, reeds) also parts round anyone walking through it
		local mesh = m:GetAttribute("Mesh")
		if typeof(mesh) == "string" and (string.find(mesh, "Fern", 1, true) or string.find(mesh, "Wildflower", 1, true)
			or string.find(mesh, "SpiderLily", 1, true) or string.find(mesh, "Reeds", 1, true)) then
			rec.sway.push = { lean = Vector3.zero, v = Vector3.zero }
		end
	end
end

local startedAt = os.clock()
local function build(m: BasePart, rec)
	if m:GetAttribute("Forge") == "blender" then
		-- let the client's own start-up meshes (ability effects, the HUD) take their EditableMesh budget first
		local wait = 4 - (os.clock() - startedAt)
		if wait > 0 then
			task.wait(wait)
		end
		return buildBlender(m, rec)
	end
	local recipe, cf = recipeFor(m)
	if not recipe then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Dress_" .. m.Name
	local parts = {}
	for _, spec in recipe.parts do
		local ok, part, live = pcall(function()
			-- static: baked to opaque content so the EditableMesh budget is freed at once
			local opts = table.clone(spec[2] or {})
			opts.static = true
			return recipe.builder:build(spec[1], opts)
		end)
		if ok and part then
			part.Name = spec[1]
			part.CFrame = cf * CFrame.new(live.offset)
			part.Parent = model
			parts[spec[1]] = part
		end
	end
	if rec.gone then
		model:Destroy()
		return
	end
	model.Parent = folder
	rec.model, rec.parts, rec.info = model, parts, recipe.info
	if recipe.info and recipe.info.sway then
		-- each part's offset from the hanging point, kept so the swing is exact every frame
		local list = {}
		for _, part in parts do
			table.insert(list, { part, cf:ToObjectSpace(part.CFrame) })
		end
		local tree = m:FindFirstAncestorWhichIsA("Model")
		rec.sway = { pivot = cf, parts = list, cfg = recipe.info.sway, tree = tree and trees[tree] }
		swayRecs[rec] = true
	end
end

local function clear(rec)
	if rec.model then
		rec.model:Destroy()
	end
	rec.model, rec.parts, rec.sway = nil, nil, nil
	swayRecs[rec] = nil
end

local function watch(d: Instance)
	if d:IsA("BasePart") and d:GetAttribute("Forge") and not markers[d] then
		-- markers are anchored and never move: keep their place and reach, so the scan below reads no properties
		markers[d] = { queued = false, pos = d.Position, reach = d:GetAttribute("Near") or NEAR }
	elseif d:IsA("Model") and typeof(d:GetAttribute("SwayPivot")) == "Vector3" and not trees[d] then
		local p = d:GetAttribute("SwayPivot")
		trees[d] = {
			pivot = p,
			amp = d:GetAttribute("SwayAmp") or math.rad(0.45),
			phase = (p.X * 0.13 + p.Z * 0.071) % (2 * math.pi),
			rest = {} :: { [BasePart]: CFrame }, -- each visible part's place at rest (as the server has it)
			T = CFrame.identity,
			near = false,
			moving = false,
		}
	end
end

function Dress.parts(m: BasePart)
	local rec = markers[m]
	return rec and rec.parts
end

-- the dressed model of a marker (nil until it is built near the camera)
function Dress.model(m: BasePart): Model?
	local rec = markers[m]
	return rec and rec.model
end

-- a struck swaying model (a gather tree) shivers: a quick decaying wobble on top of its sway
function Dress.kick(m: BasePart, strong: boolean, from: Vector3?)
	local rec = markers[m]
	if not rec or not rec.sway then
		return false
	end
	local away = if from then (m.Position - from) * Vector3.new(1, 0, 1) else Vector3.xAxis
	away = if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis
	rec.kick = { t0 = os.clock(), amp = if strong then 0.05 else 0.03, axis = Vector3.yAxis:Cross(away) }
	return true
end

function Dress.start()
	if folder then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "ForgeDress"
	folder.Parent = workspace
	for _, d in workspace:GetDescendants() do
		watch(d)
	end
	workspace.DescendantAdded:Connect(watch)
	workspace.DescendantRemoving:Connect(function(d)
		local rec = markers[d]
		if rec then
			rec.gone = true
			clear(rec)
			markers[d] = nil
		end
	end)
	local busy = false
	local scanAt = 0
	-- sway: a slow breeze strength that drifts (eased toward a new target every few seconds), shared by all
	local breeze, breezeTo, breezeAt = 0.6, 0.6, 0
	local swayParts, swayCFs = {}, {}
	-- characters that push ground cover aside: refreshed a few times a second
	local walkers, walkersAt = {}, 0
	local PUSH_R, PUSH_LEAN = 3.4, 0.6
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		if now >= breezeAt then
			breezeAt = now + 4 + math.random() * 5
			breezeTo = 0.35 + math.random() * 0.8
		end
		breeze += (breezeTo - breeze) * math.min(1, dt * 0.4)
		local cam = camera.CFrame.Position
		table.clear(swayParts)
		table.clear(swayCFs)
		if now >= walkersAt then
			walkersAt = now + 0.2
			table.clear(walkers)
			for _, pl in Players:GetPlayers() do
				local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
				if r and (r.Position - cam).Magnitude < 70 then
					table.insert(walkers, r)
				end
			end
		end
		-- trees first: a strand on a tree hangs from where the tree is this frame
		for _, tr in trees do
			if tr.near then
				local t = now * 0.9 + tr.phase
				local ax = tr.amp * breeze * (math.sin(t) + 0.3 * math.sin(t * 2.1 + 0.7))
				local az = tr.amp * breeze * 0.8 * (math.sin(t * 0.77 + 1.9) + 0.25 * math.sin(t * 1.7))
				tr.T = CFrame.new(tr.pivot) * CFrame.Angles(ax, 0, az) * CFrame.new(-tr.pivot)
				tr.moving = true
				for part, rest in tr.rest do
					table.insert(swayParts, part)
					table.insert(swayCFs, tr.T * rest)
				end
			end
		end
		for rec in swayRecs do
			local sw = rec.sway
			local tr = sw and sw.tree
			if sw and ((sw.pivot.Position - cam).Magnitude < SWAY_NEAR or (tr and tr.moving)) then
				local c = sw.cfg
				local t = now * c.speed + c.phase
				local ax = c.amp * breeze * (math.sin(t) + 0.35 * math.sin(t * 2.3 + 1.1))
				local az = c.amp * breeze * 0.7 * (math.sin(t * 0.83 + 2.0) + 0.3 * math.sin(t * 1.9))
				local pcf = (if tr then tr.T else CFrame.identity) * sw.pivot * CFrame.Angles(ax, 0, az)
				local kick = rec.kick
				if kick then
					local age = now - kick.t0
					if age > 1 then
						rec.kick = nil
					else
						local k = kick.amp * math.exp(-age * 4.5) * math.sin(age * 26)
						local foot = sw.pivot.Position
						pcf = CFrame.new(foot) * CFrame.fromAxisAngle(kick.axis, k) * CFrame.new(-foot) * pcf
					end
				end
				local push = sw.push
				if push and #walkers > 0 and (sw.pivot.Position - cam).Magnitude < 60 then
					-- lean away from the nearest walker: a stiff spring going out, a soft one coming back
					local foot = sw.pivot.Position
					local goal = Vector3.zero
					for _, r in walkers do
						local d = foot - r.Position
						if math.abs(d.Y) < 4.5 then
							local flat = Vector3.new(d.X, 0, d.Z)
							local dist = flat.Magnitude
							if dist < PUSH_R then
								local dir = if dist > 0.05 then flat / dist else Vector3.xAxis
								goal += dir * (1 - dist / PUSH_R) ^ 1.3
							end
						end
					end
					if goal.Magnitude > 1 then
						goal = goal.Unit
					end
					local k = if goal.Magnitude > push.lean.Magnitude then 90 else 14
					local damp = if goal.Magnitude > push.lean.Magnitude then 14 else 5.5
					push.v += ((goal - push.lean) * k - push.v * damp) * math.min(dt, 1 / 30)
					push.lean += push.v * math.min(dt, 1 / 30)
					local l = push.lean.Magnitude
					if l > 0.01 then
						local axis = Vector3.yAxis:Cross(push.lean / l)
						pcf = CFrame.new(foot) * CFrame.fromAxisAngle(axis, math.min(l, 1.2) * PUSH_LEAN) * CFrame.new(-foot) * pcf
					end
				end
				for _, e in sw.parts do
					if e[1].Parent then
						table.insert(swayParts, e[1])
						table.insert(swayCFs, pcf * e[2])
					end
				end
			end
		end
		if #swayParts > 0 then
			workspace:BulkMoveTo(swayParts, swayCFs, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local cam = camera.CFrame.Position
		-- distance scan twice a second; building is one marker per frame, nearest first
		if now >= scanAt then
			scanAt = now + 0.5
			for tree, tr in trees do
				if not tree.Parent then
					trees[tree] = nil
					continue
				end
				for part in tr.rest do
					if part.Parent ~= tree then
						tr.rest[part] = nil -- streamed out
					end
				end
				tr.near = (tr.pivot - cam).Magnitude < TREE_NEAR
				if tr.near then
					for _, c in tree:GetChildren() do
						if c:IsA("MeshPart") and not tr.rest[c] then
							-- newly streamed in: it arrives at rest; from now on drawn leaning with the rest
							tr.rest[c] = c.CFrame
						end
					end
				elseif tr.moving then
					-- out of range: set it back at rest once, then leave it alone
					local ps, cfs = {}, {}
					for part, rest in tr.rest do
						table.insert(ps, part)
						table.insert(cfs, rest)
					end
					workspace:BulkMoveTo(ps, cfs, Enum.BulkMoveMode.FireCFrameChanged)
					tr.moving, tr.T = false, CFrame.identity
				end
			end
			local reach = distanceScale()
			-- (markers that stream out or are removed leave through DescendantRemoving below, so this loop only does
			-- arithmetic: reading .Parent on 12,000 parts here cost ~7 ms twice a second and showed as a hitch)
			for m, rec in markers do
				local d = (rec.pos - cam).Magnitude
				local near = rec.reach * reach
				if d < near and not rec.model and not rec.queued then
					rec.queued = true
					table.insert(queue, m)
				elseif d > near + (FAR - NEAR) and rec.model then
					clear(rec)
				end
			end
			if #queue > 1 then
				local dist = {}
				for _, q in queue do
					local r = markers[q]
					dist[q] = if r then (r.pos - cam).Magnitude else math.huge
				end
				table.sort(queue, function(a, b)
					return dist[a] < dist[b]
				end)
			end
		end
		-- build nearest first, several per frame: models whose meshes are already baked are only clones and
		-- finish at once, so keep going until this frame's small time budget is used (or a build has to wait
		-- on a new bake). One per frame made an island of ~1,500 pieces take close to a minute to fill in.
		local t0 = os.clock()
		local reach = distanceScale()
		while not busy and #queue > 0 and os.clock() - t0 < BUILD_BUDGET do
			local m = table.remove(queue, 1)
			local rec = markers[m]
			if rec then
				rec.queued = false
				if not rec.model and m.Parent and (rec.pos - cam).Magnitude < rec.reach * reach then
					busy = true
					task.spawn(function()
						-- a recipe error must not wedge the queue: report it and move on
						local ok, err = pcall(build, m, rec)
						if not ok then
							warn("ForgeDress: " .. m:GetFullName() .. ": " .. tostring(err))
						end
						busy = false
					end)
				end
			end
		end
	end)
end

return Dress
