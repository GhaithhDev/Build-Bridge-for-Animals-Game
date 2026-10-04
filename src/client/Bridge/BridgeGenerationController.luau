--[[
	BridgeGenerationController

	Treats every part tagged Tags.GenerateBridgeParts as a gap marker and tiles
	Shared.Assets.BridgeAssets.BridgePart across its top face on a grid, purely
	client-side - these Instances only ever exist in the local player's own
	Instance tree, never replicated or visible to anyone else.

	Map authoring:
	  - The marker is a flat anchored Part spanning the gap. Its local X/Z is the
	    deck plane and its top face (+Y) is walking height; tiles sit flush with
	    it. Its Y size doesn't otherwise matter. Rotating it (yaw, or a slope for a
	    ramped bridge) rotates the whole deck with it.
	  - Below the gap goes a separate Tags.BridgeFallZone volume with a
	    ReturnPoint child - see BridgeFallService.

	Grid cells are the X x Z footprint of the asset's PrimaryPart (the walkable
	hitbox), counts are floored, and the grid is centred so the leftover margin
	splits evenly on both axes. Columns run along the marker's X, rows along Z.

	Tiles are placed unbuilt - ToggleBridgePartController.SetBuilt(tile, false)
	ghosts them and turns the hitbox's collision off - and BuildBridgeController
	builds them as the player walks onto the bridge.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local BridgePartsGenerationConfig = require(ReplicatedStorage.Shared.Configs.BridgePartsGenerationConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local ToggleBridgePartController = require(script.Parent.ToggleBridgePartController)

--//Cache
type MarkerState = {
	lifetime: any, -- tag-lifetime connections; destroyed when the marker is untagged
	generation: any, -- sub-trove holding the current grid; cleaned on every refill
	token: number, -- bumped per refill so an in-flight fill knows it was superseded
}

local bridgePartTemplate: Model? = nil
local hitboxSize = Vector3.zero -- the template PrimaryPart's size; X x Z is one grid cell
local pivotOffset = CFrame.identity -- template pivot relative to its hitbox, so tiles place by hitbox
local markers: { [BasePart]: MarkerState } = {}

local BridgeGenerationController = {}

-- `hitboxCFrame` is where the tile's hitbox should end up; the model is pivoted
-- so that holds whatever pivot the asset was authored with.
local function PlaceTile(container: Folder, hitboxCFrame: CFrame)
	local clone = (bridgePartTemplate :: Model):Clone()
	ModelUtils.AnchorModel(clone)

	local hitbox = clone.PrimaryPart :: BasePart

	-- Clones inherit the source's tags, so this is normally a no-op. It's here so
	-- an untagged asset still yields a buildable bridge.
	if not CollectionService:HasTag(hitbox, Tags.BridgePart) then
		CollectionService:AddTag(hitbox, Tags.BridgePart)
	end

	-- BuildBridgeController's scan runs GetPartBoundsInBox and only ever looks at
	-- tagged hitboxes, so keeping the decorative meshes out of spatial queries is
	-- free performance across a whole bridge.
	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") and part ~= hitbox then
			part.CanQuery = false
		end
	end

	-- Ghosted before parenting so a tile never renders solid for a frame.
	ToggleBridgePartController.SetBuilt(clone, false)

	clone:PivotTo(hitboxCFrame * pivotOffset)
	clone.Parent = container
end

-- Rebuilds `marker`'s grid from scratch. Safe to call repeatedly - the previous
-- grid is cleaned first, and the token makes any fill still in flight bail out.
local function GenerateForMarker(marker: BasePart)
	local state = markers[marker]
	if not (state and bridgePartTemplate) then
		return
	end

	state.generation:Clean()
	state.token += 1
	local token = state.token

	local padding = BridgePartsGenerationConfig.Padding
	local stepX = hitboxSize.X + padding.X
	local stepZ = hitboxSize.Z + padding.Y

	local markerSize = marker.Size
	local columns = math.floor(markerSize.X / stepX)
	local rows = math.floor(markerSize.Z / stepZ)

	if columns < 1 or rows < 1 then
		warn(
			`[BridgeGeneration] {marker:GetFullName()} is {markerSize.X} x {markerSize.Z}, smaller than one {stepX} x {stepZ} bridge part - nothing generated`
		)
		return
	end

	local total = columns * rows
	if total > BridgePartsGenerationConfig.MaxPartsPerBridge then
		warn(
			`[BridgeGeneration] {marker:GetFullName()} needs {total} bridge parts ({columns} x {rows}), over the MaxPartsPerBridge cap of {BridgePartsGenerationConfig.MaxPartsPerBridge} - nothing generated`
		)
		return
	end

	local container = Instance.new("Folder")
	container.Name = BridgePartsGenerationConfig.GeneratedPartsFolderName
	container.Parent = marker
	state.generation:Add(container)

	-- Centre the grid on the marker's top face so the floored-away remainder
	-- becomes an even margin on each side rather than a gap along two edges.
	local originX = -(columns - 1) * stepX / 2
	local originZ = -(rows - 1) * stepZ / 2
	local deckY = markerSize.Y / 2 - hitboxSize.Y / 2 -- hitbox top flush with the marker's top
	local markerCFrame = marker.CFrame -- built on the marker's own axes, so rotated markers work

	state.generation:Add(task.spawn(function()
		local placed = 0
		for column = 0, columns - 1 do
			for row = 0, rows - 1 do
				if state.token ~= token then
					return -- superseded by a newer fill
				end

				PlaceTile(container, markerCFrame * CFrame.new(originX + column * stepX, deckY, originZ + row * stepZ))

				placed += 1
				if placed % BridgePartsGenerationConfig.PartsPerFrame == 0 then
					task.wait()
				end
			end
		end

		if BridgePartsGenerationConfig.HideGenerationPart then
			marker.Transparency = 1
			marker.CanQuery = false
			marker.CanCollide = false
		end
	end))
end

local function OnMarkerAdded(marker: Instance)
	if not marker:IsA("BasePart") then
		warn(
			`[BridgeGeneration] {marker:GetFullName()} is tagged {Tags.GenerateBridgeParts} but is a {marker.ClassName}, not a BasePart - skipped`
		)
		return
	end
	if markers[marker] then
		return
	end

	local lifetime = Trove.new()
	markers[marker] = {
		lifetime = lifetime,
		generation = lifetime:Extend(),
		token = 0,
	}

	if BridgePartsGenerationConfig.RegenerateOnMarkerChange then
		-- Deferred so dragging a marker in Studio (which fires CFrame every frame)
		-- collapses into one refill per step instead of one per property write.
		local function QueueRegenerate()
			task.defer(function()
				if markers[marker] then
					GenerateForMarker(marker)
				end
			end)
		end
		lifetime:Connect(marker:GetPropertyChangedSignal("Size"), QueueRegenerate)
		lifetime:Connect(marker:GetPropertyChangedSignal("CFrame"), QueueRegenerate)
	end

	GenerateForMarker(marker)
end

local function OnMarkerRemoved(marker: Instance)
	if not marker:IsA("BasePart") then
		return
	end
	local state = markers[marker]
	if not state then
		return
	end
	markers[marker] = nil
	state.lifetime:Destroy()
end

function BridgeGenerationController.Start()
	-- Waits as long as it takes: Shared.Assets is in the Rojo project, so a segment
	-- that isn't here yet is replicating, not absent.
	local assets = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets" }, "BridgeGeneration")
	local instance = InstanceUtils.AwaitPath(assets, BridgePartsGenerationConfig.AssetPath, "BridgeGeneration")

	if not (instance:IsA("Model") and instance.PrimaryPart) then
		warn(
			`[BridgeGeneration] {instance:GetFullName()} must be a Model with a PrimaryPart (the walkable hitbox) - no bridges will generate`
		)
		return
	end

	bridgePartTemplate = instance
	hitboxSize = instance.PrimaryPart.Size
	pivotOffset = instance.PrimaryPart.CFrame:ToObjectSpace(instance:GetPivot())

	for _, marker in CollectionService:GetTagged(Tags.GenerateBridgeParts) do
		OnMarkerAdded(marker)
	end
	CollectionService:GetInstanceAddedSignal(Tags.GenerateBridgeParts):Connect(OnMarkerAdded)
	CollectionService:GetInstanceRemovedSignal(Tags.GenerateBridgeParts):Connect(OnMarkerRemoved)
end

return BridgeGenerationController
