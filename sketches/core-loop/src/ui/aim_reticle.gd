extends Control

const SimClock := preload("res://src/core/sim_clock.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const AimStyle := preload("res://src/movement/aim_style.gd")
const Augments := preload("res://src/movement/augments.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")

const RING := 13.0
const GAUGE_RING := 24.0
const GAUGE_WIDTH := 3.0
const HARPOON_RING := 19.0
const HARPOON_WIDTH := 2.5
static var reduced_motion := false


static func reset_for_tests() -> void:
	reduced_motion = false
const DRY_SHAKE := 3.0
const DRY_SHAKE_TIME := 0.25
const SHAKE_HZ := 40.0
const BACKING_ALPHA := 0.55
const METER_GAP := float(UiTokens.GAP_M)
const METER_WIDTH := 4.0
const METER_SWEEP := TAU * 0.75
const BACK_OVER := 0.2
const LINE_OVER := 0.6
const PILOT_SHARE := 0.65
const BAND := 20.0
const INSTRUMENT_R := 10.0
const DOT_CLEAR := 4.0
const CHAMBER_R := 2.0
const HOT_R := 2.6
const CHAMBER_BACK := 1.0
const TRACK_WIDTH := 4.0
const FILL_WIDTH := 3.0
const SWEEP_WIDTH := 1.5
const NOTCH_WIDTH := 4.0
const NOTCH_EDGE := 3.0
const FULL_TICK := 4.0
const HIT_FLASH := 0.25
const KEST_APEX := 7.0
const KEST_TOP := 13.0
const KEST_HALF := 4.5
const PIP_LONG := 6.0
const PIP_WIDE := 3.5
const PIP_HIT := 1.35
const SQUARE_HALF := 3.0
const BRACKET_FLUSH := 6.5
const BRACKET_OPEN := 12.0
const BRACKET_H := 4.5
const BRACKET_SERIF := 2.0
const BRACKET_HIT := 1.4
const MARK_BACK := 2.0
const ACK_PULSE_S := 0.08
const ACK_INNER := 1.5
const ACK_OUTER := 5.5
const ACK_WIDTH := 2.0
const HIT_TICK_S := 0.09
const HIT_TICK_INNER := 6.0
const HIT_TICK_OUTER := 14.5
const HIT_TICK_KICK := 3.0
const HIT_TICK_WIDTH := 2.6
const KILL_TICK_OUTER := 18.0
const KILL_TICK_WIDTH := 3.4
const DEFLECT_PIP_S := 0.14
const DEFLECT_INNER := 14.5
const DEFLECT_HALF := 5.5
const DEFLECT_WIDTH := 2.6
const DEFLECT_KICK := 2.5
const OUTER_MECH_R := 14.8

var player
var camera: Camera3D
var gauge := 0.0
var gauge_color := Color.WHITE
var harpoon_fill := 1.0
var meter := 0.0
var meter_active := false
var meter_color := Color.WHITE
var cadence := {}
var cadence_color := Color.WHITE
var recoil := {}
var _hit_seen := []
var _hit_age := INF
var _shake_left := 0.0
var _shake_clock := 0.0
var _ack_left := 0.0
var _ack_color := Color.WHITE
var _ack_strength := 1.0
var _hit_tick_left := 0.0
var _hit_tick_kill := false
var _hit_tick_strength := 1.0
var _deflect_pip_left := 0.0
var _cover := 0.0
var _reticle_poll_accum := 0.0
var _prepared_frame := -1
var _drawn_style := {}
var _drawn_centre := Vector2.ZERO
var _sight_offset := Vector2.ZERO
var _has_drawn := false
var _d_aim_state := -1
var _d_grip := ""
var _d_warden_guarded := false
var _d_grace_frac := 0.0
var _d_pole_frac := 0.0
var _d_pole_bracing := false
var _d_hooked := false
var _d_grapple := false
var _d_harpoon_fill := 0.0
var _d_gauge := 0.0
var _d_gauge_color := Color.WHITE
var _d_meter := 0.0
var _d_meter_active := false
var _d_meter_color := Color.WHITE
var _d_cover := 0.0
var _d_view := Vector2.ZERO
var _d_cadence := []
var _d_cadence_color := Color.WHITE
var _d_recoil_bloom := 0.0
var _d_recoil_climb := 0.0
var _was_animating := false
var _anim_redraw_ms := -1000
var _redraws := 0
var horde_active := false


func setup(player_ref, camera_ref: Camera3D) -> void:
	player = player_ref
	camera = camera_ref
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if player.get("events") != null:
		player.events.line_state_changed.connect(_on_line_state)
		player.events.grapple_fired.connect(func(_anchor: Vector3): pulse(1.0, EventKinds.line_color("locked")))
		player.events.shot_fired.connect(func(_weapon: String, _from: Vector3, _to: Vector3): pulse(0.75))
		player.events.boosted.connect(func(_dir: Vector3): pulse(0.85))
		player.events.dashed.connect(func(_dir: Vector3): pulse(0.85))
		player.events.slot_cast.connect(func(_slot: String, _id: String, _at: Vector3): pulse(1.0))
		player.events.active_fired.connect(func(_id: String, _at: Vector3, _count: int): pulse(1.0))
		player.events.ultimate_started.connect(func(_id: String, _path: String, _from: Vector3, _to: Vector3, _seconds: float):
			pulse(1.15, EventKinds.role_color("live")))
		if player.events.has_signal("enemy_struck"):
			player.events.enemy_struck.connect(func(enemy: Node3D, _kind: String, force: float):
				# No tick for a hit that changes nothing: the deflect pip below is its mark.
				if not (is_instance_valid(enemy) and enemy.has_method("hit_is_futile") and enemy.hit_is_futile({})):
					trigger_hit_tick(false, clampf(0.85 + force * 0.015, 0.85, 1.3)))
		if player.events.has_signal("enemy_killed"):
			player.events.enemy_killed.connect(func(_kind: String, _at: Vector3, _scrap: int):
				trigger_hit_tick(true, 1.25))
		if player.events.has_signal("strike_deflected"):
			player.events.strike_deflected.connect(func(_enemy: Node3D, _kind: String, _punch: float, _plating: float):
				trigger_deflect_pip())


func reading() -> Dictionary:
	return player.kit.aim


func _process(delta: float) -> void:
	if player == null:
		return
	if not is_visible_in_tree():
		step(delta)
		return
	if horde_active and delta > 0.0 and _has_drawn:
		_reticle_poll_accum += delta
		if _reticle_poll_accum < 0.032:
			return
		var step_dt := _reticle_poll_accum
		_reticle_poll_accum = 0.0
		step(step_dt)
	else:
		_reticle_poll_accum = 0.0
		step(delta)
	var aim := reading()
	var view := get_viewport_rect().size
	_sight_offset = _project_sight(view * 0.5)
	var centre := _centre()
	_cover = cover(centre)
	var aim_state: int = aim.get("state", Augments.AIM_NONE)
	var grip := String(aim.get("grip", ""))
	var warden_guarded := Harpoon.warden_guarded(aim)
	var snap := Harpoon.line_snapshot(player)
	var grace_frac := Harpoon.chain_grace_fraction(snap)
	var pole_frac := Harpoon.pole_countdown_fraction(snap)
	var pole_bracing := bool(snap.get("pole_bracing", false))
	var hooked: bool = player.kit.hooked
	var grapple: bool = player.kit.on(Augments.GRAPPLE)
	if _drawn_style.is_empty() or aim_state != _d_aim_state \
			or grip != _d_grip or warden_guarded != _d_warden_guarded \
			or grace_frac != _d_grace_frac:
		_drawn_style = AimStyle.of(aim, grace_frac)
	var horde_on := horde_active
	var animating := _shake_left > 0.0 or _ack_left > 0.0 or _hit_tick_left > 0.0 or _deflect_pip_left > 0.0
	var cover_val := snappedf(_cover, 0.05)
	var harpoon_q := snappedf(harpoon_fill, 0.04)
	var gauge_q := snappedf(gauge, 0.03)
	var meter_q := snappedf(meter, 0.03)
	var grace_q := snappedf(grace_frac, 0.04)
	var pole_q := snappedf(pole_frac, 0.04)
	var cadence_now := cadence_key(cadence, _hit_age)
	var cadence_inst_diff := false
	var cadence_smooth_diff := false
	if cadence_now != _d_cadence:
		if not horde_on or _d_cadence.is_empty() or cadence_now.size() != _d_cadence.size() or cadence_now[0] != _d_cadence[0]:
			cadence_inst_diff = true
		else:
			var c_trig: String = String(cadence_now[0])
			if c_trig == "press" and cadence_now.size() >= 6:
				cadence_inst_diff = cadence_now[1] != _d_cadence[1] or cadence_now[2] != _d_cadence[2] \
					or cadence_now[3] != _d_cadence[3] or cadence_now[4] != _d_cadence[4] \
					or (cadence_now.size() > 6 and cadence_now.slice(6) != _d_cadence.slice(6))
				cadence_smooth_diff = not cadence_inst_diff and absf(float(cadence_now[5]) - float(_d_cadence[5])) >= 0.04
			elif c_trig == "tap_charge" and cadence_now.size() >= 3:
				cadence_inst_diff = cadence_now[2] != _d_cadence[2]
				cadence_smooth_diff = not cadence_inst_diff and absf(float(cadence_now[1]) - float(_d_cadence[1])) >= 0.04
			else:
				cadence_inst_diff = true
	var instant_dirty := not _has_drawn \
		or aim_state != _d_aim_state \
		or grip != _d_grip or warden_guarded != _d_warden_guarded \
		or pole_bracing != _d_pole_bracing \
		or hooked != _d_hooked or grapple != _d_grapple \
		or meter_active != _d_meter_active \
		or meter_color != _d_meter_color or gauge_color != _d_gauge_color \
		or view != _d_view or centre.round() != _drawn_centre.round() \
		or cadence_inst_diff or cadence_color != _d_cadence_color
	var recoil_bloom_q := snappedf(float(recoil.get("bloom_deg", 0.0)), 0.08) if not reduced_motion else 0.0
	var recoil_climb_q := snappedf(float(recoil.get("climb_deg", 0.0)), 0.08) if not reduced_motion else 0.0
	var smooth_dirty := grace_q != _d_grace_frac or pole_q != _d_pole_frac \
		or harpoon_q != _d_harpoon_fill or gauge_q != _d_gauge \
		or meter_q != _d_meter \
		or cover_val != _d_cover or cadence_smooth_diff \
		or recoil_bloom_q != _d_recoil_bloom or recoil_climb_q != _d_recoil_climb
	var now_ms := SimClock.display_msec()
	var gap_ms := 48 if horde_on else 32
	var smooth_due := (animating and (not horde_on or now_ms - _anim_redraw_ms >= gap_ms)) or (smooth_dirty and (not horde_on or now_ms - _anim_redraw_ms >= gap_ms))
	var anim_due := (not animating and _was_animating) or smooth_due
	var dirty := instant_dirty or anim_due
	if dirty:
		if smooth_dirty or animating:
			_anim_redraw_ms = now_ms
		_has_drawn = true
		_d_aim_state = aim_state
		_d_grip = grip
		_d_warden_guarded = warden_guarded
		_d_grace_frac = grace_q
		_d_pole_frac = pole_q
		_d_pole_bracing = pole_bracing
		_d_hooked = hooked
		_d_grapple = grapple
		_d_harpoon_fill = harpoon_q
		_d_gauge = gauge_q
		_d_gauge_color = gauge_color
		_d_meter = meter_q
		_d_meter_active = meter_active
		_d_meter_color = meter_color
		_d_cover = cover_val
		_d_view = view
		_d_cadence = cadence_now
		_d_cadence_color = cadence_color
		_d_recoil_bloom = recoil_bloom_q
		_d_recoil_climb = recoil_climb_q
		_redraws += 1
		queue_redraw()
	_drawn_centre = centre
	_prepared_frame = Engine.get_process_frames()
	_was_animating = animating


# The rolling lens can sit to one side of the shot. Project the unaided ray
# at its first hit so a nearby wall and a distant target both line up.
func _project_sight(middle: Vector2) -> Vector2:
	var sight := ChaseCamera.sight_view(camera)
	if sight == camera or not camera.is_inside_tree():
		return Vector2.ZERO
	var forward := -sight.global_basis.z
	if forward.cross(sight.global_position - camera.global_position).length_squared() < 0.000004:
		return Vector2.ZERO
	var space := sight.get_world_3d().direct_space_state
	var point: Vector3 = Hitscan.aim(space, sight.global_position, forward, player.shown_position(), Augments.AIM_CAST)["point"]
	return Vector2.ZERO if camera.is_position_behind(point) else camera.unproject_position(point) - middle


func _centre() -> Vector2:
	return get_viewport_rect().size * 0.5 + _sight_offset + shake_offset()


func step(delta: float) -> void:
	_shake_left = maxf(0.0, _shake_left - delta)
	_shake_clock += delta
	_ack_left = maxf(0.0, _ack_left - delta)
	_hit_tick_left = maxf(0.0, _hit_tick_left - delta)
	if _hit_tick_left <= 0.0:
		_hit_tick_kill = false
	_deflect_pip_left = maxf(0.0, _deflect_pip_left - delta)
	harpoon_fill = harpoon_readiness()
	var hit := cadence_hit(cadence)
	if hit.is_empty():
		_hit_seen = []
		_hit_age = INF
	elif hit != _hit_seen:
		_hit_seen = hit
		_hit_age = 0.0
	else:
		_hit_age += delta


static func meter_radius() -> float:
	return GAUGE_RING + METER_GAP


static func meter_span(fill: float) -> Vector2:
	var start := PI * 0.5 + (TAU - METER_SWEEP) * 0.5
	return Vector2(start, start + METER_SWEEP * clampf(fill, 0.0, 1.0))


static func meter_fill_color(class_color: Color) -> Color:
	if Color(class_color, 1.0).is_equal_approx(EventKinds.role_color("live")):
		return EventKinds.role_color("neutral").lightened(0.25)
	return class_color


static func over_pilot(apart: float, pilot_px: float) -> float:
	if pilot_px <= 0.0:
		return 0.0
	return smoothstep(0.0, 1.0, (pilot_px + RING + BAND - apart) / BAND)


func cover(centre: Vector2) -> float:
	if not is_instance_valid(camera) or not player.has_method("shown_position"):
		return 0.0
	var at: Vector3 = player.shown_position()
	if camera.is_position_behind(at):
		return 0.0
	var ball := camera.unproject_position(at)
	var edge := camera.unproject_position(at + camera.global_basis.x * Tuning.RADIUS * PILOT_SHARE)
	return over_pilot(centre.distance_to(ball), ball.distance_to(edge))


func _on_line_state(state: String, _target: Node3D, _at: Vector3, cause: String) -> void:
	if state == "dry_fire" and cause != "home":
		_shake_left = DRY_SHAKE_TIME
		_shake_clock = 0.0


func pulse(strength := 1.0, color := Color.TRANSPARENT) -> void:
	_ack_left = ACK_PULSE_S
	_ack_strength = clampf(strength, 0.25, 1.5)
	_ack_color = color if color.a > 0.0 else EventKinds.role_color("neutral")


func ack_fraction() -> float:
	return clampf(_ack_left / ACK_PULSE_S, 0.0, 1.0)


func trigger_hit_tick(kill := false, strength := 1.0) -> void:
	_hit_tick_left = HIT_TICK_S
	_hit_tick_kill = _hit_tick_kill or kill
	_hit_tick_strength = clampf(strength, 0.6, 1.5)


func trigger_deflect_pip() -> void:
	_deflect_pip_left = DEFLECT_PIP_S


func hit_tick_fraction() -> float:
	return clampf(_hit_tick_left / HIT_TICK_S, 0.0, 1.0)


func hit_tick_is_kill() -> bool:
	return _hit_tick_left > 0.0 and _hit_tick_kill


func deflect_pip_fraction() -> float:
	return clampf(_deflect_pip_left / DEFLECT_PIP_S, 0.0, 1.0)


func harpoon_readiness() -> float:
	var total: float = player.tuning.harpoon_rewind() if player.get("tuning") != null else 0.0
	if total <= 0.0:
		return 1.0
	return clampf(1.0 - player.kit.rewind_left / total, 0.0, 1.0)


func rect() -> Rect2:
	if not is_visible_in_tree():
		return Rect2()
	var centre := _centre()
	var r := GAUGE_RING + METER_GAP + METER_WIDTH
	return Rect2(centre - Vector2(r, r), Vector2(r, r) * 2.0)


func shake_offset() -> Vector2:
	if reduced_motion or _shake_left <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(_shake_clock * TAU * SHAKE_HZ) * DRY_SHAKE, 0.0)


func drawn_style() -> Dictionary:
	return _drawn_style.duplicate()


func redraw_count() -> int:
	return _redraws


func _draw() -> void:
	if player == null:
		return
	var aim := reading()
	var snap := Harpoon.line_snapshot(player)
	var grace_frac := Harpoon.chain_grace_fraction(snap)
	var grip := String(aim.get("grip", ""))
	var warden_guarded := Harpoon.warden_guarded(aim)
	var style: Dictionary
	var centre: Vector2
	if _prepared_frame == Engine.get_process_frames() and not _drawn_style.is_empty() \
			and int(aim.get("state", Augments.AIM_NONE)) == _d_aim_state \
			and grip == _d_grip and warden_guarded == _d_warden_guarded \
			and grace_frac == _d_grace_frac:
		style = _drawn_style
		centre = _drawn_centre
	else:
		style = AimStyle.of(aim, grace_frac)
		centre = _centre()
		_cover = cover(centre)
	var color: Color = style["color"]
	var ink := _back(UiDraw.OUTLINE)
	# A ring round the crosshair only while the launcher refills; a ready one needs none.
	if player.kit.on(Augments.GRAPPLE) and snappedf(harpoon_fill, 0.04) < 1.0:
		var ready := EventKinds.line_color("locked")
		draw_arc(centre, HARPOON_RING, 0.0, TAU, 24, ink, HARPOON_WIDTH + 2.4, false)
		draw_arc(centre, HARPOON_RING, 0.0, TAU, 24, _back(Color(ready, 0.28)), HARPOON_WIDTH, false)
		draw_arc(centre, HARPOON_RING, -PI * 0.5, -PI * 0.5 + TAU * harpoon_fill, 24, _thin(ready), HARPOON_WIDTH, false)
	if gauge > 0.0:
		draw_arc(centre, GAUGE_RING, 0.0, TAU, 24, ink, GAUGE_WIDTH + UiTokens.EDGE + 1.0, false)
		draw_arc(centre, GAUGE_RING, -PI * 0.5, -PI * 0.5 + TAU * clampf(gauge, 0.0, 1.0), 24, _thin(gauge_color),
			GAUGE_WIDTH + (1.5 if gauge >= 1.0 else 0.0), false)
	# How long the big one still runs. Whether it is ready stands with the other tools, beside the gauge.
	if meter_active and meter > 0.0:
		var whole := meter_span(1.0)
		var left := meter_span(meter)
		draw_arc(centre, meter_radius(), whole.x, whole.y, 48, _back(Color(UiTokens.INK, BACKING_ALPHA)), METER_WIDTH + 2.0)
		draw_arc(centre, meter_radius(), left.x, left.y, 48, _thin(meter_color), METER_WIDTH)
	# What the hook will take wears the ring itself. Here is only where the aim points.
	draw_circle(centre, 4.2, ink)
	draw_circle(centre, 2.5, color)
	_draw_cadence(centre)
	_draw_recoil_brackets(centre)


func _draw_recoil_brackets(centre: Vector2) -> void:
	if reduced_motion or recoil.is_empty():
		return
	var bloom_deg := float(recoil.get("bloom_deg", 0.0))
	var climb_deg := float(recoil.get("climb_deg", 0.0))
	if bloom_deg <= 0.05 and climb_deg <= 0.05:
		return
	var bloom_px := clampf(bloom_deg * 3.2, 0.0, 18.0)
	var climb_px := clampf(climb_deg * 2.1, 0.0, 14.0)
	var r := RING + 3.0 + bloom_px
	var lift := Vector2(0.0, -climb_px)
	var ink := _back(Color(UiDraw.OUTLINE, UiDraw.OUTLINE.a * 0.72))
	var col := _thin(Color(EventKinds.role_color("neutral"), 0.78))
	for i in 4:
		var ang := PI * 0.25 + PI * 0.5 * float(i)
		var d := Vector2.from_angle(ang)
		var p0 := centre + lift + d * r
		var p1 := centre + lift + d * (r + 3.8)
		draw_line(p0, p1, ink, 3.2)
		draw_line(p0, p1, col, 1.5)


# Crossed bars on the crosshair: the thing under it is shut to you right now.
func _draw_shut(centre: Vector2, style: Dictionary, ink: Color, color: Color) -> void:
	if String(style.get("carrier_shape", "")) != "ward_x":
		return
	var c := _thin(color)
	var d := RING * 0.55
	for way: float in [-1.0, 1.0]:
		draw_line(centre + Vector2(-d, -d * way), centre + Vector2(d, d * way), ink, 5.4, true)
		draw_line(centre + Vector2(-d, -d * way), centre + Vector2(d, d * way), c, 2.8, true)


# The height a word sits at: under the ring, over it if the ball is under, else nowhere.
# The cross already says guarded, so the word is the part that gives way.
static func word_mid(centre: Vector2, high: float, wide: float, ball: Rect2) -> float:
	for mid: float in [centre.y + RING + 18.0, centre.y - RING - 18.0]:
		if not Rect2(centre.x - wide * 0.5, mid - high * 0.5, wide, high).intersects(ball):
			return mid
	return INF


func _ball_on_screen() -> Rect2:
	if player == null or camera == null or camera.is_position_behind(player.shown_position()):
		return Rect2()
	var at: Vector3 = player.shown_position()
	var centre := camera.unproject_position(at)
	var half := centre.distance_to(camera.unproject_position(at + camera.global_basis.x * Tuning.RADIUS))
	return Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)


func _draw_hit_tick(centre: Vector2) -> void:
	if _hit_tick_left <= 0.0:
		return
	var frac := hit_tick_fraction()
	var kick := 0.0 if reduced_motion else (1.0 - frac) * HIT_TICK_KICK * _hit_tick_strength
	var inner := HIT_TICK_INNER + kick
	var outer := (KILL_TICK_OUTER if _hit_tick_kill else HIT_TICK_OUTER) + kick
	var width := (KILL_TICK_WIDTH if _hit_tick_kill else HIT_TICK_WIDTH) * (0.65 + 0.35 * frac)
	var ink := _back(Color(UiTokens.INK, BACKING_ALPHA * 1.45 * frac))
	var tone := EventKinds.color("enemy_struck") if _hit_tick_kill else EventKinds.role_color("neutral")
	var col := _thin(Color(tone, 0.95 * frac))
	for i in 4:
		var dir := Vector2.from_angle(PI * 0.25 + PI * 0.5 * float(i))
		draw_line(centre + dir * (inner - 0.6), centre + dir * (outer + 0.8), ink, width + 2.2)
		draw_line(centre + dir * inner, centre + dir * outer, col, width)


func _draw_deflect_pip(centre: Vector2) -> void:
	if _deflect_pip_left <= 0.0:
		return
	var frac := deflect_pip_fraction()
	var kick := 0.0 if reduced_motion else (1.0 - frac) * DEFLECT_KICK
	var x := DEFLECT_INNER + kick
	var h := DEFLECT_HALF
	var ink := _back(Color(UiTokens.INK, BACKING_ALPHA * 1.45 * frac))
	var col := _thin(Color(EventKinds.color("strike_deflected"), 0.92 * frac))
	var width := DEFLECT_WIDTH * (0.65 + 0.35 * frac)
	for side in [-1.0, 1.0]:
		var pts := PackedVector2Array([
			centre + Vector2(side * (x + 2.5), -h),
			centre + Vector2(side * x, 0.0),
			centre + Vector2(side * (x + 2.5), h),
		])
		draw_polyline(pts, ink, width + 2.2)
		draw_polyline(pts, col, width)


func _draw_ack(centre: Vector2) -> void:
	if _ack_left <= 0.0:
		return
	var frac := ack_fraction()
	var expand := 0.0 if reduced_motion else (1.0 - frac) * 3.0 * _ack_strength
	var inner := RING + ACK_INNER + expand
	var outer := RING + ACK_OUTER + expand
	var c := _thin(Color(_ack_color, 0.88 * frac))
	var ink := _back(Color(UiDraw.OUTLINE, UiDraw.OUTLINE.a * frac))
	var width := ACK_WIDTH * (0.5 + 0.5 * frac)
	for i in 4:
		var dir := Vector2.from_angle(PI * 0.25 + PI * 0.5 * float(i))
		draw_line(centre + dir * (inner - 0.5), centre + dir * (outer + 0.6), ink, width + 2.0)
		draw_line(centre + dir * inner, centre + dir * outer, c, width)


func _thin(c: Color) -> Color:
	return Color(c, c.a * lerpf(1.0, LINE_OVER, _cover))


func _back(c: Color) -> Color:
	return Color(c, c.a * lerpf(1.0, BACK_OVER, _cover))


static func cadence_key(snap: Dictionary, hit_age := 0.0) -> Array:
	var mech := bool(snap.get("mechanical_mode", false))
	var base: Array = []
	match String(snap.get("trigger", "")):
		"press":
			if int(snap.get("mag", 0)) <= 0:
				return []
			base = ["press", int(snap["mag"]), int(snap.get("chamber", 0)), int(snap.get("hot", 0)),
				bool(snap.get("reloading", false)), float(snap.get("reload", 0.0)), String(snap.get("window", "")),
				snap.get("window_range", Vector2.ZERO), float(snap.get("reload_s", 0.0))]
		"tap_charge":
			base = ["tap_charge", float(snap.get("charge", 0.0)), bool(snap.get("charging", false))]
		"lob_snap":
			base = ["lob_snap", _kest_reading(snap, hit_age)]
		"beats":
			base = ["beats"] + _tarn_reading(snap)
		"stamp":
			base = ["stamp", _tally_reading(snap, hit_age)]
		"lock":
			base = ["lock"] + _cannon_reading(snap)
		"hold_auto":
			if mech and String(snap.get("mechanic_kind", "")) == "phase_snap":
				return ["phase_snap", _patch_reading(snap, hit_age),
					snappedf(float(snap.get("phase_gap", 0.0)), 0.05),
					int(snap.get("combo_count", 0)),
					bool(snap.get("fault_active", false)),
					String(snap.get("vent_state", ""))]
			return []
		_:
			return []
	if not mech:
		return base
	base.append_array([
		bool(snap.get("fault_active", false)),
		snappedf(float(snap.get("fault_frac", 0.0)), 0.05),
		String(snap.get("vent_state", "")),
		String(snap.get("rhythm_state", "")),
		snappedf(float(snap.get("heat", 0.0)), 0.05),
		String(snap.get("overcharge_state", "")),
		int(snap.get("primed_stacks", 0)),
		bool(snap.get("primer_hot", false)),
		bool(snap.get("airburst_ready", false)),
		bool(snap.get("piston_latched", false)),
		int(snap.get("combo_count", 0)),
	])
	return base


static func cadence_hit(snap: Dictionary) -> Array:
	match String(snap.get("trigger", "")):
		"lob_snap":
			if String(snap.get("window", "")) == "hit":
				return ["lob_snap", int(snap.get("snap_token", 0))]
		"stamp":
			if int(snap.get("stamp_streak", 0)) > 0:
				return ["stamp", int(snap["stamp_streak"])]
		"hold_auto":
			if bool(snap.get("mechanical_mode", false)) and String(snap.get("mechanic_kind", "")) == "phase_snap":
				if String(snap.get("last_shot", "")) in ["phase_snap", "short_circuit"]:
					return ["phase_snap", int(snap.get("mech_event_seq", 0)), int(snap.get("combo_count", 0))]
	return []


static func cadence_marks(snap: Dictionary, class_color: Color, hit_age := 0.0) -> Array:
	var mech := bool(snap.get("mechanical_mode", false))
	var marks: Array = []
	match String(snap.get("trigger", "")):
		"press":
			marks = _rivet_marks(snap, class_color) if int(snap.get("mag", 0)) > 0 else []
		"tap_charge":
			marks = _sable_marks(snap, class_color)
		"lob_snap":
			marks = _kest_marks(_kest_reading(snap, hit_age), class_color)
		"beats":
			marks = _tarn_marks(_tarn_reading(snap), class_color)
		"stamp":
			marks = _tally_marks(_tally_reading(snap, hit_age), class_color)
		"lock":
			marks = _cannon_marks(_cannon_reading(snap), class_color)
		"hold_auto":
			if mech and String(snap.get("mechanic_kind", "")) == "phase_snap":
				return _patch_marks(snap, class_color, hit_age)
			return []
		_:
			return []
	if mech:
		marks.append_array(_mechanical_overlay_marks(snap, class_color))
	return marks


static func _patch_reading(snap: Dictionary, hit_age: float) -> String:
	var rhythm := String(snap.get("rhythm_state", "idle"))
	var vent := String(snap.get("vent_state", "idle"))
	if rhythm == "open":
		return "open"
	if rhythm == "hit" or (String(snap.get("last_shot", "")) in ["phase_snap", "short_circuit"] and hit_age < HIT_FLASH):
		return "hit"
	if vent == "hit" or rhythm == "spent":
		return "vent"
	return "rest"


static func _patch_marks(snap: Dictionary, class_color: Color, hit_age := 0.0) -> Array:
	var reading := _patch_reading(snap, hit_age)
	var gap := clampf(float(snap.get("phase_gap", 0.0)), 0.0, 1.0)
	var ink := Color(UiTokens.INK, BACKING_ALPHA)
	var bone := EventKinds.role_color("neutral")
	var pilot := meter_fill_color(class_color)
	var marks: Array = []
	var jaw_x := lerpf(7.8, 13.4, gap)
	var jaw_col := EventKinds.role_color("live") if reading == "open" else (pilot if reading == "hit" else (EventKinds.role_color("slate") if reading == "vent" else Color(bone, 0.78)))
	var jaw_w := 2.4 if reading in ["open", "hit"] else 1.6
	for side: float in [-1.0, 1.0]:
		var x: float = side * jaw_x
		var pts := PackedVector2Array([
			Vector2(x + side * 2.8, -4.5),
			Vector2(x, 0.0),
			Vector2(x + side * 2.8, 4.5),
		])
		marks.append({"shape": "poly", "role": "jaw_back", "layer": "back", "points": pts, "closed": false, "width": jaw_w + MARK_BACK, "color": ink})
		marks.append({"shape": "poly", "role": "jaw_" + reading, "layer": "line", "points": pts, "closed": false, "width": jaw_w, "color": jaw_col})
	var bridge_y := INSTRUMENT_R
	var b0 := Vector2(-5.2, bridge_y)
	var b1 := Vector2(5.2, bridge_y)
	marks.append({"shape": "line", "role": "bridge_back", "layer": "back", "from": b0 - Vector2(1.0, 0.0), "to": b1 + Vector2(1.0, 0.0), "width": 4.4, "color": ink})
	match reading:
		"open":
			marks.append({"shape": "line", "role": "bridge_open", "layer": "line", "from": b0, "to": b1, "width": 2.6, "color": EventKinds.role_color("live")})
		"hit":
			marks.append({"shape": "line", "role": "splice_hit", "layer": "line", "from": b0, "to": b1, "width": 2.8, "color": pilot})
		"vent":
			marks.append({"shape": "line", "role": "bridge_vent", "layer": "line", "from": b0, "to": b1, "width": 2.0, "color": EventKinds.role_color("slate")})
		_:
			marks.append({"shape": "line", "role": "bridge_rest", "layer": "line", "from": b0, "to": b1, "width": 1.4, "color": Color(bone, 0.65)})
	var combo_max := maxi(1, int(snap.get("combo_max", 3)))
	var combo := clampi(int(snap.get("combo_count", 0)), 0, combo_max)
	for i in combo_max:
		var ang := PI * 0.5 + (float(i) - float(combo_max - 1) * 0.5) * 0.34
		var at := Vector2.from_angle(ang) * OUTER_MECH_R
		marks.append({"shape": "disc", "role": "splice_pip_back", "layer": "back", "at": at, "r": 2.6, "color": ink})
		if i < combo:
			marks.append({"shape": "disc", "role": "splice_pip_lit", "layer": "line", "at": at, "r": 1.8, "color": pilot})
		else:
			marks.append({"shape": "ring", "role": "splice_pip_idle", "layer": "line", "at": at, "r": 1.6, "width": 1.0, "color": Color(bone, 0.55)})
	return marks


static func _mechanical_overlay_marks(snap: Dictionary, class_color: Color) -> Array:
	var marks: Array = []
	var ink := Color(UiTokens.INK, BACKING_ALPHA)
	var bone := EventKinds.role_color("neutral")
	var pilot := meter_fill_color(class_color)
	var r := OUTER_MECH_R
	var kind := String(snap.get("mechanic_kind", "legacy"))
	var fault := bool(snap.get("fault_active", false))
	var vent_state := String(snap.get("vent_state", "idle"))
	var rhythm_state := String(snap.get("rhythm_state", "idle"))
	if fault:
		var a0 := PI * 0.22
		var a1 := PI * 0.78
		var span := a1 - a0
		marks.append({"shape": "arc", "role": "fault_track", "layer": "back", "r": r, "from": a0, "to": a1, "width": 4.2, "color": ink})
		var vent_s := maxf(0.001, float(snap.get("vent_s", 1.0)))
		var vrange: Vector2 = snap.get("vent_range", Vector2.ZERO)
		if vrange.y > vrange.x:
			var va := a0 + span * clampf(vrange.x / vent_s, 0.0, 1.0)
			var vb := a0 + span * clampf(vrange.y / vent_s, 0.0, 1.0)
			var vcol := EventKinds.role_color("live") if vent_state == "open" else (EventKinds.role_color("slate") if vent_state == "spent" else Color(bone, 0.65))
			var vrole := "vent_notch_open" if vent_state == "open" else ("vent_notch_spent" if vent_state == "spent" else "vent_notch_wait")
			marks.append({"shape": "arc", "role": vrole, "layer": "line", "r": r, "from": va, "to": vb, "width": 3.4 if vent_state == "open" else 2.0, "color": vcol})
			for edge: float in [va, vb]:
				var d := Vector2.from_angle(edge)
				marks.append({"shape": "line", "role": "vent_edge", "layer": "line", "from": d * (r - 2.6), "to": d * (r + 2.6), "width": 1.4, "color": vcol})
		var progress := clampf(1.0 - float(snap.get("fault_frac", 0.0)), 0.0, 1.0)
		var sweep_to := a0 + span * progress
		if sweep_to > a0 + 0.01:
			marks.append({"shape": "arc", "role": "fault_sweep", "layer": "line", "r": r, "from": a0, "to": sweep_to, "width": 1.8, "color": EventKinds.role_color("hazard")})
		var head := Vector2.from_angle(sweep_to)
		marks.append({"shape": "line", "role": "fault_head", "layer": "line", "from": head * (r - 2.8), "to": head * (r + 2.8), "width": 2.0, "color": bone})
		return marks
	var heat := clampf(float(snap.get("heat", 0.0)), 0.0, 1.0)
	if heat > 0.03 and kind in ["iron_heat", "breech_cycle"]:
		var h0 := -PI * 0.24
		var h1 := PI * 0.24
		var hspan := h1 - h0
		marks.append({"shape": "arc", "role": "heat_track", "layer": "back", "r": r, "from": h0, "to": h1, "width": 3.6, "color": ink})
		var seam: Vector2 = snap.get("heat_seam_range", Vector2(0.55, 0.85))
		for s_val: float in [seam.x, seam.y]:
			var sd := Vector2.from_angle(h0 + hspan * clampf(s_val, 0.0, 1.0))
			marks.append({"shape": "line", "role": "heat_seam_tick", "layer": "line", "from": sd * (r - 2.0), "to": sd * (r + 2.0), "width": 1.2, "color": Color(bone, 0.72)})
		var hzone := String(snap.get("heat_zone", "cool"))
		var hcol := EventKinds.role_color("hazard") if (hzone == "fault" or hzone == "hot") else (pilot if hzone == "seam" else Color(bone, 0.78))
		marks.append({"shape": "arc", "role": "heat_fill", "layer": "line", "r": r, "from": h0, "to": h0 + hspan * heat, "width": 2.0, "color": hcol})
	match kind:
		"coil_peak":
			var stacks := clampi(int(snap.get("primed_stacks", 0)), 0, 3)
			for i in stacks:
				var ang := PI * 0.65 + float(i) * 0.26
				var at := Vector2.from_angle(ang) * r
				marks.append({"shape": "disc", "role": "prime_back", "layer": "back", "at": at, "r": 2.6, "color": ink})
				marks.append({"shape": "disc", "role": "prime_pip", "layer": "line", "at": at, "r": 1.8, "color": pilot})
			if String(snap.get("overcharge_state", "")) == "peak":
				var chev := PackedVector2Array([Vector2(-4.0, -(r + 1.5)), Vector2(0.0, -(r - 2.0)), Vector2(4.0, -(r + 1.5))])
				marks.append({"shape": "poly", "role": "peak_back", "layer": "back", "points": chev, "closed": false, "width": 4.2, "color": ink})
				marks.append({"shape": "poly", "role": "peak_tick", "layer": "line", "points": chev, "closed": false, "width": 2.2, "color": EventKinds.role_color("live")})
		"primer_skim":
			var hot := bool(snap.get("primer_hot", false)) or bool(snap.get("airburst_ready", false))
			if hot:
				for side: float in [-1.0, 1.0]:
					var w0 := Vector2(side * r, -3.5)
					var w1 := Vector2(side * (r + 3.2), 0.0)
					var w2 := Vector2(side * r, 3.5)
					var pts := PackedVector2Array([w0, w1, w2])
					marks.append({"shape": "poly", "role": "primer_wing_back", "layer": "back", "points": pts, "closed": false, "width": 4.0, "color": ink})
					marks.append({"shape": "poly", "role": "primer_hot_wing", "layer": "line", "points": pts, "closed": false, "width": 2.2, "color": EventKinds.role_color("live")})
		"piston_latch":
			if bool(snap.get("piston_latched", false)):
				for side: float in [-1.0, 1.0]:
					var p0 := Vector2(side * (r - 1.5), -2.5)
					var p1 := Vector2(side * (r + 1.5), -2.5)
					marks.append({"shape": "line", "role": "latch_tick", "layer": "line", "from": p0, "to": p1, "width": 2.2, "color": pilot})
			if rhythm_state == "open":
				var vpts := PackedVector2Array([Vector2(-4.2, r - 1.2), Vector2(0.0, r + 2.6), Vector2(4.2, r - 1.2)])
				marks.append({"shape": "poly", "role": "return_vent_back", "layer": "back", "points": vpts, "closed": false, "width": 4.0, "color": ink})
				marks.append({"shape": "poly", "role": "return_vent_open", "layer": "line", "points": vpts, "closed": false, "width": 2.2, "color": EventKinds.role_color("live")})
		"escapement_snap":
			var cmax := maxi(1, int(snap.get("combo_max", 4)))
			var cnt := clampi(int(snap.get("combo_count", 0)), 0, cmax)
			if cnt > 0:
				for i in cmax:
					var x := (float(i) - float(cmax - 1) * 0.5) * 4.4
					var at := Vector2(x, r)
					marks.append({"shape": "disc", "role": "audit_pip_back", "layer": "back", "at": at, "r": 2.2, "color": ink})
					if i < cnt:
						marks.append({"shape": "disc", "role": "audit_pip_lit", "layer": "line", "at": at, "r": 1.5, "color": pilot})
					else:
						marks.append({"shape": "ring", "role": "audit_pip_idle", "layer": "line", "at": at, "r": 1.4, "width": 1.0, "color": Color(bone, 0.55)})
		"breech_cycle":
			if rhythm_state == "open":
				for side: float in [-1.0, 1.0]:
					var x := side * (r + 1.0)
					marks.append({"shape": "line", "role": "breech_cycle_back", "layer": "back", "from": Vector2(x, -4.0), "to": Vector2(x, 4.0), "width": 4.2, "color": ink})
					marks.append({"shape": "line", "role": "breech_cycle_open", "layer": "line", "from": Vector2(x, -3.5), "to": Vector2(x, 3.5), "width": 2.2, "color": EventKinds.role_color("live")})
	return marks


static func _rivet_marks(snap: Dictionary, class_color: Color) -> Array:
	var marks: Array = []
	var bone := EventKinds.role_color("neutral")
	var ink := Color(UiTokens.INK, BACKING_ALPHA)
	var r := INSTRUMENT_R
	if bool(snap.get("reloading", false)):
		marks.append({"shape": "arc", "role": "track", "layer": "back", "r": r, "from": 0.0, "to": TAU, "width": TRACK_WIDTH, "color": ink})
		var reload_s := float(snap.get("reload_s", 0.0))
		var window: Vector2 = snap.get("window_range", Vector2.ZERO)
		var state := String(snap.get("window", ""))
		if reload_s > 0.0 and window.y > window.x and state != "idle":
			var a := -PI * 0.5 + TAU * clampf(window.x / reload_s, 0.0, 1.0)
			var b := -PI * 0.5 + TAU * clampf(window.y / reload_s, 0.0, 1.0)
			match state:
				"open":
					marks.append({"shape": "arc", "role": "notch_open", "layer": "line", "r": r, "from": a, "to": b, "width": NOTCH_WIDTH, "color": EventKinds.role_color("live")})
				"spent":
					marks.append({"shape": "arc", "role": "notch_spent", "layer": "line", "r": r, "from": a, "to": b, "width": NOTCH_WIDTH, "color": EventKinds.role_color("slate")})
				_:
					var dim := Color(bone, 0.6)
					marks.append({"shape": "arc", "role": "notch_waiting", "layer": "line", "r": r, "from": a, "to": b, "width": SWEEP_WIDTH, "color": dim})
					for edge in [a, b]:
						var d := Vector2.from_angle(edge)
						marks.append({"shape": "line", "role": "notch_edge", "layer": "line", "from": d * (r - NOTCH_EDGE), "to": d * (r + NOTCH_EDGE), "width": SWEEP_WIDTH, "color": dim})
		var at := -PI * 0.5 + TAU * clampf(float(snap.get("reload", 0.0)), 0.0, 1.0)
		marks.append({"shape": "arc", "role": "sweep", "layer": "line", "r": r, "from": -PI * 0.5, "to": at, "width": SWEEP_WIDTH, "color": bone})
		var head := Vector2.from_angle(at)
		marks.append({"shape": "line", "role": "sweep_head", "layer": "line", "from": head * (r - NOTCH_EDGE), "to": head * (r + NOTCH_EDGE), "width": 2.0, "color": bone})
		return marks
	var mag := int(snap["mag"])
	var loaded := clampi(int(snap.get("chamber", 0)), 0, mag)
	var spent := mag - loaded
	var hot := clampi(int(snap.get("hot", 0)), 0, loaded)
	for i in mag:
		var at := Vector2.from_angle(-PI * 0.5 + TAU * float(i) / float(mag)) * r
		var is_hot := i >= spent and i < spent + hot
		var size := HOT_R if is_hot else CHAMBER_R
		marks.append({"shape": "disc", "role": "chamber_back", "layer": "back", "at": at, "r": size + CHAMBER_BACK, "color": ink})
		if i < spent:
			marks.append({"shape": "ring", "role": "chamber_spent", "layer": "line", "at": at, "r": size, "width": 1.0, "color": Color(bone, 0.7)})
		elif is_hot:
			marks.append({"shape": "disc", "role": "chamber_hot", "layer": "line", "at": at, "r": size, "color": meter_fill_color(class_color)})
		else:
			marks.append({"shape": "disc", "role": "chamber_loaded", "layer": "line", "at": at, "r": size, "color": bone})
	return marks


static func _sable_marks(snap: Dictionary, class_color: Color) -> Array:
	var r := INSTRUMENT_R
	var marks: Array = [
		{"shape": "arc", "role": "track", "layer": "back", "r": r, "from": 0.0, "to": TAU, "width": TRACK_WIDTH, "color": Color(UiTokens.INK, BACKING_ALPHA)},
		{"shape": "arc", "role": "empty", "layer": "line", "r": r, "from": 0.0, "to": TAU, "width": 1.0, "color": Color(EventKinds.role_color("neutral"), 0.35)},
	]
	var charge := clampf(float(snap.get("charge", 0.0)), 0.0, 1.0)
	if charge > 0.0:
		marks.append({"shape": "arc", "role": "fill", "layer": "line", "r": r, "from": -PI * 0.5, "to": -PI * 0.5 + TAU * charge, "width": FILL_WIDTH, "color": meter_fill_color(class_color)})
	if charge >= 1.0 and bool(snap.get("charging", false)):
		marks.append({"shape": "line", "role": "full_tick_back", "layer": "back", "from": Vector2(0.0, -(r - FULL_TICK - 1.0)), "to": Vector2(0.0, -(r + FULL_TICK + 2.0)), "width": 5.0, "color": Color(UiTokens.INK, BACKING_ALPHA * 1.6)})
		marks.append({"shape": "line", "role": "full_tick", "layer": "line", "from": Vector2(0.0, -(r - FULL_TICK)), "to": Vector2(0.0, -(r + FULL_TICK + 1.0)), "width": 2.5, "color": EventKinds.role_color("live")})
	return marks


static func _kest_reading(snap: Dictionary, hit_age: float) -> String:
	match String(snap.get("window", "")):
		"open":
			return "open"
		"spent":
			return "spent"
		"hit":
			return "hit" if hit_age < HIT_FLASH else ""
	return ""


static func _kest_marks(reading: String, class_color: Color) -> Array:
	if reading == "":
		return []
	var ink := Color(UiTokens.INK, BACKING_ALPHA)
	var v := PackedVector2Array([Vector2(-KEST_HALF, -KEST_TOP), Vector2(0.0, -KEST_APEX), Vector2(KEST_HALF, -KEST_TOP)])
	if reading == "hit":
		var mid := Vector2(0.0, -(KEST_APEX + KEST_TOP * 2.0) / 3.0)
		var back := PackedVector2Array()
		for p in v:
			back.append(mid + (p - mid) * 1.4)
		return [
			{"shape": "fill", "role": "snap_back", "layer": "back", "points": back, "color": ink},
			{"shape": "fill", "role": "snap_hit", "layer": "line", "points": v, "color": EventKinds.role_color("neutral")},
			{"shape": "poly", "role": "snap_edge", "layer": "line", "points": v, "closed": true, "width": 1.0, "color": meter_fill_color(class_color)},
		]
	var open := reading == "open"
	return [
		{"shape": "poly", "role": "snap_back", "layer": "back", "points": v, "closed": false, "width": 4.5, "color": ink},
		{"shape": "poly", "role": "snap_open" if open else "snap_spent", "layer": "line", "points": v, "closed": false,
			"width": 2.5 if open else 1.5, "color": EventKinds.role_color("live" if open else "slate")},
	]


static func _tarn_reading(snap: Dictionary) -> Array:
	match String(snap.get("window", "")):
		"open":
			return [2, "open"]
		"hit":
			return [2, "hit"]
		"spent":
			return [0, "spent"]
	return [clampi(int(snap.get("beat", 0)), 0, 2), "hollow"]


static func _tarn_marks(reading: Array, class_color: Color) -> Array:
	var ink := Color(UiTokens.INK, BACKING_ALPHA)
	var bone := EventKinds.role_color("neutral")
	var filled := int(reading[0])
	var marks: Array = []
	for i in 3:
		var state: String = ("filled" if i < filled else "hollow") if i < 2 else String(reading[1])
		var angle: float = [PI, 0.0, -PI * 0.5][i]
		var grow := PIP_HIT if state == "hit" else 1.0
		marks.append({"shape": "fill", "role": "pip_back", "layer": "back",
			"points": _bar(angle, PIP_LONG * grow + MARK_BACK, PIP_WIDE * grow + MARK_BACK), "color": ink})
		var bar := _bar(angle, PIP_LONG * grow, PIP_WIDE * grow)
		match state:
			"hollow":
				marks.append({"shape": "poly", "role": "pip_hollow", "layer": "line", "points": bar, "closed": true, "width": 1.0, "color": Color(bone, 0.7)})
			"filled":
				marks.append({"shape": "fill", "role": "pip_filled", "layer": "line", "points": bar, "color": bone})
			"open":
				marks.append({"shape": "fill", "role": "pip_open", "layer": "line", "points": bar, "color": EventKinds.role_color("live")})
			"hit":
				marks.append({"shape": "fill", "role": "pip_hit", "layer": "line", "points": bar, "color": meter_fill_color(class_color)})
				marks.append({"shape": "poly", "role": "pip_edge", "layer": "line", "points": bar, "closed": true, "width": 1.0, "color": bone})
			"spent":
				marks.append({"shape": "fill", "role": "pip_spent", "layer": "line", "points": bar, "color": EventKinds.role_color("slate")})
	return marks


static func _bar(angle: float, long: float, wide: float) -> PackedVector2Array:
	var along := Vector2.from_angle(angle)
	var across := along.orthogonal() * wide * 0.5
	var near := along * (INSTRUMENT_R - long * 0.5)
	var far := along * (INSTRUMENT_R + long * 0.5)
	return PackedVector2Array([near - across, far - across, far + across, near + across])


static func _tally_reading(snap: Dictionary, hit_age: float) -> String:
	match String(snap.get("window", "")):
		"open":
			return "open"
		"spent":
			return "spent"
	if int(snap.get("stamp_streak", 0)) > 0 and hit_age < HIT_FLASH:
		return "hit"
	return "rest"


static func _tally_marks(reading: String, class_color: Color) -> Array:
	var square := _square(SQUARE_HALF)
	var marks: Array = [{"shape": "fill", "role": "square_back", "layer": "back", "points": _square(SQUARE_HALF + MARK_BACK * 0.6), "color": Color(UiTokens.INK, BACKING_ALPHA)}]
	match reading:
		"open":
			marks.append({"shape": "poly", "role": "square_open", "layer": "line", "points": square, "closed": true, "width": 2.0, "color": EventKinds.role_color("live")})
		"hit":
			marks.append({"shape": "fill", "role": "square_paid", "layer": "line", "points": square, "color": meter_fill_color(class_color)})
		"spent":
			marks.append({"shape": "fill", "role": "square_spent", "layer": "line", "points": square, "color": EventKinds.role_color("slate")})
		_:
			marks.append({"shape": "poly", "role": "square_rest", "layer": "line", "points": square, "closed": true, "width": 1.0, "color": Color(EventKinds.role_color("neutral"), 0.7)})
	return marks


static func _square(half: float) -> PackedVector2Array:
	var c := Vector2(0.0, -INSTRUMENT_R)
	return PackedVector2Array([c + Vector2(-half, -half), c + Vector2(half, -half), c + Vector2(half, half), c + Vector2(-half, half)])


static func _cannon_reading(snap: Dictionary) -> Array:
	if bool(snap.get("painted", false)):
		match String(snap.get("lock_stage", "")):
			"rail":
				return ["flush", 0.0]
			"barrage":
				return ["spent", clampf(float(snap.get("lock_bracket", 1.0)), 0.0, 1.0)]
		return ["closing", clampf(float(snap.get("lock_bracket", 1.0)), 0.0, 1.0)]
	if String(snap.get("window", "")) == "hit":
		return ["hit", 0.0]
	return ["rest", 1.0]


static func _cannon_marks(reading: Array, class_color: Color) -> Array:
	var state := String(reading[0])
	var d := lerpf(BRACKET_FLUSH, BRACKET_OPEN, float(reading[1]))
	var bone := EventKinds.role_color("neutral")
	var color: Color = bone
	var width := 2.0
	match state:
		"rest":
			color = Color(bone, 0.6)
			width = 1.5
		"flush":
			color = EventKinds.role_color("live")
			width = 2.5
		"spent":
			color = EventKinds.role_color("slate")
	var h := BRACKET_H * (BRACKET_HIT if state == "hit" else 1.0)
	var marks: Array = []
	for side in [-1.0, 1.0]:
		var x: float = side * d
		var bracket := PackedVector2Array([Vector2(x - side * BRACKET_SERIF, -h), Vector2(x, -h),
			Vector2(x, h), Vector2(x - side * BRACKET_SERIF, h)])
		marks.append({"shape": "poly", "role": "bracket_back", "layer": "back", "points": bracket, "closed": false, "width": width + MARK_BACK, "color": Color(UiTokens.INK, BACKING_ALPHA)})
		if state == "hit":
			marks.append({"shape": "poly", "role": "bracket_edge", "layer": "line", "points": bracket, "closed": false, "width": width + 1.5, "color": meter_fill_color(class_color)})
		marks.append({"shape": "poly", "role": "bracket_" + state, "layer": "line", "points": bracket, "closed": false, "width": width, "color": color})
	return marks


static func mark_reach(mark: Dictionary) -> float:
	match String(mark["shape"]):
		"disc", "ring":
			return (mark["at"] as Vector2).length() - float(mark["r"]) - float(mark.get("width", 0.0)) * 0.5
		"arc":
			return float(mark["r"]) - float(mark["width"]) * 0.5
		"line":
			return minf((mark["from"] as Vector2).length(), (mark["to"] as Vector2).length())
		"poly", "fill":
			var pts: PackedVector2Array = mark["points"]
			var closed: bool = mark["shape"] == "fill" or bool(mark.get("closed", false))
			if mark["shape"] == "fill" and Geometry2D.is_point_in_polygon(Vector2.ZERO, pts):
				return 0.0
			var near := INF
			for i in (pts.size() if closed else pts.size() - 1):
				near = minf(near, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, pts[i], pts[(i + 1) % pts.size()]).length())
			return near - float(mark.get("width", 0.0)) * 0.5
	return 0.0


func _draw_cadence(centre: Vector2) -> void:
	for mark in cadence_marks(cadence, cadence_color, _hit_age):
		var c: Color = _back(mark["color"]) if mark["layer"] == "back" else _thin(mark["color"])
		match String(mark["shape"]):
			"disc":
				draw_circle(centre + mark["at"], mark["r"], c)
			"ring":
				draw_arc(centre + mark["at"], mark["r"], 0.0, TAU, 16, c, mark["width"])
			"arc":
				if float(mark["to"]) > float(mark["from"]):
					draw_arc(centre, mark["r"], mark["from"], mark["to"], 40, c, mark["width"])
			"line":
				draw_line(centre + mark["from"], centre + mark["to"], c, mark["width"])
			"poly":
				var pts := _at(mark["points"], centre)
				if bool(mark.get("closed", false)):
					pts.append(pts[0])
				draw_polyline(pts, c, mark["width"])
			"fill":
				# Keep tiny polygons near the origin when the projected sight is far offscreen.
				draw_set_transform(centre)
				draw_colored_polygon(mark["points"], c)
				draw_set_transform(Vector2.ZERO)


static func _at(points: PackedVector2Array, centre: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(centre + p)
	return out
