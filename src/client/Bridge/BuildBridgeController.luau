--[[
	BuildBridgeController

	Builds unbuilt bridge tiles (see ToggleBridgePartController) as the local
	player walks onto a bridge. A box scan around the HumanoidRootPart every
	BuildBridgeConfig.CheckInterval picks up any tagged hitbox still marked
	unbuilt - the box reaches below the feet and ahead of the player, so the
	tiles they're about to step on build before they get there. Each such tile
	is flipped to built (walkable) at once and gets a plank fly-in.

	Every tile costs BuildBridgeConfig.WoodCostPerTile Wood, and the build never
	waits on the server for it. Affordability is predicted here as
	serverWood - pending: serverWood is the last authoritative balance we've seen
	(PlayerData.Wood replicating, or BuildBridgeService's ack) and pending is
	what we've already spent that the server hasn't acked yet. A scan builds the
	nearest tiles it can afford at once, adds their cost to pending and fires
	BuildBridgeTiles; the ack settles it (pending drops, serverWood is refreshed).
	Tracking pending separately, rather than just overwriting a cached balance
	on every server update, is what keeps a tree chop that replicates while a
	spend is still in flight from reading as spare Wood. Out of Wood, the tiles
	ahead stay ghosts with no collision and the player falls into the gap
	(BridgeFallService sends them back).

	This is a prediction for honest clients, not an anti-exploit boundary: tiles
	only exist in this Instance tree, so nothing client-side can stop an executor
	from crossing for free. The server settles every request against the real
	balance, so the most a spoofed request can do is burn the sender's own Wood.

	The fly-in never moves the real tile - it's made solid the moment it's
	bought, so a player walking at full speed never outruns their own planks.
	A solid clone of each visible part spawns around the player and flies to the
	part's real CFrame along a quadratic bezier (start -> lifted midpoint ->
	target), tumbling from a random rotation into the authored one, evaluated
	locally per Heartbeat frame the same way HatchExplosionController animates
	the hatch explosion. When the last plank of a tile lands, the clones are
	destroyed. A tile destroyed mid-flight (Studio regeneration) just drops its
	clones.

	Each built tile also expires on its own BuildBridgeConfig.TileLifetime
	seconds after it went up (ExpireTiles, on the scan loop), except while it's
	still inside the player's build box - a tile never vanishes from under the
	player. An expired tile is unbuilt again, so walking onto it rebuilds it.

	Otherwise a built bridge lives until the player escapes with eggs or breaks
	a non-VIP tree. The bridges are all on the Animals side of the border
	(ZoneController); when the server claims carried eggs on an Animals -> Bases
	crossing it fires Bridge.ResetBridge, which resets every tile to unbuilt
	(ToggleBridgePartController.ResetAll) and drops any fly-in still in the air,
	so the next run starts from bare gaps. Crossing empty-handed keeps the
	bridge. TreesService.OnTreeBroken fires the same remote on a non-VIP break.
	The escape reset is server-driven rather than read off the client's carry
	state because the server destroys the eggs on the crossing, often before
	the client's own zone poll notices it.
	The scan itself only runs while the player is in Animals, so a player pacing
	the border can't build the same tiles again right after a reset.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local BuildBridgeConfig = require(ReplicatedStorage.Shared.Configs.BuildBridgeConfig)
local MountConfig = require(ReplicatedStorage.Shared.Configs.MountConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Configs.ZoneConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local ToggleBridgePartController = require(script.Parent.ToggleBridgePartController)
local ZoneController = require(script.Parent.Parent.Zones.ZoneController)
local NotificationController = nil -- resolved in Start from the controllers table

local EFFECTS_FOLDER_NAME = "ClientBuildEffects"
local NOT_ENOUGH_WOOD_MESSAGE = "Not enough Wood"

--//Cache
type Plank = {
	clone: BasePart,
	startCFrame: CFrame,
	peakPosition: Vector3,
	targetCFrame: CFrame,
	transparency: number, -- authored transparency, applied once the plank launches
	startTime: number,
	launched: boolean,
}

type Build = {
	trove: any, -- owns every clone; destroyed on landing or if the tile goes away
	planks: { Plank },
}

local localPlayer: Player
local effectsFolder: Folder
local activeBuilds: { [Model]: Build } = {}
local builtAt: { [Model]: number } = {} -- os.clock() each built tile went up, for TileLifetime

-- Wood prediction (see the header). serverWood only ever takes values the
-- server wrote; pending only ever moves by what this controller sent.
local serverWood = 0
local pending = 0
local lastNotEnoughWoodAt = -math.huge

local BuildBridgeController = {}

local function PredictedWood(): number
	return serverWood - pending
end

-- Throttled like Notify.Throttled on the server: the scan runs every
-- CheckInterval, so a player parked next to tiles they can't afford would
-- otherwise get a toast ten times a second.
local function NotEnoughWood()
	local now = os.clock()
	if now - lastNotEnoughWoodAt < BuildBridgeConfig.NotEnoughWoodCooldown then
		return
	end
	lastNotEnoughWoodAt = now
	if NotificationController then
		NotificationController.Show("error", NOT_ENOUGH_WOOD_MESSAGE)
	end
end

local function RandomOffset(spread: number, includeY: boolean): Vector3
	return Vector3.new(
		(math.random() * 2 - 1) * spread,
		if includeY then (math.random() * 2 - 1) * spread else 0,
		(math.random() * 2 - 1) * spread
	)
end

-- A solid, inert stand-in for `part` that only exists to be flown around: no
-- tags (a cloned hitbox would otherwise carry Tags.BridgePart and get picked up
-- by the scan), nothing physical, and no nested parts - every visible part
-- gets its own plank, so any BaseParts parented under this one would be
-- duplicates. Surface appearances / decals / textures are kept so it looks
-- like the real thing.
local function CreatePlankClone(part: BasePart): BasePart
	local clone = part:Clone()
	for _, tag in clone:GetTags() do
		clone:RemoveTag(tag)
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Model") then
			descendant:Destroy()
		end
	end
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.Transparency = 1 -- hidden until its own start time
	return clone
end

-- Builds `tile` and queues its fly-in, launching planks from `origin` after
-- `delay` seconds (plus BuildBridgeConfig.PartStagger per plank). StepBuilds
-- drops the clones once the last plank lands.
local function StartBuild(tile: Model, origin: Vector3, delay: number)
	-- Walkable right away (see the header); the fly-in is only decoration.
	ToggleBridgePartController.SetBuilt(tile, true)
	builtAt[tile] = os.clock()
	local visibleParts = ToggleBridgePartController.GetVisibleParts(tile)
	if #visibleParts == 0 then
		return -- nothing to fly
	end

	local trove = Trove.new()
	local planks: { Plank } = {}
	local now = os.clock()

	for index, part in visibleParts do
		local targetCFrame = part.CFrame -- tiles are anchored, so this is the authored slot
		local startPosition = origin + RandomOffset(BuildBridgeConfig.SpawnSpread, true)
		local startCFrame = CFrame.new(startPosition)
			* CFrame.Angles(math.random() * math.pi * 2, math.random() * math.pi * 2, math.random() * math.pi * 2)

		-- Peak control point: lifted above the midpoint, with a horizontal jitter
		-- so a batch of planks fans out instead of riding one shared arc.
		local peakPosition = (startPosition + targetCFrame.Position) / 2
			+ Vector3.new(0, BuildBridgeConfig.ArcHeight, 0)
			+ RandomOffset(BuildBridgeConfig.ArcJitter, false)

		local clone = CreatePlankClone(part)
		clone.CFrame = startCFrame
		clone.Parent = effectsFolder
		trove:Add(clone)

		table.insert(planks, {
			clone = clone,
			startCFrame = startCFrame,
			peakPosition = peakPosition,
			targetCFrame = targetCFrame,
			transparency = ToggleBridgePartController.GetOriginalTransparency(part),
			startTime = now + delay + (index - 1) * BuildBridgeConfig.PartStagger,
			launched = false,
		})
	end

	activeBuilds[tile] = { trove = trove, planks = planks }
end

local function StepBuilds()
	local now = os.clock()

	for tile, build in activeBuilds do
		if not tile.Parent then
			build.trove:Destroy()
			activeBuilds[tile] = nil
			continue
		end

		local allLanded = true
		for _, plank in build.planks do
			local t = math.clamp((now - plank.startTime) / BuildBridgeConfig.FlightTime, 0, 1)
			if t <= 0 then
				allLanded = false
				continue -- still waiting on its stagger, still hidden
			end

			if not plank.launched then
				plank.launched = true
				plank.clone.Transparency = plank.transparency
			end

			-- Ease the curve parameter, not the positions, so the plank leaves the
			-- player gently and settles into its slot rather than slamming in.
			local alpha = TweenService:GetValue(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			local oneMinusAlpha = 1 - alpha

			-- Real quadratic bezier: B(t) = (1-t)^2 P0 + 2(1-t)t P1 + t^2 P2.
			local position = plank.startCFrame.Position * (oneMinusAlpha * oneMinusAlpha)
				+ plank.peakPosition * (2 * oneMinusAlpha * alpha)
				+ plank.targetCFrame.Position * (alpha * alpha)

			-- Rotation slerps from the random tumble to the authored orientation.
			plank.clone.CFrame = CFrame.new(position)
				* plank.startCFrame.Rotation:Lerp(plank.targetCFrame.Rotation, alpha)

			if t < 1 then
				allLanded = false
			end
		end

		if allLanded then
			build.trove:Destroy()
			activeBuilds[tile] = nil
		end
	end
end

-- Drops every fly-in still in the air. The real tiles are untouched here -
-- StartBuild already flipped them built, so the caller decides what they become.
local function CancelBuilds()
	for _, build in activeBuilds do
		build.trove:Destroy()
	end
	table.clear(activeBuilds)
end

-- The player banked eggs in Bases (Bridge.ResetBridge from ZoneTrackerService)
-- or broke a non-VIP tree (from TreesService): the whole bridge goes back to
-- unbuilt, and every per-tile timer with it.
-- Wood already spent on a tile stays spent (the server settled it), so
-- serverWood / pending are left alone.
local function ResetTiles()
	CancelBuilds()
	table.clear(builtAt)
	ToggleBridgePartController.ResetAll()
end

-- Every tile hitbox inside the player's build box, built or not. Decorative
-- tile parts are CanQuery = false (see BridgeGenerationController), so the only
-- tile parts this returns are the hitboxes themselves. A rider's root sits
-- MountLift studs higher than on foot, so the box drops by that much to still
-- reach the deck under the mount's feet.
local function QueryNearbyHitboxes(rootPart: BasePart): { BasePart }
	local hitboxes = {}
	local mountLift = localPlayer:GetAttribute(MountConfig.MOUNT_LIFT_ATTRIBUTE) or 0
	local boxCFrame = rootPart.CFrame * CFrame.new(0, -mountLift, 0)
	for _, part in Workspace:GetPartBoundsInBox(boxCFrame, BuildBridgeConfig.BuildRadius) do
		if CollectionService:HasTag(part, Tags.BridgePart) then
			table.insert(hitboxes, part)
		end
	end
	return hitboxes
end

-- Reverts each tile that has been built for TileLifetime seconds, one at a
-- time - the other half of a tile's lifetime next to ResetTiles. Runs on the
-- scan loop, so expiry lands within one CheckInterval. A tile in `nearby` (the
-- player's build box) is left for a later pass, so nothing expires underfoot.
-- Like ResetTiles, no Wood comes back.
local function ExpireTiles(nearby: { [Model]: boolean })
	local now = os.clock()
	for tile, time in builtAt do -- nil-ing the current key mid-traversal is fine in Luau
		if not tile.Parent then
			builtAt[tile] = nil -- destroyed by a generation refill
		elseif now - time >= BuildBridgeConfig.TileLifetime and not nearby[tile] then
			builtAt[tile] = nil
			local build = activeBuilds[tile]
			if build then
				build.trove:Destroy()
				activeBuilds[tile] = nil
			end
			ToggleBridgePartController.SetBuilt(tile, false)
		end
	end
end

local function ScanForBuilds(rootPart: BasePart, hitboxes: { BasePart })
	-- Only ever build from inside Animals (see the header). nil - no border or
	-- character resolved yet - counts as "not there", there's nothing to build against.
	if ZoneController.GetZone() ~= ZoneConfig.Zones.Animals then
		return
	end

	local origin = rootPart.Position

	local candidates: { { tile: Model, distance: number } } = {}
	for _, hitbox in hitboxes do
		if ToggleBridgePartController.IsBuilt(hitbox) then
			continue
		end
		local tile = ToggleBridgePartController.GetTile(hitbox)
		if not tile or activeBuilds[tile] then
			continue
		end
		table.insert(candidates, { tile = tile, distance = (hitbox.Position - origin).Magnitude })
	end

	if #candidates == 0 then
		return
	end

	-- Nearest first, so the tile underfoot and the ones just ahead are the ones
	-- that get built when Wood cuts a batch short.
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)

	local cost = math.max(BuildBridgeConfig.WoodCostPerTile, 0)
	-- The tutorial's first trip builds whatever Wood is left (see
	-- TutorialConfig.FreeBridgeSections); the server still deducts what exists.
	local free = localPlayer:GetAttribute(TutorialConfig.FreeBridgeAttribute) == true
	local affordable = if cost == 0 or free then #candidates else math.floor(PredictedWood() / cost)
	local count = math.min(#candidates, affordable)
	if count <= 0 then
		NotEnoughWood()
		return
	end

	for index = 1, count do
		StartBuild(candidates[index].tile, origin, (index - 1) * BuildBridgeConfig.TileStagger)
	end

	-- Spent locally the moment the tiles go up; the ack brings pending back down.
	-- Fired after the builds so a slow remote can never delay the fly-in.
	pending += count * cost
	Net:RemoteEvent(RemoteConfig.Bridge.BuildTiles.Name):FireServer(count)

	if count < #candidates then
		NotEnoughWood() -- ran out partway through the batch
	end
end

-- One scan-loop step: a single box query feeds both expiry (what not to pull
-- out from under the player) and building (what to put in front of them).
local function Tick()
	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		ExpireTiles({})
		return
	end

	local hitboxes = QueryNearbyHitboxes(rootPart)
	local nearby: { [Model]: boolean } = {}
	for _, hitbox in hitboxes do
		local tile = ToggleBridgePartController.GetTile(hitbox)
		if tile then
			nearby[tile] = true
		end
	end

	ExpireTiles(nearby)
	ScanForBuilds(rootPart, hitboxes)
end

local function OnBuildTilesAck(requestedCost: any, newWood: any)
	if typeof(requestedCost) == "number" then
		pending = math.max(pending - requestedCost, 0)
	end
	if typeof(newWood) == "number" then
		serverWood = newWood
	end
end

function BuildBridgeController.Start(controllers)
	localPlayer = Players.LocalPlayer
	if not localPlayer then
		warn("Player isn't found, can't start BuildBridgeController")
		return
	end
	NotificationController = controllers and controllers.NotificationController

	-- Non-blocking, and deliberately not a precondition for anything below: Wood is
	-- in the profile template so it will replicate, and until it does the
	-- prediction reads 0, which is the honest answer rather than a reason to
	-- disable building for the session.
	PlayerDataClient.Observe("Wood", function(value: number)
		serverWood = value -- chops, admin commands, and our own spends landing
	end)

	Net:Connect(RemoteConfig.Bridge.BuildTilesAck.Name, OnBuildTilesAck)

	Net:Connect(RemoteConfig.Bridge.ResetBridge.Name, ResetTiles)

	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = EFFECTS_FOLDER_NAME
	effectsFolder.Parent = Workspace

	RunService.Heartbeat:Connect(StepBuilds)

	task.spawn(function()
		while true do
			Tick()
			task.wait(BuildBridgeConfig.CheckInterval)
		end
	end)
end

return BuildBridgeController
