-- Player looks and Robux passes. Everyone wears Nimbara's own blocky look (shared Outfit) instead of
-- their Roblox avatar; the Wardrobe in the Sky Plaza changes it. Passes only unlock looks and the
-- Grow Lamp's longer offline growth: nothing that wins fights, and nothing random.
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Outfit = require(ReplicatedStorage.Nimbara.Outfit)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Wardrobe = {}
local owned: { [Player]: { [string]: boolean } } = {}

local function passDef(id: string)
	for _, p in Config.Passes do
		if p.id == id then
			return p
		end
	end
	return nil
end

local function checkOwned(player: Player, def): boolean
	if RunService:IsStudio() and workspace:GetAttribute("TestPasses") then
		return true
	end
	if def.gamePassId <= 0 then
		return false
	end
	local ok, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, def.gamePassId)
	return ok and has == true
end

function Wardrobe.owns(player: Player, id: string): boolean
	return (owned[player] or {})[id] == true
end

function Wardrobe.perks(player: Player)
	local data = DataService.get(player)
	return { premium = Wardrobe.owns(player, "WardrobePlus"), patron = Wardrobe.owns(player, "SkyPatron"), secrets = data and data.secrets or {} }
end

local function title(player: Player, char: Model)
	local head = char:FindFirstChild("Head")
	local old = head and head:FindFirstChild("PatronTitle")
	if old then
		old:Destroy()
	end
	local data = DataService.get(player)
	local patron = Wardrobe.owns(player, "SkyPatron")
	local cloud = data and data.secrets and data.secrets.Nest
	if not head or not (patron or cloud) then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "PatronTitle"
	bb.Size = UDim2.fromOffset(140, 22)
	bb.StudsOffset = Vector3.new(0, 2.6, 0)
	bb.MaxDistance = 60
	bb.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	t.TextScaled = true
	t.Text = if patron then "Sky Patron" else "Cloudwalker"
	t.TextColor3 = if patron then Color3.fromRGB(255, 214, 110) else Color3.fromRGB(196, 230, 255)
	t.TextStrokeTransparency = 0.4
	t.Parent = bb
	bb.Parent = head
end

function Wardrobe.applyTo(player: Player, char: Model?)
	char = char or player.Character
	local data = DataService.get(player)
	if not char or not data then
		return
	end
	-- the look is built for a full-size body: grow back for a moment, dress, then shrink again so
	-- the new pieces scale with the body
	local scale = char:GetScale()
	if math.abs(scale - 1) > 0.001 then
		char:ScaleTo(1)
	end
	Outfit.apply(char, data.look, Wardrobe.perks(player))
	title(player, char)
	if math.abs(scale - 1) > 0.001 then
		char:ScaleTo(scale)
	end
end

-- Wardrobe request: save and wear a new look. Locked choices quietly fall back to the default.
function Wardrobe.setLook(player: Player, look)
	local data = DataService.get(player)
	if type(look) ~= "table" then
		return false, "Bad look"
	end
	data.look = Outfit.sanitize(look, Wardrobe.perks(player))
	Wardrobe.applyTo(player)
	Progress.push(player)
	return true, data.look
end

-- Pass status for the Store menu: { id = owned }
function Wardrobe.passes(player: Player)
	return true, owned[player] or {}
end

local function refresh(player: Player)
	local set = {}
	for _, def in Config.Passes do
		set[def.id] = checkOwned(player, def)
		player:SetAttribute("Pass_" .. def.id, set[def.id])
	end
	owned[player] = set
	local data = DataService.get(player)
	if data then
		data.longGrow = set.GrowLamp == true
	end
end

-- Called while the player loads, before offline growth is worked out.
function Wardrobe.load(player: Player)
	refresh(player)
end

-- Movement set: Roblox's own free animation packs in place of the stiff classic one. The Rthro
-- idle and walk, and the Ninja run, jump and fall: a low forward-leaning sprint with the arms swept
-- back (the sword trails behind it), a tucked jump and a crouched fall. The Animate script reloads
-- a set whenever its AnimationId changes.
local MOVES = {
	idle = { Animation1 = 2510196951, Animation2 = 2510197257 },
	walk = { WalkAnim = 2510202577 },
	run = { RunAnim = 656118852 },
	jump = { JumpAnim = 656117878 },
	fall = { FallAnim = 656115606 },
	climb = { ClimbAnim = 2510192778 },
	swim = { Swim = 2510199791 },
	swimidle = { SwimIdle = 2510201162 },
}

local function moveSet(char: Model)
	local animate = char:WaitForChild("Animate", 10)
	if not animate then
		return
	end
	for set, anims in MOVES do
		local holder = animate:FindFirstChild(set)
		if holder then
			for name, id in anims do
				local a = holder:FindFirstChild(name)
				if a and a:IsA("Animation") then
					a.AnimationId = "rbxassetid://" .. id
				end
			end
		end
	end
end

function Wardrobe.onCharacter(player: Player, char: Model)
	char:WaitForChild("UpperTorso", 10)
	char:WaitForChild("Head", 10)
	Wardrobe.applyTo(player, char)
	moveSet(char)
	-- see Config.PlayerScale: a smaller you makes the whole world 1.7x bigger
	char:ScaleTo(Config.PlayerScale)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = Config.WalkSpeed
	end
end

function Wardrobe.init()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, bought)
		if not bought then
			return
		end
		for _, def in Config.Passes do
			if def.gamePassId == gamePassId then
				refresh(player)
				owned[player][def.id] = true
				player:SetAttribute("Pass_" .. def.id, true)
				if def.id == "GrowLamp" then
					DataService.get(player).longGrow = true
				end
				Wardrobe.applyTo(player)
				Progress.notify(player, "Thank you! " .. def.name .. " is now active.", "reward")
				Progress.push(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		owned[p] = nil
	end)
	-- Studio: flipping TestPasses re-checks everyone
	workspace:GetAttributeChangedSignal("TestPasses"):Connect(function()
		for _, p in Players:GetPlayers() do
			refresh(p)
			Wardrobe.applyTo(p)
		end
	end)
end

Wardrobe.passDef = passDef
return Wardrobe
