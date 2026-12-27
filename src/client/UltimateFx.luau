--!strict
-- UltimateFx: what an ultimate looks like (Config.Ultimates; the server's Combat.ultimate does the damage).
-- Every ultimate opens with a short anime "cut-in" for its caster (Demon Slayer / Genshin burst style):
-- letterbox bars snap in, the world dims and desaturates, a brush stroke wipes across the screen and the
-- move's name lands on it, the camera punches in. Then the move itself, built in 3D from the same parts as
-- the sword slashes (AnimeSlash brush crescents, CombatFx rings and impacts, crystal wedges, bolts):
--   quake   : rings of crystal spires erupt outward one after another
--   wave    : one huge brush crescent flies forward low over the ground, ripping a dust trail
--   flurry  : a storm of brush cuts in every plane on one spot, then one great cut and a blast
--   field   : a rune circle on the ground, crescents whirling round it, spires or gusts each tick
--   blink   : the caster flashes from foe to foe; a cut line and a brush slash at each, afterimages behind
--   strikes : bolts (or void rifts) fall on each chosen foe in turn
-- Timing matches the server: the first damage lands 0.3 s after the cut-in starts.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UltimateFx = {}

local player = Players.LocalPlayer
local AnimeSlash = require(script.Parent.AnimeSlash)
local CombatFx = require(script.Parent.CombatFx)
local Slash3D = require(script.Parent.Slash3D)

local folder: Folder? = nil
local live: { any } = {}

local function fxPart(class: string?, props: { [string]: any }): BasePart
	local p = Instance.new(class or "Part") :: BasePart
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder
	return p
end

local function run(life: number, step: (number, number) -> (), done: (() -> ())?)
	table.insert(live, { age = 0, life = life, step = step, done = done })
end

local function palette(weaponId: string, color: Color3): { Color3 }
	local p = Slash3D.PALETTES[weaponId]
	if p then
		return p
	end
	local h, s, v = color:ToHSV()
	return { Color3.fromHSV(h, s, v * 0.25), color, color:Lerp(Color3.new(1, 1, 1), 0.7), Color3.fromHSV((h + 0.5) % 1, s, v) }
end

local function groundAt(p: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex: { Instance } = {}
	if folder then
		table.insert(ex, folder)
	end
	if player.Character then
		table.insert(ex, player.Character)
	end
	params.FilterDescendantsInstances = ex
	local r = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
	return if r then r.Position else p
end

local function rootOf(p: Player?): BasePart?
	local c = p and p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

---------------------------------------------------------------------------------------------------
-- the cut-in (caster only)
-- Temporary camera layer. Restore the underlying pose before the normal
-- camera and lock-on run so neither controller integrates our orbit.
local function burstShot(root: BasePart, kind: string, busy: number, def: any)
	local cam = workspace.CurrentCamera
	local char = player.Character
	if not cam or not char or player:GetAttribute("SettingShake") == 0
		or game:GetService("VRService").VREnabled then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {char}
	params.RespectCanCollide = true
	local start = os.clock()
	local duration = if kind == 'wave' then 1.14 else math.clamp(busy,.72,1.26)
	local area = kind == "quake" or kind == "field"
	local side = if kind == "wave" or kind == "blink" then -1 else 1
	local pre, post = "NimbaraBurstBase", "NimbaraBurstShot"
	local baseline: CFrame? = nil
	local written: CFrame? = nil
	local function restore()
		if baseline and cam.CFrame == written then cam.CFrame = baseline end
		baseline, written = nil, nil
	end
	local function smooth(x: number): number
		x = math.clamp(x, 0, 1)
		return x*x*(3-2*x)
	end
	local heading = root.CFrame.Rotation
	RunService:BindToRenderStep(pre, Enum.RenderPriority.Camera.Value-1, restore)
	RunService:BindToRenderStep(post, Enum.RenderPriority.Camera.Value+10, function()
		local t = os.clock()-start
		if t >= duration or workspace.CurrentCamera ~= cam or not root.Parent
			or player.Character ~= char or not hum or hum.Health <= 0 or cam.CameraSubject ~= hum then
			restore()
			RunService:UnbindFromRenderStep(pre)
			RunService:UnbindFromRenderStep(post)
			return
		end
		local base = cam.CFrame
		local focus = root.Position + Vector3.yAxis*1.15
		if (base.Position-focus).Magnitude < 1.8 then return end
		-- Low blade-side profile, then pull back on the first impact.
		local pull = smooth((t-.22)/.39)
		local angle = side * math.rad(105-27*smooth(t/.25)-(if kind=='wave' then 42 else 53)*pull)
		local radius = 5.7-1.1*smooth(t/.22)+pull*(if area then 16 else 8)
		local offset = heading * Vector3.new(math.sin(angle)*radius, 1.85+pull*(if area then 15 else 6), math.cos(angle)*radius)
		local weight = smooth(t/.115)*(1-smooth((t-duration*.62)/(duration*.38)))
		local aim = focus+heading.LookVector*pull*(if area then .6 else 5)
		if kind=='wave' then
			local travel=math.clamp((t-.3)*def.speed,0,def.range)
			offset+=heading.LookVector*travel*.61
			aim+=heading.LookVector*travel*.76
		end
		local shot = base:Lerp(CFrame.lookAt(focus+offset, aim),weight)
		local ray = shot.Position-focus
		if ray.Magnitude < 1 then return end
		local hit = workspace:Spherecast(focus,.35,ray,params)
		if hit then
			if hit.Distance < 2 then return end
			shot = CFrame.new(focus+ray.Unit*(hit.Distance-.1))*shot.Rotation
		end
		baseline = base
		cam.CFrame = shot
		written = cam.CFrame
	end)
end

local function cutIn(name: string, color: Color3, length: number?)
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local g = Instance.new("ScreenGui")
	g.Name = "UltimateCutIn"
	g.IgnoreGuiInset = true
	g.DisplayOrder = 50
	g.ResetOnSpawn = false
	g.Parent = pg
	local paused: {ScreenGui} = {}
	for _,n in {"NimbaraHUD","MapHud","Tracker","UltimateHud"} do
		local ui=pg:FindFirstChild(n)
		if ui and ui:IsA("ScreenGui") and ui.Enabled then
			ui.Enabled=false
			table.insert(paused,ui)
		end
	end
	g.Destroying:Once(function()
		for _,ui in paused do if ui.Parent then ui.Enabled=true end end
	end)
	local function bar(top: boolean): Frame
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		f.Position = UDim2.fromScale(0, if top then 0 else 1)
		f.Size = UDim2.fromScale(1, 0.13)
		f.Parent = g
		return f
	end
	local topBar, botBar = bar(true), bar(false)
	-- the brush stroke: a tilted band in the sword's colour that wipes across, with a white core line
	local band = Instance.new("Frame")
	band.BorderSizePixel = 0
	band.BackgroundColor3 = color
	band.BackgroundTransparency = 0.15
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromScale(0.5, 0.76)
	band.Size = UDim2.new(0, 0, 0, 74)
	band.Rotation = 0
	band.Parent = g
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0.15),
		NumberSequenceKeypoint.new(0.8, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	grad.Parent = band
	local core = Instance.new("Frame")
	core.BorderSizePixel = 0
	core.BackgroundTransparency = 1
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.new(1, 0, 0, 3)
	core.Parent = band
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.5)
	title.Size = UDim2.new(.62, 0, 0, 52)
	title.Rotation = 0
	title.FontFace = Font.new("rbxasset://fonts/families/PermanentMarker.json")
	title.Text = string.upper(name)
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextTransparency = 1
	title.Parent = band
	local st = Instance.new("UIStroke")
	st.Color = color:Lerp(Color3.new(0, 0, 0), 0.55)
	st.Thickness = 3
	st.Transparency = 1
	st.Parent = title
	local tag = Instance.new("TextLabel")
	tag.BackgroundTransparency = 1
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Position = UDim2.new(0.5, 0, 0.76, 32)
	tag.Size = UDim2.new(0.6, 0, 0, 20)
	tag.Rotation = 0
	tag.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	tag.Text = "U L T I M A T E"
	tag.TextSize = 16
	tag.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.5)
	tag.TextTransparency = 1
	tag.Parent = g
	-- the world dims and loses colour while the name is up
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "UltimateCutIn"
	cc.Parent = Lighting
	local life = math.max(.1,length or 1.1)
	local actor = player.Character
	run(life, function(age, _)
		if player.Character~=actor then
			if g.Parent then g:Destroy() cc:Destroy() end
			return
		end
		local k = age / life
		local inK = math.clamp(age / 0.12, 0, 1)
		local outK = math.clamp((age - life + .4) / .4, 0, 1)
		local e = 1 - (1 - inK) ^ 3
		local vis = e * (1 - outK)
		topBar.Size = UDim2.fromScale(1, 0.12 * vis)
		botBar.Size = UDim2.fromScale(1, 0.12 * vis)
		band.Size = UDim2.new(1.4 * math.clamp(age / 0.16, 0, 1), 0, 0, 74 * (1 - outK) + 2)
		band.BackgroundTransparency = 1
		local tk = math.clamp((age - 0.08) / 0.1, 0, 1)
		title.TextTransparency = 1 - tk * (1 - outK) * math.clamp((1.34-age)*3,0,1)
		st.Transparency = title.TextTransparency
		title.Position = UDim2.new(0.5, (1 - tk) * 60 - k * 30, 0.5, 0)
		tag.TextTransparency = title.TextTransparency
		local daylight=math.clamp((Lighting:GetSunDirection().Y+.06)*3,0,1)
		cc.Brightness = (.025-.09*daylight)*vis
		cc.Saturation = -.12 * vis
		cc.Contrast = (.10*daylight-.018)*vis
	end, function()
		g:Destroy()
		cc:Destroy()
	end)

end

---------------------------------------------------------------------------------------------------
-- Cloudstone templates share geometry between casts. One tapered, ridged
-- mineral and one twisted scroll of sea glass, both shaded per vertex.
local masters: {[string]:MeshPart} = {}
local function forge(form: string)
	local service = game:GetService("AssetService")
	local mesh = service:CreateEditableMesh()
	if not mesh then return end
	local rows = {}
	local wing = form == "Surf"
	local count = if wing then 60 else 5
	local sides = if wing then 7 else 8
	local function tri(a,b,c)
		local f = mesh:AddTriangle(a[1],b[1],c[1])
		mesh:SetFaceColors(f,{a[2],b[2],c[2]})
		if wing then mesh:SetFaceColors(mesh:AddTriangle(c[1],b[1],a[1]),{c[2],b[2],a[2]}) end
	end
	for i=0,count do
		local t = i/count
		local row = {}
		for j=1,sides do
			local u = (j-1)/(sides-1)
			local a = math.pi*2*(j-1)/sides
			local pos, col, alpha
			if wing then
				local arc = (t-.5)*2.64
				local w = math.sin(t*math.pi)^.72
				local fray = .075*math.sin(25*t+u*3)+.042*math.sin(68*t+u)
				local r = 1-w*(1-u)*(.46+fray)
				pos = Vector3.new(r*math.sin(arc),w*(.25*math.sin(arc*3)+.18*math.sin(u*4+t*7))+.25*arc,-r*math.cos(arc))
				col = ({0x091027,0x10253e,0x125470,0x2db9b2,0xa0fff5,0xffffff,0x6ee7ef})[j]
				alpha = math.min(1,w*3)*({.02,.54,.82,.68,.94,1,.18})[j]
			else
				local r = ({.31,.49,.44,.39,.25,.004})[i+1]*(1+.12*math.cos(3*a))
				local h = ({-.5,-.27,.05,.18,.32,.5})[i+1]
				local seam = if i==0 or i==count then 0 else .07*math.sin(2*a+i*.37)
				pos = Vector3.new(math.sin(a+.21*t)*r+.31*t*t,h+seam,math.cos(a+.21*t)*r)
				col = ({0x0b1127,0x1d3853,0x356478,0x79d1c6,0xffd492,0xfff7e0})[i+1]
				alpha = 1
			end
			local ink = Color3.fromHex(string.format("%06x",col))
			if not wing then ink = ink:Lerp(Color3.fromRGB(9,18,40),.33*(.5+.5*math.sin(a*3))) end
			row[j] = {mesh:AddVertex(pos),mesh:AddColor(ink,alpha)}
		end
		if i>0 then
			local prev = rows[i]
			for j=1,(if wing then sides-1 else sides) do
				local k = j%sides+1
				tri(prev[j],prev[k],row[k])
				tri(prev[j],row[k],row[j])
			end
		end
		rows[i+1] = row
	end
	if not wing then
		for j=2,sides-1 do
			tri(rows[1][1],rows[1][j+1],rows[1][j])
			tri(rows[count+1][1],rows[count+1][j],rows[count+1][j+1])
		end
	end
	local m = service:CreateMeshPartAsync(Content.fromObject(mesh))
	m.Name=form
	m.Anchored=true
	m.CanCollide=false
	m.CanTouch=false
	m.CanQuery=false
	m.CastShadow=false
	m.Color=Color3.new(1,1,1)
	m.Material=if wing then Enum.Material.Neon else Enum.Material.SmoothPlastic
	masters[form]=m
end

local function sculpt(form:string): BasePart
	local m = masters[form]
	if not m then return fxPart("WedgePart",{Transparency=1}) end
	local p=m:Clone()
	p.Transparency=1
	p.Parent=folder
	return p
end
local function awakening(root:BasePart, ground:Vector3, quake:boolean, look:Vector3, def:any)
	local camera=workspace.CurrentCamera
	if camera and (camera.CFrame.Position-root.Position).Magnitude>175 then return end
	local texture = require(script.Parent.FxTextures)
	local blue = Color3.fromRGB(72,223,222)
	local gold = Color3.fromRGB(255,192,97)
	local tint = if quake then gold else blue
	local up=Vector3.yAxis
	local side=look:Cross(up).Unit
	local spark=fxPart(nil,{Name="CloudstoneCore",Transparency=1,Size=Vector3.one*.2,Position=root.Position})
	local light=Instance.new("PointLight")
	light.Range=14
	light.Color=tint
	light.Parent=spark
	local motes=Instance.new("ParticleEmitter")
	motes.Texture=texture.uri("glint_star")
	motes.Color=ColorSequence.new(Color3.new(1,1,1),tint)
	motes.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,.12),NumberSequenceKeypoint.new(.18,.48),NumberSequenceKeypoint.new(1,0)})
	motes.Transparency=NumberSequence.new(.04,1)
	motes.LightEmission=.9
	motes.Rate=0
	motes.Lifetime=NumberRange.new(.32,.76)
	motes.Speed=NumberRange.new(8,25)
	motes.SpreadAngle=Vector2.new(75,75)
	motes.Acceleration=-up*31
	motes.Drag=2
	motes.Parent=spark
	local weapon=root.Parent and root.Parent:FindFirstChild("Weapon")
	local tip:Attachment?=nil
	if weapon then
		for _,obj in weapon:GetDescendants() do
			if obj:IsA("Attachment") and (not tip or obj.Position.Y>tip.Position.Y) then tip=obj end
		end
	end
	local halo=Instance.new("ParticleEmitter")
	halo.Texture=texture.uri("core_glow")
	halo.Size=NumberSequence.new(2.45,0)
	halo.Color=ColorSequence.new(tint,blue)
	halo.Transparency=NumberSequence.new(.22,1)
	halo.LightEmission=1
	halo.Lifetime=NumberRange.new(.12,.22)
	halo.Speed=NumberRange.new(.2,.4)
	halo.Rate=60
	halo.Parent=spark
	local emitted=false
	run(1.22,function(t,_)
		local a=math.max(0,t-.3)
		spark.Position=if t<.3 then (if tip and tip.Parent then tip.WorldPosition else root.Position+look*.9+up*(1.7-6*t)) else ground+up*.65+look*(if quake then 1 else math.min(def.range,a*def.speed))
		halo.Enabled = t < (if quake then .41 else .8)
		light.Brightness=if t<.3 then 1+t*8 else 5*math.exp(-3.5*a)
		if not emitted and t>=.3 then emitted=true motes:Emit(36) end
	end,function() spark:Destroy() end)
	-- Draw briefly into the hilt before the stored energy breaks out.
	for j=1,5 do
		local anchor=fxPart(nil,{Transparency=1,Size=Vector3.one*.08,Position=root.Position})
		local a,b=Instance.new("Attachment"),Instance.new("Attachment")
		a.Position=up*.26
		b.Position=-up*.26
		a.Parent=anchor
		b.Parent=anchor
		local tail=Instance.new("Trail")
		tail.Attachment0=a
		tail.Attachment1=b
		tail.Texture=texture.uri("wind_streak")
		tail.FaceCamera=true
		tail.Color=ColorSequence.new(Color3.new(1,1,1),if j%2==0 then blue else tint)
		tail.Transparency=NumberSequence.new(.08,1)
		tail.WidthScale=NumberSequence.new(.94,0)
		tail.Lifetime=.16
		tail.MinLength=.025
		tail.LightEmission=.8
		tail.Parent=anchor
		run(.57,function(t,_)
			local k=math.min(1,t/.34)
			local theta=j*2.4+3.5*k
			local r=(1-k)^1.4*(3.5+j*.3)
			local center=if tip and tip.Parent then root.Position:Lerp(tip.WorldPosition,k*k) else root.Position
			anchor.Position=center+look*(math.cos(theta)*r+.8*(1-k))+side*(math.sin(theta)*r)+up*((1-k)*(j*.78-2)+math.sin(k*3))
			tail.Enabled=k<1
		end,function() anchor:Destroy() end)
	end
	if masters.Surf then
		for j=1,(if quake then 3 else 2) do
			local p=sculpt("Surf")
			local dt=if quake then .54 else def.range/def.speed
			run(.3+dt+.16,function(t,_)
				local a=t-.29
				if a<0 then return end
				local u=math.min(1,a/dt)
				local fade=math.clamp((a-dt+.07)/.21,0,1)
				p.Transparency=math.max(1-math.min(1,a*16),fade,if j==1 then .04 else .31)
				if quake then
					local r=2+16*u
					p.Size=Vector3.new(1.85*r,1.3+u*2,.8*r)
					p.CFrame=CFrame.new(ground+up*(.5+u))*CFrame.Angles(0,j*2.094+u*1.75,0)*CFrame.new(0,0,-r*.53)
				else
					local pos=ground+up*(2.15+.64*math.sin(u*math.pi))+look*(u*def.range-1.4-(j-1)*1.15)
					p.Size=Vector3.new(def.width*(1-.14*(j-1)),2.8,3.8)
					p.CFrame=CFrame.lookAt(pos,pos+look)*CFrame.Angles(0,0,(if j==1 then -1 else 1)*(.32+.2*math.cos(u*4)))
				end
			end,function() p:Destroy() end)
		end
	end
	-- Broken stone flakes follow ballistic paths and tumble around their long axes.
	local rng=Random.new(135)
	for j=1,24 do
		local p=sculpt("Strata")
		local dir=CFrame.Angles(0,j*2.4,0).LookVector
		local speed=rng:NextNumber(4,13)
		local h=rng:NextNumber(7,17)
		local d=if quake then 0 else def.range*j/24
		local delay=.31+(if quake then rng:NextNumber(0,.1) else d/def.speed)
		local base=ground+look*d+(if quake then dir*1.5 else side*(if j%2==0 then 3 else -3))
		run(delay+.78,function(t,_)
			local a=t-delay
			if a<0 then return end
			local pos=base+dir*speed*a+up*(h*a-24*a*a)
			p.Size=Vector3.new(.24,.58,.18)*(.45+h*.04)
			p.CFrame=CFrame.new(pos)*CFrame.Angles(j+a*9,j*2,a*5)
			p.Transparency=math.clamp((a-.38)*3,0,1)
		end,function() p:Destroy() end)
	end
end

-- building blocks
local function spire(at: Vector3, outward: Vector3, height: number, color: Color3, delay: number)
	local w = sculpt("Strata")
	local tilt = CFrame.lookAt(at, at + outward) * CFrame.Angles(math.rad(-23), 0, 0)
	local spin = math.random() * 0.6 - 0.3
	local shard = if height>3.8 and masters.Strata then sculpt("Strata") else nil
	if shard then shard.Material=Enum.Material.Neon end
	run(delay + 0.75, function(age, _)
		local a = age - delay
		if a < 0 then
			return
		end
		local up = if a < 0.09 then a / 0.09 elseif a < 0.45 then 1 else math.max(0, 1 - (a - 0.45) / 0.3)
		local h = height * (1 - (1 - up) ^ 2)
		w.Transparency = if a > 0.5 then (a - 0.5) / 0.25 else 0
		w.Color = if w:IsA("MeshPart") then Color3.new(1,1,1) else color
		w.Size = Vector3.new(.42 + height * .21, math.max(.05,h), .55 + height*.13)
		w.CFrame = tilt * CFrame.Angles(0, spin, 0) * CFrame.new(0, h / 2 - 0.4, 0)
		if shard then
			shard.Size=w.Size*Vector3.new(.36,.64,.48)
			shard.CFrame=w.CFrame*CFrame.new(-w.Size.X*.38,-h*.18,0)*CFrame.Angles(.18,0,.42)
			shard.Transparency=math.clamp(.14+a*.83+w.Transparency,0,1)
		end
	end, function()
		w:Destroy()
		if shard then shard:Destroy() end
	end)
end

local function cutLine(a: Vector3, b: Vector3, color: Color3, delay: number)
	local len = (b - a).Magnitude
	if len < 0.5 then
		return
	end
	local mid = (a + b) / 2
	local core = fxPart(nil, { Color = Color3.new(1, 1, 1), Size = Vector3.new(0.05, 0.05, len), CFrame = CFrame.lookAt(mid, b), Transparency = 1 })
	local glow = fxPart(nil, { Color = color, Size = Vector3.new(0.05, 0.05, len), CFrame = CFrame.lookAt(mid, b), Transparency = 1 })
	run(delay + 0.4, function(age, _)
		local x = age - delay
		if x < 0 then
			return
		end
		local pop = if x < 0.05 then x / 0.05 else math.max(0, 1 - (x - 0.05) / 0.35)
		core.Transparency, glow.Transparency = 1 - pop, 1 - pop * 0.6
		core.Size = Vector3.new(0.1 * pop + 0.01, 0.1 * pop + 0.01, len)
		glow.Size = Vector3.new(0.45 * pop + 0.01, 0.45 * pop + 0.01, len * 1.05)
	end, function()
		core:Destroy()
		glow:Destroy()
	end)
end

local function afterimage(char: Model, color: Color3)
	for _, bp in char:GetChildren() do
		if bp:IsA("BasePart") and bp.Name ~= "HumanoidRootPart" and bp.Transparency < 0.9 then
			local g = fxPart(nil, { Color = color, Size = bp.Size, CFrame = bp.CFrame, Transparency = 0.35 })
			run(0.35, function(age, _)
				g.Transparency = 0.35 + 0.65 * (age / 0.35)
			end, function()
				g:Destroy()
			end)
		end
	end
end

local function randomPlane(): (Vector3, Vector3)
	local a = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
	if a.Magnitude < 0.1 then
		a = Vector3.xAxis
	end
	a = a.Unit
	local t = a:Cross(Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5))
	if t.Magnitude < 0.1 then
		t = a:Cross(Vector3.yAxis)
	end
	return a, t.Unit
end

local function bolt(from: Vector3, to: Vector3, color: Color3)
	local pts = { from }
	local n = 7
	for i = 1, n - 1 do
		local p = from:Lerp(to, i / n)
		table.insert(pts, p + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2.4)
	end
	table.insert(pts, to)
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local len = (b - a).Magnitude
		local seg = fxPart(nil, { Color = Color3.new(1, 1, 1), Size = Vector3.new(0.25, 0.25, len), CFrame = CFrame.lookAt((a + b) / 2, b) })
		local glow = fxPart(nil, { Color = color, Size = Vector3.new(0.8, 0.8, len), CFrame = seg.CFrame, Transparency = 0.5 })
		run(0.28, function(age, _)
			local k = age / 0.28
			seg.Transparency = k
			glow.Transparency = 0.5 + 0.5 * k
			seg.Size = Vector3.new(0.25 * (1 - k) + 0.02, 0.25 * (1 - k) + 0.02, len)
		end, function()
			seg:Destroy()
			glow:Destroy()
		end)
	end
end

local function rift(at: Vector3, color: Color3)
	local disk = fxPart(nil, { Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(8, 4, 20), Material = Enum.Material.SmoothPlastic, Size = Vector3.new(0.1, 0.1, 0.1), CFrame = CFrame.new(at + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90)) })
	local pillar = fxPart(nil, { Shape = Enum.PartType.Cylinder, Color = color, Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 0.2, CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)) })
	run(0.7, function(age, _)
		local k = age / 0.7
		local open = math.min(1, age / 0.12)
		disk.Size = Vector3.new(0.1, 5.5 * open * (1 - k * 0.6), 5.5 * open * (1 - k * 0.6))
		local h = if age < 0.12 then 0 else math.min(14, (age - 0.12) * 80)
		pillar.Size = Vector3.new(h, 2.6 * (1 - k), 2.6 * (1 - k))
		pillar.CFrame = CFrame.new(at + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		pillar.Transparency = 0.2 + 0.8 * k
	end, function()
		disk:Destroy()
		pillar:Destroy()
	end)
end

---------------------------------------------------------------------------------------------------
-- One server timestamp drives pose anticipation, two crossing wakes, and the final release.
local function duel(caster:Player, weaponId:string, def:any, info:any)
	local root=rootOf(caster)
	if not root then return end
	local char=caster.Character
	if not char then return end
	local hum=char:FindFirstChildOfClass("Humanoid")
	local mine=caster==player
	local cam=workspace.CurrentCamera
	if not mine and cam and (cam.CFrame.Position-root.Position).Magnitude>165 then return end
	local poses=require(script.Parent.Poses)
	local pal=palette(weaponId,def.color)
	local tint=pal[2]
	local hot=pal[4] or def.color
	local last=info.point
	local enemy=info.enemy
	local duration=info.duration
	local lead=info.lead
	local function clock():number return workspace:GetServerTimeNow()-info.epoch end
	local function alive():boolean
		return root.Parent~=nil and caster.Character==char and hum~=nil and hum.Health>0
	end
	local function mark():Vector3
		if enemy and enemy.Parent and enemy.PrimaryPart and (enemy.PrimaryPart.Position-info.point).Magnitude<45 then
			last=enemy.PrimaryPart.Position
		end
		return last
	end
	local function axes()
		local delta=(mark()-root.Position)*Vector3.new(1,0,1)
		local f=if delta.Magnitude>.2 then delta.Unit else root.CFrame.LookVector
		return f,f:Cross(Vector3.yAxis).Unit
	end
	local function at(t:number, callback:()->())
		if clock()>t+.18 then return end
		task.delay(math.max(0,t-clock()),function()
			if alive() and clock()<duration then callback() end
		end)
	end
	local up=Vector3.yAxis
	local function gesture(name:string, life:number)
		local pose=table.clone(poses.LIB[name])
		pose.dur=life
		poses.play(char,pose)
	end
	local tip:Attachment?=nil
	local weapon=char:FindFirstChild("Weapon")
	if weapon then
		for _,v in weapon:GetDescendants() do
			if v:IsA("Attachment") and (not tip or v.Position.Y>tip.Position.Y) then tip=v end
		end
	end
	local function blade():Vector3
		return if tip and tip.Parent then tip.WorldPosition else root.Position+up
	end
	local lamp=fxPart(nil,{Name="SwordLight",Transparency=1,Size=Vector3.one*.1,Position=blade()})
	local glow=Instance.new("PointLight")
	glow.Range=8
	glow.Color=hot
	glow.Parent=lamp
	local embers=Instance.new("ParticleEmitter")
	embers.Texture=require(script.Parent.FxTextures).uri("glint_star")
	embers.Color=ColorSequence.new(hot,tint)
	embers.LightEmission=.88
	embers.Size=NumberSequence.new(.24,0)
	embers.Lifetime=NumberRange.new(.24,.63)
	embers.Speed=NumberRange.new(.5,3)
	embers.Acceleration=up*4
	embers.SpreadAngle=Vector2.new(110,110)
	embers.Rate=24
	embers.Parent=lamp
	run(lead+.55,function()
		local t=clock()
		if not alive() then if lamp.Parent then lamp:Destroy() end return end
		lamp.Position=blade()
		glow.Brightness=if t<lead then 1.2+.7*math.sin(t*6)+math.max(0,t-3.6)*2 else 0
		embers.Enabled=t<lead
	end,function() lamp:Destroy() end)
	-- Asymmetric whorls pull into the blade. Each follows a different inclined plane.
	for j=1,7 do
		local node=fxPart(nil,{Transparency=1,Size=up*.1+Vector3.one*.05,Position=root.Position})
		local a,b=Instance.new("Attachment"),Instance.new("Attachment")
		a.Position=up*.25
		b.Position=-up*.25
		a.Parent=node
		b.Parent=node
		local ribbon=Instance.new("Trail")
		ribbon.Attachment0=a
		ribbon.Attachment1=b
		ribbon.Texture=require(script.Parent.FxTextures).uri("wind_streak")
		ribbon.Color=ColorSequence.new(if j%3==0 then hot else tint,pal[1])
		ribbon.WidthScale=NumberSequence.new(1,0)
		ribbon.Transparency=NumberSequence.new(.12,1)
		ribbon.Lifetime=.29
		ribbon.MinLength=.025
		ribbon.FaceCamera=true
		ribbon.LightEmission=.78
		ribbon.Enabled=false
		ribbon.Parent=node
		run(lead+.3,function()
			local t=clock()
			local u=if t<2 then (t-j*.047)/1.04 else (t-3.41-j*.022)/.88
			ribbon.Enabled=u>=0 and u<1 and alive()
			if not ribbon.Enabled then return end
			local f,s=axes()
			local ang=j*2.4+u*4.4
			local r=(1-u)^1.1*(3+j*.49)
			node.Position=root.Position:Lerp(blade(),u)+r*(s*math.cos(ang)+f*math.sin(ang)+up*(j*.135-.59+.18*math.sin(ang*2)))
		end,function() node:Destroy() end)
	end
	at(.05,function()
		local lift=poses.LIB.plunge.keys[2][2]
		poses.play(char,{dur=1.14,keys={{0,{}},{.57,lift,"out"},{.88,lift},{1,{}}}})
	end)
	for i,beat in {1.92,3.36} do
		local sign=if i==1 then 1 else -1
		at(beat-.82,function() gesture(if i==1 then "slash1" else "slash2",1.13) end)
		at(beat-.44,function()
			local origin=blade()
			local shell=sculpt("Surf")
			-- A pair of tapering brush wakes twist around the traveling blade.
			-- Twist is spatial, so the dark and lit faces trade places on a side view.
			local tails={}
			for k=1,2 do
				local a,b=Instance.new("Attachment"),Instance.new("Attachment")
				a.Parent=shell
				b.Parent=shell
				local trail=Instance.new("Trail")
				trail.Texture=require(script.Parent.FxTextures).uri("slash_streak")
				trail.Attachment0=a
				trail.Attachment1=b
				trail.Lifetime=if k==1 then .26 else .19
				trail.MinLength=.012
				trail.Enabled=false
				trail.WidthScale=NumberSequence.new({
					NumberSequenceKeypoint.new(0,1),
					NumberSequenceKeypoint.new(.34,.7),
					NumberSequenceKeypoint.new(1,0)})
				trail.Color=if k==1 then ColorSequence.new(tint,pal[1]) else ColorSequence.new(pal[3],hot)
				trail.Transparency=NumberSequence.new(if k==1 then .12 else .24,1)
				trail.LightEmission=if k==1 then .1 else .86
				trail.Parent=shell
				tails[k]={a=a,b=b,trail=trail}
			end
			shell.Color=if i==1 then tint:Lerp(Color3.new(1,1,1),.5) else hot:Lerp(Color3.new(1,1,1),.5)
			run(.63,function(age)
				local u=math.clamp((clock()-beat+.44)/.44,0,1)
				local f,s=axes()
				local p=origin:Lerp(mark(),u)+s*(sign*math.sin(u*math.pi)*1.8)+up*math.sin(u*math.pi)*1.3
				local size=math.sin(math.pi*.8*u)*4+1.2
				shell.Size=Vector3.new(size,size*.38,size*.48)
				shell.CFrame=CFrame.lookAt(p,p+f)*CFrame.Angles(0,0,sign*(.3+1.2*u))
				shell.Transparency=math.clamp((age-.41)*5+.09,0,1)
				for k,edge in tails do
					local turn=u*4.4+math.pi*k
					local radial=Vector3.new(math.sin(turn),math.cos(turn),0)
					edge.a.Position=radial*(size*.36)
					edge.b.Position=-radial*(size*.055)
					edge.trail.Enabled=u<1
				end
			end,function() shell:Destroy() end)
		end)

	end
	at(3.72,function() gesture("slash1",1.64) end)
	-- Radial splinters lift from the ground, fold in toward the mark and
	-- then fly apart. The front quadrant remains open to the camera.
	at(3.53,function()
		local center=mark()
		local f,s=axes()
		local base=math.clamp(info.radius+1.3,2.6,6)
		local impact=Instance.new("PointLight")
		local locus=fxPart(nil,{Name="Resonance",Position=center,Size=Vector3.one*.1,Transparency=1})
		impact.Color=tint
		impact.Range=base*3.5
		impact.Parent=locus
		run(2.05,function(a)
			locus.Position=mark()
			impact.Brightness=math.clamp(1.9*a,0,2.4)*math.clamp((1.98-a)*2,0,1)
		end,function() locus:Destroy() end)
		for j=1,13 do
			local theta=j*2.4
			local dir=f*math.cos(theta)+s*math.sin(theta)
			local crystal=sculpt(if weaponId=="GaleBlade" or weaponId=="Voidrend" then "Surf" else "Strata")
			if weaponId~="StoneBlade" then crystal.Color=def.color:Lerp(Color3.new(1,1,1),.24) end
			local size=.4+.6*(.5+.5*math.cos(j*4.7))
			local orbit=if def.kind=="wave" then 1 else -1
			run(2.16,function(a)
				local u=math.clamp((a-j*.019)/.94,0,1)
				local explode=math.clamp((a-1.32)/.77,0,1)
				local bearing=CFrame.Angles(0,orbit*(u*1.7+explode),0)*dir
				local distance=base*(1.65-.84*u*u+explode*1.95)
				local h= -2.8+u*(2.1+size*3.1)+explode*4-7*explode^2
				local pos=mark()+bearing*distance+up*h
				crystal.CFrame=CFrame.lookAt(pos,pos+bearing)*CFrame.Angles(-.68+u*1.64+explode*2.4,0,.36*math.sin(theta+u*4))
				crystal.Size=Vector3.new(.31,1.34,.47)*size*(.3+u)
				crystal.Transparency=math.max(.06,1-u*3,explode^1.5)
			end,function() crystal:Destroy() end)
		end
	end)
	if not mine or not cam or not hum then return end
	local before,after="DuelRestore","DuelCamera"
	local base:CFrame?=nil
	local rendered:CFrame?=nil
	local function restore()
		if base and cam.CFrame==rendered then cam.CFrame=base end
		base,rendered=nil,nil
	end
	local params=RaycastParams.new()
	params.FilterDescendantsInstances=if enemy then {char,enemy} else {char}
	params.RespectCanCollide=true
	local function ramp(t:number,a:number,b:number)
		local u=math.clamp((t-a)/(b-a),0,1)
		return u*u*(3-2*u)
	end
	local motion=player:GetAttribute("SettingShake")~=0 and not game:GetService("VRService").VREnabled
	-- Select the unobstructed shoulder once to avoid flipping across the
	-- line of action when the opponent crosses the player's forward axis.
	local _, lateral=axes()
	local function room(sign:number)
		local score=0
		for _,u in {0,.45,1} do
			local center=root.Position:Lerp(mark(),u)+up
			local v=lateral*sign*11+up*5
			local hit=workspace:Spherecast(center,.42,v,params)
			score+=if hit then hit.Distance else v.Magnitude
		end
		return score
	end
	local shoulderSide=if room(-1)>room(1)+.45 then -1 else 1
	local sightSide=lateral*shoulderSide
	local lastAim=mark()
	-- Client-only cover fade. Static grass carpets span entire tiles so
	-- don't edit the original meshes or their collision stand-ins.
	local scenery=workspace:FindFirstChild("ForgeDress")
	local candidates:{BasePart}={}
	local fades:{[BasePart]:number}={}
	if scenery and motion then
		for _,obj in scenery:GetDescendants() do
			if obj:IsA("BasePart") and (obj.Position-root.Position).Magnitude<64+obj.Size.Magnitude*.5
				and (obj.Name:match("^PropGrass") or obj.Name:match("^Bush") or obj.Name:match("^Tree") or obj.Name:match("^PropFern")) then
				table.insert(candidates,obj)
			end
		end
	end
	local function clearCover()
		for obj,previous in fades do if obj.Parent then obj.LocalTransparencyModifier=previous end end
		table.clear(fades)
	end
	task.delay(duration+.12,clearCover)
	local function fadeCover(view:Vector3,hero:Vector3,foe:Vector3,t:number,dt:number)
		local fade=ramp(t,0,.32)*(1-ramp(t,duration-.5,duration))
		local function distance(p:Vector3,a:Vector3,b:Vector3)
			local ab=b-a
			return (p-a-ab*math.clamp((p-a):Dot(ab)/math.max(.001,ab:Dot(ab)),0,1)).Magnitude
		end
		for _,obj in candidates do
			if not obj.Parent then continue end
			local p=obj.Position
			local carpet=obj.Name:match("^PropGrass")
			local radius=math.min(10,math.max(obj.Size.X,obj.Size.Z)*.46)
			local gap=if carpet then distance(p,hero,foe)-obj.Size.Magnitude*.5
				else math.min(distance(p,view,hero),distance(p,view,foe))-radius
			local amount=math.clamp((4-gap)/3,0,1)*fade*(if carpet then .96 else .88)
			if amount>0 or fades[obj] then
				local initial=fades[obj] or obj.LocalTransparencyModifier
				fades[obj]=initial
				local alpha=obj.LocalTransparencyModifier
				obj.LocalTransparencyModifier=alpha+(initial+(1-initial)*amount-alpha)*(1-math.exp(-14*dt))
			end
		end
	end
	local lastPos=root.Position
	local windUpdate=0
	player:SetAttribute("BladeWindTarget",lastAim)
	task.delay(duration+.15,function()
		if player.Parent then player:SetAttribute("BladeWindTarget",nil) end
	end)
	local smoothed:Vector3?=nil
	RunService:BindToRenderStep(before,Enum.RenderPriority.Camera.Value-1,restore)
	RunService:BindToRenderStep(after,Enum.RenderPriority.Camera.Value+11,function(dt)
		local t=clock()
		if not alive() or cam~=workspace.CurrentCamera or t>=duration or (root.Position-lastPos).Magnitude>14 then
			restore()
			clearCover()
			player:SetAttribute("BladeWindTarget",nil)
			RunService:UnbindFromRenderStep(before)
			RunService:UnbindFromRenderStep(after)
			return
		end
		local forward=axes()
		if t>windUpdate then windUpdate=t+.08 player:SetAttribute("BladeWindTarget",last) end
		if t<lead+.32 and (hum.Sit==false) then
			player:Move(Vector3.zero,false)
			root.CFrame=CFrame.lookAt(root.Position,root.Position+forward)
		end
		local original=cam.CFrame
		if not motion or cam.CameraSubject~=hum  then return end
		lastAim=lastAim:Lerp(mark(),1-math.exp(-12*dt))
		local hero=root.Position+up*.75
		local foe=lastAim+up*math.clamp(info.radius*.38,.4,2.6)
		local span=(foe-hero).Magnitude
		local dir=(foe-hero)*Vector3.new(1,0,1)
		local f=if dir.Magnitude>1 then dir.Unit else forward
		local side=f:Cross(up).Unit
		if side:Dot(sightSide)<0 then side=-side end
		sightSide=side
		local wide=ramp(t,.67,1.59)
		local close=ramp(t,1.95,2.67)*(1-ramp(t,2.86,3.56))
		local draw=ramp(t,3.49,4.22)*(1-ramp(t,4.39,4.95))
		local finish=ramp(t,4.44,5.18)
		local midpoint=hero:Lerp(foe,.48)
		local frame=hero:Lerp(midpoint,wide):Lerp(foe,close):Lerp(hero,draw):Lerp(foe,finish*.72)
		local dist=math.max(8,span*.72+6+info.radius*.55)
		local shoulder=hero+side*6.1+f*(2.7-t*1.9)+up*2.5
		local dual=midpoint+side*dist+up*(3.5+span*.24)+f*math.sin(t*2)*3
		local reaction=foe+side*(5.5+info.radius*1.7)-f*3+up*3.8
		local release=hero+side*5-f*4.6+up*2.9
		local high=def.kind=="quake" or def.kind=="field"
		local ending=midpoint+side*(if high then 12 else dist*.75)-f*(span*.4+5)+up*(if high then 16 else 6.2)
		local pos=shoulder:Lerp(dual,wide):Lerp(reaction,close):Lerp(release,draw):Lerp(ending,finish)
		smoothed=if smoothed then smoothed:Lerp(pos,1-math.exp(-16*dt)) else pos
		local view=original:Lerp(CFrame.lookAt(smoothed,frame),ramp(t,0,.34)*(1-ramp(t,duration-.56,duration)))
		local ray=view.Position-frame
		if ray.Magnitude<1 then return end
		local hit=workspace:Spherecast(frame,.4,ray,params)
		if hit and hit.Distance<4 then
			local highRay=ray.Unit*3+up*math.max(6,ray.Magnitude*.7)
			hit=workspace:Spherecast(frame,.4,highRay,params)
			ray=highRay
			view=CFrame.lookAt(frame+ray,frame)
		end
		if hit then
			if hit.Distance<2 then return end
			view=CFrame.new(frame+ray.Unit*(hit.Distance-.15))*view.Rotation
		end
		fadeCover(view.Position,hero,foe,t,dt)
		base=original
		cam.CFrame=view
		rendered=cam.CFrame
	end)
end

local function play(caster: Player, weaponId: string, def: any, payload: any)
	local pal = palette(weaponId, def.color)
	local colors = AnimeSlash.colors(pal)
	local accent = pal[4] or def.color
	local main = pal[2]
	local root = rootOf(caster)
	local mine = caster == player
	if typeof(payload)=="table" and payload.miss then
		if not root then return end
		local point=payload.point
		local poses=require(script.Parent.Poses)
		poses.play(caster.Character,if def.kind=="quake" then poses.LIB.plunge else poses.LIB.rift)
		local origin=root.Position
		local travel=point-origin
		if travel.Magnitude>.35 then
			local wake=sculpt("Surf")
			run(.88,function(age)
				local u=math.clamp((age-.24)/.49,0,1)
				local pos=origin:Lerp(point,u)
				wake.CFrame=CFrame.lookAt(pos,pos+travel)*CFrame.Angles(0,0,.4+u)
				wake.Size=Vector3.new(4.6,1.4,1.8)*(.35+.65*math.sin(u*math.pi))
				wake.Transparency=math.clamp(1-math.sin(u*math.pi)*.78,0,1)
			end,function() wake:Destroy() end)
		end
		return
	elseif typeof(payload)=="table" and payload.contact then
		local point=payload.point
		local delta=if root then point-root.Position else -Vector3.zAxis
		local f=if delta.Magnitude>.1 then delta.Unit else -Vector3.zAxis
		local wing=f:Cross(Vector3.yAxis)
		local axis=if wing.Magnitude>.1 then wing.Unit else Vector3.xAxis
		local sign=if payload.contact==1 then 1 else -1
		AnimeSlash.spawn(point,axis,(Vector3.yAxis*sign+f*.35).Unit,math.clamp(payload.radius+2,3,7),colors,{life=.37,quiet=true})
		CombatFx.superImpact(point,if sign==1 then accent else main,.58)
		return
	elseif typeof(payload)=="table" and payload.scene then
		if mine then cutIn(def.name,def.color,payload.duration-math.max(0,workspace:GetServerTimeNow()-payload.epoch)) end
		duel(caster,weaponId,def,payload)
		return
	elseif typeof(payload)=="table" and payload.release then
		payload=payload.data
	elseif mine then
		cutIn(def.name, def.color)
		if root then burstShot(root, def.kind, def.busy, def) end
	end
	local kind = def.kind
	if root and weaponId~="StoneBlade" then
		local poses=require(script.Parent.Poses)
		local style=({wave="rift",quake="plunge",blink="dashslash",strikes="bonk",field="invoke",flurry="prism"})[kind]
		if style then poses.play(caster.Character,poses.LIB[style]) end
	end
	if root and weaponId=="StoneBlade" and (kind=="wave" or kind=="quake") then
		local quake=kind=="quake"
		local poses=require(script.Parent.Poses)
		poses.play(caster.Character,if quake then poses.LIB.plunge else poses.LIB.prism)
		local dir=if quake then root.CFrame.LookVector else payload[2]
		awakening(root,if quake then payload else payload[1],quake,dir,def)
	end
	if kind == "quake" and typeof(payload) == "Vector3" then
		local o = payload
		CombatFx.ring(o, 0.5, 3.5, 0.3, Color3.new(1, 1, 1), 0.3, true)
		for i, r in def.rings do
			local t = 0.32 + (i - 1) * def.gap
			task.delay(t, function()
				CombatFx.ring(o, math.max(0.5, r - 2.5), r + 0.8, 0.35, if i % 2 == 0 then accent else main, 0.6, true)
				if i==1 then CombatFx.dustRing(groundAt(o), 2.6, main:Lerp(Color3.fromRGB(120,110,100),.6)) end
				if mine and i==1 then
					CombatFx.flash(0.09, main)
				end
			end)
			local count = math.floor(r * 1.6)
			for k = 1, count do
				local ang = (k / count) * math.pi * 2 + i * 0.37
				local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
				local at = groundAt(o + out * (r-.65+.62*math.sin(k*7.31+i)))
				spire(at, out, (2.9+r*.21)*(1+.43*math.sin(ang*4+i))+.55*math.random(), if (k + i) % 4 == 0 then accent else main, t + math.random() * 0.05)
			end
		end
		task.delay(0.32, function()
			CombatFx.superImpact(o + Vector3.new(0, 1, 0), main, 1.4)
		end)
	elseif kind == "wave" and typeof(payload) == "table" then
		local from, look = payload[1], payload[2]
		local up = Vector3.yAxis
		local side = look:Cross(up).Unit
		task.delay(0.3, function()
			-- the crescent: horizontal, horns trailing back, flying forward
			local center = from + up * 1.6
			local a = -look * math.cos(math.rad(35)) + side * math.sin(math.rad(35))
			local b = side
			AnimeSlash.spawn(center, a, b, def.width * 0.62, colors, { big = true, life = def.range / def.speed + 0.25, velocity = look * def.speed, quiet = true })
			local a2 = -look * math.cos(math.rad(35)) - side * math.sin(math.rad(35))
			AnimeSlash.spawn(center + up * 0.9, a2, -side, def.width * 0.5, colors, { life = def.range / def.speed + 0.2, velocity = look * def.speed, quiet = true })
			-- the ground tears along its path
			local steps = math.floor(def.range / 3)
			for i = 1, steps do
				local d = i * 3
				task.delay(d / def.speed, function()
					local g = groundAt(from + look * d)
					if i%3==0 then CombatFx.dustRing(g,1.6,main:Lerp(Color3.fromRGB(120,110,100),.5)) end
					if i % 2 == 0 then
						spire(g + side * (math.random() * 2 - 1) * def.width * 0.3, look, 1.6 + math.random(), main, 0)
					end
				end)
			end
		end)
		if mine then
			task.delay(0.3, function()
				CombatFx.flash(.07,main)
			end)
		end
	elseif kind == "flurry" and typeof(payload) == "Vector3" then
		local at = payload + Vector3.new(0, 2.2, 0)
		for i = 1, def.hits do
			task.delay(0.3 + (i - 1) * def.step, function()
				local a, b = randomPlane()
				local off = Vector3.new(math.random() - 0.5, math.random() * 0.6 - 0.3, math.random() - 0.5) * def.radius * 0.5
				AnimeSlash.spawn(at + off, a, b, def.radius * (0.45 + math.random() * 0.35), colors, { life = 0.3, quiet = i % 3 ~= 0 })
				if i % 2 == 0 then
					CombatFx.impactLines(at + off, 4, 2.5, if i % 4 == 0 then accent else Color3.new(1, 1, 1), 0.18)
				end
			end)
		end
		local fin = 0.3 + def.hits * def.step + 0.12
		task.delay(fin, function()
			local a = (Vector3.new(1, 0.25, 0)).Unit
			AnimeSlash.spawn(at, a, Vector3.yAxis, def.radius * 1.15, colors, { big = true, life = 0.55, grow = 0.25 })
			CombatFx.superImpact(at, main, 1.6)
			CombatFx.ring(payload, 1, def.radius + 4, 0.45, accent, 0.5, true)
			CombatFx.dustRing(groundAt(payload), def.radius + 2, main:Lerp(Color3.fromRGB(110, 100, 120), 0.6))
			if mine then
				CombatFx.impactFrame(at)
			end
		end)
	elseif kind == "field" and typeof(payload) == "Vector3" then
		local at = payload
		local thorn = weaponId == "ThornCleaver"
		-- the rune circle
		local rim = fxPart(nil, { Shape = Enum.PartType.Cylinder, Color = main, Transparency = 0.55, Size = Vector3.new(0.08, 0.1, 0.1), CFrame = CFrame.new(groundAt(at) + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90)) })
		local life = 0.3 + def.ticks * def.tick + 0.3
		run(life, function(age, _)
			local open = math.min(1, age / 0.25)
			local fade = math.clamp((age - life + 0.3) / 0.3, 0, 1)
			local d = def.radius * 2 * (1 - (1 - open) ^ 3)
			rim.Size = Vector3.new(0.08, d, d)
			rim.Transparency = 0.55 + 0.45 * fade
		end, function()
			rim:Destroy()
		end)
		for i = 1, def.ticks do
			task.delay(0.3 + (i - 1) * def.tick, function()
				CombatFx.ring(at, def.radius * 0.3, def.radius, 0.3, if i % 2 == 0 then accent else main, 0.25, true)
				-- whirling crescents round the zone, alternating height and direction
				local ang = i * 1.3
				local a = Vector3.new(math.cos(ang), 0, math.sin(ang))
				local b = Vector3.yAxis:Cross(a) * (if i % 2 == 0 then 1 else -1)
				AnimeSlash.spawn(at + Vector3.new(0, 0.8 + (i % 3) * 0.9, 0), a, b, def.radius * (0.7 + (i % 2) * 0.2), colors, { life = 0.4, quiet = true })
				local n = if thorn then 9 else 5
				for k = 1, n do
					local aa = math.random() * math.pi * 2
					local rr = math.sqrt(math.random()) * def.radius
					local out = Vector3.new(math.cos(aa), 0, math.sin(aa))
					if thorn then
						spire(groundAt(at + out * rr), out, 2.4 + math.random() * 2, if k % 3 == 0 then accent else main, 0)
					else
						CombatFx.impactLines(at + out * rr + Vector3.new(0, 1.5, 0), 3, 2, main, 0.14)
					end
				end
			end)
		end
	elseif (kind == "blink" or kind == "strikes") and typeof(payload) == "table" then
		local prev = if root then root.Position else nil
		for i, m in payload do
			local t = 0.3 + (i - 1) * def.step
			task.delay(t, function()
				if typeof(m) ~= "Instance" or not m.Parent then
					return
				end
				local body = (m :: Model).PrimaryPart or (m :: Model):FindFirstChildWhichIsA("BasePart")
				if not body then
					return
				end
				local p = body.Position
				if kind == "blink" then
					local back = if prev then (p - prev) * Vector3.new(1, 0, 1) else Vector3.new(0, 0, 1)
					back = if back.Magnitude > 0.1 then back.Unit else Vector3.new(0, 0, 1)
					local land = p + back * 3.5
					if prev then
						cutLine(prev + Vector3.new(0, 1.5, 0), land + Vector3.new(0, 1.5, 0), main, 0)
					end
					local a, b = randomPlane()
					AnimeSlash.spawn(p + Vector3.new(0, 1.6, 0), a, b, 3.6, colors, {})
					CombatFx.impactLines(p + Vector3.new(0, 1.5, 0), 5, 3, accent, 0.2)
					if caster.Character then
						afterimage(caster.Character, main)
					end
					-- the caster's own client moves the body: it owns its character's physics
					if mine and root and root.Parent then
						root.CFrame = CFrame.lookAt(land + Vector3.new(0, 0.2, 0), Vector3.new(p.X, land.Y + 0.2, p.Z))
						root.AssemblyLinearVelocity = Vector3.zero
					end
					prev = land
				else
					if weaponId == "Voidrend" then
						rift(groundAt(p), accent)
					else
						bolt(p + Vector3.new(math.random() * 6 - 3, 34, math.random() * 6 - 3), p, main)
						bolt(p + Vector3.new(math.random() * 6 - 3, 30, math.random() * 6 - 3), p + Vector3.new(0, 0.5, 0), accent)
					end
					CombatFx.superImpact(p, main, 0.85)
					CombatFx.ring(groundAt(p), 0.5, 4.5, 0.3, accent, 0.3, true)
				end
			end)
		end
	end
end

-- caster: Player; weaponId: the blade; id: the ultimate's id; payload: what the server sent
function UltimateFx.play(caster: Player, weaponId: string, id: string, payload: any)
	local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Nimbara"):WaitForChild("Config"))
	local list = Config.Ultimates[weaponId]
	if not list then
		return
	end
	local def = if list[1].id == id then list[1] elseif list[2] and list[2].id == id then list[2] else nil
	if def then
		play(caster, weaponId, def, payload)
	end
end

function UltimateFx.init()
	local f = Instance.new("Folder")
	f.Name = "UltimateFx"
	f.Parent = workspace
	folder = f
	for _,form in {"Strata","Surf"} do task.spawn(function()
		local ok,msg=pcall(forge,form)
		if not ok then warn("Cloudstone mesh",msg) end
	end) end
	RunService.Heartbeat:Connect(function(dt)
		local i = 1
		while i <= #live do
			local fx = live[i]
			fx.age += dt
			local ok, err = pcall(fx.step, fx.age, dt)
			if ok and fx.age < fx.life then
				i += 1
			else
				if not ok then
					warn("UltimateFx:", err)
				end
				if fx.done then
					fx.done()
				end
				table.remove(live, i)
			end
		end
	end)
end

local _ = TweenService
return UltimateFx
