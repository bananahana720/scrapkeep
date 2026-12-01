extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const IDS := ["stamp", "rail", "rearblast"]
const SPATIAL_IDS := ["arc_fence", "slag_wake"]
const ALL_IDS := ["stamp", "rail", "rearblast", "arc_fence", "slag_wake"]
const PLATED := "plated"
const NORMAL_MIN_STAGE := 2
const NORMAL_MIN_TIME := 45.0
const ROWS := {
	"stamp": {"name": "Target-stamp Fast Plated Brute", "behaviour": "target_stamp", "stat": "walk_speed",
		"stats": {"walk_speed": [3.8, 4.4, 5.0]}, "cap": 5.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "klaxon",
		"radius": 2.8, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.HAZARD},
	"rail": {"name": "Rail-strike Quick-rest Plated Brute", "behaviour": "rail_strike", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.4, 2.1, 1.8]}, "cap": 2.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.7, "mechanic_tag": "build_riser",
		"length": 14.0, "width": 2.4, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.BRASS},
	"rearblast": {"name": "Rear-blast Heavy-shove Plated Brute", "behaviour": "rear_blast", "stat": "slam_shove",
		"stats": {"slam_shove": [11.0, 13.0, 15.0]}, "cap": 15.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.9, "mechanic_tag": "shatter",
		"radius": 4.0, "offset": 5.0, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.COPPER},
}
const SPATIAL_ROWS := {
	"arc_fence": {"name": "Arc-fence Spatial Plated Brute", "behaviour": "arc_fence", "stat": "walk_speed",
		"stats": {"walk_speed": [3.6, 4.0, 4.4]}, "cap": 4.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.75, "mechanic_tag": "zap_hum",
		"length": 12.0, "width": 2.6, "reach": 2.4, "damage": 10.0, "spatial": true, "cue_color": Palette.ARC},
	"slag_wake": {"name": "Slag-wake Spatial Plated Brute", "behaviour": "slag_wake", "stat": "slam_shove",
		"stats": {"slam_shove": [10.5, 12.0, 13.5]}, "cap": 13.5,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "chunk_low",
		"radius": 3.6, "offset": 3.8, "reach": 2.2, "damage": 10.0, "spatial": true, "cue_color": Palette.AMBER},
}


static func row(id: String) -> Dictionary:
	if ROWS.has(id):
		return ROWS[id]
	return SPATIAL_ROWS.get(id, {})


static func all_rows() -> Dictionary:
	var out := ROWS.duplicate()
	out.merge(SPATIAL_ROWS, true)
	return out


static func for_arrival(serial: int) -> String:
	return ALL_IDS[posmod(serial, ALL_IDS.size())]


static func is_spatial(id: String) -> bool:
	return bool(row(id).get("spatial", false))


static func cue_color(id: String) -> Color:
	return row(id).get("cue_color", Palette.HAZARD)


static func normal_eligible(stage_num: int, elapsed: float) -> bool:
	return stage_num >= NORMAL_MIN_STAGE or elapsed >= NORMAL_MIN_TIME
