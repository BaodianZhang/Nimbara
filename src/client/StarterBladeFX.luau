-- Cloudstone only. An ink rim, a cut of white light and broken pressure arcs.
-- (Codex's Pass 4, merged by Claude for task 008: the killing-blow seam follows the finishing cut's
-- rising diagonal, and every stroke stands aside for the full-screen combo finisher.)
local Players=game:GetService("Players")
local Tween=game:GetService("TweenService")
local debris=game:GetService("Debris")
local rng=Random.new()
local white=Color3.new(1,1,1)
local ink=Color3.fromRGB(22,27,42)
local pearl=Color3.fromRGB(215,232,255)
local FX={}
-- Movement snaps out quickly. Stroke thickness holds through contact.
local function taper(obj,t)
 Tween:Create(obj,TweenInfo.new(t*.81,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,0,false,t*.19),{Width0=0,Width1=0}):Play()
end
local function animate(obj,t,props)
 Tween:Create(obj,TweenInfo.new(t,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),props):Play()
end
function FX.burst(pos,heavy)
 local cam=workspace.CurrentCamera
 if not cam then return end
 local size=heavy and 1.35 or 1.16
 local pivot=Instance.new("Part")
 pivot.Name="CloudstoneImpact"
 pivot.Size=Vector3.one*.1
 pivot.Anchored=true
 pivot.Transparency=1
 pivot.CanCollide=false
 pivot.CanTouch=false
 pivot.CanQuery=false
 pivot.CFrame=CFrame.new(pos)*cam.CFrame.Rotation*CFrame.Angles(0,0,rng:NextNumber(-.65,.65))
 pivot.Parent=cam
 debris:AddItem(pivot,.41)
 local function cut(angle,start,finish,width,t,color,bend,depth)
  local dir=Vector3.new(math.cos(angle),math.sin(angle),0)*size
  local tangent=Vector3.new(-dir.Y,dir.X,0).Unit
  local function point(dist)
   local a=Instance.new("Attachment")
   a.Axis=tangent
   a.Position=dir*dist+Vector3.zAxis*depth
   a.Parent=pivot
   return a
  end
  local a,b=point(start),point(finish)
  local beam=Instance.new("Beam")
  beam.Attachment0=a
  beam.Attachment1=b
  beam.FaceCamera=true
  beam.Segments=bend==0 and 1 or 9
  beam.LightInfluence=0
  beam.LightEmission=color==ink and 0 or .65
  beam.Color=ColorSequence.new(color)
  beam.Width0=width*size
  beam.Width1=.005
  beam.CurveSize0=bend
  beam.CurveSize1=-bend*.55
  beam.Parent=pivot
  local travel=dir*(start>0 and 1.65 or .28)
  animate(a,t,{Position=a.Position:Lerp(b.Position,.76)+travel})
  animate(b,t,{Position=b.Position+travel})
  taper(beam,t)
  animate(beam,t,{CurveSize0=0,CurveSize1=0})
  debris:AddItem(beam,t)
 end
 for i=0,3 do
  local angle=i*math.pi/2
  local len=i%2==0 and 4.05 or 1.5
  cut(angle,0,len+.3,.66,.19,ink,0,0)
  cut(angle,0,len,.41,.175,white,0,.05)
 end
 -- A second, offset pair of brush strokes tears away after the contact frame.
 if heavy then
  task.delay(.055,function()
   if not pivot.Parent then return end
   for _,angle in {-.72,math.pi-.72} do
    cut(angle,.18,4.45,.5,.22,ink,.42,.1)
    cut(angle,.18,4.23,.29,.2,white,.42,.16)
    cut(angle+.085,1.2,4.55,.064,.25,pearl,.34,.19)
   end
  end)
 end
 for i=1,(heavy and 12 or 7) do
  local angle=(i+rng:NextNumber()*.6)*2.4
  local d=rng:NextNumber(.45,1.8)
  cut(angle,d,d+rng:NextNumber(.45,1.75),rng:NextNumber(.05,.18),rng:NextNumber(.18,.34),i%4==0 and ink or white,.14,.09)
 end
 -- Expanding, interrupted circular strokes, tangent handles follow the radius.
 for i=0,(heavy and 4 or 2) do
  local theta=i*2.094+(i>=3 and .72 or 0)
  local span=i>=3 and .92 or 1.69
  local radius=(i>=3 and 3.65 or 2.65)*size
  local duration=i>=3 and .34 or .26
  local function endPoint(angle)
   local v=Vector3.new(math.cos(angle),math.sin(angle)*.78,0)
   local a=Instance.new("Attachment")
   a.Axis=Vector3.new(-math.sin(angle),math.cos(angle)*.78,0).Unit
   a.Position=v*.38
   a.Parent=pivot
   animate(a,duration,{Position=v*radius})
   return a
  end
  local arc=Instance.new("Beam")
  arc.Attachment0=endPoint(theta)
  arc.Attachment1=endPoint(theta+span)
  arc.FaceCamera=true
  arc.Segments=14
  arc.Width0=i>=3 and .055 or .105
  arc.Width1=.01
  arc.LightEmission=.65
  arc.LightInfluence=0
  arc.Color=ColorSequence.new(white,pearl)
  arc.CurveSize0=.18
  arc.CurveSize1=.18
  arc.Parent=pivot
  local h=radius*1.22*math.tan(span/4)
  taper(arc,duration)
  animate(arc,duration,{CurveSize0=h,CurveSize1=h})
 end
end
-- A single rising seam releases two curved wakes. All positions are
-- captured at impact so the effect survives removal of the defeated mob.
local function finishCut(at,side,scale,lethal)
 local cam=workspace.CurrentCamera
 if not cam then return end
 local anchor=Instance.new("Part")
 anchor.Name="CloudstoneRelease"
 anchor.Size=Vector3.one*.1
 anchor.Anchored=true
 anchor.CanQuery=false
 anchor.CanTouch=false
 anchor.CanCollide=false
 anchor.Transparency=1
 anchor.CFrame=CFrame.new(at)*cam.CFrame.Rotation*CFrame.Angles(0,0,side*.61)
 anchor.Parent=cam
 debris:AddItem(anchor,.58)
 local function stroke(x,y,u,v,dx,dy,width,bend,color,z,duration)
  local function tip(i,j,sign)
   local a=Instance.new("Attachment")
   a.Position=Vector3.new(i*scale,j*scale,z)
   a.Axis=Vector3.yAxis
   a.Parent=anchor
   local destination=Vector3.new((i+dx+sign*.35)*scale,(j+dy)*scale,z)
   animate(a,duration,{Position=destination})
   return a
  end
  local beam=Instance.new("Beam")
  beam.Attachment0=tip(x,y,-1)
  beam.Attachment1=tip(u,v,1)
  beam.FaceCamera=true
  beam.LightInfluence=0
  beam.LightEmission=color==ink and 0 or .48
  beam.Color=ColorSequence.new(color)
  beam.Width0=width*scale
  beam.Width1=0
  beam.Segments=bend==0 and 1 or 12
  beam.CurveSize0=bend*scale
  beam.CurveSize1=-bend*scale
  beam.Parent=anchor
  taper(beam,duration)
  debris:AddItem(beam,duration)
 end
 -- Two tapered halves share a center. The ink extends beyond the white.
 for _,d in {-1,1} do
  stroke(0,0,d*5.3,0,0,0,.54,0,ink,0,.21)
  stroke(0,0,d*5.05,0,0,0,.33,0,white,.055,.19)
 end
 if not lethal then return end
 task.delay(.063,function()
  if not anchor.Parent then return end
  for _,d in {-1,1} do
   stroke(-3*d,.1*d,3.4*d,.1*d,0,d*1.27,.31,d*1.32,ink,.085,.31)
   stroke(-3*d,.1*d,3.25*d,.1*d,0,d*1.27,.19,d*1.32,white,.13,.29)
   stroke(-2.6*d,.2*d,2.7*d,.2*d,0,d*1.7,.065,d*1.54,pearl,.16,.37)
   for j=1,5 do
    local x=rng:NextNumber(-2,2)
    local y=d*rng:NextNumber(.1,.5)
    local drift=d*rng:NextNumber(1.25,3.15)
    stroke(x,y,x+.45,y+d*.42,x*.58,drift,rng:NextNumber(.06,.17),0,j%3==0 and ink or white,.18,rng:NextNumber(.24,.46))
   end
  end
 end)
end
local function watch(char,sfx)
 local function attach(w)
  if w.Name~="Weapon" or not w:IsA("Model") then return end
  for i=1,30 do
   if not w.Parent then return end
   if w.PrimaryPart and w:GetAttribute("Id") and w.PrimaryPart:FindFirstChildOfClass("Trail") then break end
   task.wait(.05)
  end
  if w:GetAttribute("Id")~="StoneBlade" or not w.PrimaryPart then return end
  local trail=w.PrimaryPart:FindFirstChildOfClass("Trail")
  if not trail then return end
  trail.Color=ColorSequence.new(white,pearl)
  trail.LightInfluence=0
  trail.LightEmission=.72
  trail.Lifetime=.145
  trail.Transparency=NumberSequence.new(.48,1)
  local last=0
  trail:GetPropertyChangedSignal("Enabled"):Connect(function()
   if trail.Enabled and os.clock()-last>.12 and w:GetAttribute("Id")=="StoneBlade" then
    last=os.clock()
    if script:GetAttribute("cloudAir") then sfx.play("cloudAir",w.PrimaryPart) end
   end
  end)
 end
 char.ChildAdded:Connect(attach)
 local w=char:FindFirstChild("Weapon")
 if w then task.spawn(attach,w) end
end
function FX.start(sfx)
 if FX.started then return end
 FX.started=true
 local function bind(p)
  p.CharacterAdded:Connect(function(c) watch(c,sfx) end)
  if p.Character then watch(p.Character,sfx) end
 end
 Players.PlayerAdded:Connect(bind)
 for _,p in Players:GetPlayers() do bind(p) end
 local combat=game.ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes"):WaitForChild("Combat")
 local fx=require(script.Parent.CombatFx)
 local last=-1
 local lastMine=-1
 local lastFinish=-1
 combat.OnClientEvent:Connect(function(kind,pos,_,target,p,heavy,remaining,maximum)
  if kind~="hit" or typeof(p)~="Instance" or not p:IsA("Player") then return end
  local w=p.Character and p.Character:FindFirstChild("Weapon")
  if not w or w:GetAttribute("Id")~="StoneBlade" then return end
  local cam=workspace.CurrentCamera
  if not cam or (cam.CFrame.Position-pos).Magnitude>75 then return end
  -- Optional trailing HP values are supplied only by the real mob hit event.
  local lethal=type(remaining)=="number" and remaining<=0
  local near=type(remaining)=="number" and type(maximum)=="number" and maximum>0 and remaining>0 and remaining<=maximum*.25
  heavy=heavy or lethal
  local gain=p==Players.LocalPlayer and 1 or .45
  local key=heavy and "cloudBreak" or "cloudSnap"
  if script:GetAttribute(key) then
   sfx.play(key,pos,gain)
  else
   task.delay(.028,function() sfx.play("bodyHit",pos,gain*(heavy and .68 or .4),heavy and .64 or .79) end)
  end
  if not fx.flashesOn() then return end
  -- the local combo finisher already gets the full-screen impact frame: don't stack strokes on it
  if fx.fullScreenFinisher and fx.fullScreenFinisher(p) then return end
  if target and target:IsA("Model") and target.PrimaryPart then pos=pos:Lerp(target.PrimaryPart.Position,.62) end
  local screen,visible=cam:WorldToViewportPoint(pos)
  if not visible or screen.Z<=1 then return end
  local now=os.clock()
  local release=lethal and p==Players.LocalPlayer and now-lastFinish>.42
  if p==Players.LocalPlayer then
   if not release and now-lastMine<.065 then return end
   lastMine=now
  elseif now-last<.12 or now-lastMine<.18 then return end
  last=now
  -- Bring the stroke onto the visible surface instead of burying it inside the mob.
  local radius=if target and target:IsA("Model") then tonumber(target:GetAttribute("Radius")) or 1 else 1
  local offset=math.min(radius*.72,1.7,screen.Z*.16)
  local at=pos+(cam.CFrame.Position-pos).Unit*offset
  if release or (near and not heavy and p==Players.LocalPlayer) then
   if release then lastFinish=now end
   local root=p.Character and p.Character.PrimaryPart
   -- the finishing cut rises from low left to high right as seen from behind; mirrored from the front
   local side=if root and root.CFrame.LookVector:Dot(cam.CFrame.LookVector)<0 then -1 else 1
   local scale=math.clamp(screen.Z/13,.55,1.12)
   finishCut(at,side,scale*(if release then 1 else .68),release)
  else
   FX.burst(at,heavy)
  end
 end)
end
return FX