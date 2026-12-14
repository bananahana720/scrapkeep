extends SceneTree

const T := preload("res://tests/support/t.gd")
const Flight := preload("res://src/presentation/pickup_flight.gd")
const Budget := preload("res://src/presentation/fx_budget.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

var _t := T.new("pickup_flight_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var flight := Flight.new()
	root.add_child(flight)
	var batches := flight.get_children()
	var plates: MultiMesh = flight.get_node("Plates").multimesh
	var gears: MultiMesh = flight.get_node("Gears").multimesh
	var traces: MultiMesh = flight.get_node("Traces").multimesh
	_t.eq("three bounded draws", batches.size(), Budget.ceiling("pickup_flight"))
	_t.check("batches idle until a real credit", not flight.visible and batches.all(func(c): return c.multimesh.visible_instance_count == 0))
	_t.check("warnings draw over the flight", batches.all(func(c): return c.material_override.render_priority < Threat.LINE_UNDER_PRIORITY))
	_t.check("batches never interpolate across payouts", batches.all(func(c): return not c.is_physics_interpolated()))
	_t.check("stamped parts have depth and distinct outlines", plates.mesh.get_aabb().size.z > 0.25
		and gears.mesh.get_aabb().size.z > 0.25 and gears.mesh.surface_get_array_len(0) > plates.mesh.surface_get_array_len(0))
	_t.check("a full batch of cog teeth and hubs stays within 5120 triangles",
		gears.mesh.surface_get_array_index_len(0) * gears.instance_count <= 5120 * 3)
	var faces := gears.mesh.get_faces()
	var intact := not faces.is_empty()
	for i in range(0, faces.size(), 3):
		var normal := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		intact = intact and normal.length_squared() > 0.000001 \
			and Geometry3D.segment_intersects_triangle(Vector3.BACK, Vector3.FORWARD, faces[i], faces[i + 1], faces[i + 2]) == null
	_t.check("cog faces have area and leave the axle hole open", intact)
	for hz in [60, 90, 120]:
		flight.clear()
		var dt := 1.0 / float(hz)
		flight.credit(Vector3.RIGHT, 3, 0, false)
		flight.credit(Vector3.ZERO, 0, 3, false)
		var first_arrival := -1.0
		var last_arrival := -1.0
		var flash := false
		var full := false
		var staggered := false
		var expire := Flight.THROW + Flight.RETURN + 5 * Flight.STAGGER + Flight.GLINT
		for tick in range(1, ceili(expire * hz) + 2):
			var age := tick * dt
			var ball := Vector3(sin(age * 3.0), 0.0, -age * 23.0)
			flight.step(dt, ball, Basis.IDENTITY, Vector3.ONE)
			var visible_parts := gears.visible_instance_count + plates.visible_instance_count
			if visible_parts == 6:
				full = true
			elif full and visible_parts > 0:
				staggered = true
				if first_arrival < 0.0:
					first_arrival = age
			elif full and visible_parts == 0 and last_arrival < 0.0:
				last_arrival = age
				flash = traces.visible_instance_count > 0
		_t.check("both materials launch and return in succession at %d Hz" % hz, full and staggered and flash)
		_t.near("first catch at %d Hz" % hz, first_arrival, Flight.THROW + Flight.RETURN, dt + 0.0001)
		_t.near("last catch at %d Hz" % hz, last_arrival, Flight.THROW + Flight.RETURN + 5 * Flight.STAGGER, dt + 0.0001)
		_t.check("glints expire at %d Hz" % hz, not flight.visible and traces.visible_instance_count == 0)
	_follow_ball(flight)
	flight.clear()
	flight.credit(Vector3.ONE, 1, 0, false)
	flight.step(Flight.THROW + Flight.RETURN + Flight.GLINT + 0.001, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	_t.check("a lone plate retires with its own glint", not flight.visible)
	for i in 100:
		flight.credit(Vector3.ONE, 1, 1, true)
	flight.step(0.15, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	_t.check("one crowded handful for simultaneous ticks", plates.visible_instance_count == 2 and gears.visible_instance_count == 2)
	for i in 100:
		flight.credit(Vector3.RIGHT * i * 10.0, 99, 99, false)
	flight.step(0.15, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	var full_storm := 2 + (Flight.PACKETS - 1) * Flight.PER_KIND
	_t.check("a pickup storm fills the prebuilt batches", flight.get_children() == batches
		and plates.visible_instance_count == full_storm and gears.visible_instance_count == full_storm)
	flight.clear()
	_t.check("stage clear interrupts flights", not flight.visible and batches.all(func(c): return c.multimesh.visible_instance_count == 0))
	flight.free()
	quit(_t.verdict())


func _follow_ball(flight: Flight) -> void:
	flight.clear()
	var view := Basis(Vector3.UP, 0.6)
	var ball := Vector3(12.0, 1.0, 14.0)
	flight.credit(Vector3.ZERO, 1, 0, false)
	flight.step(0.15, Vector3.RIGHT, Basis.IDENTITY, Vector3.ONE)
	flight.credit(ball - Vector3.RIGHT, 2, 1, false)
	flight.step(0.16, ball, view, Vector3.ONE)
	var plate: ShaderMaterial = flight.get_node("Plates").material_override
	var origins: PackedVector4Array = plate.get_shader_parameter("flights")
	_t.check("the catch follows a turning ball and keeps distant drops in reach",
		flight.global_transform.is_equal_approx(Transform3D(view, ball)) and origins.size() == Flight.PACKETS
		and Vector3(origins[0].x, origins[0].y, origins[0].z).length() <= 4.25)
	# The older drop finishes while the second handful is still airborne.
	flight.step(0.38, ball + Vector3.BACK, view, Vector3.ONE)
	for batch in flight.get_children():
		var samples: PackedVector4Array = batch.material_override.get_shader_parameter("flights")
		var mm: MultiMesh = batch.multimesh
		_t.check("%s stay with their own drop when the first leaves" % batch.name,
			mm.visible_instance_count > 0 and mm.get_instance_custom_data(0).g == 0.0
			and samples[0].is_equal_approx(Vector4(-1.0, 0.25, -1.0, 0.54)))
