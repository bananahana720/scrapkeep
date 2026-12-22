extends RefCounted

# Where the double beat comes, park by park. A row with `at` is a place it frees: the beat falls so
# that the free second begins just before the ball gets there, in about CHANCE of the runs. A row
# with `always` comes in every run and frees nothing: `after_s` seconds into the stage, or when the
# ball comes within `near_m` of `at`. A row with `until_seen` comes every time the ball gets there,
# fast or slow, until this player has once seen it free something; from then on it is like the others.
const CHANCE := 0.67
const ROWS := {
	"park_dam": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "stoplogs", "at": Vector2(128, 90), "until_seen": true},
		{"id": "slot_bulkhead", "at": Vector2(20, 30)},
		{"id": "last_quiet", "at": Vector2(125, 330), "near_m": 60.0, "always": true},
	],
	"park_flume": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "dominoes", "at": Vector2(-196, -415)},
	],
	"park_pit": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "ore_chutes", "at": Vector2(190, -85)},
	],
	"park_sinkhole": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "propped_room", "at": Vector2(0, -20)},
		{"id": "black_lake", "at": Vector2(5, 167), "near_m": 45.0, "always": true, "rest_s": 6.0},
	],
	"park_islands": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "tram_halt", "at": Vector2(0, -430)},
	],
	"park_crown": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "yard_thrower", "at": Vector2(0, -77)},
	],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])
