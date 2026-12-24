-- MoonveilWonders (client): the living parts of a Moonveil island's wonders (task 021).
-- Koi ponds (KoiPond): built near the camera, removed far away; food and the golden koi come from the
-- server's "Wonders" remote.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local KoiPond = require(Nimbara:WaitForChild("KoiPond"))
local Remotes = Nimbara:WaitForChild("Remotes")

local camera = workspace.CurrentCamera
local NEAR, FAR = 230, 300 -- build koi inside NEAR, remove beyond FAR (studs from the camera)

local localFolder = Instance.new("Folder")
localFolder.Name = "LocalWonders"
localFolder.Parent = workspace

local ponds = {} -- [marker Part] = pond

local function watch(d: Instance)
	if d.Name == "KoiPond" and d:IsA("BasePart") and not ponds[d] then
		ponds[d] = KoiPond.new(d, localFolder)
	end
end
for _, d in workspace:GetDescendants() do
	watch(d)
end
workspace.DescendantAdded:Connect(watch)

Remotes:WaitForChild("Wonders").OnClientEvent:Connect(function(kind, a, b)
	local pond = ponds[a]
	if not (pond and pond.built) then
		return
	end
	if kind == "koiFeed" then
		KoiPond.feed(pond, b)
	elseif kind == "goldenKoi" then
		KoiPond.golden(pond)
	end
end)

local frame = 0
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 1 / 15)
	frame += 1
	local now = os.clock()
	local cam = camera.CFrame.Position
	for marker, pond in ponds do
		if not marker.Parent then
			pond.cleared = true
			KoiPond.clear(pond)
			ponds[marker] = nil
			continue
		end
		local d = (cam - pond.centre).Magnitude
		if d < NEAR and not pond.built and not pond.building then
			pond.cleared = false
			task.spawn(KoiPond.build, pond)
		elseif d > FAR and (pond.built or pond.building) then
			pond.cleared = true
			KoiPond.clear(pond)
		end
		if pond.built then
			KoiPond.step(pond, dt, now, cam, frame)
		end
	end
end)
