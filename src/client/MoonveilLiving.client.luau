local RS=game:GetService("ReplicatedStorage")
local art=RS:WaitForChild("MoonveilArt")
local data=require(art.Layout)
local rig=require(art.Motion)
local island=workspace:FindFirstChild("MoonveilSanctuary")
if not island then return end -- the old map is retired (its creatures and decor were placed on it)
local origin=Vector3.new(1480,184.954,-990.5)
local folder=Instance.new("Folder")
folder.Name="LocalMoonveil"
folder.Parent=workspace
local function vec(t) return Vector3.new(table.unpack(t)) end
local function spawnArt(id,cf,scale)
 local m=art[id]:Clone()
 if scale then m:ScaleTo(m:GetScale()*scale) end
 m:PivotTo(cf)
 m.Parent=folder
 return m
end
local function mist(parent,p,size,rate)
 local anchor=Instance.new("Part")
 anchor.Size=Vector3.one*.1
 anchor.Anchored=true
 anchor.Transparency=1
 anchor.CanQuery=false
 anchor.CanTouch=false
 anchor.CanCollide=false
 anchor.Position=p
 anchor.Parent=parent
 local e=Instance.new("ParticleEmitter")
 e.Texture="rbxasset://textures/particles/smoke_main.dds"
 e.Rate=rate
 e.Size=NumberSequence.new(size*.24,size)
 e.Lifetime=NumberRange.new(1.1,2)
 e.Speed=NumberRange.new(2,6)
 e.SpreadAngle=Vector2.new(40,40)
 e.Color=ColorSequence.new(Color3.fromRGB(174,221,255),Color3.fromRGB(252,230,255))
 e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.2,.58),NumberSequenceKeypoint.new(1,1)})
 e.Parent=anchor
 return e
end
local active,attacks,decor={},setmetatable({},{__mode="k"}),{}
local function release(m)
 local rec=active[m]
 if not rec then return end
 for p,value in rec.hidden do if p.Parent then p.LocalTransparencyModifier=value end end
 rec.skin:Destroy()
 active[m]=nil
end
local function pose(k,i)
 local p=k[i]
 return CFrame.new(p[1],p[2],p[3])*CFrame.Angles(p[4],p[5],p[6])
end
local function bind(m,id,root)
 if active[m] then return end
 local skin=spawnArt(id,CFrame.new(root and root.Position or origin))
 local rec={id=id,skin=skin,root=root,hidden={},last=root and root.Position or origin,now=0,speed=0,blend={},lift=0}
 if not root then
  rec.base=CFrame.new(origin+Vector3.new(-419.9,60.95,360.4))
  rec.mist={}
  rec.glow={}
  for _,p in skin:GetDescendants() do
   if p:IsA("MeshPart") and p.Name:find("_Ice") then table.insert(rec.glow,{p,p.Color}) end
  end
  for _,x in {-2.45,-2.15} do table.insert(rec.mist,mist(skin,rec.base.Position+Vector3.new(x,1.13,3.76)*9,7,0)) end
 end
 active[m]=rec
end
local function conceal(p,m)
 local rec=active[m]
 if rec and p:IsA("MeshPart") and not rec.hidden[p] and p.Name:match(rec.root and "^MV%d" or "^Sleeper_") then
  rec.hidden[p]=p.LocalTransparencyModifier
  p.LocalTransparencyModifier=1
 end
end
local function step(m,r,dt,t,eye)
 local root,id=r.root,r.id
 local base=r.base
 local clip="Sleep"
 local phase=t
 if root then
  if not root.Parent or not m:IsDescendantOf(workspace) or (root.Position-eye).Magnitude>205 then release(m) return end
  local pos=root.Position
  r.speed+=((pos-r.last).Magnitude/dt-r.speed)*math.min(1,dt*9)
  r.last=pos
  local dir=root.CFrame.LookVector*Vector3.new(1,0,1)
  if dir.Magnitude<.01 then dir=Vector3.zAxis end
  local height=tonumber(m:GetAttribute("Height")) or root.Size.Y*.5
  local flat=CFrame.lookAt(pos,pos-dir)
  local ground=pos.Y-height
  if t>(r.nextProbe or 0) then
   r.nextProbe=t+.16
   local params=RaycastParams.new()
   params.FilterDescendantsInstances={folder,m}
   params.RespectCanCollide=true
   params.IgnoreWater=true
   local rise=0
   local normal=Vector3.yAxis
   for _,offset in {Vector3.zero,flat.RightVector, -flat.RightVector,dir,-dir} do
    local hit=workspace:Raycast(Vector3.new(pos.X,ground+2,pos.Z)+offset*1.15,-Vector3.yAxis*4,params)
    if hit and hit.Normal.Y>.56 then
     if offset.Magnitude==0 and hit.Normal.Y>.82 and id~="Shardbat" then normal=hit.Normal end
     rise=math.max(rise,hit.Position.Y-ground+offset:Dot(normal)*1.15/normal.Y)
    end
   end
   r.normal=normal
   r.target=math.min(1.15,rise)
  end
  r.lift+=(r.target-r.lift)*math.min(dt*12,1)
  local up=(r.up or Vector3.yAxis):Lerp(r.normal,math.min(dt*10,1)).Unit
  r.up=up
  local foot=pos+Vector3.yAxis*(-height+r.lift)
  base=CFrame.lookAt(foot,foot-dir+up*dir:Dot(up),up)*CFrame.new(0,-data.bounds[id].ground+(id=="Shardbat" and 2.2 or 0),0)
  clip=r.speed>10 and "Run" or r.speed>1 and "Walk" or "Idle"
  local char=game.Players.LocalPlayer.Character
  local near=char and (char:GetPivot().Position-pos).Magnitude<14
  if near and clip=="Idle" and t%5<2 then clip="Notice" end
  local a=attacks[m]
  if a and rig[id].clips.Attack and t-a[1]<a[2] then
   clip="Attack"
   phase=(t-a[1])/a[2]*rig[id].clips.Attack.sec
  elseif r.clip~=clip then r.start=t end
  if clip~="Attack" then phase=t-(r.start or 0) end
  r.clip=clip
 else
  local cycle=(t%10.6)/10.6
  for _,e in r.mist do e.Rate=cycle>.49 and cycle<.69 and 13 or 0 end
  for _,v in r.glow do v[1].Color=v[2]:Lerp(Color3.new(1,1,1),.23+.2*math.sin(cycle*6.283)) end
 end
 local spec=rig[id]
 local motion=spec.clips[clip] or spec.clips.Idle
 local f=phase%motion.sec/motion.sec*24
 local i=math.floor(f)
 for group,pivot in spec.pivot do
  local keys=motion.keys[group]
  local target=keys and pose(keys,i+1):Lerp(pose(keys,(i+1)%24+1),f-i) or CFrame.identity
  local cf=(r.blend[group] or target):Lerp(target,math.min(1,dt*19))
  r.blend[group]=cf
  r.skin[group]:PivotTo(base*CFrame.new(vec(pivot))*cf)
 end
end
local function scenery(key,enabled,cf,scale)
 if enabled and not decor[key] then
  decor[key]=spawnArt(key:sub(1,5)=="Grove" and key:sub(1,6) or key,cf,scale)
  if key=="Foam" then for _,p in data.foam do mist(decor[key],origin+vec(p),12,21) end end
 elseif not enabled and decor[key] then decor[key]:Destroy() decor[key]=nil end
end
local trees,sleepers,candidates={},{},{}
local masked={}
local waterways={}
local function updateWater(p,key)
 if decor[key] then
  if masked[p]==nil then masked[p]=p.LocalTransparencyModifier end
  p.LocalTransparencyModifier=1
 elseif masked[p]~=nil then p.LocalTransparencyModifier=masked[p] masked[p]=nil end
end
local function streaks(key,m)
 local paths=key=="Foam" and data.drops or {data.currents[key]}
 for j,path in paths do
  for i=1,(key=="Foam" and 9 or 26) do
   local f=Instance.new("Part")
   f.Name="Glint"
   f.Shape=Enum.PartType.Ball
   f.Material=Enum.Material.Neon
   f.Color=Color3.fromRGB(196,251,255)
   f.Transparency=1
   f.Anchored=true
   f.CanCollide=false
   f.CanTouch=false
   f.CanQuery=false
   f.CastShadow=false
   f.Parent=m
   table.insert(waterways,{f,path,math.random(),math.random()*1.8-.9,key=="Foam"})
  end
 end
end
local function advance(t)
 for i=#waterways,1,-1 do
  local obj,path,seed,u,fall=table.unpack(waterways[i])
  if not obj.Parent then table.remove(waterways,i) continue end
  local a=(t*(fall and (.58+seed*.39) or .024)+seed)%1
  local point,dir
  if fall then
   local x,y,z,w,h,d,drift=table.unpack(path)
   point=Vector3.new(x+drift*a+u*w*(.48+.11*a*a+.028*math.sin(8*a+u*4)),y-h*a*a+.22*math.sin(u*7+a*4)+.15,z+d*a+.57*math.sin(u*5)+.21*math.sin(15*u+a*3)-u*u*1.35+.25)
   dir=Vector3.new(drift,-2*h*a,d)
  else
   local r=a*(#path-1)
   local k=math.floor(r)+1
   local start=vec(path[k])
   dir=vec(path[k+1])-start
   point=start+dir*(r%1)+dir:Cross(Vector3.yAxis).Unit*u*5.5
  end
  local world=origin+point*1.7
  obj.CFrame=CFrame.lookAt(world,world+dir)
  obj.Size=Vector3.new(.16,.09,fall and (1+4*a) or 2.3)
  obj.Transparency=1-.69*math.sin(a*math.pi)
 end
end

local oldWater={}
-- The island's own "Water mist" emitters sit at the old falls and stream heads; the new cascade and brooks bring their
-- own mist, so the old ones go quiet while the new water is shown (otherwise the two layers stack).
local oldMist={}
local mistKeys={Foam=Vector3.new(-26,0,-249),Brook0=Vector3.new(252,0,204),Brook1=Vector3.new(-208,0,196)}
local function index(p)
 if p:IsA("ParticleEmitter") and p.Parent and p.Parent.Name=="Water mist" and p.Parent:IsA("BasePart") and p:IsDescendantOf(island) then
  local rel=(p.Parent.Position-origin)*Vector3.new(1,0,1)
  for key,mid in mistKeys do
   if (rel-mid).Magnitude<(key=="Foam" and 90 or 170) then oldMist[p]={key,p.Enabled} break end
  end
 end
 if p:IsA("Model") and rig[p.Name] and p.Name~="MidnightDrake" then candidates[p]=true end
 if p:IsA("MeshPart") then
  if p:IsDescendantOf(island) then
   local id=p.Name:match("^Run([01])_")
   local key=id and ("Brook"..id) or (p.Name:match("^WaterVeil[016]$") and "Foam")
   if key then oldWater[p]=key updateWater(p,key) end
  end
  if (p.Name:match("^CherryWood") or p.Name:match("^Canopy")) and not p.CanCollide and p:IsDescendantOf(island) then
   for _,pt in data.hide do
    if (p.Position-origin-vec(pt)).Magnitude<.38 then
     masked[p]=p.LocalTransparencyModifier
     p.LocalTransparencyModifier=1
     break
    end
   end
  end
  if p.Name:match("^T[1-5]_%d+_Bark0$") then trees[p.Name]=p end
  if p.Name:match("^Sleeper_") then sleepers[p]=true end
 end
end
for _,p in workspace:GetDescendants() do index(p) end
local conn=workspace.DescendantAdded:Connect(index)
local removed=workspace.DescendantRemoving:Connect(function(p)
 if masked[p] then p.LocalTransparencyModifier=masked[p] masked[p]=nil end
 oldWater[p]=nil
 oldMist[p]=nil
 candidates[p]=nil
 sleepers[p]=nil
 if trees[p.Name]==p then trees[p.Name]=nil end
end)
local combat=RS:WaitForChild("Nimbara"):WaitForChild("Remotes"):WaitForChild("Combat")
local wind= combat.OnClientEvent:Connect(function(kind,m,duration)
 if kind=="windup" and typeof(m)=="Instance" then attacks[m]={os.clock(),math.clamp((tonumber(duration) or .5)/.62,.36,3)} end
end)
local nextScan=0
local nextFlow=0
local heartbeat=game:GetService("RunService").Heartbeat:Connect(function(dt)
 local camera=workspace.CurrentCamera
 if not camera then return end
 local eye=camera.CFrame.Position
 local t=os.clock()
 if t>nextFlow then nextFlow=t+1/30 advance(t) end
 if t>nextScan then
  nextScan=t+.48
  local rel=eye-origin
  local inRange=rel.Magnitude<1150
  local below=inRange and rel.Y<24
  for j=0,7 do scenery("Rim"..j,below,CFrame.new(origin)) end
  scenery("Keel",below and rel.Y<0,CFrame.new(origin))
  scenery("Reef",rel.Magnitude<235,CFrame.new(origin))
  for key,mid in {Foam=Vector3.new(0,0,-240),Brook0=Vector3.new(290,0,210),Brook1=Vector3.new(-223,0,188)} do
   local previous=decor[key]
   scenery(key,(rel-mid).Magnitude<425,CFrame.new(origin))
   if not previous and decor[key] then streaks(key,decor[key]) end
  end
  for p,key in oldWater do updateWater(p,key) end
  for e,rec in oldMist do e.Enabled=rec[2] and not decor[rec[1]] end
  local ranked={}
  for _,s in data.trees do
   local pos=origin+Vector3.new(s[2],s[3],s[4])
   local dist=(eye-pos).Magnitude
   if trees[s[1]] and (trees[s[1]].Position-pos).Magnitude<45 and dist<145 then table.insert(ranked,{s,dist}) end
  end
  table.sort(ranked,function(a,b) return a[2]<b[2] end)
  local keep={}
  for j=1,math.min(8,#ranked) do keep[ranked[j][1]]=true end
  for _,s in data.trees do
   scenery("Grove"..s[1]:sub(2,2)..s[1],keep[s],CFrame.new(origin+Vector3.new(s[2],s[3],s[4]))*CFrame.Angles(0,s[5],0),s[6])
  end
  if next(sleepers) and (rel-Vector3.new(-419.9,58,360.4)).Magnitude<345 then
   bind(island,"MidnightDrake",nil)
   for p in sleepers do conceal(p,island) end
  else release(island) end
  for m in candidates do
   local root=m.PrimaryPart
   if root and root.Name=="Root" and (root.Position-eye).Magnitude<175 and (root.Position-origin).Magnitude<1030 then
    local parts=m:GetDescendants()
    for _,p in parts do
     if p:IsA("MeshPart") and p.Name:match("^MV%d") then bind(m,m.Name,root) conceal(p,m) end
    end
   end
  end
 end
 for m,r in active do
  r.now+=dt
  if r.now>=1/30 then step(m,r,r.now,t,eye) r.now=0 end
 end
end)
script.Destroying:Connect(function()
 heartbeat:Disconnect()
 wind:Disconnect()
 conn:Disconnect()
 removed:Disconnect()
 for m in active do release(m) end
 for p,v in masked do p.LocalTransparencyModifier=v end
 for e,rec in oldMist do if e.Parent then e.Enabled=rec[2] end end
 folder:Destroy()
end)
