-- MoonveilEvents (Moonveil package): butterflies over the three meadows that scatter from you, petals
-- drifting down both rivers, the sleeping Midnight Drake breathing, the hanging bridges swaying, the
-- glades glowing at night, a warm dusk / violet night grade, and the day, night and cave music.
local Lighting=game:GetService("Lighting")
local player=game.Players.LocalPlayer
local sfx=require(script.Parent:WaitForChild("Sfx"))
local origin=Vector3.new(1480,184.954,-990.5)
local rivers={{Vector3.new(205.0,16.24,206.0),Vector3.new(203.832,15.648,202.182),Vector3.new(202.736,15.072,198.428),Vector3.new(201.724,14.514,194.74),Vector3.new(200.808,13.976,191.123),Vector3.new(200.0,13.459,187.576),Vector3.new(199.312,12.964,184.104),Vector3.new(198.756,12.493,180.708),Vector3.new(198.344,12.048,177.39),Vector3.new(198.088,11.63,174.154),Vector3.new(198.0,11.24,171.0),Vector3.new(198.084,10.879,167.98),Vector3.new(198.312,10.544,165.114),Vector3.new(198.648,10.23,162.363),Vector3.new(199.056,9.932,159.688),Vector3.new(199.5,9.646,157.049),Vector3.new(199.944,9.368,154.405),Vector3.new(200.352,9.093,151.718),Vector3.new(200.688,8.816,148.948),Vector3.new(200.916,8.533,146.056),Vector3.new(201.0,8.24,143.0),Vector3.new(200.852,7.94,139.686),Vector3.new(200.426,7.64,136.098),Vector3.new(199.747,7.34,132.314),Vector3.new(198.839,7.04,128.414),Vector3.new(197.728,6.74,124.476),Vector3.new(196.439,6.44,120.581),Vector3.new(194.997,6.14,116.806),Vector3.new(193.426,5.84,113.232),Vector3.new(191.752,5.54,109.937),Vector3.new(190.0,5.24,107.0),Vector3.new(187.684,4.934,104.443),Vector3.new(184.41,4.618,102.182),Vector3.new(180.338,4.297,100.134),Vector3.new(175.629,3.974,98.22),Vector3.new(170.443,3.654,96.358),Vector3.new(164.942,3.341,94.467),Vector3.new(159.287,3.039,92.467),Vector3.new(153.637,2.752,90.276),Vector3.new(148.155,2.484,87.814),Vector3.new(143.0,2.24,85.0),Vector3.new(138.035,2.012,81.761),Vector3.new(133.016,1.791,78.098),Vector3.new(127.944,1.577,74.04),Vector3.new(122.818,1.372,69.615),Vector3.new(117.641,1.176,64.854),Vector3.new(112.412,0.99,59.784),Vector3.new(107.133,0.814,54.434),Vector3.new(101.804,0.651,48.835),Vector3.new(96.426,0.499,43.013),Vector3.new(91.0,0.36,37.0)},{Vector3.new(-172.0,19.24,182.0),Vector3.new(-169.831,18.254,178.945),Vector3.new(-167.733,17.299,175.88),Vector3.new(-165.719,16.378,172.804),Vector3.new(-163.8,15.496,169.719),Vector3.new(-161.99,14.657,166.624),Vector3.new(-160.3,13.864,163.519),Vector3.new(-158.744,13.122,160.404),Vector3.new(-157.333,12.435,157.279),Vector3.new(-156.081,11.806,154.144),Vector3.new(-155.0,11.24,151.0),Vector3.new(-154.053,10.727,147.806),Vector3.new(-153.189,10.251,144.539),Vector3.new(-152.398,9.808,141.227),Vector3.new(-151.668,9.393,137.896),Vector3.new(-150.99,9.002,134.572),Vector3.new(-150.352,8.63,131.283),Vector3.new(-149.745,8.272,128.054),Vector3.new(-149.157,7.924,124.913),Vector3.new(-148.579,7.582,121.886),Vector3.new(-148.0,7.24,119.0),Vector3.new(-147.465,6.905,116.247),Vector3.new(-147.009,6.585,113.591),Vector3.new(-146.605,6.277,111.017),Vector3.new(-146.227,5.978,108.509),Vector3.new(-145.847,5.686,106.052),Vector3.new(-145.44,5.399,103.632),Vector3.new(-144.978,5.113,101.232),Vector3.new(-144.436,4.826,98.836),Vector3.new(-143.785,4.536,96.431),Vector3.new(-143.0,4.24,94.0),Vector3.new(-141.762,3.925,91.541),Vector3.new(-139.838,3.588,89.067),Vector3.new(-137.33,3.237,86.591),Vector3.new(-134.34,2.883,84.12),Vector3.new(-130.97,2.535,81.666),Vector3.new(-127.323,2.204,79.239),Vector3.new(-123.5,1.899,76.848),Vector3.new(-119.604,1.63,74.505),Vector3.new(-115.737,1.407,72.219),Vector3.new(-112.0,1.24,70.0),Vector3.new(-108.276,1.105,67.835),Vector3.new(-104.384,0.974,65.703),Vector3.new(-100.331,0.85,63.607),Vector3.new(-96.122,0.734,61.546),Vector3.new(-91.766,0.63,59.523),Vector3.new(-87.268,0.539,57.537),Vector3.new(-82.636,0.464,55.591),Vector3.new(-77.876,0.408,53.686),Vector3.new(-72.995,0.372,51.822),Vector3.new(-68.0,0.36,50.0)}}
local fields={Vector3.new(226,16,184),Vector3.new(-118,5.71,152),Vector3.new(86,19.94,235)}
local bridges={Vector3.new(201,8,143),Vector3.new(-148,7,119)}
local container=Instance.new("Folder")
container.Name="MoonveilMotion"
container.Parent=workspace
local tint=Instance.new("ColorCorrectionEffect")
tint.Name="MoonveilSky"
tint.Enabled=false
tint.Parent=Lighting
local wings,petals,parts={},{},{}
local white=Color3.new(1,1,1)
local function particle(color,size)
 local a=Instance.new("Part")
 a.Size=size a.Shape=Enum.PartType.Ball a.Color=color
 a.CanCollide=false a.CanQuery=false a.CanTouch=false a.CastShadow=false a.Anchored=true
 a.Material=Enum.Material.Neon a.Transparency=1 a.Parent=container
 return a
end
for i=1,30 do
 local col=Color3.fromHSV((.48+i*.143)%1,.5,1)
 wings[i]={particle(col,Vector3.new(.54,.062,.64)),particle(col,Vector3.new(.54,.062,.64))}
end
for i=1,68 do petals[i]=particle(Color3.fromRGB(255,166+i%4*17,210),Vector3.new(.37,.075,.56)) end
local function track(a)
 if not a:IsA("MeshPart") then return end
 local name=a.Name
 local span=name:match("^Span(%d)_")
 local sleep=name:match("^Sleeper_")
 local glow=name:match("^Glade") or name:match("^Lotus") or name:match("^Hamlet%d_Amber") or (name:match("^MV2_") and (name:find("_Paper") or name:find("_Amber")))
 if span or sleep or glow then
  parts[a]={cf=a.CFrame,mat=a.Material,span=span and tonumber(span)+1,sleep=sleep,glow=glow and not name:find("Fern") and not name:find("Teal")}
 end
end
local current,added,removed
local function clear()
 if not current then return end
 added:Disconnect() removed:Disconnect()
 for p,v in parts do if p.Parent then p.CFrame=v.cf p.Material=v.mat end end
 table.clear(parts)
 for _,a in container:GetChildren() do a.Transparency=1 end
 tint.Enabled=false sfx.moonZone(nil)
 current=nil
end
local ticked=0
local nextMusic=0
local newCentre=Vector3.new(1480,185,1000)
local playingNew,retryNew=false,0
game:GetService("RunService").Heartbeat:Connect(function(dt)
 ticked+=dt
 if ticked<.04 then return end
 ticked=0
 local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
 local island=workspace:FindFirstChild("MoonveilSanctuary")
 if current~=island then clear() end
 -- the rebuilt island (MoonveilNew, since 2026-12-25): MoonveilSky paints the grade there, so only its music
 local rebuilt=not island and workspace:FindFirstChild("MoonveilNew")
 local onRebuilt=rebuilt~=nil and root~=nil and ((root.Position-newCentre)*Vector3.new(1,0,1)).Magnitude<=470
 if onRebuilt~=playingNew or (onRebuilt and os.clock()>=retryNew) then
  playingNew=onRebuilt
  retryNew=os.clock()+.5 -- (a track still loading is skipped: ask again until it plays; repeats are free)
  sfx.moonZone(if onRebuilt then "MoonveilNight" else nil)
 end
 if not root or not island or (root.Position-origin).Magnitude>990 then clear() return end
 if not current then
  current=island
  added=island.DescendantAdded:Connect(track)
  removed=island.DescendantRemoving:Connect(function(p) parts[p]=nil end)
  for _,p in island:GetDescendants() do track(p) end
 end
 local pos=(root.Position-origin)/1.7
 local t=workspace:GetServerTimeNow()
 local h=Lighting.ClockTime
 local dusk=math.clamp(1-math.abs(h-17.65)/1.35,0,1)
 local night=math.clamp(math.min((h-19)%24,(5-h)%24),0,1)
 if h>5 and h<19 then night=0 end
 if t>=nextMusic then
  nextMusic=t+.15
  local axis=-90+5*math.sin((pos.Z+160)*.059)
  local cave=pos.Z<=-153 and pos.Z>=-281 and math.abs(pos.X-axis)<=10.5 and pos.Y>=3 and pos.Y<=23
  local zone=if cave then "Cave" elseif h>=6 and h<18 then "Day" else "Night"
  sfx.moonZone("Moonveil"..zone)
 end
 tint.Enabled=true
 tint.TintColor=white:Lerp(Color3.fromRGB(255,200,143),dusk):Lerp(Color3.fromRGB(202,173,255),night)
 tint.Saturation=.18*dusk-.07*night
 tint.Brightness=.055*dusk+.023*night
 for p,v in parts do
  if v.sleep then
   p.CFrame=v.cf+Vector3.yAxis*(.18*math.sin(t*.92))
  elseif v.span then
   local a=bridges[v.span]
   local near=math.clamp(1-(pos-a).Magnitude/22,0,1)
   p.CFrame=v.cf+Vector3.zAxis*(near*.17*math.sin(t*3.4))
  elseif v.glow then
   local mat=if night>.4 then Enum.Material.Neon else v.mat
   if p.Material~=mat then p.Material=mat end
  end
 end
 for i,pair in wings do
  local f=fields[1+i%3]
  local a=i*2.4+t*.29
  local q=f+Vector3.new(math.cos(a)*(4+i%9),2+math.sin(t*1.4+i),math.sin(a)*8)
  local diff=q-pos
  if diff.Magnitude>.001 and diff.Magnitude<6 then q+=diff.Unit*(6-diff.Magnitude)+Vector3.yAxis*2 end
  for j,p in pair do
   local side=j*2-3
   p.Transparency=if diff.Magnitude>.001 and diff.Magnitude<60 then .08 else 1
   if p.Transparency<1 then
    p.CFrame=CFrame.new(origin+q*1.7)*CFrame.Angles(0,-a,side*(.6+.54*math.sin(17*t+i)))*CFrame.new(side*.255,0,0)
   end
  end
 end
 for i,p in petals do
  local path=rivers[1+i%2]
  local u=(i*7.324+t*.72)%(#path-1)
  local n=math.floor(u)+1
  local q=path[n]:Lerp(path[n+1],u%1)+Vector3.xAxis*(3.4*math.sin(i*31+t*.21))
  p.Transparency=if (pos-q).Magnitude<65 then .08 else 1
  if p.Transparency<1 then p.CFrame=CFrame.new(origin+q*1.7)*CFrame.Angles(0,t+i,0) end
 end
end)
script.Destroying:Connect(function() clear() tint:Destroy() container:Destroy() end)

