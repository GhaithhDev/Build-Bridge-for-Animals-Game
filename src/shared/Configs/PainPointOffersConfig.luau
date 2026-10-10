--[[
	PainPointOffersConfig

	Tuning for PainPointOffersService: the pack offers made at the moment a
	player hits a wall ("Not Enough Money" -> a Cash pack) instead of waiting
	for them to find the Shop on their own. Which pack is offered is worked out
	from PacksConfig; this file paces how often offers can appear.
]]

local PainPointOffersConfig = {}

-- Seconds before the same kind of offer can prompt the same player again.
PainPointOffersConfig.Cooldowns = {
	Cash = 2,
}

-- Minimum seconds between any two pain-point prompts, whatever the kind - so
-- two failed purchases in a row don't stack prompts.
PainPointOffersConfig.GLOBAL_COOLDOWN = 2

-- How far a player has to have got before any offer can prompt them, on top of
-- the tutorial being done: an EggsConfig.AreaOrder key they must have reached,
-- judged by IndexService.GetBestArea (the furthest area they've ever hatched an
-- animal from). A first-timer still learning that "Not Enough Money" means
-- "go chop more wood" is never interrupted by a Robux dialog; someone who has
-- run the whole loop - steal, carry home, hatch - knows what a pack buys.
--
-- Unlike a per-session timer this follows the player, so hopping servers doesn't
-- hand them another quiet window. "GreenFields" (the first area) turns the gate
-- off, which is also how to test every offer without waiting.
PainPointOffersConfig.MIN_AREA = "WetLands"

return PainPointOffersConfig
