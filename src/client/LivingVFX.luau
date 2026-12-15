-- LivingVFX (from Codex's Moonveil-Living package): a hit signature for each sword, drawn on top of CombatFx's
-- impact. Merged selectively: the extra trail ribbon is off (the SlashMesh smear already draws the cut) and the
-- Cloudstone Blade is left to StarterBladeFX, so nothing is drawn twice.
local tween=game:GetService("TweenService")
local colors={
 StoneBlade={0xffffff,0xbde8ff},GlimmerBlade={0xffcff9,0x6dedff},
 ThornCleaver={0xcfff87,0x24ba85},StormBlade={0xf2ffff,0x578aff},Voidrend={0xe3aaff,0x5620b1}
}
local fx={}
local function shade(n) return Color3.fromHex(string.format("%06x",n)) end
function fx.trail(char,on)
 do return end -- off: the smear and the blade's own trail already cover this
 local w=char and char:FindFirstChild("Weapon")
 if not w or not w.PrimaryPart then return end
 local id=w:GetAttribute("Id")
 local pal=colors[id]
 if not pal then return end
 local blade=w.PrimaryPart
 local old=blade:FindFirstChild("MoonRibbon")
 if old then old.Enabled=on return end
 if not on then return end
 local src=blade:FindFirstChildOfClass("Trail")
 if not src or not src.Attachment0 or not src.Attachment1 then return end
 local ribbon=Instance.new("Trail")
 ribbon.Name="MoonRibbon"
 ribbon.Attachment0=src.Attachment0
 ribbon.Attachment1=src.Attachment1
 ribbon.Color=ColorSequence.new(shade(pal[1]),shade(pal[2]))
 ribbon.LightEmission=id=="Voidrend" and .16 or .84
 ribbon.Lifetime=id=="Voidrend" and .23 or .145
 ribbon.WidthScale=NumberSequence.new({NumberSequenceKeypoint.new(0,.84),NumberSequenceKeypoint.new(.4,.34),NumberSequenceKeypoint.new(1,0)})
 ribbon.Transparency=NumberSequence.new(.32,1)
 ribbon.Parent=blade
end
local active=0
local function streak(a,b,col,width,drift,life,leaf)
 if active>=72 then return end
 local p=Instance.new("Part")
 p.Name="Moonfilament"
 p.Anchored=true
 p.CanCollide=false
 p.CanTouch=false
 p.CanQuery=false
 p.CastShadow=false
 p.Color=col
 p.Material=Enum.Material.Neon
 if leaf then p.Shape=Enum.PartType.Ball end
 p.Size=Vector3.new(width,width*.52,(a-b).Magnitude)
 p.CFrame=CFrame.lookAt((a+b)*.5,b)
 p.Parent=workspace.CurrentCamera
 active+=1
 tween:Create(p,TweenInfo.new(life,Enum.EasingStyle.Quad),{CFrame=(p.CFrame+drift)*CFrame.Angles(0,leaf and 1.8 or 0,0),Transparency=1,Size=Vector3.new(.012,.012,p.Size.Z*.33)}):Play()
 task.delay(life,function() p:Destroy() active-=1 end)
end
function fx.hit(pos,player,heavy)
 local cam=workspace.CurrentCamera
 if not cam or (cam.CFrame.Position-pos).Magnitude>145 then return end
 local w=typeof(player)=="Instance" and player:IsA("Player") and player.Character and player.Character:FindFirstChild("Weapon")
 local id=w and w:GetAttribute("Id")
 local pal=colors[id]
 if not pal or id=="StoneBlade" then return end
 local basis=CFrame.new(pos)*cam.CFrame.Rotation*CFrame.Angles(0,0,math.random()*3)
 local count=heavy and 12 or 8
 for i=1,count do
  local angle=math.pi*2*i/count
  local u=basis:VectorToWorldSpace(Vector3.new(math.cos(angle),math.sin(angle),0))
  local v=basis.LookVector:Cross(u)
  local col=shade(pal[i%2+1])
  local k=(heavy and 1.55 or 1)
  if id=="StormBlade" then
   if i%2==0 then
    local start=pos
    for j=1,4 do
     local tip=pos+u*j*k*.85+v*(j%2==0 and .22 or -.22)
     streak(start,tip,shade(pal[j%2+1]),.095,u*.5,.16)
     start=tip
    end
   end
  elseif id=="Voidrend" then
   local point=pos+u*2.5*k
   streak(point,point+v*1.28-u*.48,col,.21,-u*2.48*k,.28)
  elseif id=="GlimmerBlade" then
   local point=pos+u*.6
   for _,sign in {-1,1} do
    streak(point,point+u*.84+v*.22*sign,Color3.fromHSV((.45+i*.06)%1,.42,1),.08,u*k*2.3,.26)
   end
  elseif id=="ThornCleaver" then
   streak(pos+u*.4,pos+u*1.24,col,.32,u*k*2.4+Vector3.yAxis*.72,.39,true)
  else
   streak(pos,pos+u*(i%2==0 and 2.7 or .9)*k,col,.092,u*1.5,.18)
  end
 end
end
return fx
