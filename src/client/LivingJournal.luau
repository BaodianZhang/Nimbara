-- LivingJournal (from Codex's Moonveil-Living package): Field Journal cards with a 3D portrait and a progress bar.
-- Portraits come from ReplicatedStorage.MoonveilArt (the residents) or, for any other creature, from one of its
-- live bodies the client can see right now; with neither, the card shows its number.
local art=game:GetService("ReplicatedStorage"):WaitForChild("MoonveilArt",5)
local function frame(parent,x,y,w,h,color)
 local f=Instance.new("Frame")
 f.Position=x
 f.Size=y
 f.BackgroundColor3=color
 f.BorderSizePixel=0
 f.Parent=parent
 local corner=Instance.new("UICorner")
 corner.CornerRadius=UDim.new(0,6)
 corner.Parent=f
 return f
end
local function label(parent,str,y,size,col,bold)
 local t=Instance.new("TextLabel")
 t.BackgroundTransparency=1
 t.Size=UDim2.new(1,-112,0,bold and 26 or 48)
 t.Position=UDim2.fromOffset(98,y)
 t.Font=bold and Enum.Font.GothamBold or Enum.Font.Gotham
 t.TextColor3=col
 t.TextSize=size
 t.TextWrapped=true
 t.TextXAlignment=Enum.TextXAlignment.Left
 t.TextYAlignment=Enum.TextYAlignment.Top
 t.Text=str
 t.Parent=parent
end
local rose=Color3.fromRGB(255,189,217)
local jade=Color3.fromRGB(150,237,211)
local function card(row,id,name,hint,num)
 local f=row(95)
 local accent=(id=="BlushFox" or id=="Gardenback") and jade or rose
 local preview=frame(f,UDim2.fromOffset(9,8),UDim2.fromOffset(78,78),nil,nil,Color3.fromRGB(49,50,85))
 local grad=Instance.new("UIGradient")
 grad.Color=ColorSequence.new(Color3.new(1,1,1),accent)
 grad.Rotation=65
 grad.Parent=preview
 local model=art and art:FindFirstChild(id)
 if model and not model:IsA("Model") then model=nil end
 if not model then
  for _,m in workspace:GetDescendants() do
   if m:IsA("Model") and m.Name==id and m:FindFirstChildWhichIsA("BasePart") then model=m break end
  end
 end
 if model then
  local viewport=Instance.new("ViewportFrame")
  viewport.Size=UDim2.fromScale(1,1)
  viewport.BackgroundTransparency=1
  viewport.Ambient=Color3.fromRGB(197,187,220)
  viewport.LightColor=Color3.fromRGB(255,240,211)
  viewport.LightDirection=Vector3.new(-.4,-1,-.6)
  viewport.Parent=preview
  local arch=model.Archivable
  model.Archivable=true
  local copy=model:Clone()
  model.Archivable=arch
  if not copy then return end
  for _,d in copy:GetDescendants() do
   if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Humanoid") then d:Destroy()
   elseif d:IsA("BasePart") then d.LocalTransparencyModifier=0 end
  end
  copy.Parent=viewport
  local cf,size=copy:GetBoundingBox()
  local camera=Instance.new("Camera")
  camera.FieldOfView=36
  camera.CFrame=CFrame.lookAt(cf.Position+Vector3.new(.57,.28,.82).Unit*size.Magnitude*1.38,cf.Position)
  camera.Parent=viewport
  viewport.CurrentCamera=camera
 else
  local t=Instance.new("TextLabel")
  t.Size=UDim2.fromScale(1,1)
  t.BackgroundTransparency=1
  t.TextColor3=accent
  t.Font=Enum.Font.GothamBold
  t.TextSize=25
  t.Text=string.format("%02d",num)
  t.Parent=preview
 end
 label(f,name,11,17,accent,true)
 label(f,hint,36,13,Color3.fromRGB(219,225,244),false)
end
local function progress(row,seen,ids,inventory,bestiary)
 local n=0
 for _,id in ids do
  if seen[(bestiary and "mob:" or "item:")..id] or (not bestiary and (inventory[id] or 0)>0) then n+=1 end
 end
 local f=row(18)
 local track=frame(f,UDim2.fromOffset(9,6),UDim2.new(1,-18,0,6),nil,nil,Color3.fromRGB(59,65,88))
 if n>0 then frame(track,UDim2.new(),UDim2.fromScale(n/#ids,1),nil,nil,bestiary and rose or jade) end
end
return {card=card,progress=progress}
