extends Node3D

# The short strokes of a fight, each kind in one drawn batch: the shader builds the shape from two points, a seed and an
# age, so a stroke costs the processor two calls whatever its shape is.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const SHADER: Shader = preload("res://src/combat/effect_strokes.gdshader")

enum Kind { LINE, ARC, RING, SPARK }

# How many pieces one stroke is cut into, and how many strokes grow from one place.
const PIECES := {Kind.LINE: 1, Kind.ARC: 24, Kind.RING: 48, Kind.SPARK: 1}
const BRANCHES := {Kind.LINE: 1, Kind.ARC: 4, Kind.RING: 1, Kind.SPARK: 6}
const FORK_PIECES := 8
const ROOM := 32
# The shader places the corners, so the batch cannot know its own bounds.
const EVERYWHERE := AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)

static var _shapes: Dictionary[int, ArrayMesh] = {}

var _batches: Array[MultiMesh] = []
var _counts := PackedInt32Array([0, 0, 0, 0])
var _material: ShaderMaterial


static func reset_for_tests() -> void:
	_shapes.clear()


static func shape(kind: Kind) -> ArrayMesh:
	if _shapes.has(kind):
		return _shapes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for branch: int in BRANCHES[kind]:
		var pieces: int = FORK_PIECES if kind == Kind.ARC and branch > 0 else PIECES[kind]
		for i in pieces:
			for corner: Vector2 in [Vector2(0, -1), Vector2(0, 1), Vector2(1, -1), Vector2(1, -1), Vector2(0, 1), Vector2(1, 1)]:
				st.set_uv(Vector2((i + corner.x) / pieces, corner.y))
				st.set_uv2(Vector2(kind, branch))
				st.add_vertex(Vector3.ZERO)
	_shapes[kind] = st.commit()
	return _shapes[kind]


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 1
	return mat


func build() -> void:
	_material = material()
	for kind: Kind in Kind.values():
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = shape(kind)
		batch.instance_count = ROOM
		batch.visible_instance_count = 0
		var view := MultiMeshInstance3D.new()
		view.name = "Strokes%d" % kind
		view.multimesh = batch
		view.material_override = _material
		view.custom_aabb = EVERYWHERE
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		view.top_level = true
		add_child(view)
		_batches.append(batch)


func begin() -> void:
	_counts.fill(0)


## `age` runs from 0 to 1. A ring's `span` is its last radius along any axis.
func add(kind: Kind, from: Vector3, span: Vector3, width: float, color: Color, seed_no: float, age: float) -> void:
	var batch := _batches[kind]
	var at := _counts[kind]
	if at >= batch.instance_count:
		_grow(batch)
	batch.set_instance_transform(at, Transform3D(span, Vector3(seed_no, width, age), Vector3.ZERO, from))
	batch.set_instance_color(at, color)
	_counts[kind] = at + 1


func end() -> void:
	_material.set_shader_parameter(&"white", FlashGuard.whiten(1.0))
	for kind in _batches.size():
		_batches[kind].visible_instance_count = _counts[kind]


func clear() -> void:
	begin()
	for batch in _batches:
		batch.visible_instance_count = 0


func shown(kind: Kind) -> int:
	return _batches[kind].visible_instance_count


# A batch forgets what it holds when its room changes, so what this frame already wrote goes over by hand.
static func _grow(batch: MultiMesh) -> void:
	var held := batch.buffer
	batch.instance_count *= 2
	var _sized := held.resize(held.size() * 2)
	batch.buffer = held


static func warm_view() -> Node3D:
	var strokes: Node3D = new()
	strokes.build()
	strokes.begin()
	for kind: Kind in Kind.values():
		strokes.add(kind, Vector3.ZERO, Vector3.UP * 0.5, 0.1, Color.WHITE, 1.0, 0.5)
	strokes.end()
	return strokes
