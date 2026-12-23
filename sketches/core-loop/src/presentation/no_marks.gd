extends Node3D
# The "no" a hit that changes nothing leaves where it struck: a short puff of pale dry dust with a dark core, which
# reads on grey armour and on light sand, and a dark scuff that stays about a second on the plate. No ring, no light,
# no counting colour, no word.

const Palette := preload("res://src/core/palette.gd")

# A third of the ball wide when it has opened.
const PUFF_M := 1.0
const PUFF_S := 0.45
const PUFF_OPEN_S := 0.12
# Wider than it is high: a rub, not a second puff.
const SCUFF_M := Vector2(0.9, 0.55)
const SCUFF_HOLD_S := 0.7
const SCUFF_S := 1.0
# Metres above the point struck, where the ball does not cover it.
const LIFT_M := 1.6
# Metres the puff comes back off the plate as it opens.
const OFF_M := 0.35
const DUST := Color("e6dcc6")
const CORE := Color("41372f")
const KEPT := 3

const _SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 dust : source_color = vec4(1.0);
uniform vec4 core : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float alpha = 1.0;
uniform float pull = 1.4;
uniform float turn = 0.0;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Drawn toward the eye along its own ray, same size on screen, so the plate it struck does not cut it.
	float near = 1.0 - min(0.5, pull / max(0.01, -centre.z));
	POSITION = PROJECTION_MATRIX * vec4((centre + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0)) * near, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x) + turn;
	// Lumps round the edge, so it is a puff and never a ring or a disc.
	float edge = 0.78 + 0.12 * sin(a * 5.0) + 0.09 * sin(a * 3.0 + 1.7);
	float r = length(p) / edge;
	float body = 1.0 - smoothstep(0.6, 1.0, r);
	float heart = 1.0 - smoothstep(0.2, 0.6, r);
	ALBEDO = mix(dust.rgb, core.rgb, heart);
	ALPHA = alpha * body;
}
"""

static var _shader_cache: Shader

var _puffs: Array[Dictionary] = []
var _scuffs: Array[Dictionary] = []


static func reset_for_tests() -> void:
	_shader_cache = null


static func _make_blot(dust: Color, core: Color, size := Vector2.ONE) -> MeshInstance3D:
	if _shader_cache == null:
		_shader_cache = Shader.new()
		_shader_cache.code = _SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader_cache
	mat.set_shader_parameter("dust", dust)
	mat.set_shader_parameter("core", core)
	var quad := QuadMesh.new()
	quad.size = size
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func warm_views() -> Array[Node3D]:
	var puff := _make_blot(DUST, CORE)
	(puff.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.01)
	return [puff]


func _init() -> void:
	name = "NoMarks"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	set_process(not _puffs.is_empty() or not _scuffs.is_empty())


## `at` is the point struck on `target`, `back` the way off the plate, `share` 1 for a ball's blow and less for a shot.
func stamp(target: Node3D, at: Vector3, back: Vector3, share := 1.0) -> void:
	var spot := at + Vector3.UP * LIFT_M * share
	var puff := _make_blot(DUST, CORE)
	puff.top_level = true
	(puff.material_override as ShaderMaterial).render_priority = 1
	add_child(puff)
	(puff.material_override as ShaderMaterial).set_shader_parameter("turn", float(_puffs.size()) * 2.1)
	_puffs.append({"node": puff, "from": spot, "back": back, "share": share, "age": 0.0})
	# It goes where the machine goes, and is drawn the puff's way: a decal does not take on a machine's plates.
	var dark := CORE.darkened(0.5)
	var scuff := _make_blot(dark, dark, SCUFF_M * share)
	target.add_child(scuff)
	scuff.global_position = spot
	_scuffs.append({"node": scuff, "age": 0.0})
	while _puffs.size() > KEPT:
		_drop(_puffs.pop_front())
	while _scuffs.size() > KEPT:
		_drop(_scuffs.pop_front())
	set_process(true)
	_draw()


## How many puffs are in the air, and how many scuffs still show.
func puffs() -> int:
	return _puffs.size()


func scuffs() -> int:
	return _scuffs.filter(func(row): return is_instance_valid(row.node)).size()


func clear() -> void:
	for row in _puffs + _scuffs:
		_drop(row)
	_puffs.clear()
	_scuffs.clear()
	set_process(false)


func _drop(row: Dictionary) -> void:
	if is_instance_valid(row.node):
		row.node.queue_free()


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	for rows: Array in [_puffs, _scuffs]:
		for row: Dictionary in rows:
			row.age += delta
	while not _puffs.is_empty() and _puffs[0].age >= PUFF_S:
		_drop(_puffs.pop_front())
	while not _scuffs.is_empty() and _scuffs[0].age >= SCUFF_S:
		_drop(_scuffs.pop_front())
	_draw()
	if _puffs.is_empty() and _scuffs.is_empty():
		set_process(false)


func _draw() -> void:
	for row: Dictionary in _puffs:
		var open := 1.0 - pow(1.0 - minf(row.age / PUFF_OPEN_S, 1.0), 2.0)
		var node: MeshInstance3D = row.node
		node.global_position = row.from + row.back * OFF_M * open
		node.basis = Basis.IDENTITY.scaled(Vector3.ONE * PUFF_M * row.share * lerpf(0.55, 1.0, open))
		(node.material_override as ShaderMaterial).set_shader_parameter("alpha",
			1.0 - smoothstep(PUFF_OPEN_S, PUFF_S, row.age))
	for row: Dictionary in _scuffs:
		if is_instance_valid(row.node):
			(row.node.material_override as ShaderMaterial).set_shader_parameter("alpha",
				0.85 * (1.0 - smoothstep(SCUFF_HOLD_S, SCUFF_S, row.age)))
