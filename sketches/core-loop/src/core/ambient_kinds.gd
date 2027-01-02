extends RefCounted


const LIFE_HUE := Vector2(15.0, 80.0)
const LIFE_SAT := Vector2(0.15, 0.55)
const SLATE_HUE := Vector2(195.0, 225.0)
const SLATE_SAT := Vector2(0.15, 0.26)
const FORBIDDEN_PURPLE_HUE := Vector2(240.0, 330.0)
const NEUTRAL_SAT := 0.15
const NEUTRAL_SHARE := 0.55
const ACCENTS := ["cream", "eye", "overalls", "overalls_dk", "bucket", "bucket_rim", "pan", "pan_shade"]
const ROLES := ["critter", "local"]
const MOTIONS := ["walk", "hop", "fly"]
const REACTS := ["hide", "scatter", "duck"]
const LOOPS := {"idle": "idle", "move": "move", "react": "react"}
const REACT_HOLD_S := 0.8
const FRONT_YAW := PI
const MODEL_DIR := "res://assets/models/ambient/"
const SOUND_DIR := "res://assets/audio/ambient/"
const TRIS := [800, 10500]
const CAP := 24
const COMBAT_M := 30.0
const RETURN_S := Vector2(6.0, 10.0)
const HUSH_M := 40.0
const MAX_VOICES := 2
const FALLOFF_M := 30.0

const KINDS := {
	"dusk_quail": {
		"world": 1, "role": "critter",
		"model": MODEL_DIR + "dusk_quail.glb", "height_m": 0.32, "tris": [1200, 3000],
		"palette": {
			"body": Color("998977"), "body_shade": Color("746558"), "belly": Color("b7a790"),
			"wing": Color("6b5e52"), "plume": Color("493a2f"), "leg": Color("5c4b3e"),
			"cream": Color("e4dac7"), "eye": Color("2a221d"),
		},
		"sound": {"call": SOUND_DIR + "dusk_quail_call.wav", "react": SOUND_DIR + "dusk_quail_react.wav"},
		"voice": {"call": "three_note_chirp", "react": "wing_whirr"},
		"call_every": [7.0, 14.0], "volume_db": -18.0,
		"motion": "walk", "speed": 1.6, "flee_speed": 4.2, "flee_m": 12.0, "react": "hide", "wander_m": 9.0, "sleep": 0.1,
		"homes": {"landforms": ["arroyo", "dry_wash", "slickrock", "saguaro_stand", "hoodoo_field"], "elements": ["ground", "bank"],
			"societies": [], "perch": "ground", "count": [3, 4], "group": [3, 5]},
	},
	"dam_swift": {
		"world": 1, "role": "critter",
		"model": MODEL_DIR + "dam_swift.glb", "height_m": 0.1, "tris": [900, 4000],
		"palette": {
			"body": Color("75858e"), "body_shade": Color("63737e"), "wing": Color("8c8073"),
			"wing_dark": Color("6e6256"), "belly": Color("bfb39e"),
			"cream": Color("e3d9c5"), "eye": Color("2a2624"),
		},
		"sound": {"call": SOUND_DIR + "dam_swift_call.wav", "react": SOUND_DIR + "dam_swift_react.wav"},
		"voice": {"call": "thin_twitter", "react": "flutter_burst"},
		"call_every": [6.0, 12.0], "volume_db": -20.0,
		"motion": "fly", "speed": 1.0, "flee_speed": 9.0, "flee_m": 10.0, "react": "scatter", "wander_m": 4.0, "sleep": 0.35,
		"homes": {"landforms": ["dam_face", "mesa_rim", "butte", "penstock"], "elements": [], "societies": [],
			"perch": "rim", "count": [2, 3], "group": [3, 5]},
	},
	"puddle_toad": {
		"world": 1, "role": "critter",
		"model": MODEL_DIR + "puddle_toad.glb", "height_m": 0.24, "tris": [900, 4000],
		"palette": {
			"body": Color("aba17e"), "body_shade": Color("897f61"), "spots": Color("826c52"),
			"spot_dark": Color("6a5843"), "belly": Color("cabfa4"),
			"cream": Color("ddd3bc"), "eye": Color("2d241c"),
		},
		"sound": {"call": SOUND_DIR + "puddle_toad_call.wav", "react": SOUND_DIR + "puddle_toad_react.wav"},
		"voice": {"call": "low_croak", "react": "water_plop"},
		"call_every": [8.0, 14.0], "volume_db": -18.0,
		"motion": "hop", "speed": 0.8, "flee_speed": 2.1, "flee_m": 9.0, "react": "hide", "wander_m": 4.0, "sleep": 0.4,
		"homes": {"landforms": ["canal", "river_canyon", "horseshoe_bend", "flume", "spillway_tunnel"], "elements": ["ground", "bank"],
			"societies": [], "perch": "water", "count": [2, 3], "group": [1, 3]},
	},
	"weir_keeper": {
		"world": 1, "role": "local",
		"model": MODEL_DIR + "weir_keeper.glb", "height_m": 1.1, "tris": [8000, 10500],
		"palette": {
			"fur": Color("8d735d"), "overalls": Color("767a7d"), "overalls_dk": Color("5c6063"),
			"hat": Color("c4a77a"), "hat_band": Color("8a7152"), "tail": Color("5e4637"),
			"bucket": Color("9d9d98"), "bucket_rim": Color("7d7e7a"), "cheeks": Color("cbb89d"),
			"cream": Color("ede4d3"), "eye": Color("2b231e"),
		},
		"sound": {"call": SOUND_DIR + "weir_keeper_call.wav", "react": SOUND_DIR + "weir_keeper_react.wav"},
		"voice": {"call": "two_note_whistle", "react": "bucket_clonk"},
		"call_every": [9.0, 16.0], "volume_db": -17.0,
		"motion": "walk", "speed": 0.0, "flee_speed": 0.0, "flee_m": 8.0, "react": "duck", "wander_m": 0.0, "sleep": 0.15,
		"homes": {"landforms": [], "elements": ["ground", "bank", "terrace", "ledge"], "societies": ["dam_era"],
			"perch": "ground", "count": [5, 6], "group": [1, 1],
			"spots": ["crew_camp", "wheelhouse_yard", "survey_station", "tool_wall", "pour_site", "flood_gauge",
				"washday", "camp_corner", "sluice_station", "head_gate_crew", "crane_yard", "skiff_shore"]},
	},
	"pit_burro": {
		"world": 2, "role": "critter",
		"model": MODEL_DIR + "pit_burro.glb", "height_m": 1.3, "tris": [2500, 6000],
		"palette": {
			"body": Color("988a7b"), "body_light": Color("ab9e8e"), "body_shade": Color("7c6e60"),
			"mane": Color("57473b"), "hoof": Color("47382e"),
			"cream": Color("dfd7c6"), "eye": Color("322720"),
		},
		"sound": {"call": SOUND_DIR + "pit_burro_call.wav", "react": SOUND_DIR + "pit_burro_react.wav"},
		"voice": {"call": "bray", "react": "hoof_clops"},
		"call_every": [10.0, 18.0], "volume_db": -17.0,
		"motion": "walk", "speed": 0.9, "flee_speed": 2.3, "flee_m": 14.0, "react": "hide", "wander_m": 10.0, "sleep": 0.2,
		"homes": {"landforms": ["tailings_bench", "open_pit", "slickrock", "dry_wash", "butte"], "elements": ["bank", "terrace", "ground", "ledge"],
			"societies": [], "perch": "ground", "count": [2, 3], "group": [1, 3]},
	},
	"tube_bat": {
		"world": 2, "role": "critter",
		"model": MODEL_DIR + "tube_bat.glb", "height_m": 0.2, "tris": [900, 4000],
		"palette": {
			"body": Color("89776a"), "body_shade": Color("6e5f54"), "wing": Color("9a897a"),
			"wing_rib": Color("55453c"), "cream": Color("dfd6c6"), "eye": Color("2b221d"),
		},
		"sound": {"call": SOUND_DIR + "tube_bat_call.wav", "react": SOUND_DIR + "tube_bat_react.wav"},
		"voice": {"call": "tiny_squeak", "react": "leather_flutter"},
		"call_every": [8.0, 15.0], "volume_db": -21.0,
		"motion": "fly", "speed": 0.0, "flee_speed": 8.0, "flee_m": 10.0, "react": "scatter", "wander_m": 0.0, "sleep": 0.8,
		"homes": {"landforms": ["lava_tube", "adit", "shaft", "sinkhole", "headframe", "flooded_shaft"], "elements": [], "societies": [],
			"perch": "ceiling", "count": [3, 3], "group": [3, 6]},
	},
	"horned_lizard": {
		"world": 2, "role": "critter",
		"model": MODEL_DIR + "horned_lizard.glb", "height_m": 0.14, "tris": [900, 4000],
		"palette": {
			"body": Color("c2a07a"), "body_shade": Color("98785f"), "nubs": Color("966246"),
			"nub_dark": Color("784f3a"), "belly": Color("cbbda5"),
			"cream": Color("e2d8c7"), "eye": Color("2a211b"),
		},
		"sound": {"call": SOUND_DIR + "horned_lizard_call.wav", "react": SOUND_DIR + "horned_lizard_react.wav"},
		"voice": {"call": "pebble_scratch", "react": "hiss_puff"},
		"call_every": [9.0, 16.0], "volume_db": -21.0,
		"motion": "walk", "speed": 0.6, "flee_speed": 1.6, "flee_m": 8.0, "react": "hide", "wander_m": 3.0, "sleep": 0.3,
		"homes": {"landforms": ["slickrock", "tailings_bench", "hoodoo_field", "open_pit", "butte"], "elements": ["ground", "bank", "ledge"],
			"societies": [], "perch": "ground", "count": [3, 3], "group": [1, 2]},
	},
	"prospector": {
		"world": 2, "role": "local",
		"model": MODEL_DIR + "prospector.glb", "height_m": 1.0, "tris": [8000, 10500],
		"palette": {
			"shirt": Color("c5a066"), "shirt_shade": Color("9a764a"), "trousers": Color("6e5b49"),
			"hat": Color("827262"), "hat_band": Color("584a3d"), "pan": Color("a4a6a2"),
			"pan_shade": Color("7d807d"), "stripe": Color("45362c"),
			"cream": Color("e3dbc9"), "eye": Color("241d19"),
		},
		"sound": {"call": SOUND_DIR + "prospector_call.wav", "react": SOUND_DIR + "prospector_react.wav"},
		"voice": {"call": "hummed_tune", "react": "pan_clatter"},
		"call_every": [10.0, 18.0], "volume_db": -17.0,
		"motion": "walk", "speed": 0.0, "flee_speed": 0.0, "flee_m": 8.0, "react": "duck", "wander_m": 0.0, "sleep": 0.2,
		"homes": {"landforms": ["tailings_bench", "cenote_pool", "canal", "flume", "open_pit", "adit"], "elements": ["ground", "bank", "terrace", "ledge"],
			"societies": ["mining"], "perch": "ground", "count": [2, 2], "group": [1, 1]},
	},
	"bighorn_lamb": {
		"world": 3, "role": "critter",
		"model": MODEL_DIR + "bighorn_lamb.glb", "height_m": 0.7, "tris": [1500, 5000],
		"palette": {
			"wool": Color("bba488"), "wool_shade": Color("9c866c"), "face": Color("988573"),
			"face_dark": Color("796758"), "horn": Color("a99e8d"), "horn_groove": Color("5a4a3c"),
			"hoof": Color("5e483a"), "cream": Color("ddd0ba"), "eye": Color("2a221d"),
		},
		"sound": {"call": SOUND_DIR + "bighorn_lamb_call.wav", "react": SOUND_DIR + "bighorn_lamb_react.wav"},
		"voice": {"call": "bleat", "react": "hoof_taps"},
		"call_every": [9.0, 16.0], "volume_db": -18.0,
		"motion": "hop", "speed": 1.0, "flee_speed": 2.6, "flee_m": 12.0, "react": "hide", "wander_m": 8.0, "sleep": 0.3,
		"homes": {"landforms": ["mesa_rim", "butte", "sky_island", "slickrock", "spire"], "elements": ["ground", "bank", "ledge", "sky_island"],
			"societies": [], "perch": "rim", "count": [3, 3], "group": [2, 3]},
	},
	"canyon_wren": {
		"world": 3, "role": "critter",
		"model": MODEL_DIR + "canyon_wren.glb", "height_m": 0.18, "tris": [900, 4000],
		"palette": {
			"body": Color("c4946c"), "body_shade": Color("a47858"), "wing": Color("886248"),
			"tail": Color("6c4e3c"), "leg": Color("795d4a"),
			"cream": Color("ebe0cd"), "eye": Color("241d19"),
		},
		"sound": {"call": SOUND_DIR + "canyon_wren_call.wav", "react": SOUND_DIR + "canyon_wren_react.wav"},
		"voice": {"call": "falling_whistle", "react": "flutter_burst"},
		"call_every": [7.0, 13.0], "volume_db": -19.0,
		"motion": "fly", "speed": 1.2, "flee_speed": 9.0, "flee_m": 10.0, "react": "scatter", "wander_m": 5.0, "sleep": 0.15,
		"homes": {"landforms": ["hoodoo_field", "sky_island", "slickrock", "butte"], "elements": ["ground", "sky_island", "ledge"],
			"societies": ["net_weaver"], "perch": "ground", "count": [3, 3], "group": [2, 4]},
	},
	"net_weaver": {
		"world": 3, "role": "local",
		"model": MODEL_DIR + "net_weaver.glb", "height_m": 0.95, "tris": [2500, 6000],
		"palette": {
			"fur": Color("a68b70"), "smock": Color("cab493"), "smock_shade": Color("a49073"),
			"sash": Color("6e755e"), "sash_dark": Color("5a604c"), "rings": Color("654938"),
			"net": Color("9a7e5c"), "net_dark": Color("755e43"),
			"cream": Color("e2d9c7"), "eye": Color("2b211c"),
		},
		"sound": {"call": SOUND_DIR + "net_weaver_call.wav", "react": SOUND_DIR + "net_weaver_react.wav"},
		"voice": {"call": "humming_creak", "react": "chitter"},
		"call_every": [9.0, 16.0], "volume_db": -17.0,
		"motion": "walk", "speed": 0.0, "flee_speed": 0.0, "flee_m": 8.0, "react": "duck", "wander_m": 0.0, "sleep": 0.15,
		"homes": {"landforms": ["sky_island", "hoodoo_field", "mesa_rim", "butte"], "elements": ["ground", "sky_island", "bank", "ledge"],
			"societies": ["net_weaver"], "perch": "ground", "count": [2, 3], "group": [1, 1]},
	},
	"pan_toad": {
		"world": 4, "role": "critter",
		"model": MODEL_DIR + "puddle_toad.glb", "height_m": 0.24, "tris": [900, 4000],
		"palette": {
			"body": Color("aba17e"), "body_shade": Color("897f61"), "spots": Color("826c52"),
			"spot_dark": Color("6a5843"), "belly": Color("cabfa4"),
			"cream": Color("ddd3bc"), "eye": Color("2d241c"),
		},
		"sound": {"call": SOUND_DIR + "puddle_toad_call.wav", "react": SOUND_DIR + "puddle_toad_react.wav"},
		"voice": {"call": "low_croak", "react": "water_plop"},
		"call_every": [8.0, 14.0], "volume_db": -18.0,
		"motion": "hop", "speed": 0.8, "flee_speed": 4.0, "flee_m": 9.0, "react": "hide", "wander_m": 4.0, "sleep": 0.4,
		"homes": {"landforms": ["travertine_terrace"], "elements": [], "spots": ["salt", "cooling"],
			"societies": [], "perch": "ground", "count": [3, 4], "group": [1, 3]},
	},
	"yard_quail": {
		"world": 4, "role": "critter",
		"model": MODEL_DIR + "dusk_quail.glb", "height_m": 0.32, "tris": [1200, 3000],
		"palette": {
			"body": Color("998977"), "body_shade": Color("746558"), "belly": Color("b7a790"),
			"wing": Color("6b5e52"), "plume": Color("493a2f"), "leg": Color("5c4b3e"),
			"cream": Color("e4dac7"), "eye": Color("2a221d"),
		},
		"sound": {"call": SOUND_DIR + "dusk_quail_call.wav", "react": SOUND_DIR + "dusk_quail_react.wav"},
		"voice": {"call": "three_note_chirp", "react": "wing_whirr"},
		"call_every": [7.0, 14.0], "volume_db": -18.0,
		"motion": "walk", "speed": 1.6, "flee_speed": 6.5, "flee_m": 12.0, "react": "hide", "wander_m": 9.0, "sleep": 0.1,
		"homes": {"landforms": ["open_pit"], "elements": ["ground"], "spots": ["mending", "bricks", "rigging", "sweeping"],
			"societies": [], "perch": "ground", "count": [5, 6], "group": [2, 4]},
	},
	"dawn_swift": {
		"world": 4, "role": "critter",
		"model": MODEL_DIR + "dam_swift.glb", "height_m": 0.22, "tris": [900, 4000],
		"palette": {
			"body": Color("75858e"), "body_shade": Color("63737e"), "wing": Color("8c8073"),
			"wing_dark": Color("6e6256"), "belly": Color("bfb39e"),
			"cream": Color("e3d9c5"), "eye": Color("2a2624"),
		},
		"sound": {"call": SOUND_DIR + "dam_swift_call.wav", "react": SOUND_DIR + "dam_swift_react.wav"},
		"voice": {"call": "thin_twitter", "react": "flutter_burst"},
		"call_every": [6.0, 12.0], "volume_db": -20.0,
		"motion": "fly", "speed": 1.0, "flee_speed": 9.0, "flee_m": 10.0, "react": "scatter", "wander_m": 4.0, "sleep": 0.35,
		"homes": {"landforms": ["open_pit"], "elements": ["ground"], "spots": ["glazing", "cooling", "firing"],
			"societies": [], "perch": "ground", "count": [4, 5], "group": [3, 5]},
	},
}

static var _by_park := {}


# The same skin with its far steps of detail (tools/bake_body_detail.gd), for a body that wears pictures. "" for the others.
static func steps_file(id: String) -> String:
	var file := String(KINDS[id].model).get_basename() if KINDS.has(id) else ""
	return file + "_steps.res" if ResourceLoader.exists(file + "_t_color.jpg") else ""


static func skin_of(id: String) -> Mesh:
	var body := (load(KINDS[id].model) as PackedScene).instantiate()
	var mesh: Mesh = (body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	body.free()
	return mesh


static func reset_for_tests() -> void:
	_by_park.clear()


# Where groups of tank floats wait in a park: {"id", "at": [x, z], "count": [least, most]}.
static func floats_in(map_id: String) -> Array:
	return _read(map_id).get("floats", [])


# Ground where they stay behind or beside the ball, never ahead of it or over it, because the way ahead teaches something.
static func floats_behind(map_id: String) -> Array[Rect2]:
	return _places(map_id, "floats_behind")


# Ground where none of them ever goes. Before it they say goodbye to the ball.
static func floats_end(map_id: String) -> Array[Rect2]:
	return _places(map_id, "floats_end")


# Ground along the side of a quiet stretch where they may run ahead of the ball all the same, to say goodbye.
static func floats_ahead(map_id: String) -> Array[Rect2]:
	return _places(map_id, "floats_ahead")


# What stands in their way there, two metres high, and is jumped over.
static func floats_hurdles(map_id: String) -> Array[Rect2]:
	return _places(map_id, "floats_hurdles")


static func _places(map_id: String, key: String) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in _read(map_id).get(key, []):
		out.append(Rect2(r[0], r[1], r[2], r[3]))
	return out


# The wheelbarrow that races the ball, {} for none: "way" from start to gate, and what barrow_race.gd takes besides.
static func barrow(map_id: String) -> Dictionary:
	return _read(map_id).get("barrow", {})


# The workers on their pipe who score how the ball goes by, {} for none: what pipe_crew.gd takes. "keep_m": so far round the
# middle of the pipe nothing else stands.
static func pipe_crew(map_id: String) -> Dictionary:
	return _read(map_id).get("pipe_crew", {})


# Who waits on a raft where the water leaves the park, {} for none: "at" [so far to the side of the stream, so far beyond its
# end], "water_m" so far below that end the still water lies, "deck_m" the raft's height over it before "size", which makes
# all of it bigger, and "from_m", so far below and before its end the ball is when they start.
static func judges(map_id: String) -> Dictionary:
	return _read(map_id).get("judges", {})


# Who sits in this park's cage once its pilot has been freed: {"kind": one above, "who": the person the lines know}.
static func cage_guest(map_id: String) -> Dictionary:
	return _read(map_id).get("cage_guest", {})


static func _read(map_id: String) -> Dictionary:
	var path := "res://assets/park/%s/ambient.json" % map_id
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func row(id: String) -> Dictionary:
	return KINDS.get(id, {})


static func for_park(map_id: String) -> Array:
	if _by_park.has(map_id):
		return (_by_park[map_id] as Array).duplicate()
	var parsed := _read(map_id)
	if parsed.is_empty():
		return []
	var ids := []
	for id in parsed.get("kinds", []):
		ids.append(String(id))
	ids.sort()
	_by_park[map_id] = ids
	return ids.duplicate()


static func worlds() -> Array:
	var result := []
	for id in KINDS:
		if not result.has(KINDS[id].world):
			result.append(KINDS[id].world)
	result.sort()
	return result


static func in_band(c: Color) -> bool:
	return in_band_hs(c.h * 360.0, c.s)


static func in_band_hs(hue: float, sat: float) -> bool:
	var warm := hue >= LIFE_HUE.x and hue <= LIFE_HUE.y and sat >= LIFE_SAT.x and sat <= LIFE_SAT.y
	var slate := hue >= SLATE_HUE.x and hue <= SLATE_HUE.y and sat >= SLATE_SAT.x and sat <= SLATE_SAT.y
	return warm or slate


static func is_forbidden_purple(c: Color) -> bool:
	var hue := c.h * 360.0
	return c.s >= NEUTRAL_SAT and hue >= FORBIDDEN_PURPLE_HUE.x and hue <= FORBIDDEN_PURPLE_HUE.y


static func is_neutral(c: Color) -> bool:
	return c.s < NEUTRAL_SAT


const FIELDS := ["world", "role", "model", "height_m", "tris", "palette", "sound", "voice", "call_every",
	"volume_db", "motion", "speed", "flee_speed", "flee_m", "react", "wander_m", "sleep", "homes"]
