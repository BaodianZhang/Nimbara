-- Nimbara's own player look. Characters spawn without the player's Roblox avatar (StarterPlayer
-- LoadCharacterAppearance is off), as the plain blocky R15 body. This module keeps it simple: a skin
-- colour, a plain ink face, block hair, a shirt and trousers, each one colour. Pieces are welded to
-- the body part they follow, so the normal animations still drive them. The Wardrobe in the Sky
-- Plaza picks each choice.
local Outfit = {}

-- Colours. Entries marked premium need the Wardrobe Plus pass.
Outfit.Skin = {
	Color3.fromRGB(255, 224, 196),
	Color3.fromRGB(241, 200, 164),
	Color3.fromRGB(226, 178, 138),
	Color3.fromRGB(198, 146, 104),
	Color3.fromRGB(168, 116, 80),
	Color3.fromRGB(134, 88, 58),
	Color3.fromRGB(102, 66, 44),
	Color3.fromRGB(74, 48, 34),
}
Outfit.HairColor = {
	{ name = "Black", c = Color3.fromRGB(28, 24, 24) },
	{ name = "Dark brown", c = Color3.fromRGB(62, 40, 28) },
	{ name = "Chestnut", c = Color3.fromRGB(110, 64, 36) },
	{ name = "Auburn", c = Color3.fromRGB(150, 70, 38) },
	{ name = "Honey", c = Color3.fromRGB(196, 150, 82) },
	{ name = "Ash", c = Color3.fromRGB(150, 140, 128) },
	{ name = "Snow", c = Color3.fromRGB(232, 230, 224) },
	{ name = "Midnight", c = Color3.fromRGB(34, 44, 96), premium = true },
	{ name = "Rose", c = Color3.fromRGB(214, 120, 150), premium = true },
	{ name = "Frost", c = Color3.fromRGB(150, 210, 240), premium = true },
}
Outfit.Cloth = {
	{ name = "White", c = Color3.fromRGB(236, 236, 232) },
	{ name = "Linen", c = Color3.fromRGB(214, 202, 176) },
	{ name = "Forest", c = Color3.fromRGB(58, 96, 62) },
	{ name = "Navy", c = Color3.fromRGB(38, 54, 96) },
	{ name = "Crimson", c = Color3.fromRGB(150, 40, 46) },
	{ name = "Ochre", c = Color3.fromRGB(196, 140, 52) },
	{ name = "Slate", c = Color3.fromRGB(88, 96, 108) },
	{ name = "Plum", c = Color3.fromRGB(100, 56, 96) },
	{ name = "Teal", c = Color3.fromRGB(40, 120, 124) },
	{ name = "Charcoal", c = Color3.fromRGB(44, 44, 48) },
	{ name = "Sky", c = Color3.fromRGB(120, 170, 220) },
	{ name = "Pink", c = Color3.fromRGB(230, 150, 170) },
	{ name = "Brown", c = Color3.fromRGB(110, 72, 44) },
	{ name = "Gilded", c = Color3.fromRGB(212, 170, 72), premium = true, material = Enum.Material.Foil },
	{ name = "Starlit", c = Color3.fromRGB(30, 30, 70), premium = true, sparkle = true },
	{ name = "Ember", c = Color3.fromRGB(190, 70, 30), premium = true },
}

-- Styles. PatronOnly ones need the Sky Patron pass.
Outfit.Face = { "Smile", "Happy", "Calm", "Cool", "Sleepy", "Wow" }
Outfit.Hair = { "Short", "Long", "Tall", "Side", "Spiky", "Bald" }
Outfit.Top = { "Tee", "Longsleeve", "Hoodie", "Tank" }
Outfit.Pants = { "Trousers", "Shorts" }
Outfit.Cape = { "None", "Aurora" }
Outfit.PatronOnly = { Aurora = true }

Outfit.Default = { skin = 3, face = "Smile", hair = "Short", hairColor = 2, top = "Tee", topColor = 4, pants = "Trousers", pantsColor = 10, cape = "None" }

-- What each field accepts: a list index (colours) or one of the style names. The Wardrobe menu
-- lists them in this order; "patron" rows only show for Sky Patrons.
Outfit.Order = {
	{ key = "skin", label = "Skin", list = Outfit.Skin },
	{ key = "face", label = "Face", names = Outfit.Face },
	{ key = "hair", label = "Hair", names = Outfit.Hair },
	{ key = "hairColor", label = "Hair colour", list = Outfit.HairColor },
	{ key = "top", label = "Shirt", names = Outfit.Top },
	{ key = "topColor", label = "Shirt colour", list = Outfit.Cloth },
	{ key = "pants", label = "Pants", names = Outfit.Pants },
	{ key = "pantsColor", label = "Pants colour", list = Outfit.Cloth },
	{ key = "cape", label = "Patron cape", names = Outfit.Cape },
}

-- Is this choice locked behind a pass? Returns "premium", "patron" or nil.
function Outfit.lock(field, v): string?
	if field.list then
		local e = field.list[v]
		return if type(e) == "table" and e.premium then "premium" else nil
	end
	return if Outfit.PatronOnly[v] then "patron" else nil
end

-- A clean copy of a look: unknown fields dropped, bad or locked values reset to the default.
function Outfit.sanitize(look, perks): { [string]: any }
	perks = perks or {}
	local out = table.clone(Outfit.Default)
	if type(look) ~= "table" then
		return out
	end
	for _, f in Outfit.Order do
		local v = look[f.key]
		local valid = if f.list then type(v) == "number" and v == math.floor(v) and f.list[v] ~= nil else type(v) == "string" and table.find(f.names, v) ~= nil
		if valid then
			local lock = Outfit.lock(f, v)
			if lock == nil or (lock == "premium" and perks.premium) or (lock == "patron" and perks.patron) then
				out[f.key] = v
			end
		end
	end
	return out
end

---------------------------------------------------------------------------------------------------
local function block(folder: Instance, bp: BasePart, localCF: CFrame, size: Vector3, color: Color3, material: Enum.Material?)
	local p = Instance.new("Part")
	p.Name = bp.Name .. "Look"
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = size
	p.CFrame = bp.CFrame * localCF
	local w = Instance.new("Weld")
	w.Part0 = bp
	w.Part1 = p
	w.C0 = localCF
	w.Parent = p
	p.Parent = folder
	return p
end

local function paint(char: Model, names, color: Color3, material: Enum.Material?)
	for _, n in names do
		local bp = char:FindFirstChild(n)
		if bp and bp:IsA("BasePart") then
			bp.Color = color
			bp.Material = material or Enum.Material.SmoothPlastic
			bp.Transparency = 0
		end
	end
end

local function sparkle(parent: Instance, colors: ColorSequence)
	local g = Instance.new("ParticleEmitter")
	g.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	g.Color = colors
	g.LightEmission = 0.8
	g.Size = NumberSequence.new(0.16, 0)
	g.Lifetime = NumberRange.new(0.8, 1.4)
	g.Rate = 6
	g.Speed = NumberRange.new(0.2, 0.6)
	g.SpreadAngle = Vector2.new(60, 60)
	g.Parent = parent
end

local BODY = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" }
local INK = Color3.fromRGB(30, 26, 26)

-- The face: just ink marks on the front of the head (-Z), all one colour.
local function face(f: Folder, H: BasePart, style: string)
	local Z = -0.61
	local function mark(x: number, y: number, w: number, h: number, tilt: number?)
		block(f, H, CFrame.new(x, y, Z) * CFrame.Angles(0, 0, tilt or 0), Vector3.new(w, h, 0.02), INK)
	end
	for _, s in { -1, 1 } do
		local x = 0.2 * s
		if style == "Happy" then
			mark(x - 0.04 * s, 0.1, 0.1, 0.04, 0.6 * s) -- ^ ^ eyes
			mark(x + 0.04 * s, 0.1, 0.1, 0.04, -0.6 * s)
		elseif style == "Cool" then
			mark(x, 0.08, 0.22, 0.12) -- shades
		elseif style == "Sleepy" then
			mark(x, 0.06, 0.16, 0.04)
		elseif style == "Wow" then
			mark(x, 0.08, 0.12, 0.2)
		else
			mark(x, 0.08, 0.1, 0.16)
		end
	end
	if style == "Cool" then
		mark(0, 0.12, 0.2, 0.03) -- bridge of the shades
		mark(0.05, -0.25, 0.22, 0.04, -0.12)
	elseif style == "Calm" or style == "Sleepy" then
		mark(0, -0.25, 0.2, 0.04)
	elseif style == "Wow" then
		mark(0, -0.26, 0.14, 0.14)
	else
		-- a smile: a bar with turned-up ends
		mark(0, -0.27, 0.22, 0.045)
		for _, s in { -1, 1 } do
			mark(0.13 * s, -0.24, 0.08, 0.045, 0.6 * s)
		end
		if style == "Happy" then
			mark(0, -0.3, 0.14, 0.05)
		end
	end
end

-- Dress a character (or a mannequin rig) in a look. Safe to call again: the old look is replaced.
function Outfit.apply(char: Model, look, perks)
	look = Outfit.sanitize(look, perks)
	local P = {}
	for _, n in BODY do
		local bp = char:FindFirstChild(n)
		if not bp or not bp:IsA("BasePart") then
			return false
		end
		P[n] = bp
	end
	local old = char:FindFirstChild("NimbaraLook")
	if old then
		old:Destroy()
	end
	for _, d in char:GetChildren() do
		if d:IsA("Accessory") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("BodyColors") then
			d:Destroy()
		end
	end
	local skinC = Outfit.Skin[look.skin]
	local top, pants = Outfit.Cloth[look.topColor], Outfit.Cloth[look.pantsColor]
	local hairC = Outfit.HairColor[look.hairColor].c
	local H = P.Head
	local f = Instance.new("Folder")
	f.Name = "NimbaraLook"

	-- body: skin, shirt and trousers; the cut decides which parts show skin
	local sleeves = if look.top == "Longsleeve" or look.top == "Hoodie" then "long" elseif look.top == "Tank" then "none" else "short"
	paint(char, { "Head", "LeftHand", "RightHand" }, skinC)
	paint(char, { "UpperTorso" }, top.c, top.material)
	paint(char, { "LeftUpperArm", "RightUpperArm" }, if sleeves == "none" then skinC else top.c, if sleeves == "none" then nil else top.material)
	paint(char, { "LeftLowerArm", "RightLowerArm" }, if sleeves == "long" then top.c else skinC, if sleeves == "long" then top.material else nil)
	paint(char, { "LowerTorso", "LeftUpperLeg", "RightUpperLeg" }, pants.c, pants.material)
	paint(char, { "LeftLowerLeg", "RightLowerLeg" }, if look.pants == "Shorts" then skinC else pants.c, if look.pants == "Shorts" then nil else pants.material)
	paint(char, { "LeftFoot", "RightFoot" }, INK:Lerp(Color3.new(1, 1, 1), 0.12))

	local decal = H:FindFirstChildOfClass("Decal")
	if decal then
		decal.Transparency = 1
	end
	face(f, H, look.face)

	-- hair: one colour of blocks
	local hs = look.hair
	if hs ~= "Bald" then
		block(f, H, CFrame.new(0, 0.52, 0.05), Vector3.new(1.3, 0.3, 1.3), hairC)
		block(f, H, CFrame.new(0, if hs == "Long" then -0.25 else 0.1, 0.55), Vector3.new(1.3, if hs == "Long" then 1.6 else 0.9, 0.24), hairC)
		for _, s in { -1, 1 } do
			block(f, H, CFrame.new(0.6 * s, if hs == "Long" then -0.1 else 0.25, 0.1), Vector3.new(0.12, if hs == "Long" then 1.0 else 0.55, 1.1), hairC)
		end
		if hs == "Tall" then
			block(f, H, CFrame.new(0, 0.82, 0.05), Vector3.new(1.1, 0.36, 1.1), hairC)
		elseif hs == "Side" then
			block(f, H, CFrame.new(-0.25, 0.42, -0.6), Vector3.new(0.75, 0.22, 0.14), hairC)
		elseif hs == "Spiky" then
			for i = -1, 1 do
				block(f, H, CFrame.new(i * 0.4, 0.78, 0.05 + math.abs(i) * 0.1) * CFrame.Angles(0, 0, -i * 0.35), Vector3.new(0.34, 0.42, 0.9), hairC)
			end
		end
	end

	-- a hood hangs down the back of a hoodie, in the shirt colour
	if look.top == "Hoodie" then
		block(f, P.UpperTorso, CFrame.new(0, 0.75, 0.42), Vector3.new(1.3, 0.5, 0.35), top.c, top.material)
	end
	if top.sparkle then
		local holder = block(f, P.UpperTorso, CFrame.new(), Vector3.new(1.9, 1.5, 0.9), top.c)
		holder.Transparency = 1
		sparkle(holder, ColorSequence.new(Color3.fromRGB(200, 210, 255)))
	end
	-- the Sky Patron's aurora cape
	if look.cape == "Aurora" then
		local c = block(f, P.UpperTorso, CFrame.new(0, -0.75, 0.6) * CFrame.Angles(0.08, 0, 0), Vector3.new(1.9, 3, 0.12), Color3.fromRGB(40, 60, 120), Enum.Material.Fabric)
		sparkle(c, ColorSequence.new(Color3.fromRGB(120, 255, 210), Color3.fromRGB(170, 120, 255)))
	end
	f.Parent = char
	return true
end

return Outfit
