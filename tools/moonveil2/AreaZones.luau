--!strict
-- AreaZones (dev tool, ServerStorage.NimbaraDev.AreaZones): the invisible zones on the new Moonveil island
-- that make the area card appear (MoonveilWonders client: walking into a part with an AreaName shows its
-- name and AreaSub softly, at most once a minute). Rebuild with require(AreaZones).build().
-- Zones never collide, query or touch, so they don't change movement, the camera, FitCheck or CollisionAudit.
-- Where two overlap, the later one in the list wins (the client takes the last zone it finds).

local AreaZones = {}

-- { name, subtitle, centre, size }
AreaZones.LIST = {
	{ "The Arrival Circle", "where the moon lets travellers down", Vector3.new(1200, 205, 1025), Vector3.new(60, 40, 60) },
	{ "The Tea Garden", "steam, stone and quiet", Vector3.new(1300, 198, 1066), Vector3.new(60, 40, 70) },
	{ "The Tea Terraces", "green rows down to the sea of clouds", Vector3.new(1280, 200, 1161), Vector3.new(160, 50, 84) },
	{ "The Fox Shrine", "leave a little something for the foxes", Vector3.new(1442, 194, 896), Vector3.new(34, 30, 30) },
	{ "Petal Field", "a hundred colours, all of them soft", Vector3.new(1654, 192, 1000), Vector3.new(192, 40, 60) },
	{ "The Lantern Walk", "paper moons strung over the path", Vector3.new(1556, 194, 1069), Vector3.new(161, 40, 43) },
	{ "Petalwolf Meadow", "the pack's moonlit hunting ground", Vector3.new(1740, 196, 1060), Vector3.new(120, 50, 110) },
	{ "Lotus Lake", "the koi know your footsteps", Vector3.new(1655, 188, 1205), Vector3.new(90, 40, 80) },
	{ "The Torii Path", "gate after gate, up to the Moon Shrine", Vector3.new(1624, 210, 896), Vector3.new(60, 50, 80) },
	{ "The Moon Shrine", "where the night is kept", Vector3.new(1673, 228, 856), Vector3.new(40, 40, 40) },
	-- pillar tops only: the zone starts well above the ground between them
	{ "The Sky Pillars", "the island's old bones, crowned in blossom", Vector3.new(1505, 240, 766), Vector3.new(360, 44, 369) },
	{ "The Spring Mesa", "something vast sleeps here", Vector3.new(1322, 216, 747), Vector3.new(70, 40, 60) },
}

function AreaZones.build(): string
	local island = workspace:FindFirstChild("MoonveilNew")
	if not island then
		return "no MoonveilNew"
	end
	local old = island:FindFirstChild("AreaZones")
	if old then
		old:Destroy() -- only ever the zones this tool made
	end
	local folder = Instance.new("Folder")
	folder.Name = "AreaZones"
	for _, z in AreaZones.LIST do
		local p = Instance.new("Part")
		p.Name = "AreaZone"
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Transparency = 1
		p.Size = z[4]
		p.CFrame = CFrame.new(z[3])
		p:SetAttribute("AreaName", z[1])
		p:SetAttribute("AreaSub", z[2])
		p.Parent = folder
	end
	folder.Parent = island
	return #AreaZones.LIST .. " zones"
end

return AreaZones
