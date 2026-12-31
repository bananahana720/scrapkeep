extends "res://src/boss/bash_toy_base.gd"

# World 3 — The Highdraft: The Gale-Loom (Crown Anemometer No. 3).
# Chaotic Wind/Storm Machine anchored to the sky-rigging deck:
# - Counter-rotating 3-Spoke Rotor Hub carrying 3 colour+shape-distinct Spur-Gear Vanes:
#   * vane_gust  (Triangular Sailcloth Pennant): additive tangential Tailwind Slipstream ring (never slows ball; reverses on re-hit).
#   * vane_storm (Zigzag Copper Lightning Fork): charges 3 Storm Needles (faster strikes on stalled balls) + +35% next-hit bonus.
#   * vane_winch (Hexagonal Iron Mooring Reel): deploys 3 Spring-Net Sails + 3 orbiting Kite-Buoys for bonus scrap/momentum.
# - Pairwise "Cross-Draft Chemistry" combos (shifting directly between two modes within COMBO_WINDOW_S) auto-snap a Stay-Winch.
# - 3 perimeter Stay-Winches (or 2 Cross-Draft combos shortcut) unfurl the Canvas Catch-Ramp and lower the Crown Bell-Core.
# - Smashing the Crown Bell-Core triggers an Updraft Catapult Kickout (high loft + forward launch).

const MODES := ["gust", "storm", "winch"]
const STAY_OFFSETS := {
	"stay_0": Vector3(-12.6, 2.2, 8.2),
	"stay_1": Vector3(9.6, 2.2, -12.4),
	"stay_2": Vector3(12.6, 2.2, 8.2),
}
const NEEDLE_OFFSETS := [
	Vector3(-15.0, 0.0, 0.0),
	Vector3(15.0, 0.0, 0.0),
	Vector3(12.0, 0.0, 17.0),
]
const STAY_NOTCHES_REQ := 2
const COMBO_WINDOW_S := 6.0
const COMBO_SHORTCUT_REQ := 2
const TAILWIND_RING_MIN_M := 11.0
const TAILWIND_RING_MAX_M := 28.0
const TAILWIND_ACCEL := 14.0
const TAILWIND_SPEED_CAP := 28.0
const STORM_BASE_CD := 3.0
const STORM_STALL_CD := 1.65
const BELL_HIGH_Y := 11.8
const BELL_LOW_Y := 5.2

const CROSS_DRAFT_NAMES := {
	"gust>storm": "cyclone_charge",
	"storm>gust": "cyclone_charge",
	"storm>winch": "grounded_arc",
	"winch>storm": "grounded_arc",
	"winch>gust": "catapult_slingshot",
	"gust>winch": "catapult_slingshot",
}

const OBJECTIVES := {
	"loom_stays": "Break all three winches",
	"loom_vanes": "Shift the storm vanes",
	"loom_ramp": "Ride the canvas ramp",
	"loom_core": "Ring the crown bell",
	"loom_meltdown": "Ride the storm updraft",
}

signal mode_shifted(from_mode: String, to_mode: String, spin_dir: int)
signal cross_draft_combo(combo_id: String, stays_snapped: int)
signal stay_snapped(stay_id: String, snapped: int, total: int)
signal storm_strike(origin: Vector3, target: Vector3, stalled_ball: bool)

var _active_mode := "gust"
var _spin_dir := 1
var _rotor_angle := 0.0
var _buoy_angle := 0.0
var _combo_timer := 0.0
var _combo_count := 0
var _last_combo := ""
var _storm_charge_ready := false
var _storm_cd := STORM_BASE_CD
var _storm_strikes := 0
var _buoys_popped := 0
var _tailwind_pushes := 0
var _stay_notches := {"stay_0": 0, "stay_1": 0, "stay_2": 0}

var _rotor_hub: Node3D
var _bell_visual: Node3D
var _needle_ring: Node3D
var _buoy_ring: Node3D
var _stay_pins: Dictionary[String, Node3D] = {}
var _stay_lines: Dictionary[String, Node3D] = {}
var _stay_mats := {}
var _vane_mats := {}
var _needle_mats: Array[StandardMaterial3D] = []
var _sail_petals: Array[Node3D] = []

var _hull_root: Node3D
var _collapse_clip_s := 1.80
var _seam_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D


func _configure_toy() -> void:
	_toy_id = "gale_loom"
	_toy_world = 3
	_toy_label = "The Gale-Loom"
	_core_part_id = "bell_core"
	_target_prefix = "GaleLoom_"
	_anim_name = "LoomAnim"
	_sanctum_y = 3.0
	_sanctum_half_w = 5.0
	_ramp_width = 8.0
	_ramp_len = 12.0
	_ramp_hinge_z = 10.2


func _reset_toy_state() -> void:
	_active_mode = "gust"
	_spin_dir = 1
	_rotor_angle = 0.0
	_buoy_angle = 0.0
	_combo_timer = 0.0
	_combo_count = 0
	_last_combo = ""
	_storm_charge_ready = false
	_storm_cd = STORM_BASE_CD
	_storm_strikes = 0
	_buoys_popped = 0
	_tailwind_pushes = 0
	_stay_notches = {"stay_0": 0, "stay_1": 0, "stay_2": 0}
	if _rotor_hub != null:
		_rotor_hub.rotation = Vector3.ZERO
	if _buoy_ring != null:
		_buoy_ring.visible = false
	for sid: String in _stay_pins:
		_stay_pins[sid].position.y = 0.8
		_stay_lines[sid].visible = true
	for petal in _sail_petals:
		petal.rotation.x = 0.0


# ---- World 3 specific public queries ----

func snapped_stay_count() -> int:
	var n := 0
	for sid: String in _stay_notches:
		if int(_stay_notches[sid]) >= STAY_NOTCHES_REQ:
			n += 1
	return n


func cross_draft_count() -> int:
	return _combo_count


func core_exposed_offset() -> float:
	# Crown Bell lowers along Y when exposed; report vertical descent from BELL_HIGH_Y.
	return BELL_HIGH_Y - _core_anchor.position.y if _core_anchor != null else 0.0


func objective_key() -> String:
	match state:
		State.CORE_EXPOSED:
			return "loom_core" if _ramp_solid else "loom_ramp"
		State.JACKPOT_MELTDOWN:
			return "loom_meltdown"
		State.DAMAGED:
			return "loom_vanes" if _combo_count == 0 else "loom_stays"
		State.COLLAPSED:
			return ""
		_:
			return "loom_stays"


func _objective_table() -> Dictionary:
	return OBJECTIVES


func _extra_snapshot() -> Dictionary:
	return {
		"mode": _active_mode,
		"spin_dir": _spin_dir,
		"stays_snapped": snapped_stay_count(),
		"stays": _stay_notches.duplicate(),
		"combos": _combo_count,
		"last_combo": _last_combo,
		"storm_strikes": _storm_strikes,
		"buoys_popped": _buoys_popped,
		"tailwind_pushes": _tailwind_pushes,
	}


func _extra_tally() -> Dictionary:
	return {
		"mode": _active_mode,
		"stays_snapped": snapped_stay_count(),
		"combos": _combo_count,
	}


# ---- BossTarget live / plating / hit overrides ----

func _is_part_live(id: String) -> bool:
	if id == _core_part_id:
		return state == State.CORE_EXPOSED
	if id.begins_with("stay_"):
		return int(_stay_notches.get(id, 0)) < STAY_NOTCHES_REQ and state in [State.IDLE, State.DAMAGED]
	if id == "buoy_ring":
		return _active_mode == "winch" and state in [State.IDLE, State.DAMAGED]
	return true


func _part_plating(id: String, strike_kind: String) -> float:
	if id.begins_with("vane_"):
		return 0.01
	var intact := 3 - snapped_stay_count()
	var bonus := 1.0 + float(intact) * 0.16
	return _base_plating * bonus * (0.72 if strike_kind in ["arc", "harpoon"] else 1.0)


func _part_hit_mult(id: String, strike_kind: String) -> float:
	var mult := 1.35 if _storm_charge_ready else 1.0
	if id.begins_with("stay_") and strike_kind == "harpoon":
		mult *= 1.5
	return mult


func _part_tint(id: String, wanted: String) -> String:
	if id == "vane_" + _active_mode:
		return "amber"
	return wanted


func _handle_part_hit(id: String, strike_kind: String, result: Dictionary) -> void:
	if id == "vane_gust" or id == "vane_storm" or id == "vane_winch":
		_shift_mode(id.trim_prefix("vane_"))
		return
	if id.begins_with("stay_"):
		_hit_stay(id, strike_kind)
		return
	if id == "buoy_ring" and _active_mode == "winch":
		_buoys_popped += 1
		_play_sfx("lock_clunk", _buoy_ring.global_position, 1.35)
		_spawn_ring(_buoy_ring.global_position, 6.0, Palette.ARC)
		return
	if id == "needle_ring":
		_storm_charge_ready = true
		_play_sfx("metal_clank", _needle_ring.global_position, 1.2)
		return
	if state in [State.IDLE, State.DAMAGED]:
		_storm_charge_ready = false
		_posture.apply(result, _tick_index)
		_set_state(State.DAMAGED, false)
		if _posture.staggered:
			_open_core_window(false)


func _shift_mode(target_mode: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	var prev := _active_mode
	if target_mode == prev:
		_spin_dir = -_spin_dir
		mode_shifted.emit(prev, target_mode, _spin_dir)
		_play_sfx("metal_clank", _rotor_hub.global_position, 1.15)
		return
	_active_mode = target_mode
	if target_mode == "storm":
		_storm_charge_ready = true
	mode_shifted.emit(prev, target_mode, _spin_dir)
	var pair_key := "%s>%s" % [prev, target_mode]
	if _combo_timer > 0.0 and CROSS_DRAFT_NAMES.has(pair_key):
		_combo_count += 1
		_last_combo = String(CROSS_DRAFT_NAMES[pair_key])
		_auto_snap_next_stay()
		cross_draft_combo.emit(_last_combo, snapped_stay_count())
		_play_sfx("boss_stagger", global_position, 1.1 + float(_combo_count) * 0.08)
		_spawn_ring(global_position + Vector3.UP * 8.0, 12.0, Palette.COBALT)
		if _combo_count >= COMBO_SHORTCUT_REQ:
			_open_core_window(true)
			return
		_set_state(State.DAMAGED, false)
	else:
		_play_sfx("lock_clunk", _rotor_hub.global_position, 1.0)
	_combo_timer = COMBO_WINDOW_S


func _auto_snap_next_stay() -> void:
	for sid: String in ["stay_0", "stay_1", "stay_2"]:
		if int(_stay_notches[sid]) < STAY_NOTCHES_REQ:
			_stay_notches[sid] = STAY_NOTCHES_REQ
			_stay_pins[sid].position.y = 4.2
			_stay_lines[sid].visible = false
			stay_snapped.emit(sid, snapped_stay_count(), 3)
			return


func _hit_stay(stay_id: String, strike_kind: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	var gain := STAY_NOTCHES_REQ if (strike_kind == "harpoon" or _storm_charge_ready) else 1
	_storm_charge_ready = false
	var now := mini(STAY_NOTCHES_REQ, int(_stay_notches.get(stay_id, 0)) + gain)
	_stay_notches[stay_id] = now
	_stay_pins[stay_id].position.y = lerpf(0.8, 4.2, float(now) / float(STAY_NOTCHES_REQ))
	if now >= STAY_NOTCHES_REQ:
		_stay_lines[stay_id].visible = false
		var broken := snapped_stay_count()
		stay_snapped.emit(stay_id, broken, 3)
		var step_idx := clampi(broken, 0, PITCH_STEPS.size() - 1)
		_play_sfx("lock_clunk", _visual_anchors[stay_id].global_position, pow(2.0, float(PITCH_STEPS[step_idx]) / 12.0))
		_spawn_ring(_visual_anchors[stay_id].global_position, 5.0, Palette.ARC)
		if broken >= 3:
			_open_core_window(false)
			return
	_set_state(State.DAMAGED, false)


func _on_rearm_reset() -> void:
	_stay_notches = {"stay_0": 0, "stay_1": 0, "stay_2": 0}
	_combo_count = 0
	_combo_timer = 0.0
	_storm_charge_ready = false
	for sid: String in _stay_pins:
		_stay_pins[sid].position.y = 0.8
		_stay_lines[sid].visible = true


# ---- Continuous wind/storm/buoy dynamics ----

func _step_toy(delta: float, ball_pos: Vector3, ball_vel: Vector3) -> void:
	if _combo_timer > 0.0:
		_combo_timer = maxf(0.0, _combo_timer - delta)

	# Spin 3-spoke rotor hub (faster in gust & meltdown; direction flips on vane_gust re-hit).
	if _rotor_hub != null:
		var omega := 1.45 if _active_mode == "gust" else (1.1 if _active_mode == "storm" else 0.75)
		if state == State.JACKPOT_MELTDOWN:
			omega = 3.2
		_rotor_angle = wrapf(_rotor_angle + float(_spin_dir) * omega * delta, -PI, PI)
		_rotor_hub.rotation.y = _rotor_angle

	# Kite-Buoy ring orbits when in winch mode.
	if _buoy_ring != null:
		_buoy_ring.visible = _active_mode == "winch" and state in [State.IDLE, State.DAMAGED]
		if _buoy_ring.visible:
			_buoy_angle = wrapf(_buoy_angle - float(_spin_dir) * 1.3 * delta, -PI, PI)
			_buoy_ring.rotation.y = _buoy_angle

	# Gust mode: additive tangential tailwind ring (never opposes or clamps rolling momentum).
	if _active_mode == "gust" and state in [State.IDLE, State.DAMAGED] and ball_pos.is_finite():
		var offset := Vector3(ball_pos.x - global_position.x, 0.0, ball_pos.z - global_position.z)
		var dist := offset.length()
		if dist >= TAILWIND_RING_MIN_M and dist <= TAILWIND_RING_MAX_M:
			var tangent := Vector3(-offset.z, 0.0, offset.x).normalized() * float(_spin_dir)
			var along_speed := ball_vel.dot(tangent)
			if along_speed >= -2.0 and along_speed < TAILWIND_SPEED_CAP:
				_tailwind_pushes += 1
				if _ctx != null and is_instance_valid(_ctx.player):
					_ctx.player.add_velocity(hurried(ball_vel, tangent) * TAILWIND_ACCEL * delta)

	# Storm mode: perimeter needles fire faster if ball stalls (speed hysteresis).
	if _active_mode == "storm" and state in [State.IDLE, State.DAMAGED] and ball_pos.is_finite():
		var cd_target := STORM_STALL_CD if _ball_stalled else STORM_BASE_CD
		_storm_cd -= delta
		if _storm_cd <= 0.0:
			_storm_cd = cd_target
			_storm_strikes += 1
			var needle_local: Vector3 = NEEDLE_OFFSETS[_storm_strikes % NEEDLE_OFFSETS.size()]
			var origin := global_transform * (needle_local + Vector3.UP * 8.0)
			storm_strike.emit(origin, ball_pos, _ball_stalled)
			_spawn_ring(ball_pos, 4.2, Palette.COBALT)
			_play_sfx("arc_zap", origin, 1.2 if _ball_stalled else 0.95)

	# Crown bell pendulum sway.
	if _bell_visual != null:
		var sway_amp := 0.55 if state == State.JACKPOT_MELTDOWN else (0.18 if state == State.CORE_EXPOSED else 0.06)
		_bell_visual.rotation.z = sin(clock * 6.5) * sway_amp


func _apply_toy_emissives(motion_scale: float) -> void:
	for mode_name: String in MODES:
		var active_m := mode_name == _active_mode
		var col := Palette.ARC if mode_name == "gust" else (Palette.COBALT if mode_name == "storm" else Palette.LEDGER_CREAM)
		_set_glow(_vane_mats[mode_name], col, 0.22, (1.35 if active_m else 0.25) * beacon_glow_driver * motion_scale)
	for i in _needle_mats.size():
		var hot := _active_mode == "storm" and state in [State.IDLE, State.DAMAGED]
		_set_glow(_needle_mats[i], Palette.COBALT, 0.18, (1.2 if hot else 0.2) * motion_scale)
	if _seam_mat != null:
		_set_glow(_seam_mat, Palette.COBALT, 0.15, seam_glow_driver * 1.25 * motion_scale)
	if _core_mat != null:
		var core_col := Palette.CUT_GOLD if state == State.JACKPOT_MELTDOWN else Palette.LEDGER_CREAM
		_set_glow(_core_mat, core_col, 0.3, core_glow_driver * 1.55 * motion_scale)
	if _ramp_chevron_mat != null:
		var live_ramp := state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]
		_set_glow(_ramp_chevron_mat, Palette.ARC if live_ramp else Palette.COPPER, 0.2, (1.15 if live_ramp else 0.25) * motion_scale)
	for sid: String in _stay_mats:
		var done := int(_stay_notches.get(sid, 0)) >= STAY_NOTCHES_REQ
		_set_glow(_stay_mats[sid], Palette.ARC if done else Palette.LEDGER_CREAM, 0.2 if done else 0.0, (1.1 if done else 0.06) * motion_scale)


# ---- Procedural graybox geometry (Sandstone / Sailcloth / Rotor / Crown Bell) ----

func _build_rig() -> void:
	var sandstone := Palette.solid(Palette.SANDSTONE, 0.0)
	var mast_steel := Palette.solid(Palette.MAST_STEEL, 0.0)
	var canvas := Palette.solid(Palette.LEDGER_CREAM, 0.0)
	var charcoal := Palette.solid(Palette.CHARCOAL, 0.0)
	var brass := Palette.solid(Palette.BRASS, 0.0)
	brass.metallic = float(Palette.BRASS_FINISH["metallic"])
	brass.roughness = float(Palette.BRASS_FINISH["roughness"])
	_seam_mat = Palette.solid(Palette.COBALT, 0.0)
	_core_mat = Palette.solid(Palette.LEDGER_CREAM, 0.05)
	var chevron_mat := Palette.solid(Palette.COPPER, 0.3)

	_hull_root = Node3D.new()
	_hull_root.name = "LoomHull"
	add_child(_hull_root)

	# Sandstone mooring base + open steel mast tower.
	_put_mesh(_hull_root, "MesaPlinth", CraftGeo.bevel_cyl(10.4, 11.2, 3.0, 6), sandstone, Vector3(0.0, 1.5, 0.0))
	# Four masts at the corners and a canvas wall between them: the middle is the ball's way.
	for i in 4:
		var px := 6.4 if i % 2 == 0 else -6.4
		var pz := 5.4 if i < 2 else -5.4
		_put_mesh(_hull_root, "MastPillar_%d" % i, CraftGeo.bevel_cyl(1.1, 1.35, 16.5, 8), mast_steel, Vector3(px, 11.2, pz))
		_put_mesh(_hull_root, "StormSeam_%d" % i, CraftGeo.bevel_box(Vector3(0.38, 12.0, 0.38), 0.04), _seam_mat, Vector3(px * 0.9, 10.2, pz * 0.9))
	for side: float in [-1.0, 1.0]:
		_put_mesh(_hull_root, "WindWall_%s" % ("L" if side < 0.0 else "R"), CraftGeo.bevel_box(Vector3(2.0, 9.0, 14.4), 0.12), canvas, Vector3(side * 6.0, 4.5, 0.0))
	_put_mesh(_hull_root, "CrownRing", CraftGeo.bevel_ring(7.4, 0.75, 0.65, 18), brass, Vector3(0.0, 19.2, 0.0))

	# Overhead canopy arch (camera-cleared when entering bell deck).
	var arch := _add_mesh(_hull_root, "CanopyArch", CraftGeo.bevel_box(Vector3(10.8, 2.6, 2.4), 0.10), canvas, Vector3(0.0, 12.6, 8.8))
	_cutaway_meshes.append(arch)

	# 3-Petal Sailcloth Crown (opens outward in Jackpot Meltdown).
	_sail_petals.clear()
	for i in 3:
		var pivot := Node3D.new()
		pivot.name = "SailPetal_%d" % i
		var ang := float(i) * TAU / 3.0
		pivot.position = Vector3(cos(ang) * 6.4, 18.8, sin(ang) * 6.4)
		pivot.rotation.y = -ang
		_hull_root.add_child(pivot)
		_put_mesh(pivot, "SailSheet", CraftGeo.bevel_box(Vector3(1.2, 5.2, 4.4), 0.06), canvas, Vector3(1.8, 1.4, 0.0))
		_sail_petals.append(pivot)

	# Hull BossTarget.
	var hull_anchor := Node3D.new()
	hull_anchor.name = "HullAnchor"
	hull_anchor.position = Vector3(0.0, 8.0, 0.0)
	_hull_root.add_child(hull_anchor)
	_register_target("hull", "hull", hull_anchor, Vector3(14.5, 15.0, 14.5), Vector2(7.5, 7.5))

	# 3-Spoke Counter-Rotating Rotor Hub with 3 colour+shape distinct Spur-Gear Vanes.
	_rotor_hub = Node3D.new()
	_rotor_hub.name = "RotorHub"
	_rotor_hub.position = Vector3(0.0, 14.8, 0.0)
	_hull_root.add_child(_rotor_hub)
	_put_mesh(_rotor_hub, "HubDrum", CraftGeo.bevel_cyl(2.6, 2.6, 2.2, 10), brass, Vector3.ZERO)

	var vane_specs := [
		{"mode": "gust", "ang": 0.0, "col": Palette.ARC},
		{"mode": "storm", "ang": TAU / 3.0, "col": Palette.COBALT},
		{"mode": "winch", "ang": TAU * 2.0 / 3.0, "col": Palette.LEDGER_CREAM},
	]
	for spec: Dictionary in vane_specs:
		var m_name := String(spec["mode"])
		var ang := float(spec["ang"])
		var vmat := Palette.solid(spec["col"], 0.45)
		_vane_mats[m_name] = vmat
		var arm := Node3D.new()
		arm.name = "Vane_" + m_name
		arm.rotation.y = ang
		_rotor_hub.add_child(arm)
		_put_mesh(arm, "Spoke", CraftGeo.bevel_box(Vector3(0.65, 0.65, 10.5), 0.05), mast_steel, Vector3(0.0, 0.0, 5.5))
		var tip := Node3D.new()
		tip.name = "VaneTip"
		tip.position = Vector3(0.0, 0.0, 11.2)
		arm.add_child(tip)
		# Colour-independent silhouette carriers:
		if m_name == "gust":
			# Stepped triangular sail pennant.
			_put_mesh(tip, "SailWide", CraftGeo.bevel_box(Vector3(0.6, 3.8, 4.2), 0.06), vmat, Vector3(0.0, 0.0, 0.0))
			_put_mesh(tip, "SailTip", CraftGeo.bevel_box(Vector3(0.6, 2.0, 2.2), 0.05), canvas, Vector3(0.0, 0.0, 2.6))
		elif m_name == "storm":
			# Twin-prong zigzag copper lightning fork.
			_put_mesh(tip, "ForkBase", CraftGeo.bevel_box(Vector3(2.8, 1.2, 1.6), 0.06), vmat, Vector3(0.0, 0.0, -0.4))
			_put_mesh(tip, "ForkL", CraftGeo.bevel_box(Vector3(0.7, 3.8, 0.8), 0.05), vmat, Vector3(-1.2, 0.8, 1.2))
			_put_mesh(tip, "ForkR", CraftGeo.bevel_box(Vector3(0.7, 3.8, 0.8), 0.05), vmat, Vector3(1.2, 0.8, 1.2))
		else:
			# Hexagonal iron mooring reel.
			_add_mesh(tip, "ReelDrum", CraftGeo.bevel_cyl(2.2, 2.2, 2.4, 6), vmat, Vector3.ZERO).rotation.x = PI * 0.5
			_add_mesh(tip, "ReelRing", CraftGeo.bevel_ring(2.5, 0.4, 0.25, 6), charcoal, Vector3.ZERO).rotation.x = PI * 0.5
		_register_target("vane_" + m_name, "vane", tip, Vector3(3.8, 4.2, 4.4), Vector2(2.2, 2.1))

	# 3 Perimeter Stay-Winches with taut guy-wires and rising brass pins.
	var stays_root := Node3D.new()
	stays_root.name = "StayWinches"
	_hull_root.add_child(stays_root)
	for sid: String in STAY_OFFSETS:
		var base := Node3D.new()
		base.name = "Winch_" + sid
		base.position = STAY_OFFSETS[sid]
		stays_root.add_child(base)
		var smat := Palette.solid(Palette.LEDGER_CREAM, 0.05)
		_stay_mats[sid] = smat
		_put_mesh(base, "WinchSpool", CraftGeo.bevel_cyl(2.0, 2.0, 3.8, 8), smat, Vector3.ZERO)
		var pin := _add_mesh(base, "TensionPin", CraftGeo.bevel_box(Vector3(0.7, 3.4, 0.7), 0.05), brass, Vector3(0.0, 0.8, -1.6))
		_stay_pins[sid] = pin
		var to_top: Vector3 = Vector3(0.0, 18.8, 0.0) - Vector3(STAY_OFFSETS[sid])
		var wire := _add_mesh(base, "GuyWire", CraftGeo.bevel_box(Vector3(0.28, 0.28, to_top.length()), 0.03), charcoal, to_top * 0.5)
		wire.look_at_from_position(to_top * 0.5, to_top, Vector3.UP)
		_stay_lines[sid] = wire
		_register_target(sid, "stay", base, Vector3(4.2, 4.2, 4.2), Vector2(2.2, 2.1))

	# 3 Perimeter Storm Needles + orbiting Kite-Buoy ring.
	_needle_ring = Node3D.new()
	_needle_ring.name = "StormNeedles"
	_hull_root.add_child(_needle_ring)
	_needle_mats.clear()
	for i in NEEDLE_OFFSETS.size():
		var nmat := Palette.solid(Palette.COBALT, 0.25)
		_needle_mats.append(nmat)
		_put_mesh(_needle_ring, "Needle_%d" % i, CraftGeo.bevel_cyl(0.45, 0.95, 9.0, 6), nmat, NEEDLE_OFFSETS[i] + Vector3.UP * 4.5)
	_register_target("needle_ring", "needle", _needle_ring, Vector3(4.0, 9.0, 4.0), Vector2(2.4, 4.5))
	_solid_at_drawings("needle_ring", Vector3(1.6, 9.0, 1.6), NEEDLE_OFFSETS.map(func(at: Vector3) -> Vector3: return at + Vector3.UP * 4.5))

	_buoy_ring = Node3D.new()
	_buoy_ring.name = "KiteBuoys"
	_buoy_ring.position = Vector3(0.0, 3.8, 0.0)
	_buoy_ring.visible = false
	_hull_root.add_child(_buoy_ring)
	for i in 3:
		var ang := float(i) * TAU / 3.0
		_put_mesh(_buoy_ring, "Buoy_%d" % i, CraftGeo.bevel_box(Vector3(2.2, 2.2, 2.2), 0.12),
			canvas, Vector3(cos(ang) * 14.0, 0.0, sin(ang) * 14.0))
	_register_target("buoy_ring", "buoy", _buoy_ring, Vector3(4.5, 3.0, 4.5), Vector2(2.4, 1.6))
	_solid_at_drawings("buoy_ring", Vector3(2.2, 2.2, 2.2), [0.0, 1.0, 2.0].map(func(i: float) -> Vector3: return Vector3(cos(i * TAU / 3.0), 0.0, sin(i * TAU / 3.0)) * 14.0))

	# Canvas Catch-Ramp (flush to y = 0, zero-snag, under-ramp no-crush gated).
	_build_ramp_assembly(_hull_root, "CanvasRampHinge", canvas, brass, chevron_mat)

	# Suspended Crown Bell-Core lowering into the open deck during core_exposed.
	var bell_rig := Node3D.new()
	bell_rig.name = "BellRig"
	_hull_root.add_child(bell_rig)
	_core_anchor = Node3D.new()
	_core_anchor.name = "BellCoreAnchor"
	_core_anchor.position = Vector3(0.0, BELL_HIGH_Y, 2.4)
	bell_rig.add_child(_core_anchor)
	_bell_visual = Node3D.new()
	_bell_visual.name = "CrownBellVisual"
	_core_anchor.add_child(_bell_visual)
	_put_mesh(_bell_visual, "BellCrown", CraftGeo.bevel_cyl(2.6, 1.3, 4.4, 10), _core_mat, Vector3.ZERO)
	_put_mesh(_bell_visual, "BellClapper", CraftGeo.bevel_cyl(0.75, 0.75, 1.4, 8), charcoal, Vector3(0.0, -2.5, 0.0))
	_register_target(_core_part_id, "core", _core_anchor, Vector3(5.2, 5.2, 5.2), Vector2(2.7, 2.6))
	_build_lane(7.0, -7.2, 7.2, 6.0, sandstone, null)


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
	_add_val_track(a, "LoomHull:position:y", [[0.0, 0.0], [1.2, 0.16], [2.4, 0.0]])
	_add_val_track(a, "LoomHull/CanvasRampHinge:rotation:x", [[0.0, _ramp_closed_rad], [2.4, _ramp_closed_rad]])
	_add_val_track(a, "LoomHull/BellRig/BellCoreAnchor:position:y", [[0.0, BELL_HIGH_Y], [1.2, BELL_HIGH_Y + 0.35], [2.4, BELL_HIGH_Y]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.5], [1.2, 0.85], [2.4, 0.5]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.15], [2.4, 0.15]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.3], [2.4, 0.3]])
	return a


func _clip_damaged() -> Animation:
	var a := Animation.new()
	a.length = _damaged_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "LoomHull:rotation:z", [[0.0, 0.0], [0.14, -0.06], [0.38, 0.04], [0.65, 0.0]])
	_add_val_track(a, "LoomHull/BellRig/BellCoreAnchor:position:y", [[0.0, BELL_HIGH_Y], [0.22, BELL_HIGH_Y - 1.4], [0.65, BELL_HIGH_Y]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.25], [0.18, 1.0], [0.65, 0.5]])
	return a


func _clip_core_exposed() -> Animation:
	var a := Animation.new()
	a.length = 1.30
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "LoomHull/CanvasRampHinge:rotation:x", [[0.0, _ramp_closed_rad], [0.40, deg_to_rad(-28.0)], [0.95, _ramp_open_rad + 0.04], [1.30, _ramp_open_rad]])
	_add_val_track(a, "LoomHull/BellRig/BellCoreAnchor:position:y", [[0.0, BELL_HIGH_Y], [0.75, BELL_LOW_Y - 0.3], [1.30, BELL_LOW_Y]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.35], [0.9, 1.0], [1.30, 1.0]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.7], [1.30, 1.0]])
	return a


func _clip_core_exposed_loop() -> Animation:
	var a := Animation.new()
	a.length = 1.6
	a.loop_mode = Animation.LOOP_LINEAR
	_add_val_track(a, "LoomHull/CanvasRampHinge:rotation:x", [[0.0, _ramp_open_rad], [1.6, _ramp_open_rad]])
	_add_val_track(a, "LoomHull/BellRig/BellCoreAnchor:position:y", [[0.0, BELL_LOW_Y], [0.8, BELL_LOW_Y + 0.45], [1.6, BELL_LOW_Y]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.85], [0.8, 1.0], [1.6, 0.85]])
	return a


func _clip_jackpot_meltdown() -> Animation:
	var a := Animation.new()
	a.length = _meltdown_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "LoomHull:position:y", [[0.0, 0.0], [0.20, 0.6], [0.75, -0.2], [2.80, 0.0]])
	_add_val_track(a, "LoomHull/CanvasRampHinge:rotation:x", [[0.0, _ramp_open_rad], [2.80, _ramp_open_rad]])
	_add_val_track(a, "LoomHull/BellRig/BellCoreAnchor:position:y", [[0.0, BELL_LOW_Y], [0.35, BELL_LOW_Y + 2.4], [1.60, BELL_HIGH_Y - 2.0], [2.80, BELL_HIGH_Y]])
	for i in 3:
		_add_val_track(a, "LoomHull/SailPetal_%d:rotation:z" % i, [[0.0, 0.0], [0.45, -0.85], [2.2, -0.75], [2.80, 0.0]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 1.0], [0.4, 1.2], [2.80, 0.4]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.5], [0.4, 1.0], [2.80, 0.3]])
	return a


func _clip_rearm() -> Animation:
	var a := Animation.new()
	a.length = _rearm_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "LoomHull/CanvasRampHinge:rotation:x", [[0.0, _ramp_open_rad], [1.20, _ramp_closed_rad]])
	_add_val_track(a, "LoomHull/BellRig/BellCoreAnchor:position:y", [[0.0, BELL_LOW_Y], [1.20, BELL_HIGH_Y]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.4], [1.20, 0.3]])
	return a


func _clip_collapse() -> Animation:
	var a := Animation.new()
	a.length = _collapse_clip_s
	a.loop_mode = Animation.LOOP_NONE
	_add_val_track(a, "LoomHull:position:y", [[0.0, 0.0], [1.80, -2.0]])
	_add_val_track(a, "LoomHull:rotation:z", [[0.0, 0.0], [1.80, deg_to_rad(-11.0)]])
	_add_val_track(a, "LoomHull/CanvasRampHinge:rotation:x", [[0.0, _ramp_open_rad], [1.80, _ramp_open_rad]])
	_add_val_track(a, "LoomHull/BellRig/BellCoreAnchor:position:y", [[0.0, BELL_LOW_Y], [1.80, 3.6]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.9], [1.80, 0.1]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.9], [1.80, 0.1]])
	return a


# One target made of several things: it is solid where they are drawn, not in the middle between them.
func _solid_at_drawings(id: String, size: Vector3, spots: Array) -> void:
	var target := _targets[id]
	for child in target.get_children():
		if child is CollisionShape3D:
			target.remove_child(child)
			child.free()
	for at: Vector3 in spots:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = at
		target.add_child(shape)
