extends "res://src/boss/bash_toy_base.gd"

# World 2 — The Dig: The Hoist-Maw (Headframe No. 7).
# Kinetic Monster / Contraption bolted over a deep caisson shaft:
# - Turntable ore-crusher head with a hinged upper jaw (-4 deg -> +58 deg open) and zero-snag Feed-Tongue Chute.
# - 3 perimeter Tendon Cable Clamps (Harpoon snaps a taut cable in 1 pull; Ram/Weapons snap in 2 notches).
# - Counterweight Skip beside the headframe: Slamming it twice forces the jaw open early.
# - Low Sweeper Boom (clears jump/vault lanes; accelerates cadence on stalled balls via speed hysteresis; Slam jams it).
# - High Hoist-Clamp Boom physically relocates 2 basalt Cover Blocks across outer / guard / parked arena formations.
# - Iconic World 2 Seven-Lamp Rack (warm amber lamps opposing turquoise copper furnace core).

const TENDON_OFFSETS := {
	"tendon_0": Vector3(-12.5, 2.2, 8.8),
	"tendon_1": Vector3(9.6, 2.2, -12.4),
	"tendon_2": Vector3(12.5, 2.2, 8.8),
}
const COVER_FORMATIONS := {
	"outer": [Vector3(-14.5, 2.1, 14.5), Vector3(14.5, 2.1, 14.5)],
	"guard": [Vector3(-7.8, 2.1, 15.8), Vector3(7.8, 2.1, 15.8)],
	"parked": [Vector3(-17.5, 2.1, 2.5), Vector3(17.5, 2.1, 2.5)],
}
const SKIP_HOME := Vector3(-11.4, 9.6, 1.5)
const TENDON_NOTCHES_REQ := 2
const SKIP_SLAMS_REQ := 2
const SWEEPER_BASE_RAD_S := 0.85
const SWEEPER_STALL_RAD_S := 1.55
const SWEEPER_JAM_S := 5.5
const SWEEPER_PULSE_CD := 2.4
const TURNTABLE_MAX_RAD_S := 0.95
const JAW_CLOSED_RAD := deg_to_rad(4.0)
const JAW_OPEN_RAD := deg_to_rad(-58.0)

const OBJECTIVES := {
	"maw_tendons": "Snap all three cables",
	"maw_skip": "Slam the hoist skip",
	"maw_tongue": "Climb the crusher ramp",
	"maw_core": "Ram the furnace core",
	"maw_meltdown": "Ride the maw kickout",
}

signal tendon_snapped(tendon_id: String, snapped: int, total: int)
signal cover_rearranged(formation: String)
signal sweeper_pulsed(angle_deg: float, stalled_ball: bool)
signal skip_slammed(slams: int, required: int)

var _tendon_notches := {"tendon_0": 0, "tendon_1": 0, "tendon_2": 0}
var _skip_slams := 0
var _sweeper_angle := 0.0
var _sweeper_jam := 0.0
var _sweeper_cd := SWEEPER_PULSE_CD
var _sweeper_pulses := 0
var _cover_formation := "outer"
var _cover_rearranges := 0
var _turntable_yaw := 0.0

var _turntable: Node3D
var _upper_jaw: Node3D
var _skip_node: Node3D
var _sweeper_pivot: Node3D
var _hoist_boom: Node3D
var _core_visual: Node3D
var _cover_bodies: Array[AnimatableBody3D] = []
var _cover_anchors: Array[Node3D] = []
var _tendon_semas: Dictionary[String, Node3D] = {}
var _tendon_cables: Dictionary[String, Node3D] = {}
var _tendon_mats := {}
var _lamp_mats: Array[StandardMaterial3D] = []

var _hull_root: Node3D
var _collapse_clip_s := 1.80
var _seam_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D


func _configure_toy() -> void:
	_toy_id = "hoist_maw"
	_toy_world = 2
	_toy_label = "The Hoist-Maw"
	_core_part_id = "core_furnace"
	_target_prefix = "HoistMaw_"
	_anim_name = "MawAnim"
	_sanctum_y = 3.0
	_sanctum_half_w = 4.8
	_ramp_width = 7.8
	_ramp_len = 12.0
	_ramp_hinge_z = 10.2


func _reset_toy_state() -> void:
	_tendon_notches = {"tendon_0": 0, "tendon_1": 0, "tendon_2": 0}
	_skip_slams = 0
	_sweeper_angle = 0.0
	_sweeper_jam = 0.0
	_sweeper_cd = SWEEPER_PULSE_CD
	_sweeper_pulses = 0
	_cover_formation = "outer"
	_cover_rearranges = 0
	_turntable_yaw = 0.0
	if _turntable != null:
		_turntable.rotation.y = 0.0
	if _sweeper_pivot != null:
		_sweeper_pivot.rotation = Vector3.ZERO
	if _skip_node != null:
		_skip_node.position = SKIP_HOME
	for tid: String in _tendon_semas:
		_tendon_semas[tid].position.y = 0.9
		_tendon_cables[tid].visible = true
	for i in _cover_anchors.size():
		_cover_anchors[i].position = COVER_FORMATIONS["outer"][i]


# ---- World 2 specific public queries ----

func snapped_tendon_count() -> int:
	var n := 0
	for tid: String in _tendon_notches:
		if int(_tendon_notches[tid]) >= TENDON_NOTCHES_REQ:
			n += 1
	return n


func cover_formation() -> String:
	return _cover_formation


func jaw_angle_deg() -> float:
	return rad_to_deg(-_upper_jaw.rotation.x) if _upper_jaw != null else 0.0


func sweeper_jammed() -> bool:
	return _sweeper_jam > 0.0


func objective_key() -> String:
	match state:
		State.CORE_EXPOSED:
			return "maw_core" if _ramp_solid else "maw_tongue"
		State.JACKPOT_MELTDOWN:
			return "maw_meltdown"
		State.DAMAGED:
			return "maw_skip" if snapped_tendon_count() == 0 else "maw_tendons"
		State.COLLAPSED:
			return ""
		_:
			return "maw_tendons"


func _objective_table() -> Dictionary:
	return OBJECTIVES


func _extra_snapshot() -> Dictionary:
	return {
		"tendons_snapped": snapped_tendon_count(),
		"tendons": _tendon_notches.duplicate(),
		"skip_slams": _skip_slams,
		"jaw_deg": snappedf(jaw_angle_deg(), 0.01),
		"cover_formation": _cover_formation,
		"cover_rearranges": _cover_rearranges,
		"sweeper_deg": snappedf(rad_to_deg(_sweeper_angle), 0.01),
		"sweeper_jammed": sweeper_jammed(),
		"sweeper_pulses": _sweeper_pulses,
	}


func _extra_tally() -> Dictionary:
	return {
		"tendons_snapped": snapped_tendon_count(),
		"cover_formation": _cover_formation,
		"skip_slams": _skip_slams,
	}


# ---- BossTarget live / plating / hit overrides ----

func _is_part_live(id: String) -> bool:
	if id == _core_part_id:
		return state == State.CORE_EXPOSED
	if id.begins_with("tendon_"):
		return int(_tendon_notches.get(id, 0)) < TENDON_NOTCHES_REQ and state in [State.IDLE, State.DAMAGED]
	if id == "sweeper":
		return _sweeper_jam <= 0.0 and state in [State.IDLE, State.DAMAGED]
	return true


func _part_plating(id: String, strike_kind: String) -> float:
	if id.begins_with("tendon_") and strike_kind == "harpoon":
		return 0.01
	var intact := 3 - snapped_tendon_count()
	var bonus := 1.0 + float(intact) * 0.18
	return _base_plating * bonus * (0.75 if strike_kind in ["slam", "harpoon"] else 1.0)


func _part_hit_mult(id: String, strike_kind: String) -> float:
	if id.begins_with("tendon_") and strike_kind == "harpoon":
		return 1.8
	if id == "skip" and strike_kind in ["slam", "stomp"]:
		return 1.6
	return 1.0


func _part_tint(id: String, wanted: String) -> String:
	if id.begins_with("tendon_") and int(_tendon_notches.get(id, 0)) < TENDON_NOTCHES_REQ:
		return "amber"
	return wanted


func _handle_part_hit(id: String, strike_kind: String, result: Dictionary) -> void:
	if id.begins_with("tendon_"):
		_hit_tendon(id, strike_kind)
		return
	if id == "skip":
		_hit_skip(strike_kind)
		return
	if id == "sweeper":
		_hit_sweeper(strike_kind)
		return
	if id == "cover_0" or id == "cover_1":
		_set_cover_formation("parked" if _cover_formation == "guard" else "guard")
		_play_sfx("metal_clank", global_position, 0.92)
		return
	if state in [State.IDLE, State.DAMAGED]:
		_posture.apply(result, _tick_index)
		_set_state(State.DAMAGED, false)
		if _posture.staggered:
			_open_core_window(false)


func _hit_tendon(tendon_id: String, strike_kind: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	var gain := TENDON_NOTCHES_REQ if strike_kind == "harpoon" else 1
	var prev := int(_tendon_notches.get(tendon_id, 0))
	var now := mini(TENDON_NOTCHES_REQ, prev + gain)
	_tendon_notches[tendon_id] = now
	var ratio := float(now) / float(TENDON_NOTCHES_REQ)
	_tendon_semas[tendon_id].position.y = lerpf(0.9, 4.4, ratio)
	if now >= TENDON_NOTCHES_REQ:
		_tendon_cables[tendon_id].visible = false
		var broken := snapped_tendon_count()
		tendon_snapped.emit(tendon_id, broken, 3)
		var step_idx := clampi(broken, 0, PITCH_STEPS.size() - 1)
		_play_sfx("lock_clunk", _visual_anchors[tendon_id].global_position, pow(2.0, float(PITCH_STEPS[step_idx]) / 12.0))
		_spawn_ring(_visual_anchors[tendon_id].global_position, 4.8, Palette.ARC)
		if broken >= 3:
			_set_cover_formation("parked")
			_open_core_window(false)
			return
		_set_cover_formation("guard")
		_set_state(State.DAMAGED, false)
	else:
		_play_sfx("metal_clank", _visual_anchors[tendon_id].global_position, 1.05)
		_set_state(State.DAMAGED, false)


func _hit_skip(strike_kind: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	if strike_kind in ["slam", "stomp", "ram"]:
		_skip_slams = mini(SKIP_SLAMS_REQ, _skip_slams + 1)
		skip_slammed.emit(_skip_slams, SKIP_SLAMS_REQ)
		_play_sfx("boss_stagger", _skip_node.global_position, 0.85 + float(_skip_slams) * 0.15)
		if _skip_slams >= SKIP_SLAMS_REQ:
			_set_cover_formation("parked")
			_open_core_window(true)
			return
		_set_cover_formation("guard")
		_set_state(State.DAMAGED, false)


func _hit_sweeper(strike_kind: String) -> void:
	if strike_kind in ["slam", "stomp", "harpoon"]:
		_sweeper_jam = SWEEPER_JAM_S
		_play_sfx("metal_clank", _sweeper_pivot.global_position, 0.72)
		_spawn_ring(_sweeper_pivot.global_position, 5.5, Palette.TURQUOISE)


func _set_cover_formation(next: String) -> void:
	if not COVER_FORMATIONS.has(next) or _cover_formation == next:
		return
	_cover_formation = next
	_cover_rearranges += 1
	cover_rearranged.emit(next)


func _on_enter_state(next: int, _immediate: bool) -> void:
	if next == State.DAMAGED and _cover_formation == "outer":
		_set_cover_formation("guard")
	elif next == State.CORE_EXPOSED:
		_set_cover_formation("parked")


func _on_rearm_reset() -> void:
	_tendon_notches = {"tendon_0": 0, "tendon_1": 0, "tendon_2": 0}
	_skip_slams = 0
	for tid: String in _tendon_semas:
		_tendon_semas[tid].position.y = 0.9
		_tendon_cables[tid].visible = true
	_set_cover_formation("outer")


# ---- Continuous kinematic stepping ----

func _step_toy(delta: float, ball_pos: Vector3, _vel: Vector3) -> void:
	# Smooth turntable tracking during IDLE/DAMAGED (speed-capped so fast rollers flank cleanly).
	if _turntable != null:
		var target_yaw := 0.0
		if state in [State.IDLE, State.DAMAGED] and ball_pos.is_finite():
			var local := _to_local_point(ball_pos)
			target_yaw = clampf(atan2(local.x, maxf(local.z, 4.0)), deg_to_rad(-32.0), deg_to_rad(32.0))
		_turntable_yaw = move_toward(_turntable_yaw, target_yaw, TURNTABLE_MAX_RAD_S * delta)
		_turntable.rotation.y = _turntable_yaw

	# Counterweight skip elevation reflects slam notches.
	if _skip_node != null:
		var drop_y := SKIP_HOME.y - float(_skip_slams) * 3.2 - (2.4 if state == State.CORE_EXPOSED else 0.0)
		_skip_node.position.y = move_toward(_skip_node.position.y, maxf(1.8, drop_y), delta * 10.0)

	# Low Sweeper Boom: sweeps apron faster when ball stalls; jams upright if slammed or during open core.
	if _sweeper_jam > 0.0:
		_sweeper_jam = maxf(0.0, _sweeper_jam - delta)
	if _sweeper_pivot != null:
		var parked := _sweeper_jam > 0.0 or state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]
		var target_pitch := deg_to_rad(-55.0) if parked else 0.0
		_sweeper_pivot.rotation.x = move_toward(_sweeper_pivot.rotation.x, target_pitch, delta * 3.2)
		if not parked:
			var speed := SWEEPER_STALL_RAD_S if _ball_stalled else SWEEPER_BASE_RAD_S
			_sweeper_angle = wrapf(_sweeper_angle + speed * delta, -PI, PI)
			_sweeper_pivot.rotation.y = _sweeper_angle
			var cadence := SWEEPER_PULSE_CD * (0.55 if _ball_stalled else 1.0)
			_sweeper_cd -= delta
			if _sweeper_cd <= 0.0:
				_sweeper_cd = cadence
				_sweeper_pulses += 1
				sweeper_pulsed.emit(rad_to_deg(_sweeper_angle), _ball_stalled)

	# High Hoist Boom + movable basalt Cover Blocks interpolate to current formation.
	if _hoist_boom != null:
		var boom_yaw := 0.0 if _cover_formation == "guard" else (0.65 if _cover_formation == "outer" else -0.85)
		_hoist_boom.rotation.y = move_toward(_hoist_boom.rotation.y, boom_yaw, delta * 1.6)
	var slots: Array = COVER_FORMATIONS.get(_cover_formation, COVER_FORMATIONS["outer"])
	for i in _cover_anchors.size():
		_cover_anchors[i].position = _cover_anchors[i].position.move_toward(slots[i], delta * 12.0)

	# Spinning turquoise copper furnace core inside the maw.
	if _core_visual != null:
		var spin := 4.8 if state == State.JACKPOT_MELTDOWN else (2.4 if state == State.CORE_EXPOSED else 0.7)
		_core_visual.rotation.z += delta * spin


func _apply_toy_emissives(motion_scale: float) -> void:
	var broken := snapped_tendon_count()
	# Seven-Lamp Rack: warm amber lamps light progressively as locks snap; turquoise/gold during core/meltdown.
	for i in _lamp_mats.size():
		var lit := i < 2 + broken * 2 or state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN]
		var col := Palette.CUT_GOLD if state == State.JACKPOT_MELTDOWN else (Palette.TURQUOISE if state == State.CORE_EXPOSED else Palette.SODIUM)
		_set_glow(_lamp_mats[i], col, 0.25, (1.2 if lit else 0.18) * beacon_glow_driver * motion_scale)
	if _seam_mat != null:
		_set_glow(_seam_mat, FURNACE_ORANGE, 0.15, seam_glow_driver * 1.35 * motion_scale)
	if _core_mat != null:
		var core_col := Palette.CUT_GOLD if state == State.JACKPOT_MELTDOWN else Palette.TURQUOISE
		_set_glow(_core_mat, core_col, 0.3, core_glow_driver * 1.6 * motion_scale)
	if _ramp_chevron_mat != null:
		var live_ramp := state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]
		_set_glow(_ramp_chevron_mat, Palette.TURQUOISE if live_ramp else Palette.COPPER, 0.2, (1.15 if live_ramp else 0.25) * motion_scale)
	for tid: String in _tendon_mats:
		var done := int(_tendon_notches.get(tid, 0)) >= TENDON_NOTCHES_REQ
		_set_glow(_tendon_mats[tid], Palette.TURQUOISE if done else Palette.LEDGER_CREAM, 0.2 if done else 0.0, (1.1 if done else 0.06) * motion_scale)


func _sync_extra_colliders(_ball_pos: Vector3) -> void:
	for i in _cover_bodies.size():
		_cover_bodies[i].global_transform = _cover_anchors[i].global_transform
		_cover_bodies[i].collision_layer = 1 if state != State.COLLAPSED else 0
		_cover_bodies[i].force_update_transform()


# ---- Procedural graybox geometry (Basalt / Copper / Seven-Lamp Headframe) ----

func _build_rig() -> void:
	var basalt := Palette.solid(Palette.CHARCOAL, 0.0)
	var slate := Palette.solid(Palette.SLATE, 0.0)
	var copper := Palette.solid(Palette.COPPER, 0.0)
	var rust := Palette.solid(Palette.RUST, 0.0)
	var brass := Palette.solid(Palette.BRASS, 0.0)
	brass.metallic = float(Palette.BRASS_FINISH["metallic"])
	brass.roughness = float(Palette.BRASS_FINISH["roughness"])
	_seam_mat = Palette.solid(FURNACE_ORANGE, 0.0)
	_core_mat = Palette.solid(Palette.TURQUOISE, 0.4)
	var chevron_mat := Palette.solid(Palette.COPPER, 0.3)

	_hull_root = Node3D.new()
	_hull_root.name = "HeadframeHull"
	add_child(_hull_root)

	# Basalt caisson plinth & A-frame headframe legs.
	_put_mesh(_hull_root, "CaissonPlinth", CraftGeo.bevel_cyl(10.8, 11.4, 3.0, 8), basalt, Vector3(0.0, 1.5, 0.0))
	for side: float in [-1.0, 1.0]:
		var leg := _add_mesh(_hull_root, "HeadframeLeg_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(2.2, 20.0, 2.6), 0.10), rust, Vector3(side * 7.4, 10.5, -2.2))
		leg.rotation.z = side * deg_to_rad(11.0)
		_add_mesh(_hull_root, "SheaveWheel_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_ring(2.1, 0.45, 0.32, 12), copper, Vector3(side * 4.4, 21.2, -1.8)).rotation.y = PI * 0.5
		_put_mesh(_hull_root, "BasaltSeam_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(0.42, 8.5, 0.42), 0.04), _seam_mat, Vector3(side * 5.6, 6.8, 7.6))
	_put_mesh(_hull_root, "CrownBeam", CraftGeo.bevel_box(Vector3(14.0, 1.6, 3.2), 0.10), basalt, Vector3(0.0, 19.6, -2.0))

	# Iconic World 2 Seven-Lamp Rack across the crown.
	var rack := Node3D.new()
	rack.name = "LampRack"
	rack.position = Vector3(0.0, 18.2, 1.4)
	_hull_root.add_child(rack)
	_lamp_mats.clear()
	for i in 7:
		var lmat := Palette.solid(Palette.SODIUM, 0.4)
		_lamp_mats.append(lmat)
		_put_mesh(rack, "Lamp_%d" % i, CraftGeo.bevel_cyl(0.48, 0.38, 1.0, 8), lmat, Vector3(-5.4 + float(i) * 1.8, 0.0, 0.0))

	# Turntable crusher housing + hinged Upper Jaw (camera-cleared brow).
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_turntable.position = Vector3(0.0, 3.0, 0.0)
	_hull_root.add_child(_turntable)
	_put_mesh(_turntable, "MawCheekL", CraftGeo.bevel_box(Vector3(3.4, 10.2, 14.0), 0.14), slate, Vector3(-6.4, 5.1, 1.2))
	_put_mesh(_turntable, "MawCheekR", CraftGeo.bevel_box(Vector3(3.4, 10.2, 14.0), 0.14), slate, Vector3(6.4, 5.1, 1.2))
	var back_door := _add_mesh(_turntable, "MawBack", CraftGeo.bevel_box(Vector3(10.0, 10.6, 4.4), 0.14), basalt, Vector3(0.0, 5.3, -5.8))

	_upper_jaw = Node3D.new()
	_upper_jaw.name = "UpperJawPivot"
	_upper_jaw.position = Vector3(0.0, 9.4, -1.0)
	_upper_jaw.rotation.x = JAW_CLOSED_RAD
	_turntable.add_child(_upper_jaw)
	var brow := _add_mesh(_upper_jaw, "JawBrow", CraftGeo.bevel_box(Vector3(10.6, 3.6, 11.0), 0.14), copper, Vector3(0.0, 0.8, 5.4))
	_cutaway_meshes.append(brow)
	for tooth in 5:
		_put_mesh(_upper_jaw, "Tooth_%d" % tooth, CraftGeo.bevel_box(Vector3(1.1, 2.2, 1.1), 0.06),
			brass, Vector3(-3.8 + float(tooth) * 1.9, -1.4, 9.8))
	_register_target("jaw_brow", "jaw", brow, Vector3(10.6, 4.0, 10.8), Vector2(5.2, 2.0))

	# Hull target.
	var hull_anchor := Node3D.new()
	hull_anchor.name = "HullAnchor"
	hull_anchor.position = Vector3(0.0, 7.5, -1.5)
	_hull_root.add_child(hull_anchor)
	_register_target("hull", "hull", hull_anchor, Vector3(16.0, 14.0, 14.0), Vector2(8.0, 7.0))

	# Feed-Tongue Chute Ramp (zero-snag flush to y = 0, under-ramp no-crush gated).
	_build_ramp_assembly(_hull_root, "FeedTongueHinge", basalt, copper, chevron_mat)

	# Glowing Turquoise Copper Core Furnace inside the maw cavity.
	var cavity := Node3D.new()
	cavity.name = "MawCavity"
	cavity.position = Vector3(0.0, _sanctum_y + 2.5, 2.0)
	_hull_root.add_child(cavity)
	_core_anchor = Node3D.new()
	_core_anchor.name = "CoreFurnaceAnchor"
	cavity.add_child(_core_anchor)
	_core_visual = Node3D.new()
	_core_visual.name = "CoreFurnaceVisual"
	_core_anchor.add_child(_core_visual)
	_add_mesh(_core_visual, "FurnaceDrum", CraftGeo.bevel_cyl(2.4, 2.4, 3.4, 8), _core_mat, Vector3.ZERO).rotation.x = PI * 0.5
	_add_mesh(_core_visual, "FurnaceRing", CraftGeo.bevel_ring(2.7, 0.55, 0.25, 14), brass, Vector3.ZERO).rotation.x = PI * 0.5
	_register_target(_core_part_id, "core", _core_anchor, Vector3(5.2, 5.2, 4.0), Vector2(2.7, 2.6))
	_build_lane(8.1, -5.8, 8.2, 10.2, basalt, back_door)

	# Counterweight Skip (Slam twice for early jaw-open shortcut).
	_skip_node = Node3D.new()
	_skip_node.name = "CounterweightSkip"
	_skip_node.position = SKIP_HOME
	_hull_root.add_child(_skip_node)
	_put_mesh(_skip_node, "SkipBucket", CraftGeo.bevel_box(Vector3(3.8, 3.2, 3.6), 0.12), copper, Vector3.ZERO)
	_put_mesh(_skip_node, "SkipRim", CraftGeo.bevel_box(Vector3(4.1, 0.5, 3.9), 0.05), brass, Vector3(0.0, 1.5, 0.0))
	_register_target("skip", "skip", _skip_node, Vector3(4.2, 3.6, 4.0), Vector2(2.2, 1.8))

	# Low Sweeper Boom (clears jump lanes; accelerates when ball stalls; Slam jams upright).
	_sweeper_pivot = Node3D.new()
	_sweeper_pivot.name = "SweeperPivot"
	_sweeper_pivot.position = Vector3(0.0, 2.0, 0.0)
	_hull_root.add_child(_sweeper_pivot)
	var boom_arm := _add_mesh(_sweeper_pivot, "SweeperBeam", CraftGeo.bevel_box(Vector3(1.1, 0.9, 14.5), 0.08),
		rust, Vector3(0.0, 0.0, 9.0))
	_put_mesh(_sweeper_pivot, "SweeperHead", CraftGeo.bevel_box(Vector3(2.4, 1.3, 1.6), 0.08), brass, Vector3(0.0, 0.0, 16.0))
	_register_target("sweeper", "sweeper", boom_arm, Vector3(2.4, 1.6, 14.5), Vector2(2.2, 1.0))

	# High Hoist-Clamp Boom + 2 movable basalt Cover Blocks.
	_hoist_boom = Node3D.new()
	_hoist_boom.name = "HoistBoomPivot"
	_hoist_boom.position = Vector3(0.0, 16.0, 0.0)
	_hull_root.add_child(_hoist_boom)
	_put_mesh(_hoist_boom, "HoistJib", CraftGeo.bevel_box(Vector3(1.2, 1.2, 15.0), 0.08), copper, Vector3(0.0, 0.0, 6.5))

	_cover_anchors.clear()
	_cover_bodies.clear()
	for i in 2:
		var anchor := Node3D.new()
		anchor.name = "CoverAnchor_%d" % i
		anchor.position = COVER_FORMATIONS["outer"][i]
		_hull_root.add_child(anchor)
		_put_mesh(anchor, "BasaltSlab", CraftGeo.bevel_box(Vector3(5.2, 4.2, 2.2), 0.14), basalt, Vector3.ZERO)
		_put_mesh(anchor, "CopperBrace", CraftGeo.bevel_box(Vector3(5.4, 0.6, 2.4), 0.06), copper, Vector3(0.0, 1.2, 0.0))
		_cover_anchors.append(anchor)
		var body := AnimatableBody3D.new()
		body.name = "CoverBody_%d" % i
		body.sync_to_physics = false
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(5.2, 4.2, 2.2)
		col.shape = box
		body.add_child(col)
		add_child(body)
		_cover_bodies.append(body)
		_register_target("cover_%d" % i, "cover", anchor, Vector3(5.2, 4.2, 2.2), Vector2(2.6, 2.1))

	# 3 Perimeter Tendon Cable Clamps + taut cable beams + rising amber semaphore bars.
	var tendons_root := Node3D.new()
	tendons_root.name = "TendonLocks"
	_hull_root.add_child(tendons_root)
	for tid: String in TENDON_OFFSETS:
		var anchor := Node3D.new()
		anchor.name = "Anchor_" + tid
		anchor.position = TENDON_OFFSETS[tid]
		tendons_root.add_child(anchor)
		var tmat := Palette.solid(Palette.LEDGER_CREAM, 0.05)
		_tendon_mats[tid] = tmat
		_put_mesh(anchor, "ClampDrum", CraftGeo.bevel_cyl(2.0, 2.2, 4.0, 6), tmat, Vector3.ZERO)
		_put_mesh(anchor, "ClampRing", CraftGeo.bevel_ring(2.3, 0.4, 0.25, 10), basalt, Vector3(0.0, 0.4, 0.0))
		var sema := _add_mesh(anchor, "Semaphore", CraftGeo.bevel_box(Vector3(0.75, 3.4, 0.75), 0.05), brass, Vector3(0.0, 0.9, -1.6))
		_tendon_semas[tid] = sema
		var to_crown: Vector3 = Vector3(0.0, 12.0, 0.0) - Vector3(TENDON_OFFSETS[tid])
		var cable := _add_mesh(anchor, "TendonCable", CraftGeo.bevel_box(Vector3(0.35, 0.35, to_crown.length()), 0.04),
			basalt, to_crown * 0.5)
		cable.look_at_from_position(to_crown * 0.5, to_crown, Vector3.UP)
		_tendon_cables[tid] = cable
		_register_target(tid, "tendon", anchor, Vector3(4.4, 4.4, 4.4), Vector2(2.2, 2.2))


# ---- Procedural AnimationPlayer clips (Idle -> Damaged -> Core Exposed -> Jackpot Meltdown + Rearm / Collapse) ----

func _build_anim_clips(lib: AnimationLibrary) -> void:
	_add_clip(lib, "idle", _clip_idle())
	_add_clip(lib, "damaged", _clip_damaged())
	_add_clip(lib, "core_exposed", _clip_core_exposed())
	_add_clip(lib, "core_exposed_loop", _clip_core_exposed_loop())
	_add_clip(lib, "jackpot_meltdown", _clip_jackpot_meltdown())
	_add_clip(lib, "rearm", _clip_rearm())
	_add_clip(lib, "collapse", _clip_collapse())


func _clip_idle() -> Animation:
	var a := Animation.new()
	a.length = 2.4
	a.loop_mode = Animation.LOOP_LINEAR
	_add_val_track(a, "HeadframeHull:position:y", [[0.0, 0.0], [1.2, 0.14], [2.4, 0.0]])
	_add_val_track(a, "HeadframeHull/Turntable/UpperJawPivot:rotation:x", [[0.0, JAW_CLOSED_RAD], [1.2, JAW_CLOSED_RAD - 0.08], [2.4, JAW_CLOSED_RAD]])
	_add_val_track(a, "HeadframeHull/FeedTongueHinge:rotation:x", [[0.0, _ramp_closed_rad], [2.4, _ramp_closed_rad]])
	_add_val_track(a, "HeadframeHull/MawCavity/CoreFurnaceAnchor:position:z", [[0.0, 0.0], [2.4, 0.0]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.45], [1.2, 0.72], [2.4, 0.45]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.12], [2.4, 0.12]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.25], [2.4, 0.25]])
	return a


func _clip_damaged() -> Animation:
	var a := Animation.new()
	a.length = _damaged_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "HeadframeHull:rotation:z", [[0.0, 0.0], [0.12, 0.06], [0.34, -0.04], [0.65, 0.0]])
	_add_val_track(a, "HeadframeHull/Turntable/UpperJawPivot:rotation:x", [[0.0, JAW_CLOSED_RAD], [0.18, deg_to_rad(-16.0)], [0.65, JAW_CLOSED_RAD]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.25], [0.16, 1.0], [0.65, 0.55]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.6], [0.18, 1.0], [0.65, 0.72]])
	return a


func _clip_core_exposed() -> Animation:
	var a := Animation.new()
	a.length = 1.30
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "HeadframeHull/Turntable/UpperJawPivot:rotation:x", [[0.0, JAW_CLOSED_RAD], [0.65, JAW_OPEN_RAD - 0.08], [1.30, JAW_OPEN_RAD]])
	_add_val_track(a, "HeadframeHull/FeedTongueHinge:rotation:x", [[0.0, _ramp_closed_rad], [0.35, deg_to_rad(-32.0)], [0.95, _ramp_open_rad + 0.04], [1.30, _ramp_open_rad]])
	_add_val_track(a, "HeadframeHull/MawCavity/CoreFurnaceAnchor:position:z", [[0.0, 0.0], [0.55, 0.4], [1.30, 3.4]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.3], [0.9, 1.0], [1.30, 1.0]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.7], [1.30, 1.0]])
	return a


func _clip_core_exposed_loop() -> Animation:
	var a := Animation.new()
	a.length = 1.6
	a.loop_mode = Animation.LOOP_LINEAR
	_add_val_track(a, "HeadframeHull/Turntable/UpperJawPivot:rotation:x", [[0.0, JAW_OPEN_RAD], [0.8, JAW_OPEN_RAD - 0.06], [1.6, JAW_OPEN_RAD]])
	_add_val_track(a, "HeadframeHull/FeedTongueHinge:rotation:x", [[0.0, _ramp_open_rad], [1.6, _ramp_open_rad]])
	_add_val_track(a, "HeadframeHull/MawCavity/CoreFurnaceAnchor:position:z", [[0.0, 3.4], [0.8, 3.7], [1.6, 3.4]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.85], [0.8, 1.0], [1.6, 0.85]])
	return a


func _clip_jackpot_meltdown() -> Animation:
	var a := Animation.new()
	a.length = _meltdown_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "HeadframeHull:position:y", [[0.0, 0.0], [0.18, 0.55], [0.60, -0.25], [1.50, 0.25], [2.80, 0.0]])
	_add_val_track(a, "HeadframeHull/Turntable/UpperJawPivot:rotation:x", [[0.0, JAW_OPEN_RAD], [0.35, deg_to_rad(-72.0)], [1.4, JAW_OPEN_RAD], [2.8, deg_to_rad(-38.0)]])
	_add_val_track(a, "HeadframeHull/FeedTongueHinge:rotation:x", [[0.0, _ramp_open_rad], [2.80, _ramp_open_rad]])
	_add_val_track(a, "HeadframeHull/MawCavity/CoreFurnaceAnchor:position:z", [[0.0, 3.4], [0.30, 5.2], [1.40, 2.2], [2.80, 0.4]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 1.0], [0.35, 1.2], [2.80, 0.45]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.5], [0.35, 1.0], [2.80, 0.3]])
	return a


func _clip_rearm() -> Animation:
	var a := Animation.new()
	a.length = _rearm_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "HeadframeHull/Turntable/UpperJawPivot:rotation:x", [[0.0, deg_to_rad(-38.0)], [1.20, JAW_CLOSED_RAD]])
	_add_val_track(a, "HeadframeHull/FeedTongueHinge:rotation:x", [[0.0, _ramp_open_rad], [1.20, _ramp_closed_rad]])
	_add_val_track(a, "HeadframeHull/MawCavity/CoreFurnaceAnchor:position:z", [[0.0, 0.4], [1.20, 0.0]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.45], [1.20, 0.25]])
	return a


func _clip_collapse() -> Animation:
	var a := Animation.new()
	a.length = _collapse_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "HeadframeHull:position:y", [[0.0, 0.0], [1.0, -1.8], [1.80, -2.4]])
	_add_val_track(a, "HeadframeHull:rotation:x", [[0.0, 0.0], [1.80, deg_to_rad(10.0)]])
	_add_val_track(a, "HeadframeHull/Turntable/UpperJawPivot:rotation:x", [[0.0, JAW_OPEN_RAD], [1.80, deg_to_rad(-18.0)]])
	_add_val_track(a, "HeadframeHull/FeedTongueHinge:rotation:x", [[0.0, _ramp_open_rad], [1.80, _ramp_open_rad]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.9], [1.80, 0.1]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.9], [1.80, 0.1]])
	return a
