extends RefCounted

# Prices of the drive-through rings by stage. Their places are the ring_rows of each park file.
# Stations read repair and part rates here so no key-press undercuts a ring.

const REPAIR_SHARE := 1.0 / 3.0
const STATION_REPAIR_SHARE := 0.35
const LINE_REPEAT_GROWTH := 1.6
const PART_TIER_MULT := {1: 1.0, 2: 1.6, 3: 2.6}
const RECAST_CREDIT_SHARE := 0.5
const DEAR_SIDE_OFFSET := 13.0
const DEAR_NONE_PRICE := 0
# The relic ring rises beside the free gates, one offset out per step, where a ball that has just won does
# not roll into it: off its present course and this many seconds of its rolling away.
const DEAR_SIDE_STEPS := 3
const DEAR_CLEAR_S := 1.5
const DEAR_COURSE_M := 8.0
const DEAR_DROP_M := 3.0
# A risen relic ring sells only once the ball has been this far from it: past the distance where the ring's
# sign drops the part's name, so the way back shows price and name together.
const DEAR_READY_M := 26.0

const STAGE_PRICES := {
	1: {"line": 300, "repair": 150, "dear": 600},
	2: {"line": 400, "repair": 200, "dear": 900},
	3: {"line": 750, "repair": 375, "dear": 1750},
	4: {"line": 1300, "repair": 650, "dear": 3000},
	5: {"line": 1400, "repair": 700, "dear": 3200},
	6: {"line": 1500, "repair": 750, "dear": DEAR_NONE_PRICE},
}

static func stage_prices(stage: int) -> Dictionary:
	return STAGE_PRICES[clampi(stage, 1, 6)]


static func base_price(stage: int, kind: String) -> int:
	return int(stage_prices(stage).get(kind, 0))


static func part_price(stage: int, tier := 1, purchases := 0) -> int:
	var base := base_price(stage, "line")
	var mult := float(PART_TIER_MULT.get(tier, 1.0))
	return int(round(float(base) * mult * pow(LINE_REPEAT_GROWTH, float(maxi(0, purchases)))))


static func repair_price(stage: int, share := REPAIR_SHARE) -> int:
	var base := base_price(stage, "repair")
	return int(round(float(base) * (share / REPAIR_SHARE)))


static func dear_price(stage: int) -> int:
	return base_price(stage, "dear")


static func recast_price(stage: int, tier := 1) -> int:
	return part_price(stage, tier, 0)


static func scrap_credit(stage: int, tier := 1) -> int:
	return int(round(float(part_price(stage, tier, 0)) * RECAST_CREDIT_SHARE))
