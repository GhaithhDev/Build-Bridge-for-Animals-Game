--[[
	WalkSpeedService

	The only writer of a player's Humanoid.WalkSpeed: CarrySpeedConfig's
	BASE_WALK_SPEED, scaled down while they're escaping with an egg by the
	egg's own area (CarrySpeedConfig). Applied on CharacterAdded, and
	re-applied by CarryEggsService whenever what they're carrying changes - so
	anything that changes a carry calls Apply rather than touching the Humanoid.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local CarrySpeedConfig = require(ReplicatedStorage.Shared.Configs.CarrySpeedConfig)

--//Services
-- The carried-egg registry, read straight off AreaEggsService rather than
-- through CarryEggsService: that one requires this service (to ask for a
-- WalkSpeed recompute the moment a carry starts or ends), so requiring it back
-- would close a cycle. AreaEggsService owns the table either way.
local AreaEggsService = require(ServerScriptService.Server.Eggs.AreaEggsService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local KnockbackService = require(ServerScriptService.Server.Combat.KnockbackService)

local WalkSpeedService = {}

-- How much the eggs they're escaping with slow them, by the area the harshest
-- one came from (CarrySpeedConfig). 1 for empty hands, and for an egg whose
-- area has no entry configured.
--
-- Deliberately the slowest egg rather than the product of all of them: the
-- carry-capacity upgrade is bought to haul more per run, and stacking 0.6 five
-- times would leave a full load unable to outrun any guard.
local function GetCarrySpeedModifier(character: Model): number
	local egg = AreaEggsService.GetSlowestCarried(character)
	if not egg then
		return 1
	end
	return CarrySpeedConfig.GetModifier(egg:GetAttribute("Area"))
end

function WalkSpeedService.Apply(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local walkSpeed = CarrySpeedConfig.BASE_WALK_SPEED * GetCarrySpeedModifier(character)

	-- A stun owns the Humanoid's WalkSpeed until it hands back the snapshot it
	-- took on the first hit, so writing it here would be undone on restore -
	-- and undone to the speed from *before* the egg changed hands, leaving
	-- someone who picked up or lost an egg mid-ragdoll on the wrong speed.
	-- Correcting the snapshot is what actually sticks.
	if KnockbackService.IsStunned(character) then
		KnockbackService.UpdateStunnedWalkSpeed(character, walkSpeed)
		return
	end

	humanoid.WalkSpeed = walkSpeed
end

local function SetupPlayer(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	local function OnCharacterAdded(character: Model)
		character:WaitForChild("Humanoid")
		WalkSpeedService.Apply(player)
	end

	if player.Character then
		task.spawn(OnCharacterAdded, player.Character)
	end
	player.CharacterAdded:Connect(OnCharacterAdded)
end

function WalkSpeedService.Start()
	for _, player in Players:GetPlayers() do
		task.spawn(SetupPlayer, player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
end

return WalkSpeedService
