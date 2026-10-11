--!strict
--[[
	BuildBridgeService

	The server half of building bridge tiles: it charges Wood for them. Tiles
	themselves are client-only (BridgeGenerationController tiles them into each
	player's own Instance tree, BuildBridgeController builds them), so the server
	never sees a tile and can't gate crossing itself - the same position
	TreesService is in with trees. What it does own is the Wood stat, and that is
	all this service guards: a request is settled against the real balance, so
	Wood can never go negative and never be gained here, whatever the client sent.

	The client doesn't wait on us. BuildBridgeController predicts affordability
	from its own copy of the stat, builds at once, and fires BuildBridgeTiles with
	the tile count. We deduct BuildBridgeConfig.WoodCostPerTile per tile (as many
	as the balance covers) through DataManager.Add, which syncs PlayerData.Wood
	and the leaderstat - and, through that value, WoodPlanksService's back-pile -
	then ack with the authoritative balance so the client's prediction can drop
	the request from its in-flight total. Always acked, even when nothing could be
	deducted, or that in-flight total would never come back down.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local BuildBridgeConfig = require(ReplicatedStorage.Shared.Configs.BuildBridgeConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local BuildBridgeService = {}

local function OnBuildTiles(player: Player, tileCount: any)
	if typeof(tileCount) ~= "number" or tileCount ~= tileCount then
		return -- not a number, or NaN
	end
	local count = math.clamp(math.floor(tileCount), 0, BuildBridgeConfig.MaxTilesPerRequest)
	local cost = math.max(BuildBridgeConfig.WoodCostPerTile, 0)
	local requestedCost = count * cost

	local wood = DataManager.Get(player, "Wood")
	if typeof(wood) ~= "number" then
		return -- profile not loaded (or already released); nothing to settle against
	end

	-- No yield between this Get and the Add below, so two requests from one
	-- player can't interleave and take the balance below zero.
	local granted = if cost == 0 then count else math.min(count, math.floor(wood / cost))
	-- Expected while the tutorial lets the first trip build past the balance.
	local free = player:GetAttribute(TutorialConfig.FreeBridgeAttribute) == true
	if granted < count and RunService:IsStudio() and not free then
		warn(`[BuildBridge] {player.Name} built {count} tiles with Wood for {granted} - deducting what exists`)
	end
	if granted > 0 then
		DataManager.Add(player, "Wood", -granted * cost)
	end

	Net:RemoteEvent(RemoteConfig.Bridge.BuildTilesAck.Name)
		:FireClient(player, requestedCost, DataManager.Get(player, "Wood"))
end

function BuildBridgeService.Start()
	Net:Connect(RemoteConfig.Bridge.BuildTiles.Name, OnBuildTiles)
end

return BuildBridgeService
