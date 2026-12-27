-- Re-seat only soft foliage reported inside rock faces. Retain original transforms for undo.
local island=workspace.MoonveilNew
local report=require(game.ServerStorage.NimbaraDev.CollisionAudit:Clone()).art()
local terrain=RaycastParams.new()
terrain.FilterType=Enum.RaycastFilterType.Include
terrain.FilterDescendantsInstances={workspace.Terrain}
local boxes=OverlapParams.new()
boxes.FilterType=Enum.RaycastFilterType.Include
boxes.FilterDescendantsInstances={island}
local count=0
local meshes=game.ReplicatedStorage.Nimbara.Meshes
for _,m in island:GetDescendants() do
 if not m:IsA("BasePart") then continue end
 local mesh=m:GetAttribute("Mesh")
 if not mesh or not (mesh:match("^PropGrass") or mesh:match("^PropFern") or mesh:match("^PropWildflower") or mesh:match("^PropPetal") or mesh:match("^PropCarpet") or mesh:match("^PropSpiderLily")) then continue end
 local id=("%s %s at %.0f,%.0f: Rocks."):format(m.Parent.Name,mesh,m.Position.X,m.Position.Z)
 if not report:find(id,1,true) then continue end
 local data=require(meshes[mesh]:Clone())
 local sc=m:GetAttribute("Scale") or 1
 local size=data.size*sc
 local base=(data.lo or Vector3.new(-data.size.X/2,0,-data.size.Z/2))*sc
 for i=0,95 do
  local a=2.39996*i
  local target=m.Position+Vector3.new(math.cos(a),0,math.sin(a))*(2+.15*i)
  local hit=workspace:Raycast(target+Vector3.yAxis*12,-Vector3.yAxis*24,terrain)
  if not hit or hit.Normal.Y<.94 or math.abs(hit.Position.Y-m.Position.Y)>3 or not (hit.Material==Enum.Material.Grass or hit.Material==Enum.Material.LeafyGrass or hit.Material==Enum.Material.Ground) then continue end
  local cf=CFrame.new(hit.Position-Vector3.yAxis*.04)*CFrame.fromAxisAngle(m.CFrame.UpVector:Cross(hit.Normal).Magnitude>.00001 and m.CFrame.UpVector:Cross(hit.Normal).Unit or Vector3.xAxis,m.CFrame.UpVector:Angle(hit.Normal))*m.CFrame.Rotation
  local clear=true
  for _,v in workspace:GetPartBoundsInBox(cf*CFrame.new(base+size*.5),size+Vector3.one*.3,boxes) do
   if v.CanCollide or v.Transparency<.9 then clear=false break end
  end
  if clear then
   m:SetAttribute("PreSilk",m.CFrame)
   m.CFrame=cf
   count+=1
   break
  end
 end
end
return count