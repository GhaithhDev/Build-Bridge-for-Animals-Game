--!strict
--[[
	BridgeFallService

	Sends a player who drops into a gap back to its edge. Bridges are
	client-only (BridgeGenerationController), so walking onto a tile you
	couldn't afford - or one that was never built - means falling through it;
	this is what catches the fall.

	Map authoring: under each gap goes an anchored, CanCollide = false,
	transparent Part tagged Tags.BridgeFallZone that fills the chasm, with a
	child named BuildBridgeConfig.FallReturnPointName (a BasePart or an
	Attachment) standing on the near, Bases-side edge. A zone without one is
	warned about once and ignored.

	Every FallCheckInterval each character's HumanoidRootPart is tested against
	every zone (in the zone's own axes, so rotated volumes work). On a hit the
	player is teleported onto the return point through
	PlayerTeleportService.TeleportToCFrame and *then* force-drops whatever eggs
	they were carrying, so the eggs land on the edge where they can be picked up
	again instead of vanishing into the chasm. FallCooldown keeps one fall from
	firing twice while the teleport replicates.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local BuildBridgeConfig = require(ReplicatedStorage.Shared.Configs.BuildBridgeConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
-- Injected in Start() from Services rather than require()d here, the same way
-- BatsService takes its cross-service dependencies, so this stays out of their
-- require chains.
local CarryEggsService: any
local PlayerTeleportService: any

local BridgeFallService = {}

local lastFallAt: { [Player]: number } = {}
local warnedZones: { [BasePart]: boolean } = {}

local function GetReturnCFrame(zone: BasePart): CFrame?
	local point = zone:FindFirstChild(BuildBridgeConfig.FallReturnPointName)
	if point and point:IsA("BasePart") then
		return point.CFrame
	elseif point and point:IsA("Attachment") then
		return point.WorldCFrame
	end

	if not warnedZones[zone] then
		warnedZones[zone] = true
		warn(
			`[BridgeFall] {zone:GetFullName()} is tagged {Tags.BridgeFallZone} but has no {BuildBridgeConfig.FallReturnPointName} BasePart/Attachment child - falls into it are ignored`
		)
	end
	return nil
end

local function IsInside(zone: BasePart, position: Vector3): boolean
	local localPosition = zone.CFrame:PointToObjectSpace(position)
	local half = zone.Size / 2
	return math.abs(localPosition.X) <= half.X
		and math.abs(localPosition.Y) <= half.Y
		and math.abs(localPosition.Z) <= half.Z
end

local function SendBack(player: Player, rig: Model, returnCFrame: CFrame)
	lastFallAt[player] = os.clock()

	if not PlayerTeleportService.TeleportToCFrame(player, returnCFrame) then
		return
	end

	-- After the teleport, so the drop's ground raycast finds the edge.
	local dropped = CarryEggsService.ForceDropEggs(rig)
	if #dropped > 0 then
		Notify.Send(player, "error", BuildBridgeConfig.FallEggsDroppedMessage)
	end
end

local function CheckPlayers()
	local zones = CollectionService:GetTagged(Tags.BridgeFallZone)
	if #zones == 0 then
		return
	end

	local now = os.clock()
	for _, player in Players:GetPlayers() do
		if now - (lastFallAt[player] or -math.huge) < BuildBridgeConfig.FallCooldown then
			continue
		end

		local rig = player.Character
		local rootPart = rig and rig:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (rig and rootPart) then
			continue
		end

		for _, zone in zones do
			if not zone:IsA("BasePart") or not IsInside(zone, rootPart.Position) then
				continue
			end
			local returnCFrame = GetReturnCFrame(zone)
			if returnCFrame then
				SendBack(player, rig, returnCFrame)
				break
			end
		end
	end
end

function BridgeFallService.Start(Services)
	CarryEggsService = Services.CarryEggsService
	PlayerTeleportService = Services.PlayerTeleportService

	Players.PlayerRemoving:Connect(function(player)
		lastFallAt[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(BuildBridgeConfig.FallCheckInterval)
			CheckPlayers()
		end
	end)
end

return BridgeFallService
