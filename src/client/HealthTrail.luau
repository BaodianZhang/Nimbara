-- Smooth health loss for a health bar (task 016). One object per bar; it only decides lengths, as
-- fractions 0..1, and the bar draws them:
--   shown - the main fill. It eases to the new health over about 120 ms, always moving on from what
--           is on screen now, so a fast combo never makes it jump backward.
--   trail - the white "recent loss" segment behind the fill. It waits 180 ms after the last hit, then
--           drains to the fill over 280 ms. Hits keep it waiting, but not for ever: 0.6 s into a
--           sustained combo it starts catching up anyway. A heal drops the stale loss at once, and so
--           does death; reset() snaps everything for a respawn or a new target.
-- Feed it confirmed health only (the Humanoid's health, the server's HP attribute); it never touches
-- damage or health values themselves.
local HealthTrail = {}
HealthTrail.__index = HealthTrail

local EASE = 0.04 -- time constant of the main fill: about 95% of the way there in 120 ms
local HOLD = 0.18 -- the white segment waits this long after the latest hit
local DRAIN = 0.28 -- then drains over this long
local SUSTAIN = 0.6 -- a combo can keep it waiting for at most this long
local EPS = 1e-4

export type Trail = typeof(setmetatable(
	{} :: { shown: number, trail: number, target: number, hitAt: number, lossAt: number, rate: number },
	HealthTrail
))

function HealthTrail.new(frac: number): Trail
	return setmetatable({ shown = frac, trail = frac, target = frac, hitAt = -100, lossAt = -100, rate = 0 }, HealthTrail)
end

-- snap to a value with no animation (respawn, a different target, first sight)
function HealthTrail.reset(self: Trail, frac: number)
	self.shown, self.trail, self.target, self.rate = frac, frac, frac, 0
	self.hitAt, self.lossAt = -100, -100
end

-- the confirmed health fraction, every frame or whenever it changes
function HealthTrail.set(self: Trail, frac: number, now: number)
	frac = math.clamp(frac, 0, 1)
	if frac < self.target - EPS then
		if self.trail <= self.shown + EPS then
			self.lossAt = now -- a fresh loss starts
		end
		self.hitAt = now
		self.rate = 0 -- the next drain is timed from the gap as it stands then
	elseif frac > self.target + EPS then
		self.trail = math.min(self.trail, self.shown) -- healing: the old loss no longer means anything
		self.rate = 0
	end
	self.target = frac
end

-- advance by dt seconds; returns the fill and trail fractions to draw
function HealthTrail.step(self: Trail, now: number, dt: number): (number, number)
	local gap = self.target - self.shown
	if math.abs(gap) < 0.002 then
		self.shown = self.target
	else
		self.shown += gap * (1 - math.exp(-math.max(dt, 0) / EASE))
	end
	if self.trail > self.shown + EPS then
		local waiting = now - self.hitAt < HOLD and now - self.lossAt < SUSTAIN
		if not waiting then
			if self.rate <= 0 then
				self.rate = math.max(0.05, (self.trail - self.target) / DRAIN)
			end
			self.trail -= self.rate * dt
		end
	end
	if self.trail <= self.shown or self.target <= 0 then -- (dead: no white left hanging)
		self.trail = self.shown
		self.rate = 0
	end
	return self.shown, self.trail
end

return HealthTrail
