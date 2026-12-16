-- Replan only stalled ground chases. MobNav still sweeps each physical step.
local service=game:GetService("PathfindingService")
return function(e,goal,now)
 if not e.target or not e.def.ground or not goal then e.route=nil return goal end
 local state=e.route
 if not state or state.target~=e.target then
  e.route={target=e.target,next=now+.75,at=e.pos}
  return goal
 end
 local root=e.target.Character and e.target.Character:FindFirstChild("HumanoidRootPart")
 if not root then return goal end
 local dest=root.Position
 local flat=Vector3.new(1,0,1)
 if ((dest-e.pos)*flat).Magnitude<=e.def.range then e.route=nil return goal end
 if state.path and (now>state.untilTime or (state.dest-dest).Magnitude>10) then state.path=nil end
 if not state.busy and now>=state.next then
  local stalled=((e.pos-state.at)*flat).Magnitude<2
  state.at=e.pos
  state.next=now+.85
  if stalled then
   state.path=nil
   state.busy=true
   state.next=now+1.6
   task.spawn(function()
    local ok,points=pcall(function()
     local path=service:CreatePath({AgentRadius=math.ceil(e.radius*.65),AgentHeight=5,AgentCanJump=false,WaypointSpacing=5,Costs={Water=math.huge}})
     path:ComputeAsync(e.pos,dest)
     if path.Status==Enum.PathStatus.Success then return path:GetWaypoints() end
    end)
    state.busy=false
    if ok and points and e.route==state then
     state.path=points state.index=2 state.dest=dest state.untilTime=now+5
    end
   end)
  end
 end
 while state.path and state.path[state.index] do
  local p=state.path[state.index].Position
  if ((p-e.home)*flat).Magnitude>e.zone.leash then state.path=nil break end
  if ((p-e.pos)*flat).Magnitude>2 then return p end
  state.index+=1
 end
 return goal
end
