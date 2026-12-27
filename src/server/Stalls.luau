-- Traders' Row: player trading stalls at the Sky Plaza. Step onto the glowing mat in front of a
-- stall and its menu opens (step off and it closes): claim a free stall, then
-- put up to MaxListings lots from your bag on the counter at your own price. Anyone else in the
-- plaza can buy a whole lot for coins. Nothing is held in escrow: the goods stay in the seller's
-- bag until someone buys, and a lot the seller no longer has simply disappears from the counter.
-- A stall closes when its owner leaves the server or closes it. Coins only - never Robux.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Stalls = {}
local S = Config.Stalls
local Remotes
local stalls = {} -- [i] = { model, zone, mat, sign, board, owner, listings = { { item, n, price } } }

-- what the stall shows on its counter board and tells the clients (as attributes on the model)
local function publish(i: number)
	local st = stalls[i]
	local m = st.model
	local owner = st.owner
	m:SetAttribute("OwnerId", if owner then owner.UserId else 0)
	m:SetAttribute("OwnerName", if owner then owner.DisplayName else "")
	local list = {}
	for _, l in st.listings do
		table.insert(list, { l.item, l.n, l.price })
	end
	m:SetAttribute("Listings", HttpService:JSONEncode(list))
	st.sign.Text = if owner then string.upper(owner.DisplayName) .. "'S STALL" else "FREE STALL"
	-- the board over the counter: one line per lot
	local lines = {}
	for _, l in st.listings do
		local def = Config.Items[l.item]
		table.insert(lines, string.format('<font color="#%s">%s x%d</font>  %s c', def.color:ToHex(), def.name, l.n, l.price * l.n))
	end
	st.board.Text = if not owner then "Step on the mat to open your own stall" elseif #lines == 0 then "Setting up..." else table.concat(lines, "\n")
	st.mat.Text = if owner then "STEP IN TO BROWSE" else "STEP IN TO CLAIM"
	-- goods heaped on the counter in the colours of what is for sale
	for k, ball in st.goods do
		local l = st.listings[(k - 1) % S.MaxListings + 1]
		ball.Transparency = if l then 0 else 1
		if l then
			ball.Color = Config.Items[l.item].color
		end
	end
end

local function stallOf(player: Player): number?
	for i, st in stalls do
		if st.owner == player then
			return i
		end
	end
	return nil
end

local function close(i: number)
	local st = stalls[i]
	st.owner = nil
	st.listings = {}
	publish(i)
end

-- drops lots the seller no longer has enough of (sold at the market, crafted, eaten...)
local function prune(i: number)
	local st = stalls[i]
	local data = st.owner and DataService.get(st.owner)
	if not data then
		return
	end
	local changed = false
	for k = #st.listings, 1, -1 do
		local l = st.listings[k]
		if (data.inv[l.item] or 0) < l.n then
			table.remove(st.listings, k)
			changed = true
		end
	end
	if changed then
		publish(i)
	end
end

-- claims a free stall. The client opens the stall menus itself when you step onto a stall's mat;
-- the server only checks you really are standing near it.
function Stalls.claim(player: Player, i)
	local st = stalls[tonumber(i) or 0]
	if not st then
		return false, "That stall isn't here"
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - st.zone.Position).Magnitude > S.ClaimRange then
		return false, "Step onto the stall's mat first"
	end
	if st.owner == player then
		return true
	elseif st.owner then
		return false, st.owner.DisplayName .. " runs this stall"
	elseif stallOf(player) then
		return false, "You already run a stall on Traders' Row"
	end
	st.owner = player
	st.listings = {}
	publish(i)
	Progress.notify(player, "Your stall is open! Put goods on the counter and set your prices.", "reward")
	return true
end

-- put a lot on the counter (or change one already there for the same item)
function Stalls.list(player: Player, item, n, price)
	local i = stallOf(player)
	if not i then
		return false, "Claim a stall on Traders' Row first"
	end
	local def = type(item) == "string" and Config.Items[item]
	n, price = tonumber(n), tonumber(price)
	if not def or def.sell <= 0 or not n or not price then
		return false, "That can't be sold"
	end
	n, price = math.floor(n), math.floor(price)
	if n ~= n or price ~= price or n < 1 or n > S.MaxLot or price < 1 or price > S.MaxPrice then
		return false, "Pick an amount and price first"
	end
	local data = DataService.get(player)
	if (data.inv[item] or 0) < n then
		return false, "You don't have that many"
	end
	if def.weapon then
		-- a blade is never sold out of your hands: keep at least one, and not the one you hold
		local blades = 0
		for id, c in data.inv do
			local d = Config.Items[id]
			if d and d.weapon then
				blades += c
			end
		end
		if blades - n < 1 then
			return false, "That's your only blade - keep at least one"
		end
		if data.gear.weapon == item and (data.inv[item] or 0) - n < 1 then
			return false, "You're holding that blade - equip another one before selling it"
		end
	end
	local st = stalls[i]
	for _, l in st.listings do
		if l.item == item then
			l.n, l.price = n, price
			publish(i)
			return true
		end
	end
	if #st.listings >= S.MaxListings then
		return false, string.format("Your counter holds %d lots - take one down first", S.MaxListings)
	end
	table.insert(st.listings, { item = item, n = n, price = price })
	publish(i)
	return true
end

function Stalls.unlist(player: Player, item)
	local i = stallOf(player)
	if not i then
		return false
	end
	local st = stalls[i]
	for k, l in st.listings do
		if l.item == item then
			table.remove(st.listings, k)
			publish(i)
			return true
		end
	end
	return false
end

function Stalls.closeOwn(player: Player)
	local i = stallOf(player)
	if i then
		close(i)
		Progress.notify(player, "You closed your stall.", "info")
	end
	return true
end

-- buys a whole lot. The client sends what it saw (item, amount, unit price) so a seller can never
-- raise the price under a buyer's finger.
function Stalls.buy(player: Player, i, item, n, price)
	local st = stalls[tonumber(i) or 0]
	if not st or not st.owner then
		return false, "That stall has closed"
	end
	local seller = st.owner
	if seller == player then
		return false, "That's your own stall"
	end
	local lot, at
	for k, l in st.listings do
		if l.item == item then
			lot, at = l, k
		end
	end
	if not lot or lot.n ~= n or lot.price ~= price then
		return false, "That lot just changed - have another look"
	end
	local sdata, bdata = DataService.get(seller), DataService.get(player)
	if not sdata or not bdata then
		return false, "Try again in a moment"
	end
	if (sdata.inv[item] or 0) < lot.n then
		table.remove(st.listings, at)
		publish(i)
		return false, "The seller no longer has that"
	end
	local total = lot.n * lot.price
	if bdata.coins < total then
		return false, "Not enough coins"
	end
	local def = Config.Items[item]
	if not def.noBag and not def.weapon and not def.armor and Config.bagUsed(bdata.inv) + lot.n > Progress.bagSize(player) then
		return false, "Not enough room in your bag"
	end
	-- the trade itself: no yields between the checks above and these writes
	bdata.coins -= total
	sdata.coins += total
	sdata.inv[item] -= lot.n
	if sdata.inv[item] <= 0 then
		sdata.inv[item] = nil
		for slot, id in sdata.gear do
			if id == item then
				sdata.gear[slot] = "" -- sold the last one: unequip it
			end
		end
	end
	bdata.inv[item] = (bdata.inv[item] or 0) + lot.n
	table.remove(st.listings, at)
	publish(i)
	Progress.push(player)
	Progress.push(seller)
	Progress.challenge(seller, "sell", total)
	Progress.notify(player, string.format("Bought %d %s from %s for %s coins", lot.n, def.name, seller.DisplayName, total), "gain")
	Progress.notify(seller, string.format("%s bought your %d %s: +%s coins!", player.DisplayName, lot.n, def.name, total), "reward")
	Remotes.Hub:FireAllClients("stallSale", st.model.PrimaryPart.Position, def.color)
	return true
end

-- The walk-in zone: a glowing mat on the paving in front of the counter, outlined in the stall's
-- colour. Clients open the stall menu while they stand on it (see Client "Traders' Row").
local function buildZone(m: Model, cf: CFrame, color: Color3)
	local size = S.Zone
	local at = cf * CFrame.new(0, 0, -(1.1 + size.Y / 2 + 0.4))
	-- sit the mat on the real paving under it, not on the stall's own footing
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	-- the paving slopes a little in places: tilt the mat to the ground under its four corners so
	-- no edge hovers or sinks
	local function groundY(x: number, z: number): number
		local p = at:PointToWorldSpace(Vector3.new(x, 0, z))
		local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -14, 0), rp)
		return if hit then hit.Position.Y else at.Position.Y
	end
	local hx, hz = size.X * 0.45, size.Y * 0.45
	local lb, rb, lf, rf = groundY(-hx, hz), groundY(hx, hz), groundY(-hx, -hz), groundY(hx, -hz)
	local roll = math.atan(((rb + rf) - (lb + lf)) / 2 / (2 * hx))
	local pitch = -math.atan(((lb + rb) - (lf + rf)) / 2 / (2 * hz))
	at = (at - Vector3.new(0, at.Position.Y - (lb + rb + lf + rf) / 4, 0)) * CFrame.Angles(pitch, 0, roll)
	local base = { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	local zone = Models.part(m, {
		Name = "TradeZone", Size = Vector3.new(size.X, 0.1, size.Y), CFrame = at * CFrame.new(0, 0.08, 0),
		Material = Enum.Material.SmoothPlastic, Color = color, Transparency = 0.72,
	})
	for k, v in base do
		zone[k] = v
	end
	zone:SetAttribute("Stall", m:GetAttribute("Stall"))
	-- glowing border strips, pulsing softly so the mat catches the eye from across the plaza
	local edges = {
		{ Vector3.new(size.X + 0.3, 0.24, 0.3), CFrame.new(0, 0, -size.Y / 2) },
		{ Vector3.new(size.X + 0.3, 0.24, 0.3), CFrame.new(0, 0, size.Y / 2) },
		{ Vector3.new(0.3, 0.24, size.Y), CFrame.new(-size.X / 2, 0, 0) },
		{ Vector3.new(0.3, 0.24, size.Y), CFrame.new(size.X / 2, 0, 0) },
	}
	for _, e in edges do
		local strip = Models.part(m, { Name = "ZoneEdge", Size = e[1], CFrame = at * CFrame.new(0, 0.14, 0) * e[2], Material = Enum.Material.Neon, Color = color:Lerp(Color3.new(1, 1, 1), 0.25) })
		for k, v in base do
			strip[k] = v
		end
		TweenService:Create(strip, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.55 }):Play()
	end
	-- words painted on the mat, readable as you walk in from the fountain. A top-face SurfaceGui
	-- runs its text along the part's depth, so the words go on a clear sheet turned a quarter turn.
	local sheet = Models.part(m, { Name = "MatWords", Size = Vector3.new(size.Y, 0.05, size.X), CFrame = zone.CFrame * CFrame.new(0, 0.06, 0) * CFrame.Angles(0, math.rad(90), 0), Transparency = 1 })
	for k, v in base do
		sheet[k] = v
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0.4
	sg.Parent = sheet
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.FontFace = Font.fromEnum(Enum.Font.GothamBold)
	label.TextColor3 = Color3.fromRGB(255, 252, 240)
	label.TextTransparency = 0.15
	label.Text = "STEP IN TO CLAIM"
	label.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0.1, 0), UDim.new(0.1, 0), UDim.new(0.3, 0), UDim.new(0.3, 0)
	pad.Parent = label
	return zone, label
end

-- Builds the row of stalls (Hub calls this with one CFrame per stall, each facing the plaza).
function Stalls.build(folder: Instance, cfs: { CFrame })
	for i, cf in cfs do
		local m = Models.stall(folder, cf, {
			stripes = S.Stripes[(i - 1) % #S.Stripes + 1],
			sign = "FREE STALL",
			crates = false,
		})
		m.Name = "TraderStall" .. i
		m:SetAttribute("Stall", i)
		local sign = m:FindFirstChild("Sign", true):FindFirstChildWhichIsA("SurfaceGui"):FindFirstChildWhichIsA("TextLabel")
		-- a framed chalk board on the front of the counter lists what is for sale (below the goods,
		-- so it never hides them)
		local hang = Models.part(m, { Name = "Board", Size = Vector3.new(4.6, 1.8, 0.1), CFrame = cf * CFrame.new(0, 1.45, -1.27), Material = Enum.Material.Slate, Color = Color3.fromRGB(46, 52, 50), CanCollide = false })
		for _, e in { { 4.84, 0.12, 0, 0.96 }, { 4.84, 0.12, 0, -0.96 }, { 0.12, 2.04, 2.36, 0 }, { 0.12, 2.04, -2.36, 0 } } do
			Models.part(m, { Size = Vector3.new(e[1], e[2], 0.16), CFrame = hang.CFrame * CFrame.new(e[3], e[4], 0), Material = Enum.Material.Wood, Color = Color3.fromRGB(150, 106, 68), CanCollide = false, CastShadow = false })
		end
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.PixelsPerStud = 50
		sg.LightInfluence = 0.3
		sg.Parent = hang
		local board = Instance.new("TextLabel")
		board.Size = UDim2.fromScale(1, 1)
		board.BackgroundTransparency = 1
		board.RichText = true
		board.TextScaled = true
		board.TextWrapped = true
		board.FontFace = Font.fromEnum(Enum.Font.Gotham)
		board.TextColor3 = Color3.fromRGB(240, 238, 226)
		board.Parent = sg
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0.05, 0), UDim.new(0.05, 0), UDim.new(0.06, 0), UDim.new(0.06, 0)
		pad.Parent = board
		-- a little heap of goods per lot on the counter, coloured like what is for sale
		local goods = {}
		local grng = Random.new(i * 31)
		for k = 1, S.MaxListings do
			for _ = 1, 3 do
				local ball = Models.part(m, {
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * grng:NextNumber(0.45, 0.6),
					CFrame = cf * CFrame.new(-2.55 + (k - 1) * 1.7 + grng:NextNumber(-0.35, 0.35), 3.5, -0.3 + grng:NextNumber(-0.35, 0.35)),
					CanCollide = false,
					Transparency = 1,
				})
				table.insert(goods, ball)
			end
		end
		local zone, mat = buildZone(m, cf, S.Stripes[(i - 1) % #S.Stripes + 1][1])
		stalls[i] = { model = m, zone = zone, mat = mat, sign = sign, board = board, goods = goods, owner = nil, listings = {} }
		publish(i)
	end
end

function Stalls.init(remotes)
	Remotes = remotes
	Players.PlayerRemoving:Connect(function(p)
		local i = stallOf(p)
		if i then
			close(i)
		end
	end)
	-- check now and then that the goods on every counter are still in their seller's bag
	task.spawn(function()
		while true do
			task.wait(5)
			for i in stalls do
				prune(i)
			end
		end
	end)
end

return Stalls
