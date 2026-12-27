--!strict
-- Places: the named places of Moonveil (Config.Landmarks) as something to find. Walking into a place's
-- area zone for the first time (the invisible AreaName parts the area card uses) records it in the Field
-- Journal's Places page and pays Config.LandmarkShards; finding every one pays Config.LandmarkAllShards.
-- The server checks positions itself once a second, so the client can't claim a place it never reached.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Nimbara.Config)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Places = {}

local started = false

local function discover(player: Player, name: string)
	local data = DataService.get(player)
	if not data then
		return
	end
	if type(data.places) ~= "table" then
		data.places = {}
	end
	if data.places[name] then
		return
	end
	data.places[name] = true
	local found = 0
	for _, l in Config.Landmarks do
		if data.places[l.name] then
			found += 1
		end
	end
	local total = #Config.Landmarks
	data.shards += Config.LandmarkShards
	local msg = string.format("Discovered %s  +%d Sky Shards  (%d of %d places)", name, Config.LandmarkShards, found, total)
	if found >= total then
		data.shards += Config.LandmarkAllShards
		msg = string.format("Every place on Moonveil found!  +%d Sky Shards", Config.LandmarkShards + Config.LandmarkAllShards)
	end
	Progress.notify(player, msg, "reward")
	Progress.push(player)
end

function Places.start(island: Instance)
	if started then
		return
	end
	started = true
	local valid: { [string]: boolean } = {}
	for _, l in Config.Landmarks do
		valid[l.name] = true
	end
	local zones: { BasePart } = {}
	local function add(d: Instance)
		if d:IsA("BasePart") and valid[d:GetAttribute("AreaName") :: any] then
			table.insert(zones, d)
		end
	end
	for _, d in island:GetDescendants() do
		add(d)
	end
	island.DescendantAdded:Connect(add)

	task.spawn(function()
		while true do
			task.wait(1)
			for _, p in Players:GetPlayers() do
				local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and p:GetAttribute("Loaded") then
					for i = #zones, 1, -1 do
						local z = zones[i]
						if not z.Parent then
							table.remove(zones, i)
						else
							local lp = z.CFrame:PointToObjectSpace(root.Position)
							local h = z.Size / 2
							if math.abs(lp.X) < h.X and math.abs(lp.Y) < h.Y and math.abs(lp.Z) < h.Z then
								discover(p, z:GetAttribute("AreaName") :: string)
							end
						end
					end
				end
			end
		end
	end)
end

return Places
