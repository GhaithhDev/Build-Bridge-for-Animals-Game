local RebirthConfig = {}

export type Tier = {
	CashRequired: number,
	Multiplier: number,
}

-- Rebirths[n] is the n-th rebirth: the Cash the player must be holding to
-- perform it, and the pet income multiplier they keep once it's done. A rebirth
-- resets Cash to a new player's, so each CashRequired is re-earned from scratch
-- with the previous tier's Multiplier helping.
RebirthConfig.Rebirths = {
	[1] = { CashRequired = 10_000_000, Multiplier = 1.5 },
	[2] = { CashRequired = 50_000_000, Multiplier = 2 },
	[3] = { CashRequired = 250_000_000, Multiplier = 2.5 },
	[4] = { CashRequired = 1_000_000_000, Multiplier = 3 },
	[5] = { CashRequired = 5_000_000_000, Multiplier = 4 },
	[6] = { CashRequired = 25_000_000_000, Multiplier = 5 },
	[7] = { CashRequired = 100_000_000_000, Multiplier = 6 },
	[8] = { CashRequired = 500_000_000_000, Multiplier = 8 },
	[9] = { CashRequired = 2_500_000_000_000, Multiplier = 10 },
	[10] = { CashRequired = 10_000_000_000_000, Multiplier = 12 },
} :: { [number]: Tier }

RebirthConfig.MAX_REBIRTHS = #RebirthConfig.Rebirths

-- The pet income multiplier for a player who has done `rebirths` rebirths.
function RebirthConfig.GetMultiplier(rebirths: number): number
	if rebirths <= 0 then
		return 1
	end
	return RebirthConfig.Rebirths[math.min(rebirths, RebirthConfig.MAX_REBIRTHS)].Multiplier
end

-- The rebirth a player who has done `rebirths` would do next, nil once maxed.
function RebirthConfig.GetNext(rebirths: number): Tier?
	return RebirthConfig.Rebirths[rebirths + 1]
end

return RebirthConfig
