local run=game:GetService("RunService")
local acc=0
local wheel,base
run.Heartbeat:Connect(function(dt)
 acc+=dt
 if acc<.033 then return end
 acc=0
 local island=workspace:FindFirstChild("MoonveilSanctuary")
 local group=island and island:FindFirstChild("MoonveilAtelier")
 local model=group and group:FindFirstChild("MillWheel")
 if not model then wheel=nil return end
 if wheel~=model then
  wheel=model
  base=model:GetAttribute("Axle")
 end
 local camera=workspace.CurrentCamera
 if not camera or not base or (camera.CFrame.Position-base.Position).Magnitude>210 then return end
 model:PivotTo(base*CFrame.Angles((workspace:GetServerTimeNow()%30)*math.pi/15,0,0))
end)
