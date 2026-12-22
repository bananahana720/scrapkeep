extends RefCounted

const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const Run := preload("res://src/core/run_state.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
static var _sheet_shader: Shader

const SHEET_SECONDS := 3.0
const SHEET_WIDTH := 24.0
const SHEET_RUN := 30.0
const SHEET_DEPTH := 3.0
const SHEET_TOP := 14.0
const RIDE_MIN_SPEED := 3.0
const RIDE_GAIN := 8.0
const RIDE_TOP_MARGIN := 2.0
const FACE_SLOPE := 0.15
const POUR_OFFSET := Vector3(0.0, 0.0, -6.0)
const SHEET_COLOR := Palette.SANDSTONE
const SHEET_ALPHA := 0.55
const LANE_TELL_ALPHA := 0.2
const LANE_PAST_CORE := 2.0
class FlumePosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	var line_held := false
	func judge(hit: Dictionary) -> Dictionary:
		var result := super.judge(hit)
		var w = mounted_warden.get_ref()
		if w != null and line_held and not staggered and not result.get("contact", false) and not hit.get("circuit", false):
			w.mount_driver.judge_line_bolt(w, self, hit, result)
		return result

const Weapons := preload("res://src/combat/weapons.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const LINE_REFERENCE_HEFT := 1.5
const LINE_REFERENCE_WEAPON := "rapid_laser"
const LINE_PAY := 0.48

var _line_reference := line_reference_damage()
var gates_opened := 0
var rides := 0
var sheet_left := 0.0
var sheet_dir := Vector3.ZERO
var riding := false
var lane := 0

var _entry_speed := 0.0
var _sheet_view: MeshInstance3D


func mount_offset(_warden, _clock: float) -> Vector3:
	return Vector3.ZERO


func sheet_live() -> bool:
	return sheet_left > 0.0


static func _is_flume(warden) -> bool:
	return warden.spec.get("park_landmark", false) and warden.family == "reactor" and warden.mounting == "flume"


func step(warden, delta: float) -> void:
	if _is_flume(warden):
		if not warden.posture_model() is FlumePosture:
			warden.replace_posture(FlumePosture.new(warden.spec.get("posture", {})))
		var held: bool = warden.fleet != null and warden.fleet.ctx.flow.engaged() \
				and warden.in_play() and warden.hp > 0.0 and _line_on(warden)
		(warden.posture_model() as FlumePosture).line_held = held
		warden.posture_model().contact_drain_delay = delta if held else 0.0
	if sheet_left <= 0.0 and not warden.is_charging() and is_instance_valid(_sheet_view):
		_close_sheet()
	if sheet_left > 0.0:
		sheet_left = maxf(0.0, sheet_left - delta)
		if sheet_left <= 0.0:
			_close_sheet()
		else:
			_ride(warden, delta)


func sheet_heft(warden, heft: float) -> float:
	var fleet = warden.get("fleet")
	var run = fleet.ctx.run if fleet != null and fleet.ctx != null else null
	if run == null:
		return heft
	return maxf(heft, float(Run.HEFT_CLASS_AT[run.heft_class() - 1]))


func on_charge(_warden, _seconds: float) -> void:
	if sheet_live():
		sheet_left = 0.0
		_close_sheet()


func _across(warden, point: Vector3) -> float:
	var flat := Vector3(point.x - warden.home.x, 0.0, point.z - warden.home.z)
	return flat.dot(sheet_dir.cross(Vector3.UP))


func lane_offset() -> float:
	return float(lane) * (SHEET_WIDTH * 0.5 - LANE_PAST_CORE) * 0.5


func lane_width() -> float:
	return SHEET_WIDTH if lane == 0 else SHEET_WIDTH * 0.5 + LANE_PAST_CORE


func on_pulse(warden, _lifted: bool) -> void:
	if warden.mounting == "dam_face":
		_open_sheet(warden)


func _open_sheet(warden) -> void:
	if sheet_dir == Vector3.ZERO:
		sheet_dir = _face_heading(warden)
	gates_opened += 1
	sheet_left = SHEET_SECONDS
	riding = false
	_show_sheet(warden)


func on_exit(_warden) -> void:
	sheet_left = 0.0
	_close_sheet()


func _close_sheet() -> void:
	riding = false
	if is_instance_valid(_sheet_view):
		_sheet_view.visible = false
		_sheet_view.name = "ReactorSheetGone"
		_sheet_view.queue_free()
	_sheet_view = null


func _face_heading(warden) -> Vector3:
	var named = warden.spec.get("sheet_dir") if "spec" in warden else null
	if named is Array and named.size() == 3:
		named = Vector3(float(named[0]), 0.0, float(named[2]))
	if named is Vector3 and Vector2(named.x, named.z).length() > 0.01:
		return Vector3(named.x, 0.0, named.z).normalized()
	var home: Vector3 = warden.home
	var terrain = warden.terrain
	if terrain != null:
		var probe := 6.0
		var gx: float = terrain.height(home.x + probe, home.z) - terrain.height(home.x - probe, home.z)
		var gz: float = terrain.height(home.x, home.z + probe) - terrain.height(home.x, home.z - probe)
		var grad := Vector3(gx, 0.0, gz) / (2.0 * probe)
		if grad.length() >= FACE_SLOPE:
			return -grad.normalized()
	var out: Vector3 = warden.flat_to_ball()
	return out.normalized() if out.length() > 0.1 else Vector3.FORWARD


func in_sheet(warden, point: Vector3) -> bool:
	if not sheet_live() or sheet_dir == Vector3.ZERO:
		return false
	var flat := Vector3(point.x - warden.home.x, 0.0, point.z - warden.home.z)
	var along := flat.dot(sheet_dir)
	var across := absf(_across(warden, point) - lane_offset())
	if along < 0.0 or along > SHEET_RUN or across > lane_width() * 0.5:
		return false
	return point.y <= _profile(warden, point, along) + SHEET_DEPTH


func _profile(warden, point: Vector3, along: float) -> float:
	var ground: float = warden.terrain.height(point.x, point.z) + Tuning.RADIUS if warden.terrain != null else point.y
	var core: float = warden.family_point_at().y
	var top := SHEET_TOP
	var t := clampf((along - top) / (SHEET_RUN - top), 0.0, 1.0)
	return ground + maxf(0.0, core - ground) * (1.0 - t) * (1.0 - t)


func _ride(warden, delta: float) -> void:
	var target = warden.target
	if target == null or delta <= 0.0 or not target.has_method("add_external_accel"):
		riding = false
		return
	var ball: Vector3 = target.ball_position()
	var v: Vector3 = target.body().linear_velocity if target.has_method("body") else target.state.velocity
	var planar := Vector3(v.x, 0.0, v.z)
	var closing := -planar.dot(sheet_dir)
	var core: float = warden.family_point_at().y
	if not in_sheet(warden, ball) or closing < RIDE_MIN_SPEED:
		riding = false
		return
	if ball.y >= core or Augments.landing_body(target.get("kit")) != null:
		riding = false
		return
	if not riding:
		riding = true
		rides += 1
		_entry_speed = planar.length()
		var fleet = warden.fleet
		if fleet != null:
			fleet.events().world_fact.emit("ride_sheet", ball)
	var flat := Vector3(ball.x - warden.home.x, 0.0, ball.z - warden.home.z)
	var along := flat.dot(sheet_dir)
	var height := _profile(warden, ball, along)
	var top := SHEET_TOP
	var t := clampf((along - top) / (SHEET_RUN - top), 0.0, 1.0)
	var rise := 0.0
	if along > top:
		var base: float = warden.terrain.height(ball.x, ball.z) + Tuning.RADIUS if warden.terrain != null else ball.y
		rise = maxf(0.0, core - base) * 2.0 * (1.0 - t) / (SHEET_RUN - top) * closing
	var gravity: float = target.tuning.f("gravity") if "tuning" in target and target.tuning != null else 9.8
	var want_vy := rise + RIDE_GAIN * (height - ball.y)
	var up := (want_vy - v.y) / delta + gravity
	var push := Vector3.ZERO
	var speed := planar.length()
	if speed > 0.01 and speed < _entry_speed:
		push = planar / speed * (_entry_speed - speed) / delta
	target.add_external_accel(Vector3(push.x, maxf(up, 0.0), push.z))


func _show_sheet(warden, alpha := SHEET_ALPHA) -> void:
	_close_sheet()
	var root = warden.world_root
	if root == null or not is_instance_valid(root):
		return
	var view := MeshInstance3D.new()
	view.name = "ReactorSheet"
	view.mesh = EnemyBossCraft.reactor_spillway_chute(lane_width(), SHEET_RUN - SHEET_TOP)
	var is_live := alpha >= SHEET_ALPHA * 0.9
	view.material_override = _make_sheet_material(alpha, is_live)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)
	var mid: Vector3 = warden.home + sheet_dir * (SHEET_TOP + (SHEET_RUN - SHEET_TOP) * 0.5) \
			+ sheet_dir.cross(Vector3.UP) * lane_offset()
	var ground: float = warden.terrain.height(mid.x, mid.z) if warden.terrain != null else warden.home.y
	view.global_transform = Transform3D(Basis.looking_at(-sheet_dir, Vector3.UP), Vector3(mid.x, ground + 0.2, mid.z))
	if is_live and EnemyMotion.motion_scale > 0.0 and not MotionPrefs.reduced_motion and view.is_inside_tree():
		view.scale = Vector3(1.0, 1.0, 0.15)
		var tw := view.create_tween()
		tw.tween_property(view, "scale:z", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var foot: Vector3 = warden.home + sheet_dir * SHEET_RUN + sheet_dir.cross(Vector3.UP) * lane_offset()
		var foot_y: float = warden.terrain.height(foot.x, foot.z) if warden.terrain != null else ground
		var at := Vector3(foot.x, foot_y + 0.4, foot.z)
		FxLibrary.burst(view, "steam_puff", at, 10, Color("e8efe9"), Vector3.ZERO, true)
		FxLibrary.burst(view, "slam_dust", at, 8, Color.TRANSPARENT, Vector3.ZERO, true)
	_sheet_view = view


static func sheet_material(alpha := SHEET_ALPHA, is_live := true) -> ShaderMaterial:
	return _make_sheet_material(alpha, is_live)


static func _make_sheet_material(alpha: float, is_live: bool) -> ShaderMaterial:
	if _sheet_shader == null:
		_sheet_shader = Shader.new()
		_sheet_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform vec3 deep_col : source_color = vec3(0.08, 0.28, 0.30);
uniform vec3 mid_col : source_color = vec3(0.16, 0.44, 0.45);
uniform vec3 crest_col : source_color = vec3(0.88, 0.92, 0.88);
uniform vec3 lip_col : source_color = vec3(0.24, 0.28, 0.27);
uniform vec3 tell_col : source_color = vec3(0.76, 0.68, 0.56);
uniform vec3 ink_col : source_color = vec3(0.11, 0.10, 0.10);
uniform float opacity = 0.72;
uniform float live = 1.0;
uniform float motion = 1.0;
varying vec3 loc;
varying vec4 vcol;
void vertex() {
	loc = VERTEX;
	vcol = COLOR;
}
#include "res://assets/shaders/chase_clearance.gdshaderinc"
void fragment() {
	float t = TIME * 5.2 * motion;
	float streak = 0.5 + 0.5 * sin(loc.x * 2.1 + sin(loc.z * 0.45 - t * 0.6) * 1.6);
	float wave = 0.5 + 0.5 * sin(loc.z * 1.15 - t + streak * 1.4);
	float ripple = 0.5 + 0.5 * sin(loc.z * 2.6 - t * 1.45 - loc.x * 0.85);
	float foam = step(0.68, pow(streak, 1.7) * 0.46 + wave * 0.42 + ripple * 0.22 + vcol.b * 0.18);
	float mid_band = step(0.45, streak * 0.55 + wave * 0.45);
	float end_lip = smoothstep(5.5, 7.9, loc.z) + smoothstep(5.8, 7.9, -loc.z);
	float training_lip = smoothstep(0.60, 0.86, vcol.r);
	float trough_shade = clamp(vcol.g * 0.42, 0.0, 0.5);
	float edge = step(0.94, abs(UV.x - 0.5) * 2.0);
	vec3 water = mix(deep_col, mid_col, mid_band) * (1.0 - trough_shade * 0.45);
	float lip_foam = clamp(vcol.b * (0.45 + 0.55 * ripple) * training_lip, 0.0, 1.0);
	water = mix(water, crest_col, clamp(foam * 0.82 + end_lip * 0.65 + lip_foam * 0.55, 0.0, 1.0));
	vec3 curb = mix(lip_col, crest_col, clamp(lip_foam * 0.75 + vcol.r * 0.18, 0.0, 1.0));
	water = mix(water, curb, training_lip * 0.58);
	vec3 base = mix(tell_col, water, live);
	ALBEDO = mix(base, ink_col, edge * 0.78);
	ALPHA = chase_coverage(VERTEX, VIEW_MATRIX) * clamp(opacity + (foam * 0.20 + edge * 0.22 + training_lip * 0.16) * live, 0.0, 0.96);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = _sheet_shader
	mat.set_shader_parameter("opacity", clampf(alpha + (0.22 if is_live else 0.08), 0.0, 0.92))
	mat.set_shader_parameter("live", 1.0 if is_live else 0.0)
	mat.set_shader_parameter("motion", 0.0 if FlashGuard.on or EnemyMotion.motion_scale <= 0.0 or MotionPrefs.reduced_motion else 1.0)
	return mat


func pour_point(warden) -> Vector3:
	var offset := POUR_OFFSET
	var named = warden.spec.get("pour_offset") if "spec" in warden else null
	if named is Array and named.size() == 3:
		offset = Vector3(float(named[0]), float(named[1]), float(named[2]))
	elif named is Vector3:
		offset = named
	return warden.home + offset


func lane_origin(warden) -> Vector3:
	return pour_point(warden)


static func line_reference_damage() -> float:
	# Each starter contributes once, even when two pilots use the same kit.
	var kits := {}
	var total := 0.0
	for pilot in ClassDef.all():
		if not kits.has(pilot.weapon_id):
			kits[pilot.weapon_id] = true
			total += Weapons.base_damage(pilot.weapon_id)
	return total / kits.size()


static func base_dps(weapon: String) -> float:
	var row: Dictionary = Weapons.BASE[weapon]
	if preload("res://src/core/ability_state.gd").ABILITIES.get(weapon, {}).has("pressure"):
		return float(row["damage"]) / Weapons.PRESSURE_ROLL_S
	return WeaponDriver.base_dps(Weapons.base(weapon))


func plate_reading(warden) -> Dictionary:
	if _is_flume(warden):
		return {"mount": "flume"}
	return {}


func plate_targets(warden) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _is_flume(warden):
		var what := "core" if warden.staggered() else "shoot" if _line_on(warden) else "latch"
		out.append({"at": warden.global_position, "what": what})
	return out


func _line_on(warden) -> bool:
	var target = warden.target
	var kit = target.get("kit") if target != null else null
	return kit != null and kit.hooked and kit.on_body and kit.anchor_body == warden


func judge_line_bolt(warden, posture, hit: Dictionary, result: Dictionary) -> void:
	var pay: float = posture.other_base_charging if bool(hit.get("charging", false)) else posture.other_base
	var heft := LINE_REFERENCE_HEFT
	var target = warden.target
	if target != null and target.has_method("heft"):
		heft = sheet_heft(warden, target.heft())
	var share := pow(minf(heft, Run.HEFT_CLASS_AT[4]) / LINE_REFERENCE_HEFT, posture.curve)
	var reference_dps := base_dps(LINE_REFERENCE_WEAPON)
	var fleet = warden.get("fleet")
	var run = fleet.ctx.run if fleet != null and fleet.ctx != null else null
	var def = run.class_def if run != null else null
	var pilot_dps := base_dps(def.weapon_id) if def != null and Weapons.BASE.has(def.weapon_id) else reference_dps
	result["gain"] = pay * LINE_PAY * float(hit.get("punch", 0.0)) / pilot_dps * reference_dps / _line_reference * share
	result["glance"] = false
	result["full"] = true
