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
Outfit.Cape = { "None", "Aurora", "Mossweave", "Gloamwing" }
-- survival kit worn over the clothes (2026-12-25, the user: "make the character more survival looking"):
-- leather straps, wraps, a scarf, pouches and boots after the wanderer outfits of survival/action games
Outfit.Gear = { "Wanderer", "Ranger", "Light", "None" }
Outfit.PatronOnly = { Aurora = true }
-- found, not bought: each needs a secret (Config.Secrets) to be discovered
Outfit.SecretOnly = { Mossweave = "Ring", Gloamwing = "Gloam" }
-- what the Wardrobe says about a locked one (default: look for it on the Skills page)
Outfit.SecretHint = { Gloamwing = "Defeat a Gloam Mistling on the Mistling isle to unlock it." }

Outfit.Default = { skin = 3, face = "Smile", hair = "Short", hairColor = 2, top = "Tee", topColor = 4, pants = "Trousers", pantsColor = 10, cape = "None", gear = "Wanderer" }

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
	{ key = "cape", label = "Cape", names = Outfit.Cape },
	{ key = "gear", label = "Gear", names = Outfit.Gear },
}

-- Is this choice locked? Returns "premium", "patron", "secret" or nil.
function Outfit.lock(field, v): string?
	if field.list then
		local e = field.list[v]
		return if type(e) == "table" and e.premium then "premium" else nil
	end
	return if Outfit.PatronOnly[v] then "patron" elseif Outfit.SecretOnly[v] then "secret" else nil
end

-- perks: { premium, patron, secrets = { [id] = true } }
function Outfit.unlocked(field, v, perks): boolean
	local lock = Outfit.lock(field, v)
	if lock == "secret" then
		return perks.secrets ~= nil and perks.secrets[Outfit.SecretOnly[v]] == true
	end
	return lock == nil or perks[lock] == true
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
			if Outfit.unlocked(f, v, perks) then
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

-- The face: drawn on a fixed 120 x 120 canvas (a SurfaceGui on a clear plate on the front of the
-- head), so it stays crisp at any body scale. Rounded eyes with light glints, soft brows, blush and
-- a curved mouth; six styles.
local EYE = Color3.fromRGB(34, 26, 32)
local EYE_LOW = Color3.fromRGB(78, 56, 70)
local GLINT = Color3.fromRGB(255, 255, 255)
local BLUSH = Color3.fromRGB(255, 132, 140)
local MOUTH = Color3.fromRGB(60, 30, 34)

local function face(f: Folder, H: BasePart, style: string)
	local plate = block(f, H, CFrame.new(0, 0, -(H.Size.Z / 2 + 0.012)), Vector3.new(H.Size.X * 0.98, H.Size.Y * 0.98, 0.02), INK)
	plate.Name = "FacePlate"
	plate.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(120, 120)
	gui.LightInfluence = 1
	gui.ZOffset = 0.1
	gui.Parent = plate
	-- a shape: centre (cx, cy), size (w, h) in canvas pixels; r = corner roundness (0..1 of the short side)
	local function shape(parent: Instance, cx: number, cy: number, w: number, h: number, color: Color3?, r: number?, rot: number?, alpha: number?): Frame
		local fr = Instance.new("Frame")
		fr.AnchorPoint = Vector2.new(0.5, 0.5)
		fr.Position = UDim2.fromOffset(cx, cy)
		fr.Size = UDim2.fromOffset(w, h)
		fr.BorderSizePixel = 0
		fr.BackgroundColor3 = color or EYE
		fr.BackgroundTransparency = alpha or 0
		fr.Rotation = rot or 0
		if r and r > 0 then
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(r, 0)
			c.Parent = fr
		end
		fr.Parent = parent
		return fr
	end
	-- a curved line: the lower (smile) or upper (frown/closed lid) half of a ring
	local function arc(cx: number, cy: number, w: number, h: number, thick: number, upper: boolean?, rot: number?)
		local clip = Instance.new("Frame")
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.AnchorPoint = Vector2.new(0.5, if upper then 1 else 0)
		clip.Position = UDim2.fromOffset(cx, cy)
		clip.Size = UDim2.fromOffset(w + thick * 2, h / 2 + thick)
		clip.Rotation = rot or 0
		clip.Parent = gui
		local ring = Instance.new("Frame")
		ring.BackgroundTransparency = 1
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = if upper then UDim2.new(0.5, 0, 1, 0) else UDim2.new(0.5, 0, 0, 0)
		ring.Size = UDim2.fromOffset(w, h)
		ring.Parent = clip
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = ring
		local st = Instance.new("UIStroke")
		st.Thickness = thick
		st.Color = EYE
		st.Parent = ring
	end
	local function eye(cx: number, cy: number, w: number, h: number, glint: number)
		local e = shape(gui, cx, cy, w, h, EYE, 0.5)
		local g = Instance.new("UIGradient")
		g.Color = ColorSequence.new(EYE, EYE_LOW)
		g.Rotation = 90
		g.Parent = e
		shape(e, w * 0.34, h * 0.3, glint, glint, GLINT, 0.5)
		shape(e, w * 0.68, h * 0.72, glint * 0.45, glint * 0.45, GLINT, 0.5, 0, 0.25)
	end
	local EX, EY = 22, 58 -- eye spacing from the centre line, eye height
	for _, sd in { -1, 1 } do
		local x = 60 + EX * sd
		if style == "Happy" then
			arc(x, EY + 2, 18, 14, 3.5, true) -- ^ ^ eyes
		elseif style == "Sleepy" then
			arc(x, EY + 2, 18, 10, 3, false) -- closed lids
			shape(gui, x, EY - 9, 14, 3, EYE, 0.5, -8 * sd)
		elseif style == "Cool" then
			shape(gui, x, EY, 28, 16, Color3.fromRGB(26, 28, 40), 0.35) -- shades
			shape(gui, x - 6 * sd, EY - 3, 10, 3, Color3.fromRGB(140, 170, 220), 0.5, -20, 0.2)
		elseif style == "Wow" then
			eye(x, EY, 20, 24, 8)
			shape(gui, x, EY - 18, 14, 3, EYE, 0.5, 10 * sd)
		elseif style == "Calm" then
			local e = shape(gui, x, EY + 3, 16, 12, EYE, 0.5) -- relaxed, half-lidded
			shape(e, 5, 4, 4, 4, GLINT, 0.5)
			shape(gui, x, EY - 10, 15, 3, EYE, 0.5, 6 * sd)
		else -- Smile
			eye(x, EY, 15, 21, 6)
			shape(gui, x, EY - 17, 14, 3, EYE, 0.5, 8 * sd)
		end
		if style ~= "Cool" then
			shape(gui, 60 + 33 * sd, 76, 14, 7, BLUSH, 0.5, 0, 0.55)
		end
	end
	if style == "Cool" then
		shape(gui, 60, EY - 3, 14, 3, Color3.fromRGB(26, 28, 40), 0.5)
		arc(64, 80, 16, 8, 2.5, false, -10) -- a smirk
	elseif style == "Happy" then
		-- open grin: the lower half of a dark disc, with a tongue
		local clip = shape(gui, 60, 83, 24, 12, MOUTH, 0, 0, 1)
		clip.ClipsDescendants = true
		local m = shape(clip, 12, 0, 22, 22, MOUTH, 0.5)
		m.ClipsDescendants = true
		shape(m, 11, 19, 12, 9, Color3.fromRGB(230, 110, 120), 0.5)
	elseif style == "Wow" then
		local m = shape(gui, 60, 86, 12, 14, MOUTH, 0.5)
		shape(m, 6, 10, 7, 5, Color3.fromRGB(230, 110, 120), 0.5)
	elseif style == "Sleepy" then
		shape(gui, 60, 84, 8, 6, MOUTH, 0.5)
	elseif style == "Calm" then
		arc(60, 80, 14, 7, 2.5, false)
	else
		arc(60, 79, 20, 12, 3, false)
	end
end

-- survival gear: every piece sized from the body part it rides on, so it fits any body scale
local LEATHER = Color3.fromRGB(96, 64, 40)
local LEATHER_DK = Color3.fromRGB(58, 40, 28)
local LINEN = Color3.fromRGB(198, 184, 152)
local METAL = Color3.fromRGB(156, 146, 124)
local leatherMat = Enum.Material.Leather

local function round(f: Folder, bp: BasePart, localCF: CFrame, size: Vector3, color: Color3, material: Enum.Material?)
	-- a cylinder piece (its axis is the part's X): pouches, rolls, rings, rivets
	local p = block(f, bp, localCF, size, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function gear(f: Folder, P, style: string, scarfC: Color3)
	if style == "None" then
		return
	end
	local T, L = P.UpperTorso, P.LowerTorso
	local tx, ty, tz = T.Size.X, T.Size.Y, T.Size.Z
	-- belt: a leather band round the waist, a brass buckle, two rounded pouches with flaps on the hips
	block(f, L, CFrame.new(0, L.Size.Y * 0.1, 0), Vector3.new(L.Size.X + 0.08, math.max(0.22, L.Size.Y * 0.62), L.Size.Z + 0.08), LEATHER_DK, leatherMat)
	block(f, L, CFrame.new(0, L.Size.Y * 0.1, -(L.Size.Z / 2 + 0.05)), Vector3.new(0.3, 0.24, 0.05), METAL, Enum.Material.Metal)
	block(f, L, CFrame.new(0, L.Size.Y * 0.1, -(L.Size.Z / 2 + 0.075)), Vector3.new(0.16, 0.12, 0.03), LEATHER_DK, leatherMat)
	for _, sd in { -1, 1 } do
		local x = sd * (L.Size.X / 2 - 0.05)
		local pouch = round(f, L, CFrame.new(x + 0.06 * sd, -0.12, -0.12) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.48, 0.4, 0.4), LEATHER, leatherMat)
		pouch.Name = "Pouch"
		block(f, L, CFrame.new(x + 0.06 * sd, 0.1, -0.12), Vector3.new(0.42, 0.06, 0.44), LEATHER_DK, leatherMat) -- the flap
		round(f, L, CFrame.new(x + 0.06 * sd, 0.02, -0.34), Vector3.new(0.04, 0.07, 0.07), METAL, Enum.Material.Metal) -- stud
	end
	-- bandolier: a strap from the left shoulder to the right hip, front and back, three buckles on it
	if style ~= "Light" then
		local ang = math.rad(38)
		for _, face in { -1, 1 } do
			local z = face * (tz / 2 + 0.03)
			block(f, T, CFrame.new(0, -0.02, z) * CFrame.Angles(0, 0, ang * -face), Vector3.new(0.3, ty * 1.32, 0.05), LEATHER, leatherMat)
		end
		for i = -1, 1 do
			local d = i * 0.42
			block(f, T, CFrame.new(-d * math.sin(ang), d * math.cos(ang), -(tz / 2 + 0.06)) * CFrame.Angles(0, 0, ang), Vector3.new(0.2, 0.14, 0.04), METAL, Enum.Material.Metal)
		end
		-- a corked vial and a small knife sheath ride on the strap
		round(f, T, CFrame.new(0.35, 0.35, -(tz / 2 + 0.12)) * CFrame.Angles(0, 0, math.pi / 2 + ang), Vector3.new(0.34, 0.14, 0.14), Color3.fromRGB(120, 190, 170), Enum.Material.Glass)
		block(f, T, CFrame.new(-0.46, -0.52, -(tz / 2 + 0.09)) * CFrame.Angles(0, 0, ang), Vector3.new(0.14, 0.42, 0.08), LEATHER_DK, leatherMat)
	end
	-- scarf: a wrapped cowl round the neck and a tail blowing back over the left shoulder
	local cowl = round(f, T, CFrame.new(0, ty / 2 + 0.06, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.34, tz * 1.25, tz * 1.25), scarfC, Enum.Material.Fabric)
	cowl.Name = "Cowl"
	round(f, T, CFrame.new(0, ty / 2 - 0.08, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.16, tz * 1.32, tz * 1.32), scarfC:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Fabric)
	-- the scarf's two ends hang from the knot down the side of the chest the strap leaves open, the
	-- longer one behind, each a little wider at the hem, a darker fold line between them
	local zf = -(tz / 2 + 0.05)
	block(f, T, CFrame.new(tx * 0.2, ty * 0.38, zf - 0.02), Vector3.new(0.3, 0.22, 0.1), scarfC:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Fabric) -- the knot
	block(f, T, CFrame.new(tx * 0.24, ty * 0.14, zf) * CFrame.Angles(0, 0, -0.1), Vector3.new(0.26, ty * 0.46, 0.04), scarfC, Enum.Material.Fabric)
	block(f, T, CFrame.new(tx * 0.13, ty * 0.18, zf - 0.03) * CFrame.Angles(0, 0, 0.12), Vector3.new(0.24, ty * 0.36, 0.04), scarfC:Lerp(Color3.new(1, 1, 1), 0.08), Enum.Material.Fabric)
	block(f, T, CFrame.new(tx * 0.26, -ty * 0.09, zf - 0.005) * CFrame.Angles(0, 0, -0.1), Vector3.new(0.3, 0.06, 0.05), scarfC:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Fabric) -- hem
	-- wraps: two linen bands on each forearm, and shin wraps above the boots
	for _, side in { "Left", "Right" } do
		local A = P[side .. "LowerArm"]
		for k = 0, 1 do
			block(f, A, CFrame.new(0, -A.Size.Y * (0.18 + k * 0.2), 0) * CFrame.Angles(0, 0, (k == 0 and 0.08 or -0.08)), Vector3.new(A.Size.X + 0.06, 0.16, A.Size.Z + 0.06), LINEN, Enum.Material.Fabric)
		end
		local G = P[side .. "LowerLeg"]
		-- boot cuff with a strap and a buckle, and the boot itself in worn leather
		block(f, G, CFrame.new(0, -G.Size.Y * 0.28, 0), Vector3.new(G.Size.X + 0.08, G.Size.Y * 0.44, G.Size.Z + 0.08), LEATHER, leatherMat)
		block(f, G, CFrame.new(0, -G.Size.Y * 0.06, 0), Vector3.new(G.Size.X + 0.12, 0.1, G.Size.Z + 0.12), LEATHER_DK, leatherMat)
		block(f, G, CFrame.new((side == "Left" and -1 or 1) * (G.Size.X / 2 + 0.06), -G.Size.Y * 0.06, 0), Vector3.new(0.04, 0.12, 0.16), METAL, Enum.Material.Metal)
		if style ~= "Light" then
			for k = 0, 2 do
				block(f, G, CFrame.new(0, G.Size.Y * (0.32 - k * 0.12), 0) * CFrame.Angles(0, 0, (k % 2 == 0 and 0.12 or -0.12)), Vector3.new(G.Size.X + 0.05, 0.08, G.Size.Z + 0.05), LINEN, Enum.Material.Fabric)
			end
		end
		local Ft = P[side .. "Foot"]
		Ft.Color = LEATHER_DK
		Ft.Material = leatherMat
		block(f, Ft, CFrame.new(0, -Ft.Size.Y / 2 + 0.04, 0), Vector3.new(Ft.Size.X + 0.06, 0.08, Ft.Size.Z + 0.08), Color3.fromRGB(36, 28, 22), leatherMat) -- sole
	end
	-- a riveted leather guard on the left shoulder (the sword arm stays free)
	local S = P.LeftUpperArm
	-- two overlapping plates hugging the top of the arm, the lower one tilted out a little, a rivet each side
	local top = S.Size.Y / 2
	local pad = block(f, S, CFrame.new(-0.02, top - 0.06, 0) * CFrame.Angles(0, 0, 0.08), Vector3.new(S.Size.X + 0.12, 0.16, S.Size.Z + 0.12), LEATHER, leatherMat)
	pad.Name = "Pauldron"
	block(f, S, CFrame.new(-0.05, top - 0.24, 0) * CFrame.Angles(0, 0, 0.14), Vector3.new(S.Size.X + 0.1, 0.14, S.Size.Z + 0.1), LEATHER_DK, leatherMat)
	block(f, S, CFrame.new(-0.02, top + 0.01, 0) * CFrame.Angles(0, 0, 0.08), Vector3.new(S.Size.X + 0.14, 0.04, S.Size.Z + 0.14), LEATHER_DK, leatherMat) -- stitched rim
	for _, z in { -1, 1 } do
		round(f, S, CFrame.new(-0.05, top - 0.07, z * (S.Size.Z / 2 + 0.065)) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(0.03, 0.08, 0.08), METAL, Enum.Material.Metal)
	end
	if style == "Ranger" then
		-- a short hooded mantle over the shoulders and a bedroll across the lower back
		block(f, T, CFrame.new(0, ty * 0.36, 0.02), Vector3.new(tx + 0.22, ty * 0.34, tz + 0.2), scarfC:Lerp(LEATHER_DK, 0.45), Enum.Material.Fabric)
		-- the hood lies down behind the neck, two folds, its rim a shade darker
		local hoodC = scarfC:Lerp(LEATHER_DK, 0.45)
		block(f, T, CFrame.new(0, ty / 2 + 0.05, tz / 2 + 0.16) * CFrame.Angles(-0.25, 0, 0), Vector3.new(tx * 0.62, 0.55, 0.26), hoodC, Enum.Material.Fabric)
		block(f, T, CFrame.new(0, ty / 2 + 0.3, tz / 2 + 0.06) * CFrame.Angles(-0.55, 0, 0), Vector3.new(tx * 0.5, 0.3, 0.2), hoodC:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Fabric)
		round(f, L, CFrame.new(0, 0.05, L.Size.Z / 2 + 0.24), Vector3.new(L.Size.X * 0.95, 0.42, 0.42), Color3.fromRGB(104, 92, 70), Enum.Material.Fabric)
		for _, sd in { -1, 1 } do
			round(f, L, CFrame.new(sd * L.Size.X * 0.28, 0.05, L.Size.Z / 2 + 0.24), Vector3.new(0.08, 0.46, 0.46), LEATHER_DK, leatherMat)
		end
	else
		-- a satchel on the right hip, strap buckled
		block(f, L, CFrame.new(L.Size.X / 2 + 0.12, -0.3, 0.15), Vector3.new(0.22, 0.55, 0.6), LEATHER, leatherMat)
		block(f, L, CFrame.new(L.Size.X / 2 + 0.24, -0.12, 0.15), Vector3.new(0.04, 0.24, 0.62), LEATHER_DK, leatherMat)
		round(f, L, CFrame.new(L.Size.X / 2 + 0.27, -0.16, 0.15) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, 0), Vector3.new(0.03, 0.08, 0.08), METAL, Enum.Material.Metal)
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
	-- the default dynamic head paints its own smile into the mesh texture (and moves it with
	-- FaceControls): clear both so only the chosen face shows
	if H:IsA("MeshPart") and H.TextureID ~= "" then
		H.TextureID = ""
	end
	local fc = H:FindFirstChildOfClass("FaceControls")
	if fc then
		fc:Destroy()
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

	-- survival kit over the clothes; the scarf takes a muted version of the shirt colour
	gear(f, P, look.gear or "Wanderer", top.c:Lerp(Color3.fromRGB(128, 52, 46), 0.55))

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
	-- the Mossweave: a cape of living moss with leaves stitched in and fireflies drifting off it
	if look.cape == "Mossweave" then
		local moss = Color3.fromRGB(70, 110, 52)
		local c = block(f, P.UpperTorso, CFrame.new(0, -0.75, 0.6) * CFrame.Angles(0.08, 0, 0), Vector3.new(1.9, 3, 0.12), moss, Enum.Material.Grass)
		block(f, P.UpperTorso, CFrame.new(0, 0.62, 0.58), Vector3.new(2.1, 0.35, 0.3), Color3.fromRGB(96, 70, 44), Enum.Material.Wood)
		for k, o in { Vector3.new(-0.6, -0.3, 0.68), Vector3.new(0.5, -1.1, 0.68), Vector3.new(-0.3, -1.9, 0.68), Vector3.new(0.65, 0.3, 0.68) } do
			block(f, P.UpperTorso, CFrame.new(o) * CFrame.Angles(0, 0, k * 0.9), Vector3.new(0.45, 0.25, 0.05), Color3.fromRGB(120, 170, 70), Enum.Material.Grass)
		end
		sparkle(c, ColorSequence.new(Color3.fromRGB(210, 255, 140), Color3.fromRGB(255, 240, 150)))
	end
	-- the Gloamwing: a dusk-violet cape of overlapping plumes, edged in glowing violet
	if look.cape == "Gloamwing" then
		local dusk = Color3.fromRGB(58, 40, 92)
		local edge = Color3.fromRGB(160, 110, 255)
		local c = block(f, P.UpperTorso, CFrame.new(0, -0.8, 0.6) * CFrame.Angles(0.1, 0, 0), Vector3.new(1.8, 3.1, 0.1), dusk, Enum.Material.Fabric)
		for row = 0, 2 do
			for k = -1, 1 do
				local x = k * 0.62 + (row % 2) * 0.2 - 0.1
				local y = -0.2 - row * 0.95
				block(f, P.UpperTorso, CFrame.new(x, y, 0.67 + row * 0.02) * CFrame.Angles(0.1, 0, k * 0.12), Vector3.new(0.6, 1.1, 0.06), dusk:Lerp(edge, 0.12 + row * 0.08), Enum.Material.Fabric)
			end
		end
		block(f, P.UpperTorso, CFrame.new(0, -2.36, 0.74) * CFrame.Angles(0.1, 0, 0), Vector3.new(1.75, 0.12, 0.08), edge, Enum.Material.Neon)
		block(f, P.UpperTorso, CFrame.new(0, 0.62, 0.58), Vector3.new(2.05, 0.3, 0.28), Color3.fromRGB(40, 30, 60), Enum.Material.Fabric)
		sparkle(c, ColorSequence.new(Color3.fromRGB(190, 150, 255), Color3.fromRGB(120, 80, 220)))
	end
	f.Parent = char
	return true
end

return Outfit
