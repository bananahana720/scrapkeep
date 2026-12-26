extends "res://src/boss/bash_toy_base.gd"

# World 4 — The Embers: The Kiln-Heart (Crucible No. 6).
# Multi-Stage Bottle-Kiln Foundry native to World 4's fire-and-water steam grammar (heat_works.gd):
# - Stepped terracotta bottle-kiln pulsing on World 4's double-beat heartbeat ([0.6, 1.0]).
# - 3 Hearth-Flue Doors: hitting them stokes heat_level (0.0 -> 1.0), activates additive speed-capped Flue Draught pull,
#   and unlatches flue bolts.
# - Rotating Slag-Wheel Damper Ring with 3 overhead Quench-Sluice Valves (cool ice/turquoise contrasting orange hearth):
#   striking a Quench Valve while heat_level >= THERMAL_SHOCK_HEAT triggers Thermal Shock Shatter (cracks a boiler hoop +
#   unlatches a flue; 2 Thermal Shocks open core_exposed early!).
# - Twin Cinder Raker Vents (anti-stall speed hysteresis; jammable via Slam or Thermal Shock).
# - Hinged Casting-Trough Ramp lowers flush to y = 0 (under-trough no-crush safety), exposing the White-Hot Ingot Core.
# - Smashing the Ingot Core triggers a Bottle-Neck Steam Eruption kickout, and collapse blows off the upper brick dome
#   leaving the iconic smoking kiln stump!

const FLUE_OFFSETS := {
	"flue_0": Vector3(-11.4, 2.2, 7.6),
	"flue_1": Vector3(0.0, 2.2, -12.0),
	"flue_2": Vector3(11.4, 2.2, 7.6),
}
const RAKER_OFFSETS := {
	"raker_l": Vector3(-8.8, 3.2, 10.6),
	"raker_r": Vector3(8.8, 3.2, 10.6),
}
const FLUE_NOTCHES_REQ := 2
const THERMAL_SHOCK_HEAT := 0.55
const THERMAL_SHOCK_SHORTCUT_REQ := 2
const HEAT_PER_FLUE := 0.38
const HEAT_DECAY_S := 0.045
const DRAUGHT_RANGE_M := 26.0
const DRAUGHT_ACCEL := 15.0
const DRAUGHT_SPEED_CAP := 30.0
const RAKER_BASE_CD := 3.1
const RAKER_STALL_CD := 1.75
const RAKER_JAM_S := 6.0
const DOUBLE_BEAT_PERIOD_S := 2.2
const INGOT_HIGH_Y := 11.4
const INGOT_LOW_Y := 5.2

const OBJECTIVES := {
	"kiln_flues": "Stoke all three flues",
	"kiln_quench": "Quench a hot valve",
	"kiln_trough": "Climb the casting trough",
	"kiln_core": "Smash the ingot core",
	"kiln_meltdown": "Ride the steam eruption",
}

signal heat_changed(heat_level: float, draught_active: bool)
signal thermal_shock(valve_id: String, shock_count: int, hoops_left: int)
signal flue_unlatched(flue_id: String, unlatched: int, total: int)
signal vent_pulsed(vent_id: String, origin: Vector3, target: Vector3, stalled_ball: bool)

var _heat_level := 0.25
var _thermal_shocks := 0
var _hoops_intact := 3
var _flue_notches := {"flue_0": 0, "flue_1": 0, "flue_2": 0}
var _damper_angle := 0.0
var _beat_amp := 0.0
var _draught_pushes := 0
var _raker_jam := {"raker_l": 0.0, "raker_r": 0.0}
var _raker_cd := {"raker_l": RAKER_BASE_CD * 0.5, "raker_r": RAKER_BASE_CD}
var _vent_pulses := 0

var _bottle_dome: Node3D
var _damper_ring: Node3D
var _ingot_visual: Node3D
var _hoop_nodes: Array[Node3D] = []
var _flue_dampers := {}
var _flue_mats := {}
var _valve_mats := {}
var _raker_mats := {}
var _eye_mats: Array[StandardMaterial3D] = []


func _configure_toy() -> void:
	_toy_id = "kiln_heart"
	_toy_world = 4
	_toy_label = "The Kiln-Heart"
	_core_part_id = "ingot_core"
	_target_prefix = "KilnHeart_"
	_anim_name = "KilnAnim"
	_sanctum_y = 3.0
	_sanctum_half_w = 4.8
	_ramp_width = 7.8
	_ramp_len = 12.0
	_ramp_hinge_z = 10.2
	_kickout_fwd = 22.0
	_kickout_up = 16.5


func _reset_toy_state() -> void:
	_heat_level = 0.25
	_thermal_shocks = 0
	_hoops_intact = 3
	_flue_notches = {"flue_0": 0, "flue_1": 0, "flue_2": 0}
	_damper_angle = 0.0
	_beat_amp = 0.0
	_draught_pushes = 0
	_raker_jam = {"raker_l": 0.0, "raker_r": 0.0}
	_raker_cd = {"raker_l": RAKER_BASE_CD * 0.5, "raker_r": RAKER_BASE_CD}
	_vent_pulses = 0
	if _bottle_dome != null:
		_bottle_dome.position = Vector3.ZERO
		_bottle_dome.rotation = Vector3.ZERO
		_bottle_dome.scale = Vector3.ONE
		_bottle_dome.visible = true
	if _damper_ring != null:
		_damper_ring.rotation = Vector3.ZERO
	for i in _hoop_nodes.size():
		_hoop_nodes[i].scale = Vector3.ONE
		_hoop_nodes[i].visible = true
	for fid: String in _flue_dampers:
		(_flue_dampers[fid] as Node3D).position.y = 0.8


# ---- World 4 specific public queries ----

func heat_level() -> float:
	return _heat_level


func draught_active() -> bool:
	return _heat_level >= THERMAL_SHOCK_HEAT and state in [State.IDLE, State.DAMAGED]


func thermal_shock_count() -> int:
	return _thermal_shocks


func intact_hoop_count() -> int:
	return _hoops_intact


func unlatched_flue_count() -> int:
	var n := 0
	for fid: String in _flue_notches:
		if int(_flue_notches[fid]) >= FLUE_NOTCHES_REQ:
			n += 1
	return n


func core_exposed_offset() -> float:
	return INGOT_HIGH_Y - _core_anchor.position.y if _core_anchor != null else 0.0


func objective_key() -> String:
	match state:
		State.CORE_EXPOSED:
			return "kiln_core" if _ramp_solid else "kiln_trough"
		State.JACKPOT_MELTDOWN:
			return "kiln_meltdown"
		State.DAMAGED:
			return "kiln_quench" if _heat_level >= THERMAL_SHOCK_HEAT else "kiln_flues"
		State.COLLAPSED:
			return ""
		_:
			return "kiln_quench" if _heat_level >= THERMAL_SHOCK_HEAT else "kiln_flues"


func _objective_table() -> Dictionary:
	return OBJECTIVES


func _extra_snapshot() -> Dictionary:
	return {
		"heat_level": snappedf(_heat_level, 0.01),
		"draught_active": draught_active(),
		"thermal_shocks": _thermal_shocks,
		"hoops_intact": _hoops_intact,
		"flues_unlatched": unlatched_flue_count(),
		"flues": _flue_notches.duplicate(),
		"vent_pulses": _vent_pulses,
		"draught_pushes": _draught_pushes,
	}


func _extra_tally() -> Dictionary:
	return {
		"heat_level": snappedf(_heat_level, 0.01),
		"thermal_shocks": _thermal_shocks,
		"flues_unlatched": unlatched_flue_count(),
	}


# ---- BossTarget live / plating / hit overrides ----

func _is_part_live(id: String) -> bool:
	if id == _core_part_id:
		return state == State.CORE_EXPOSED
	if id.begins_with("flue_"):
		return int(_flue_notches.get(id, 0)) < FLUE_NOTCHES_REQ and state in [State.IDLE, State.DAMAGED]
	if id.begins_with("raker_"):
		return float(_raker_jam.get(id, 0.0)) <= 0.0 and state in [State.IDLE, State.DAMAGED]
	return true


func _part_plating(id: String, strike_kind: String) -> float:
	if id.begins_with("valve_") and _heat_level >= THERMAL_SHOCK_HEAT:
		return 0.01
	var hoop_bonus := 1.0 + float(_hoops_intact) * 0.22
	return _base_plating * hoop_bonus * (0.72 if strike_kind in ["slam", "arc"] else 1.0)


func _part_hit_mult(id: String, strike_kind: String) -> float:
	if id.begins_with("valve_") and _heat_level >= THERMAL_SHOCK_HEAT:
		return 1.85
	if id.begins_with("flue_") and strike_kind == "ram":
		return 1.3
	return 1.0


func _part_tint(id: String, wanted: String) -> String:
	if id.begins_with("valve_") and _heat_level >= THERMAL_SHOCK_HEAT:
		return "amber"
	return wanted


func _handle_part_hit(id: String, strike_kind: String, result: Dictionary) -> void:
	if id.begins_with("flue_"):
		_hit_flue(id)
		return
	if id.begins_with("valve_"):
		_hit_valve(id)
		return
	if id.begins_with("raker_"):
		_hit_raker(id, strike_kind)
		return
	if state in [State.IDLE, State.DAMAGED]:
		_posture.apply(result, _tick_index)
		_set_state(State.DAMAGED, false)
		if _posture.staggered:
			_open_core_window(false)


func _hit_flue(flue_id: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	_heat_level = minf(1.0, _heat_level + HEAT_PER_FLUE)
	heat_changed.emit(_heat_level, draught_active())
	var now := mini(FLUE_NOTCHES_REQ, int(_flue_notches.get(flue_id, 0)) + 1)
	_flue_notches[flue_id] = now
	(_flue_dampers[flue_id] as Node3D).position.y = lerpf(0.8, 4.2, float(now) / float(FLUE_NOTCHES_REQ))
	var pos := (_visual_anchors[flue_id] as Node3D).global_position
	if now >= FLUE_NOTCHES_REQ:
		var count := unlatched_flue_count()
		flue_unlatched.emit(flue_id, count, 3)
		var step_idx := clampi(count, 0, PITCH_STEPS.size() - 1)
		_play_sfx("lock_clunk", pos, pow(2.0, float(PITCH_STEPS[step_idx]) / 12.0))
		_spawn_ring(pos, 5.2, Palette.APRICOT)
		if count >= 3:
			_open_core_window(false)
			return
	else:
		_play_sfx("metal_clank", pos, 0.95 + _heat_level * 0.25)
	_set_state(State.DAMAGED, false)


func _hit_valve(valve_id: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	var pos := (_visual_anchors[valve_id] as Node3D).global_position
	if _heat_level < THERMAL_SHOCK_HEAT:
		_play_sfx("metal_clank", pos, 0.78)
		_spawn_ring(pos, 3.2, Palette.ICE)
		return
	# Thermal Shock Shatter! Cool water hits superheated kiln hoops.
	_heat_level = maxf(0.15, _heat_level - 0.55)
	heat_changed.emit(_heat_level, draught_active())
	_thermal_shocks += 1
	if _hoops_intact > 0:
		_hoops_intact -= 1
		_hoop_nodes[_hoops_intact].visible = false
	for rid: String in _raker_jam:
		_raker_jam[rid] = maxf(float(_raker_jam[rid]), RAKER_JAM_S * 0.65)
	_auto_unlatch_next_flue()
	thermal_shock.emit(valve_id, _thermal_shocks, _hoops_intact)
	_play_sfx("boss_stagger", pos, 1.25)
	_spawn_ring(global_position + Vector3.UP * 7.0, 14.0, Palette.ICE)
	if _thermal_shocks >= THERMAL_SHOCK_SHORTCUT_REQ or unlatched_flue_count() >= 3:
		_open_core_window(true)
		return
	_set_state(State.DAMAGED, false)


func _auto_unlatch_next_flue() -> void:
	for fid: String in ["flue_0", "flue_1", "flue_2"]:
		if int(_flue_notches[fid]) < FLUE_NOTCHES_REQ:
			_flue_notches[fid] = FLUE_NOTCHES_REQ
			(_flue_dampers[fid] as Node3D).position.y = 4.2
			flue_unlatched.emit(fid, unlatched_flue_count(), 3)
			return


func _hit_raker(raker_id: String, strike_kind: String) -> void:
	if strike_kind in ["slam", "stomp", "harpoon"]:
		_raker_jam[raker_id] = RAKER_JAM_S
		_play_sfx("metal_clank", (_visual_anchors[raker_id] as Node3D).global_position, 0.7)


func _on_rearm_reset() -> void:
	_flue_notches = {"flue_0": 0, "flue_1": 0, "flue_2": 0}
	_thermal_shocks = 0
	_heat_level = 0.25
	for fid: String in _flue_dampers:
		(_flue_dampers[fid] as Node3D).position.y = 0.8


# ---- Continuous foundry dynamics (double-beat, damper ring, draught pull, raker vents) ----

func _step_toy(delta: float, ball_pos: Vector3, ball_vel: Vector3) -> void:
	# World 4 signature double-beat kiln heartbeat ([0.6, 1.0]).
	var phase := fmod(clock, DOUBLE_BEAT_PERIOD_S) / DOUBLE_BEAT_PERIOD_S
	if phase < 0.14:
		_beat_amp = 0.6 * (1.0 - phase / 0.14)
	elif phase >= 0.24 and phase < 0.44:
		_beat_amp = 1.0 * (1.0 - (phase - 0.24) / 0.20)
	else:
		_beat_amp = 0.0

	# Gentle heat decay while idle so stoking feels active.
	if state == State.IDLE and _heat_level > 0.25:
		_heat_level = maxf(0.25, _heat_level - HEAT_DECAY_S * delta)

	# Rotating Slag-Wheel Damper Ring speeds up with kiln heat.
	if _damper_ring != null:
		var omega := 0.55 + _heat_level * 1.15
		if state == State.JACKPOT_MELTDOWN:
			omega = 2.8
		_damper_angle = wrapf(_damper_angle + omega * delta, -PI, PI)
		_damper_ring.rotation.y = _damper_angle

	# Additive Flue Draught orbital boost when kiln is hot (never fights a rolling ball).
	if draught_active() and ball_pos.is_finite():
		var offset := Vector3(ball_pos.x - global_position.x, 0.0, ball_pos.z - global_position.z)
		var dist := offset.length()
		if dist >= 10.0 and dist <= DRAUGHT_RANGE_M:
			var forward := global_basis.z.normalized()
			var pull_dir := (forward + Vector3(-offset.z, 0.0, offset.x).normalized() * 0.5).normalized()
			var along := ball_vel.dot(pull_dir)
			if along >= -2.0 and along < DRAUGHT_SPEED_CAP:
				_draught_pushes += 1
				if _ctx != null and is_instance_valid(_ctx.player):
					_ctx.player.add_velocity(pull_dir * DRAUGHT_ACCEL * delta)

	# Anti-stall Cinder Raker Vents press slowed/stopped balls harder.
	for rid: String in RAKER_OFFSETS:
		if float(_raker_jam[rid]) > 0.0:
			_raker_jam[rid] = maxf(0.0, float(_raker_jam[rid]) - delta)
			continue
		if state in [State.IDLE, State.DAMAGED] and ball_pos.is_finite():
			var cd_target := RAKER_STALL_CD if _ball_stalled else RAKER_BASE_CD
			_raker_cd[rid] = float(_raker_cd[rid]) - delta
			if float(_raker_cd[rid]) <= 0.0:
				_raker_cd[rid] = cd_target
				_vent_pulses += 1
				var origin := (_visual_anchors[rid] as Node3D).global_position
				vent_pulsed.emit(rid, origin, ball_pos, _ball_stalled)
				_spawn_ring(origin, 4.0, Palette.APRICOT)
				_play_sfx("fire_whoosh", origin, 1.2 if _ball_stalled else 0.92)

	# Spinning incandescent Ingot Core.
	if _ingot_visual != null:
		var spin := 5.2 if state == State.JACKPOT_MELTDOWN else (2.4 if state == State.CORE_EXPOSED else 0.8)
		_ingot_visual.rotation.y += delta * spin


func _apply_toy_emissives(motion_scale: float) -> void:
	var heat_col := Palette.APRICOT.lerp(Palette.CUT_HOT, _heat_level)
	for emat in _eye_mats:
		_set_glow(emat, heat_col, 0.2, (0.35 + _beat_amp * 0.95 + _heat_level * 0.35) * motion_scale)
	if _seam_mat != null:
		_set_glow(_seam_mat, heat_col, 0.18, maxf(seam_glow_driver, _heat_level * 0.85) * 1.35 * motion_scale)
	if _core_mat != null:
		var core_col := Palette.CUT_HOT if state == State.JACKPOT_MELTDOWN else Palette.CUT_GOLD
		_set_glow(_core_mat, core_col, 0.35, core_glow_driver * 1.6 * motion_scale)
	if _ramp_chevron_mat != null:
		var live_ramp := state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]
		_set_glow(_ramp_chevron_mat, Palette.CUT_GOLD if live_ramp else Palette.AMBER, 0.2, (1.15 if live_ramp else 0.25) * motion_scale)
	for fid: String in _flue_mats:
		var open_f := int(_flue_notches.get(fid, 0)) >= FLUE_NOTCHES_REQ
		_set_glow(_flue_mats[fid], Palette.CUT_HOT if open_f else heat_col, 0.2, (1.2 if open_f else 0.45 + _heat_level * 0.5) * motion_scale)
	for vid: String in _valve_mats:
		var ready := _heat_level >= THERMAL_SHOCK_HEAT
		_set_glow(_valve_mats[vid], Palette.ICE if ready else Palette.TURQUOISE, 0.2, (1.3 if ready else 0.3) * motion_scale)
	for rid: String in _raker_mats:
		var jammed := float(_raker_jam.get(rid, 0.0)) > 0.0
		_set_glow(_raker_mats[rid], Palette.SLATE if jammed else Palette.APRICOT, 0.15, (0.1 if jammed else 0.75) * motion_scale)


# ---- Procedural graybox geometry (Fired-Clay Bottle Kiln / Iron Hoops / Quench Wheel) ----

func _build_rig() -> void:
	var clay := Palette.solid(Palette.BRICK, 0.0)
	var soot := Palette.solid(Palette.CHARCOAL, 0.0)
	var ash := Palette.solid(Palette.REDJAW_ASH, 0.0)
	var brass := Palette.solid(Palette.BRASS, 0.0)
	brass.metallic = float(Palette.BRASS_FINISH["metallic"])
	brass.roughness = float(Palette.BRASS_FINISH["roughness"])
	_seam_mat = Palette.solid(Palette.APRICOT, 0.0)
	_core_mat = Palette.solid(Palette.CUT_GOLD, 0.45)
	var chevron_mat := Palette.solid(Palette.AMBER, 0.3)

	_hull_root = Node3D.new()
	_hull_root.name = "KilnHull"
	add_child(_hull_root)

	# Lower Bottle Stump (stays standing after collapse blows off the upper dome!).
	var stump := Node3D.new()
	stump.name = "BottleStump"
	_hull_root.add_child(stump)
	_add_mesh(stump, "HearthPlinth", CraftGeo.bevel_cyl(10.8, 11.4, 3.0, 12), ash, Vector3(0.0, 1.5, 0.0))
	for side: float in [-1.0, 1.0]:
		_add_mesh(stump, "StumpWall_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(4.2, 6.2, 13.4), 0.16), clay, Vector3(side * 6.8, 6.1, -0.4))
		_add_mesh(stump, "EmberSeam_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(0.42, 5.4, 0.42), 0.04), _seam_mat, Vector3(side * 5.0, 6.0, 6.6))
	_add_mesh(stump, "RearMasonry", CraftGeo.bevel_box(Vector3(10.4, 6.4, 4.2), 0.16), clay, Vector3(0.0, 6.2, -5.8))

	# Overhead Kiln Arch (camera-cleared when ball rolls inside throat).
	var arch := _add_mesh(stump, "KilnArch", CraftGeo.bevel_box(Vector3(10.8, 2.8, 2.4), 0.14), clay, Vector3(0.0, 10.2, 8.2))
	_cutaway_meshes.append(arch)

	# Double-beat Kiln Eyes in the apron floor.
	_eye_mats.clear()
	for i in 4:
		var emat := Palette.solid(Palette.APRICOT, 0.35)
		_eye_mats.append(emat)
		var ang := float(i) * PI * 0.5 + PI * 0.25
		_add_mesh(stump, "KilnEye_%d" % i, CraftGeo.bevel_cyl(1.3, 1.3, 0.24, 10), emat, Vector3(cos(ang) * 13.5, 0.12, sin(ang) * 13.5))

	# Upper Tiered Bottle-Kiln Dome (blows loose on collapse).
	_bottle_dome = Node3D.new()
	_bottle_dome.name = "BottleDome"
	_hull_root.add_child(_bottle_dome)
	_add_mesh(_bottle_dome, "BellyRing", CraftGeo.bevel_cyl(7.6, 9.6, 5.2, 12), clay, Vector3(0.0, 11.8, -0.6))
	_add_mesh(_bottle_dome, "ShoulderRing", CraftGeo.bevel_cyl(4.8, 7.6, 4.6, 12), clay, Vector3(0.0, 16.5, -0.6))
	_add_mesh(_bottle_dome, "ChimneyNeck", CraftGeo.bevel_cyl(3.4, 4.6, 3.8, 12), soot, Vector3(0.0, 20.6, -0.6))

	# 3 Cast-Iron Boiler Hoops (visibly shatter on Thermal Shock).
	var hoops_root := Node3D.new()
	hoops_root.name = "BoilerHoops"
	_bottle_dome.add_child(hoops_root)
	_hoop_nodes.clear()
	var hoop_specs := [[9.8, 9.8], [8.3, 13.8], [5.9, 17.8]]
	for i in hoop_specs.size():
		var h := _add_mesh(hoops_root, "Hoop_%d" % i, CraftGeo.bevel_ring(float(hoop_specs[i][0]), 0.55, 0.42, 16),
			soot, Vector3(0.0, float(hoop_specs[i][1]), -0.6))
		_hoop_nodes.append(h)

	# Hull BossTarget.
	var hull_anchor := Node3D.new()
	hull_anchor.name = "HullAnchor"
	hull_anchor.position = Vector3(0.0, 7.5, -1.2)
	_hull_root.add_child(hull_anchor)
	_register_target("hull", "hull", hull_anchor, Vector3(16.0, 14.5, 14.0), Vector2(8.0, 7.2))

	# Rotating Slag-Wheel Damper Ring + 3 Overhead Quench-Sluice Valves (cool ice/turquoise).
	_damper_ring = Node3D.new()
	_damper_ring.name = "DamperRing"
	_damper_ring.position = Vector3(0.0, 10.6, -0.6)
	_hull_root.add_child(_damper_ring)
	_add_mesh(_damper_ring, "WheelRim", CraftGeo.bevel_ring(10.6, 0.65, 0.55, 18), brass, Vector3.ZERO)
	for i in 3:
		var vid := "valve_%d" % i
		var ang := float(i) * TAU / 3.0
		var vmat := Palette.solid(Palette.TURQUOISE, 0.35)
		_valve_mats[vid] = vmat
		var slot := Node3D.new()
		slot.name = "Quench_" + vid
		slot.position = Vector3(cos(ang) * 11.4, 0.0, sin(ang) * 11.4)
		_damper_ring.add_child(slot)
		_add_mesh(slot, "ValveTank", CraftGeo.bevel_cyl(1.6, 1.6, 3.4, 8), vmat, Vector3.ZERO)
		_add_mesh(slot, "Handwheel", CraftGeo.bevel_ring(1.9, 0.32, 0.22, 8), soot, Vector3(0.0, 1.8, 0.0))
		_register_target(vid, "valve", slot, Vector3(3.8, 4.0, 3.8), Vector2(2.0, 2.0))

	# 3 Articulated Hearth-Flue Doors + rising Chimney Damper Chevrons.
	var flues_root := Node3D.new()
	flues_root.name = "HearthFlues"
	_hull_root.add_child(flues_root)
	for fid: String in FLUE_OFFSETS:
		var base := Node3D.new()
		base.name = "Flue_" + fid
		base.position = FLUE_OFFSETS[fid]
		flues_root.add_child(base)
		var fmat := Palette.solid(Palette.APRICOT, 0.45)
		_flue_mats[fid] = fmat
		_add_mesh(base, "FlueGrate", CraftGeo.bevel_box(Vector3(3.8, 4.0, 2.6), 0.10), fmat, Vector3.ZERO)
		_add_mesh(base, "GrateFrame", CraftGeo.bevel_box(Vector3(4.2, 0.6, 2.9), 0.06), soot, Vector3(0.0, 1.8, 0.0))
		var damper := _add_mesh(base, "ChimneyDamper", CraftGeo.bevel_box(Vector3(0.85, 3.2, 0.85), 0.05), brass, Vector3(0.0, 0.8, -1.5))
		_flue_dampers[fid] = damper
		_register_target(fid, "flue", base, Vector3(4.4, 4.4, 3.2), Vector2(2.2, 2.2))

	# Twin Anti-Stall Cinder Raker Vents.
	var rakers_root := Node3D.new()
	rakers_root.name = "RakerVents"
	_hull_root.add_child(rakers_root)
	for rid: String in RAKER_OFFSETS:
		var vent := Node3D.new()
		vent.name = "Vent_" + rid
		vent.position = RAKER_OFFSETS[rid]
		rakers_root.add_child(vent)
		var rmat := Palette.solid(Palette.APRICOT, 0.4)
		_raker_mats[rid] = rmat
		_add_mesh(vent, "Nozzle", CraftGeo.bevel_cyl(1.3, 1.7, 2.8, 8), rmat, Vector3.ZERO)
		_register_target(rid, "raker", vent, Vector3(3.4, 3.2, 3.4), Vector2(1.8, 1.6))

	# Hinged Casting-Trough Ramp (flush to y = 0, zero-snag, under-ramp no-crush gated).
	_build_ramp_assembly(_hull_root, "CastingTroughHinge", soot, brass, chevron_mat)

	# White-Hot Ingot Core inside the Kiln Throat.
	var throat := Node3D.new()
	throat.name = "KilnThroat"
	_hull_root.add_child(throat)
	_core_anchor = Node3D.new()
	_core_anchor.name = "IngotCoreAnchor"
	_core_anchor.position = Vector3(0.0, INGOT_HIGH_Y, 2.0)
	throat.add_child(_core_anchor)
	_ingot_visual = Node3D.new()
	_ingot_visual.name = "IngotCoreVisual"
	_core_anchor.add_child(_ingot_visual)
	_add_mesh(_ingot_visual, "IngotBlock", CraftGeo.bevel_box(Vector3(3.4, 4.4, 3.4), 0.24), _core_mat, Vector3.ZERO)
	_add_mesh(_ingot_visual, "IngotCollar", CraftGeo.bevel_ring(2.7, 0.5, 0.28, 12), brass, Vector3.ZERO)
	_register_target(_core_part_id, "core", _core_anchor, Vector3(5.0, 5.2, 5.0), Vector2(2.6, 2.6))


# ---- Procedural AnimationPlayer clips (Idle -> Damaged -> Core Exposed -> Jackpot Meltdown + Rearm / Collapse) ----

func _build_anim_clips(lib: AnimationLibrary) -> void:
	lib.add_animation("idle", _clip_idle())
	lib.add_animation("damaged", _clip_damaged())
	lib.add_animation("core_exposed", _clip_core_exposed())
	lib.add_animation("core_exposed_loop", _clip_core_exposed_loop())
	lib.add_animation("jackpot_meltdown", _clip_jackpot_meltdown())
	lib.add_animation("rearm", _clip_rearm())
	lib.add_animation("collapse", _clip_collapse())


func _clip_idle() -> Animation:
	var a := Animation.new()
	a.length = 2.2
	a.loop_mode = Animation.LOOP_LINEAR
	_add_val_track(a, "KilnHull/BottleDome:position:y", [[0.0, 0.0], [0.55, 0.14], [1.1, 0.0], [1.65, 0.24], [2.2, 0.0]])
	_add_val_track(a, "KilnHull/CastingTroughHinge:rotation:x", [[0.0, _ramp_closed_rad], [2.2, _ramp_closed_rad]])
	_add_val_track(a, "KilnHull/KilnThroat/IngotCoreAnchor:position:y", [[0.0, INGOT_HIGH_Y], [2.2, INGOT_HIGH_Y]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.5], [1.1, 0.8], [2.2, 0.5]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.2], [2.2, 0.2]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.3], [2.2, 0.3]])
	return a


func _clip_damaged() -> Animation:
	var a := Animation.new()
	a.length = _damaged_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "KilnHull/BottleDome:rotation:z", [[0.0, 0.0], [0.15, 0.07], [0.38, -0.05], [0.65, 0.0]])
	_add_val_track(a, "KilnHull/BottleDome:position:y", [[0.0, 0.0], [0.18, 0.65], [0.65, 0.0]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.3], [0.18, 1.0], [0.65, 0.6]])
	return a


func _clip_core_exposed() -> Animation:
	var a := Animation.new()
	a.length = 1.30
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "KilnHull/CastingTroughHinge:rotation:x", [[0.0, _ramp_closed_rad], [0.38, deg_to_rad(-30.0)], [0.95, _ramp_open_rad + 0.04], [1.30, _ramp_open_rad]])
	_add_val_track(a, "KilnHull/KilnThroat/IngotCoreAnchor:position:y", [[0.0, INGOT_HIGH_Y], [0.75, INGOT_LOW_Y - 0.3], [1.30, INGOT_LOW_Y]])
	_add_val_track(a, "KilnHull/BottleDome:position:y", [[0.0, 0.0], [1.30, 1.1]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.35], [0.85, 1.0], [1.30, 1.0]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.4], [1.30, 0.95]])
	return a


func _clip_core_exposed_loop() -> Animation:
	var a := Animation.new()
	a.length = 1.6
	a.loop_mode = Animation.LOOP_LINEAR
	_add_val_track(a, "KilnHull/CastingTroughHinge:rotation:x", [[0.0, _ramp_open_rad], [1.6, _ramp_open_rad]])
	_add_val_track(a, "KilnHull/KilnThroat/IngotCoreAnchor:position:y", [[0.0, INGOT_LOW_Y], [0.8, INGOT_LOW_Y + 0.4], [1.6, INGOT_LOW_Y]])
	_add_val_track(a, "KilnHull/BottleDome:position:y", [[0.0, 1.1], [0.8, 1.35], [1.6, 1.1]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.9], [0.8, 1.1], [1.6, 0.9]])
	return a


func _clip_jackpot_meltdown() -> Animation:
	var a := Animation.new()
	a.length = _meltdown_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "KilnHull/BottleDome:position:y", [[0.0, 1.1], [0.25, 3.8], [0.85, 1.6], [2.80, 0.4]])
	_add_val_track(a, "KilnHull/BottleDome:rotation:z", [[0.0, 0.0], [0.35, 0.14], [0.95, -0.10], [2.80, 0.0]])
	_add_val_track(a, "KilnHull/CastingTroughHinge:rotation:x", [[0.0, _ramp_open_rad], [2.80, _ramp_open_rad]])
	_add_val_track(a, "KilnHull/KilnThroat/IngotCoreAnchor:position:y", [[0.0, INGOT_LOW_Y], [0.35, INGOT_LOW_Y + 3.2], [1.60, INGOT_HIGH_Y - 1.5], [2.80, INGOT_HIGH_Y]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 1.0], [0.35, 1.25], [2.80, 0.45]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.9], [0.35, 1.15], [2.80, 0.35]])
	return a


func _clip_rearm() -> Animation:
	var a := Animation.new()
	a.length = _rearm_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "KilnHull/CastingTroughHinge:rotation:x", [[0.0, _ramp_open_rad], [1.20, _ramp_closed_rad]])
	_add_val_track(a, "KilnHull/KilnThroat/IngotCoreAnchor:position:y", [[0.0, INGOT_LOW_Y], [1.20, INGOT_HIGH_Y]])
	_add_val_track(a, "KilnHull/BottleDome:position:y", [[0.0, 0.4], [1.20, 0.0]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.45], [1.20, 0.3]])
	return a


func _clip_collapse() -> Animation:
	var a := Animation.new()
	a.length = _collapse_clip_s
	a.loop_mode = Animation.LOOP_NONE
	# Bottle-kiln bursts its upper brick dome off, leaving the smoking kiln stump!
	_add_val_track(a, "KilnHull/BottleDome:position:y", [[0.0, 0.4], [0.55, 7.2], [1.80, 14.0]])
	_add_val_track(a, "KilnHull/BottleDome:rotation:x", [[0.0, 0.0], [1.80, deg_to_rad(-34.0)]])
	_add_val_track(a, "KilnHull/BottleDome:scale", [[0.0, Vector3.ONE], [1.2, Vector3.ONE * 0.65], [1.80, Vector3.ONE * 0.05]])
	_add_val_track(a, "KilnHull/CastingTroughHinge:rotation:x", [[0.0, _ramp_open_rad], [1.80, _ramp_open_rad]])
	_add_val_track(a, "KilnHull/KilnThroat/IngotCoreAnchor:position:y", [[0.0, INGOT_LOW_Y], [1.80, 3.6]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.9], [1.80, 0.12]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.9], [1.80, 0.18]])
	return a
