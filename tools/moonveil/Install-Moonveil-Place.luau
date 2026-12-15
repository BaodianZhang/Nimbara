-- Install-Moonveil-Place: sets up the imported Moonveil island in the place (Studio Edit mode, run
-- once with execute_luau or the command bar). Adapted from the Moonveil package's Install-Moonveil.luau:
-- everything that patched scripts now lives in the repo (Moonveil, MoonveilWildlife, Combat,
-- DataService, Progress, Client, Sfx, MoonveilEvents, MoonveilBreeze, ThornwildMusic), so this only
-- touches instances: scale and placement, collisions, tree bases, bridge and tea-house walkways, the
-- grotto walls, mist, prompts, the village keeper, the crossing stations, and the creature templates
-- moved to ServerStorage.MoonveilCast.
-- Expects Workspace.MoonveilImport: the three region uploads merged into one model (node names kept).
assert(not game:GetService("RunService"):IsRunning(),"Use Edit mode")
local island=workspace:FindFirstChild("MoonveilImport")
assert(island and island:IsA("Model"),"Name imported model MoonveilImport")
assert(not workspace:FindFirstChild("MoonveilSanctuary"),"Moonveil already exists")
local west=island:FindFirstChild("WestDatum",true)
local east=island:FindFirstChild("EastDatum",true)
assert(west and east and west:IsA("BasePart") and east:IsA("BasePart"),"Keep GLB node names")
local diff=east.Position-west.Position
assert(diff.Magnitude>0 and diff.Unit.X>.995,"Preserve GLB axes or align east with +X")
local origin=Vector3.new(1480,184.954,-990.5)
local function byName(s) return assert(island:FindFirstChild(s,true),"Missing "..s) end
local lake=byName("Lake")
local north=byName("CaveInterior")
assert(north.Position.Z<lake.Position.Z and byName("PaleMoon").Position.Y>lake.Position.Y,"Preserve GLB axes and individual node names")
local n=0
for _,p in island:GetDescendants() do if p.Name:match("^Flora%d+_Stem") then n+=1 end end
assert(n==199,"Check import. Expected 199 flower patches")
local roster={
 {"01","Petalwolf",Vector3.new(59.5000,29.9920,309.4000),-0.5000,3.0233,"Surface"},
 {"05","Rootwarden",Vector3.new(15.3000,20.6577,251.6000),0.4500,4.1705,"Surface"},
 {"04","CamelliaMantis",Vector3.new(-238.0000,14.9989,-10.2000),0.5000,2.9744,"Surface"},
 {"16","Tidepin",Vector3.new(-147.9000,10.5599,-394.4000),0.0000,2.3992,"Cave"},
 {"09","Shardbat",Vector3.new(-161.5000,10.2841,-311.1000),0.3000,4.9886,"Cave"},
 {"17","BlushFox",Vector3.new(15.3000,34.0514,345.1000),-0.4500,1.2769,"Friendly"},
 {"18","Gardenback",Vector3.new(57.8000,12.7869,195.5000),-0.5500,1.4453,"Friendly"},
}
local parts={}
for _,p in island:GetDescendants() do
 local id=p.Name:match("^MV(%d%d)_")
 if id and p:IsA("MeshPart") then
  parts[id]=parts[id] or {}
  table.insert(parts[id],p)
 end
end
local expected={["01"]=14,["05"]=14,["04"]=11,["16"]=6,["09"]=9,["17"]=9,["18"]=20}
for id,n in expected do assert(parts[id] and #parts[id]==n,"Check import for MV"..id) end

local history=game:GetService("ChangeHistoryService")
local rec=history:TryBeginRecording("MoonveilPlace","Set up Moonveil Sanctuary") -- nil when Studio has a recording open (e.g. live editing); still installs
local ok,err=pcall(function()
 island:ScaleTo(island:GetScale()*340/diff.Magnitude)
 local center=(west.Position+east.Position)*.5+Vector3.yAxis*42.5
 island:PivotTo(island:GetPivot()+(origin-center))
 island.Name="MoonveilSanctuary"
 local function mist(p,tint,rate,speed,size,life,opacity)
  local e=Instance.new("ParticleEmitter")
  e.Name="Mist"
  e.Texture="rbxasset://textures/particles/smoke_main.dds"
  e.Color=ColorSequence.new(tint)
  e.LightInfluence=.15
  e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.35,1-opacity),NumberSequenceKeypoint.new(1,1)})
  e.Size=NumberSequence.new(size*.64,size)
  e.Speed=NumberRange.new(speed*.4,speed)
  e.Lifetime=NumberRange.new(life*.67,life)
  e.Rotation=NumberRange.new(0,360)
  e.RotSpeed=NumberRange.new(-8,8)
  e.SpreadAngle=Vector2.new(35,35)
  e.Rate=rate
  e.Parent=p
 end
 local function marker(label,pos)
  local p=Instance.new("Part")
  p.Name=label p.Anchored=true p.Transparency=1
  p.CanQuery=false p.CanCollide=false p.CanTouch=false
  p.Size=Vector3.one*.3 p.Position=origin+pos*1.7 p.Parent=island
  return p
 end
 for _,p in island:GetDescendants() do
  if not p:IsA("MeshPart") then continue end
  p.Anchored=true
  local name=p.Name
  local hard=name:match("^Pipes_Slate") or name:match("^Chimes_Slate") or name:match("^Belvedere%d_Slate") or name:match("^Belvedere%d_Mist") or name:match("^Ruin_Slate") or name:match("^Ruin_Mist") or name:match("^Beacon_Slate") or name:match("^Highland") or name:match("^Outcrop") or name:match("^CherryWood") or name:match("^Ledge")
  p.CanCollide=hard~=nil
  p.CanTouch=false
  p.CanQuery=p.CanCollide
  if name:match("^Flora") or name:match("^MeadowGrass") or name:match("^Starflower") then p.CastShadow=false end
  if name:match("_Light_") or name=="PaleMoon" or name=="LightOnWater" or name:match("_Light%d+$") or name:match("_Aqua%d+$") or name:match("_Lumen%d+$") or name:match("_Fire%d+$") then
   p.Material=Enum.Material.Neon
  end
  if name:match("^C%d_%d+_Aqua0") then
   local l=Instance.new("PointLight")
   l.Color=Color3.fromRGB(93,225,252) l.Brightness=1.25 l.Range=17 l.Parent=p
  end
  if name:match("^WaterVeil") then
   local foot=marker("Water mist",(p.Position-origin-Vector3.yAxis*(p.Size.Y*.45))/1.7+Vector3.zAxis*7)
   mist(foot,Color3.fromRGB(220,244,255),4,3,19,4,.29)
  end
 end
 -- Separate trunk bases keep branches from blocking the trail.
 for _,pos in {Vector3.new(-12.00,25.92,209.00),Vector3.new(26.00,24.91,206.00),Vector3.new(-49.00,38.44,140.00),Vector3.new(64.00,10.54,134.00),Vector3.new(-160.00,9.36,-80.00),Vector3.new(-124.70,23.11,-80.35),Vector3.new(-146.62,13.18,-32.32),Vector3.new(-144.45,12.83,-28.29),Vector3.new(-98.63,9.19,-96.52),Vector3.new(-159.73,14.36,65.85),Vector3.new(-99.11,7.44,-88.56),Vector3.new(-141.89,3.68,52.20),Vector3.new(-156.23,8.36,75.86),Vector3.new(-131.99,6.46,-58.52),Vector3.new(-13.64,27.04,223.00),Vector3.new(12.53,25.06,223.00),Vector3.new(-9.53,22.63,215.00),Vector3.new(11.15,22.81,215.00),Vector3.new(-6.54,22.18,208.00),Vector3.new(1.34,23.35,201.00),Vector3.new(27.02,21.12,201.00),Vector3.new(12.86,25.82,194.00),Vector3.new(36.65,19.33,194.00),Vector3.new(25.49,19.69,187.00),Vector3.new(44.96,17.95,187.00),Vector3.new(26.15,20.03,180.00),Vector3.new(48.34,16.44,180.00),Vector3.new(40.77,16.57,171.00),Vector3.new(6.54,18.42,165.00),Vector3.new(-1.75,15.29,158.00),Vector3.new(23.10,18.33,158.00),Vector3.new(-3.35,13.46,151.00),Vector3.new(17.91,15.52,151.00),Vector3.new(-4.32,14.78,144.00),Vector3.new(19.61,13.31,144.00),Vector3.new(17.96,9.41,130.00),Vector3.new(40.81,9.67,130.00),Vector3.new(48.90,7.64,123.00),Vector3.new(31.90,8.38,116.00),Vector3.new(55.42,9.03,116.00),Vector3.new(-16.00,46.88,190.00),Vector3.new(4.00,46.46,186.00),Vector3.new(16.00,34.70,184.00),Vector3.new(37.00,28.03,160.00),Vector3.new(-16.00,29.68,142.00),Vector3.new(-125.00,21.19,-104.00),Vector3.new(-60.27,25.21,118.30),Vector3.new(-129.69,1.94,74.72),Vector3.new(-139.91,1.18,62.63),Vector3.new(-148.62,8.01,49.68),Vector3.new(-155.72,17.54,36.02),Vector3.new(-161.14,23.29,21.80),Vector3.new(-164.82,23.79,7.17),Vector3.new(-166.72,20.44,-7.71),Vector3.new(-166.82,17.41,-22.68),Vector3.new(-165.11,10.87,-37.58),Vector3.new(-161.62,9.17,-52.24),Vector3.new(-156.39,6.99,-66.51),Vector3.new(-149.46,9.46,-80.24),Vector3.new(-140.92,14.95,-93.27),Vector3.new(-130.86,18.11,-105.47),Vector3.new(-119.38,9.41,-116.70),Vector3.new(67.00,14.37,98.00),Vector3.new(-83.00,5.90,103.00),Vector3.new(-128.00,30.82,-93.00),Vector3.new(-113.00,6.08,-141.00),Vector3.new(-71.00,12.11,-143.00),Vector3.new(153.00,15.07,45.00),Vector3.new(181.00,9.95,-35.00),Vector3.new(-160.00,12.64,71.00)} do
  local base=marker("Tree base",pos+Vector3.yAxis*1.6)
  base.Size=Vector3.new(1.65,3.8,1.65)*1.7
  base.CanQuery=true base.CanCollide=true
 end
 local keeper=Instance.new("Model")
 keeper.Name="VillageKeeper" keeper.Parent=island
 local function talk(p,label,verb)
  local hint=Instance.new("ProximityPrompt")
  hint.ActionText=verb hint.ObjectText=label hint.MaxActivationDistance=11
  hint.RequiresLineOfSight=false hint.HoldDuration=.25 hint.Parent=p
 end
 for _,p in island:GetDescendants() do
  if not p:IsA("MeshPart") then continue end
  if p.Name:match("^Keeper_") then
   p.Parent=keeper
   if p.Name:match("^Keeper_Jade") then talk(p,"Last lamplighter","Listen") end
  elseif p.Name:match("^Cellar_Slate") then
   p.Name="SealedCellar" p.CanCollide=true p.CanQuery=true
   talk(p,"Locked cellar","Inspect")
  elseif p.Name:match("^Sleeper_") then
   p.CanCollide=false p.CanQuery=false p.CanTouch=false
  end
 end
 local function solid(pos,size,yaw)
  local part=marker("Walkable",pos)
  part.Size=size*1.7 part.CFrame=part.CFrame*CFrame.Angles(0,yaw or 0,0)
  part.CanCollide=true part.CanQuery=true
 end
 for _,b in {Vector3.new(201,8,143),Vector3.new(-148,7,119)} do
  for i=-15,15 do
   solid(b+Vector3.new(i,1.34+1.4*(i/15)^2,0),Vector3.new(1.01,.32,5.2))
  end
  for _,side in {-1,1} do solid(b+Vector3.new(0,3,side*2.65),Vector3.new(29,3,.18)) end
 end
 for _,r in {{229,10.288,126,.14},{230,12.071,156,-.26},{251,11.195,138,.22},{249,13.277,171,-.22},{275,15.061,152,.12},{272,16.971,186,-.34}} do
  local f=CFrame.new(r[1],r[2],r[3])*CFrame.Angles(0,r[4],0)
  local function block(a,b,c,i,j,k) solid(f*Vector3.new(a,b,c),Vector3.new(i,j,k),r[4]) end
  block(0,0,0,16,.55,13) block(0,4,-5,14,8,.32)
  for _,i in {-1,1} do block(i*7,4,0,.35,8,10) block(i*4.75,4,5,4.5,8,.3) end
  for i=0,9 do block(0,-.29-i*.48,6.8+i*.83,5,.55,.91) end
 end
 local seat=Instance.new("Seat")
 seat.Name="Tea house bench" seat.Anchored=true seat.Transparency=1
 seat.Size=Vector3.new(4,.4,1.4)
 seat.CFrame=CFrame.new(origin+Vector3.new(229,11.1,131.31)*1.7)
 seat.Parent=island
 -- Keep the arch open. Invisible side rails follow the tunnel instead of a convex plug.
 for k=0,14 do
  local z=-158-k*8
  for _,sign in {-1,1} do
   local x=-90+5*math.sin((z+160)*.059)+sign*10
   local wall=marker("Grotto wall",Vector3.new(x,11,z))
   wall.Size=Vector3.new(1,12,8.4)*1.7
   wall.CanQuery=true wall.CanCollide=true
  end
 end
 for i=-4,4 do
  mist(marker("Lake haze",Vector3.new(32*i,4,-96+9*math.sin(i))),Color3.fromRGB(205,208,248),.87,1.3,90,12,.24)
 end
 -- Layered, local rose haze. Leave the rest of the world's weather alone.
 local banks={
  Vector3.new(-11,25,196),Vector3.new(24,24,196),Vector3.new(43,22,178),
  Vector3.new(22,20,162),Vector3.new(-1,16,151),Vector3.new(20,12,133),
  Vector3.new(57,13,119),Vector3.new(86,12,88),Vector3.new(-160,14,37),
  Vector3.new(-134,15,-87),Vector3.new(-90,10,-135)
 }
 for i,v in banks do
  local patch=marker("Blossom mist",v)
  patch.Size=Vector3.new(30,5,20)
  local tint=if i%2==0 then Color3.fromRGB(255,188,219) else Color3.fromRGB(227,178,224)
  mist(patch,tint,1.2,.68,44,10,.33)
  local smoke=patch:FindFirstChildOfClass("ParticleEmitter")
  smoke.Acceleration=Vector3.new(.094,.021,0)
  smoke.LightEmission=.12
 end
 for name,pos in {["Lunar Observatory"]=Vector3.new(272.1555,9.7866,76.9414),["Camellia Crossing"]=Vector3.new(-118.4088,18.033,231.0534)} do
  for i=0,14 do
   local step=marker("Crossing step",pos+Vector3.yAxis*(-4.7+i*.5))
   local diameter=(21-i*.51)*3.4
   step.Shape=Enum.PartType.Cylinder
   step.Size=Vector3.new(1.7,diameter,diameter)
   step.CFrame=step.CFrame*CFrame.Angles(0,0,math.pi/2)
   step.CanQuery=true step.CanCollide=true
  end
  local stop=marker(name,pos+Vector3.new(0,4.7,3.4))
  local prompt=Instance.new("ProximityPrompt")
  prompt.Name="Crossing" prompt.ObjectText=name prompt.ActionText="Discover / Travel"
  prompt.HoldDuration=.6 prompt.MaxActivationDistance=10 prompt.RequiresLineOfSight=false prompt.Parent=stop
 end
 local home=marker("Garden exit",Vector3.new(-3,22.9,215))
 local prompt=Instance.new("ProximityPrompt")
 prompt.Name="MoonveilHome" prompt.ActionText="Return home" prompt.ObjectText="Moonveil Sanctuary"
 prompt.RequiresLineOfSight=false prompt.HoldDuration=.4 prompt.MaxActivationDistance=7 prompt.Parent=home
 local cast=Instance.new("Folder")
 cast.Name="MoonveilCast"
 cast.Parent=game.ServerStorage
 for _,entry in roster do
  local id,kind,offset,yaw,height,region=table.unpack(entry)
  local m=Instance.new("Model")
  m.Name=kind
  m:SetAttribute("Height",height)
  m:SetAttribute("Region",region)
  local root=Instance.new("Part")
  local pos=origin+offset+Vector3.yAxis*height
  root.CFrame=CFrame.lookAt(pos,pos+Vector3.new(math.sin(yaw),0,math.cos(yaw)))
  root.Size=Vector3.one
  root.Name="Root"
  root.Transparency=1
  root.Anchored=true
  root.CanCollide=false root.CanTouch=false root.CanQuery=false
  root.Parent=m
  m.PrimaryPart=root
  for _,p in parts[id] do
   assert((p.Position-pos).Magnitude<18,"Check import axes for "..kind)
   p.Parent=m
   p.Massless=true
   local weld=Instance.new("WeldConstraint")
   weld.Part0=root weld.Part1=p weld.Parent=p
   p.Anchored=false
  end
  m.Parent=cast
 end
end)
if rec then history:FinishRecording(rec,if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel) end
if not ok then error(err) end
return "Moonveil placed"
