extends RefCounted

# Replaces the generic cracked_cache plank box on tagged secret rows with
# world-specific destructible fronts drawn at natural scale (1, 1, 1), or
# "own" when a park builds the place itself. Rows without "front" are untouched.

const Heavy := preload("res://src/core/heavy.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const FrontRubble := preload("res://src/world/front_rubble.gd")

const OWN := "own"
const SIZE_TOL_M := 0.25
const DEFAULT_SINK := 0.25
const DEFAULT_BOARD_Y := 2.6
const DEFAULT_BOARD_BACK := 3.2
const RECESS_DEPTH_M := 3.4
const RECESS_WALL_THICK := 0.55
const MAX_BRICK_M := 1.5
const PREP_BUDGET_USEC := 2000
const SWING_OPEN_DEG := 78.0
const SWING_S := 0.45
# A ball behind a front that still stands is shut in, so from in there it opens at a touch: how far
# behind the inner face the ball's middle counts as touching, and the fastest it may be rolling away.
const INSIDE_REACH_M := 1.3
const INSIDE_AWAY_MPS := 0.5
const HOUSING_OUTER := Vector3(20.0, 11.0, 14.0)
const HOUSING_OPEN_CLEAR_M := 25.0
const HOUSING_WALL_THICK := 1.0
const HOUSING_LOD_MID_M := 110.0
const HOUSING_LOD_FAR_M := 260.0
const HOUSING_LOD_MARGIN_M := 8.0

# Each delivered housing GLB opens toward Godot local -Z with floor at y = 0.0 and
# skirt reaching y = -2.5 m. Rotating by yaw_deg = 180 aligns the mouth with +Z.
# solid_min / solid_max record the collision proxy bounds after that 180° flip.
const HOUSINGS := {
	"w1_fin_cave": {
		"model": "res://assets/models/world_one/w1_fin_cave.glb",
		"mid": "res://assets/models/world_one/w1_fin_cave_mid.glb",
		"far": "res://assets/models/world_one/w1_fin_cave_far.glb",
		"solid_path": "res://assets/models/world_one/w1_fin_cave_solid.glb",
		"solid": "w1_fin_cave_solid",
		"yaw_deg": 180.0,
		"outer": Vector3(20.6, 16.1, 15.3),
		"solid_min": Vector3(-10.3, -2.5, -12.1),
		"solid_max": Vector3(10.3, 13.6, 3.2),
		"opening": Vector2(8.2, 8.1),
		"front_at": Vector3(0.0, 0.0, 0.0),
		"reward_at": Vector3(0.0, 0.0, -4.6),
		"room_size": Vector3(11.6, 7.6, 8.2),
		"recess": "world_one",
	},
	"w1_pump_hut": {
		"model": "res://assets/models/world_one/w1_pump_hut.glb",
		"mid": "res://assets/models/world_one/w1_pump_hut_mid.glb",
		"far": "res://assets/models/world_one/w1_pump_hut_far.glb",
		"solid_path": "res://assets/models/world_one/w1_pump_hut_solid.glb",
		"solid": "w1_pump_hut_solid",
		"yaw_deg": 180.0,
		"outer": Vector3(11.6, 10.8, 10.8),
		"solid_min": Vector3(-5.8, -2.5, -9.5),
		"solid_max": Vector3(5.8, 8.3, 1.3),
		"opening": Vector2(6.2, 6.1),
		"front_at": Vector3(0.0, 0.0, 0.0),
		"reward_at": Vector3(0.0, 0.0, -4.4),
		"room_size": Vector3(9.0, 6.5, 8.0),
		"recess": "world_one",
	},
	"w1_pier": {
		"model": "res://assets/models/world_one/w1_pier.glb",
		"mid": "res://assets/models/world_one/w1_pier_mid.glb",
		"far": "res://assets/models/world_one/w1_pier_far.glb",
		"solid_path": "res://assets/models/world_one/w1_pier_solid.glb",
		"solid": "w1_pier_solid",
		"yaw_deg": 180.0,
		"outer": Vector3(11.2, 13.5, 9.6),
		"solid_min": Vector3(-5.6, -2.5, -8.4),
		"solid_max": Vector3(5.6, 11.0, 1.2),
		"opening": Vector2(5.8, 6.1),
		"front_at": Vector3(0.0, 0.0, 0.0),
		"reward_at": Vector3(0.0, 0.0, -4.0),
		"room_size": Vector3(8.0, 6.5, 7.0),
		"recess": "world_one",
	},
	"w2_adit": {
		"model": "res://assets/models/world_two/w2_adit.glb",
		"mid": "res://assets/models/world_two/w2_adit_mid.glb",
		"far": "res://assets/models/world_two/w2_adit_far.glb",
		"solid_path": "res://assets/models/world_two/w2_adit_solid.glb",
		"solid": "w2_adit_solid",
		"yaw_deg": 180.0,
		"outer": Vector3(26.0, 15.8, 18.0),
		"solid_min": Vector3(-13.0, -2.5, -14.5),
		"solid_max": Vector3(13.0, 13.3, 3.5),
		"opening": Vector2(10.3, 8.1),
		"front_at": Vector3(0.0, 0.0, 0.0),
		"reward_at": Vector3(0.0, 0.0, -5.6),
		"room_size": Vector3(13.0, 8.3, 10.5),
		"recess": "world_two",
	},
	"w2_column_nook": {
		"model": "res://assets/models/world_two/w2_column_nook.glb",
		"mid": "res://assets/models/world_two/w2_column_nook_mid.glb",
		"far": "res://assets/models/world_two/w2_column_nook_far.glb",
		"solid_path": "res://assets/models/world_two/w2_column_nook_solid.glb",
		"solid": "w2_column_nook_solid",
		"yaw_deg": 180.0,
		"outer": Vector3(14.5, 13.0, 13.0),
		"solid_min": Vector3(-7.25, -2.5, -10.8),
		"solid_max": Vector3(7.25, 10.5, 2.2),
		"opening": Vector2(6.3, 5.2),
		"front_at": Vector3(0.0, 0.0, 0.0),
		"reward_at": Vector3(0.0, 0.0, -4.4),
		"room_size": Vector3(9.0, 6.0, 8.0),
		"recess": "world_two",
	},
	"w3_hollow_stone": {
		"model": "res://assets/models/world_three/w3_hollow_stone.glb",
		"mid": "res://assets/models/world_three/w3_hollow_stone_mid.glb",
		"far": "res://assets/models/world_three/w3_hollow_stone_far.glb",
		"solid_path": "res://assets/models/world_three/w3_hollow_stone_solid.glb",
		"solid": "w3_hollow_stone_solid",
		"yaw_deg": 180.0,
		"outer": Vector3(14.9, 12.5, 12.55),
		"solid_min": Vector3(-7.45, -2.5, -10.0),
		"solid_max": Vector3(7.45, 10.0, 2.55),
		"opening": Vector2(5.8, 5.8),
		"front_at": Vector3(0.0, 0.0, 0.0),
		"reward_at": Vector3(0.0, 0.0, -4.0),
		"room_size": Vector3(9.0, 6.5, 7.0),
		"recess": "world_three",
	},
}

# What a front is made of, by the sound it breaks with.
const STUFF := {"wood": "wood", "scrap": "metal", "glass": "metal"}

const FRONTS := {
	"brick_infill": {
		"whole": "res://assets/models/world_one/ph_brick_infill_whole.glb",
		"broken": "",
		"falls": true,
		"loose": "res://assets/models/world_one/ph_brick_chunks.glb",
		"loose_count": 10,
		"recess": "world_one",
		"break_mode": "swap",
		"size": Vector3(8.0, 8.0, 0.62),
		"fit_mouth": true,
		"sound": "destructible_brick",
		"clue": "water_seep",
		"board_y": 2.9,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.3,
		"back_wall": true,
	},
	"steel_window": {
		"whole": "res://assets/models/world_one/ph_steel_window.glb",
		"broken": "res://assets/models/world_one/ph_steel_window_broken.glb",
		"loose": "res://assets/models/world_one/ph_steel_window_panes.glb",
		"loose_count": 8,
		"recess": "world_one",
		"break_mode": "swap",
		"size": Vector3(6.0, 12.0, 0.34),
		"sound": "destructible_glass",
		"clue": "warm_light",
		"board_y": 3.2,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.25,
		"back_wall": true,
	},
	"steel_shutter": {
		"whole": "res://assets/models/world_one/ph_steel_shutter.glb",
		"broken": "res://assets/models/world_one/ph_steel_shutter_folded.glb",
		"loose": "",
		"recess": "world_one",
		"break_mode": "swap",
		"size": Vector3(4.0, 14.0, 0.425),
		"sound": "destructible_scrap",
		"clue": "gap_light",
		"board_y": 3.0,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.25,
		"back_wall": true,
	},
	"valve_door": {
		"whole": "res://assets/models/world_one/valve_door.glb",
		"broken": "",
		"loose": "",
		"recess": "world_one",
		"break_mode": "swing",
		"size": Vector3(12.0, 6.5, 1.1),
		"sound": "destructible_scrap",
		"clue": "gap_light",
		"board_y": 3.0,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.3,
		"back_wall": true,
	},
	"gate_boards": {
		"whole": "res://assets/models/world_one/head_gate_board.glb",
		"broken": "",
		"loose": "res://assets/models/world_one/siphon_board.glb",
		"loose_count": 4,
		"repeat_x": 2,
		"recess": "world_one",
		"break_mode": "scatter",
		"size": Vector3(5.96, 4.96, 0.34),
		"sound": "destructible_wood",
		"clue": "water_seep",
		"board_y": 2.4,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.2,
		"back_wall": true,
	},
	"crust_wall": {
		"whole": "res://assets/models/world_two/sink_crust_wall.glb",
		"broken": "",
		"loose": "res://assets/models/world_two/sink_crust_wall_plates.glb",
		"loose_count": 6,
		"ring": "res://assets/models/world_two/sink_crust_wall_ring.glb",
		"recess": "world_two",
		"break_mode": "scatter",
		"size": Vector3(10.01, 7.97, 2.61),
		"sound": "destructible_rock",
		"clue": "water_seep",
		"board_y": 3.0,
		"board_z": -RECESS_DEPTH_M - 0.6,
		"sink": 0.35,
		"back_wall": true,
	},
	"caisson_plate": {
		"whole": "res://assets/models/world_two/sink_caisson_plate.glb",
		"broken": "res://assets/models/world_two/sink_caisson_plate_torn.glb",
		"loose": "",
		"recess": "world_two",
		"break_mode": "swap",
		"size": Vector3(6.1, 5.0, 0.77),
		"sound": "destructible_scrap",
		"clue": "gap_light",
		"board_y": 2.5,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.25,
		"back_wall": true,
	},
	"plank_dam": {
		"whole": "res://assets/models/world_two/sink_plank_dam.glb",
		"broken": "",
		"loose": "res://assets/models/world_two/sink_room_timber_snap.glb",
		"loose_count": 4,
		"recess": "world_two",
		"break_mode": "scatter",
		"size": Vector3(12.66, 4.18, 2.79),
		"sound": "destructible_wood",
		"clue": "gap_light",
		"board_y": 2.4,
		"board_z": -RECESS_DEPTH_M - 0.6,
		"sink": 0.3,
		"back_wall": true,
	},
	"barred_window": {
		"whole": "res://assets/models/world_one/barred_window.glb",
		"broken": "res://assets/models/world_one/barred_window_broken.glb",
		"loose": "res://assets/models/world_one/barred_window_loose.glb",
		"loose_count": 7,
		"yaw_deg": 180.0,
		"recess": "world_one",
		"break_mode": "swap",
		"size": Vector3(6.0, 6.0, 0.4),
		"sound": "destructible_scrap",
		"clue": "warm_light",
		"board_y": 2.8,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.0,
		"back_wall": true,
	},
	"vault_shutter": {
		"whole": "res://assets/models/world_one/vault_shutter.glb",
		"broken": "res://assets/models/world_one/vault_shutter_broken.glb",
		"loose": "res://assets/models/world_one/vault_shutter_loose.glb",
		"loose_count": 6,
		"yaw_deg": 180.0,
		"recess": "world_one",
		"break_mode": "swap",
		"size": Vector3(5.6, 6.0, 0.52),
		"sound": "destructible_scrap",
		"clue": "gap_light",
		"board_y": 2.8,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.0,
		"back_wall": true,
	},
	"iron_hatch": {
		"whole": "res://assets/models/world_three/iron_hatch.glb",
		"broken": "res://assets/models/world_three/iron_hatch_broken.glb",
		"loose": "",
		"yaw_deg": 180.0,
		"recess": "world_three",
		"break_mode": "swap",
		"size": Vector3(5.6, 5.6, 0.66),
		"sound": "destructible_scrap",
		"clue": "gap_light",
		"board_y": 2.6,
		"board_z": -RECESS_DEPTH_M,
		"sink": 0.0,
		"back_wall": true,
	},
}

const RECESS_STYLES := {
	"world_one": {
		"albedo": "res://assets/textures/pbr/nb3_w1_dam_concrete_albedo.png",
		"normal": "res://assets/textures/pbr/nb3_w1_dam_concrete_normal.png",
		"roughness": "res://assets/textures/pbr/nb3_w1_dam_concrete_roughness.png",
		"tint": Color(0.28, 0.29, 0.30),
		"back_panel": "res://assets/models/world_one/ph_wall_panel_tide.glb",
		"post": "",
	},
	"world_two": {
		"albedo": "res://assets/textures/pbr/nb3_w2_basalt_strata_albedo.png",
		"normal": "res://assets/textures/pbr/nb3_w2_basalt_strata_normal.png",
		"roughness": "res://assets/textures/pbr/nb3_w2_basalt_strata_roughness.png",
		"tint": Color(0.24, 0.20, 0.19),
		"back_panel": "",
		"post": "res://assets/models/world_two/sink_room_timber.glb",
	},
	"world_three": {
		"albedo": "res://assets/textures/pbr/nb3_w3_cloud_stone_albedo.png",
		"normal": "res://assets/textures/pbr/nb3_w3_cloud_stone_normal.png",
		"roughness": "res://assets/textures/pbr/nb3_w3_cloud_stone_roughness.png",
		"tint": Color(0.46, 0.40, 0.36),
		"back_panel": "",
		"post": "",
	},
}


static func known_housing(id: String) -> bool:
	return HOUSINGS.has(id)


static func housing_spec(id: String) -> Dictionary:
	return HOUSINGS.get(id, {})


static func known(id: String) -> bool:
	return id == OWN or FRONTS.has(id)


static func check_size(drawn: Vector3, table_sz: Vector3) -> bool:
	return (
		absf(drawn.x - table_sz.x) <= SIZE_TOL_M
		and absf(drawn.y - table_sz.y) <= SIZE_TOL_M
		and absf(drawn.z - table_sz.z) <= SIZE_TOL_M
	)


static func has_legacy_cache(site: Node3D) -> bool:
	if site == null:
		return false
	return (
		site.find_child("CacheShell", true, false) != null
		or site.find_child("CacheWall", true, false) != null
		or site.find_child("CachePedestal", true, false) != null
	)


static func validate_spec(spec: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var h_id := String(spec.get("housing", ""))
	if h_id != "" and not known_housing(h_id):
		errors.append("unknown housing '%s'" % h_id)
	var id := String(spec.get("front", ""))
	if id.is_empty():
		return errors
	if not known(id):
		errors.append("unknown front '%s'" % id)
		return errors
	if id == OWN:
		var raw: Variant = spec.get("size", null)
		if not (raw is Vector3) and not (raw is Array and (raw as Array).size() >= 3):
			errors.append("own front missing [w, h, d] size")
		return errors
	var row: Dictionary = FRONTS[id]
	var whole_path := String(row.get("whole", ""))
	if whole_path == "" or not ResourceLoader.exists(whole_path):
		errors.append("front '%s' missing whole model %s" % [id, whole_path])
	return errors


static func from_spec(spec: Dictionary) -> Dictionary:
	var id := String(spec.get("front", ""))
	if id.is_empty():
		return {}
	var errs := validate_spec(spec)
	if not errs.is_empty():
		push_warning("secret_fronts: %s" % errs[0])
		return {}
	var out := {"front": id}
	var h_id := String(spec.get("housing", ""))
	if h_id != "":
		out["housing"] = h_id
	if bool(spec.get("workshop", false)):
		out["workshop"] = true
	if id == OWN:
		var raw: Variant = spec.get("size", [6.0, 5.0, 1.0])
		if raw is Vector3:
			out["size"] = raw
		elif raw is Array and (raw as Array).size() >= 3:
			out["size"] = Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
		else:
			out["size"] = Vector3(6.0, 5.0, 1.0)
	else:
		var row: Dictionary = FRONTS[id]
		out["size"] = (row["size"] as Vector3) * _fit(row, h_id)
	return out


# How much a wall that is larger than its shell's mouth is shrunk to stand in it: 1.0 for any other.
static func _fit(row: Dictionary, housing_id: String) -> float:
	if not bool(row.get("fit_mouth", false)) or not HOUSINGS.has(housing_id):
		return 1.0
	var mouth: Vector2 = HOUSINGS[housing_id]["opening"]
	var size: Vector3 = row["size"]
	return minf(1.0, minf(mouth.x / size.x, mouth.y / size.y))


# The inside of the shell a front stands in: width, height and depth. Zero without one.
static func room_of(state: Dictionary) -> Vector3:
	var id := String(state.get("housing", ""))
	return HOUSINGS[id]["room_size"] if HOUSINGS.has(id) else Vector3.ZERO


# Whether a ball at `local` (the room's frame), moving `out_mps` towards the front's outer face, is
# shut in the room behind it and against the front. Only the slab right behind the front counts, no
# wider and no higher than the front, so that no ball outside the room's walls or on its roof is in it.
static func opens_from_inside(state: Dictionary, local: Vector3, out_mps: float) -> bool:
	if bool(state.get("opened", false)) or not bool(state.get("shut_room", false)) or out_mps < -INSIDE_AWAY_MPS:
		return false
	var sz: Vector3 = state["size"]
	var sink := float(state["sink"])
	var behind := -sz.z * 0.5 - local.z
	return behind >= 0.0 and behind <= INSIDE_REACH_M + maxf(0.0, out_mps) / 30.0 \
		and absf(local.x) <= sz.x * 0.5 and local.y > -sink - 1.0 and local.y < sz.y - sink


# Whether the ball that opens the front stands behind it.
static func _struck_from_inside(site: Node3D, sz: Vector3, ball_at: Vector3) -> bool:
	if ball_at == Vector3.INF:
		return false
	var local := site.to_local(ball_at) if site.is_inside_tree() else ball_at
	return local.z < -sz.z * 0.5


# How far to the side of a fitted wall its shell reaches. Zero for a wall that was not fitted.
static func shell_reach(state: Dictionary) -> float:
	var id := String(state.get("housing", ""))
	if not HOUSINGS.has(id) or not bool(FRONTS.get(String(state.get("front", "")), {}).get("fit_mouth", false)):
		return 0.0
	return (HOUSINGS[id]["outer"] as Vector3).x * 0.5


static func size_of(info: Dictionary) -> Vector3:
	if info.has("size") and info["size"] is Vector3:
		return info["size"]
	var id := String(info.get("front", ""))
	if FRONTS.has(id):
		return FRONTS[id]["size"]
	return Vector3(6.0, 5.0, 1.0)


static func board_at(info: Dictionary) -> Vector3:
	var h_id := String(info.get("housing", ""))
	if h_id != "" and HOUSINGS.has(h_id):
		var h: Dictionary = HOUSINGS[h_id]
		var rsz: Vector3 = h["room_size"]
		return Vector3(0.0, 3.0, -rsz.z + 0.35)
	var id := String(info.get("front", ""))
	var sz := size_of(info)
	if id == OWN:
		return Vector3(0.0, minf(sz.y * 0.5, 3.2), -(sz.z * 0.5 + 0.35))
	var row: Dictionary = FRONTS.get(id, {})
	return Vector3(0.0, float(row.get("board_y", DEFAULT_BOARD_Y)), float(row.get("board_z", -DEFAULT_BOARD_BACK)))


static func reward_at(info: Dictionary) -> Vector3:
	var h_id := String(info.get("housing", ""))
	if h_id != "" and HOUSINGS.has(h_id):
		return HOUSINGS[h_id]["reward_at"]
	return Vector3(0.0, 0.0, -4.0)


static func build(site: Node3D, info: Dictionary, make_wall: Callable) -> Dictionary:
	var id := String(info.get("front", ""))
	var sz := size_of(info)
	var row: Dictionary = FRONTS.get(id, {})
	var h_id := String(info.get("housing", ""))
	var has_housing := h_id != "" and HOUSINGS.has(h_id)
	var sink := 0.0 if has_housing else float(row.get("sink", DEFAULT_SINK))
	var yaw_deg := float(row.get("yaw_deg", 0.0))
	var mid_y := sz.y * 0.5 - sink
	var wall: Node3D = make_wall.call(site, sz, Vector3(0.0, mid_y, 0.0))
	wall.name = "FrontWall"
	var whole_root: Node3D = null
	var repeat_x := maxi(1, int(row.get("repeat_x", 1)))
	var back_pos := board_at(info)
	var bricks := bool(row.get("falls", false))

	var housing_root: Node3D = null
	var housing_solids: Array[AABB] = []
	var housing_tris := PackedVector3Array()
	if id != OWN:
		var whole_path := String(row.get("whole", ""))
		if whole_path != "" and ResourceLoader.exists(whole_path):
			whole_root = _place_natural(whole_path, repeat_x, yaw_deg)
			whole_root.name = "FrontWhole"
			_dress_rock(whole_root)
			# Natural scale (1,1,1): seat bottom at local y = -sink; tuck slightly inside housed mouths.
			whole_root.position = Vector3(0.0, -sz.y * 0.5, -0.25 if has_housing else 0.0)
			if not row.is_empty():
				whole_root.scale = Vector3.ONE * _fit(row, h_id)
			wall.add_child(whole_root)
		_attach_clue(wall, sz, String(row.get("clue", "")))
		var ring_path := String(row.get("ring", ""))
		if not has_housing and ring_path != "" and ResourceLoader.exists(ring_path):
			var ring_node := _make_instance(ring_path)
			if ring_node != null:
				ring_node.name = "FrontRing"
				ring_node.position = Vector3(0.0, -sink, 0.0)
				site.add_child(ring_node)
		if has_housing:
			var built_h := _build_housing(site, h_id, make_wall)
			housing_root = built_h["root"]
			housing_solids = built_h["solids"]
			housing_tris = built_h.get("solid_tris", PackedVector3Array())
		elif bool(row.get("back_wall", true)) and not bool(info.get("workshop", false)):
			_build_recess(site, sz, sink, back_pos, String(row.get("recess", "world_one")))

	var sound := String(row.get("sound", "destructible_rock"))
	Heavy.mark(wall, STUFF.get(sound.trim_prefix("destructible_"), "rock"), sz.y, Heavy.views(wall), true)

	var board_node := Node3D.new()
	board_node.name = "FrontBoardMount"
	board_node.position = back_pos
	board_node.visible = false
	site.add_child(board_node)

	var broken_path := String(row.get("broken", ""))
	var loose_path := String(row.get("loose", ""))
	var break_mode := String(row.get("break_mode", "swap"))
	var needs_prep := id != OWN and (
		(break_mode != "swing" and broken_path != "" and ResourceLoader.exists(broken_path))
		or (bricks and whole_root != null)
		or (loose_path != "" and ResourceLoader.exists(loose_path))
	)
	var state := {
		"front": id,
		"housing": h_id,
		# Whether there is a closed room behind the front; a workshop or an own front has none.
		"shut_room": id != OWN and (has_housing
			or (bool(row.get("back_wall", true)) and not bool(info.get("workshop", false)))),
		"housing_root": housing_root,
		"housing_solids": housing_solids,
		"housing_solid_tris": housing_tris,
		"reward_at": reward_at(info),
		"size": sz,
		"sink": sink,
		"yaw_deg": yaw_deg,
		"wall": wall,
		"whole": whole_root,
		"whole_path": String(row.get("whole", "")),
		"broken_path": broken_path,
		"loose_path": loose_path,
		"loose_count": int(row.get("loose_count", 6)),
		"broken_node": null,
		"rubble": null,
		"break_mode": break_mode,
		"falls": bricks,
		"repeat_x": repeat_x,
		"sound": sound,
		"board_node": board_node,
		"board_pos": back_pos,
		"board_nodes": [],
		"opened": false,
		"prep_done": not needs_prep,
		"prep_job": {},
		"used_fallback": false,
	}
	if needs_prep:
		var ticket := FrontPrepTicket.new()
		ticket.name = "FrontPrepTicket"
		ticket.site = site
		ticket.state = state
		ticket.step_fn = Callable(_step_prep)
		site.add_child(ticket)
	return state


# Already broken when the ball arrives: the opening, without the noise and the flying pieces.
static func stand_open(site: Node3D, state: Dictionary) -> void:
	var quiet := state.duplicate()
	quiet["sound"] = ""
	quiet["quiet"] = true
	break_open(site, quiet)
	state["opened"] = true
	state["prep_done"] = true
	state["prep_job"] = {}
	state["broken_node"] = quiet.get("broken_node")
	state["rubble"] = quiet.get("rubble")
	state["used_fallback"] = bool(quiet.get("used_fallback", false))


static func break_open(
	site: Node3D,
	state: Dictionary,
	sfx_parent: Node = null,
	stream_lookup: Callable = Callable(),
	ball_velocity: Vector3 = Vector3.ZERO,
	ball_at: Vector3 = Vector3.INF
) -> void:
	if bool(state.get("opened", false)):
		return
	state["opened"] = true
	var sz: Vector3 = state.get("size", Vector3(6.0, 5.0, 1.0))
	var sink := float(state.get("sink", DEFAULT_SINK))
	var repeat_x := maxi(1, int(state.get("repeat_x", 1)))
	var mode := String(state.get("break_mode", "swap"))
	var yaw_deg := float(state.get("yaw_deg", 0.0))

	if mode == "swing":
		var whole_path := String(state.get("whole_path", ""))
		if whole_path != "" and ResourceLoader.exists(whole_path):
			var hinge := Node3D.new()
			hinge.name = "FrontSwungDoor"
			hinge.position = Vector3(-sz.x * 0.5, -sink, 0.0)
			var door := _place_natural(whole_path, repeat_x, yaw_deg)
			door.position = Vector3(sz.x * 0.5, 0.0, 0.0)
			hinge.add_child(door)
			site.add_child(hinge)
			var sw := DoorSwing.new()
			# The door swings away from whoever strikes it.
			sw.target_rad = deg_to_rad(SWING_OPEN_DEG) * (-1.0 if _struck_from_inside(site, sz, ball_at) else 1.0)
			hinge.add_child(sw)
	else:
		if not bool(state.get("prep_done", false)):
			# Broken before background preparation finished: fall back to the immediate path.
			_clear_partial_prep(state)
			state["prep_done"] = true
			state["used_fallback"] = true
			var broken_path := String(state.get("broken_path", ""))
			if broken_path != "" and ResourceLoader.exists(broken_path):
				var broken := _place_natural(broken_path, repeat_x, yaw_deg)
				broken.name = "FrontBroken"
				broken.position = Vector3(0.0, -sink, 0.0)
				_dress_rock(broken)
				site.add_child(broken)
				state["broken_node"] = broken
			var loose_fallback := "" if bool(state.get("quiet", false)) else String(state.get("loose_path", ""))
			state["rubble"] = _prepare_rubble(site, String(state.get("front", "")), sz, sink,
				state.get("wall"), state.get("whole"), bool(state.get("falls", false)),
				loose_fallback, maxi(1, int(state.get("loose_count", 6))))
		var broken_node: Node3D = state.get("broken_node")
		if broken_node != null and is_instance_valid(broken_node):
			broken_node.visible = true

	_let_fall(site, state, ball_velocity, ball_at)

	var board_node: Node3D = state.get("board_node")
	if board_node != null and is_instance_valid(board_node):
		board_node.visible = true
	for bn in state.get("board_nodes", []):
		if bn is Node3D and is_instance_valid(bn):
			(bn as Node3D).visible = true
	var sound_id := String(state.get("sound", ""))
	if sound_id != "" and sfx_parent != null and is_instance_valid(sfx_parent) and stream_lookup.is_valid():
		var stream: AudioStreamWAV = stream_lookup.call(sound_id)
		if stream != null:
			var p := AudioStreamPlayer3D.new()
			p.name = "FrontBreakSfx"
			p.stream = stream
			p.bus = "SFX"
			p.volume_db = -4.0
			p.unit_size = 18.0
			p.max_distance = 80.0
			sfx_parent.add_child(p)
			p.play()
			p.finished.connect(p.queue_free)


static func _clear_partial_prep(state: Dictionary) -> void:
	var broken_node = state.get("broken_node")
	if broken_node != null and is_instance_valid(broken_node):
		broken_node.queue_free()
	state["broken_node"] = null
	var rubble = state.get("rubble")
	if rubble != null and is_instance_valid(rubble):
		rubble.queue_free()
	state["rubble"] = null
	var job: Dictionary = state.get("prep_job", {})
	var claims: Dictionary = job.get("claims", {})
	if not claims.is_empty():
		BackgroundLoads.drop_claims(claims)
	for part: Dictionary in job.get("parts", []):
		for view: MeshInstance3D in part["views"]:
			if is_instance_valid(view):
				view.free()
	state["prep_job"] = {}


static func _claim_load(job: Dictionary, path: String) -> ResourceLoader.ThreadLoadStatus:
	var claims: Dictionary = job["claims"]
	BackgroundLoads.claim(claims, path)
	return BackgroundLoads.status(path)


# Advances background preparation for one front until `deadline_usec`.
# Returns true when work happened or finished; false when only waiting on a worker thread load.
static func _step_prep(site: Node3D, state: Dictionary, deadline_usec: int) -> bool:
	if bool(state.get("prep_done", false)) or bool(state.get("opened", false)):
		return true
	var job: Dictionary = state["prep_job"]
	if job.is_empty():
		var mode := String(state.get("break_mode", "swap"))
		var broken_path := String(state.get("broken_path", ""))
		var loose_path := String(state.get("loose_path", ""))
		var bricks := bool(state.get("falls", false)) and state.get("whole") != null
		var sz: Vector3 = state.get("size", Vector3(6.0, 5.0, 1.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([String(state.get("front", "")), int(sz.x * 10.0), int(sz.y * 10.0)])
		job = {
			"broken_phase": "load" if (mode != "swing" and broken_path != "" and ResourceLoader.exists(broken_path)) else "none",
			"loose_phase": "load" if (loose_path != "" and ResourceLoader.exists(loose_path)) else "none",
			"bricks_phase": "boxes_init" if bricks else "none",
			"parts_phase": "wait" if (loose_path != "" and ResourceLoader.exists(loose_path)) else "none",
			"rng": rng,
			"claims": {},
		}
		state["prep_job"] = job
		# Kick off background loads via the shared loader so worker threads never deadlock.
		if job["broken_phase"] == "load":
			_claim_load(job, broken_path)
		if job["loose_phase"] == "load":
			_claim_load(job, loose_path)

	var did_work := false
	var sz: Vector3 = state.get("size", Vector3(6.0, 5.0, 1.0))
	var sink := float(state.get("sink", DEFAULT_SINK))

	if job["broken_phase"] == "load":
		var bp := String(state.get("broken_path", ""))
		var bs := _claim_load(job, bp)
		if bs == ResourceLoader.THREAD_LOAD_LOADED:
			var packed := BackgroundLoads.take_claimed(job["claims"], bp) as PackedScene
			if packed != null:
				var broken := _place_packed(packed, maxi(1, int(state.get("repeat_x", 1))), float(state.get("yaw_deg", 0.0)))
				broken.name = "FrontBroken"
				broken.position = Vector3(0.0, -sink, 0.0)
				broken.visible = false
				_dress_rock(broken)
				site.add_child(broken)
				state["broken_node"] = broken
			job["broken_phase"] = "done"
			did_work = true
		elif bs == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.take_claimed(job["claims"], bp)
			job["broken_phase"] = "done"
		if Time.get_ticks_usec() >= deadline_usec:
			return did_work

	if job["loose_phase"] == "load":
		var lp := String(state.get("loose_path", ""))
		var ls := _claim_load(job, lp)
		if ls == ResourceLoader.THREAD_LOAD_LOADED:
			job["loose_packed"] = BackgroundLoads.take_claimed(job["claims"], lp) as PackedScene
			job["loose_phase"] = "ready"
			did_work = true
		elif ls == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.take_claimed(job["claims"], lp)
			job["loose_phase"] = "done"
			job["parts_phase"] = "none"

	if job["bricks_phase"] != "none" and job["bricks_phase"] != "done":
		did_work = true
		if not _step_bricks_prep(site, state, job, sz, sink, deadline_usec):
			return true

	if job["parts_phase"] != "none" and job["parts_phase"] != "done":
		if job["loose_phase"] == "ready":
			did_work = true
			if not _step_parts_prep(site, state, job, sz, sink, deadline_usec):
				return true

	var done: bool = (
		job["broken_phase"] in ["none", "done"]
		and job["bricks_phase"] in ["none", "done"]
		and job["parts_phase"] in ["none", "done"]
	)
	if done:
		BackgroundLoads.drop_claims(job["claims"])
		state["prep_done"] = true
		state["prep_job"] = {}
		return true
	return did_work


static func _ensure_rubble_node(site: Node3D, state: Dictionary) -> Node3D:
	var rubble = state.get("rubble")
	if rubble == null or not is_instance_valid(rubble):
		var node := FrontRubble.new()
		node.name = "FrontLoose"
		node.visible = false
		node.set_process(false)
		site.add_child(node)
		state["rubble"] = node
		rubble = node
	return rubble


static func brick_batch_material(paint: Material) -> Material:
	if paint is BaseMaterial3D:
		var mat := paint.duplicate() as BaseMaterial3D
		# The pieces are one unit box stretched to size: the texture has to lie by the world, not the box.
		mat.uv1_world_triplanar = mat.uv1_triplanar
		return mat
	return paint


static func _step_bricks_prep(site: Node3D, state: Dictionary, job: Dictionary, sz: Vector3, sink: float,
		deadline_usec: int) -> bool:
	var phase := String(job["bricks_phase"])
	if phase == "boxes_init":
		var wall: Node3D = state["wall"]
		var whole: Node3D = state["whole"]
		var stood := Transform3D(Basis.IDENTITY, Vector3(0.0, sz.y * 0.5 - sink, 0.0))
		var views: Array[Dictionary] = []
		var paint: Material = null
		for view: MeshInstance3D in whole.find_children("*", "MeshInstance3D", true, false):
			views.append({"xf": stood * _rel_xf(wall, view), "mesh": view.mesh})
			if paint == null:
				paint = view.get_active_material(0)
		job["brick_views"] = views
		job["brick_view_i"] = 0
		job["brick_paint"] = paint
		job["brick_boxes"] = [] as Array[AABB]
		job["brick_scan"] = {}
		job["bricks_phase"] = "boxes"
		phase = "boxes"
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	if phase == "boxes":
		var views: Array = job["brick_views"]
		var boxes: Array[AABB] = job["brick_boxes"]
		while int(job["brick_view_i"]) < views.size():
			var entry: Dictionary = views[int(job["brick_view_i"])]
			var scan: Dictionary = job["brick_scan"]
			if scan.is_empty():
				scan = FrontRubble.start_boxes(entry["mesh"])
				job["brick_scan"] = scan
			if not FrontRubble.step_boxes(scan, deadline_usec):
				return false
			var xf: Transform3D = entry["xf"]
			for box: AABB in scan["boxes"]:
				var placed_box := xf * box
				if placed_box.get_longest_axis_size() <= MAX_BRICK_M:
					boxes.append(placed_box)
			job["brick_scan"] = {}
			job["brick_view_i"] = int(job["brick_view_i"]) + 1
			if Time.get_ticks_usec() >= deadline_usec:
				return false
		if boxes.is_empty():
			job["bricks_phase"] = "done"
			return true
		job["stub_job"] = FrontRubble.start_stubs(boxes)
		job["bricks_phase"] = "stubs"
		phase = "stubs"
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	if phase == "stubs":
		if not FrontRubble.step_stubs(job["stub_job"], deadline_usec):
			return false
		job["brick_stays"] = job["stub_job"]["stays"]
		job["bricks_phase"] = "batch_init"
		phase = "batch_init"
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	if phase == "batch_init":
		var boxes: Array[AABB] = job["brick_boxes"]
		var rubble := _ensure_rubble_node(site, state)
		var batch := MultiMeshInstance3D.new()
		batch.name = "FrontBricks"
		batch.multimesh = MultiMesh.new()
		batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		var brick := BoxMesh.new()
		brick.size = Vector3.ONE
		batch.multimesh.mesh = brick
		batch.multimesh.instance_count = boxes.size()
		batch.material_override = brick_batch_material(job["brick_paint"])
		rubble.add_child(batch)
		job["brick_batch"] = batch.multimesh
		job["brick_i"] = 0
		job["bricks_phase"] = "nodes"
		phase = "nodes"
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	if phase == "nodes":
		var rubble := _ensure_rubble_node(site, state)
		var boxes: Array[AABB] = job["brick_boxes"]
		var stays: Array[bool] = job["brick_stays"]
		var mm: MultiMesh = job["brick_batch"]
		var rng: RandomNumberGenerator = job["rng"]
		var i := int(job["brick_i"])
		while i < boxes.size():
			var end_i := mini(i + 32, boxes.size())
			for k in range(i, end_i):
				var box := boxes[k]
				var draw := _draw_brick.bind(mm, k, box.size)
				if stays[k]:
					rubble.keep(box, draw)
				else:
					rubble.prepare(box.size, box.get_center(), rng.randf_range(-1.6, 1.6),
						rng.randi_range(-1, 1), k % 3 != 0, draw, false)
			i = end_i
			job["brick_i"] = i
			if i < boxes.size() and Time.get_ticks_usec() >= deadline_usec:
				return false
		job["bricks_phase"] = "done"
	return true


static func _step_parts_prep(site: Node3D, state: Dictionary, job: Dictionary, sz: Vector3, sink: float,
		deadline_usec: int) -> bool:
	var phase := String(job["parts_phase"])
	if phase == "wait":
		var packed: PackedScene = job.get("loose_packed")
		var parts := _parts_of_packed(packed)
		if parts.is_empty():
			job["parts_phase"] = "done"
			job["loose_phase"] = "done"
			return true
		job["parts"] = parts
		job["part_i"] = int(job.get("part_i", 0))
		job["parts_phase"] = "nodes"
		phase = "nodes"
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	if phase == "nodes":
		var rubble := _ensure_rubble_node(site, state)
		var parts: Array = job["parts"]
		var count := maxi(1, int(state.get("loose_count", 6)))
		var rng: RandomNumberGenerator = job["rng"]
		var i := int(job["part_i"])
		while i < count:
			var part: Dictionary = parts[i % parts.size()]
			var size: Vector3 = part["size"]
			var piece := Node3D.new()
			for view: MeshInstance3D in part["views"]:
				piece.add_child(view.duplicate())
			rubble.add_child(piece)
			var from := Vector3(rng.randf_range(-sz.x * 0.35, sz.x * 0.35),
				maxf(rng.randf_range(0.6, minf(sz.y * 0.55, 3.8)), size.y * 0.5) - sink, rng.randf_range(-0.2, 0.2))
			rubble.prepare(size, from, rng.randf_range(-1.6, 1.6), rng.randi_range(-1, 1), false,
				_draw_part.bind(piece), true)
			i += 1
			job["part_i"] = i
			if i < count and Time.get_ticks_usec() >= deadline_usec:
				return false
		for part: Dictionary in parts:
			for view: MeshInstance3D in part["views"]:
				view.free()
		job["parts"] = []
		job["parts_phase"] = "done"
		job["loose_phase"] = "done"
	return true


# Prebuilds the broken front's pieces immediately (used only when broken before slicing finishes).
static func _prepare_rubble(site: Node3D, id: String, sz: Vector3, sink: float, wall: Node3D,
		whole: Node3D, bricks: bool, loose_path: String, loose_count: int) -> Node3D:
	var loose := loose_path != "" and ResourceLoader.exists(loose_path)
	if not (bricks and whole != null) and not loose:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, int(sz.x * 10.0), int(sz.y * 10.0)])
	var rubble := FrontRubble.new()
	rubble.name = "FrontLoose"
	rubble.visible = false
	rubble.set_process(false)
	site.add_child(rubble)
	if bricks and whole != null:
		_prepare_bricks(rubble, sz, sink, wall, whole, rng)
	if loose:
		_prepare_parts(rubble, loose_path, loose_count, sz, sink, rng)
	return rubble


# Starts the prebuilt pieces from where the ball struck.
static func _let_fall(site: Node3D, state: Dictionary, ball_velocity: Vector3, ball_at: Vector3) -> void:
	var rubble = state.get("rubble")
	if rubble == null or not is_instance_valid(rubble):
		return
	var sz: Vector3 = state.get("size", Vector3(6.0, 5.0, 1.0))
	var sink := float(state.get("sink", DEFAULT_SINK))
	var placed := site.is_inside_tree()
	var velocity: Vector3 = site.global_basis.inverse() * ball_velocity if placed else ball_velocity
	var hit := Vector3(0.0, 1.5, 0.0)
	if ball_at != Vector3.INF:
		var local := site.to_local(ball_at) if placed else ball_at
		hit = Vector3(clampf(local.x, -sz.x * 0.5, sz.x * 0.5), clampf(local.y, 0.5, sz.y - sink), 0.0)
	# Struck from behind, the pieces go out of the room however slow the ball is.
	if _struck_from_inside(site, sz, ball_at):
		velocity = Vector3(0.0, 0.0, maxf(velocity.z, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.name, int(sz.x * 10.0), int(sz.y * 10.0)])
	rubble.launch(hit, velocity, rng, bool(state.get("quiet", false)))


# Every brick of the whole wall as its own piece, all of them drawn in one batch in the wall's paint.
static func _prepare_bricks(rubble: Node, sz: Vector3, sink: float, wall: Node3D, whole: Node3D,
		rng: RandomNumberGenerator) -> void:
	var stood := Transform3D(Basis.IDENTITY, Vector3(0.0, sz.y * 0.5 - sink, 0.0))
	var boxes: Array[AABB] = []
	var paint: Material = null
	for view: MeshInstance3D in whole.find_children("*", "MeshInstance3D", true, false):
		var xf := stood * _rel_xf(wall, view)
		for box in FrontRubble.boxes(view.mesh):
			var placed_box := xf * box
			# Skip backing slabs welded behind the individual bricks so no whole wall tilts over the ball.
			if placed_box.get_longest_axis_size() <= MAX_BRICK_M:
				boxes.append(placed_box)
		if paint == null:
			paint = view.get_active_material(0)
	if boxes.is_empty():
		return
	var batch := MultiMeshInstance3D.new()
	batch.name = "FrontBricks"
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var brick := BoxMesh.new()
	brick.size = Vector3.ONE
	batch.multimesh.mesh = brick
	batch.multimesh.instance_count = boxes.size()
	batch.material_override = brick_batch_material(paint)
	rubble.add_child(batch)
	var stays := FrontRubble.stubs(boxes)
	for i in boxes.size():
		var box := boxes[i]
		var draw := _draw_brick.bind(batch.multimesh, i, box.size)
		if stays[i]:
			rubble.keep(box, draw)
			continue
		rubble.prepare(box.size, box.get_center(), rng.randf_range(-1.6, 1.6), rng.randi_range(-1, 1),
			i % 3 != 0, draw, false)


static func _draw_brick(pose: Transform3D, left: float, mesh: MultiMesh, index: int, size: Vector3) -> void:
	mesh.set_instance_transform(index, Transform3D(pose.basis * Basis.from_scale(size * left), pose.origin))


static func _prepare_parts(rubble: Node, loose_path: String, count: int, sz: Vector3, sink: float,
		rng: RandomNumberGenerator) -> void:
	var parts := _parts_of(loose_path)
	if parts.is_empty():
		return
	for i in count:
		var part: Dictionary = parts[i % parts.size()]
		var size: Vector3 = part["size"]
		var piece := Node3D.new()
		for view: MeshInstance3D in part["views"]:
			piece.add_child(view.duplicate())
		rubble.add_child(piece)
		var from := Vector3(rng.randf_range(-sz.x * 0.35, sz.x * 0.35),
			maxf(rng.randf_range(0.6, minf(sz.y * 0.55, 3.8)), size.y * 0.5) - sink, rng.randf_range(-0.2, 0.2))
		rubble.prepare(size, from, rng.randf_range(-1.6, 1.6), rng.randi_range(-1, 1), false,
			_draw_part.bind(piece), true)
	for part: Dictionary in parts:
		for view: MeshInstance3D in part["views"]:
			view.free()


static func _draw_part(pose: Transform3D, left: float, piece: Node3D) -> void:
	piece.transform = Transform3D(pose.basis * Basis.from_scale(Vector3.ONE * left), pose.origin)
	piece.visible = left > 0.0


# The separate things in a file of loose parts, which lays them out side by side. Meshes that lie on
# one another, such as a board and its iron straps, are one thing. Each view is placed about its centre.
static func _parts_of_packed(packed: PackedScene) -> Array[Dictionary]:
	if packed == null:
		return []
	var source := packed.instantiate() as Node3D
	if source == null:
		return []
	return _parts_of_node(source)


static func _parts_of(path: String) -> Array[Dictionary]:
	var source := _make_instance(path)
	if source == null:
		return []
	return _parts_of_node(source)


static func _parts_of_node(source: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_dress_rock(source)
	for view: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var xf := _rel_xf(source, view)
		var box := xf * view.mesh.get_aabb()
		var copy := view.duplicate() as MeshInstance3D
		for child in copy.get_children():
			child.free()
		copy.transform = xf
		var group := {"box": box, "views": [copy]}
		for other in out:
			var under: AABB = other["box"]
			var shared := under.intersection(box)
			if shared.get_volume() > 0.5 * minf(under.get_volume(), box.get_volume()):
				group = other
				other["box"] = under.merge(box)
				other["views"].append(copy)
				break
		if group["views"][0] == copy:
			out.append(group)
	source.free()
	for group in out:
		var box: AABB = group["box"]
		group["size"] = box.size
		for view: MeshInstance3D in group["views"]:
			view.position -= box.get_center()
	return out


static func _apply_lod(node: Node, vis_begin: float, vis_end: float) -> void:
	for mi in node.find_children("*", "GeometryInstance3D", true, false):
		var gi := mi as GeometryInstance3D
		if gi == null:
			continue
		gi.visibility_range_begin = vis_begin
		gi.visibility_range_begin_margin = HOUSING_LOD_MARGIN_M if vis_begin > 0.0 else 0.0
		gi.visibility_range_end = vis_end
		gi.visibility_range_end_margin = HOUSING_LOD_MARGIN_M if vis_end > 0.0 else 0.0


static func _build_housing_solid_body(root: Node3D, h: Dictionary, yaw_rad: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	var solid_path := String(h.get("solid_path", ""))
	if solid_path == "" or not ResourceLoader.exists(solid_path):
		return tris
	var inst := _make_instance(solid_path)
	if inst == null:
		return tris
	inst.rotation.y = yaw_rad
	var body := StaticBody3D.new()
	body.name = String(h.get("solid", "HousingSolid"))
	var basis := Basis(Vector3.UP, yaw_rad)
	var found := false
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := Transform3D(basis, Vector3.ZERO) * _rel_xf(inst, mi)
		var shape := mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var faces := shape.get_faces()
		for v in faces:
			tris.append(xf * v)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = xf
		body.add_child(cs)
		found = true
	inst.free()
	if found:
		root.add_child(body)
	else:
		body.free()
	return tris


# Standalone scenery placement (e.g. w2_adit portal behind the Pit's start cliff) using
# the exact same LODs, WorldSurface dressing, and <id>_solid collision as housed secrets.
static func place_housing_prop(parent: Node3D, housing_id: String, at: Vector3, face_yaw_deg: float) -> Node3D:
	if not HOUSINGS.has(housing_id):
		return null
	var holder := Node3D.new()
	holder.name = "HousingProp_" + housing_id
	holder.position = at
	holder.rotation.y = deg_to_rad(face_yaw_deg)
	parent.add_child(holder)
	_build_housing(holder, housing_id, Callable())
	return holder


static func _dress_rock(root: Node) -> void:
	ParkTerrain.dress_secret(root)


static func _build_housing(site: Node3D, housing_id: String, make_wall: Callable) -> Dictionary:
	var h: Dictionary = HOUSINGS[housing_id]
	var outer: Vector3 = h["outer"]
	var opening: Vector2 = h["opening"]
	var rsz: Vector3 = h["room_size"]
	var yaw_rad := deg_to_rad(float(h.get("yaw_deg", 0.0)))
	var root := Node3D.new()
	root.name = "SecretHousing_" + housing_id
	site.add_child(root)
	var solids: Array[AABB] = []
	var solid_tris := PackedVector3Array()

	var model_path := String(h.get("model", ""))
	if model_path != "" and ResourceLoader.exists(model_path):
		var inst := _make_instance(model_path)
		if inst != null:
			inst.name = "HousingModel"
			inst.rotation.y = yaw_rad
			_dress_rock(inst)
			var mid_path := String(h.get("mid", ""))
			var far_path := String(h.get("far", ""))
			var has_mid := mid_path != "" and ResourceLoader.exists(mid_path)
			var has_far := far_path != "" and ResourceLoader.exists(far_path)
			if has_mid or has_far:
				_apply_lod(inst, 0.0, HOUSING_LOD_MID_M if has_mid else HOUSING_LOD_FAR_M)
			root.add_child(inst)
			if has_mid:
				var mid := _make_instance(mid_path)
				if mid != null:
					mid.name = "HousingModelMid"
					mid.rotation.y = yaw_rad
					_dress_rock(mid)
					_apply_lod(mid, HOUSING_LOD_MID_M, HOUSING_LOD_FAR_M if has_far else 0.0)
					root.add_child(mid)
			if has_far:
				var far := _make_instance(far_path)
				if far != null:
					far.name = "HousingModelFar"
					far.rotation.y = yaw_rad
					_dress_rock(far)
					_apply_lod(far, HOUSING_LOD_FAR_M, 0.0)
					root.add_child(far)
		solid_tris = _build_housing_solid_body(root, h, yaw_rad)
		return {"root": root, "solids": solids, "solid_tris": solid_tris}

	# Fallback stand-in (ArrayMesh, zero BoxMesh) only if a housing GLB is missing.
	var style: Dictionary = RECESS_STYLES.get(String(h.get("recess", "world_one")), RECESS_STYLES["world_one"])
	var mat := _recess_material(style, 1.0)
	var dark_mat := _recess_material(style, 0.55)
	var hw := outer.x * 0.5
	var ohw := opening.x * 0.5
	var side_w := maxf(hw - ohw, 0.8)
	var cheek_d := maxf(outer.z - rsz.z, 2.0)
	var parts := [
		["HousingLeft", Vector3(side_w, outer.y, outer.z), Vector3(-(ohw + side_w * 0.5), outer.y * 0.5, -outer.z * 0.5), mat, true],
		["HousingRight", Vector3(side_w, outer.y, outer.z), Vector3(ohw + side_w * 0.5, outer.y * 0.5, -outer.z * 0.5), mat, true],
		["HousingLintel", Vector3(opening.x, maxf(outer.y - opening.y, 0.8), cheek_d), Vector3(0.0, opening.y + maxf(outer.y - opening.y, 0.8) * 0.5, -cheek_d * 0.5), mat, true],
		["HousingRoof", Vector3(opening.x, maxf(outer.y - rsz.y, 0.8), rsz.z), Vector3(0.0, rsz.y + maxf(outer.y - rsz.y, 0.8) * 0.5, -cheek_d - rsz.z * 0.5), dark_mat, true],
		["HousingBack", Vector3(outer.x, outer.y, maxf(outer.z - rsz.z, 1.0)), Vector3(0.0, outer.y * 0.5, -rsz.z - maxf(outer.z - rsz.z, 1.0) * 0.5), dark_mat, true],
		["HousingFloor", Vector3(rsz.x + 1.0, 0.35, rsz.z + 1.0), Vector3(0.0, -0.175, -rsz.z * 0.5), dark_mat, false],
	]
	for p: Array in parts:
		var pname := String(p[0])
		var psz: Vector3 = p[1]
		var pat: Vector3 = p[2]
		_recess_slab(root, pname, psz, pat, p[3])
		if bool(p[4]) and make_wall.is_valid():
			var col: Node3D = make_wall.call(root, psz, pat)
			col.name = pname + "_solid"
			solids.append(AABB(pat - psz * 0.5, psz))
	return {"root": root, "solids": solids, "solid_tris": solid_tris}


static func _tri_intersects_aabb(a: Vector3, b: Vector3, c: Vector3, box: AABB) -> bool:
	var tri_box := AABB(a, Vector3.ZERO).expand(b).expand(c)
	if not tri_box.intersects(box):
		return false
	if box.has_point(a) or box.has_point(b) or box.has_point(c):
		return true
	if box.intersects_segment(a, b) != null or box.intersects_segment(b, c) != null or box.intersects_segment(c, a) != null:
		return true
	# Check box diagonals against the triangle in case the triangle spans straight across the box.
	var p0 := box.position
	var p1 := box.end
	var diags := [
		[p0, p1],
		[Vector3(p1.x, p0.y, p0.z), Vector3(p0.x, p1.y, p1.z)],
		[Vector3(p0.x, p1.y, p0.z), Vector3(p1.x, p0.y, p1.z)],
		[Vector3(p0.x, p0.y, p1.z), Vector3(p1.x, p1.y, p0.z)],
	]
	for d: Array in diags:
		if Geometry3D.segment_intersects_triangle(d[0], d[1], a, b, c) != null:
			return true
	return false


static func _box_hits_housing_solid(housing_state: Dictionary, box: AABB) -> bool:
	for sb: AABB in housing_state.get("housing_solids", []):
		if box.intersects(sb):
			return true
	var tris: PackedVector3Array = housing_state.get("housing_solid_tris", PackedVector3Array())
	var i := 0
	while i + 2 < tris.size():
		if _tri_intersects_aabb(tris[i], tris[i + 1], tris[i + 2], box):
			return true
		i += 3
	return false


# Check that the 25 m corridor directly in front of the opening has no housing solid blocking it.
static func opening_clear(housing_state: Dictionary, clear_m := HOUSING_OPEN_CLEAR_M) -> bool:
	var h_id := String(housing_state.get("housing", ""))
	if not HOUSINGS.has(h_id):
		return true
	var opening: Vector2 = HOUSINGS[h_id]["opening"]
	var corridor := AABB(Vector3(-opening.x * 0.45, 0.5, 0.6), Vector3(opening.x * 0.9, maxf(opening.y - 1.0, 1.0), clear_m))
	return not _box_hits_housing_solid(housing_state, corridor)


# Check that a ball of diameter ball_d can roll straight through the opening to reward_at and back out.
static func reward_passable(housing_state: Dictionary, ball_d := 2.2) -> bool:
	var h_id := String(housing_state.get("housing", ""))
	if not HOUSINGS.has(h_id):
		return true
	var h: Dictionary = HOUSINGS[h_id]
	var opening: Vector2 = h["opening"]
	var rsz: Vector3 = h["room_size"]
	var rew: Vector3 = h["reward_at"]
	if opening.x < ball_d + 2.0 or opening.y < ball_d + 1.5:
		return false
	if rsz.x < 8.0 or rsz.z < 7.0:
		return false
	var path_box := AABB(Vector3(-ball_d * 0.5, 0.25, rew.z - ball_d * 0.5), Vector3(ball_d, ball_d, absf(rew.z) + ball_d))
	return not _box_hits_housing_solid(housing_state, path_box)


# Check that a line point (in world XZ) does not enter a housing's outer solid footprint.
static func solid_clear_of_point(site_pos: Vector3, site_basis: Basis, housing_id: String, world_pt: Vector2, pad := 0.0) -> bool:
	if not HOUSINGS.has(housing_id):
		return true
	var h: Dictionary = HOUSINGS[housing_id]
	var smin: Vector3 = h.get("solid_min", Vector3(-10.0, -2.5, -14.0))
	var smax: Vector3 = h.get("solid_max", Vector3(10.0, 11.0, 0.0))
	var local: Vector3 = site_basis.inverse() * (Vector3(world_pt.x, site_pos.y, world_pt.y) - site_pos)
	var inside_x := local.x > smin.x - pad and local.x < smax.x + pad
	var inside_z := local.z > smin.z - pad and local.z < smax.z + pad
	return not (inside_x and inside_z)


static func _build_recess(site: Node3D, sz: Vector3, sink: float, back_pos: Vector3, style_id: String) -> void:
	var style: Dictionary = RECESS_STYLES.get(style_id, RECESS_STYLES["world_one"])
	var recess := Node3D.new()
	recess.name = "FrontRecess"
	site.add_child(recess)
	var depth := absf(back_pos.z)
	var room_w := clampf(sz.x - 0.5, 4.0, 12.1)
	var room_h := clampf(sz.y - 0.3, 4.2, 6.8)
	var mat := _recess_material(style)
	var dark_mat := _recess_material(style, 0.55)

	# Floor, ceiling, left/right side walls, and darkened rear wall forming a real room.
	_recess_slab(recess, "RecessFloor", Vector3(room_w, 0.35, depth + 0.6),
		Vector3(0.0, -sink - 0.17, -depth * 0.5), mat)
	_recess_slab(recess, "RecessCeiling", Vector3(room_w + RECESS_WALL_THICK * 2.0, 0.45, depth + 0.6),
		Vector3(0.0, room_h - sink + 0.2, -depth * 0.5), dark_mat)
	for side in [-1.0, 1.0]:
		_recess_slab(recess, "RecessSide", Vector3(RECESS_WALL_THICK, room_h + 0.4, depth + 0.2),
			Vector3(side * (room_w * 0.5 + RECESS_WALL_THICK * 0.5), room_h * 0.5 - sink, -depth * 0.5 - 0.3), mat)
	_recess_slab(recess, "RecessBack", Vector3(room_w + RECESS_WALL_THICK * 2.0, room_h + 0.5, RECESS_WALL_THICK),
		Vector3(0.0, room_h * 0.5 - sink, back_pos.z - RECESS_WALL_THICK * 0.5 - 0.08), dark_mat)

	var panel_path := String(style.get("back_panel", ""))
	if panel_path != "" and ResourceLoader.exists(panel_path):
		var back_panel := _place_natural(panel_path, 1)
		back_panel.name = "RecessBackPanel"
		back_panel.position = Vector3(0.0, -sink, back_pos.z - 0.42)
		recess.add_child(back_panel)

	var post_path := String(style.get("post", ""))
	if post_path != "" and ResourceLoader.exists(post_path):
		for side in [-1.0, 1.0]:
			var post := _make_instance(post_path)
			if post != null:
				post.name = "RecessTimberPost"
				_dress_rock(post)
				post.position = Vector3(side * (room_w * 0.45), -sink, -0.35)
				recess.add_child(post)


static func _recess_material(style: Dictionary, darken := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var tint: Color = style.get("tint", Color(0.24, 0.24, 0.26))
	mat.albedo_color = Color(tint.r * darken, tint.g * darken, tint.b * darken)
	mat.roughness = 0.94
	var albedo_path := String(style.get("albedo", ""))
	if albedo_path != "" and ResourceLoader.exists(albedo_path):
		mat.albedo_texture = load(albedo_path) as Texture2D
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.22, 0.22, 0.22)
	var normal_path := String(style.get("normal", ""))
	if normal_path != "" and ResourceLoader.exists(normal_path):
		mat.normal_enabled = true
		mat.normal_texture = load(normal_path) as Texture2D
	var rough_path := String(style.get("roughness", ""))
	if rough_path != "" and ResourceLoader.exists(rough_path):
		mat.roughness_texture = load(rough_path) as Texture2D
	return mat


static func _box_array_mesh(sz: Vector3) -> ArrayMesh:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [
		[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3.BACK],
		[Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3.FORWARD],
		[Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3.RIGHT],
		[Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz), Vector3.LEFT],
		[Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3.UP],
		[Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz), Vector3.DOWN],
	]
	for f: Array in faces:
		var n: Vector3 = f[4]
		st.set_normal(n)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(f[0])
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(f[1])
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(f[2])
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(f[0])
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(f[2])
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(f[3])
	return st.commit()


static func _recess_slab(parent: Node3D, label: String, sz: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = _box_array_mesh(sz)
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _attach_clue(wall: Node3D, sz: Vector3, kind: String) -> void:
	match kind:
		"warm_light":
			var glow := MeshInstance3D.new()
			glow.name = "FrontWarmGlow"
			var g_h := minf(sz.y * 0.82, 5.2)
			glow.mesh = _box_array_mesh(Vector3(sz.x * 0.84, g_h, 0.14))
			var gmat := StandardMaterial3D.new()
			gmat.albedo_color = Color(1.0, 0.72, 0.28)
			gmat.emission_enabled = true
			gmat.emission = Color(1.0, 0.68, 0.22)
			gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			FlashGuard.set_emission(gmat, 1.0, 2.8)
			glow.material_override = gmat
			glow.position = Vector3(0.0, -sz.y * 0.5 + g_h * 0.5 + 0.6, -(sz.z * 0.5 + 0.18))
			glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wall.add_child(glow)
		"gap_light":
			var lmat := StandardMaterial3D.new()
			lmat.albedo_color = Color(1.0, 0.66, 0.20)
			lmat.emission_enabled = true
			lmat.emission = Color(1.0, 0.62, 0.18)
			lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			FlashGuard.set_emission(lmat, 1.0, 2.6)
			var sill := MeshInstance3D.new()
			sill.name = "FrontGapLightSill"
			sill.mesh = _box_array_mesh(Vector3(sz.x * 0.72, 0.22, 0.12))
			sill.material_override = lmat
			sill.position = Vector3(0.0, -sz.y * 0.5 + 0.18, sz.z * 0.5 + 0.05)
			sill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wall.add_child(sill)
			var jamb := MeshInstance3D.new()
			jamb.name = "FrontGapLightJamb"
			var j_h := minf(sz.y * 0.78, 5.4)
			jamb.mesh = _box_array_mesh(Vector3(0.18, j_h, 0.12))
			jamb.material_override = lmat
			jamb.position = Vector3(sz.x * 0.36, -sz.y * 0.5 + j_h * 0.5 + 0.25, sz.z * 0.5 + 0.05)
			jamb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wall.add_child(jamb)
		"water_seep":
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = Color(0.09, 0.16, 0.21, 0.62)
			wmat.roughness = 0.14
			wmat.metallic = 0.18
			wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var damp := StandardMaterial3D.new()
			damp.albedo_color = Color(0.06, 0.09, 0.11, 0.34)
			damp.roughness = 0.32
			damp.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var streaks := [
				[-sz.x * 0.26, minf(sz.y * 0.56, 3.8), 0.18],
				[-sz.x * 0.04, minf(sz.y * 0.72, 4.9), 0.24],
				[sz.x * 0.20, minf(sz.y * 0.44, 3.1), 0.15],
			]
			for st_row: Array in streaks:
				var x_off := float(st_row[0])
				var sh := float(st_row[1])
				var sw := float(st_row[2])
				var stain := MeshInstance3D.new()
				stain.name = "FrontWaterStain"
				stain.mesh = _box_array_mesh(Vector3(sw * 2.6, sh * 1.08, 0.05))
				stain.material_override = damp
				stain.position = Vector3(x_off, -sz.y * 0.5 + sh * 0.54, sz.z * 0.5 + 0.06)
				stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wall.add_child(stain)
				var stream := MeshInstance3D.new()
				stream.name = "FrontWaterSeep"
				stream.mesh = _box_array_mesh(Vector3(sw, sh, 0.06))
				stream.material_override = wmat
				stream.position = Vector3(x_off, -sz.y * 0.5 + sh * 0.5, sz.z * 0.5 + 0.08)
				stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wall.add_child(stream)
			var pool := MeshInstance3D.new()
			pool.name = "FrontSeepPool"
			pool.mesh = _box_array_mesh(Vector3(sz.x * 0.72, 0.05, 1.8))
			pool.material_override = wmat
			pool.position = Vector3(0.0, -sz.y * 0.5 + 0.03, sz.z * 0.5 + 0.9)
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wall.add_child(pool)


# Compute the union AABB of all MeshInstance3D descendants in root-local space.
static func local_aabb(root_node: Node3D) -> AABB:
	var out := AABB()
	var found := false
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := _rel_xf(root_node, mi)
		var box := xf * mi.mesh.get_aabb()
		out = box if not found else out.merge(box)
		found = true
	return out


# Place a model at natural scale (1, 1, 1), seated with bottom at y=0 and centered in X/Z.
static func _place_natural(path: String, repeat_x: int, yaw_deg := 0.0) -> Node3D:
	return _place_packed(load(path) as PackedScene, repeat_x, yaw_deg)


static func _place_packed(packed: PackedScene, repeat_x: int, yaw_deg := 0.0) -> Node3D:
	var holder := Node3D.new()
	if packed == null:
		return holder
	var count := maxi(1, repeat_x)
	var sample := packed.instantiate() as Node3D
	if sample == null:
		return holder
	var aabb := local_aabb(sample)
	var cell_w := maxf(aabb.size.x, 0.01)
	var total_w := cell_w * float(count)
	var center_x := aabb.position.x + aabb.size.x * 0.5
	var center_z := aabb.position.z + aabb.size.z * 0.5
	var min_y := aabb.position.y
	var yaw_rad := deg_to_rad(yaw_deg)
	for i in count:
		var inst := sample if i == 0 else packed.instantiate() as Node3D
		if inst == null:
			continue
		inst.position = Vector3(-total_w * 0.5 + (float(i) + 0.5) * cell_w - center_x, -min_y, -center_z)
		var wrap := Node3D.new()
		wrap.rotation.y = yaw_rad
		wrap.add_child(inst)
		holder.add_child(wrap)
	return holder


static func _make_instance(path: String) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as Node3D


static func _rel_xf(root_node: Node, target: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root_node:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


class DoorSwing extends Node:
	var target_rad := 1.36
	var _t := 0.0

	func _process(delta: float) -> void:
		var hinge := get_parent() as Node3D
		if hinge == null:
			return
		_t += delta / SWING_S
		if _t >= 1.0:
			hinge.rotation.y = target_rad
			set_process(false)
			return
		var ease_t := 1.0 - pow(1.0 - _t, 3.0)
		hinge.rotation.y = target_rad * ease_t


class FrontPrepTicket extends Node:
	var site: Node3D
	var state: Dictionary
	var step_fn: Callable

	func _ready() -> void:
		set_process(false)
		var host := site.get_parent() if site != null else null
		if host == null:
			return
		var raw = host.get_meta("secret_front_prep") if host.has_meta("secret_front_prep") else null
		var queue: FrontPrepQueue = raw as FrontPrepQueue if raw != null and is_instance_valid(raw) else null
		if queue == null or not is_instance_valid(queue):
			queue = FrontPrepQueue.new()
			queue.name = "SecretFrontPrep"
			queue.step_fn = step_fn
			host.set_meta("secret_front_prep", queue)
			host.add_child.call_deferred(queue)
		queue.enqueue(site, state)

	func _exit_tree() -> void:
		var job: Dictionary = state.get("prep_job", {})
		var claims: Dictionary = job.get("claims", {})
		if not claims.is_empty():
			BackgroundLoads.drop_claims(claims)

	# Frees the part copies the job holds outside the tree. Not in _exit_tree: the queue can still
	# slice the job after that, and would copy them again.
	func _notification(what: int) -> void:
		if what != NOTIFICATION_PREDELETE:
			return
		var job: Dictionary = state.get("prep_job", {})
		BackgroundLoads.drop_claims(job.get("claims", {}))
		for part: Dictionary in job.get("parts", []):
			for view in part["views"]:
				if is_instance_valid(view) and view.get_parent() == null:
					view.free()
		# A later slice must not find freed copies: it makes them again and carries on.
		if String(job.get("parts_phase", "")) == "nodes":
			job["parts"] = []
			job["parts_phase"] = "wait"


class FrontPrepQueue extends Node:
	var step_fn: Callable
	var _entries: Array[Dictionary] = []
	var _wait := 1

	func enqueue(site: Node3D, state: Dictionary) -> void:
		if _entries.is_empty():
			_wait = 1
		_entries.append({"site": site, "state": state})
		set_process(true)

	func _process(_delta: float) -> void:
		for i in range(_entries.size() - 1, -1, -1):
			var e: Dictionary = _entries[i]
			var s = e["site"]
			var st: Dictionary = e["state"]
			if s == null or not is_instance_valid(s) or bool(st.get("prep_done", false)) or bool(st.get("opened", false)):
				_entries.remove_at(i)
		if _entries.is_empty():
			set_process(false)
			return
		if _wait > 0:
			_wait -= 1
			return
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		if cam != null:
			var eye := cam.global_position
			_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var sa = a["site"]
				var sb = b["site"]
				if not is_instance_valid(sa) or not is_instance_valid(sb):
					return false
				if not sa.is_inside_tree() or not sb.is_inside_tree():
					return false
				return sa.global_position.distance_squared_to(eye) < sb.global_position.distance_squared_to(eye))
		var deadline := Time.get_ticks_usec() + PREP_BUDGET_USEC
		for e: Dictionary in _entries:
			if Time.get_ticks_usec() >= deadline:
				break
			var s = e["site"]
			var st: Dictionary = e["state"]
			if s == null or not is_instance_valid(s) or bool(st.get("prep_done", false)):
				continue
			step_fn.call(s, st, deadline)
		for i in range(_entries.size() - 1, -1, -1):
			var st: Dictionary = _entries[i]["state"]
			if bool(st.get("prep_done", false)):
				_entries.remove_at(i)
		if _entries.is_empty():
			set_process(false)
