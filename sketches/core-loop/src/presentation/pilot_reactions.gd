extends RefCounted

const Motion := preload("res://src/presentation/pilot_motion.gd")

const ROWS := {
	"boss_defeated": {"clip": "big_cheer", "priority": 80, "cooldown": 4.0, "blend": 0.08},
	"stage_cleared": {"clip": "big_cheer", "priority": 80, "cooldown": 4.0, "blend": 0.08},
	"player_hit": {"clip": "wince", "priority": 60, "cooldown": 0.8},
	"harpoon_bit": {"clip": "brace", "priority": 35, "cooldown": 1.5},
	"harpoon_smashed": {"clip": "heave", "priority": 50, "cooldown": 1.0},
	"player_died": {"clip": "slump", "priority": 100, "cooldown": 2.0},
	"near_miss": {"clip": "phew", "priority": 20, "cooldown": 4.0, "blend": 0.08},
	"part_gained": {"clip": "big_cheer", "priority": 30, "cooldown": 12.0, "blend": 0.08},
	"hold_broken": {"clip": "phew", "priority": 20, "cooldown": 4.0, "blend": 0.08},
	"missed_drop": {"clip": "wince", "priority": 40, "cooldown": 3.0},
	"evolution_fired": {"clip": "big_cheer", "priority": 80, "cooldown": 4.0, "blend": 0.08},
	"drop_landed": {"clip": "drop_land", "priority": 30, "cooldown": 1.5, "queue": 1.0},
	"slammed": {"clip": "smash", "priority": 36, "cooldown": 1.0},
	"ultimate_ready": {"clip": "ult_ready", "priority": 28, "cooldown": 10.0, "blend": 0.08, "queue": 1.0},
	"ultimate_started": {"clip": "ult_windup", "priority": 70, "cooldown": 0.0},
	"ultimate_peak": {"clip": "ult_strike", "priority": 68, "cooldown": 0.0, "blend": 0.05},
	"ultimate_landed": {"clip": "ult_recover", "priority": 69, "cooldown": 0.0},
	"ultimate_cancelled": {"clip": "ult_recover", "priority": 72, "cooldown": 0.0},
	"slot_cast": {"clip": "cast_special", "priority": 30, "cooldown": 1.0, "arg": [0, "special"]},
	"line_skill_fired": {"clip": "cast_line", "priority": 32, "cooldown": 1.0},
	"heft_class_changed": {"clip": "class_up", "priority": 50, "cooldown": 4.0, "blend": 0.08},
}

const BASES := {
	"idle": {"clip": "idle_loop", "priority": -1},
	"flight": {"clip": "ult_ride_loop", "priority": 64},
}
const BASE_BLEND := 0.1


static func seat_idle(animator: AnimationPlayer, pilot: Node) -> String:
	if animator == null or pilot == null:
		return ""
	var idle: String = BASES.idle.clip
	if animator.has_animation(idle):
		if animator.current_animation != idle or not animator.is_playing():
			animator.play(idle, BASE_BLEND if animator.is_playing() else 0.0)
			animator.advance(0.0)
		return idle
	animator.stop()
	for skeleton in pilot.find_children("*", "Skeleton3D", true, false):
		skeleton.reset_bone_poses()
	return ""
const RIDE_PHASES := ["windup", "flight"]
const ENDS_ON_RIDE := ["ult_windup", "ult_strike", "ult_ride_loop"]
const RECOVER := {"clip": "ult_recover", "priority": 69}
const UNLOCK := "unlock"


static func clip_for(row: Dictionary, pilot_class: String) -> String:
	return row.get("class_clips", {}).get(pilot_class, row.clip)


static func signal_of(row_id: String) -> String:
	return String(ROWS.get(row_id, {}).get("signal", row_id))


static func rows_for(event: String) -> Array:
	var ids: Array = []
	for row_id in ROWS:
		if signal_of(row_id) == event:
			ids.append(row_id)
	return ids


const REACTION_IMPULSES := {
	"shot_fired": {"recoil": 2.9, "bounce": -0.38, "lean": -0.48, "secondary": -2.0},
	"enemy_killed": {"recoil": -0.52, "bounce": 1.15, "lean": -0.30, "secondary": 1.35},
	"strike_deflected": {"recoil": 1.65, "bounce": -0.65, "lean": 0.78, "secondary": -1.1},
	"player_hit": {"recoil": 3.8, "bounce": -1.65, "lean": -1.4, "secondary": -2.75},
	"wince": {"recoil": 3.4, "bounce": -1.4, "lean": -1.15, "secondary": -2.3},
	"harpoon_bit": {"recoil": 2.1, "bounce": -0.72, "lean": 1.65, "secondary": 1.9},
	"brace": {"recoil": 1.85, "bounce": -0.70, "lean": 1.50, "secondary": 1.75},
	"harpoon_smashed": {"recoil": 3.2, "bounce": -1.9, "lean": 2.1, "secondary": 2.55},
	"heave": {"recoil": 2.9, "bounce": -1.45, "lean": 1.85, "secondary": 2.2},
	"drop_landed": {"recoil": 0.95, "bounce": -3.1, "lean": 1.75, "secondary": 2.45},
	"drop_land": {"recoil": 0.95, "bounce": -2.85, "lean": 1.65, "secondary": 2.35},
	"slammed": {"recoil": 2.35, "bounce": -3.3, "lean": 2.15, "secondary": 2.9},
	"smash": {"recoil": 2.1, "bounce": -2.95, "lean": 1.9, "secondary": 2.55},
	"slot_cast": {"recoil": 2.75, "bounce": 0.48, "lean": -0.95, "secondary": -1.9},
	"line_skill_fired": {"recoil": 2.3, "bounce": 0.28, "lean": 1.1, "secondary": -1.45},
	"boss_defeated": {"recoil": -0.95, "bounce": 2.55, "lean": -0.72, "secondary": 2.75},
	"big_cheer": {"recoil": -0.95, "bounce": 2.35, "lean": -0.72, "secondary": 2.55},
	"player_died": {"recoil": 1.15, "bounce": -2.1, "lean": 2.45, "secondary": 1.45},
}


static func impulse_for(event_or_clip: String) -> Dictionary:
	return REACTION_IMPULSES.get(event_or_clip, {})


static func arg_matches(row: Dictionary, args: Array) -> bool:
	if not row.has("arg"):
		return true
	var index := int(row.arg[0])
	return args.size() > index and args[index] == row.arg[1]


# --- A9 Standardized Facial Morph Pack Runtime Driver --------------------------------------

const MORPH_BLINK := &"blink"
const MORPH_WINCE := &"wince_squint"
const MORPH_CHEER := &"cheer_grin"
const MORPH_BRACE := &"brace_grimace"
const MORPH_SHOUT := &"shout_open"
const MORPH_QUIRK := &"species_quirk"
const MORPH_APERTURE := &"aperture_iris"

const STANDARD_MORPHS := [
	MORPH_BLINK,
	MORPH_WINCE,
	MORPH_CHEER,
	MORPH_BRACE,
	MORPH_SHOUT,
	MORPH_QUIRK,
	MORPH_APERTURE,
]
const STANDARD_MORPH_NAMES: PackedStringArray = [
	"blink",
	"wince_squint",
	"cheer_grin",
	"brace_grimace",
	"shout_open",
	"species_quirk",
	"aperture_iris",
]
const _STANDARD_MORPH_COUNT := 7
const _MORPH_IDX_BLINK := 0
const _MORPH_IDX_QUIRK := 5
const _MORPH_IDX_APERTURE := 6

const MORPH_SUBSTEP := 1.0 / 360.0
const BLINK_INTERVAL_S := 3.40
const BLINK_CLOSE_S := 0.06
const BLINK_HOLD_S := 0.04
const BLINK_OPEN_S := 0.09
const BLINK_TOTAL_S := BLINK_CLOSE_S + BLINK_HOLD_S + BLINK_OPEN_S

# Maps both bus events and clip names to standardized A9 blend shapes.
# `aperture_iris` is included alongside standard keys so Cannon shares the same expression API.
const COCKPIT_REACTIONS := ["peek", "launch", "touchdown", "salvage", "vault_grin", "rush"]
const EXPRESSION_PROFILES := {
	"rush": {"shapes": {"brace_grimace": 0.62, "species_quirk": 0.70}, "hold_s": 0.58, "priority": 7},
	"peek": {"shapes": {"species_quirk": 0.55}, "hold_s": 0.98, "priority": 2},
	"launch": {"shapes": {"shout_open": 0.45, "species_quirk": 0.7, "aperture_iris": 0.55}, "hold_s": 0.26, "priority": 12},
	"touchdown": {"shapes": {"blink": 0.95, "brace_grimace": 0.8, "aperture_iris": 0.9}, "hold_s": 0.12, "priority": 12},
	"salvage": {"shapes": {"cheer_grin": 0.95, "shout_open": 0.4, "species_quirk": 0.7}, "hold_s": 0.6, "priority": 10},
	"vault_grin": {"shapes": {"cheer_grin": 1.0, "blink": 0.91, "shout_open": 0.7, "species_quirk": 0.36}, "hold_s": 0.82, "priority": 12},
	"big_cheer": {"shapes": {"cheer_grin": 1.0, "species_quirk": 0.45, "aperture_iris": 0.15}, "hold_s": 0.75, "priority": 80},
	"boss_defeated": {"shapes": {"cheer_grin": 1.0, "species_quirk": 0.55, "aperture_iris": 0.10}, "hold_s": 0.85, "priority": 80},
	"stage_cleared": {"shapes": {"cheer_grin": 1.0, "species_quirk": 0.50, "aperture_iris": 0.10}, "hold_s": 0.85, "priority": 80},
	"evolution_fired": {"shapes": {"cheer_grin": 1.0, "species_quirk": 0.60, "aperture_iris": 0.15}, "hold_s": 0.75, "priority": 80},
	"part_gained": {"shapes": {"cheer_grin": 0.85, "species_quirk": 0.55, "aperture_iris": 0.20}, "hold_s": 0.55, "priority": 30},
	"enemy_killed": {"shapes": {"cheer_grin": 0.55, "species_quirk": 0.30, "aperture_iris": 0.20}, "hold_s": 0.28, "priority": 22},
	"unlock": {"shapes": {"cheer_grin": 0.90, "species_quirk": 0.80, "aperture_iris": 0.10}, "hold_s": 0.90, "priority": 45},
	"class_up": {"shapes": {"cheer_grin": 0.85, "species_quirk": 0.75, "aperture_iris": 0.15}, "hold_s": 0.65, "priority": 50},
	"heft_class_changed": {"shapes": {"cheer_grin": 0.85, "species_quirk": 0.75, "aperture_iris": 0.15}, "hold_s": 0.65, "priority": 50},
	"ult_ready": {"shapes": {"cheer_grin": 0.70, "species_quirk": 0.65, "aperture_iris": 0.25}, "hold_s": 0.50, "priority": 28},
	"ultimate_ready": {"shapes": {"cheer_grin": 0.70, "species_quirk": 0.65, "aperture_iris": 0.25}, "hold_s": 0.50, "priority": 28},
	"wince": {"shapes": {"wince_squint": 1.0, "aperture_iris": 0.80}, "hold_s": 0.42, "priority": 60},
	"player_hit": {"shapes": {"wince_squint": 1.0, "aperture_iris": 0.85}, "hold_s": 0.45, "priority": 60},
	"missed_drop": {"shapes": {"wince_squint": 0.90, "aperture_iris": 0.65}, "hold_s": 0.38, "priority": 40},
	"brace": {"shapes": {"brace_grimace": 0.95, "species_quirk": 0.20, "aperture_iris": 0.55}, "hold_s": 0.48, "priority": 35},
	"harpoon_bit": {"shapes": {"brace_grimace": 0.95, "species_quirk": 0.20, "aperture_iris": 0.55}, "hold_s": 0.48, "priority": 35},
	"drop_land": {"shapes": {"brace_grimace": 0.75, "species_quirk": 0.25, "aperture_iris": 0.45}, "hold_s": 0.42, "priority": 30},
	"drop_landed": {"shapes": {"brace_grimace": 0.75, "species_quirk": 0.25, "aperture_iris": 0.45}, "hold_s": 0.42, "priority": 30},
	"smash": {"shapes": {"brace_grimace": 0.90, "shout_open": 0.25, "aperture_iris": 0.60}, "hold_s": 0.45, "priority": 36},
	"slammed": {"shapes": {"brace_grimace": 0.90, "shout_open": 0.25, "aperture_iris": 0.60}, "hold_s": 0.45, "priority": 36},
	"strike_deflected": {"shapes": {"brace_grimace": 0.75, "wince_squint": 0.25, "aperture_iris": 0.65}, "hold_s": 0.30, "priority": 34},
	"heave": {"shapes": {"shout_open": 0.95, "brace_grimace": 0.25, "species_quirk": 0.35, "aperture_iris": 0.40}, "hold_s": 0.45, "priority": 50},
	"harpoon_smashed": {"shapes": {"shout_open": 0.95, "brace_grimace": 0.25, "species_quirk": 0.35, "aperture_iris": 0.40}, "hold_s": 0.45, "priority": 50},
	"cast_special": {"shapes": {"shout_open": 0.70, "species_quirk": 0.45, "aperture_iris": 0.35}, "hold_s": 0.38, "priority": 30},
	"slot_cast": {"shapes": {"shout_open": 0.70, "species_quirk": 0.45, "aperture_iris": 0.35}, "hold_s": 0.38, "priority": 30},
	"cast_line": {"shapes": {"brace_grimace": 0.65, "shout_open": 0.35, "species_quirk": 0.40, "aperture_iris": 0.50}, "hold_s": 0.36, "priority": 32},
	"line_skill_fired": {"shapes": {"brace_grimace": 0.65, "shout_open": 0.35, "species_quirk": 0.40, "aperture_iris": 0.50}, "hold_s": 0.36, "priority": 32},
	"shot_fired": {"shapes": {"brace_grimace": 0.35, "aperture_iris": 0.30}, "hold_s": 0.16, "priority": 16},
	"ult_windup": {"shapes": {"brace_grimace": 0.80, "shout_open": 0.45, "species_quirk": 0.40, "aperture_iris": 0.70}, "hold_s": 0.45, "priority": 70},
	"ultimate_started": {"shapes": {"brace_grimace": 0.80, "shout_open": 0.45, "species_quirk": 0.40, "aperture_iris": 0.70}, "hold_s": 0.45, "priority": 70},
	"ult_strike": {"shapes": {"shout_open": 1.0, "species_quirk": 0.70, "aperture_iris": 0.20}, "hold_s": 0.55, "priority": 68},
	"ultimate_peak": {"shapes": {"shout_open": 1.0, "species_quirk": 0.70, "aperture_iris": 0.20}, "hold_s": 0.55, "priority": 68},
	"ult_ride_loop": {"shapes": {"shout_open": 0.50, "cheer_grin": 0.45, "species_quirk": 0.55, "aperture_iris": 0.25}, "hold_s": 0.50, "priority": 64},
	"ult_recover": {"shapes": {"brace_grimace": 0.45, "blink": 0.30, "aperture_iris": 0.40}, "hold_s": 0.40, "priority": 69},
	"ultimate_landed": {"shapes": {"brace_grimace": 0.45, "blink": 0.30, "aperture_iris": 0.40}, "hold_s": 0.40, "priority": 69},
	"ultimate_cancelled": {"shapes": {"wince_squint": 0.55, "blink": 0.35, "aperture_iris": 0.55}, "hold_s": 0.42, "priority": 72},
	"phew": {"shapes": {"cheer_grin": 0.35, "species_quirk": 0.25}, "hold_s": 0.56, "priority": 20},
	"near_miss": {"shapes": {"blink": 0.55, "cheer_grin": 0.35, "species_quirk": 0.25}, "hold_s": 0.45, "priority": 20},
	"hold_broken": {"shapes": {"blink": 0.50, "cheer_grin": 0.30}, "hold_s": 0.40, "priority": 20},
	"slump": {"shapes": {"blink": 0.85, "wince_squint": 0.35, "aperture_iris": 0.90}, "hold_s": 1.00, "priority": 100},
	"player_died": {"shapes": {"blink": 0.85, "wince_squint": 0.35, "aperture_iris": 0.90}, "hold_s": 1.00, "priority": 100},
}

const DRIVER_META := &"pilot_reactions_driver"

var _pilot_ref: WeakRef = null
var _pilot_class := ""
var _weights := {}
var _active_event := ""
var _active_priority := -1
var _active_left_s := 0.0
var _active_targets := {}
var _blink_timer := 0.0
var _quirk_phase := 0.0
var _substep_accum := 0.0
var _reduced_motion := false
var _cached_morph_targets: Array = []
var _has_iris_cached := false
var _morph_cache_built := false
var _cached_child_count := -1
var _morph_cache_rebuilds := 0
var _last_applied_weights := {}


static func expression_for(event_or_clip: String) -> Dictionary:
	return EXPRESSION_PROFILES.get(event_or_clip, {})


static func collect_morph_meshes(pilot: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if pilot == null or not is_instance_valid(pilot):
		return out
	if pilot is MeshInstance3D:
		var self_mi := pilot as MeshInstance3D
		if self_mi.mesh is ArrayMesh and (self_mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
			out.append(self_mi)
	for child in pilot.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
			out.append(mi)
	return out


static func has_morph_key(pilot: Node, key: StringName) -> bool:
	for mi in collect_morph_meshes(pilot):
		if mi.find_blend_shape_by_name(key) >= 0:
			return true
	return false


static func apply_morph_weights(pilot: Node, weights: Dictionary) -> int:
	var meshes := collect_morph_meshes(pilot)
	if meshes.is_empty() or weights.is_empty():
		return 0
	var applied := 0
	for mi in meshes:
		for key in weights:
			var idx := mi.find_blend_shape_by_name(StringName(key))
			if idx >= 0:
				mi.set_blend_shape_value(idx, clampf(float(weights[key]), 0.0, 1.0))
				applied += 1
	return applied


static func clear_morphs(pilot: Node) -> void:
	for mi in collect_morph_meshes(pilot):
		for i in mi.mesh.get_blend_shape_count():
			mi.set_blend_shape_value(i, 0.0)


static func driver_of(pilot: Node):
	if pilot == null or not is_instance_valid(pilot) or not pilot.has_meta(DRIVER_META):
		return null
	return pilot.get_meta(DRIVER_META)


static func driver_for(pilot: Node, class_id := ""):
	if pilot == null or not is_instance_valid(pilot):
		return null
	var drv = driver_of(pilot)
	if drv == null:
		drv = new()
		pilot.set_meta(DRIVER_META, drv)
	drv.bind(pilot, class_id)
	return drv


static func drive_reaction(pilot: Node, event_or_clip: String, class_id := "", priority := -1) -> bool:
	var drv = driver_for(pilot, class_id)
	# Part pickups and stage wins share a clip but yield to different events.
	return drv.trigger(event_or_clip, -1.0, priority) if drv != null else false


static func step_driver(pilot: Node, delta: float) -> Dictionary:
	var drv = driver_of(pilot)
	if drv == null:
		return {}
	return drv.step(delta)


static func reset_driver(pilot: Node) -> void:
	if pilot == null or not is_instance_valid(pilot):
		return
	var drv = driver_of(pilot)
	if drv != null:
		drv.reset()
		pilot.remove_meta(DRIVER_META)
	else:
		clear_morphs(pilot)


func bind(pilot: Node, class_id := "") -> void:
	if class_id != "":
		_pilot_class = class_id
	var valid_pilot: Node = pilot if pilot != null and is_instance_valid(pilot) else null
	var current: Node = _pilot_node()
	if current != valid_pilot or (valid_pilot == null and (_pilot_ref != null or _morph_cache_built)):
		_pilot_ref = weakref(valid_pilot) if valid_pilot != null else null
		_morph_cache_built = false
		_cached_child_count = -1
		_rebuild_morph_cache(valid_pilot)
		reset()


func _rebuild_morph_cache(pilot: Node) -> void:
	_cached_morph_targets.clear()
	_has_iris_cached = false
	_last_applied_weights.clear()
	if pilot == null or not is_instance_valid(pilot):
		_morph_cache_built = false
		_cached_child_count = -1
		return
	_morph_cache_built = true
	_cached_child_count = pilot.get_child_count()
	_morph_cache_rebuilds += 1
	for mi in collect_morph_meshes(pilot):
		var indices := {}
		for i in STANDARD_MORPHS.size():
			var k: StringName = STANDARD_MORPHS[i]
			var idx := mi.find_blend_shape_by_name(k)
			if idx >= 0:
				indices[STANDARD_MORPH_NAMES[i]] = idx
				if k == MORPH_APERTURE:
					_has_iris_cached = true
		if not indices.is_empty():
			_cached_morph_targets.append({"mi": mi, "indices": indices})


func set_reduced_motion(enabled: bool) -> void:
	if enabled and not _reduced_motion and _active_event in COCKPIT_REACTIONS:
		_active_left_s = 0.0
		_active_targets.clear()
	_reduced_motion = enabled


func trigger(event_or_clip: String, duration_s: float = -1.0, priority_override: int = -1) -> bool:
	var prof := expression_for(event_or_clip)
	if prof.is_empty() or (_reduced_motion and event_or_clip in COCKPIT_REACTIONS):
		return false
	var prio := priority_override if priority_override >= 0 else int(prof.get("priority", 10))
	if _active_left_s > 0.0 and prio < _active_priority:
		return false
	_active_event = event_or_clip
	_active_priority = prio
	_active_left_s = duration_s if duration_s > 0.0 else float(prof.get("hold_s", 0.4))
	var seat: Dictionary = Motion.SEATS.get(_pilot_class, {})
	var faces: Dictionary = seat.get("faces", {})
	if duration_s <= 0.0 and event_or_clip in ["vault_grin", "salvage", "touchdown"]:
		_active_left_s /= float(seat.get("tempo", 1.0))
	if duration_s <= 0.0 and event_or_clip == "big_cheer" and not _reduced_motion and not seat.is_empty():
		# Keep the smile through the second pump of the victory clip.
		_active_left_s = float(seat.get("cheer_s", 1.90))
	if event_or_clip == "phew" and not _reduced_motion:
		# The dodge closes the eyes. They reopen before the glance.
		_blink_timer = 0.0
	_active_targets = (faces.get(event_or_clip, prof.shapes) as Dictionary).duplicate()
	return true


func step(delta: float) -> Dictionary:
	var pilot := _pilot_node()
	if pilot != null:
		if not _morph_cache_built or pilot.get_child_count() != _cached_child_count:
			_rebuild_morph_cache(pilot)
	elif _morph_cache_built:
		_rebuild_morph_cache(null)
	var dt := clampf(delta, 0.0, 0.1)
	if dt > 0.0:
		_substep_accum += dt
		var has_iris := _has_iris_cached
		while _substep_accum >= MORPH_SUBSTEP - 1e-6:
			_substep_accum = maxf(_substep_accum - MORPH_SUBSTEP, 0.0)
			_step_fixed(has_iris)
	if not _cached_morph_targets.is_empty():
		var dirty := _last_applied_weights.is_empty()
		if not dirty:
			for k in _weights:
				if absf(float(_weights[k]) - float(_last_applied_weights.get(k, -1.0))) > 0.002:
					dirty = true
					break
		if dirty:
			for entry in _cached_morph_targets:
				var mi: MeshInstance3D = entry["mi"]
				if not is_instance_valid(mi):
					_morph_cache_built = false
					continue
				var indices: Dictionary = entry["indices"]
				for ks in indices:
					mi.set_blend_shape_value(int(indices[ks]), clampf(float(_weights.get(ks, 0.0)), 0.0, 1.0))
			_last_applied_weights = _weights.duplicate()
	return _weights.duplicate()


func current_weights() -> Dictionary:
	return _weights.duplicate()


func active_event() -> String:
	return _active_event if _active_left_s > 0.0 else ""


func morph_cache_built() -> bool:
	return _morph_cache_built


func morph_cache_rebuilds() -> int:
	return _morph_cache_rebuilds


func reset() -> void:
	_weights.clear()
	for ks in STANDARD_MORPH_NAMES:
		_weights[ks] = 0.0
	_active_event = ""
	_active_priority = -1
	_active_left_s = 0.0
	_active_targets.clear()
	var phase := float(_pilot_class.hash() % 1000) / 1000.0
	_blink_timer = lerpf(BLINK_TOTAL_S, BLINK_INTERVAL_S * 0.5, phase)
	_quirk_phase = TAU * phase
	_substep_accum = 0.0
	_last_applied_weights.clear()
	var pilot := _pilot_node()
	if pilot != null:
		if _morph_cache_built and pilot.get_child_count() == _cached_child_count:
			for entry in _cached_morph_targets:
				var mi: MeshInstance3D = entry["mi"]
				if is_instance_valid(mi) and mi.mesh != null:
					for i in mi.mesh.get_blend_shape_count():
						mi.set_blend_shape_value(i, 0.0)
		else:
			clear_morphs(pilot)


func _pilot_node() -> Node:
	if _pilot_ref == null:
		return null
	var node = _pilot_ref.get_ref()
	return node if node != null and is_instance_valid(node) else null


func _step_fixed(has_iris: bool) -> void:
	if _active_left_s > 0.0:
		_active_left_s = maxf(_active_left_s - MORPH_SUBSTEP, 0.0)
		if _active_left_s <= 0.0:
			_active_event = ""
			_active_priority = -1
			_active_targets.clear()

	var blink_target := 0.0
	if not _reduced_motion:
		_blink_timer = fmod(_blink_timer + MORPH_SUBSTEP, BLINK_INTERVAL_S)
		_quirk_phase = fmod(_quirk_phase + MORPH_SUBSTEP * TAU * 0.35, TAU)
		if _blink_timer < BLINK_CLOSE_S:
			blink_target = _blink_timer / BLINK_CLOSE_S
		elif _blink_timer < BLINK_CLOSE_S + BLINK_HOLD_S:
			blink_target = 1.0
		elif _blink_timer < BLINK_TOTAL_S:
			blink_target = 1.0 - (_blink_timer - BLINK_CLOSE_S - BLINK_HOLD_S) / BLINK_OPEN_S

	var quirk_idle := 0.0 if _reduced_motion else maxf(0.0, sin(_quirk_phase)) * 0.14
	var aperture_idle := 0.08 if (has_iris and not _reduced_motion and _blink_timer < BLINK_TOTAL_S) else 0.0

	const ATTACK := 1.0 - exp(-28.0 * MORPH_SUBSTEP)
	const RELEASE := 1.0 - exp(-14.0 * MORPH_SUBSTEP)
	var has_active := _active_left_s > 0.0
	var names := STANDARD_MORPH_NAMES
	for i in _STANDARD_MORPH_COUNT:
		var ks := names[i]
		var v := float(_active_targets.get(ks, 0.0)) if has_active else 0.0
		if i == _MORPH_IDX_BLINK:
			v = maxf(v, blink_target)
		elif i == _MORPH_IDX_QUIRK:
			v = maxf(v, quirk_idle)
		elif i == _MORPH_IDX_APERTURE:
			v = maxf(v, aperture_idle)
		var tgt := clampf(v, 0.0, 1.0)
		var cur := float(_weights.get(ks, 0.0))
		var blend_k := ATTACK if tgt > cur else RELEASE
		var next := lerpf(cur, tgt, blend_k)
		if absf(next - tgt) < 0.0005:
			next = tgt
		_weights[ks] = clampf(next, 0.0, 1.0)
