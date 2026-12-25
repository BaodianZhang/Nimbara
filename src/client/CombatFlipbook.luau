-- CombatFlipbook: Codex's 40 hand-drawn combat flipbooks (Nimbara-Uploads/Combat40).
--
-- Each sheet is 1024x1024 with 16 frames of 256x256 in four rows, played once at 12.5 fps. The moment of contact is
-- about frame 6 (0.42 s in). The hit and strike events arrive at contact, so a sheet starts there and plays its impact
-- and fade-out (the swing animation and the monster's wind-up already show the run-up).
--
-- Swords (S01-S20): each sword's four sheets play in turn through its four-hit combo.
-- Moonveil monsters (M01-M20): each creature's four sheets are matched to its moves.
--
-- Only the equipped sword's sheets, and the monsters' sheets while you're on Moonveil, are preloaded, to keep texture
-- memory low on phones. A sheet that fails to load falls back to the older spark burst (LivingVFX).
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CombatFlipbook = {}

local ID = {
	S01 = 99188651864774, S02 = 108386027054772, S03 = 95955156878633, S04 = 101689010460842,
	S05 = 106094872617826, S06 = 87738876114502, S07 = 91912498374986, S08 = 128365469335429,
	S09 = 109922745498970, S10 = 140503978962708, S11 = 96770467502445, S12 = 119002728305109,
	S13 = 131932748322921, S14 = 109197356540241, S15 = 86062006069972, S16 = 122768098795147,
	S17 = 132156279991325, S18 = 87263302723150, S19 = 72808965692664, S20 = 118701156109960,
	M01 = 96156822543022, M02 = 103668164717388, M03 = 85725408602378, M04 = 118015447045207,
	M05 = 125108861334323, M06 = 81252078124768, M07 = 109917258489078, M08 = 89029800994608,
	M09 = 140681110176048, M10 = 82451446156817, M11 = 73730913105642, M12 = 87357824155515,
	M13 = 101577140755336, M14 = 125051634767507, M15 = 79325383972843, M16 = 101751550220210,
	M17 = 114252655786928, M18 = 81892760296108, M19 = 124579138396289, M20 = 76021482110375,
}
local function uri(code: string): string
	return "rbxassetid://" .. ID[code]
end

local SWORD = {
	StoneBlade = { "S01", "S02", "S03", "S04" },
	GlimmerBlade = { "S05", "S06", "S07", "S08" },
	ThornCleaver = { "S09", "S10", "S11", "S12" },
	StormBlade = { "S13", "S14", "S15", "S16" },
	Voidrend = { "S17", "S18", "S19", "S20" },
}
-- monster -> move -> sheets (alternated) and whether it lands on the ground
local MOB = {
	Petalwolf = { bite = { "M01", "M02" }, pounce = { "M03", "M04", ground = true } },
	Rootwarden = { boulder = { "M05", ground = true, delay = 1.0 }, roots = { "M08", "M06", ground = true }, sweep = { "M07", ground = true } },
	CamelliaMantis = { slash = { "M09" }, rake = { "M10", "M11" }, appear = { "M12", ground = true } },
	Tidepin = { sting = { "M13" }, pinch = { "M14", "M16" }, bolt = { "M15" } },
	Shardbat = { bolt = { "M17", "M20" }, rake = { "M18" }, appear = { "M19" } },
}

local FRAME, COLS, FPS = 256, 4, 12.5
local START = 5 -- the contact frame (0-based)
local MAX_LIVE = 14
local live = {}
local folder

local function failed(code: string): boolean
	local ok, status = pcall(ContentProvider.GetAssetFetchStatus, ContentProvider, uri(code))
	return ok and status == Enum.AssetFetchStatus.Failure
end

local preloaded = {}
local function preload(codes)
	local list = {}
	for _, c in codes do
		if not preloaded[c] then
			preloaded[c] = true
			table.insert(list, uri(c))
		end
	end
	if #list > 0 then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, list)
		end)
	end
end

-- play one sheet at a world position, size in studs; ground sheets put their drawn ground line on the point
function CombatFlipbook.play(code: string, pos: Vector3, size: number, ground: boolean?)
	local cam = workspace.CurrentCamera
	if not ID[code] or not cam or (cam.CFrame.Position - pos).Magnitude > 170 or #live >= MAX_LIVE then
		return false
	end
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "CombatFlipbooks"
		folder.Parent = workspace
	end
	local anchor = Instance.new("Part")
	anchor.Name = code
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor.Position = pos
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(size, size)
	bb.StudsOffsetWorldSpace = Vector3.new(0, if ground then size * 0.1 else 0, 0)
	bb.LightInfluence = 0
	bb.Brightness = 1.4
	bb.MaxDistance = 170
	bb.ResetOnSpawn = false
	bb.Adornee = anchor
	bb.Parent = anchor
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.Image = uri(code)
	img.ImageRectSize = Vector2.new(FRAME, FRAME)
	img.ImageRectOffset = Vector2.new((START % COLS) * FRAME, math.floor(START / COLS) * FRAME)
	img.Parent = bb
	anchor.Parent = folder
	table.insert(live, { anchor = anchor, img = img, t0 = os.clock() })
	return true
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for i = #live, 1, -1 do
		local f = live[i]
		local frame = START + math.floor((now - f.t0) * FPS)
		if frame > 15 or not f.anchor.Parent then
			f.anchor:Destroy()
			table.remove(live, i)
		else
			f.img.ImageRectOffset = Vector2.new((frame % COLS) * FRAME, math.floor(frame / COLS) * FRAME)
		end
	end
end)

-- a sword hit: the attacker's next sheet in their combo (CombatFx.hit calls this). False when nothing was drawn.
local combo = setmetatable({}, { __mode = "k" })
function CombatFlipbook.swordHit(pos: Vector3, attacker, heavy): boolean
	local w = typeof(attacker) == "Instance" and attacker:IsA("Player") and attacker.Character and attacker.Character:FindFirstChild("Weapon")
	local set = w and SWORD[w:GetAttribute("Id")]
	if not set then
		return false
	end
	local now = os.clock()
	local c = combo[attacker]
	if not c or now - c.t > 1.4 then
		c = { n = 0, t = now }
		combo[attacker] = c
	end
	-- one swing that hits several monsters at once is still one step of the combo
	if now - c.t > 0.15 or c.n == 0 then
		c.n = c.n % 4 + 1
	end
	c.t = now
	local code = set[c.n]
	if failed(code) then
		return false
	end
	return CombatFlipbook.play(code, pos, if heavy or c.n == 4 then 11 else 8.5, false)
end

-- a monster's move landing
local turn = setmetatable({}, { __mode = "k" })
local function mobMove(model, move: string, pos: Vector3)
	local spec = typeof(model) == "Instance" and MOB[model.Name] and MOB[model.Name][move]
	if not spec or typeof(pos) ~= "Vector3" then
		return
	end
	turn[model] = (turn[model] or 0) + 1
	local code = spec[(turn[model] - 1) % #spec + 1]
	if failed(code) then
		return
	end
	local scale = model:GetAttribute("Scale") or 1
	local size = (if move == "boulder" or move == "roots" or move == "sweep" then 14 else 10) * math.clamp(scale, 0.8, 1.6)
	if spec.delay then
		task.delay(spec.delay, CombatFlipbook.play, code, pos, size, spec.ground)
	else
		CombatFlipbook.play(code, pos, size, spec.ground)
	end
end

function CombatFlipbook.init(remotes)
	remotes.Combat.OnClientEvent:Connect(function(kind, model, a, b, c)
		if kind == "strike" then
			-- strike(model, point, move, ...)
			mobMove(model, b, a)
		elseif kind == "mobTell" and a == "appear" then
			-- mobTell(model, "appear", 0, groundPoint): a blink ending beside its prey
			mobMove(model, "appear", c)
		end
	end)
	-- preload: the sword in hand, and Moonveil's monsters while you're on Moonveil
	local player = Players.LocalPlayer
	local ORIGIN = Vector3.new(1480, 185, 1000) -- the Moonveil island
	task.spawn(function()
		while true do
			local char = player.Character
			local w = char and char:FindFirstChild("Weapon")
			local set = w and SWORD[w:GetAttribute("Id")]
			if set then
				preload(set)
			end
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - ORIGIN).Magnitude < 1000 then
				local all = {}
				for _, moves in MOB do
					for _, spec in moves do
						for _, c in ipairs(spec) do
							table.insert(all, c)
						end
					end
				end
				preload(all)
			end
			task.wait(2)
		end
	end)
end

return CombatFlipbook
