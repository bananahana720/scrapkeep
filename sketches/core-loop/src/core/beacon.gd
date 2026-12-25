extends Node3D

const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MaterialSlots := preload("res://src/presentation/material_slots.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const ROSTER_DIG_PATH := "res://src/combat/roster_dig.gd"


enum { IDLE, CHARGING, READY }

const MAST_HEIGHT := 18.0
const FRAME_PATH := "res://assets/models/lantern_beacon_frame.glb"
const LENS_PATH := "res://assets/models/lantern_beacon_lens.glb"
const LANTERN_BULB_RADIUS := 0.6
const DIG_DRAIN_BUDGET_USEC := 8000
# The line on the ground where a Warden's fight begins: as wide in every park, seen only by a ball that comes near it.
# Its width on the ground close by. From further away the shader widens it, so that it never gets too thin to see.
const RING_SHADER := preload("res://assets/shaders/ring_line.gdshader")
const RING_WIDTH_M := 0.3
const RING_MOST_M := 1.5
const RING_LEAST_PX := 3.0
const RING_SOFT_M := 0.06
const RING_STEP_M := 1.5
const RING_LIFT_M := 0.09
const RING_SHOW_M := 45.0
const RING_HIDE_M := 60.0
const RING_FADE_S := 0.5
const RING_COLOUR := Palette.LEDGER
const RING_EDGE_COLOUR := Color("2b231b")
# The charge stands up round the ring as fins, one after another. What is left to do stays flat on the ground, so how far it
# is reads without the colour.
const FINS := 64
const FIN_SIZE := Vector3(0.24, 1.8, 0.62)

static var _packed_models: Dictionary = {}
static var _slot_materials: Dictionary = {}
static var _shared_mast_cyl: CylinderMesh
static var _shared_mast_mat: StandardMaterial3D
static var _shared_lantern_bulb: ArrayMesh
static var _shared_mast_bulb: ArrayMesh
static var _shared_fin: ArrayMesh
static var _roster_dig = null


static func reset_for_tests() -> void:
	_packed_models.clear()
	_slot_materials.clear()
	_shared_mast_cyl = null
	_shared_mast_mat = null
	_shared_lantern_bulb = null
	_shared_mast_bulb = null
	_shared_fin = null
	_roster_dig = null
	PropMeshes.reset_for_tests()


static func _dig_roster():
	if _roster_dig == null and ResourceLoader.exists(ROSTER_DIG_PATH):
		_roster_dig = load(ROSTER_DIG_PATH)
	return _roster_dig

var phase := IDLE
var progress := 0.0
var duration := 25.0
var radius := 30.0
# How high over the ground a ball may be and still count as arrived while the Warden stands.
var start_high_m := INF
var sealed := true
var authored := true

var _ring_material: ShaderMaterial
var _core_material: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_retired := false
var _ring_left_out := false
var _ring_near := false
var _ring_charged := false
var _ring_shown := 0.0
var _fin_material: StandardMaterial3D
var _fins: MultiMeshInstance3D
var _fin_stands: Array[Transform3D] = []
var _first_fin := 0
var _core: MeshInstance3D
var _collar: MeshInstance3D
var _mast_proxy: MeshInstance3D
var _signal_spire: MeshInstance3D
var _state_views: Array[MeshInstance3D] = []
var _frame_views: Array[MeshInstance3D] = []
var _lens_centre := Vector3.ZERO
var _clamp_seat: Node3D
var _last_tint := Color(-1.0, -1.0, -1.0, -1.0)
var _last_f := -1.0
var _dig_drain_pending := false
var _dispatcher_warmed := false


func setup() -> void:
	_last_tint = Color(-1.0, -1.0, -1.0, -1.0)
	_last_f = -1.0
	var tint := tint_color()
	var lantern := authored and _lantern()
	if not lantern:
		var mast := MeshInstance3D.new()
		mast.name = "MastProxy"
		mast.mesh = _mast_mesh()
		mast.material_override = _mast_material()
		mast.position = Vector3.UP * MAST_HEIGHT * 0.5
		mast.visible = false
		mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mast)
		_mast_proxy = mast

		var spire := MeshInstance3D.new()
		spire.name = "SignalSpire"
		spire.mesh = _spire_mesh()
		spire.material_override = _mast_material()
		spire.position = Vector3.UP * MAST_HEIGHT * 0.5
		add_child(spire)
		_signal_spire = spire

	_core_material = Palette.solid(tint, 0.5)
	_core = MeshInstance3D.new()
	_core.name = "FresnelCore"
	_core.mesh = _bulb_mesh(lantern)
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A launched rider can pass right through the lantern. Keep its bright
	# centre outside the chase boom, including the return trip.
	_core.visibility_range_begin = 10.0
	_core.visibility_range_begin_margin = 1.0
	_core.material_override = _core_material
	_core.position = _lens_centre if lantern else Vector3.UP * (MAST_HEIGHT + 1.5)
	add_child(_core)

	if not lantern:
		var cage := MeshInstance3D.new()
		cage.name = "FresnelCage"
		cage.mesh = _fresnel_cage_mesh()
		cage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cage.material_override = _cage_material()
		cage.position = _core.position
		add_child(cage)

	_collar = MeshInstance3D.new()
	_collar.name = "ReadinessCollar"
	_collar.mesh = _collar_mesh()
	_collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_collar.material_override = _core_material
	_collar.position = Vector3.UP * (0.35 if lantern else MAST_HEIGHT - 0.35)
	_collar.scale = Vector3.ONE * (1.2 if lantern else 1.55)
	add_child(_collar)

	_paint_state(tint)

	_ring = _ring_view()
	_ring.name = "ReadinessRing"
	_ring.visible = false
	_ring_material = _ring.material_override
	# A plain node passes on neither place nor hiding: where the mast is out of sight, the line is still drawn.
	var ground := Node.new()
	ground.name = "Ground"
	add_child(ground)
	ground.add_child(_ring)

	_fins = MultiMeshInstance3D.new()
	_fins.name = "ChargeFins"
	_fins.multimesh = MultiMesh.new()
	_fins.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_fins.multimesh.mesh = _fin_mesh()
	_fins.multimesh.instance_count = FINS
	_fins.multimesh.visible_instance_count = 0
	_fins.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fin_material = Palette.unshaded(Color(RING_COLOUR, 0.35))
	_fin_material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_fin_material.distance_fade_min_distance = 3.0
	_fin_material.distance_fade_max_distance = 7.0
	_fins.material_override = _fin_material
	ground.add_child(_fins)


static func _ring_view() -> MeshInstance3D:
	var paint := ShaderMaterial.new()
	paint.shader = RING_SHADER
	paint.set_shader_parameter("colour", RING_COLOUR)
	paint.set_shader_parameter("edge_colour", RING_EDGE_COLOUR)
	paint.set_shader_parameter("mesh_m", RING_WIDTH_M)
	paint.set_shader_parameter("most_m", RING_MOST_M)
	paint.set_shader_parameter("least_px", RING_LEAST_PX)
	var view := MeshInstance3D.new()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.material_override = paint
	return view


# A small line to draw behind the loading cover. A plain quad has other vertices and would make another pipeline ready.
static func warm_view() -> MeshInstance3D:
	var view := _ring_view()
	view.mesh = _ring_line(Vector3.ZERO, RING_MOST_M, null)
	return view


static func _mast_mesh() -> CylinderMesh:
	if _shared_mast_cyl == null:
		_shared_mast_cyl = CylinderMesh.new()
		_shared_mast_cyl.top_radius = 0.5
		_shared_mast_cyl.bottom_radius = 1.1
		_shared_mast_cyl.height = MAST_HEIGHT
	return _shared_mast_cyl


static func _spire_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h := MAST_HEIGHT * 0.5
	PropMeshes.bevel_cyl(st, Vector3(0.0, -half_h + 0.45, 0.0), 1.55, 1.32, 0.9, 8, 0.08, 0.5)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, 1.08, 0.48, MAST_HEIGHT - 0.6, 8, 0.06, 0.35)
	for frac in [0.22, 0.48, 0.74, 0.96]:
		var y := lerpf(-half_h, half_h, float(frac))
		var r := lerpf(1.12, 0.54, float(frac))
		PropMeshes.bevel_cyl(st, Vector3(0.0, y, 0.0), r + 0.24, r + 0.24, 0.36, 8, 0.05, 0.6)
	PropMeshes.bevel_cyl(st, Vector3(0.0, half_h + 0.08, 0.0), 1.25, 1.38, 0.34, 8, 0.06, 0.5)
	for k in 4:
		var a := TAU * float(k) / 4.0 + PI * 0.25
		var c := cos(a)
		var s := sin(a)
		var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(c * 0.92, -half_h + 3.2, s * 0.92))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.18, 6.2, 0.24), 0.03, 0.5, xf)
	st.generate_tangents()
	return st.commit()


static func _mast_material() -> StandardMaterial3D:
	if _shared_mast_mat == null:
		_shared_mast_mat = Palette.solid(Palette.COPPER)
		_shared_mast_mat.roughness = 0.48
		_shared_mast_mat.metallic = 0.42
	return _shared_mast_mat


static func _cage_material() -> StandardMaterial3D:
	return PropMeshes.weathered_material(Palette.CHARCOAL, 0.52, 0.5, 0.0, "beacon_cage", false)


static func _build_fresnel_mesh(radius_m: float, height_m: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh := height_m * 0.5
	PropMeshes.bevel_cyl(st, Vector3(0.0, -hh * 0.72, 0.0), radius_m * 0.42, radius_m * 0.88, hh * 0.56, 12, radius_m * 0.06, 0.8)
	PropMeshes.bevel_cyl(st, Vector3(0.0, -hh * 0.28, 0.0), radius_m * 0.94, radius_m * 1.04, hh * 0.36, 12, radius_m * 0.05, 0.8)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, radius_m * 1.12, radius_m * 1.12, hh * 0.28, 12, radius_m * 0.04, 0.8)
	PropMeshes.bevel_cyl(st, Vector3(0.0, hh * 0.28, 0.0), radius_m * 1.04, radius_m * 0.94, hh * 0.36, 12, radius_m * 0.05, 0.8)
	PropMeshes.bevel_cyl(st, Vector3(0.0, hh * 0.72, 0.0), radius_m * 0.88, radius_m * 0.38, hh * 0.56, 12, radius_m * 0.06, 0.8)
	st.generate_tangents()
	return st.commit()


static func _bulb_mesh(lantern: bool) -> ArrayMesh:
	if lantern:
		if _shared_lantern_bulb == null:
			_shared_lantern_bulb = _build_fresnel_mesh(LANTERN_BULB_RADIUS, LANTERN_BULB_RADIUS * 2.1)
		return _shared_lantern_bulb
	if _shared_mast_bulb == null:
		_shared_mast_bulb = _build_fresnel_mesh(1.32, 2.75)
	return _shared_mast_bulb


static func _fresnel_cage_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3(0.0, -2.35, 0.0), 2.55, 2.45, 0.38, 12, 0.06, 0.6)
	PropMeshes.bevel_cyl(st, Vector3(0.0, 2.40, 0.0), 2.45, 1.55, 0.58, 12, 0.06, 0.6)
	PropMeshes.bevel_cyl(st, Vector3(0.0, 3.05, 0.0), 0.38, 0.08, 0.92, 8, 0.03, 0.6)
	for k in 6:
		var a := TAU * float(k) / 6.0
		var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 2.42, 0.0, sin(a) * 2.42))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.24, 4.65, 0.26), 0.04, 0.6, xf)
	st.generate_tangents()
	return st.commit()


static func _fin_mesh() -> ArrayMesh:
	if _shared_fin == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3.ONE, 0.08)
		_shared_fin = st.commit()
	return _shared_fin


# One stand for each fin, along the ground between its two ends.
func _stand_fins(terrain) -> void:
	var feet := PackedVector2Array()
	for i in FINS:
		for end: float in [-0.5, 0.5]:
			feet.append(Vector2.from_angle(TAU * (i + end * FIN_SIZE.z) / FINS) * radius)
	var heights := PackedFloat64Array()
	heights.resize(feet.size())
	if terrain != null:
		heights = terrain.heights(Transform2D(0.0, Vector2(global_position.x, global_position.z)) * feet)
	else:
		heights.fill(global_position.y)
	_fin_stands.clear()
	for i in FINS:
		var a := Vector3(feet[i * 2].x, heights[i * 2] - global_position.y, feet[i * 2].y)
		var b := Vector3(feet[i * 2 + 1].x, heights[i * 2 + 1] - global_position.y, feet[i * 2 + 1].y)
		var out := Vector3(a.x + b.x, 0.0, a.z + b.z).normalized()
		_fin_stands.append(Transform3D(Basis(out * FIN_SIZE.x, Vector3.UP * FIN_SIZE.y, b - a), (a + b) * 0.5 + Vector3.UP * FIN_SIZE.y * 0.5))
	_start_charge(global_position + Vector3.LEFT)


# The charge starts on the far side of the beacon, where a rider who has just come in is looking, and closes round them from
# both sides. A clock that runs one way would do half of its work behind their back.
func _start_charge(ball: Vector3) -> void:
	var far := Vector2(global_position.x - ball.x, global_position.z - ball.z)
	_first_fin = posmod(roundi(far.angle() / TAU * FINS), FINS)
	for i in FINS:
		_fins.multimesh.set_instance_transform(i, _fin_stands[_nth_fin(i)])


# The stand of the fin that rises as number `i`: one to the left, one to the right, and so on.
func _nth_fin(i: int) -> int:
	return posmod(_first_fin + (i + 1) / 2 * (1 if i % 2 == 1 else -1), FINS)


# Where the fins stand that are up now, in the order they rose, from the beacon's foot.
func fins_up() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in (_fins.multimesh.visible_instance_count if _fins.visible else 0):
		out.append(_fin_stands[_nth_fin(i)])
	return out


static func _collar_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 6:
		var a := TAU * float(k) / 6.0
		var xf := Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, 0.22), Vector3(cos(a) * 1.15, 0.0, sin(a) * 1.15))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.16, 0.24, 0.68), 0.03, 0.8, xf)
	st.generate_tangents()
	return st.commit()


func _process(delta: float) -> void:
	if is_instance_valid(_signal_spire) and is_instance_valid(_mast_proxy):
		_signal_spire.visible = _mast_proxy.layers != 0
	if is_instance_valid(_collar) and not MotionPrefs.reduced_motion:
		var spin := 0.35 if sealed else (0.9 + fraction() * 2.2)
		if phase == READY:
			spin = 2.6
		_collar.rotation.y += spin * delta
	if not _dig_drain_pending:
		return
	if drain_dig_burst(DIG_DRAIN_BUDGET_USEC):
		_dig_drain_pending = false


func begin_dig_drain() -> void:
	var dig = _dig_roster()
	_dig_drain_pending = not (_dispatcher_warmed and (dig == null or dig.drain_complete()))


func drain_dig_burst(budget_usec: int = DIG_DRAIN_BUDGET_USEC) -> bool:
	var start := Time.get_ticks_usec()
	var dig = _dig_roster()
	if not _dispatcher_warmed:
		Dispatcher.warm_shared()
		_dispatcher_warmed = true
		if Time.get_ticks_usec() - start >= budget_usec:
			return dig == null or dig.drain_complete()
	if dig == null:
		return true
	var remaining := maxi(budget_usec - (Time.get_ticks_usec() - start), 500)
	var step: Dictionary = dig.tile_drain_step(remaining)
	return bool(step.get("done", dig.drain_complete()))


func _lantern() -> bool:
	var frame := _model(FRAME_PATH)
	var lens := _model(LENS_PATH)
	var socket: Node3D = frame.find_child("socket_lens", true, false) as Node3D if frame != null else null
	var seat: Node3D = frame.find_child("socket_clamp", true, false) as Node3D if frame != null else null
	if frame == null or lens == null or socket == null or seat == null:
		for node in [frame, lens]:
			if node != null:
				node.free()
		push_warning("beacon: lantern GLB, socket_lens or socket_clamp missing, the beacon builds its mast")
		return false
	_clamp_seat = seat
	frame.name = "LanternFrame"
	lens.name = "LanternLens"
	add_child(frame)
	lens.transform = RecipeProps.relative_transform(socket, frame)
	add_child(lens)
	for root: Node3D in [frame, lens]:
		for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if view.mesh == null or view.mesh.get_surface_count() == 0:
				continue
			var source := view.mesh.surface_get_material(0)
			var slot := String(source.resource_name) if source != null else ""
			var path := String(MaterialSlots.row(slot).get("path", ""))
			if not path.is_empty():
				if not _slot_materials.has(path):
					_slot_materials[path] = load(path) if ResourceLoader.exists(path) else null
				if _slot_materials[path] != null:
					view.material_override = _slot_materials[path]
			if root == frame:
				_frame_views.append(view)
			if slot == "steel":
				_state_views.append(view)
			if root == lens:
				_lens_centre = lens.transform * RecipeProps.relative_transform(view, lens) * view.mesh.get_aabb().get_center()
	for shell in RecipeProps.shells("lantern_beacon", self, Transform3D.IDENTITY):
		var view := shell as MeshInstance3D
		_frame_views.append(view)
		if view.get_surface_override_material(0) == RecipeProps.slot_material("steel"):
			_state_views.append(view)
	return true


func clamp_seat() -> Node3D:
	return _clamp_seat


static func _model(path: String) -> Node3D:
	if not _packed_models.has(path):
		_packed_models[path] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	var packed: PackedScene = _packed_models[path]
	return packed.instantiate() as Node3D if packed != null else null


func _paint_state(tint: Color) -> void:
	for view in _state_views:
		view.set_instance_shader_parameter("state_tint", tint)


# A flat band that follows the ground, its outer edge on the ring. Both edges run out to nothing and the paint is
# worn thinner in places. The mast can be deep in a pit, so the heights are the ground's own.
static func _ring_line(centre: Vector3, ring_radius: float, terrain) -> ArrayMesh:
	var half := RING_WIDTH_M * 0.5
	var middle := ring_radius - half
	var sides := [-1.0, -1.0 + RING_SOFT_M / half, 1.0 - RING_SOFT_M / half, 1.0]
	# The last two are only measured: how the ground goes on where the shader widens the line.
	var across := sides.map(func(side: float): return middle + side * half) + [middle - RING_MOST_M * 0.5, middle + RING_MOST_M * 0.5]
	var steps := maxi(24, ceili(TAU * ring_radius / RING_STEP_M))
	var feet := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for i in steps:
		var way := Vector2.from_angle(TAU * i / steps)
		var paint := 0.8 + 0.2 * sin(i * 0.9) * sin(i * 0.37 + 1.0)
		for k in across.size():
			feet.append(way * across[k])
		for k in 4:
			colours.append(Color(paint, paint, paint))
		for k in 3:
			var a := i * 4 + k
			var b := (i + 1) % steps * 4 + k
			indices.append_array([a, a + 1, b, b, a + 1, b + 1])
	var heights := PackedFloat64Array()
	if terrain != null:
		heights = terrain.heights(Transform2D(0.0, Vector2(centre.x, centre.z)) * feet)
	else:
		heights.resize(feet.size())
		heights.fill(centre.y)
	var vertices := PackedVector3Array()
	var places := PackedVector2Array()
	for i in steps:
		var first := i * across.size()
		for k in 4:
			vertices.append(Vector3(feet[first + k].x, heights[first + k] - centre.y, feet[first + k].y))
			var edge := 0 if k < 2 else 3
			places.append(Vector2(sides[k], (heights[first + (4 if k < 2 else 5)] - heights[first + edge]) / (RING_MOST_M * 0.5 - half)))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = mesh.get_aabb().grow(RING_MOST_M)
	return mesh


func place(at: Vector3, seconds: float, ring_radius: float, terrain = null, with_ring := true) -> void:
	show()
	global_position = at
	duration = seconds
	radius = ring_radius
	phase = IDLE
	progress = 0.0
	sealed = true
	_last_tint = Color(-1.0, -1.0, -1.0, -1.0)
	_last_f = -1.0
	# The caisson occupies the beacon seat. Its lantern still lights, but
	# its steel uprights would cut across every trip over the knock plate.
	var plate: bool = terrain != null and terrain.has_method("return_courses") and not terrain.return_courses().is_empty()
	for frame in _frame_views:
		frame.visible = not plate
	_ring_retired = false
	_ring_left_out = not with_ring
	_ring_near = false
	_ring_charged = false
	_ring_shown = 0.0
	_ring.global_position = at + Vector3.UP * RING_LIFT_M
	_ring.mesh = _ring_line(at, radius, terrain) if with_ring else null
	_paint_ring()
	_fins.global_position = at
	_stand_fins(terrain)
	begin_dig_drain()
	_refresh()


func state_id() -> String:
	return "beacon_sealed" if sealed else "beacon_open"


func tint_color() -> Color:
	return EventKinds.state_color(state_id())


func in_ring(ball: Vector3) -> bool:
	return Vector2(ball.x - global_position.x, ball.z - global_position.z).length() <= radius


# Over whichever is higher, the ground under the ball or the beacon's own foot.
func low_enough(ball: Vector3, ground_y: float) -> bool:
	return ball.y - maxf(ground_y, global_position.y) <= start_high_m


# How far the ball is from the ring's line, inside or outside, seen from above.
func _ring_gap(ball: Vector3) -> float:
	return absf(Vector2(ball.x - global_position.x, ball.z - global_position.z).length() - radius)


func _ring_wanted() -> bool:
	return phase != READY and not _ring_retired and not _ring_left_out and (_ring_near or _ring_charged)


func _show_fins() -> void:
	_fins.visible = phase != READY and not _ring_retired and not _ring_left_out


func _physics_process(delta: float) -> void:
	var shown := move_toward(_ring_shown, float(_ring_wanted()), delta / RING_FADE_S)
	if shown != _ring_shown:
		_ring_shown = shown
		_paint_ring()


func _paint_ring() -> void:
	_ring.visible = _ring_shown > 0.0
	_ring_material.set_shader_parameter("shown", (0.6 + fraction() * 0.35) * _ring_shown)


func fraction() -> float:
	return clampf(progress / maxf(0.01, duration), 0.0, 1.0)


# `low` is false for a ball that only passes far overhead: before the fight that is no arrival.
func advance(delta: float, ball: Vector3, is_sealed := false, low := true) -> bool:
	if phase == READY:
		return false
	var was_sealed := sealed
	sealed = is_sealed
	if was_sealed != sealed:
		_refresh()
	_ring_near = _ring_gap(ball) <= (RING_HIDE_M if _ring_near else RING_SHOW_M)
	_ring_charged = not is_sealed and in_ring(ball)
	if not in_ring(ball) or (is_sealed and not low):
		return false
	if phase == IDLE and progress <= 0.0:
		_start_charge(ball)
	phase = CHARGING
	if is_sealed:
		return false
	progress = minf(duration, progress + delta)
	_refresh()
	if progress >= duration:
		phase = READY
		_show_fins()
		return true
	return false


# The line itself, for whoever needs to know whether it is drawn.
func ring_line() -> MeshInstance3D:
	return _ring


# The fight has begun, so the line has said all it had to say. The next place() brings it back.
# The lantern and the capture volume go on until the exit opens.
func retire_ring() -> void:
	_ring_retired = true
	_show_fins()


func show_progress(value: float) -> void:
	progress = clampf(value, 0.0, duration)
	_refresh()


func open() -> void:
	phase = READY
	sealed = false
	show_progress(duration)


func _refresh() -> void:
	if _core_material == null:
		return
	_show_fins()
	var f := fraction()
	var tint := tint_color()
	var tint_changed := tint != _last_tint
	var f_changed := not is_equal_approx(f, _last_f)
	if not tint_changed and not f_changed:
		return
	if tint_changed:
		_last_tint = tint
		_core_material.albedo_color = tint
		_core_material.emission = tint
		_paint_state(tint)
	if f_changed:
		_last_f = f
		_core_material.emission_energy_multiplier = FlashGuard.spike(0.5, 0.5 + f * 6.0)
		_core.scale = Vector3.ONE * (1.0 + f * 0.6)
		_paint_ring()
		_fins.multimesh.visible_instance_count = ceili(f * FINS)
		_fin_material.albedo_color.a = 0.35 + f * 0.6
