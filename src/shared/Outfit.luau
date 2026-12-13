-- Nimbara's own player look. Characters spawn without the player's Roblox avatar (StarterPlayer
-- LoadCharacterAppearance is off), as the plain blocky R15 body. This module colours that body and
-- adds blocky pieces on top: a face (eyes, brows, mouth), hair, a hat, the cut of the top and the
-- trousers, shoes and a cape. Every piece is welded to the body part it follows, so the normal
-- animations still drive it. The Wardrobe in the Sky Plaza picks each style and colour.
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
Outfit.EyeColor = {
	{ name = "Brown", c = Color3.fromRGB(92, 56, 30) },
	{ name = "Hazel", c = Color3.fromRGB(128, 104, 52) },
	{ name = "Green", c = Color3.fromRGB(60, 130, 70) },
	{ name = "Blue", c = Color3.fromRGB(60, 112, 180) },
	{ name = "Grey", c = Color3.fromRGB(120, 130, 140) },
	{ name = "Amber", c = Color3.fromRGB(200, 136, 40) },
	{ name = "Violet", c = Color3.fromRGB(130, 80, 190), premium = true },
}
Outfit.Cloth = {
	{ name = "Linen", c = Color3.fromRGB(226, 216, 192) },
	{ name = "White", c = Color3.fromRGB(240, 240, 236) },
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
	{ name = "Leather", c = Color3.fromRGB(110, 72, 44) },
	{ name = "Gilded", c = Color3.fromRGB(212, 170, 72), premium = true, material = Enum.Material.Foil },
	{ name = "Starlit", c = Color3.fromRGB(30, 30, 70), premium = true, sparkle = true },
	{ name = "Ember", c = Color3.fromRGB(190, 70, 30), premium = true },
}

-- Styles. PatronOnly ones need the Sky Patron pass.
Outfit.Eyes = { "Round", "Wide", "Sleepy", "Fierce", "Dot" }
Outfit.Mouth = { "Smile", "Grin", "Flat", "Open" }
Outfit.Hair = { "Short", "Long", "Tall", "Side", "Bald" }
Outfit.Hat = { "None", "Cap", "Beanie", "Straw", "Wizard", "Crown" }
Outfit.Top = { "Tee", "Longsleeve", "Hoodie", "Jacket", "Tank" }
Outfit.Pants = { "Trousers", "Shorts", "Cargo" }
Outfit.Shoes = { "Sneakers", "Boots", "Bare" }
Outfit.Cape = { "None", "Cape", "Aurora" }
Outfit.PatronOnly = { Aurora = true, Crown = true }

Outfit.Default = {
	skin = 3,
	eyes = "Round", eyeColor = 1, mouth = "Smile",
	hair = "Short", hairColor = 2,
	hat = "None", hatColor = 5,
	top = "Tee", topColor = 3, trim = 2,
	pants = "Trousers", pantsColor = 4,
	shoes = "Sneakers", shoeColor = 2,
	cape = "None", capeColor = 5,
}

-- What each field accepts: a list index (colours) or one of the style names. The Wardrobe menu
-- lists them in this order.
Outfit.Order = {
	{ key = "skin", label = "Skin", list = Outfit.Skin },
	{ key = "eyes", label = "Eyes", names = Outfit.Eyes },
	{ key = "eyeColor", label = "Eye colour", list = Outfit.EyeColor },
	{ key = "mouth", label = "Mouth", names = Outfit.Mouth },
	{ key = "hair", label = "Hair", names = Outfit.Hair },
	{ key = "hairColor", label = "Hair colour", list = Outfit.HairColor },
	{ key = "hat", label = "Hat", names = Outfit.Hat },
	{ key = "hatColor", label = "Hat colour", list = Outfit.Cloth },
	{ key = "top", label = "Top", names = Outfit.Top },
	{ key = "topColor", label = "Top colour", list = Outfit.Cloth },
	{ key = "trim", label = "Trim colour", list = Outfit.Cloth },
	{ key = "pants", label = "Pants", names = Outfit.Pants },
	{ key = "pantsColor", label = "Pants colour", list = Outfit.Cloth },
	{ key = "shoes", label = "Shoes", names = Outfit.Shoes },
	{ key = "shoeColor", label = "Shoe colour", list = Outfit.Cloth },
	{ key = "cape", label = "Cape", names = Outfit.Cape },
	{ key = "capeColor", label = "Cape colour", list = Outfit.Cloth },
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

local function darker(c: Color3, t: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), t)
end

local BODY = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" }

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
	local top, trim = Outfit.Cloth[look.topColor], Outfit.Cloth[look.trim]
	local pants, shoe = Outfit.Cloth[look.pantsColor], Outfit.Cloth[look.shoeColor]
	local hairC = Outfit.HairColor[look.hairColor].c
	local H = P.Head
	local f = Instance.new("Folder")
	f.Name = "NimbaraLook"

	-- body colours: the cut of the top and trousers decides which parts show skin
	local sleeves = if look.top == "Longsleeve" or look.top == "Hoodie" or look.top == "Jacket" then "long" elseif look.top == "Tank" then "none" else "short"
	paint(char, { "Head", "LeftHand", "RightHand" }, skinC)
	paint(char, { "UpperTorso" }, top.c, top.material)
	paint(char, { "LeftUpperArm", "RightUpperArm" }, if sleeves == "none" then skinC else top.c, if sleeves == "none" then nil else top.material)
	paint(char, { "LeftLowerArm", "RightLowerArm" }, if sleeves == "long" then top.c else skinC, if sleeves == "long" then top.material else nil)
	paint(char, { "LowerTorso", "LeftUpperLeg", "RightUpperLeg" }, pants.c, pants.material)
	paint(char, { "LeftLowerLeg", "RightLowerLeg" }, if look.pants == "Shorts" then skinC else pants.c, if look.pants == "Shorts" then nil else pants.material)
	paint(char, { "LeftFoot", "RightFoot" }, if look.shoes == "Bare" then skinC else shoe.c, if look.shoes == "Bare" then nil else shoe.material)

	-- Face: block eyes, brows and mouth on the front of the head (-Z)
	local face = H:FindFirstChildOfClass("Decal")
	if face then
		face.Transparency = 1
	end
	local Z = -0.6
	local eyeC = Outfit.EyeColor[look.eyeColor].c
	local white = Color3.fromRGB(248, 246, 242)
	local ink = Color3.fromRGB(24, 20, 20)
	for _, s in { -1, 1 } do
		local x = 0.22 * s
		local e = look.eyes
		if e == "Dot" then
			block(f, H, CFrame.new(x, 0.08, Z - 0.01), Vector3.new(0.1, 0.16, 0.03), ink)
		elseif e == "Sleepy" then
			block(f, H, CFrame.new(x, 0.05, Z - 0.005), Vector3.new(0.22, 0.1, 0.02), white)
			block(f, H, CFrame.new(x, 0.04, Z - 0.015), Vector3.new(0.12, 0.08, 0.02), eyeC)
			block(f, H, CFrame.new(x, 0.11, Z - 0.02), Vector3.new(0.26, 0.05, 0.02), darker(skinC, 0.25))
		else
			local h = if e == "Wide" then 0.26 else 0.2
			block(f, H, CFrame.new(x, 0.08, Z - 0.005), Vector3.new(0.2, h, 0.02), white)
			block(f, H, CFrame.new(x + 0.02 * s, 0.07, Z - 0.015), Vector3.new(0.12, h * 0.7, 0.02), eyeC)
			block(f, H, CFrame.new(x + 0.02 * s, 0.07, Z - 0.025), Vector3.new(0.06, h * 0.35, 0.02), ink)
			block(f, H, CFrame.new(x + 0.05 * s, 0.11, Z - 0.03), Vector3.new(0.03, 0.03, 0.01), Color3.new(1, 1, 1))
		end
		-- brows
		local tilt = if e == "Fierce" then 0.35 * s elseif e == "Sleepy" then -0.1 * s else 0
		block(f, H, CFrame.new(x, 0.27, Z - 0.01) * CFrame.Angles(0, 0, tilt), Vector3.new(0.24, 0.05, 0.02), darker(hairC, 0.1))
	end
	local lip = darker(skinC:Lerp(Color3.fromRGB(150, 50, 50), 0.4), 0.3)
	local m = look.mouth
	if m == "Flat" then
		block(f, H, CFrame.new(0, -0.25, Z - 0.01), Vector3.new(0.26, 0.04, 0.02), lip)
	elseif m == "Open" then
		block(f, H, CFrame.new(0, -0.26, Z - 0.01), Vector3.new(0.18, 0.12, 0.02), Color3.fromRGB(80, 30, 34))
	else
		block(f, H, CFrame.new(0, -0.27, Z - 0.01), Vector3.new(0.26, 0.05, 0.02), lip)
		for _, s in { -1, 1 } do
			block(f, H, CFrame.new(0.15 * s, -0.24, Z - 0.01) * CFrame.Angles(0, 0, 0.5 * s), Vector3.new(0.08, 0.04, 0.02), lip)
		end
		if m == "Grin" then
			block(f, H, CFrame.new(0, -0.235, Z - 0.012), Vector3.new(0.22, 0.04, 0.02), white)
		end
	end

	-- Hair
	local hs = look.hair
	local hat = look.hat
	if hs ~= "Bald" then
		if hat == "None" or hat == "Crown" then
			block(f, H, CFrame.new(0, 0.52, 0.05), Vector3.new(1.3, 0.3, 1.3), hairC)
		end
		if hs == "Long" then
			block(f, H, CFrame.new(0, -0.25, 0.55), Vector3.new(1.3, 1.6, 0.24), hairC)
		else
			block(f, H, CFrame.new(0, 0.1, 0.55), Vector3.new(1.3, 0.9, 0.24), hairC)
		end
		for _, s in { -1, 1 } do
			block(f, H, CFrame.new(0.6 * s, if hs == "Long" then -0.1 else 0.25, 0.1), Vector3.new(0.12, if hs == "Long" then 1.0 else 0.55, 1.1), hairC)
		end
		if hs == "Tall" and (hat == "None" or hat == "Crown") then
			block(f, H, CFrame.new(0, 0.82, 0.05), Vector3.new(1.1, 0.36, 1.1), hairC)
		elseif hs == "Side" then
			block(f, H, CFrame.new(-0.25, 0.42, -0.6), Vector3.new(0.75, 0.22, 0.14), hairC) -- swept fringe
		end
	end

	-- Hat
	local hatE = Outfit.Cloth[look.hatColor]
	local hatC = hatE.c
	if hat == "Cap" then
		block(f, H, CFrame.new(0, 0.58, 0.02), Vector3.new(1.34, 0.36, 1.34), hatC, hatE.material)
		block(f, H, CFrame.new(0, 0.44, -0.85), Vector3.new(1.0, 0.08, 0.5), darker(hatC, 0.15), hatE.material) -- brim
	elseif hat == "Beanie" then
		block(f, H, CFrame.new(0, 0.6, 0.02), Vector3.new(1.34, 0.46, 1.34), hatC, Enum.Material.Fabric)
		block(f, H, CFrame.new(0, 0.38, 0.02), Vector3.new(1.38, 0.14, 1.38), darker(hatC, 0.2), Enum.Material.Fabric)
		block(f, H, CFrame.new(0, 0.9, 0.02), Vector3.new(0.3, 0.2, 0.3), Outfit.Cloth[look.trim].c, Enum.Material.Fabric) -- bobble
	elseif hat == "Straw" then
		block(f, H, CFrame.new(0, 0.62, 0.02), Vector3.new(1.3, 0.4, 1.3), Color3.fromRGB(222, 190, 120), Enum.Material.Fabric)
		block(f, H, CFrame.new(0, 0.45, 0.02), Vector3.new(2.2, 0.08, 2.2), Color3.fromRGB(214, 182, 110), Enum.Material.Fabric)
		block(f, H, CFrame.new(0, 0.52, 0.02), Vector3.new(1.34, 0.1, 1.34), hatC, hatE.material) -- band
	elseif hat == "Wizard" then
		block(f, H, CFrame.new(0, 0.46, 0.02), Vector3.new(1.9, 0.08, 1.9), hatC, hatE.material)
		for i = 0, 3 do
			local w = 1.2 - i * 0.28
			block(f, H, CFrame.new(0, 0.62 + i * 0.3, 0.02 + i * 0.06) * CFrame.Angles(-0.06 * i, 0, 0), Vector3.new(w, 0.32, w), hatC, hatE.material)
		end
	elseif hat == "Crown" then
		local gold = Color3.fromRGB(230, 190, 80)
		block(f, H, CFrame.new(0, 0.72, 0.05), Vector3.new(1.0, 0.2, 1.0), gold, Enum.Material.Foil)
		for _, o in { Vector3.new(-0.4, 0, -0.4), Vector3.new(0.4, 0, -0.4), Vector3.new(-0.4, 0, 0.4), Vector3.new(0.4, 0, 0.4), Vector3.new(0, 0, -0.45) } do
			block(f, H, CFrame.new(o.X, 0.88, 0.05 + o.Z), Vector3.new(0.16, 0.2, 0.16), gold, Enum.Material.Foil)
		end
		block(f, H, CFrame.new(0, 0.74, -0.46), Vector3.new(0.14, 0.14, 0.04), Color3.fromRGB(80, 170, 255), Enum.Material.Glass)
	end

	-- Top details
	local UT = P.UpperTorso
	if look.top == "Hoodie" then
		block(f, UT, CFrame.new(0, 0.75, 0.42), Vector3.new(1.3, 0.5, 0.35), top.c, top.material) -- hood down the back
		block(f, UT, CFrame.new(0, -0.45, -0.51), Vector3.new(1.1, 0.4, 0.04), darker(top.c, 0.12), top.material) -- pocket
		for _, s in { -1, 1 } do
			block(f, UT, CFrame.new(0.18 * s, 0.35, -0.52), Vector3.new(0.05, 0.4, 0.03), trim.c)
		end
	elseif look.top == "Jacket" then
		block(f, UT, CFrame.new(0, 0, -0.51), Vector3.new(0.5, 1.6, 0.03), trim.c, trim.material) -- open front shows a shirt
		block(f, UT, CFrame.new(0, 0.72, 0), Vector3.new(1.3, 0.18, 1.06), darker(top.c, 0.1), top.material) -- collar
	elseif look.top == "Tee" or look.top == "Tank" then
		block(f, UT, CFrame.new(0, 0.62, -0.51), Vector3.new(0.5, 0.3, 0.03), skinC) -- neckline
		if look.top == "Tee" then
			block(f, UT, CFrame.new(0, 0.05, -0.515), Vector3.new(0.6, 0.5, 0.02), trim.c, trim.material) -- chest print
		end
	elseif look.top == "Longsleeve" then
		block(f, UT, CFrame.new(0, 0.62, -0.51), Vector3.new(0.4, 0.25, 0.03), skinC)
		for _, s in { "Left", "Right" } do
			block(f, P[s .. "LowerArm"], CFrame.new(0, -0.42, 0), Vector3.new(1.04, 0.16, 1.04), trim.c, trim.material) -- cuffs
		end
	end
	-- belt
	block(f, P.LowerTorso, CFrame.new(0, 0.12, 0), Vector3.new(2.04, 0.16, 1.04), Color3.fromRGB(70, 48, 32), Enum.Material.Leather)
	block(f, P.LowerTorso, CFrame.new(0, 0.12, -0.53), Vector3.new(0.24, 0.18, 0.04), Color3.fromRGB(200, 168, 96), Enum.Material.Metal)
	if look.pants == "Cargo" then
		for _, s in { "Left", "Right" } do
			local x = if s == "Left" then -0.52 else 0.52
			block(f, P[s .. "UpperLeg"], CFrame.new(x, -0.1, 0), Vector3.new(0.06, 0.5, 0.5), darker(pants.c, 0.12), pants.material)
		end
	elseif look.pants == "Shorts" then
		for _, s in { "Left", "Right" } do
			block(f, P[s .. "UpperLeg"], CFrame.new(0, -0.55, 0), Vector3.new(1.04, 0.12, 1.04), darker(pants.c, 0.12), pants.material) -- hem
		end
	end
	if look.shoes == "Boots" then
		for _, s in { "Left", "Right" } do
			block(f, P[s .. "LowerLeg"], CFrame.new(0, -0.3, 0), Vector3.new(1.04, 0.6, 1.04), shoe.c, shoe.material or Enum.Material.Leather)
			block(f, P[s .. "LowerLeg"], CFrame.new(0, 0.02, 0), Vector3.new(1.08, 0.12, 1.08), darker(shoe.c, 0.2), Enum.Material.Leather)
		end
	elseif look.shoes == "Sneakers" then
		for _, s in { "Left", "Right" } do
			block(f, P[s .. "Foot"], CFrame.new(0, -0.11, -0.04), Vector3.new(1.04, 0.1, 1.1), Color3.fromRGB(238, 236, 230)) -- white sole
		end
	end

	-- Cape
	if look.cape ~= "None" then
		local aurora = look.cape == "Aurora"
		local capeE = Outfit.Cloth[look.capeColor]
		local c = block(f, UT, CFrame.new(0, -0.75, 0.6) * CFrame.Angles(0.08, 0, 0), Vector3.new(1.9, 3, 0.12), if aurora then Color3.fromRGB(40, 60, 120) else capeE.c, Enum.Material.Fabric)
		block(f, UT, CFrame.new(0, 0.72, 0.1), Vector3.new(2.1, 0.18, 1.12), if aurora then Color3.fromRGB(60, 90, 160) else darker(capeE.c, 0.15), Enum.Material.Fabric)
		if aurora then
			sparkle(c, ColorSequence.new(Color3.fromRGB(120, 255, 210), Color3.fromRGB(170, 120, 255)))
		elseif capeE.sparkle then
			sparkle(c, ColorSequence.new(Color3.fromRGB(200, 210, 255)))
		end
	end
	if top.sparkle then
		local holder = block(f, UT, CFrame.new(), Vector3.new(1.9, 1.5, 0.9), top.c)
		holder.Transparency = 1
		sparkle(holder, ColorSequence.new(Color3.fromRGB(200, 210, 255)))
	end
	f.Parent = char
	return true
end

return Outfit
