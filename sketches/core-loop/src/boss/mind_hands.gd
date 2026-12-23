extends Node3D

# The shadow of the clock's two hands on the floor and up the wall, thrown by the red light when the Mind falls. It swings
# out and comes to a stop on the wall in front of the player: a clock that stands, seen without looking at the machine.
# When the day comes back it is gone.

const MindRoom := preload("res://src/boss/mind_room.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

const FROM_R := 5.0
const WIDE := Vector2(0.7, 3.2)
const TIP := 4.0
const LIFT := 0.12
const STEPS := 40
const DARK := 0.6
const COMES := 4.0
const SWEEP := 4.2
const CALM_SWEEP := 1.0
const SETTLE := 5.0
# The short hand stands this far round the way the ball rolls, so it is met after the long one.
const APART := 1.2
const SHORT := 0.8

var _long: MeshInstance3D
var _short: MeshInstance3D
var _look: StandardMaterial3D
var _stop := INF
var _side := 1.0


func _init() -> void:
	name = "MindHands"
	_look = Palette.unshaded(Color.BLACK)
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_look.albedo_color.a = 0.0
	_long = _hand("mind_hand_long", 1.0)
	_short = _hand("mind_hand_short", SHORT)
	visible = false


# `ahead` is the place on the wall the player looks at and `rolls` the ball's way, both from the middle of the room.
# `turning` runs from 1 to 0 until the clock stands, `day` from 0 to 1 when the light of the sky is back.
func show_rest(delta: float, ahead: Vector3, ball: Vector3, rolls: Vector3, turning: float, day: float) -> void:
	var to := atan2(-ahead.z, ahead.x)
	if _stop == INF:
		_stop = to
	if turning > 0.0:
		_stop = lerp_angle(_stop, to, 1.0 - exp(-SETTLE * delta))
		_side = 1.0 if ball.cross(rolls).y >= 0.0 else -1.0
	var left := (CALM_SWEEP if MotionPrefs.reduced_motion else SWEEP) * turning * -_side
	_long.rotation.y = _stop + left
	_short.rotation.y = _stop + APART * _side + left / 12.0
	_look.albedo_color.a = minf(_look.albedo_color.a + COMES * DARK * delta, DARK * (1.0 - day))
	visible = _look.albedo_color.a > 0.01


# Where the hands stand, as ways out from the middle of the room.
func ways() -> Array:
	return [_long.global_basis.x, _short.global_basis.x]


func _hand(key: String, share: float) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = PropMeshes.cached_mesh(key, _strip.bind(share))
	view.material_override = _look
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


# A bar along +x that lies on the floor, climbs the bank and ends in a point.
static func _strip(share: float) -> ArrayMesh:
	var out := MindRoom.rim_r() - 0.4
	var end := lerpf(MindRoom.FLOOR_R, out, share)
	var rows := []
	for i in STEPS + 1:
		var r := lerpf(FROM_R, end, float(i) / STEPS)
		var half := 0.5 * lerpf(WIDE.x, WIDE.y, (r - FROM_R) / (out - FROM_R)) * minf(1.0, (end - r) / TIP)
		var steep := (MindRoom.bank_at(r + 0.05) - MindRoom.bank_at(r - 0.05)) / 0.1
		var at := Vector3(r, MindRoom.bank_at(r), 0.0) + Vector3(-steep, 1.0, 0.0).normalized() * LIFT
		rows.append([at + Vector3.BACK * half, at + Vector3.FORWARD * half])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in STEPS:
		for p in [rows[i][0], rows[i + 1][0], rows[i + 1][1], rows[i][0], rows[i + 1][1], rows[i][1]]:
			st.add_vertex(p)
	return st.commit()
