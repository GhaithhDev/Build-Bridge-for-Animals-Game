-- Tuning for BridgeGenerationController, which tiles the BridgePart asset across
-- every part tagged Tags.GenerateBridgeParts, locally on each client.
local BridgePartsGenerationConfig = {}

-- Path to the tiled Model, resolved under ReplicatedStorage.Shared.Assets.
-- It must be a Model with a PrimaryPart - the PrimaryPart is both the walkable
-- hitbox and the grid cell size (its X x Z footprint).
BridgePartsGenerationConfig.AssetPath = { "BridgeAssets", "BridgePart" }

-- Name of the client-only Folder created inside each marker to hold its tiles.
BridgePartsGenerationConfig.GeneratedPartsFolderName = "ClientBridgeParts"

-- Extra gap (studs) between tiles on the marker's local X / Z. Anything above 0
-- leaves bare strips between hitboxes that a player can drop through.
BridgePartsGenerationConfig.Padding = Vector2.new(0, 0)

-- Safety cap so a mis-sized marker can't freeze the client with 100k clones.
BridgePartsGenerationConfig.MaxPartsPerBridge = 1000

-- Clones per frame while filling a bridge, so a big grid doesn't hitch on spawn.
BridgePartsGenerationConfig.PartsPerFrame = 40

-- Blank the marker locally once its tiles exist. It stays visible in Studio's
-- edit view for authoring - this only ever runs on the client.
BridgePartsGenerationConfig.HideGenerationPart = true

-- Refill the grid when the marker's Size or CFrame changes. Mainly a Studio
-- iteration nicety; harmless in live games where markers never move.
BridgePartsGenerationConfig.RegenerateOnMarkerChange = true

return BridgePartsGenerationConfig
