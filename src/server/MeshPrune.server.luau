--!strict
-- Faster joins: every player downloads all of ReplicatedStorage before the game starts, and the Blender mesh data
-- (ReplicatedStorage.Nimbara.Meshes) is about 47 MB of text. One place file serves three Roblox places, so each
-- server drops, at start-up and before anyone joins, the mesh modules its place never draws. Nothing is deleted
-- from the place file itself: only this running server's copy. Studio (the "combined" world) keeps everything.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshPrune = {}
-- (a Script; MeshPrune.plan is also handy from the command bar via a copy of this file)

-- Moonveil only: its creatures, the drake, and the Moonwell Sanctum (sets, puzzle pieces, sanctum creatures)
local MOONVEIL_ONLY = {
	"Wolf", "Mantis", "Warden", "Bat", "Tidepin", "Fox", "Garden", "Drake",
	"Hollowmask", "KoiWraith", "LotusKnight", "Shardveil", "Nocturne", "Duskmoth",
	"Set", "Sanctum", "Mirror", "Cistern", "BloomBell",
}
-- island scenery (Moonveil and the home islands); the Thornwild builds its own forest and never uses these
local SCENERY = { "Tree", "Bush", "Prop" }

local function starts(name: string, list: { string }): boolean
	for _, p in list do
		if string.sub(name, 1, #p) == p then
			-- "Set" must not catch other words: a set piece is Set + capital letter
			if p ~= "Set" or string.match(string.sub(name, 4, 4), "%u") then
				return true
			end
		end
	end
	return false
end

-- which modules this server would drop (World.hosts decides what the place shows)
function MeshPrune.plan(hostsMoonveil: boolean, hostsScenery: boolean): { Instance }
	local meshes = ReplicatedStorage:FindFirstChild("Nimbara") and ReplicatedStorage.Nimbara:FindFirstChild("Meshes")
	local drop = {}
	if not meshes then
		return drop
	end
	for _, m in meshes:GetChildren() do
		local n = m.Name
		if (not hostsMoonveil and starts(n, MOONVEIL_ONLY)) or (not hostsMoonveil and not hostsScenery and starts(n, SCENERY)) then
			table.insert(drop, m)
		end
	end
	return drop
end

function MeshPrune.run(World: any)
	if World.mode == "combined" then
		return 0
	end
	local hostsMoonveil = World.hosts("Moonveil")
	-- home islands (and the plaza's ring of them) use the scenery; an adventure server that isn't Moonveil doesn't
	local hostsScenery = not World.isAdventure()
	local drop = MeshPrune.plan(hostsMoonveil, hostsScenery)
	for _, m in drop do
		m.Parent = nil
	end
	return #drop
end

-- runs by itself at server start (its own Script, so Main stays untouched); World works out which place this is
local World = require(script.Parent:WaitForChild("World"))
local dropped = MeshPrune.run(World)
if dropped > 0 then
	print(("MeshPrune: %d mesh modules this place never draws left out of the download"):format(dropped))
end
