-- Tuning for the unbuilt -> built lifecycle of generated bridge tiles: how an
-- unbuilt tile looks (ToggleBridgePartController), how close the player has to
-- get to build one, what it costs them in Wood, and the plank fly-in effect
-- that plays when they do (BuildBridgeController). Also the fall-back rules for
-- dropping into a gap (BridgeFallService).
--
-- Kept separate from BridgePartsGenerationConfig (grid layout) - it doesn't
-- need to know that tiles have a build step.
local BuildBridgeConfig = {}

-- Boolean attribute on each tile's hitbox (the PrimaryPart tagged
-- Tags.BridgePart). Generated tiles start with it false (an unbuilt ghost you
-- fall through) and BuildBridgeController flips it true.
BuildBridgeConfig.BuiltAttribute = "Built"

-- Transparency of a tile's visible parts while it's still unbuilt. Parts that are
-- authored fully invisible (Transparency 1, e.g. the hitbox) are never touched.
BuildBridgeConfig.GhostTransparency = 0.9

-- Wood taken off the player per tile built. The client predicts affordability
-- from its own copy of the stat and builds at once; BuildBridgeService settles
-- the real deduction. Read on both sides, so this is the only place it lives.
BuildBridgeConfig.WoodCostPerTile = 1

-- Most tiles one BuildBridgeTiles request may claim. Purely a sanity clamp on
-- the server - a spoofed request can only ever burn the sender's own Wood.
BuildBridgeConfig.MaxTilesPerRequest = 100

-- Seconds between "Not enough Wood" toasts while the player keeps standing next
-- to tiles they can't afford (the scan below fires every CheckInterval).
BuildBridgeConfig.NotEnoughWoodCooldown = 3

-- Size (studs) of the box around the HumanoidRootPart (in its own axes) that
-- builds any unbuilt tile it touches. Y reaches down past the feet to the deck;
-- Z is centred on the player, so half of it is how far ahead tiles build before
-- they're stepped on. X stays narrow: tiles are ~10.5 studs wide, and a wider
-- box straddling a column seam builds - and charges Wood for - both columns at
-- once (X = 4 did that whenever the player walked within 2 studs of a seam).
BuildBridgeConfig.BuildRadius = Vector3.new(1, 8, 5)

-- Seconds a built tile stays built before reverting to unbuilt on its own,
-- timed per tile from the moment it was built. A tile still inside the player's
-- BuildRadius box waits until they've walked off it. Escaping with eggs or
-- breaking a non-VIP tree still resets every tile at once (Bridge.ResetBridge).
BuildBridgeConfig.TileLifetime =  60 * 3

-- Seconds between proximity scans.
BuildBridgeConfig.CheckInterval = 0.1

-- Plank fly-in: every visible part of a tile is cloned, spawned around the
-- player and flown along a quadratic bezier to the part's real CFrame.
BuildBridgeConfig.FlightTime = 0.4 -- one plank's start -> landing, seconds
BuildBridgeConfig.ArcHeight = 3 -- lift (studs) of the bezier peak above the start/target midpoint
BuildBridgeConfig.ArcJitter = 1.5 -- random horizontal offset (+/- studs) of each plank's peak so they don't share one arc
BuildBridgeConfig.SpawnSpread = 1.5 -- random offset (+/- studs) around the player where each plank appears

-- Staggering so a batch of tiles streams out of the player instead of popping
-- in as one block. Tiles are ordered nearest-first within a scan.
BuildBridgeConfig.TileStagger = 0.06 -- seconds between tiles triggered by the same scan
BuildBridgeConfig.PartStagger = 0.03 -- seconds between planks within one tile

-- SoundService.SFX child names, same convention as FlashScreen's and
-- WoodCollect's Sounds: "" or a missing child is skipped, so these are safe
-- placeholders until real SFX exist. Played locally via SoundController.
BuildBridgeConfig.Sounds = {
	Build = "PlaceWood", -- a tile flipping unbuilt -> built (ToggleBridgePartController.SetBuilt)
	BuildMinInterval = 0.05, -- seconds between Build plays; one scan can build a whole row at once
}

-- Falling into a gap (BridgeFallService). Every part tagged Tags.BridgeFallZone
-- needs a child named FallReturnPointName (a BasePart or Attachment) on the
-- near edge; a player whose root part enters the zone is teleported there and
-- drops whatever eggs they were carrying.
BuildBridgeConfig.FallReturnPointName = "ReturnPoint"
BuildBridgeConfig.FallCheckInterval = 0.1 -- seconds between server polls
BuildBridgeConfig.FallCooldown = 1 -- seconds a player is ignored after being sent back, while the teleport replicates
BuildBridgeConfig.FallEggsDroppedMessage = "You fell! Your eggs dropped."

return BuildBridgeConfig
