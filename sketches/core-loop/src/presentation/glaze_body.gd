extends Node3D
# The glazed Warden's body: puts a GlazePose on the skeleton, carries the four plates and the flue's lid along,
# and lets a plate go.

const GlazePose := preload("res://src/presentation/glaze_pose.gd")
const SCENE: PackedScene = preload("res://assets/models/world_four/w4_warden_glaze.glb")
const LOOK: Shader = preload("res://assets/shaders/glaze_warden.gdshader")
const PLATES := {&"PlateBack": &"Chest", &"PlateLeft": &"Hips", &"PlateRight": &"Hips", &"PlateBrow": &"Head"}
const LID := &"FlueLid"
# A plate: loose at once, off the flank, on the ground, one rock, still.
const DOWN_S := 0.75
const STILL_S := 1.4
const TAIL_Z := -8.6
const NOSE_Z := 8.4

var pose := GlazePose.new()
var look := ShaderMaterial.new()
var skeleton: Skeleton3D
var lid_open := 0.0
var _bones: Dictionary[StringName, int] = {}
var _rests: Dictionary[StringName, Vector3] = {}
var _parts: Dictionary[StringName, MeshInstance3D] = {}
var _homes: Dictionary[StringName, Vector3] = {}
var _falling: Array[Dictionary] = []


func _init() -> void:
	name = "GlazeBody"
	var scene: Node3D = SCENE.instantiate()
	add_child(scene)
	skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	for i in skeleton.get_bone_count():
		_bones[StringName(skeleton.get_bone_name(i))] = i
		_rests[StringName(skeleton.get_bone_name(i))] = skeleton.get_bone_global_rest(i).origin
	pose.setup(_rests)
	look.shader = LOOK
	look.set_shader_parameter("cells", _noise(FastNoiseLite.TYPE_CELLULAR, 0.030))
	look.set_shader_parameter("drift", _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.018))
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.material_override = look
		var part := StringName(mesh.name)
		if PLATES.has(part) or part == LID:
			_parts[part] = mesh
			_homes[part] = mesh.position
			mesh.top_level = false
		else:
			mesh.custom_aabb = AABB(Vector3(-9.0, -3.0, -9.0), Vector3(18.0, 14.0, 18.0))


static func _noise(kind: FastNoiseLite.NoiseType, often: float) -> NoiseTexture2D:
	var made := FastNoiseLite.new()
	made.noise_type = kind
	made.frequency = often
	made.seed = 7
	if kind == FastNoiseLite.TYPE_CELLULAR:
		made.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		made.fractal_type = FastNoiseLite.FRACTAL_NONE
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = made
	return texture


# Hot or cold: `through` 0 the front stands at the tail, 1 it is past the nose.
func show_heat(was_hot: bool, now_hot: bool, through: float) -> void:
	look.set_shader_parameter("was_hot", 1.0 if was_hot else 0.0)
	look.set_shader_parameter("now_hot", 1.0 if now_hot else 0.0)
	look.set_shader_parameter("front", lerpf(TAIL_Z, NOSE_Z, through) if through < 1.0 else 99.0)


func show_pose() -> void:
	pose.solve()
	for bone: StringName in _bones:
		var i: int = _bones[bone]
		var up := skeleton.get_bone_parent(i)
		var here: Transform3D = pose.shown[bone]
		if up >= 0:
			here = pose.shown[StringName(skeleton.get_bone_name(up))].affine_inverse() * here
		skeleton.set_bone_pose_position(i, here.origin)
		skeleton.set_bone_pose_rotation(i, here.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(i, here.basis.get_scale())
	for part: StringName in _parts:
		var mesh: MeshInstance3D = _parts[part]
		var bone: StringName = PLATES.get(part, &"Flue")
		mesh.transform = pose.shown[bone] * Transform3D(Basis.IDENTITY, _homes[part] - _rests[bone])
		if part == LID:
			mesh.transform *= Transform3D(Basis(Vector3.RIGHT, -1.25 * lid_open), Vector3.ZERO)


func wears(part: StringName) -> bool:
	return _parts.has(part)


# The plate comes away and lies down at `rest_at`, bulge up. The node belongs to `ground` from here on.
func drop_plate(part: StringName, ground: Node3D, rest_at: Transform3D) -> MeshInstance3D:
	var mesh: MeshInstance3D = _parts[part]
	var from := mesh.global_transform
	var _gone := _parts.erase(part)
	mesh.reparent(ground, true)
	mesh.global_transform = from
	_falling.append({"mesh": mesh, "from": from, "to": rest_at, "t": 0.0})
	return mesh


func step_plates(delta: float) -> void:
	for fall: Dictionary in _falling:
		fall.t = float(fall.t) + delta
		var mesh: MeshInstance3D = fall.mesh
		mesh.global_transform = fallen(fall.from, fall.to, fall.t)
	_falling = _falling.filter(func(fall: Dictionary) -> bool: return float(fall.t) < STILL_S)


# Where a falling plate is after `t` seconds: a push off the flank, a free fall, one hard stop and one rock.
static func fallen(from: Transform3D, to: Transform3D, t: float) -> Transform3D:
	var k := clampf(t / DOWN_S, 0.0, 1.0)
	var flat := from.origin.lerp(to.origin, smoothstep(0.0, 1.0, k) * 0.45 + k * 0.55)
	flat.y = lerpf(from.origin.y, to.origin.y, k * k)
	var turn := from.basis.orthonormalized().get_rotation_quaternion().slerp(to.basis.orthonormalized().get_rotation_quaternion(), k * k * (3.0 - 2.0 * k))
	var tilted := Basis(turn)
	if t > DOWN_S:
		var after := (t - DOWN_S) / (STILL_S - DOWN_S)
		var tilt := 0.20 * sin(after * PI * 2.0) * (1.0 - after) * (1.0 - after)
		tilted = Basis(to.basis.x.normalized(), tilt) * tilted
		flat.y += absf(tilt) * 0.9
	return Transform3D(tilted, flat)
