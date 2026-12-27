-- Nimbara sound: licensed library audio (Pro Sound Effects, APM Music and DistroKid tracks from the
-- Creator Store) played through the Audio API. One-shots pick a random take and a slight pitch shift
-- so repeats never sound copy-pasted; ambience beds cross-fade between day and night, and a quiet
-- music track plays underneath. Players can mute music or effects from the settings row.
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Sfx = {}

-- key = { ids, volume, pitch range, hearing range (3D) }
local BANK = {
	cloudAir = { ids = {9126013811,9126014020}, vol = .24, pitch = {1.24,1.42}, range = 45, cut = .29 },
	cloudSnap = { ids = {9113540587,9113540757}, vol = .42, pitch = {1.24,1.38}, range = 60, cut = .21 },
	cloudBreak = { ids = {9113542386,9113538757}, vol = .55, pitch = {.68,.78}, range = 70, cut = .36 },
	-- combat
	-- a real blade cutting air, not a magic whoosh
	swing = { ids = { 9119749145, 9119749263, 9119749931, 9126013644, 9126014020, 9126013811 }, vol = 0.6, pitch = { 0.95, 1.1 }, range = 60, cut = 0.6 },
	-- a hit is a meaty hack with a bone-crack crunch layered on top
	hit = { ids = { 9116485127, 9116485130, 9116485156 }, vol = 0.85, pitch = { 0.9, 1.05 }, range = 80, with = { "crunch" } },
	-- the blade drawn from its scabbard: a steel slide and ring
	draw = { ids = { 9119747260 }, vol = 0.5, pitch = { 1.05, 1.15 }, range = 45, cut = 0.7 },
	crunch = { ids = { 9113540587, 9113538757, 9113542386, 9113540757 }, vol = 0.5, pitch = { 0.85, 1.0 }, range = 60, cut = 0.5 },
	crit = { ids = { 9116651688, 9116653976 }, vol = 0.6, pitch = { 0.85, 1.0 }, range = 90 },
	-- getting hit by a monster: the old grunt plus a deep body thump
	hurt = { ids = { 9113502495 }, vol = 0.7, pitch = { 0.7, 0.8 }, with = { "bodyHit" } },
	bodyHit = { ids = { 9113525391, 9113525643, 9113513576, 9113530386 }, vol = 0.75, pitch = { 0.85, 1.0 }, range = 60, cut = 0.7 },
	dodge = { ids = { 9120732831, 9120734018 }, vol = 0.45, pitch = { 1.3, 1.5 }, range = 50 },
	perfect = { ids = { 9119447936 }, vol = 0.5, pitch = { 1.2, 1.3 } },
	slam = { ids = { 9118607982, 9118627392 }, vol = 0.9, pitch = { 0.6, 0.75 }, range = 140 },
	rumble = { ids = { 9113169432 }, vol = 0.9, pitch = { 0.9, 1.05 }, range = 220 },
	thunder = { ids = { 9120015808 }, vol = 0.7, pitch = { 1, 1.1 }, range = 260 },
	debris = { ids = { 9118690667, 9125884777 }, vol = 0.6, pitch = { 0.9, 1.1 }, range = 90 },
	-- movement
	-- soft grass-and-earth footfalls, a cloth whump on take-off, a low body-fall on landing
	land = { ids = { 9113479620 }, vol = 0.5, pitch = { 1.05, 1.25 }, range = 45 },
	-- footsteps: an earthy heel strike, plus a layer for what you're stepping on
	step = { ids = { 9118686201, 9118687440, 9118686853, 9118684997, 9118686408, 9118687051, 9118687058, 9118688024 }, vol = 0.42, pitch = { 1.3, 1.55 }, range = 30, cut = 0.35 },
	stepGrass = { ids = { 9114515257, 9114515381 }, vol = 0.3, pitch = { 1.35, 1.65 }, range = 26, cut = 0.28 },
	stepDirt = { ids = { 9118598279, 9118598469, 9118598470, 9118598729, 9118598973, 9118598288 }, vol = 0.32, pitch = { 1.2, 1.45 }, range = 26, cut = 0.3 },
	stepStone = { ids = { 9113316178, 9113315357, 9113315380, 9113316165 }, vol = 0.38, pitch = { 1.05, 1.25 }, range = 28, cut = 0.3 },
	stepWood = { ids = { 9120914570 }, vol = 0.22, pitch = { 1.35, 1.6 }, range = 28, cut = 0.3 },
	jump = { ids = { 9113819357, 9113820124 }, vol = 0.28, pitch = { 1.1, 1.3 }, range = 30 },
	-- a blade or a body driven into the ground: deep, crunchy rock-and-earth impact
	smash = { ids = { 9118633669, 9118633682 }, vol = 0.85, pitch = { 0.8, 0.95 }, range = 120 },
	-- monsters
	boarGrunt = { ids = { 9117358258 }, vol = 0.9, pitch = { 0.8, 1.0 }, range = 90 },
	bullBreath = { ids = { 9113630137, 9113629992, 9113630441, 9113629819 }, vol = 0.9, pitch = { 0.7, 0.85 }, range = 120 },
	growl = { ids = { 9120038999 }, vol = 0.9, pitch = { 0.6, 0.75 }, range = 160 },
	screech = { ids = { 9125478014, 9125478202 }, vol = 0.55, pitch = { 1.25, 1.5 }, range = 80 },
	wings = { ids = { 9125472053 }, vol = 0.5, pitch = { 1.1, 1.3 }, range = 70 },
	-- a monster's limb or body swung through the air (pitched down for the big ones)
	mobSwing = { ids = { 9120728815, 9120729007, 9120728883, 9120729339, 9120729412 }, vol = 0.75, pitch = { 0.8, 0.95 }, range = 90, cut = 0.9 },
	-- gathering
	chop = { ids = { 9120809783, 9120806888 }, vol = 0.75, pitch = { 0.95, 1.1 }, range = 70 },
	mine = { ids = { 9117332498, 9118627392 }, vol = 0.7, pitch = { 0.95, 1.15 }, range = 70 },
	crumble = { ids = { 9118586709, 9118586608 }, vol = 0.7, pitch = { 0.9, 1.05 }, range = 80 },
	foliage = { ids = { 9114518070, 9114518245 }, vol = 0.6, pitch = { 0.95, 1.1 }, range = 60 },
	rustle = { ids = { 9114518260 }, vol = 0.55, pitch = { 1.0, 1.2 }, range = 40 },
	splash = { ids = { 9119293555, 9117942005, 9117941626 }, vol = 0.7, pitch = { 0.9, 1.1 }, range = 70 },
	-- rewards + ui
	coins = { ids = { 9113849583 }, vol = 0.45, pitch = { 1.05, 1.2 } },
	sparkle = { ids = { 9119447936 }, vol = 0.45, pitch = { 1, 1.1 } },
	level = { ids = { 1842361194 }, vol = 0.55, pitch = { 1, 1 } },
	chime = { ids = { 1846269541 }, vol = 0.5, pitch = { 1, 1 } },
	gliss = { ids = { 9114054708 }, vol = 0.45, pitch = { 1, 1.1 }, range = 80 },
	click = { ids = { 9117028601, 9117029050 }, vol = 0.22, pitch = { 1.35, 1.5 } },
	open = { ids = { 9113822958 }, vol = 0.35, pitch = { 1.2, 1.3 } },
	chain = { ids = { 9113760225 }, vol = 0.5, pitch = { 0.9, 1.0 }, range = 50 },
}

local BEDS = {
	day = { id = 9113444360, vol = 0.32 }, -- park birds, spring morning
	wind = { id = 9114057128, vol = 0.18 }, -- light whistling wind, always under everything up here
	night = { id = 9114894498, vol = 0.3 }, -- close insects, mild breeze
}
local MUSIC = { 138404826425077, 139786277679262 } -- "Forest Lullaby", "Nature's Soft Chorus" (DistroKid)

local folder: Folder
local out: AudioDeviceOutput
local musicBus: AudioFader
local sfxBus: AudioFader
local anchors: Folder
local rng = Random.new()
local settings = { music = true, sfx = true }
local lastPlay: { [string]: number } = {}

local function wire(from: Instance, to: Instance, parent: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = parent
	return w
end

local function player(id: number, parent: Instance): AudioPlayer
	local p = Instance.new("AudioPlayer")
	p.Asset = "rbxassetid://" .. id
	p.Parent = parent
	return p
end

-- plays a one-shot; `at` is a Vector3, a BasePart, or nil for a 2D (UI) sound
function Sfx.play(key: string, at: (Vector3 | BasePart)?, volume: number?, pitch: number?)
	local def = BANK[key]
	if not def or not settings.sfx or not folder then
		return
	end
	-- the same sound within 40 ms is one sound (multi-hit frames, several events at once)
	local now = os.clock()
	if lastPlay[key] and now - lastPlay[key] < 0.04 then
		return
	end
	lastPlay[key] = now
	local override = if key:sub(1,5) == "cloud" then script.Parent.StarterBladeFX:GetAttribute(key) else nil
	local p = player(tonumber(override) or def.ids[rng:NextInteger(1, #def.ids)], folder)
	p.Volume = def.vol * (volume or 1)
	p.PlaybackSpeed = pitch or (if override then rng:NextNumber(.97,1.03) else rng:NextNumber(def.pitch[1], def.pitch[2]))
	local trash: { Instance } = { p }
	if at then
		local anchor: BasePart
		if typeof(at) == "Vector3" then
			anchor = Instance.new("Part")
			anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
			anchor.Transparency, anchor.Size, anchor.Position = 1, Vector3.one * 0.2, at
			anchor.Parent = anchors
			table.insert(trash, anchor)
		else
			anchor = at
		end
		-- emitters follow their part, so a sound on a moving monster moves with it
		local em = Instance.new("AudioEmitter")
		local range = def.range or 60
		em:SetDistanceAttenuation({ [0] = 1, [range * 0.25] = 0.7, [range * 0.6] = 0.25, [range] = 0 })
		em.Parent = anchor
		table.insert(trash, em)
		wire(p, em, p)
		-- effects mute: 3D sounds skip the bus, so the mute is the early return above
	else
		wire(p, sfxBus, p)
	end
	p:Play()
	-- long takes are cut short with a quick fade, so a footstep doesn't trail a whole rustle
	if def.cut then
		task.delay(def.cut, function()
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(0.08), { Volume = 0 }):Play()
			end
		end)
	end
	-- layered sounds play together (e.g. a hit's crunch)
	if def.with then
		for _, k in def.with do
			Sfx.play(k, at, volume)
		end
	end
	task.delay(8, function()
		for _, x in trash do
			x:Destroy()
		end
	end)
end

-- a bright, glassy crack layered over a big hit: a high steel ring and a chime, pitched up
function Sfx.glassCrack(at: Vector3, volume: number?)
	local v = volume or 1
	Sfx.play("crit", at, 0.55 * v, 1.55)
	Sfx.play("sparkle", at, 0.4 * v, 1.8)
	Sfx.play("debris", at, 0.35 * v, 1.6)
end

-- a short, deep layered hit for big moments (boss slams, heavy crits)
function Sfx.heavy(at: Vector3)
	Sfx.play("slam", at)
	Sfx.play("smash", at, 0.9)
	Sfx.play("debris", at, 0.7)
end

---------------------------------------------------------------------------------------------------
-- Ambience beds + music
local beds: { [string]: AudioPlayer } = {}
local music: AudioPlayer
local musicIndex = 1
local nightFn: (() -> number)?

local function fade(p: AudioPlayer, vol: number, time: number)
	TweenService:Create(p, TweenInfo.new(time), { Volume = vol }):Play()
end

-- true while a place's own soundtrack (Moonveil, the Thornwild) has taken over from the playlist
local zoneActive = false
local function startMusic()
	music.Asset = "rbxassetid://" .. MUSIC[musicIndex]
	music.Volume = 0
	music:Play()
	if not zoneActive then
		fade(music, 0.22, 6)
	end
end

function Sfx.setMusic(on: boolean)
	settings.music = on
	musicBus.Volume = if on then 1 else 0
end

function Sfx.setEffects(on: boolean)
	settings.sfx = on
	sfxBus.Volume = if on then 1 else 0
end

-- volumes from the Settings page (0..1); 0 is the same as switching it off. They may arrive before init
-- has made the buses: init applies them then.
local volumes = { music = 1, sfx = 1 }
function Sfx.setMusicVolume(v: number)
	volumes.music = math.clamp(v, 0, 1)
	settings.music = v > 0
	if musicBus then
		musicBus.Volume = volumes.music
	end
end

function Sfx.setEffectsVolume(v: number)
	volumes.sfx = math.clamp(v, 0, 1)
	settings.sfx = v > 0
	if sfxBus then
		sfxBus.Volume = volumes.sfx
	end
end

function Sfx.settings()
	return settings
end

function Sfx.init(opts)
	nightFn = opts and opts.night
	pcall(function()
		SoundService.DefaultListenerLocation = Enum.ListenerLocation.Camera
	end)
	folder = Instance.new("Folder")
	folder.Name = "NimbaraAudio"
	folder.Parent = SoundService
	anchors = Instance.new("Folder")
	anchors.Name = "SfxAnchors"
	anchors.Parent = workspace.CurrentCamera
	out = Instance.new("AudioDeviceOutput")
	out.Parent = folder
	sfxBus = Instance.new("AudioFader")
	sfxBus.Name = "Effects"
	sfxBus.Parent = folder
	wire(sfxBus, out, sfxBus)
	musicBus = Instance.new("AudioFader")
	musicBus.Name = "Music"
	musicBus.Parent = folder
	wire(musicBus, out, musicBus)
	musicBus.Volume = volumes.music -- (the Settings page may have set these already)
	sfxBus.Volume = volumes.sfx
	task.defer(function() require(script.Parent.StarterBladeFX).start(Sfx) end)

	for name, def in BEDS do
		local p = player(def.id, folder)
		p.Name = "Bed_" .. name
		p.Looping = true
		p.Volume = 0
		wire(p, musicBus, p)
		beds[name] = p
	end
	music = player(MUSIC[1], folder)
	music.Name = "MusicTrack"
	wire(music, musicBus, music)
	music.Ended:Connect(function()
		musicIndex = musicIndex % #MUSIC + 1
		task.delay(20, startMusic) -- a quiet gap between tracks, then the next one
	end)

	task.spawn(function()
		local preload = {}
		for _, p in beds do
			table.insert(preload, p)
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, preload)
		for _, p in beds do
			p:Play()
		end
		task.wait(4)
		startMusic()
	end)

	-- beds follow the clock; wind gets stronger while flying high or near island edges
	local last = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - last < 0.5 then
			return
		end
		last = now
		local n = if nightFn then nightFn() else 0
		local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local dampen = 1
		local high = if root then math.clamp((root.Position.Y - 60) / 120, 0, 1) else 0
		beds.day.Volume = BEDS.day.vol * (1 - n) * dampen
		beds.night.Volume = BEDS.night.vol * n * dampen
		beds.wind.Volume = BEDS.wind.vol * (0.7 + high * 1.2)
	end)
end

-- Place soundtracks (Moonveil package). Each track is an uploaded audio asset whose id sits in a
-- numeric Workspace attribute (<Key>Id, e.g. MoonveilDayId). Sfx.moonZone(key) fades the playlist out
-- and the place's track in; Sfx.moonZone(nil) fades back to the playlist. A missing id or a track
-- that hasn't loaded yet just leaves the playlist playing. All of it runs through the music fader,
-- so the music setting still mutes it.
local zoneTracks: { [string]: AudioPlayer } = {}
local zoneWarned: { [string]: boolean } = {}
local liveTrack: AudioPlayer? = nil
local function zoneTrack(key: string): AudioPlayer?
	local asset = workspace:GetAttribute(key .. "Id")
	if typeof(asset) ~= "number" or asset <= 0 then
		if not zoneWarned[key] then
			zoneWarned[key] = true
			warn("Music needs the numeric Workspace attribute " .. key .. "Id")
		end
		return nil
	end
	local p = zoneTracks[key]
	if p and p.Asset == "rbxassetid://" .. asset then
		return p
	end
	if p then
		p:Destroy()
	end
	p = player(asset, folder)
	p.Name = key
	p.AutoLoad = true
	p.Volume = 0
	p.Looping = true
	wire(p, musicBus, p)
	zoneTracks[key] = p
	return p
end
function Sfx.moonZone(zone: string?)
	if not music or not musicBus or not folder then
		return
	end
	local target: AudioPlayer? = nil
	if zone then
		local keys = if zone:sub(1, 9) == "Thornwild" then { "ThornwildDay", "ThornwildNight" } else { "MoonveilDay", "MoonveilNight", "MoonveilCave" }
		for _, k in keys do
			local p = zoneTrack(k) -- (loads the others too, so crossings don't wait)
			if k == zone and p and p.IsReady then
				target = p
			end
		end
	end
	if target == liveTrack then
		return
	end
	local old = liveTrack
	liveTrack = target
	zoneActive = target ~= nil
	if old and old.Parent then
		fade(old, 0, 1.35)
		task.delay(1.45, function()
			if old and old.Parent and liveTrack ~= old then
				old:Stop()
			end
		end)
	end
	if target then
		if not target.IsPlaying then
			target:Play()
		end
		fade(target, 0.22, 1.5)
		fade(music, 0, 1.25)
	else
		fade(music, 0.22, 1.5)
	end
end

return Sfx
