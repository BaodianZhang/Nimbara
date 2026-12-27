--!strict
-- The Wardrobe's "Title" section: which earned title floats over your head. Kept out of Client.client.luau,
-- whose main chunk is at Luau's local-register limit.
--   TitlePicker.render(content, order, deps)
--     deps = { state, UI, C, new, call, refresh }   (refresh redraws the Wardrobe window)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Titles = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Titles"))

local TitlePicker = {}

function TitlePicker.render(content: Instance, order: number, deps: any)
	local UI, C, new = deps.UI, deps.C, deps.new
	local player = Players.LocalPlayer
	local earned = Titles.earned(deps.state and deps.state.hunts)
	UI.label({ Text = "Title", FontFace = UI.Bold, TextSize = 16, Size = UDim2.new(1, -8, 0, 20), LayoutOrder = order, Parent = content })
	if #earned == 0 then
		UI.label({ Text = "Defeat 10 of any monster to earn your first title.", TextSize = 14, TextColor3 = C.sub, Size = UDim2.new(1, -8, 0, 20), LayoutOrder = order + 1, Parent = content })
		return
	end
	local choice = player:GetAttribute("TitleChoice") or "auto"
	local grid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order + 1, Parent = content }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(176, 32), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local options = { { "Best title", "auto", false } }
	for _, e in earned do
		table.insert(options, { e.title, e.title, e.moon == true })
	end
	table.insert(options, { "No title", "none", false })
	for i, o in options do
		local selected = choice == o[2]
		local b = new("TextButton", {
			Text = o[1], FontFace = UI.Bold, TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = if o[3] then Color3.fromRGB(200, 222, 255) else C.text, BackgroundColor3 = C.panel2, AutoButtonColor = true, LayoutOrder = i, Parent = grid,
		}, { UI.corner(8), new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }) })
		new("UIStroke", { Color = if selected then C.gold else Color3.new(1, 1, 1), Thickness = if selected then 3 else 1, Transparency = if selected then 0 else 0.85, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
		if not selected then
			b.Activated:Connect(function()
				task.spawn(function()
					deps.call("SetTitle", o[2])
					task.wait(0.25)
					deps.refresh()
				end)
			end)
		end
	end
end

return TitlePicker
