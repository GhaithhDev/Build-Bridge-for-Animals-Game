--[[
	TeleportPrep

	One step, shared by everything on the server that repositions a player's
	character: detach whatever else is currently driving that character, so the
	PivotTo actually sticks.

	One thing drives it today and would win against a plain PivotTo:
	TreadmillService holds a locked player's network ownership and re-pins them
	to the treadmill anchor every Heartbeat, so an unreleased lock snaps them
	straight back.

	Prepare returns how long the caller should yield before moving, rather than
	yielding itself, so each caller decides whether it can afford it. Releasing
	the lock is server-side and immediate, so today that is
	TeleportConfig.CLIENT_PREP_GRACE (0); it stays a return value so anything
	added here later that needs a client round trip has somewhere to put it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local TeleportConfig = require(ReplicatedStorage.Shared.Configs.TeleportConfig)

--//Services
local TreadmillService = require(ServerScriptService.Server.Plot.TreadmillService)

local TeleportPrep = {}

-- Call before moving player's character. Returns how long to yield before the
-- move - yielding is the caller's choice, see the header.
function TeleportPrep.Prepare(player: Player): number
	-- No-op unless they're on the treadmill; its own release cooldown keeps the
	-- proximity check from grabbing them again before they've moved.
	TreadmillService.ReleaseLock(player)

	return TeleportConfig.CLIENT_PREP_GRACE
end

return TeleportPrep
