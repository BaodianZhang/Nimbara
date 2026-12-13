-- Sky Arena: co-op wave survival on its own islet next to the Sky Plaza. Anyone in the arena can
-- touch the Wave Stone to begin a trial; monsters rise from rifts in waves that grow tougher. Clearing
-- a wave pays everyone standing in the ring, milestone waves add Sky Shards once per day, and each
-- player's best wave is kept. The trial ends when nobody is left standing inside.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)
local Combat = require(script.Parent.Combat)

local Arena = {}
local A = Config.Arena
local CENTER = Vector3.new(0, Config.IslandTopY, 190)
local zone = { center = CENTER, radius = A.Radius }
Combat.Zones.Arena = zone

local Remotes
local folder: Folder
local rng = Random.new()
local part, blob, limb, shade = Models.part, Models.blob, Models.limb, Models.shade
local DARK = Color3.fromRGB(92, 90, 96)
local RUNE = Color3.fromRGB(255, 150, 90)

local run = nil -- { wave, phase = "countdown"|"fight"|"break", until, enemies = {}, peak = {[Player]=wave} }
local stone: BasePart

local function ground(x: number, z: number): Vector3
	return IslandService.groundAt(CENTER + Vector3.new(x, 0, z))
end

local function inside(player: Player): boolean
	local root = Combat.aliveRoot(player)
	return root ~= nil and Combat.inZone(root.Position, zone)
end

local function fighters(): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		if inside(p) then
			table.insert(list, p)
		end
	end
	return list
end

local function broadcast(kind: string, ...)
	Remotes.Arena:FireAllClients(kind, ...)
end

local function pushState()
	if not run then
		broadcast("state", nil)
		return
	end
	local left = 0
	for _, e in run.enemies do
		if Combat.isAlive(e) then
			left += 1
		end
	end
	broadcast("state", { wave = run.wave, phase = run.phase, left = left, total = #run.enemies, at = run.untilTime and (run.untilTime - os.clock()) or 0 })
end

---------------------------------------------------------------------------------------------------
-- The islet
local function brazier(m: Model, at: Vector3)
	limb(m, at, at + Vector3.new(0, 3.2, 0), 0.45, { Material = Enum.Material.Slate, Color = DARK })
	blob(m, CFrame.new(at + Vector3.new(0, 3.5, 0)), Vector3.new(2.6, 1.1, 2.6), { Material = Enum.Material.Slate, Color = DARK })
	local coal = blob(m, CFrame.new(at + Vector3.new(0, 3.9, 0)), Vector3.new(1.8, 0.5, 1.8), { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 120, 50), CanCollide = false })
	local fire = Instance.new("Fire")
	fire.Size = 4
	fire.Heat = 7
	fire.Color = Color3.fromRGB(255, 150, 60)
	fire.SecondaryColor = Color3.fromRGB(255, 70, 30)
	fire.Parent = coal
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 150, 80)
	l.Range = 16
	l.Brightness = 1
	l.Shadows = true
	l:SetAttribute("Day", 0.8)
	l:SetAttribute("Night", 2.4)
	CollectionService:AddTag(l, "NightLight")
	l.Parent = coal
end

local function buildWaveStone(m: Model, base: Vector3)
	-- stepped dais
	for i, r in { 5.5, 4.2 } do
		part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.7, r * 2, r * 2), CFrame = CFrame.new(base + Vector3.new(0, i * 0.7 - 0.35, 0)) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Slate, Color = shade(DARK, rng, 0.04) })
	end
	-- a leaning, tapered monolith with a glowing rune band
	local top = base + Vector3.new(0.3, 9, 0.2)
	local segs = 4
	for k = 0, segs - 1 do
		local a = base:Lerp(top, k / segs) + Vector3.new(0, 1.4, 0)
		local b = base:Lerp(top, (k + 1) / segs) + Vector3.new(0, 1.4, 0)
		limb(m, a, b, 1.5 * (1 - k / segs * 0.45), { Material = Enum.Material.Basalt, Color = shade(Color3.fromRGB(70, 66, 74), rng, 0.04) })
	end
	blob(m, CFrame.new(top + Vector3.new(0, 1.4, 0)), Vector3.new(1.9, 2.4, 1.9), { Material = Enum.Material.Basalt, Color = Color3.fromRGB(70, 66, 74) })
	for k = 0, 2 do
		local y = 3.2 + k * 2.2
		local ring = part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 3.1 - k * 0.35, 3.1 - k * 0.35), CFrame = CFrame.new(base:Lerp(top, (y - 1.4) / 9) + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Neon, Color = RUNE, CanCollide = false })
		ring.Name = "Rune"
	end
	stone = part(m, { Name = "Core", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, CFrame = CFrame.new(top + Vector3.new(0, 3.4, 0)), Material = Enum.Material.Neon, Color = RUNE, CanCollide = false })
	stone:SetAttribute("Hover", 1)
	local l = Instance.new("PointLight")
	l.Color = RUNE
	l.Range = 20
	l.Brightness = 1.6
	l.Parent = stone
	local p = IslandService.prompt(stone, "Begin Trial", "Wave Stone", 0.4, "ArenaStart")
	p.MaxActivationDistance = 14
	p.RequiresLineOfSight = false
end

local function build()
	folder = Instance.new("Folder")
	folder.Name = "Arena"
	local T = workspace.Terrain
	T:FillBlock(CFrame.new(CENTER + Vector3.new(0, -60, 0)), Vector3.new(120, 200, 120), Enum.Material.Air)
	IslandService.sculpt(CENTER, A.Radius + 10, 6161)
	-- fighting floor: worn flagstones in a ring, a sand-like inner circle. The fill must reach a little
	-- above the lawn surface, or the voxels keep their grass.
	local floor = CFrame.new(CENTER + Vector3.new(0, Config.GroundOffset - 0.8, 0))
	T:FillCylinder(floor, 2.4, A.Radius - 1, Enum.Material.Slate)
	T:FillCylinder(floor, 2.4, A.Radius - 7, Enum.Material.Sandstone)
	T:FillCylinder(floor, 2.4, 7, Enum.Material.Cobblestone)
	local m = Instance.new("Model")
	m.Name = "Decor"
	local prng = Random.new(5150)
	-- columns around the rim, leaving the north side open toward the plaza and the portal
	for k = 0, 13 do
		local a = k / 14 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		if dir.Z > -0.8 then
			local p = ground(dir.X * (A.Radius + 2), dir.Z * (A.Radius + 2))
			Models.ruinPillar(m, p, prng, if k % 2 == 0 then prng:NextNumber(9, 12) else prng:NextNumber(4, 6.5))
		end
	end
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2 + math.pi / 6
		brazier(m, ground(math.cos(a) * (A.Radius - 3), math.sin(a) * (A.Radius - 3)))
	end
	-- banners on tall poles flanking the entrance
	for _, s in { -1, 1 } do
		local base = ground(s * 7, -(A.Radius + 1))
		limb(m, base, base + Vector3.new(0, 11, 0), 0.25, { Material = Enum.Material.Wood, Color = Color3.fromRGB(84, 60, 44) })
		limb(m, base + Vector3.new(-1.6, 10.6, 0), base + Vector3.new(1.6, 10.6, 0), 0.12, { Material = Enum.Material.Wood, Color = Color3.fromRGB(84, 60, 44) })
		-- crimson cloth in three hanging panels (each sways a little more than the one above),
		-- a gold hem along the top and a glowing sun emblem
		local red = Color3.fromRGB(150, 38, 40)
		local gold = Color3.fromRGB(236, 190, 90)
		part(m, { Size = Vector3.new(3.1, 0.35, 0.16), CFrame = CFrame.new(base + Vector3.new(0, 10.3, 0.4)), Material = Enum.Material.Fabric, Color = gold, CanCollide = false })
		for i = 0, 2 do
			local cloth = part(m, { Size = Vector3.new(2.9 - i * 0.1, 2.1, 0.12), CFrame = CFrame.new(base + Vector3.new(0, 9.1 - i * 2.1, 0.4)), Material = Enum.Material.Fabric, Color = shade(red, rng, 0.03), CanCollide = false })
			cloth:SetAttribute("Sway", i + 1)
			if i == 1 then
				for _, z in { -0.08, 0.08 } do
					local sun = part(m, { Size = Vector3.new(0.9, 0.9, 0.05), CFrame = CFrame.new(base + Vector3.new(0, 9.1 - 2.1, 0.4 + z)) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Neon, Color = gold, CanCollide = false })
					sun:SetAttribute("Sway", 2)
				end
			end
		end
		-- swallow-tail end
		for _, x in { -0.72, 0.72 } do
			local tail = part(m, { Size = Vector3.new(1.0, 1.0, 0.12), CFrame = CFrame.new(base + Vector3.new(x, 2.9, 0.4)) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Fabric, Color = red, CanCollide = false })
			tail:SetAttribute("Sway", 3)
		end
	end
	buildWaveStone(m, ground(0, 0))
	m.Parent = folder
	-- portal home on the north rim
	local rp = ground(0, -(A.Radius + 5))
	local portal = Models.portal(folder, CFrame.lookAt(rp, Vector3.new(CENTER.X, rp.Y, CENTER.Z)), Color3.fromRGB(255, 170, 110), "Sky Plaza")
	local pp = IslandService.prompt(portal.PrimaryPart, "Travel", "Back to the Sky Plaza", 0, "Portal")
	pp:SetAttribute("Dest", "Plaza")
	pp:SetAttribute("From", "Arena")
	pp.MaxActivationDistance = 12
	Combat.destinations.Arena = {
		cf = CFrame.lookAt(rp + Vector3.new(0, 4, 8), Vector3.new(CENTER.X, rp.Y + 4, CENTER.Z)),
		text = "The Sky Arena. Touch the Wave Stone to begin a trial - every cleared wave pays everyone in the ring.",
	}
	folder.Parent = workspace
	-- the plaza's gate to the arena
	local plaza = workspace:FindFirstChild("Plaza")
	if plaza then
		local pz = IslandService.groundAt(Vector3.new(20, Config.IslandTopY, 34))
		local gate = Models.portal(plaza, CFrame.lookAt(pz, Vector3.new(0, pz.Y, 0)), Color3.fromRGB(255, 170, 110), "Sky Arena")
		gate.Name = "ArenaPortal"
		local gp = IslandService.prompt(gate.PrimaryPart, "Travel", "Sky Arena (waves)", 0, "Portal")
		gp:SetAttribute("Dest", "Arena")
		gp.MaxActivationDistance = 12
		local out = (Vector3.new(0, pz.Y, 0) - pz).Unit
		Combat.destinations.Arena.gate = CFrame.lookAt(pz + out * 8 + Vector3.new(0, 4, 0), Vector3.new(0, pz.Y + 4, 0))
	end
end

---------------------------------------------------------------------------------------------------
-- Trials
local function payWave(wave: number)
	local day = Config.dayIndex()
	for _, p in fighters() do
		local data = DataService.get(p)
		if data then
			local coins = A.CoinsPerWave * wave
			Progress.addCoins(p, coins)
			Progress.addXP(p, "Combat", A.XPPerWave * wave)
			local text = string.format("Wave %d cleared!  +%d coins", wave, coins)
			local ar = data.arena
			if ar.day ~= day then
				ar.day = day
				ar.claimed = {}
			end
			local shards = A.Milestones[wave]
			if shards and not ar.claimed["w" .. wave] then
				ar.claimed["w" .. wave] = true
				Progress.addShards(p, shards)
				text ..= string.format("  +%d Sky Shard%s (milestone)", shards, if shards == 1 then "" else "s")
			end
			if wave > ar.best then
				ar.best = wave
				text ..= "  New best!"
			end
			run.peak[p] = wave
			Progress.notify(p, text, "reward")
			Progress.push(p)
		end
	end
end

local function spawnWave()
	local list = Config.arenaWave(run.wave)
	local hpMult = 1 + A.HpPerWave * (run.wave - 1)
	local dmgMult = 1 + A.DmgPerWave * (run.wave - 1)
	run.enemies = {}
	local spin = rng:NextNumber(0, math.pi * 2)
	for i, s in list do
		local a = spin + i / #list * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local d = rng:NextNumber(14, A.Radius - 6)
		local pos = ground(math.cos(a) * d, math.sin(a) * d)
		broadcast("rift", pos, if s.champion then 2 elseif s.kind == "Stormhorn" then 1.4 else 0.8)
		task.delay(1.2 + i * 0.08, function()
			if not run then
				return
			end
			local e = Combat.spawnEnemy(s.kind, pos, pos, {
				zone = zone,
				hp = hpMult * (if s.champion then 1.3 else 1),
				damage = dmgMult * (if s.champion then 1.25 else 1),
				scale = if s.champion then 1.75 else nil,
				aggro = 70, -- arena monsters always find someone
			})
			if s.champion then
				e.model:SetAttribute("Champion", true)
			end
			table.insert(run.enemies, e)
			pushState()
		end)
	end
	run.expected = #list
end

local function endRun(reason: string)
	if not run then
		return
	end
	local wave = run.wave
	local cleared = if run.phase == "fight" then wave - 1 else wave
	for p, best in run.peak do
		if p.Parent then
			Progress.notify(p, string.format("Trial over - you held out through wave %d. Best: wave %d.", best, DataService.get(p) and DataService.get(p).arena.best or best), "info")
		end
	end
	broadcast("over", cleared, reason)
	Combat.clearZone(zone)
	run = nil
	stone.Color = RUNE
	pushState()
end

local function loop()
	while true do
		task.wait(0.5)
		if run then
			local now = os.clock()
			if #fighters() == 0 then
				endRun("fallen")
			elseif run.phase ~= "fight" then
				if now >= run.untilTime then
					run.wave += 1
					run.phase = "fight"
					run.untilTime = nil
					broadcast("wave", run.wave, run.wave % 5 == 0)
					spawnWave()
					pushState()
				end
			else
				local alive = 0
				for _, e in run.enemies do
					if Combat.isAlive(e) then
						alive += 1
					end
				end
				if #run.enemies >= run.expected and alive == 0 then
					payWave(run.wave)
					broadcast("cleared", run.wave)
					if run.wave >= A.MaxWaves then
						endRun("victory")
					else
						run.phase = "break"
						run.untilTime = now + A.Break
					end
				end
				if run then
					pushState()
				end
			end
		end
	end
end

function Arena.start(player: Player)
	if not inside(player) then
		return false, "Stand in the arena to begin a trial"
	end
	if run then
		return false, "A trial is already under way - jump in and help!"
	end
	run = { wave = 0, phase = "countdown", untilTime = os.clock() + A.Countdown, enemies = {}, expected = 0, peak = {} }
	stone.Color = Color3.fromRGB(255, 80, 60)
	broadcast("start", player.DisplayName, A.Countdown)
	pushState()
	return true
end

function Arena.init(remotes)
	Remotes = remotes
	build()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt:GetAttribute("Kind") == "ArenaStart" then
			local ok, err = Arena.start(player)
			if not ok then
				Progress.notify(player, err, "error")
			end
		end
	end)
	Players.PlayerAdded:Connect(function(p)
		task.delay(3, function()
			if run and p.Parent then
				pushState()
			end
		end)
	end)
	task.spawn(loop)
end

Arena.Center = CENTER
return Arena
