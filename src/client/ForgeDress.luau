-- ForgeDress (client): dresses invisible marker parts with MeshForge meshes near the camera (task 021).
-- A marker carries Forge = "crystal" | "lotusAltar" plus the recipe's attributes (Palette, Seed, Size,
-- BaseOffset / BaseY). The server and Edit only hold the markers (with collision and lights); the meshes
-- are made here because EditableMesh content is neither saved with the place nor replicated.
-- Meshes are built one per frame inside NEAR studs of the camera and dropped beyond FAR, so a room full
-- of crystals never builds in one hitch and far islands cost nothing.
--
--   local Dress = require(script.Parent.ForgeDress)
--   Dress.start()
--   Dress.parts(marker) -> { [group] = MeshPart } once built (nil before)

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Recipes = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("MeshRecipes"))

local Dress = {}

local NEAR, FAR = 180, 240
local camera = workspace.CurrentCamera
local folder: Folder
local markers: { [BasePart]: any } = {}
local queue: { BasePart } = {}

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
	end
	return nil
end

local function build(m: BasePart, rec)
	local recipe, cf = recipeFor(m)
	if not recipe then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Dress_" .. m.Name
	local parts = {}
	for _, spec in recipe.parts do
		local ok, part, live = pcall(function()
			return recipe.builder:build(spec[1], spec[2])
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
end

local function clear(rec)
	if rec.model then
		rec.model:Destroy()
	end
	rec.model, rec.parts = nil, nil
end

local function watch(d: Instance)
	if d:IsA("BasePart") and d:GetAttribute("Forge") and not markers[d] then
		markers[d] = { queued = false }
	end
end

function Dress.parts(m: BasePart)
	local rec = markers[m]
	return rec and rec.parts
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
	local busy = false
	local scanAt = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local cam = camera.CFrame.Position
		-- distance scan twice a second; building is one marker per frame, nearest first
		if now >= scanAt then
			scanAt = now + 0.5
			for m, rec in markers do
				if not m.Parent then
					rec.gone = true
					clear(rec)
					markers[m] = nil
					continue
				end
				local d = (m.Position - cam).Magnitude
				if d < NEAR and not rec.model and not rec.queued then
					rec.queued = true
					table.insert(queue, m)
				elseif d > FAR and rec.model then
					clear(rec)
				end
			end
			table.sort(queue, function(a, b)
				return (a.Position - cam).Magnitude < (b.Position - cam).Magnitude
			end)
		end
		if not busy and #queue > 0 then
			local m = table.remove(queue, 1)
			local rec = markers[m]
			if rec then
				rec.queued = false
				if not rec.model and (m.Position - cam).Magnitude < NEAR then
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
