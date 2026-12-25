-- MobPose (client): the one record of what this client itself last wrote to a monster's Root.
--
-- Two client scripts move a monster's anchored Root each frame: MobSmooth glides it between server snapshots,
-- MobFx lays the body's bob, lean and lunge over that. MobSmooth tells a server update from a local one by
-- comparing the replicated CFrame with what was written here; before this record existed it only knew its own
-- writes, took every MobFx bob as a server snapshot and fed it back into the glide. The body then shook a little
-- each frame and the legs, which stride from the body's measured speed, reversed every few frames (task 013:
-- "the monsters legs is glitching"; measured on a Petalwolf: 90-99 leg reversals in 6 s with MobSmooth on, 1-2
-- with it off).

local MobPose = {}

-- root -> the last CFrame any local script wrote to it (weak keys: a streamed-out Root is dropped)
local written: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

function MobPose.write(root: BasePart, cf: CFrame)
	root.CFrame = cf
	written[root] = root.CFrame -- read back: the engine may round what it stores
end

-- true when `cf` (a replicated or current Root CFrame) is one this client wrote itself
function MobPose.isLocal(root: BasePart, cf: CFrame): boolean
	return written[root] == cf
end

return MobPose
