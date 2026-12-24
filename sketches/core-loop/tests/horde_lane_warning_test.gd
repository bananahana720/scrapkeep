extends SceneTree

const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const SwarmRemnant := preload("res://src/combat/swarm_remnant.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Density := preload("res://src/presentation/density.gd")

var _t := T.new("horde_lane_warning_test")
var _stage := Node3D.new()
var _camera := Camera3D.new()


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Ledge:
	func height(_x: float, z: float) -> float:
		return clampf(z + 2.0, 0.0, 2.0) * 3.5 + maxf(z, 0.0) * 0.5


func _initialize() -> void:
	_run.call_deferred()


func _lane(seconds: float) -> Node3D:
	var lane := Telegraph.lane(_stage, Flat.new(), Threat.Type.LANE, Vector3.FORWARD * 5.5, Vector3.BACK,
		11.0, 2.8, 3.5, seconds)
	lane.lands_on_live = false
	return lane


# Is the mark on the floor, and painted as this kind?
func _lit(mark: Node3D, kind: int) -> bool:
	var light: MeshInstance3D = mark.light()
	return light != null and light.visible \
		and int((light.get_instance_shader_parameter("fill") as Vector4).y) == kind


func _fan(flight: float) -> Node3D:
	return Telegraph.secondary_wedge(_stage, Flat.new(), Threat.Type.INSTANT, Vector3.LEFT * 5.5,
		Vector3.RIGHT, 10.0, Lobber.CLUSTER_SPREAD_DEG * 0.5 + 6.0, Lobber.CLUSTER_TELEGRAPH, 3.5, flight)


class FloorProbe extends Threat.Painter:
	var samples := 0

	func sample(points: PackedVector2Array) -> PackedFloat64Array:
		samples += points.size()
		var heights := PackedFloat64Array()
		for point in points:
			heights.append(point.x + point.y)
		return heights

	func warning_heights() -> PackedFloat64Array:
		ground_many = sample
		var tris := PackedVector3Array([Vector3(2, 0, 3), Vector3(1, 0, 2), Vector3(2, 4, 3)])
		return _sample_heights([{"layer": "base", "abs": false, "tris": tris},
			{"layer": "under", "abs": false, "tris": tris}], ["under", "base"], true)


func _run() -> void:
	var floor_probe := FloorProbe.new()
	_t.eq("warning heights retain layer and triangle order", floor_probe.warning_heights(), PackedFloat64Array([5, 3, 5, 5, 3, 5]))
	_t.eq("stacked warning triangles sample each floor point once", floor_probe.samples, 2)
	floor_probe.free()
	var old_look := Threat.look()
	var old_fill := Density.last_published
	var had_horde := root.has_meta("horde_active")
	var old_horde = root.get_meta("horde_active", false)
	root.add_child(_stage)
	_stage.add_child(_camera)
	_camera.current = true
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 14.0
	_camera.position = Vector3(0, 18, 0)
	_camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	Threat.set_look("tape")
	Density.publish_fill_scale(Density.FILL_FLOOR)
	root.set_meta("horde_active", false)
	var solo := _lane(Chaser.WINDUP)
	_t.check("An isolated attacker keeps its ordinary outlined lane", _lit(solo, GroundLight.LANE))
	solo.free()
	root.set_meta("horde_active", true)
	for i in 25:
		var actor := Node3D.new()
		_stage.add_child(actor)
		actor.add_to_group("enemy")
	var ordinary := _lane(0.0)
	_t.check("Other lane attacks keep their own marks in a horde", _lit(ordinary, GroundLight.LANE))
	ordinary.free()
	var sweep := _fan(0.0)
	_t.check("A contact sweep keeps its own impact and border", sweep.lands_on_live and _lit(sweep, GroundLight.AREA))
	sweep.free()
	Threat.Painter.warm_env(_stage)
	var built := Threat.Painter.materials_built
	var lead := SwarmRemnant.new()
	lead.setup(null, Flat.new(), _stage, Callable(), 1.0)
	_stage.add_child(lead)
	lead.set_hitstop_frozen(true)
	lead.hide()
	var dive := lead.commit_formation_lane(Vector3.LEFT * 5.5, Vector3.RIGHT, 11.0, 2.8)
	dive.lands_on_live = false
	var rush := _lane(Chaser.WINDUP)
	rush.run_body(0.0, 2.4)
	var volley := _fan(Lobber.CLUSTER_FLIGHT)
	volley.hide()
	_t.check("The lobber warns in a fan and leaves the landing to its shells",
		not volley.lands_on_live and volley.contains(Vector3.ZERO) and not volley.contains(Vector3.BACK * 3.0))
	for mark in [rush, dive, volley]:
		var painter = mark.painter()
		_t.check("Crowd warnings drop the separate intersecting rails", painter.vertex_count("base") == 0)
		if mark != volley:
			_t.check("The attacking end still marks jump height", painter.vertex_count("fence") > 0 \
				and mark.screen_bound_box().end.y >= mark.reach_up)
			_t.check("The wind-up keeps its exact hit boundary", mark.contains(mark.end_point()) \
				and not mark.contains(mark.end_point() + mark.dir * 0.01))
		var passes := []
		for view: MeshInstance3D in painter.get_children():
			if view.get_instance_shader_parameter("phase") != null:
				passes.append(view)
		_t.check("The two passes share one folded mesh and material", passes.size() == 2 \
			and passes[0].mesh != null and passes[0].mesh == passes[1].mesh \
			and passes[0].material_override == passes[1].material_override)
	for hz in [60, 90, 120]:
		for tick in int(hz * 0.4) + 1:
			rush.set_progress(tick / (hz * Chaser.WINDUP))
			dive.set_progress(tick / (hz * Swarm.LOCK_WARN))
		_t.near("At %d Hz the lunge has 0.2 seconds left" % hz, rush.remaining_warn(), 0.2)
		_t.near("At %d Hz the formation has 0.8 seconds left" % hz, dive.remaining_warn(), 0.8)
	if DisplayServer.get_name() != "headless":
		await _pixels(rush, dive, volley)
	rush.set_progress(1.0)
	dive.set_progress(1.0)
	volley.set_progress(1.0)
	_t.eq("Crossing, charging and striking use warmed materials", Threat.Painter.materials_built, built)
	rush.free()
	volley.free()
	lead.drop_formation_lane()
	lead.free()
	if DisplayServer.get_name() != "headless":
		await _ledge_read()
	await _chaser_read()
	_stage.free()
	if had_horde:
		root.set_meta("horde_active", old_horde)
	else:
		root.remove_meta("horde_active")
	Density.publish_fill_scale(old_fill)
	Threat.set_look(old_look)
	await process_frame
	quit(_t.verdict())


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _sample(image: Image, x: float, z: float) -> Color:
	var screen := _camera.unproject_position(Vector3(x, Telegraph.LIFT, z))
	var at := Vector2i(screen * Vector2(image.get_size()) / root.get_visible_rect().size)
	return image.get_pixelv(at)


func _difference(a: Image, b: Image, x: float, z: float) -> float:
	var one := _sample(a, x, z)
	var two := _sample(b, x, z)
	return absf(one.r - two.r) + absf(one.g - two.g) + absf(one.b - two.b)


func _pixels(rush: Node3D, dive: Node3D, volley: Node3D) -> void:
	# The longer formation is further through its animation, yet still lands later.
	rush.set_progress(0.72)
	dive.set_progress(0.78)
	_t.check("Strike order differs from progress order", rush.progress < dive.progress and rush.remaining_warn() < dive.remaining_warn())
	for sign_x in [-1.0, 1.0]:
		_camera.position = Vector3(sign_x * 7.0, 18.0, 4.0)
		_camera.look_at(Vector3.ZERO)
		rush.hide()
		dive.hide()
		var bare := await _frame()
		dive.show()
		var late := await _frame()
		dive.hide()
		rush.show()
		var early := await _frame()
		dive.show()
		var crossing := await _frame()
		_t.check("The planted late border is visible on its own", _difference(late, bare, 0.0, 1.32) > 0.12)
		_t.check("The overlap takes one fill from the sooner strike", _difference(crossing, early, 0.0, 0.0) < 0.025 \
			and _difference(crossing, late, 0.0, 0.0) > 0.03)
		_t.check("A later border cannot cross that fill", _difference(crossing, early, 0.0, 1.32) < 0.025)
		_t.check("Only the outside perimeter remains", _difference(crossing, bare, 3.0, 1.32) > 0.12 \
			and _difference(crossing, bare, 3.0, 1.6) < 0.02)
		dive.set_progress(0.99)
		var swapped := await _frame()
		rush.hide()
		var first := await _frame()
		_t.check("The dive takes the crossing when it becomes imminent", _difference(swapped, first, 0.0, 0.0) < 0.025 \
			and _difference(swapped, early, 0.0, 0.0) > 0.03)
		dive.set_progress(0.78)
	# A 24 ms change is enough to move the dive ahead of the lunge. Waiting for
	# a full five percent of the animation would leave the wrong arrow on top.
	rush.show()
	rush.set_progress(0.55)
	dive.set_progress(0.77)
	var before := await _frame()
	dive.set_progress(0.79)
	var after := await _frame()
	rush.hide()
	var alone := await _frame()
	_t.check("A close change of order takes effect on the next frame",
		_difference(before, alone, 0.0, 0.71) > 0.15 and _difference(after, alone, 0.0, 0.71) < 0.025)
	dive.hide()
	var ground := await _frame()
	# The volley launches first but its shells still have to fly. Its border
	# should disappear inside the rush and remain visible beyond the crossing.
	volley.set_progress(0.99)
	volley.show()
	var fan := await _frame()
	rush.show()
	var mixed := await _frame()
	volley.hide()
	var lane := await _frame()
	var rim := 5.5 * tan(volley.half_angle) - 0.08
	_t.check("The volley border is present on its own", _difference(fan, ground, 0.0, rim) > 0.12)
	_t.check("An earlier launch cannot cover an earlier hit", volley.remaining_warn() < rush.remaining_warn() \
		and _difference(mixed, lane, 0.0, rim) < 0.025 and _difference(mixed, lane, 0.0, 0.0) < 0.025 \
		and _difference(mixed, fan, 3.0, 0.0) < 0.025 and _difference(mixed, ground, 3.0, 0.0) > 0.02)
	rush.set_progress(1.0)
	rush.run_body(8.0, 2.4)
	var charged := await _frame()
	_t.check("Spent dirt clears behind the moving body", _difference(charged, ground, 0.0, -2.0) < 0.02)
	_t.check("The body still warns ahead of contact", _difference(charged, ground, 0.0, 3.0) > 0.05)
	_t.check("The painted retreat changes no committed hit shape", rush.contains(Vector3(0.0, 0.0, -2.0)))


func _ledge_read() -> void:
	_camera.position = Vector3(0, 22, 0)
	_camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	var bare := await _frame()
	var lane := Telegraph.lane(_stage, Ledge.new(), Threat.Type.LANE, Vector3.FORWARD * 5.5, Vector3.BACK,
		11.0, 2.8, 3.5, Chaser.WINDUP)
	lane.set_progress(0.88)
	var marked := await _frame()
	for x in [0.0, 1.29]:
		_t.check("No fill or rim on the cliff at x=%.2f" % x, _difference(marked, bare, x, -1.0) < 0.02)
		_t.check("The warning continues up the walkable ramp at x=%.2f" % x,
			_difference(marked, bare, x, 2.0) > 0.04)
	lane.free()


func _chaser_read() -> void:
	# The pack rat and the owl still stand behind the "machines off" switch. This is their test.
	MachineBody.enabled = false
	var unit := Chaser.new()
	unit.setup(null, null, null, Callable(), 1.0)
	MachineBody.enabled = true
	_stage.add_child(unit)
	unit.rotation.y = PI
	var body := unit.visual_root().get_node("ChaserBody/ChaserBody") as MeshInstance3D
	var batch := HordeSkin.new().capture(unit.visual_root())
	for mesh: Mesh in [body.mesh, batch]:
		var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var hull := false
		var visor := false
		for color in colors:
			hull = hull or (color.b > color.r * 2.0 and color.b > 0.15)
			visor = visor or (color.r > 0.5 and color.g > 0.25 and color.b < 0.15)
		_t.check("Blue steel and the brass visor survive the distance change", hull and visor)
	if DisplayServer.get_name() == "headless":
		return
	_camera.position = Vector3(0, 0, 8)
	_camera.look_at(Vector3.ZERO)
	_camera.size = 3.5
	var key := DirectionalLight3D.new()
	_stage.add_child(key)
	key.rotation_degrees = Vector3(-35, -30, 0)
	unit.set_physics_process(false)
	var rest := await _frame()
	body.set_instance_shader_parameter("inst_emit_color", Color.WHITE)
	body.set_instance_shader_parameter("inst_emit_energy", 5.0)
	var warning := await _frame()
	var changed := _sample_share(warning, rest)
	_t.check("The warning reaches the lamps and leaves the painted housing in shade",
		changed > 0.01 and changed < 0.25, str(changed))
	unit.set_physics_process(true)
	unit.flash()
	await physics_frame
	await physics_frame
	unit.set_hitstop_frozen(true)
	unit.position = Vector3.ZERO
	_t.check("The sampled hit is near its peak", unit.flash_amount() > 0.83)
	var painted := await _frame()
	var flooded := body.get_active_material(0).duplicate() as ShaderMaterial
	flooded.set_shader_parameter("mask_reaction", false)
	body.set_surface_override_material(0, flooded)
	var control := _sample_share(await _frame())
	var masked := _sample_share(painted)
	_t.check("An unmasked hit washes out the whole face", control > 0.75, str(control))
	_t.check("The lit visor stays small enough to leave the armour and sight slit visible",
		masked > 0.01 and masked < 0.25, str(masked))


func _sample_share(image: Image, before: Image = null) -> float:
	var bright := 0
	for x in range(-10, 11):
		for y in range(-11, 17):
			var screen := _camera.unproject_position(Vector3(0.05 * x, 0.05 * y, 0.0))
			var at := Vector2i(screen * Vector2(image.get_size()) / root.get_visible_rect().size)
			var pixel := image.get_pixelv(at)
			if before != null:
				var prior := before.get_pixelv(at)
				if absf(pixel.r - prior.r) + absf(pixel.g - prior.g) + absf(pixel.b - prior.b) > 0.12:
					bright += 1
			elif minf(pixel.r, minf(pixel.g, pixel.b)) > 0.85:
				bright += 1
	return float(bright) / (21 * 28)
