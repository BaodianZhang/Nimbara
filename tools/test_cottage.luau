-- Studio playtest helper (run on the Server data model while playing): raises the first player's
-- island to tier 5 and builds a sample cottage through the real placement code, so the house
-- pieces and their trims can be checked visually. Uses the Studio-only ServerStorage.NimbaraDebug hook.
local H = game.ServerStorage:WaitForChild("NimbaraDebug", 15)
H:Invoke("set", "skills.Building.level", 22)
for _ = 1, 4 do
	H:Invoke("set", "coins", 20000)
	H:Invoke("set", "shards", 100)
	H:Invoke("call", "IslandService", "expand")
	task.wait(0.3)
end
H:Invoke("set", "inv.Wood", 900)
H:Invoke("set", "inv.Stone", 900)
H:Invoke("set", "inv.Ore", 50)

local ok, fail = 0, {}
local function place(id, i, k, j, r)
	local s, e = H:Invoke("call", "IslandService", "place", id, i, k, j, r or 0)
	if s then
		ok += 1
	else
		table.insert(fail, id .. "@" .. i .. "," .. k .. "," .. j .. ": " .. tostring(e))
	end
end

-- 5 x 4 cottage, door facing +z, three storeys of wall, gable roof with the ridge along x
local I0, I1, J0, J1 = -9, -5, 7, 10
for k = 0, 2 do
	for i = I0, I1 do
		for j = J0, J1 do
			if i == I0 or i == I1 or j == J0 or j == J1 then
				local front = j == J1
				if front and i == I0 + 2 and k <= 1 then
					if k == 0 then
						place("Door", i, 0, j, 0)
					end
				elseif k == 1 and ((front and (i == I0 + 1 or i == I1 - 1)) or ((i == I0 or i == I1) and (j == J0 + 1 or j == J0 + 2)) or (j == J0 and i == I0 + 2)) then
					place("Glass", i, k, j, 0)
				else
					place("Plank", i, k, j, 0)
				end
			end
		end
	end
end
for i = I0, I1 do
	place("Roof", i, 3, J0, 0)
	place("Roof", i, 3, J1, 2)
	place("Roof", i, 4, J0 + 1, 0)
	place("Roof", i, 4, J0 + 2, 2)
	if i == I0 or i == I1 then
		place("Plank", i, 3, J0 + 1)
		place("Plank", i, 3, J0 + 2)
	end
end
for k = 0, 5 do
	place("Chimney", I1 + 1, k, J0 + 2)
end
-- interior: plank floor with a table standing on it (shares the floor's cell)
for i = I0 + 1, I1 - 1 do
	for j = J0 + 1, J1 - 1 do
		place("Floor", i, 0, j)
	end
end
place("Table", I0 + 1, 0, J0 + 1)
place("Lantern", I0 + 1, 0, J1 + 2)
place("Planter", I0 + 1, 0, J1 + 1)
place("Planter", I1 - 1, 0, J1 + 1)
place("Bench", I1 + 1, 0, J1 + 1, 2)
for i = I0 - 1, I1 + 1 do
	if i ~= I0 + 2 then
		place("Fence", i, 0, J1 + 3)
	end
end
print(("[test_cottage] placed %d, failed %d"):format(ok, #fail))
for _, f in fail do
	print("  " .. f)
end
