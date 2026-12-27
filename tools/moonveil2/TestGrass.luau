local src=game.StarterPlayer.StarterPlayerScripts.NimbaraClient.MoonveilGrass.Source
local marker
for _,p in workspace.MoonveilNew:GetDescendants() do if tostring(p:GetAttribute("Mesh")):match("^PropGrassCarpet") then marker=p break end end
local env={cam=marker.Position+Vector3.yAxis*10,now=100}
local at=env.cam
local fn=assert(loadstring("return function(test) "..src:gsub('workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position','test.cam'):gsub('os.clock%(%)','test.now'):gsub('task.spawn%(function','(function'):gsub('end%)\n\n%-%- %-+ the field','end)()\n\n-- the field'):gsub('RunService.Heartbeat:Connect%(function','test.build=(function'):gsub('RunService.RenderStepped:Connect%(function','test.draw=(function'):gsub('folder.Name = "MoonveilGrass"','test.folder=folder folder.Name="GrassTestOnly"'):gsub('table.clear%(chars%)','table.clear(chars) if test.root then brush(test.root,dt,cam) end').."\n test.list=tufts test.get=function() return tufts end end"))()
local ok,report=pcall(function()
 fn(env)
 for i=1,10 do env.build() end
 local list=env.get()
 assert(#list>0,"no tufts")
 local r=list[1]
 local p=r[9]
 local function tick(n) for i=1,n do env.now+=1/60 env.draw(1/60) end end
 tick(35)
 env.root={Position=p+Vector3.new(0,3,5)}
 for i=1,9 do env.root.Position=p+Vector3.new(0,3,5-i*.5) tick(1) end
 local lean=r[4]
 env.root=nil tick(75)
 local reset=r[4]
 env.cam=Vector3.new(420,207,12)
 env.build()
 return #list.." tufts lean "..lean.." recovery "..reset.." off island "..#env.get()
end)
if env.folder then env.folder:Destroy() end
return tostring(report)