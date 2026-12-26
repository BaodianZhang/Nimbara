--!nonstrict
-- IslandCheck: FitCheck over a whole island (task 019 phase 5). Studio dev tool, installed as
-- ServerStorage.NimbaraDev.IslandCheck. Edit mode; read-only (FitCheck.mark is up to you).
--
--   local IC = require(ServerStorage.NimbaraDev.IslandCheck)
--   IC.start(workspace.MoonveilNew, { extra = { workspace._GatePreview } })   -- runs as a background job
--   print(IC.status())                                                       -- progress, then the summary
--   IC.last                                                                  -- the records when done
--
-- Three passes, each over the parts a player can see:
--   1. Hitbox fit (FitCheck.fit) on every collidable part and every part with a FitShell: walkable tops must
--      match the art (p90 within FitCheck's tolerance), sides must not leak.
--   2. Floating: every visible part's base must rest on something (Terrain or another part), following support
--      chains (a rail on its posts, a canopy on its branches). Groups that hover by design are skipped
--      (opts.noFloat: Wonders' spirit lanterns and motes, the waterfall's beams, the lotus pads on the water,
--      Ambience; any part or model with the attribute Floats, such as a boat on the water).
--   3. Overlaps between different objects: parts of one object may touch and interlock (that is how they are
--      built); two objects must not cut into each other by more than FitCheck's overlap depth. An "object" is the
--      island's grandchild (one tree, one lantern, one stepping stone), or the group itself when its parts sit
--      directly in it (the shrine, the arrival circle). Plants may grow against plants, trees and rocks; a pocket's
--      bushes, flower clumps, reeds, lilies and vignettes count as plants.
-- Long runs yield every 0.1 s; progress is in IC.state and _G.IslandCheck (phase, done, total), so another
-- execute_luau call (which gets a fresh copy of this module) can poll it with IC.status().
local ServerStorage = game:GetService("ServerStorage")

local IC = {}
IC.state = nil
IC.last = nil

local NO_FLOAT = { Wonders = true, Waterfall = true, Lotus = true, Ambience = true }
local SOFT = { Plants = true } -- may overlap plants, trees and rocks
-- soft things a pocket plants (Pockets.luau): they count as Plants
local SOFT_OBJECTS = { Bush = true, Flowers = true, Wildflowers = true, Reeds = true, Lilies = true, Vignette = true, Carpet = true, TeaRow = true, Crown = true }

local function FC()
	return require(ServerStorage.NimbaraDev.FitCheck)
end

-- the group (island child) and the object (the group's child on the way down, or the group itself for a part
-- sitting right in it) a part belongs to
local function owner(island: Instance, p: Instance): (Instance, Instance)
	if p.Parent == island then
		return p, p
	end
	local child = p
	while child.Parent and child.Parent.Parent and child.Parent.Parent ~= island do
		child = child.Parent
	end
	local group = child.Parent :: Instance
	if child == p then
		return group, group
	end
	if group.Name == "Pockets" and p.Parent ~= child then
		-- a pocket is many objects: each model in it (a torii, a bush) is one, its loose parts are the pocket's own
		local obj = p
		while obj.Parent ~= child do
			obj = obj.Parent
		end
		return group, obj
	end
	return group, child
end

function IC.start(island: Instance, opts: any?)
	opts = opts or {}
	local fc = FC()
	local st = { phase = "collect", done = 0, total = 0, started = os.clock() }
	IC.state = st
	_G.IslandCheck = st
	task.spawn(function()
		local ok, err = pcall(function()
			local parts, groupOf, objOf = {}, {}, {}
			local roots = { island }
			for _, x in opts.extra or {} do
				table.insert(roots, x)
			end
			for _, root in roots do
				for _, d in root:GetDescendants() do
					if d:IsA("BasePart") and d.Transparency < 0.99 then
						table.insert(parts, d)
						if root == island then
							local g, o = owner(island, d)
							groupOf[d] = if g.Name == "Pockets" and SOFT_OBJECTS[o.Name] then "Plants" else g.Name
							objOf[d] = o
						else
							-- an extra root (a preview model): each of its children is one object
							local walk = d
							while walk.Parent ~= root do
								walk = walk.Parent
							end
							groupOf[d] = root.Name
							objOf[d] = walk
						end
					end
				end
			end
			local t0 = os.clock()
			local function breathe()
				if os.clock() - t0 > 0.1 then
					task.wait()
					t0 = os.clock()
				end
			end
			local fitOpts = { ground = { workspace.Terrain } }
			local records = {}
			-- 1. hitbox fit
			st.phase, st.done, st.total = "fit", 0, 0
			local solid = {}
			for _, p in parts do
				if p.CanCollide or p:FindFirstChild("FitShell") then
					table.insert(solid, p)
				end
			end
			st.total = #solid
			for _, p in solid do
				local r = fc.fit(p, fitOpts)
				r.group = groupOf[p]
				records[p] = r
				st.done += 1
				breathe()
			end
			-- 2. floating
			st.phase, st.done, st.total = "float", 0, #parts
			local floating = {}
			local trisOf = {}
			for _, p in parts do
				st.done += 1
				-- Floats: meant to hang in the air. OnMesh: rests on a Blender model, which is render-only and so
				-- invisible to this check (the arrival's glow inlaid on the dais and standing stones)
				local rides = p:GetAttribute("Floats") or p:GetAttribute("OnMesh") or (p.Parent and p.Parent:GetAttribute("Floats"))
				if not NO_FLOAT[groupOf[p]] and not rides then
					trisOf[p] = trisOf[p] or fc.tris(p)
					local fl, gap = fc.floating(p, trisOf[p], fitOpts)
					if fl then
						floating[p] = gap
					end
				end
				breathe()
			end
			local near = fc.boxIndex(parts, 0.15)
			local changed = true
			while changed do -- support chains
				changed = false
				for p in floating do
					for _, other in near(p) do
						if not floating[other] and not NO_FLOAT[groupOf[other]] then
							floating[p] = nil
							changed = true
							break
						end
					end
				end
				breathe()
			end
			-- 3. overlaps between objects
			st.phase, st.done, st.total = "overlap", 0, #parts
			local seen = {}
			local clashes = {}
			for _, p in parts do
				st.done += 1
				for _, other in near(p) do
					if objOf[other] ~= objOf[p] then
						local a, b = groupOf[p], groupOf[other]
						local soft = (SOFT[a] and (SOFT[b] or b == "Trees" or b == "Rocks")) or (SOFT[b] and (a == "Trees" or a == "Rocks"))
						local key = if p:GetDebugId() < other:GetDebugId() then p:GetDebugId() .. other:GetDebugId() else other:GetDebugId() .. p:GetDebugId()
						if not soft and not seen[key] then
							seen[key] = true
							trisOf[p] = trisOf[p] or fc.tris(p)
							trisOf[other] = trisOf[other] or fc.tris(other)
							if trisOf[p] and trisOf[other] then
								local depth = fc.overlapDepth(p, trisOf[p], other, trisOf[other])
								if depth > (opts.overlapDepth or 0.5) then
									table.insert(clashes, { a = p, b = other, depth = depth })
								end
							end
						end
					end
				end
				breathe()
			end
			-- summary
			local fitBad, fitLines, unreadable = 0, {}, 0
			for p, r in records do
				if not r.ok then
					unreadable += 1
				elseif #r.issues > 0 then
					fitBad += 1
					if #fitLines < 12 then
						table.insert(fitLines, ("  fit %s/%s: %s"):format(r.group, p.Name, table.concat(r.issues, "; ")))
					end
				end
			end
			local floatLines, nFloat = {}, 0
			for p, gap in floating do
				nFloat += 1
				if #floatLines < 12 then
					table.insert(floatLines, ("  floating %s/%s by %.2f at %s"):format(groupOf[p], p.Name, gap, tostring(p.Position)))
				end
			end
			table.sort(clashes, function(x, y)
				return x.depth > y.depth
			end)
			local clashLines = {}
			for i = 1, math.min(12, #clashes) do
				local c = clashes[i]
				table.insert(clashLines, ("  overlap %s/%s x %s/%s by %.1f at %s"):format(groupOf[c.a], c.a.Name, groupOf[c.b], c.b.Name, c.depth, tostring(c.a.Position)))
			end
			local groups = {}
			for _, g in groupOf do
				groups[g] = (groups[g] or 0) + 1
			end
			local gl = {}
			for g, n in groups do
				table.insert(gl, g .. " " .. n)
			end
			table.sort(gl)
			IC.last = { records = records, floating = floating, clashes = clashes, parts = #parts }
			st.last = IC.last
			st.summary = ("IslandCheck %s: %d visible parts (%s)\n  fit: %d solid parts, %d pass, %d with issues, %d unreadable\n  floating: %d\n  overlaps between objects: %d\n%s\n%s\n%s"):format(
				island.Name,
				#parts,
				table.concat(gl, ", "),
				#solid,
				#solid - fitBad - unreadable,
				fitBad,
				unreadable,
				nFloat,
				#clashes,
				table.concat(fitLines, "\n"),
				table.concat(floatLines, "\n"),
				table.concat(clashLines, "\n")
			)
			st.phase = "done"
		end)
		if not ok then
			st.phase = "error"
			st.summary = tostring(err)
		end
	end)
	return st
end

function IC.status(): string
	local st = IC.state or _G.IslandCheck
	if not st then
		return "not started"
	end
	if st.phase == "done" or st.phase == "error" then
		return st.summary .. ("\n(%.0f s)"):format(os.clock() - st.started)
	end
	return ("%s %d/%d (%.0f s)"):format(st.phase, st.done, st.total, os.clock() - st.started)
end

return IC
