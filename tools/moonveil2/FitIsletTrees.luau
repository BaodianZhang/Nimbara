local BM=require(game.ReplicatedStorage.Nimbara.BlenderMesh)
local meshes=game.ReplicatedStorage.Nimbara.Meshes
local n=0
for _,m in workspace.MoonveilNew.SkyIslets:GetChildren() do
 if m.Name=="IsletTree" and m:FindFirstChild("Marker") and not m:FindFirstChild("TrunkFit") then
  local marker=m.Marker
  local scale=marker:GetAttribute("Scale") or 1
  local data=require(meshes[marker:GetAttribute("Mesh").."_Bark"]:Clone())
  local col=BM.collision(data,CFrame.identity,m)
  col.Name="TrunkFit"
  for _,bx in col:GetChildren() do
   local rel=bx.CFrame
   bx.Size=bx.Size*scale*Vector3.new(1.2,1,1.2)
   bx.CFrame=marker.CFrame*(rel.Rotation+rel.Position*scale)
   bx.Material=Enum.Material.Wood
   bx.CanCollide=true
  end
  n+=1
 end
end
return n