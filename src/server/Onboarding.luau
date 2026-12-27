-- Onboarding: the first-join prologue, tutorial and title book (client side: Onboarding.client.luau).
--
-- A player's first ever visit (data.prologue false) plays the prologue cutscene, then a short tutorial on
-- the Lantern Islet, a small floating isle in the sky beyond the island ring: walk, dash, strike the
-- practice dummy, open the Menu, walk through the torii. Then the title book opens and they choose
-- where to begin: their own island (recommended for new players: the Sky Gate there leads to every
-- adventure) or the Sky Plaza. Every later fresh join to the plaza (not a teleport from another
-- Nimbara server) opens the title book only.
--
-- The player's "Onboard" attribute drives the client: "prologue", "title" or nil.
-- The islet and its dummy exist only on servers that show the flow (the plaza, and Studio playtests).
-- Studio: playtests skip all of this unless workspace attribute OnboardTest is "prologue" or "title".
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Onboarding = {}

-- the islet's grass top, at the islands' own height (the combat code finds the ground from there)
Onboarding.Center = Vector3.new(0, 200, -760)
local C = Onboarding.Center
Onboarding.Arrive = C + Vector3.new(0, 0, 27) -- the south end, facing north along the path
Onboarding.Circle = C + Vector3.new(0, 0, 13) -- step 1: walk to the glowing circle
Onboarding.Dummy = C + Vector3.new(0, 0, -6) -- step 3: the practice dummy
Onboarding.Gate = C + Vector3.new(0, 0, -27) -- step 5: the torii at the north end
local RADIUS = 40

local deps -- { Combat, Gameplay, World, DataService, plazaSpawn }
local folder
local dummy

local function studioTest(): string?
	if not RunService:IsStudio() then
		return nil
	end
	local t = workspace:GetAttribute("OnboardTest")
	if t == "prologue" or t == "title" then
		return t
	end
	return nil
end

local function showsFlow(): boolean
	if RunService:IsStudio() then
		return studioTest() ~= nil
	end
	return deps.World.mode == "hub"
end

-- ---------------------------------------------------------------------------------------- the islet
-- Terrain: a flat grass top with a soft rounded rim, over a jagged rock body that tapers to a point.
local function buildTerrain()
	local T = workspace.Terrain
	local rng = Random.new(4127)
	-- the rock body first, so the grass top paints over its upper part: layers of jittered balls whose
	-- tops stay under the grass, shrinking downward to a point
	local top = C.Y - 7
	local r = RADIUS - 3
	while r > 4 do
		for _ = 1, 5 do
			local a = rng:NextNumber(0, math.pi * 2)
			local off = Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(0, r * 0.35)
			local br = r * rng:NextNumber(0.55, 0.8)
			T:FillBall(Vector3.new(C.X, top - br * 0.85, C.Z) + off, br, if rng:NextNumber() < 0.6 then Enum.Material.Rock else Enum.Material.Slate)
		end
		top -= r * 0.45
		r *= 0.78
	end
	-- the earth layer under the grass, then the grass top (the 8 studs under Center)
	T:FillCylinder(CFrame.new(C - Vector3.new(0, 7, 0)), 6, RADIUS - 1, Enum.Material.Ground)
	T:FillCylinder(CFrame.new(C - Vector3.new(0, 4, 0)), 8, RADIUS, Enum.Material.Grass)
	-- a rounded rim: balls around the edge, half below the top
	for k = 0, 35 do
		local a = k / 36 * math.pi * 2
		local p = C + Vector3.new(math.cos(a) * (RADIUS - 1), -4.5, math.sin(a) * (RADIUS - 1))
		T:FillBall(p, 4.5, Enum.Material.Grass)
	end
	-- a cobbled path from the arrival to the torii, its edges a little uneven
	for z = 30, -30, -2 do
		local x = math.sin(z * 0.7) * 0.4
		T:FillCylinder(CFrame.new(C + Vector3.new(x, -4, z)), 8, 2.6 + rng:NextNumber(-0.3, 0.3), Enum.Material.Cobblestone)
	end
end

local function spawnDummyLoop()
	local zone = { center = Onboarding.Dummy, radius = RADIUS + 6 }
	deps.Combat.Zones.Tutorial = zone -- inside it the blade may be drawn, even on the peaceful plaza server
	deps.Combat.showEnemies()
	local ref = Instance.new("ObjectValue")
	ref.Name = "TutorialDummy"
	ref.Parent = folder
	task.spawn(function()
		while folder.Parent do
			if not (dummy and deps.Combat.isAlive(dummy)) then
				dummy = deps.Combat.spawnEnemy("Dummy", Onboarding.Dummy, Onboarding.Dummy, { zone = zone })
				if dummy and dummy.model then
					dummy.model:SetAttribute("TutorialDummy", true)
					ref.Value = dummy.model
				end
			end
			task.wait(2)
		end
	end)
end

local function buildIslet()
	if folder then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "LanternIslet"
	folder:SetAttribute("Center", C)
	folder:SetAttribute("Arrive", Onboarding.Arrive)
	folder:SetAttribute("Circle", Onboarding.Circle)
	folder:SetAttribute("Gate", Onboarding.Gate)
	folder.Parent = workspace
	buildTerrain()
	-- the dressing (trees, lanterns, torii, flowers) is composed once in Studio and kept in ServerStorage
	-- (posed for a surface at Center.Y; moved to where the terrain's surface actually came out)
	local decor = ServerStorage:FindFirstChild("LanternIsletDecor")
	if decor then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { workspace.Terrain }
		local hit = workspace:Raycast(C + Vector3.new(12, 30, 12), Vector3.new(0, -60, 0), rp)
		local dy = hit and hit.Position.Y - C.Y or 0
		local copy = decor:Clone()
		copy:PivotTo(copy:GetPivot() + Vector3.new(0, dy, 0))
		copy.Parent = folder
	end
	spawnDummyLoop()
end

-- ---------------------------------------------------------------------------------------- players
local function arriveCFrame(): CFrame
	return CFrame.lookAt(Onboarding.Arrive + Vector3.new(0, 4, 0), Onboarding.Arrive + Vector3.new(0, 4, -10))
end

function Onboarding.onLoaded(player: Player, data)
	if not showsFlow() then
		return
	end
	local test = studioTest()
	local state
	if test then
		state = test
	elseif data.prologue ~= true then
		state = "prologue"
	elseif player:GetJoinData().SourcePlaceId == nil then
		state = "title" -- a fresh join, not a teleport from another Nimbara server
	end
	if state == "prologue" then
		buildIslet()
		-- a fall off the islet during the tutorial brings them back to its start, not the plaza
		player.CharacterAdded:Connect(function()
			task.wait(1) -- after the server's own spawn placement
			if player:GetAttribute("Tutorial") then
				deps.Gameplay.teleport(player, arriveCFrame())
			end
		end)
	end
	player:SetAttribute("Onboard", state)
end

local actions = {}

-- the cutscene ended (or was skipped): onto the islet for the tutorial
function actions.tutorial(player: Player)
	if player:GetAttribute("Onboard") ~= "prologue" then
		return false
	end
	buildIslet()
	player:SetAttribute("Tutorial", true)
	deps.Gameplay.teleport(player, arriveCFrame())
	return true
end

-- through the torii (or "skip tutorial"): the prologue is done for good; the title book opens
function actions.finish(player: Player)
	if player:GetAttribute("Onboard") ~= "prologue" then
		return false
	end
	local data = deps.DataService.get(player)
	if data then
		data.prologue = true
	end
	player:SetAttribute("Tutorial", nil)
	player:SetAttribute("Onboard", "title")
	return true
end

-- the title book's choice: "home" (their own island) or "plaza"
function actions.choose(player: Player, dest)
	if player:GetAttribute("Onboard") ~= "title" then
		return false
	end
	if dest ~= "home" and dest ~= "plaza" then
		return false
	end
	player:SetAttribute("Onboard", nil)
	if dest == "home" then
		local ok, err = deps.World.goHome(player)
		if ok == true then
			return true
		elseif ok == false and not RunService:IsStudio() then
			deps.Gameplay.teleport(player, deps.plazaSpawn()) -- the flight failed: don't leave them on the islet
			return false, err
		end
		-- this server holds their island (Studio playtests): walk them there
		local island = deps.IslandService.get(player)
		if island then
			deps.Gameplay.teleport(player, deps.IslandService.spawnCFrame(island))
			return true
		end
	end
	deps.Gameplay.teleport(player, deps.plazaSpawn())
	return true
end

function Onboarding.request(player: Player, action, arg)
	local f = type(action) == "string" and actions[action]
	if not f then
		return false
	end
	return f(player, arg)
end

function Onboarding.init(d)
	deps = d
end

return Onboarding
