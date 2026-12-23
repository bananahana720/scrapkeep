extends SkeletonModifier3D

# What a hand-built pilot shows from behind, where the player sits for the whole run: ears, scarf tails, a lamp on the
# back of the head, and a head that turns to the nearest danger and into the turn. Ears and tails are shapes of the
# model and the lamp is its "glow" surface. A model without the shape "ears_flat" gets none of this.

const Liveliness := preload("res://src/presentation/pilot_liveliness.gd")
const Motion := preload("res://src/presentation/pilot_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Wind := preload("res://src/presentation/craft_wind.gd")

const NODE_NAME := "CraftMood"
const HURT := "wince_squint"
const GLAD := "cheer_grin"
const SHAPES := ["ears_flat", "ear_tilt_l", "ear_tilt_r", "tails_fly", "tails_swing"]
const SHARES := {"neck": 0.35, "head": 0.65}
const SLOW := 7.0
const FAST := 17.0
const JUMP := 60.0
# Past a right angle, so that a camera behind sees its eye.
const LOOK_MAX := deg_to_rad(112.0)
const TURN_LOOK := deg_to_rad(74.0)
const SEE_NEAR := 14.0
const SEE_FAR := 26.0
const SEEK_S := 0.2
# Straight behind, left and right are the same: the head keeps the side it had.
const BEHIND := deg_to_rad(150.0)
const BOW := deg_to_rad(6.5)
const TILT_AFTER := 2.0
const TILT_EVERY := 6.5
const LAMP_REST := 0.45
const LAMP_FAST := 1.0

# Answers nearest_enemy(at, reach). Without one the head only follows the turn.
var lookout: Object = null

var _view: MeshInstance3D
var _index := {}
var _shown := {}
var _lamp: ShaderMaterial
var _level := -1.0
var _fast := 0.0
var _wind := 0.0
var _turn := 0.0
var _look := 0.0
var _rest_s := 0.0
var _clock := 0.0
var _seek_s := 0.0
var _danger: Node3D
var _was: Transform3D
var _started := false


static func seat(pilot: Node3D, lamp: ShaderMaterial) -> SkeletonModifier3D:
	var skeleton := pilot.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	var views := pilot.find_children("*", "MeshInstance3D", true, false).filter(func(view): return view.find_blend_shape_by_name(SHAPES[0]) >= 0)
	if skeleton == null or views.is_empty():
		return null
	var mood := new()
	mood.name = NODE_NAME
	mood._lamp = lamp
	mood._view = views[0]
	for shape in SHAPES + [HURT, GLAD]:
		mood._index[shape] = mood._view.find_blend_shape_by_name(shape)
	skeleton.add_child(mood)
	return mood


func shown() -> Dictionary:
	return {"shapes": _shown.duplicate(), "look": _look, "lamp": _level}


func _process(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or delta <= 0.0:
		return
	var now := skeleton.global_transform
	if not _started:
		_started = true
		_was = now
	var speed := (now.origin - _was.origin).length() / delta
	var ahead := -now.basis.z.normalized()
	var turned := (-_was.basis.z.normalized()).signed_angle_to(ahead, Vector3.UP) / delta
	_was = now
	# A ball set down somewhere else has not raced there.
	if speed < JUMP:
		step(delta, speed, turned, _danger_yaw(delta, now))


func step(delta: float, speed: float, turn_rate: float, danger := Vector2.ZERO) -> void:
	var calm := MotionPrefs.reduced_motion
	_clock = fmod(_clock + delta, 1000.0)
	_fast = lerpf(_fast, smoothstep(SLOW, FAST, speed), 1.0 - exp(-5.0 * delta))
	_wind = lerpf(_wind, Wind.strength(speed), 1.0 - exp(-Wind.RATE * delta))
	_turn = lerpf(_turn, clampf(turn_rate * 0.5, -1.0, 1.0), 1.0 - exp(-6.0 * delta))
	_rest_s = _rest_s + delta if speed < 1.0 else 0.0
	var live := _live()
	if live != null:
		live.bow = BOW * _fast
	var hurt := _face(HURT)
	var beat := 0.0
	var side := 0
	if _rest_s > TILT_AFTER and not calm:
		var t := _rest_s - TILT_AFTER
		beat = Motion.beat(fmod(t, TILT_EVERY), 0.0, 0.35, 1.7, 2.3)
		side = int(t / TILT_EVERY) % 2
	var flutter := 0.0 if calm else _wind
	_show("ears_flat", _fast * (1.0 - hurt))
	_show("ear_tilt_l", beat if side == 0 else 0.0)
	_show("ear_tilt_r", beat if side == 1 else 0.0)
	_show("tails_fly", _wind * 0.86 + flutter * 0.14 * sin(_clock * 13.0))
	_show("tails_swing", 0.0 if calm else clampf(_turn * (0.45 + 0.55 * _fast) + 0.22 * _wind * sin(_clock * 8.3), -1.0, 1.0))
	var want := lerpf(_turn * TURN_LOOK, danger.x, danger.y)
	_look = lerpf(_look, 0.0 if calm else clampf(want, -LOOK_MAX, LOOK_MAX), 1.0 - exp(-6.0 * delta))
	var level := (lerpf(LAMP_REST, LAMP_FAST, _fast) + 0.5 * _face(GLAD)) * (1.0 - 0.9 * hurt)
	if _lamp != null and absf(level - _level) > 0.004:
		_level = level
		_lamp.set_shader_parameter("shine", level)


# The way to the nearest danger as a turn of the head, and how much of the look it takes.
func _danger_yaw(delta: float, from: Transform3D) -> Vector2:
	_seek_s -= delta
	if _seek_s <= 0.0:
		_seek_s = SEEK_S
		_danger = lookout.nearest_enemy(from.origin, SEE_FAR) if is_instance_valid(lookout) and lookout.has_method("nearest_enemy") else null
	if not is_instance_valid(_danger):
		return Vector2.ZERO
	var to := from.basis.inverse() * (_danger.global_position - from.origin)
	var yaw := atan2(-to.x, -to.z)
	if absf(yaw) > BEHIND and _look != 0.0:
		yaw = absf(yaw) * signf(_look)
	return Vector2(yaw, 0.8 * (1.0 - smoothstep(SEE_NEAR, SEE_FAR, Vector2(to.x, to.z).length() * from.basis.x.length())))


func _live() -> Liveliness:
	return get_skeleton().get_node_or_null(Liveliness.NODE_NAME) as Liveliness


func _face(shape: String) -> float:
	var at: int = _index.get(shape, -1)
	return _view.get_blend_shape_value(at) if at >= 0 else 0.0


func _show(shape: String, amount: float) -> void:
	var at: int = _index.get(shape, -1)
	if at < 0 or absf(float(_shown.get(shape, 0.0)) - amount) < 0.004:
		return
	_shown[shape] = amount
	_view.set_blend_shape_value(at, amount)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or absf(_look) < 0.001:
		return
	var live := _live()
	var weight := live.driving_weight() * (1.0 - live.glance_blend) if live != null else 1.0
	for bone_name: String in SHARES:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var upright := Vector3.UP
		var parent := skeleton.get_bone_parent(bone)
		if parent >= 0:
			upright = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * Vector3.UP
		skeleton.set_bone_pose_rotation(bone, Quaternion(upright.normalized(), _look * weight * float(SHARES[bone_name])) * skeleton.get_bone_pose_rotation(bone))
