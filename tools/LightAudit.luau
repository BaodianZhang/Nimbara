--!nocheck
-- LightAudit (dev tool, 2026-12-28): how hard is a spot lit, and by what?
--
--   local LA = require(ServerStorage.NimbaraDev.LightAudit)
--   print(LA.report(position))            -- one spot
--   print(LA.player(player))              -- where a player stands (their own carried lantern included)
--
-- For a spot it lists every enabled PointLight / SpotLight / SurfaceLight that reaches it, with an estimate of how
-- much light it throws there (Brightness x (1 - distance / Range), Roblox's falloff is close to that), the sum, and
-- the scene-wide numbers that decide how bright a character reads: Lighting.Brightness, ExposureCompensation,
-- EnvironmentSpecularScale (shine on skin and clothes) and the bloom threshold (how easily a bright shirt glows).
-- Flags: a single light over 0.5 on the spot, a sum over 0.9, a light within 4 studs, bloom threshold under 1.2 with
-- a sum over 0.5 (a lit player will bloom), specular over 0.35, exposure over 0.15.
local Lighting = game:GetService("Lighting")

local LA = {}

local function lightPos(l: Light): Vector3?
	local p = l.Parent
	if p and p:IsA("Attachment") then
		return p.WorldPosition
	elseif p and p:IsA("BasePart") then
		return p.Position
	end
	return nil
end

function LA.lights(pos: Vector3)
	local list = {}
	for _, d in workspace:GetDescendants() do
		if d:IsA("Light") and d.Enabled and d.Brightness > 0 then
			local lp = lightPos(d)
			if lp then
				local dist = (lp - pos).Magnitude
				local range = (d :: any).Range or 0
				if dist < range then
					local k = d.Brightness * (1 - dist / range)
					if d:IsA("SpotLight") then
						-- outside the cone counts for little
						local face = Vector3.FromNormalId((d :: SpotLight).Face)
						local holder = d.Parent
						local cf = if holder:IsA("Attachment") then holder.WorldCFrame else (holder :: BasePart).CFrame
						local dir = cf:VectorToWorldSpace(face)
						local to = (pos - lp)
						if to.Magnitude > 0.01 and math.deg(math.acos(math.clamp(dir:Dot(to.Unit), -1, 1))) > (d :: SpotLight).Angle / 2 then
							k *= 0.1
						end
					end
					table.insert(list, { light = d, dist = dist, k = k })
				end
			end
		end
	end
	table.sort(list, function(a, b)
		return a.k > b.k
	end)
	return list
end

function LA.report(pos: Vector3, label: string?): string
	local out = {}
	local list = LA.lights(pos)
	local sum = 0
	for _, e in list do
		sum += e.k
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	local flags = {}
	table.insert(out, string.format("%s at %.0f,%.0f,%.0f  sun %.2f  exposure %.2f  specular %.2f  bloom thr %s int %s  lights %.2f (%d)",
		label or "spot", pos.X, pos.Y, pos.Z, Lighting.Brightness, Lighting.ExposureCompensation, Lighting.EnvironmentSpecularScale,
		bloom and string.format("%.2f", bloom.Threshold) or "-", bloom and string.format("%.2f", bloom.Intensity) or "-", sum, #list))
	for i, e in list do
		if i > 8 then
			break
		end
		table.insert(out, string.format("   %.2f  %s B%.2f R%.0f  %.1f studs  %s", e.k, e.light.ClassName, e.light.Brightness, (e.light :: any).Range, e.dist, e.light:GetFullName():sub(-60)))
		if e.k > 0.5 then
			table.insert(flags, "strong light " .. e.light.Parent.Name)
		end
		if e.dist < 4 then
			table.insert(flags, "light very close: " .. e.light.Parent.Name)
		end
	end
	if sum > 0.9 then
		table.insert(flags, "too much local light")
	end
	if bloom and bloom.Threshold < 1.2 and sum > 0.5 then
		table.insert(flags, "a lit player will bloom")
	end
	if Lighting.EnvironmentSpecularScale > 0.35 then
		table.insert(flags, "shiny skin/clothes (specular)")
	end
	if Lighting.ExposureCompensation > 0.15 then
		table.insert(flags, "exposure high")
	end
	table.insert(out, "   flags: " .. (if #flags > 0 then table.concat(flags, "; ") else "none"))
	return table.concat(out, "\n")
end

function LA.player(p: Player): string
	local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return p.Name .. ": no character"
	end
	return LA.report((root :: BasePart).Position, p.Name)
end

return LA
