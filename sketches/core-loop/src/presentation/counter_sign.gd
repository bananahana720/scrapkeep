extends Node3D

# The sign on a machine that the crews built against this pilot: a wrecking ball in a ring, with a bar across it. It
# stands on a post over the machine's outline and always shows the ball its face. While the machine warns it lies back
# on its hinge, so that nothing of the warning is behind it.

const Affixes := preload("res://src/combat/elite_affixes.gd")
const EliteMaterials := preload("res://src/combat/elite_attachment_materials.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Nemesis := preload("res://src/combat/nemesis.gd")

const NAME := &"CounterSign"
# Half as wide as the ball and a bit: larger than any lamp on a crew, smaller than the crown of an elite.
const RADIUS := 0.78
const RIM := 0.15
const BAR := 0.17
const BALL := 0.40
const THICK := 0.12
const POST := 0.55
const STOUTEST := 2.2
# An elite's crown stands under it.
const OVER_CROWN := 2.3
# How high some machines reach over their middle, at size 1. There the post is longer, so that the ring clears them.
const REACHES := {
	"ballast_heavy": 2.14, "catch_trap": 2.0, "deflector": 2.74, "dispatcher": 3.36, "drill_crew": 1.88,
	"line_cutter": 2.32, "lobber": 3.96, "mag_trapper": 3.41, "netcaster": 3.19, "pit_jaw": 0.26, "tail_loader": 1.32,
}
# It stands so far behind the middle, clear of a gate whose slab goes up. On an elite it stands on the crown.
const BEHIND := {"ballast_heavy": -0.8}
# How low the post has to begin where a machine has nothing right under the mount, at size 1. Elsewhere it begins in the
# machine as it is.
const FEET := {
	"anchor_crew": -0.3, "burrower": -0.7, "kite_drone": 0.2, "netcaster": 0.7, "pourer": 0.0, "prop_crew": 2.0,
	"toller": 1.4,
}
# How much of the post is below the mount, when it is as long as POST above it.
const SUNK := 0.5
const TURN_RATE := 7.0
const TIP_RATE := 14.0
const SEEN_TO_M := 95.0

var _machine: EnemyBase
var _lift := POST
var _deep := SUNK
var _face := MeshInstance3D.new()


# What the game says of a machine that has just come: a fresh sign, or none.
static func dress(enemy: Node3D, pilot: String, kind: String, world: int) -> void:
	take_off(enemy)
	if enemy is EnemyBase and Nemesis.wears_sign(pilot, kind, world):
		var _worn := mount(enemy as EnemyBase, enemy.has_meta("elite_affix"))


# Drawn once while the game loads, so that the first one in a fight costs nothing.
static func warm_view() -> Node3D:
	var view := Node3D.new()
	for mesh: ArrayMesh in [_post_mesh(), _face_mesh()]:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		view.add_child(part)
	return view


static func mount(machine: EnemyBase, elite := false) -> Node3D:
	take_off(machine)
	var sign_node := new()
	sign_node.name = NAME
	sign_node._machine = machine
	# The machine's own scale carries the sign, so the heights are those of size 1.
	var foot := Affixes.mount_y_for(machine.kind, machine.half_height / machine.body_size) + (OVER_CROWN if elite else 0.0)
	var reaches: float = REACHES.get(machine.kind, foot)
	sign_node.position = Vector3(0.0, foot, 0.0 if elite else BEHIND.get(machine.kind, 0.0))
	sign_node._lift = maxf(POST, reaches - foot)
	sign_node._deep = SUNK * sign_node._lift / POST
	# An elite's post begins in its crown.
	if not elite and FEET.has(machine.kind):
		var begins: float = FEET[machine.kind]
		sign_node._deep = foot - begins
	machine.add_child(sign_node)
	return sign_node


# A machine from the pool may still wear the one of its last life.
static func take_off(machine: Node3D) -> void:
	var worn := machine.get_node_or_null(NodePath(NAME))
	if worn != null:
		machine.remove_child(worn)
		worn.free()


func _ready() -> void:
	var post := MeshInstance3D.new()
	post.mesh = _post_mesh()
	_face.mesh = _face_mesh()
	# A long post is a stout one.
	var stout := clampf(_lift / POST, 1.0, STOUTEST)
	post.scale = Vector3(stout, (_lift + _deep) / (POST + SUNK), stout)
	post.position.y = _lift - POST * post.scale.y
	_face.position.y = _lift
	for part: MeshInstance3D in [post, _face]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = SEEN_TO_M
		part.visibility_range_end_margin = 5.0
		add_child(part)
	_look(1.0, 1.0)


func _process(delta: float) -> void:
	if _machine.is_dead():
		queue_free()
		return
	visible = not bool(_machine.get("hidden")) if "hidden" in _machine else true
	_look(1.0 - exp(-TURN_RATE * delta), 1.0 - exp(-TIP_RATE * delta))


# 1 while the face stands up, 0 while it lies flat.
func upright() -> float:
	return cos(_face.rotation.x)


func _look(turn: float, tip: float) -> void:
	var way := _machine.faced_ball() - _machine.global_position
	if Vector2(way.x, way.z).length() > 0.5:
		global_rotation = Vector3(0.0, lerp_angle(global_rotation.y, atan2(way.x, way.z), turn), 0.0)
	_face.rotation.x = lerpf(_face.rotation.x, -PI * 0.5 if _machine.gives_warning() else 0.0, tip)


static func _post_mesh() -> ArrayMesh:
	return EnemyModelKit.cached_mesh("counter_sign_post", _build_post)


static func _face_mesh() -> ArrayMesh:
	return EnemyModelKit.cached_mesh("counter_sign_face", _build_face)


static func _build_post() -> ArrayMesh:
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	iron.append_from(Affixes.bevel_cyl(0.08, 0.06, POST + SUNK), 0, Transform3D(Basis.IDENTITY, Vector3.UP * (POST - SUNK) * 0.5))
	return _commit([[iron, "ea_iron_dark"]])


# Its hinge is at the foot of the ring.
static func _build_face() -> ArrayMesh:
	var mid := Vector3.UP * RADIUS
	var steel := SurfaceTool.new()
	var iron := SurfaceTool.new()
	for tool: SurfaceTool in [steel, iron]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	steel.append_from(Affixes.bevel_ring(RADIUS - RIM * 0.5, THICK, RIM, 28), 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), mid))
	for side: float in [-1.0, 1.0]:
		steel.append_from(Affixes.bevel_box(Vector3(BAR, (RADIUS - 0.05) * 2.0, 0.07)), 0,
			Transform3D(Basis(Vector3.BACK, PI * 0.25), mid + Vector3.BACK * side * (BALL * 0.5 + 0.05)))
	var ball := []
	for i in 13:
		var a := PI * (i / 12.0 - 0.5)
		ball.append([sin(a) * BALL, cos(a) * BALL])
	iron.append_from(Affixes.lathe_mesh(ball, 24), 0, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.5)), mid))
	return _commit([[steel, "ea_ceramic"], [iron, "ea_iron_dark"]])


# The materials of an elite's crest read a colour on every point.
static func _commit(parts: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for part: Array in parts:
		var tool: SurfaceTool = part[0]
		tool.index()
		var arrays := tool.commit_to_arrays()
		var white := PackedColorArray()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var _n := white.resize(points.size())
		white.fill(Color.WHITE)
		arrays[Mesh.ARRAY_COLOR] = white
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, EliteMaterials.material_for(String(part[1])))
	return mesh
