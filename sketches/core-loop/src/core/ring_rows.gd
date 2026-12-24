extends RefCounted

# Prices of what hangs on the racks, by stage. Their places are the ring_rows of each park file.

const REPAIR_SHARE := 1.0 / 3.0
const LINE_REPEAT_GROWTH := 1.6
const PART_TIER_MULT := {1: 1.0, 2: 1.6, 3: 2.6}
const DEAR_SIDE_OFFSET := 13.0
const DEAR_NONE_PRICE := 0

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


# Stages so dark that the parts on a rack need a work lamp hung over them: the Sinkhole and the Crown.
const LAMP_STAGES := [4, 6]


static func part_price(stage: int, tier := 1, purchases := 0) -> int:
	var base := base_price(stage, "line")
	var mult := float(PART_TIER_MULT.get(tier, 1.0))
	return int(round(float(base) * mult * pow(LINE_REPEAT_GROWTH, float(maxi(0, purchases)))))


static func repair_price(stage: int, purchases := 0) -> int:
	return int(round(float(base_price(stage, "repair")) * pow(LINE_REPEAT_GROWTH, float(maxi(0, purchases)))))


static func dear_price(stage: int) -> int:
	return base_price(stage, "dear")
