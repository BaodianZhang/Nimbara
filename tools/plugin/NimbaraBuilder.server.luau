-- Nimbara Builder (local Studio plugin, user_NimbaraBuilder.rbxmx). Source of truth: tools/plugin in the repo.
-- FitCheck panel: select parts or models, press "Check selection". For every part it reports how far the hitbox
-- stands off the visible mesh (tops and sides), leaks (art with no collision), visible overlaps with the other
-- selected parts, and floating. Markers: red = hitbox stands off / floats, blue = hitbox inside the art or missing.
-- Needs ServerStorage.NimbaraDev.FitCheck in the open place (tools/fitcheck/FitCheck.luau).
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")

local MAX_PARTS = 400
local OVERLAP_MAX = 80

local toolbar = plugin:CreateToolbar("Nimbara Builder")
local button = toolbar:CreateButton("NimbaraFitCheck", "Check hitboxes, overlaps and floating parts", "", "FitCheck")
button.ClickableWhenViewportHidden = true

local info = DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 360, 320, 260, 200)
local widget = plugin:CreateDockWidgetPluginGui("NimbaraFitCheckWidget", info)
widget.Name = "NimbaraFitCheckWidget"
widget.Title = "FitCheck"

local theme = settings().Studio.Theme
local function color(c)
	return theme:GetColor(c)
end

local root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BorderSizePixel = 0
root.Parent = widget
local pad = Instance.new("UIPadding")
pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
pad.Parent = root
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 6)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = root

local function makeButton(name, text, order)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = text
	b.Size = UDim2.new(1, 0, 0, 30)
	b.LayoutOrder = order
	b.AutoButtonColor = true
	b.BorderSizePixel = 0
	b.Font = Enum.Font.SourceSansSemibold
	b.TextSize = 16
	b.Parent = root
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 4)
	c.Parent = b
	return b
end

local runButton = makeButton("CheckSelection", "Check selection", 1)
local clearButton = makeButton("ClearMarkers", "Clear markers", 2)

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "Report"
scroll.Size = UDim2.new(1, 0, 1, -80)
scroll.LayoutOrder = 3
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 6
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new()
scroll.Parent = root
local report = Instance.new("TextLabel")
report.Name = "ReportText"
report.Size = UDim2.new(1, -8, 0, 0)
report.AutomaticSize = Enum.AutomaticSize.Y
report.BackgroundTransparency = 1
report.TextWrapped = true
report.TextXAlignment = Enum.TextXAlignment.Left
report.TextYAlignment = Enum.TextYAlignment.Top
report.Font = Enum.Font.Code
report.TextSize = 13
report.Text = "Select parts or models, then press Check selection."
report.Parent = scroll

local function paint()
	root.BackgroundColor3 = color(Enum.StudioStyleGuideColor.MainBackground)
	scroll.BackgroundColor3 = color(Enum.StudioStyleGuideColor.InputFieldBackground)
	report.TextColor3 = color(Enum.StudioStyleGuideColor.MainText)
	for _, b in { runButton, clearButton } do
		b.BackgroundColor3 = color(Enum.StudioStyleGuideColor.Button)
		b.TextColor3 = color(Enum.StudioStyleGuideColor.ButtonText)
	end
end
paint()
local themeConn = settings().Studio.ThemeChanged:Connect(function()
	theme = settings().Studio.Theme
	paint()
end)

local markers: Folder? = nil
local function clearMarkers()
	if markers then
		markers:Destroy()
		markers = nil
	end
end

-- Moonveil: art below the walkable ground is buried, not a leak
local function groundList(): { Instance }?
	local island = workspace:FindFirstChild("MoonveilSanctuary")
	local safety = island and island:FindFirstChild("Safety")
	if not safety then
		return nil
	end
	local g: { Instance } = { workspace.Terrain }
	for _, f in safety:GetChildren() do
		if string.sub(f.Name, 1, 12) == "GroundTiles_" then
			table.insert(g, f)
		end
	end
	return g
end

local running = false
runButton.Activated:Connect(function()
	if running then
		return
	end
	local module = ServerStorage:FindFirstChild("NimbaraDev") and ServerStorage.NimbaraDev:FindFirstChild("FitCheck")
	if not module then
		report.Text = "ServerStorage.NimbaraDev.FitCheck is missing in this place."
		return
	end
	local parts, seen = {}, {}
	local function add(p)
		if p:IsA("BasePart") and not seen[p] and p.Transparency < 1 and #parts < MAX_PARTS then
			seen[p] = true
			table.insert(parts, p)
		end
	end
	for _, s in Selection:Get() do
		add(s)
		for _, d in s:GetDescendants() do
			add(d)
		end
	end
	if #parts == 0 then
		report.Text = "Nothing visible selected."
		return
	end
	running = true
	runButton.Text = ("Checking %d parts..."):format(#parts)
	clearMarkers()
	task.spawn(function()
		local ok, err = pcall(function()
			local FC = require(module:Clone())
			local rs = FC.run(parts, { ground = groundList(), skipOverlaps = #parts > OVERLAP_MAX })
			local text = FC.summary(rs)
			if #parts > OVERLAP_MAX then
				text ..= ("\n(overlaps skipped above %d parts)"):format(OVERLAP_MAX)
			end
			report.Text = text
			markers = FC.mark(rs, workspace)
			markers.Archivable = false -- never saved with the place
			print("[FitCheck] CSV\n" .. FC.csv(rs))
		end)
		if not ok then
			report.Text = "FitCheck failed: " .. tostring(err)
		end
		running = false
		runButton.Text = "Check selection"
	end)
end)

clearButton.Activated:Connect(clearMarkers)

button.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	button:SetActive(widget.Enabled)
end)

plugin.Unloading:Connect(function()
	clearMarkers()
	themeConn:Disconnect()
end)

-- Repo sync bridge. Scripts run by Studio tools can't reach localhost, but a plugin can (Rojo does), so big files
-- (Blender mesh data) come in through here instead of being pasted. A dev script sets
-- ServerStorage.NimbaraDev.SyncRequest (StringValue) to "relative/path.luau|Service.Path.To.Module[|Class]"; the plugin
-- fetches http://localhost:8765/<path> (tools/devserver.py at the repo root; plugins reach localhost by name only) and
-- writes the script's Source, creating it (a ModuleScript, or the Script/LocalScript named in Class) and missing
-- Folders if needed. The result goes in the value's "Result" attribute. Only localhost, only scripts, only on request.
local HttpService = game:GetService("HttpService")

local function resolve(path: string, class: string): LuaSourceContainer?
	local parts = string.split(path, ".")
	local node: Instance = game:GetService(parts[1])
	for i = 2, #parts - 1 do
		local nxt = node:FindFirstChild(parts[i])
		if not nxt then
			nxt = Instance.new("Folder")
			nxt.Name = parts[i]
			nxt.Parent = node
		end
		node = nxt
	end
	local leaf = parts[#parts]
	local m = node:FindFirstChild(leaf)
	if m and not m:IsA("LuaSourceContainer") then
		return nil
	end
	if not m then
		m = Instance.new(class)
		m.Name = leaf
		m.Parent = node
	end
	return m :: LuaSourceContainer
end

local function serve(req: StringValue)
	local spec = req.Value
	if spec == "" then
		return
	end
	local rel, target, class = string.match(spec, "^([%w_/%.%-]+)|([%w_%.]+)|?(%a*)$")
	if class == "" then
		class = "ModuleScript"
	end
	if not rel or string.find(rel, "%.%.") or not (class == "ModuleScript" or class == "Script" or class == "LocalScript") then
		req:SetAttribute("Result", "bad request")
		return
	end
	local ok, body = pcall(HttpService.GetAsync, HttpService, "http://localhost:8765/" .. rel, true)
	if not ok then
		req:SetAttribute("Result", "fetch failed: " .. tostring(body))
		return
	end
	local okR, m = pcall(resolve, target, class)
	if not okR or not m then
		req:SetAttribute("Result", "bad target")
		return
	end
	local target: any = m
	target.Source = string.gsub(body, "\r\n", "\n") -- the repo's Windows line endings
	req:SetAttribute("Result", "ok " .. #body)
	req.Value = ""
end

-- Uploads (Studio -> disk): a StringValue put in ServerStorage.NimbaraDev.Uploads is posted to the dev server
-- (tools/devserver.py) as tools/blender/out/<its Name>, then removed. Long text goes in StringValues named
-- <Name>.1, <Name>.2, ... (a StringValue holds 200000 characters); they are joined in order.
local function uploads(dev: Instance)
	local q = dev:FindFirstChild("Uploads")
	if not q then
		return
	end
	local groups = {}
	for _, v in q:GetChildren() do
		if v:IsA("StringValue") then
			local name, part = string.match(v.Name, "^([%w_%.%-]-)%.(%d+)$")
			name = name or v.Name
			groups[name] = groups[name] or {}
			table.insert(groups[name], { n = tonumber(part) or 0, v = v })
		end
	end
	for name, list in groups do
		table.sort(list, function(a, b)
			return a.n < b.n
		end)
		local chunks = {}
		for _, e in list do
			table.insert(chunks, e.v.Value)
		end
		local ok, res = pcall(HttpService.PostAsync, HttpService, "http://localhost:8765/upload/" .. name, table.concat(chunks))
		for _, e in list do
			e.v:SetAttribute("Result", if ok then tostring(res) else "upload failed: " .. tostring(res))
			if ok then
				e.v:Destroy()
			end
		end
	end
end

task.spawn(function()
	while true do
		local dev = ServerStorage:FindFirstChild("NimbaraDev")
		if dev then
			pcall(uploads, dev)
		end
		local req = dev and dev:FindFirstChild("SyncRequest")
		if req and req:IsA("StringValue") and req.Value ~= "" then
			local ok, err = pcall(serve, req)
			if not ok then
				req:SetAttribute("Result", "error: " .. tostring(err))
				req.Value = ""
			end
		end
		task.wait(0.5)
	end
end)
