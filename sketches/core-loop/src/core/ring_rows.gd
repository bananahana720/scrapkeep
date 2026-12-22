extends RefCounted

# Data table for drive-through ring prices and park placements.
# Stations read repair and part rates here so no key-press undercuts a ring.
# Moving a ring in a park is a single-line edit in ROWS.

const REPAIR_SHARE := 1.0 / 3.0
const STATION_REPAIR_SHARE := 0.35
const LINE_REPEAT_GROWTH := 1.6
const PART_TIER_MULT := {1: 1.0, 2: 1.6, 3: 2.6}
const RECAST_CREDIT_SHARE := 0.5
const DEAR_SIDE_OFFSET := 13.0
const DEAR_NONE_PRICE := 0

const STAGE_PRICES := {
	1: {"map": "park_dam", "line": 300, "repair": 150, "dear": 600},
	2: {"map": "park_flume", "line": 400, "repair": 200, "dear": 900},
	3: {"map": "park_pit", "line": 750, "repair": 375, "dear": 1750},
	4: {"map": "park_sinkhole", "line": 1300, "repair": 650, "dear": 3000},
	5: {"map": "park_islands", "line": 1400, "repair": 700, "dear": 3200},
	6: {"map": "park_crown", "line": 1500, "repair": 750, "dear": DEAR_NONE_PRICE},
}

# Static spots along each park's floor route; dear rings spawn beside the Warden's free gates.
const ROWS: Array[Dictionary] = [
	{"stage": 1, "map": "park_dam", "kind": "line", "route": "floor",
		"at": Vector2(19.0, 45.0), "facing": Vector2(-0.022, 1.0)},
	{"stage": 1, "map": "park_dam", "kind": "repair", "route": "floor",
		"at": Vector2(-95.0, 462.5), "facing": Vector2(0.275, 0.961)},
	{"stage": 1, "map": "park_dam", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO},

	{"stage": 2, "map": "park_flume", "kind": "line", "route": "floor",
		"at": Vector2(-284.0, -10.0), "facing": Vector2(0.488, 0.873)},
	{"stage": 2, "map": "park_flume", "kind": "repair", "route": "floor",
		"at": Vector2(95.0, 440.0), "facing": Vector2(1.0, 0.0)},
	{"stage": 2, "map": "park_flume", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO},

	{"stage": 3, "map": "park_pit", "kind": "line", "route": "floor",
		"at": Vector2(-55.0, -241.0), "facing": Vector2(1.0, 0.011)},
	{"stage": 3, "map": "park_pit", "kind": "repair", "route": "floor",
		"at": Vector2(52.5, 123.5), "facing": Vector2(-0.373, 0.928)},
	{"stage": 3, "map": "park_pit", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO},

	{"stage": 4, "map": "park_sinkhole", "kind": "line", "route": "floor",
		"at": Vector2(64.0, -306.5), "facing": Vector2(0.673, 0.740)},
	{"stage": 4, "map": "park_sinkhole", "kind": "repair", "route": "floor",
		"at": Vector2(78.5, 231.5), "facing": Vector2(-0.214, 0.977)},
	{"stage": 4, "map": "park_sinkhole", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO},

	{"stage": 5, "map": "park_islands", "kind": "line", "route": "floor",
		"at": Vector2(-71.0, -370.0), "facing": Vector2(-0.953, 0.303)},
	{"stage": 5, "map": "park_islands", "kind": "repair", "route": "floor",
		"at": Vector2(0.0, 354.0), "facing": Vector2(-0.845, 0.534)},
	{"stage": 5, "map": "park_islands", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO},

	{"stage": 6, "map": "park_crown", "kind": "line", "route": "floor",
		"at": Vector2(110.0, -185.0), "facing": Vector2(0.0, 1.0)},
	{"stage": 6, "map": "park_crown", "kind": "repair", "route": "floor",
		"at": Vector2(8.0, 228.0), "facing": Vector2(0.0, 1.0)},
]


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


static func placed_rows_for_map(map_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in ROWS:
		if String(row["map"]) == map_id and String(row["kind"]) != "dear":
			out.append(row)
	return out
