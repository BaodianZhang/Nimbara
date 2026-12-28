--!strict
-- Lanterns (server): which lanterns a player owns and carries, crafting new ones, and the shrine lanterns they
-- set down. The list and the buffs are in ReplicatedStorage.Nimbara.Lanterns.
--
--   data.lanterns = { owned = { [id] = true }, eq = id or "" }
--   player attribute Lantern = the carried lantern's id ("" = none), so every client draws it on the belt
--   workspace.PlacedLanterns: one anchored, invisible marker Part per set-down lantern (attributes Kind, Owner,
--     Until (server time), Radius); every client dresses it with the stone lantern, its flame and its circle
--   player attribute LanternBuffs = "Hearth,Ward": the buffs they're standing in, for their HUD
--
-- Everything is decided here: the client only asks (LanternRequest). Placing needs a shrine lantern carried, the
-- player standing on the ground, a place where it's allowed (not the Sky Plaza's peaceful lawns) and the cooldown
-- run out. Buffs come from standing in a circle, checked on the server four times a second.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local L = require(ReplicatedStorage.Nimbara.Lanterns)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Lanterns = {}

local Combat: any = nil
local Security: any = nil
local folder: Folder
local placed: { [Player]: BasePart } = {}
local lastPlace: { [Player]: number } = {}
local buffs: { [Player]: { [string]: boolean } } = {}
local bucket: { [Player]: { n: number, t: number } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function store(player: Player)
	local data = DataService.get(player)
	if not data then
		return nil
	end
	local s = data.lanterns
	if type(s) ~= "table" then
		s = { owned = {}, eq = L.Starter }
		data.lanterns = s
	end
	s.owned = if type(s.owned) == "table" then s.owned else {}
	s.owned[L.Starter] = true
	if type(s.eq) ~= "string" or (s.eq ~= "" and not (L.byId[s.eq] and s.owned[s.eq])) then
		s.eq = L.Starter
	end
	return s, data
end

local function snapshot(player: Player)
	local s, data = store(player)
	if not s then
		return nil
	end
	local have = { coins = data.coins or 0 }
	for _, k in { "MoonShard", "MoonlitPetal", "DrakeScale" } do
		have[k] = data.inv[k] or 0
	end
	local owned = {}
	for id in s.owned do
		if L.byId[id] then
			owned[id] = true
		end
	end
	local p = placed[player]
	return {
		owned = owned,
		eq = s.eq,
		have = have,
		placedUntil = if p and p.Parent then p:GetAttribute("Until") else 0,
		readyAt = (lastPlace[player] or -1e9) + L.Cooldown,
		now = now(),
	}
end

-- where a lantern may be set down: anywhere on Moonveil, in the Thornwild or on a home island; on the plaza server
-- only inside a fight zone (the Sky Arena, the Gale Spire), never on the plaza itself or the tutorial islet
local function allowedAt(pos: Vector3): boolean
	local mode = workspace:GetAttribute("ServerMode")
	if mode == "moonveil" or mode == "wilds" or mode == "island" then
		return true
	end
	if Combat and Combat.Zones then
		for name, z in Combat.Zones do
			if name ~= "Tutorial" and z.center and z.radius then
				local d = Vector3.new(pos.X - z.center.X, 0, pos.Z - z.center.Z).Magnitude
				if d < z.radius and math.abs(pos.Y - z.center.Y) < 60 then
					return true
				end
			end
		end
	end
	return RunService:IsStudio() and workspace:GetAttribute("LanternAnywhere") == true
end

local function groundUnder(char: Model, root: BasePart): Vector3?
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local skip: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(skip, p.Character)
		end
	end
	rp.FilterDescendantsInstances = skip
	rp.RespectCanCollide = true
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -14, 0), rp)
	if not hit or hit.Material == Enum.Material.Water then
		return nil
	end
	return hit.Position
end

local function removePlaced(player: Player)
	local p = placed[player]
	placed[player] = nil
	if p then
		p:SetAttribute("Until", now()) -- clients fade it out
		task.delay(1.5, function()
			p:Destroy()
		end)
	end
end

local function place(player: Player): (boolean, string?)
	local s = store(player)
	if not s then
		return false, "Not loaded yet"
	end
	local def = L.byId[s.eq]
	if not def or not def.place then
		return false, "Carry a shrine lantern to set one down."
	end
	local t = now()
	local ready = (lastPlace[player] or -1e9) + L.Cooldown
	if t < ready then
		return false, string.format("Your lantern can be set down again in %ds.", math.ceil(ready - t))
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return false, "You can't do that right now."
	end
	if hum.FloorMaterial == Enum.Material.Air or hum.FloorMaterial == Enum.Material.Water then
		return false, "Stand on solid ground to set your lantern down."
	end
	local at = groundUnder(char :: Model, root)
	if not at then
		return false, "Stand on solid ground to set your lantern down."
	end
	if not allowedAt(at) then
		return false, "Lanterns can't be set down here. Try a place where there's fighting."
	end
	removePlaced(player)
	lastPlace[player] = t
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.zAxis
	end
	-- a little ahead of you, so you don't stand inside the stone
	local spot = at + flatLook.Unit * 3
	local m = Instance.new("Part")
	m.Name = "Lantern_" .. player.UserId
	m.Anchored = true
	m.CanCollide = false
	m.CanQuery = false
	m.CanTouch = false
	m.Transparency = 1
	m.Size = Vector3.new(1, 1, 1)
	m.CFrame = CFrame.lookAt(spot, spot + flatLook)
	m:SetAttribute("Kind", def.id)
	m:SetAttribute("Owner", player.UserId)
	m:SetAttribute("Radius", def.place.radius)
	m:SetAttribute("Placed", t)
	m:SetAttribute("Until", t + L.PlaceTime)
	m.Parent = folder
	placed[player] = m
	task.delay(L.PlaceTime, function()
		if placed[player] == m then
			removePlaced(player)
		end
	end)
	return true
end

local function craft(player: Player, id: string): (boolean, string?)
	local def = L.byId[id]
	local s, data = store(player)
	if not def or not s then
		return false, "Unknown lantern"
	end
	if s.owned[id] then
		return false, "You already have it."
	end
	local cost = def.cost or {}
	local items = {}
	for k, n in cost do
		if k ~= "coins" then
			items[k] = n
		end
	end
	if (data.coins or 0) < (cost.coins or 0) or not Progress.has(player, items) then
		return false, "You need more to craft this lantern."
	end
	if cost.coins then
		Progress.addCoins(player, -cost.coins)
	end
	Progress.take(player, items)
	s.owned[id] = true
	s.eq = id
	player:SetAttribute("Lantern", id)
	Progress.notify(player, "You crafted the " .. def.name .. "!", "success")
	return true
end

local function equip(player: Player, id: string): (boolean, string?)
	local s = store(player)
	if not s then
		return false, "Not loaded yet"
	end
	if id ~= "" and not (L.byId[id] and s.owned[id]) then
		return false, "You don't have that lantern."
	end
	s.eq = id
	player:SetAttribute("Lantern", id)
	return true
end

-- a small token bucket per player: 8 at once, one more every half second
local function allow(player: Player): boolean
	local b = bucket[player]
	local t = os.clock()
	if not b then
		b = { n = 8, t = t }
		bucket[player] = b
	end
	b.n = math.min(8, b.n + (t - b.t) * 2)
	b.t = t
	if b.n < 1 then
		return false
	end
	b.n -= 1
	return true
end

local function onRequest(player: Player, op: any, arg: any)
	if not allow(player) then
		if Security then
			Security.flag(player, "lantern request flood", 1)
		end
		return nil
	end
	if type(op) ~= "string" then
		return nil
	end
	local ok, msg
	if op == "state" then
		return snapshot(player)
	elseif op == "place" then
		ok, msg = place(player)
	elseif op == "pickup" then
		removePlaced(player)
		ok = true
	elseif op == "craft" or op == "equip" then
		if type(arg) ~= "string" or #arg > 24 then
			if Security then
				Security.flag(player, "bad lantern argument", 15)
			end
			return nil
		end
		if op == "craft" then
			ok, msg = craft(player, arg)
		else
			ok, msg = equip(player, arg)
		end
	else
		return nil
	end
	if msg then
		Progress.notify(player, msg, if ok then "info" else "error")
	end
	return { ok = ok == true, state = snapshot(player) }
end

-- the buff multipliers Combat asks for (1 = none)
function Lanterns.dealt(player: Player): number
	local k = 1
	for b in buffs[player] or {} do
		k *= L.Buffs[b].dealt or 1
	end
	return k
end
function Lanterns.taken(player: Player): number
	local k = 1
	for b in buffs[player] or {} do
		k *= L.Buffs[b].taken or 1
	end
	return k
end

local function tick(dt: number)
	local list = folder:GetChildren()
	local t = now()
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local set = {}
		if root and hum and hum.Health > 0 then
			for _, m in list do
				if m:IsA("BasePart") and (m:GetAttribute("Until") or 0) > t then
					local d = m.Position - root.Position
					if Vector3.new(d.X, 0, d.Z).Magnitude <= (m:GetAttribute("Radius") or 0) and math.abs(d.Y) < 14 then
						local def = L.byId[m:GetAttribute("Kind")]
						if def and def.place then
							set[def.place.buff] = true
						end
					end
				end
			end
			local heal = 0
			for b in set do
				heal = math.max(heal, L.Buffs[b].heal or 0)
			end
			if heal > 0 and hum.Health < hum.MaxHealth then
				hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * heal * dt)
			end
		end
		buffs[player] = set
		local names = {}
		for b in set do
			table.insert(names, b)
		end
		table.sort(names)
		local s = table.concat(names, ",")
		if player:GetAttribute("LanternBuffs") ~= s then
			player:SetAttribute("LanternBuffs", s)
		end
	end
end

function Lanterns.init(combat: any, security: any?)
	Combat = combat
	Security = security
	folder = Instance.new("Folder")
	folder.Name = "PlacedLanterns"
	folder.Parent = workspace

	local remote = Instance.new("RemoteFunction")
	remote.Name = "LanternRequest"
	remote.OnServerInvoke = onRequest
	remote.Parent = ReplicatedStorage.Nimbara.Remotes

	-- Combat asks these when a player hits or is hit
	Combat.dealtMult = Lanterns.dealt
	Combat.takenMult = Lanterns.taken

	local function joined(player: Player)
		task.spawn(function()
			for _ = 1, 60 do
				if DataService.get(player) then
					break
				end
				task.wait(0.5)
			end
			local s = store(player)
			if s then
				player:SetAttribute("Lantern", s.eq)
			end
		end)
	end
	Players.PlayerAdded:Connect(joined)
	for _, p in Players:GetPlayers() do
		joined(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		removePlaced(p)
		lastPlace[p] = nil
		buffs[p] = nil
		bucket[p] = nil
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.25 then
			tick(acc)
			acc = 0
		end
	end)
end

return Lanterns
