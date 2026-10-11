-- GamePasses: permanent one-time unlocks (ownership-tracked, idempotent).
-- Names must be globally unique across all GamePasses categories - they all
-- write into the same flat DataManager "OwnedPasses" store.

-- DevProducts: repeatable/consumable purchases, fulfilled dynamically via
-- MonetizationService.RegisterConsumable by whichever feature owns them.

-- PLACEHOLDER ProductIds (0) - replace with real Developer Product IDs from
-- the Creator Dashboard. MonetizationService.Start() warns loudly for any
-- entry still at 0.
return {
	GamePasses = {
		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3717925649,
			HatchSpeed2x = 3717925739,
		},

		Trails = {
			Green = 3717925840,
			Blue = 3717925908,
			Purple = 3717925988,
			Red = 3717926137,
			Yellow = 3717926205,
		},
		Auras = {
			Purple = 3717926303,
			Red = 3717926395,
			Yellow = 3717926472,
			Green = 3717926586,
			Blue = 3717926656,
		},

		-- One-off passes that aren't part of a tiered set (the grant toast reads
		-- "Purchased VIP (Passes)!"). VIP unlocks the VIP trees - one per area,
		-- TreesConfig.Levels.VIP - and swinging at one without it is what prompts
		-- this product (TreeController -> VIPController -> ShopService).
		Passes = {
			VIP = 3717927890,
		},

		-- Robux price for each axe in the Axe Shop (Main.Frames.AxesFrame). Keys must
		-- stay in sync with AxesConfig.Items; the default (free) axe has no entry.
		-- AxesController hides a card's Robux button while its id is still 0.
		Axes = {
			Stone = 3717927970,
			Copper = 3717928021,
			["Copper Battle"] = 3717928096,
			["Gold Battle"] = 3717928169,
			["Emerald Battle"] = 3717928236,
			["Diamond Battle"] = 3717928298,
			["Amethyst Battle"] = 3717928393,
			["Lava Battle"] = 3717928629,
		},
	},

	DevProducts = {

		ServerBoost = {
			3717928800, --2x
			3717928908, --4x
			3717928994, -- 6x
			3717929065, --8x
			3717929141, --10x
		},

		MoneyPack = {
			3717929217, -- Small Cash pack
			3717929282, -- Big Cash pack
			3717929384, -- Huge Cash pack
			3717929494, -- Mega Cash pack
			3717929572, -- Ultra Cash pack
		},

		GrowAllEggs = 3717929752,
		GrowOneEgg = 3717929846,

		-- Freezes every egg guard server-wide for EggGuardsConfig.FREEZE_DURATION
		-- (FreezeGuardsService). PLACEHOLDER - replace before shipping.
		FreezeGuards = 3717929897,

		-- Fills Wood up to WoodCapacity (WoodProductConfig.AmountFor,
		-- WoodProductService). PLACEHOLDER - replace before shipping.
		WoodProduct = 3717929969,

		-- The two UpgradesShop Robux buttons (Main.Frames.UpgradesShop). Both
		-- grant cumulative, persisted capacity, so both register with
		-- RegisterConsumable's confirmSave flag - see the note beside the
		-- consumable branch in MonetizationService.processReceipt.
		-- PLACEHOLDER - create them in the Creator Dashboard before shipping.
		WoodCapacity10 = 3717930285, -- +10 WoodCapacity, clamped at WoodCapacityConfig.MaxCapacity
		EggCarry1 = 3717930412, -- +1 EggCarryCapacity, up to EggCarryConfig.MaxCapacity
	},
}
