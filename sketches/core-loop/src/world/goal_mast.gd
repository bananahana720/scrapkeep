extends Node3D

# The one amber lamp of the park: a yard mast that stands where the job is. Its lantern hangs from
# a bent arm, burns with a slow shutter beat, and can be seen across the whole park. The screen
# shows a lamp of its own only while this one is out of sight.

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Flare := preload("res://assets/shaders/goal_flare.gdshader")

const TALL_M := 26.0
const ARM_M := 5.0
const LANTERN_M := 2.0
# How far beside the place it stands, so that it is never in the way of what happens there.
const BESIDE_M := 13.0
const TRIES := 12
# On a gate its pole stands on the arch's post, this far beside the middle, and begins at the post's top.
const GATE_BESIDE_M := 4.25
const ARCH_TOP_M := 6.9
# A place that drifts less than this keeps its mast.
const MOVED_M := 40.0
# Lamp on, lamp half shut: a beat nothing else in the park has.
const BEAT_S := 2.4
const SHUT_S := 0.5
const SHUT := 0.25
const SWAY_RAD := 0.05
const SWAY_S := 3.1
const LOOK_S := 0.15
# A ray that ends this close to the lantern has reached it.
const REACH_M := 5.0
const CLEAR_M := Vector2(1.7, 3.2)
# High on a great building it has to be bigger to be read as a lamp.
const HUNG_SCALE := 1.6
const WORLD_MASK := 1
# Parks with a building tall enough to hang the lamp from: where its arm is bolted on, and the
# side it reaches out to. Every other park gets the mast.
const HANGS := {
	"park_pit": {"hangs": Vector3(0.0, 4.0, 249.0), "out": Vector3.FORWARD},
}
const LIGHT := Color("ff9a2e")

var _at := Vector3.INF
var _mast_parts: Array[Node3D] = []
var _arch_parts: Array[Node3D] = []
var _lantern: Node3D
var _flare: MeshInstance3D
var _glass: StandardMaterial3D
var _clock := 0.0
var _look := 0.0
var _seen := false


func _init() -> void:
	name = "GoalMast"
	visible = false


func _ready() -> void:
	_build()


# Hang the lamp from a building that already stands there: only the arm and the lantern show.
func hang_from(place: Dictionary) -> void:
	if visible and _at == place.hangs:
		return
	_at = place.hangs
	visible = true
	_seen = false
	_look = 0.0
	_show_pole([])
	scale = Vector3.ONE * HUNG_SCALE
	var out: Vector3 = place.out
	rotation.y = atan2(-out.z, out.x)
	global_position = _at - Vector3.UP * (TALL_M - 0.2) * HUNG_SCALE


# Raise it beside this place. `ground` gives the height of the floor at x, z.
func stand_at(at: Vector3, from: Vector3, ground: Callable) -> void:
	if visible and _at.distance_to(at) < MOVED_M:
		return
	_at = at
	visible = true
	_seen = false
	_look = 0.0
	_show_pole(_mast_parts)
	scale = Vector3.ONE
	global_position = beside(at, from, ground)
	# The arm stands across the way there, so that whoever comes sees the lamp hang from it.
	var to := at - from
	rotation.y = atan2(-to.z, to.x) + PI * 0.5


# Bolt it onto a gate: the pole stands on top of the arch's post, above every rolling ball, and the arm
# reaches back so that the lantern hangs over the arch.
func stand_over(at: Vector3, facing: Vector3) -> void:
	if visible and _at == at:
		return
	_at = at
	visible = true
	_seen = false
	_look = 0.0
	_show_pole(_arch_parts)
	scale = Vector3.ONE
	global_position = at + facing.cross(Vector3.UP).normalized() * GATE_BESIDE_M
	rotation.y = atan2(global_position.z - at.z, at.x - global_position.x)


func _show_pole(shown: Array[Node3D]) -> void:
	for part in _mast_parts + _arch_parts:
		part.visible = part in shown


func leave() -> void:
	visible = false
	_seen = false
	_at = Vector3.INF


func lamp_at() -> Vector3:
	return _lantern.global_position if _lantern != null else global_position


# How much of a sign at this place may show, from 0 to 1, so that it never stands before the lamp for this eye: nothing of
# it within CLEAR_M.x of the line of sight, all of it from CLEAR_M.y on.
func leaves_clear(sign_at: Vector3, eye: Vector3) -> float:
	if not visible or _lantern == null or _flare == null:
		return 1.0
	var near := Geometry3D.get_closest_point_to_segment(sign_at, eye, _flare.global_position)
	return smoothstep(CLEAR_M.x, CLEAR_M.y, near.distance_to(sign_at))


# Is the burning lamp itself in this picture, with nothing before it?
func seen(cam: Camera3D, delta: float) -> bool:
	if not visible or _lantern == null:
		return false
	_look -= delta
	if _look > 0.0:
		return _seen
	_look = LOOK_S
	var lamp := lamp_at()
	var screen := cam.get_viewport().get_visible_rect()
	_seen = not cam.is_position_behind(lamp) and screen.has_point(cam.unproject_position(lamp)) and _clear(cam, lamp)
	return _seen


func _clear(cam: Camera3D, lamp: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, lamp, WORLD_MASK)
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.position.distance_to(lamp) <= REACH_M


# The spot round the place whose floor is most level with it, the far side first.
static func beside(at: Vector3, from: Vector3, ground: Callable) -> Vector3:
	var away := Vector2(at.x - from.x, at.z - from.z)
	away = away.normalized() if away.length() > 0.1 else Vector2.RIGHT
	var floor_y: float = ground.call(at.x, at.z)
	var best := Vector3(at.x, floor_y, at.z)
	var least := INF
	for i in TRIES:
		var turn := TAU * float((i + 1) / 2) / TRIES * (1.0 if i % 2 == 0 else -1.0)
		var spot := Vector2(at.x, at.z) + away.rotated(turn) * BESIDE_M
		var y: float = ground.call(spot.x, spot.y)
		var wrong := absf(y - floor_y) + absf(turn) * 0.4
		if wrong < least:
			least = wrong
			best = Vector3(spot.x, y, spot.y)
	return best


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	var beat := fposmod(_clock, BEAT_S)
	var lit := 1.0
	if not MotionPrefs.reduced_motion:
		lit = 1.0 - (1.0 - SHUT) * sin(clampf((beat - BEAT_S + SHUT_S) / SHUT_S, 0.0, 1.0) * PI)
		_lantern.rotation.z = sin(_clock * TAU / SWAY_S) * SWAY_RAD
	_glass.emission_energy_multiplier = FlashGuard.info(1.6 * lit)
	_flare.set_instance_shader_parameter("lit", lit)


func _build() -> void:
	var steel := PropMeshes.weathered_material(Color("2b3335"), 0.6, 0.3)
	var enamel := PropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.6, 0.0)
	var bands := _part("Bands", _bands(), enamel)
	_mast_parts = [_part("Mast", _mast(), steel), bands]
	_arch_parts = [_part("ArchPole", _arch_pole(), steel), bands]
	for part: Node3D in [_mast_parts[0], _arch_parts[0], bands]:
		add_child(part)
	add_child(_part("Arm", _arm(), steel))
	_lantern = Node3D.new()
	_lantern.name = "Lantern"
	_lantern.position = Vector3(ARM_M, TALL_M - 1.0, 0.0)
	add_child(_lantern)
	_lantern.add_child(_part("Hood", _hood(), steel))
	_glass = PropMeshes.weathered_material(LIGHT, 0.4, 0.0).duplicate()
	_glass.emission_enabled = true
	_glass.emission = LIGHT
	_lantern.add_child(_part("Glass", _pane(), _glass))
	_flare = MeshInstance3D.new()
	_flare.name = "Flare"
	_flare.mesh = QuadMesh.new()
	var burn := ShaderMaterial.new()
	burn.shader = Flare
	burn.set_shader_parameter("light", LIGHT)
	_flare.material_override = burn
	_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flare.extra_cull_margin = 60.0
	_flare.position.y = -LANTERN_M
	_lantern.add_child(_flare)


static func _part(title: String, mesh: Mesh, paint: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = title
	view.mesh = mesh
	view.material_override = paint
	return view


static func _made(key: String, shape: Callable) -> ArrayMesh:
	return PropMeshes.cached_mesh("goal_mast:" + key, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		shape.call(st)
		return st.commit())


static func _mast() -> ArrayMesh:
	return _made("mast", func(st: SurfaceTool):
		PropMeshes.bevel_box(st, Vector3(0.0, 0.25, 0.0), Vector3(2.0, 0.9, 2.0), 0.08)
		PropMeshes.bevel_cyl(st, Vector3(0.0, TALL_M * 0.5, 0.0), 0.3, 0.19, TALL_M, 10)
		for i in 16:
			PropMeshes.bevel_box(st, Vector3(0.0, 3.0 + i * 1.3, 0.0), Vector3(0.1, 0.1, 1.1), 0.02))


static func _arch_pole() -> ArrayMesh:
	return _made("arch_pole", func(st: SurfaceTool):
		PropMeshes.bevel_box(st, Vector3(0.0, ARCH_TOP_M + 0.35, 0.0), Vector3(1.1, 0.7, 1.1), 0.08)
		var tall := TALL_M - ARCH_TOP_M
		PropMeshes.bevel_cyl(st, Vector3(0.0, ARCH_TOP_M + tall * 0.5, 0.0), 0.26, 0.19, tall, 10))


static func _arm() -> ArrayMesh:
	return _made("arm", func(st: SurfaceTool):
		var arm := Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(ARM_M * 0.5, TALL_M - 0.2, 0.0))
		PropMeshes.bevel_cyl(st, Vector3.ZERO, 0.13, 0.13, ARM_M + 0.5, 8, 0.03, 0.5, arm)
		var stay_from := Vector3(0.0, TALL_M - 2.8, 0.0)
		var stay_to := Vector3(ARM_M * 0.72, TALL_M - 0.3, 0.0)
		var lean := (stay_to - stay_from).normalized()
		var stay := Transform3D(Basis(lean.cross(Vector3.BACK), lean, Vector3.BACK), (stay_from + stay_to) * 0.5)
		PropMeshes.bevel_cyl(st, Vector3.ZERO, 0.08, 0.08, stay_from.distance_to(stay_to), 6, 0.02, 0.5, stay))


# Three cream bands, so that the mast is told from every other post by day and in grey.
static func _bands() -> ArrayMesh:
	return _made("bands", func(st: SurfaceTool):
		for i in 3:
			PropMeshes.bevel_cyl(st, Vector3(0.0, TALL_M - 5.0 - i * 2.6, 0.0), 0.33, 0.32, 1.3, 10))


static func _hood() -> ArrayMesh:
	return _made("hood", func(st: SurfaceTool):
		PropMeshes.bevel_cyl(st, Vector3(0.0, 0.35, 0.0), 0.05, 0.05, 1.0, 6)
		PropMeshes.bevel_cyl(st, Vector3(0.0, -LANTERN_M * 0.35, 0.0), 0.95, 0.22, 0.55, 12)
		PropMeshes.bevel_cyl(st, Vector3(0.0, -LANTERN_M * 1.36, 0.0), 0.5, 0.5, 0.14, 12)
		for i in 4:
			var out := Vector3(cos(TAU * i / 4.0 + 0.4), 0.0, sin(TAU * i / 4.0 + 0.4)) * 0.58
			PropMeshes.bevel_box(st, out + Vector3(0.0, -LANTERN_M * 0.95, 0.0), Vector3(0.08, LANTERN_M * 0.86, 0.08), 0.02))


static func _pane() -> ArrayMesh:
	return _made("pane", func(st: SurfaceTool):
		PropMeshes.bevel_cyl(st, Vector3(0.0, -LANTERN_M * 0.92, 0.0), 0.44, 0.5, LANTERN_M * 0.76, 12))
