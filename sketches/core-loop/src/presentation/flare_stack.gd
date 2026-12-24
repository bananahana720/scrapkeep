extends Node3D
## A flare pipe with its flame: the works burns off what it cannot use. The pipe stands on this node's origin.
## SmokeColumn puts one under its smoke where the landmark has nothing else that burns, and tells it how the Warden does.

const Iron := preload("res://src/presentation/riveted_iron.gd")
const Flame := preload("res://src/presentation/flare_flame.gdshader")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const PIPE_M := 0.8
const CUP_M := 1.75
const CUP_TALL_M := 3.2
## Where the stays take hold of the pipe, as a share of its height, and how far out they stand.
const STAY_AT := 0.55
const STAY_OUT_M := 9.0
const FLAME_M := 28.0
const FLAME_WIDE := 0.58
const LEAN := Vector3(-0.30, 0.0, -0.06)
## A flame at full pressure is this much taller.
const FULL := 1.35
## Rounds of the tongues' textures in a second: they climb about 13 m/s.
const PACE := 0.08
const ROWS := 12

var flame: MeshInstance3D
var tall := 0.0
var _material: ShaderMaterial
var _burn := 0.0


func build(high: float) -> void:
	name = "FlareStack"
	tall = high
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("flare_stack")
	var iron := Iron.new(dice)
	var up := Vector3.UP
	iron.round_bar(PackedVector3Array([Vector3.ZERO, up * (high - CUP_TALL_M)]), PackedFloat32Array([PIPE_M, PIPE_M]), 20, Iron.Paint.IRON)
	for k in range(1, 4):
		var joint := up * high * k * 0.22
		iron.round_bar(PackedVector3Array([joint, joint + up * 0.3]), PackedFloat32Array([PIPE_M + 0.2, PIPE_M + 0.2]), 20, Iron.Paint.PRIMER)
	# The cup keeps the wind off the root. Soot has eaten its paint.
	iron.round_bar(PackedVector3Array([up * (high - CUP_TALL_M), up * (high - CUP_TALL_M * 0.6), up * (high - 0.1)]),
		PackedFloat32Array([PIPE_M, CUP_M, CUP_M]), 20, Iron.Paint.PRIMER, 0.45)
	for way: float in [-1.0, 1.0]:
		iron.bar(Vector3(STAY_OUT_M * way, 0.6, 0.0), Vector3(PIPE_M * way, high * STAY_AT, 0.0), Vector3.BACK, 0.3, 0.3, Iron.Paint.IRON)
	iron.show(self)
	_material = ShaderMaterial.new()
	_material.shader = Flame
	_material.set_shader_parameter("erosion", FxLibrary.erosion_atlas())
	flame = MeshInstance3D.new()
	flame.name = "Flame"
	flame.mesh = _strip()
	flame.material_override = _material
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position = up * (high - 0.6)
	var reach := FLAME_M * FULL
	flame.custom_aabb = AABB(Vector3.ZERO, Vector3(0.0, reach, 0.0) + LEAN * reach).abs().grow(reach * FLAME_WIDE)
	add_child(flame)
	start()


func start() -> void:
	_burn = 0.0
	burn(0.0, 0.0, 0.0)


## `pressure` from 0 to 1 makes it taller. `release` puts it out long before the smoke has gone.
func burn(delta: float, pressure: float, release: float) -> void:
	if not MotionPrefs.reduced_motion:
		_burn = fmod(_burn + delta * PACE, 1.0)
	var fed := clampf(1.0 - release * 5.0, 0.0, 1.0)
	var high := FLAME_M * lerpf(1.0, FULL, pressure)
	flame.visible = fed > 0.0
	_material.set_shader_parameter("burn", _burn)
	_material.set_shader_parameter("fed", fed)
	_material.set_shader_parameter("tall", high)
	_material.set_shader_parameter("wide", high * FLAME_WIDE)
	_material.set_shader_parameter("lean", LEAN * high)


static func _strip() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS:
		var low := float(row) / ROWS
		var high := float(row + 1) / ROWS
		for uv: Vector2 in [Vector2(0, low), Vector2(1, high), Vector2(1, low), Vector2(0, low), Vector2(0, high), Vector2(1, high)]:
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x - 0.5, uv.y, 0.0))
	return st.commit()
