-- Studio Edit command. Run the actual ultimate implementation against an isolated virtual clock.
local src=game.ServerScriptService.NimbaraServer.Combat.Source
local start=assert(src:find("function Combat.ultimate(",1,true))
local finish=assert(src:find("function Combat.art(",start,true))
local begin=[==[
return function(def,scenario)
local Combat={_recentVictim={}}
local ulting,fightAt,invulnUntil={},{},{}
local clock=0
local queue={}
local task={}
function task.delay(t,fn)
 table.insert(queue,{clock+t,fn})
end
function task.spawn(fn) task.delay(0,fn) end
function task.wait(dt) clock+=dt end
local enemyFolder=Instance.new("Folder")
local player={Parent=true,Resolve=100,InRaid=true}
function player:GetAttribute(k) return self[k] end
function player:SetAttribute(k,v) self[k]=v end
local Config={Resolve={Max=100}}
local hero=Instance.new("Model")
local root=Instance.new("Part")
root.Position=Vector3.zero
root.Parent=hero
local function mob(x)
 local m=Instance.new("Model")
 m.Parent=enemyFolder
 local a=Instance.new("Part")
 a.Parent=m
 a.Position=Vector3.xAxis*x
 return {root=a,model=m,hp=10000,def={},pos=a.Position,radius=1.5}
end
local e=mob(6)
local alt=mob(4)
local enemies={[e.model]=e,[alt.model]=alt}
local function aliveRoot() return root end
local function ultDef() return 'Test',def end
local function weaponOf() return 'Test' end
local function facing() return Vector3.xAxis end
local function ground(v) return v end
local function flat(v) return v*Vector3.new(1,0,1) end
local function reserve() return true end
local function weaponDamage() return 20 end
local function autoDraw() end
local function rollCrit() return false end
local function damageEnemy(m,h) m.hp-=h end
local function enemiesNear(at,r)
 local out={}
 for _,m in {alt,e} do
  if (m.root.Position-at).Magnitude<r+1.5 then table.insert(out,{e=m}) end
 end
 return out
end
local workspace={GetServerTimeNow=function()return 0 end}
function workspace:Raycast()
 if scenario=="blocked" or (scenario=="cover" and clock>=2.5) then return {Instance=root} end
end
local events={}
local Remotes={Combat={FireAllClients=function(self,k,p,w,id,obj)
 table.insert(events,obj)
end}}
if scenario=="recent" then Combat._recentVictim[player]={time=os.clock(),enemy=e} end
if scenario=="empty" then player.Resolve=99 end
if scenario=="zone" then player.InRaid=false end
local target=e.model
if scenario=="recent" or scenario=="nearest" then target=nil end
]==]
local tail=[==[
local ok,msg=Combat.ultimate(player,nil,target)
if scenario=="blocked" or scenario=="empty" or scenario=="zone" then
 assert(not ok and #events==0 and player.Resolve>=99,"bad rejection")
else
 assert(ok and player.Resolve==0 and events[1].duration>=5 and events[1].duration<=10,"start")
 assert(events[1].enemy==(if scenario=="nearest" then alt.model else e.model),"target")
 assert(not Combat.ultimate(player,nil,target),"duplicate")
 if scenario=="evade" then task.delay(4,function() e.root.Position=Vector3.xAxis*100 end) end
 if scenario=="interrupt" then root.Position=Vector3.yAxis*40 end
 while #queue>0 do
  table.sort(queue,function(x,y) return x[1]<y[1] end)
  local pair=table.remove(queue,1)
  clock=pair[1]
  pair[2]()
 end
 assert(not ulting[player],"busy")
 if scenario=="interrupt" then assert(e.hp==10000 and alt.hp==10000,"late hit")
 elseif scenario=="cover" or scenario=="evade" then assert(#events==(if scenario=="cover" then 3 else 4) and events[#events].miss and e.hp<10000,"cover")
 else assert(events[#events].release and #events==4 and e.hp<10000,"missing impact") end
end
hero:Destroy()
enemyFolder:Destroy()
end
]==]
local fn=assert(loadstring(begin..src:sub(start,finish-1)..tail))()
local count=0
local cfg=require(game.ReplicatedStorage.Nimbara.Config:Clone())
for w,list in cfg.Ultimates do
 if w=="Club" then continue end
 for _,def in list do
  for _,scenario in {"locked","recent","nearest","blocked","cover","empty","zone","interrupt","evade"} do
   local ok,err=pcall(fn,def,scenario)
   if not ok then return def.id.." "..scenario.." "..tostring(err):sub(-200) end
   count+=1
  end
 end
end
return count.." checks passed"
