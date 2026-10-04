--[[
	ToggleBridgePartController

	The single place that flips a generated bridge tile between "unbuilt" and
	"built". A tile is one whole BridgePart clone (see BridgeGenerationController);
	its PrimaryPart is the walkable hitbox tagged Tags.BridgePart.

	Unbuilt: the hitbox carries BuildBridgeConfig.BuiltAttribute = false and
	CanCollide = false, so a player walking onto it drops into the gap, and every
	authored-visible part sits at BuildBridgeConfig.GhostTransparency.
	Built: attribute = true, the hitbox collides (it is the floor), and every
	visible part is back at its authored transparency, which is remembered in an
	OriginalTransparency attribute the first time the tile is seen.

	The visible meshes never collide, built or not - the flat hitbox is the whole
	walking surface, so a lumpy plank mesh can't trip anyone.

	Pure state - no animation lives here, only the BuildBridgeConfig.Sounds.Build
	cue on the unbuilt -> built flip (throttled by BuildMinInterval, since one
	proximity scan can build a whole row). BridgeGenerationController calls
	SetBuilt(tile, false) as it places each tile, BuildBridgeController plays its
	fly-in and calls SetBuilt(tile, true), reverts single tiles with
	SetBuilt(tile, false) once their TileLifetime runs out, and calls ResetAll
	when the player escapes into Bases with eggs so the next trip starts from a
	bare gap. The hitbox -> tile registry exists because those callers hold
	different ends of the tile: generation has the Model, the proximity scan
	only ever gets the hitbox back from a spatial query, and the reset needs
	every tile at once.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local BuildBridgeConfig = require(ReplicatedStorage.Shared.Configs.BuildBridgeConfig)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local ORIGINAL_TRANSPARENCY_ATTRIBUTE = "OriginalTransparency"

--//Cache
local tiles: { [BasePart]: Model } = {} -- hitbox -> the tile Model it belongs to
local lastBuildSound = 0

local ToggleBridgePartController = {}

local function PlayBuildSound()
	local name = BuildBridgeConfig.Sounds.Build
	if typeof(name) ~= "string" or name == "" then
		return
	end
	local now = os.clock()
	if now - lastBuildSound < BuildBridgeConfig.Sounds.BuildMinInterval then
		return
	end
	lastBuildSound = now

	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(name)
	if sound and sound:IsA("Sound") then
		SoundController.PlayLocalSound(sound)
	end
end

-- The transparency `part` was authored with, stamped as an attribute the first
-- time the part is seen (before anything here has changed it), so "built"
-- restores to what was built rather than assuming 0.
function ToggleBridgePartController.GetOriginalTransparency(part: BasePart): number
	local original = part:GetAttribute(ORIGINAL_TRANSPARENCY_ATTRIBUTE)
	if original == nil then
		original = part.Transparency
		part:SetAttribute(ORIGINAL_TRANSPARENCY_ATTRIBUTE, original)
	end
	return original
end

-- Every BasePart of `tile` that was authored visible (Transparency < 1), which is
-- the set both the ghost look and the fly-in effect apply to. Fully invisible
-- parts (the hitbox, any helper volumes) are excluded so they never get ghosted
-- into view.
function ToggleBridgePartController.GetVisibleParts(tile: Model): { BasePart }
	local visibleParts = {}
	for _, part in tile:GetDescendants() do
		if part:IsA("BasePart") and ToggleBridgePartController.GetOriginalTransparency(part) < 1 then
			table.insert(visibleParts, part)
		end
	end
	return visibleParts
end

function ToggleBridgePartController.SetBuilt(tile: Model, built: boolean)
	local hitbox = tile.PrimaryPart
	if not hitbox then
		warn(`[ToggleBridgePart] {tile:GetFullName()} has no PrimaryPart to mark built - skipped`)
		return
	end

	local wasBuilt = hitbox:GetAttribute(BuildBridgeConfig.BuiltAttribute) == true
	hitbox:SetAttribute(BuildBridgeConfig.BuiltAttribute, built)
	hitbox.CanCollide = built
	if built and not wasBuilt then
		PlayBuildSound() -- only the actual unbuilt -> built flip, not a re-assert
	end

	for _, part in ToggleBridgePartController.GetVisibleParts(tile) do
		part.Transparency = if built
			then ToggleBridgePartController.GetOriginalTransparency(part)
			else BuildBridgeConfig.GhostTransparency
		if part ~= hitbox then
			part.CanCollide = false
		end
	end

	if not tiles[hitbox] then
		tiles[hitbox] = tile
		-- Generation's trove destroys the whole grid on refill, which fires this
		-- for every tile, so the registry never outlives the Instances.
		tile.Destroying:Once(function()
			tiles[hitbox] = nil
		end)
	end
end

function ToggleBridgePartController.GetTile(hitbox: BasePart): Model?
	return tiles[hitbox]
end

-- Every registered tile back to unbuilt. SetBuilt(false) never plays the build
-- cue, so a whole bridge resets silently.
function ToggleBridgePartController.ResetAll()
	for _, tile in tiles do
		if tile.Parent then
			ToggleBridgePartController.SetBuilt(tile, false)
		end
	end
end

function ToggleBridgePartController.IsBuilt(hitbox: BasePart): boolean
	return hitbox:GetAttribute(BuildBridgeConfig.BuiltAttribute) == true
end

return ToggleBridgePartController
