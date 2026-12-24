-- Surface encounters use fresh, supported sites. Grotto encounters keep their cave.
local Habitat = {}
local random = Random.new()
local occupied = {}
function Habitat.pick(island, origin, inside, fallback, pack, radius)
 local p=RaycastParams.new()
 p.FilterType=Enum.RaycastFilterType.Include
 p.FilterDescendantsInstances={island,workspace.Terrain}
 p.RespectCanCollide=true
 local function floor(x,z)
  local h=workspace:Raycast(Vector3.new(x,620,z),Vector3.new(0,-500,0),p)
  if not h or h.Normal.Y<0.82 or h.Material==Enum.Material.Water then return end
  local v=h.Instance
  if not (v.Name:match("^Highland") or v.Name:match("^Ledge") or v.Name:match("^GT_") or v:IsA("WedgePart") or v==workspace.Terrain) then return end
  return h.Position
 end
 local function clear(q)
  for j=1,8 do
   local a=j*math.pi/4
   local d=Vector3.new(math.cos(a),0,math.sin(a))*(radius+1)
   local f=floor(q.X+d.X,q.Z+d.Z)
   if not f or math.abs(f.Y-q.Y)>1.6 or workspace:Raycast(q+Vector3.yAxis*2,d,p) then return false end
  end
  return not workspace:Raycast(q+Vector3.yAxis*.3,Vector3.yAxis*7,p)
 end
 for attempt=1,96 do
  local x,z=origin.X+random:NextNumber(-830,830),origin.Z+random:NextNumber(-830,830)
  local q=floor(x,z)
  if not q or not inside(q) or (q-Vector3.new(1480,226,-625)).Magnitude<85 then continue end
  local ok=true
  for _,last in occupied do if (last-q).Magnitude<95 then ok=false break end end
  for _,pl in game.Players:GetPlayers() do
   local r=pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
   if r and (r.Position-q).Magnitude<55 then ok=false break end
   -- Spawn out of sight: no pack appears in front of a player within 150 studs with a clear view of it.
   if r and (r.Position-q).Magnitude<150 then
    local to=q+Vector3.yAxis*3-r.Position
    if r.CFrame.LookVector:Dot(to.Unit)>-.2 and not workspace:Raycast(r.Position,to,p) then ok=false break end
   end
  end
  if not ok or not clear(q) then continue end
  local sites={q}
  if pack then
   for _,dx in {-6,6} do
    local f=floor(x+dx,z+5)
    if not f or math.abs(f.Y-q.Y)>2 or not inside(f) or not clear(f) or workspace:Spherecast(q+Vector3.yAxis*3,1.35,f-q,p) then ok=false break end
    table.insert(sites,f)
   end
  end
  if not ok then continue end
  local exits=0
  for j=1,8 do
   local d=Vector3.new(math.cos(j*math.pi/4),0,math.sin(j*math.pi/4))*15
   local f=floor(x+d.X,z+d.Z)
   if f and math.abs(f.Y-q.Y)<4 and not workspace:Spherecast(q+Vector3.yAxis*3.6,1.9,f-q,p) then
    local prev=q
    local connected=true
    for step=1,5 do
     local v=q+d*step/5
     local at=floor(v.X,v.Z)
     if not at or math.abs(at.Y-prev.Y)>1.5 then connected=false break end
     prev=at
    end
    if connected then exits+=1 end
   end
  end
  if exits>=2 then occupied[fallback]=q return sites end
 end
 return nil
end
return Habitat
