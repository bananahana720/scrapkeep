extends RefCounted

# Single data table for drive-through ring prices and park placements.
# Stations read repair and part rates from here so no key-press undercuts a ring.
# Moving a ring in a rebuilt park is a one-line edit in PLACEMENTS below.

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

# Static spots along each park's routes; dear rings spawn beside the Warden's free gates.
# Every row stores: stage, map, kind, route, at (Vector2 xz), facing (Vector2 normalized), price.
const ROWS: Array[Dictionary] = [
	# Stage 1 — park_dam (Spillway)
	{"stage": 1, "map": "park_dam", "kind": "line", "route": "floor",
		"at": Vector2(19.0, 45.0), "facing": Vector2(-0.022, 1.0), "price": 300},
	{"stage": 1, "map": "park_dam", "kind": "repair", "route": "floor",
		"at": Vector2(-95.0, 462.5), "facing": Vector2(0.275, 0.961), "price": 150},
	{"stage": 1, "map": "park_dam", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO, "price": 600},

	# Stage 2 — park_flume (The Cable Reach)
	{"stage": 2, "map": "park_flume", "kind": "line", "route": "floor",
		"at": Vector2(-284.0, -10.0), "facing": Vector2(0.488, 0.873), "price": 400},
	{"stage": 2, "map": "park_flume", "kind": "repair", "route": "floor",
		"at": Vector2(95.0, 440.0), "facing": Vector2(1.0, 0.0), "price": 200},
	{"stage": 2, "map": "park_flume", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO, "price": 900},

	# Stage 3 — park_pit (Upper Bench)
	{"stage": 3, "map": "park_pit", "kind": "line", "route": "floor",
		"at": Vector2(-55.0, -241.0), "facing": Vector2(1.0, 0.011), "price": 750},
	{"stage": 3, "map": "park_pit", "kind": "repair", "route": "floor",
		"at": Vector2(52.5, 123.5), "facing": Vector2(-0.373, 0.928), "price": 375},
	{"stage": 3, "map": "park_pit", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO, "price": 1750},

	# Stage 4 — park_sinkhole (Deep Works)
	{"stage": 4, "map": "park_sinkhole", "kind": "line", "route": "floor",
		"at": Vector2(64.0, -306.5), "facing": Vector2(0.673, 0.740), "price": 1300},
	{"stage": 4, "map": "park_sinkhole", "kind": "repair", "route": "floor",
		"at": Vector2(78.5, 231.5), "facing": Vector2(-0.214, 0.977), "price": 650},
	{"stage": 4, "map": "park_sinkhole", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO, "price": 3000},

	# Stage 5 — park_islands (Hanging Isles)
	{"stage": 5, "map": "park_islands", "kind": "line", "route": "floor",
		"at": Vector2(-71.0, -370.0), "facing": Vector2(-0.953, 0.303), "price": 1400},
	{"stage": 5, "map": "park_islands", "kind": "repair", "route": "floor",
		"at": Vector2(0.0, 354.0), "facing": Vector2(-0.845, 0.534), "price": 700},
	{"stage": 5, "map": "park_islands", "kind": "dear", "route": "gates",
		"at": Vector2.INF, "facing": Vector2.ZERO, "price": 3200},

	# Stage 6 — park_crown (The Crown — no dear ring; The Mind is next)
	{"stage": 6, "map": "park_crown", "kind": "line", "route": "floor",
		"at": Vector2(110.0, -185.0), "facing": Vector2(0.0, 1.0), "price": 1500},
	{"stage": 6, "map": "park_crown", "kind": "repair", "route": "floor",
		"at": Vector2(8.0, 228.0), "facing": Vector2(0.0, 1.0), "price": 750},
]

# Planned ring spots for the in-flight World 1 rebuild and World 2 ground branches
# (origin/t3/pit-ground and origin/t3/sinkhole-ground). Swap into ROWS when each merges.
const PLANNED_REBUILD_ROWS: Array[Dictionary] = [
	{"stage": 1, "map": "park_dam", "kind": "free_ring", "at": Vector2(118.0, -412.0), "facing": Vector2(0.0, 1.0), "price": 0},
	{"stage": 1, "map": "park_dam", "kind": "free_ring", "at": Vector2(128.0, -412.0), "facing": Vector2(0.0, 1.0), "price": 0},
	{"stage": 1, "map": "park_dam", "kind": "free_ring", "at": Vector2(138.0, -412.0), "facing": Vector2(0.0, 1.0), "price": 0},
	{"stage": 1, "map": "park_dam", "kind": "line", "at": Vector2(0.0, 180.0), "facing": Vector2(0.0, 1.0), "price": 300},
	{"stage": 1, "map": "park_dam", "kind": "repair", "at": Vector2(131.0, 378.0), "facing": Vector2(0.0, 1.0), "price": 150},
	{"stage": 1, "map": "park_dam", "kind": "dear", "at": Vector2(34.0, 528.0), "facing": Vector2(0.0, 1.0), "price": 600},
	{"stage": 2, "map": "park_flume", "kind": "line", "at": Vector2(-40.0, 150.0), "y_offset": 5.0, "facing": Vector2(0.0, 1.0), "price": 400},
	{"stage": 2, "map": "park_flume", "kind": "repair", "at": Vector2(70.0, 330.0), "facing": Vector2(0.0, 1.0), "price": 200},
	{"stage": 3, "map": "park_pit", "kind": "line", "route": "t3/pit-ground floor", "at": Vector2(0.0, -232.5), "facing": Vector2(0.0, 1.0), "price": 750},
	{"stage": 3, "map": "park_pit", "kind": "repair", "route": "t3/pit-ground floor", "at": Vector2(0.0, 102.5), "facing": Vector2(0.0, 1.0), "price": 375},
	{"stage": 4, "map": "park_sinkhole", "kind": "line", "route": "t3/sinkhole-ground floor", "at": Vector2(64.0, -306.5), "facing": Vector2(0.673, 0.740), "price": 1300},
	{"stage": 4, "map": "park_sinkhole", "kind": "repair", "route": "t3/sinkhole-ground floor", "at": Vector2(78.5, 231.5), "facing": Vector2(-0.214, 0.977), "price": 650},
]


static func stage_prices(stage: int) -> Dictionary:
	var key := clampi(stage, 1, 6)
	return STAGE_PRICES[key]


static func base_price(stage: int, kind: String) -> int:
	var row := stage_prices(stage)
	return int(row.get(kind, 0))


static func line_price(stage: int, purchases := 0) -> int:
	var base := base_price(stage, "line")
	if purchases <= 0:
		return base
	return int(round(float(base) * pow(LINE_REPEAT_GROWTH, float(purchases))))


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


static func rows_for_map(map_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in ROWS:
		if String(row["map"]) == map_id:
			out.append(row)
	return out


static func rows_for_stage(stage: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in ROWS:
		if int(row["stage"]) == stage:
			out.append(row)
	return out


static func placed_rows_for_map(map_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in ROWS:
		if String(row["map"]) == map_id and String(row["kind"]) != "dear":
			out.append(row)
	return out


static func placed_rows_for_stage(stage: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in ROWS:
		if int(row["stage"]) == stage and String(row["kind"]) != "dear":
			out.append(row)
	return out


static func all_placed_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in ROWS:
		if String(row["kind"]) != "dear":
			out.append(row)
	return out
