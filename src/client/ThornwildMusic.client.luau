-- ThornwildMusic (Moonveil package): the Thornwild's own day and night tracks while you're in it.
local pl=game.Players.LocalPlayer
local lighting=game:GetService("Lighting")
local sfx=require(script.Parent:WaitForChild("Sfx"))
local onWild=false
local function update()
 local wild=workspace:FindFirstChild("Thornwild")
 local root=pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
 local center=wild and wild:GetAttribute("Center")
 local radius=wild and wild:GetAttribute("Radius")
 if root and typeof(center)=="Vector3" and typeof(radius)=="number" then
  local delta=root.Position-center
  if math.abs(delta.Y)<150 and Vector2.new(delta.X,delta.Z).Magnitude<=radius+(if onWild then 16 else 10) then
   local h=lighting.ClockTime
   onWild=true
   sfx.moonZone(if h>=6 and h<18 then "ThornwildDay" else "ThornwildNight")
   return
  end
 end
 if onWild then onWild=false sfx.moonZone(nil) end
end
script.Destroying:Connect(function() if onWild then sfx.moonZone(nil) end end)
while script.Parent do update() task.wait(.2) end
