-- MoonveilBreeze (Moonveil package): flower patches bend away from anyone walking through them and
-- spring back, petals blow off the cherry trees near you, and a rose distance fog (violet in the
-- grotto) replaces the Atmosphere on this client while you're on Moonveil. Render-only.
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local player=Players.LocalPlayer
local origin=Vector3.new(1480,184.954,-990.5)
local island,added,removed
local patches,stems,roots,active={},{},{},{}
-- Small petal pool follows local cherry trees only. No global weather changes.
local wind=Random.new(218)
local petals={}
local trees={}
local since=0
local function clearPetals()
 for _,v in petals do v.object:Destroy() end
 table.clear(petals)
 table.clear(trees)
end
local function petalStep(dt,root)
 since-=dt
 if since<=0 and #petals<38 then
  since=.19
  local candidates={}
  for part in trees do
   if part.Parent and (part.Position-root.Position).Magnitude<68 then table.insert(candidates,part) end
  end
  if #candidates>0 then
   local source=candidates[wind:NextInteger(1,#candidates)]
   local pos=source.Position+Vector3.new(wind:NextNumber(-6,6),wind:NextNumber(-2,3),wind:NextNumber(-5,5))
   local petal=Instance.new("Part")
   petal.Name="Windblown"
   petal.Size=Vector3.new(.135,.05,.249)
   petal.Anchored=true
   petal.Color=Color3.fromRGB(255,wind:NextInteger(161,216),221)
   petal.Shape=Enum.PartType.Ball
   petal.CanCollide=false
   petal.CanTouch=false
   petal.CanQuery=false
   petal.CastShadow=false
   petal.Position=pos
   petal.Parent=workspace
   table.insert(petals,{object=petal,age=0,pos=pos,phase=wind:NextNumber(0,6.28)})
  end
 end
 for i=#petals,1,-1 do
  local v=petals[i]
  v.age+=dt
  local a=v.age
  if a>7 then
   v.object:Destroy()
   table.remove(petals,i)
  else
   local q=v.pos+Vector3.new(1.34*a+math.sin(a*1.62+v.phase),-2.46*a,.8*math.sin(a*1.4+v.phase))
   v.object.CFrame=CFrame.new(q)*CFrame.Angles(2.3*a,v.phase,a*1.9)
   v.object.Transparency=math.clamp(math.max(1-3*a,a-6),0,1)
  end
 end
end


local function onAdd(p)
 if p:IsA("MeshPart") and (p.Name:match("^Canopy[012]") or p.Name:match("^T%d_%d+_Sea0")) then trees[p]=true end
 if not p:IsA("MeshPart") then return end
 local id=p.Name:match("^(Flora%d+)")
 if not id then return end
 local s=patches[id]
 if not s then
  s={rest={},v=Vector3.zero,x=Vector3.zero}
  patches[id]=s
 end
 s.rest[p]=p.CFrame
 if p.Name:find("Stem") then
  local cf=p.CFrame
  local h=p.Size
  local low=(math.abs(cf.RightVector.Y)*h.X+math.abs(cf.UpVector.Y)*h.Y+math.abs(cf.LookVector.Y)*h.Z)*.5
  s.foot=p.Position-Vector3.yAxis*low
  stems[id]=s
 end
end
local function restore(s)
 for p,c in s.rest do if p.Parent then p.CFrame=c end end
 s.v=Vector3.zero
 s.x=Vector3.zero
end
local function onRemove(p)
 trees[p]=nil
 local id=p.Name:match("^(Flora%d+)")
 if not id then return end
 local s=patches[id]
 if not s then return end
 s.rest[p]=nil
 if p.Name:find("Stem") then
  restore(s)
  stems[id]=nil
  active[id]=nil
 end
 if next(s.rest)==nil then patches[id]=nil end
end
-- Client-only fog while visiting Moonveil. Restore previous settings on exit.
local lighting=game:GetService("Lighting")
local saved=nil
local hidden={}
local depth=150
local rose=Color3.fromRGB(235,179,213)
local violet=Color3.fromRGB(143,134,195)
local function leaveFog()
 if not saved then return end
 lighting.FogStart=saved.start
 lighting.FogEnd=saved.finish
 lighting.FogColor=saved.tint
 for a in hidden do
  if not a.Parent and not lighting:FindFirstChildOfClass("Atmosphere") then
   pcall(function() a.Parent=lighting end)
  end
 end
 table.clear(hidden)
 saved=nil
end
local function mist(dt,root)
 local p=(root.Position-origin)/1.7
 local cave=math.clamp((-p.Z-148)/16,0,1)*math.clamp((26-math.abs(p.X+90))/10,0,1)*math.clamp((33-p.Y)/10,0,1)
 local shore=math.clamp((1.33-math.sqrt(((p.X-3)/135)^2+((p.Z+16)/123)^2))/.33,0,1)
 -- the package's 92..146 stud mist hid too much; about 1.6x further, still misty at a distance
 local goal=150+86*shore-45*cave
 if not saved then
  saved={start=lighting.FogStart,finish=lighting.FogEnd,tint=lighting.FogColor}
  depth=goal
 end
 -- An Atmosphere overrides distance fog. Pause it on this client only.
 local a=lighting:FindFirstChildOfClass("Atmosphere")
 if a then hidden[a]=true a.Parent=nil end
 depth+=(goal-depth)*(1-math.exp(-dt*3))
 lighting.FogStart=30
 lighting.FogEnd=depth
 lighting.FogColor=rose:Lerp(violet,cave)
end


local function clear()
 leaveFog()
 clearPetals()
 if added then added:Disconnect() removed:Disconnect() end
 for _,s in active do restore(s) end
 table.clear(active)
 table.clear(stems)
 table.clear(patches)
 island=nil
end
local elapsed,check,t=0,0,0
RunService.Heartbeat:Connect(function(dt)
 elapsed+=dt
 if elapsed<1/40 then return end
 dt=math.min(elapsed,.05)
 elapsed=0
 t+=dt
 local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
 if not root or (root.Position-origin).Magnitude>1050 then
  if island then clear() end
  return
 end
 if island and not island.Parent then clear() end
 if not island then
  island=workspace:FindFirstChild("MoonveilSanctuary")
  if not island then return end
  added=island.DescendantAdded:Connect(onAdd)
  removed=island.DescendantRemoving:Connect(onRemove)
  for _,p in island:GetDescendants() do onAdd(p) end
 end
 mist(dt,root)
 petalStep(dt,root)
 check-=dt
 if check<=0 then
  check=.11
  table.clear(roots)
  for _,p in Players:GetPlayers() do
   local r=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
   if r and (root.Position-r.Position).Magnitude<37 then table.insert(roots,r) end
  end
  for id,s in stems do
   if (root.Position-s.foot).Magnitude<30 then active[id]=s end
  end
 end
 for id,s in active do
  if (root.Position-s.foot).Magnitude>34 then
   restore(s)
   active[id]=nil
   continue
  end
  local f=Vector3.zero
  for _,r in roots do
   if not r.Parent then continue end
   local d=s.foot-r.Position
   if math.abs(d.Y)>3.8 then continue end
   local flat=d*Vector3.new(1,0,1)
   local distance=flat.Magnitude
   if distance<3.4 then
    local dir=flat/math.max(.14,distance)+r.AssemblyLinearVelocity*Vector3.new(.023,0,.023)
    f+=dir*(1-distance/3.4)^1.4
   end
  end
  if f.Magnitude>1 then f=f.Unit end
  local target=f*.93+Vector3.xAxis*(.055*math.sin(t*1.72+s.foot.X*.46+s.foot.Z*.21))
  s.v+=((target-s.x)*134-s.v*15)*dt
  s.x+=s.v*dt
  local pivot=CFrame.new(s.foot)*CFrame.Angles(s.x.Z,0,-s.x.X)*CFrame.new(-s.foot)
  for p,c in s.rest do if p.Parent then p.CFrame=pivot*c end end
 end
end)
script.Destroying:Connect(clear)

