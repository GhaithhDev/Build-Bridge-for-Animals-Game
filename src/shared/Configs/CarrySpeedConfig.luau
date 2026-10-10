--[[
	CarrySpeedConfig

	How much an egg slows down whoever is escaping with it, keyed by the area
	the egg came from - its "Area" attribute, set once at spawn
	(SpawnsEggsService) and carried through every drop/re-pickup, so a
	SandLands egg stays heavy the whole way home rather than getting lighter as
	the thief crosses back into GreenFields.

	The number is a multiplier on BASE_WALK_SPEED (applied by WalkSpeedService),
	not a flat subtraction: 1 = normal, 0.5 = half speed.
]]

local CarrySpeedConfig = {}

-- Every player's Humanoid.WalkSpeed with empty hands.
CarrySpeedConfig.BASE_WALK_SPEED = 50

-- Keyed by EggsConfig.AreaOrder names. Anything missing here - a new area, or
-- an egg with no Area attribute at all - falls back to DEFAULT_MODIFIER.
CarrySpeedConfig.MODIFIER_PER_AREA = {
	GreenFields = 1,
	WetLands = 1,
	SandLands = 1,
	WildWoods = 1,
	FrozenLands = 1,
	LavaLands = 1,
	OceanDepths = 1,
	AncientLands = 1,
}

CarrySpeedConfig.DEFAULT_MODIFIER = 1

function CarrySpeedConfig.GetModifier(area: string?): number
	if not area then
		return CarrySpeedConfig.DEFAULT_MODIFIER
	end
	return CarrySpeedConfig.MODIFIER_PER_AREA[area] or CarrySpeedConfig.DEFAULT_MODIFIER
end

return CarrySpeedConfig
