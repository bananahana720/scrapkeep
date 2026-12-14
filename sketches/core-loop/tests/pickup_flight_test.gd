extends SceneTree

const T := preload("res://tests/support/t.gd")
const Flight := preload("res://src/presentation/pickup_flight.gd")
const Budget := preload("res://src/presentation/fx_budget.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

var _t := T.new("pickup_flight_test")


# The headless renderer drops per-instance data. Keep a copy of the
# stamps sent to each real batch so the same checks work offscreen.
class RecordedFlight:
	extends Flight
	var stamps := {}

	func _stamp(batch: MultiMesh, slot: int, data: Color) -> void:
		super._stamp(batch, slot, data)
		if not stamps.has(batch):
			stamps[batch] = {}
		stamps[batch][slot] = data


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var flight := RecordedFlight.new()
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
		_wreck_origin(flight, hz)
		_release(flight, hz)
		_crossing(flight, hz)
		_catches(flight, hz)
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


func _follow_ball(flight: RecordedFlight) -> void:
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
			mm.visible_instance_count > 0 and flight.stamps[mm][0].g == 0.0
			and samples[0].is_equal_approx(Vector4(-1.0, 0.25, -1.0, 0.54)))

func _wreck_origin(flight: Flight, hz: int) -> void:
	var dt := 1.0 / hz
	var drop := Vector3(2.0, 5.0, -1.0)
	var plates := flight.get_node("Plates") as MultiMeshInstance3D
	var metal := plates.material_override as ShaderMaterial
	var trails: ShaderMaterial = flight.get_node("Traces").material_override
	flight.clear()
	flight.note_wreck(drop, 1.0, 1.38, 0.12)
	flight.step(dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	_t.check("a kill alone never pays at %d Hz" % hz, not flight.visible and plates.multimesh.visible_instance_count == 0)
	flight.credit(Vector3.ZERO, 0, 2, false, 1.0 + dt)
	flight.credit(Vector3.RIGHT, 2, 0, false, 1.0 + dt)
	flight.step(0.12 + Flight.REVEAL_GAP + 0.06, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	var rays: PackedVector2Array = metal.get_shader_parameter("fans")
	var sources: PackedVector4Array = metal.get_shader_parameter("flights")
	_t.check("metals and trails launch at the downed drone at %d Hz" % hz,
		Vector3(sources[0].x, sources[0].y, sources[0].z) == drop + Vector3.UP * 0.25
		and rays[0].x > 1.38 and rays[0].y < 0.4 and rays == trails.get_shader_parameter("fans")
		and plates.multimesh.visible_instance_count == 2 and flight.get_node("Gears").multimesh.visible_instance_count == 2)
	flight.clear()
	flight.note_wreck(Vector3.LEFT, 2.0, 1.38, 0.12)
	flight.note_wreck(Vector3.LEFT * 3.0, 2.0, 1.0, 0.12)
	flight.credit(Vector3.ZERO, 1, 0, false, 2.0 + dt)
	flight.step(dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	rays = metal.get_shader_parameter("fans")
	_t.check("the nearest heavy shell gives a taller fan at %d Hz" % hz, rays[0].is_equal_approx(Vector2.ONE * 1.38))
	for fault in ["stale", "far", "reset", "future"]:
		flight.clear()
		flight.note_wreck(drop * 4.0 if fault == "far" else drop, 1.0, 1.38, 0.12)
		if fault == "reset":
			flight.clear()
		var clock := 1.0 + Flight.LAUNCH_WINDOW + dt if fault == "stale" else (0.0 if fault == "future" else 1.0)
		flight.credit(Vector3.ZERO, 1, 0, false, clock)
		flight.step(dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
		sources = metal.get_shader_parameter("flights")
		rays = metal.get_shader_parameter("fans")
		_t.check("%s wreck cannot hijack a payout at %d Hz" % [fault, hz],
			sources[0].x == 0.0 and sources[0].y == 0.25 and rays[0] == Vector2.ONE)


func _release(flight: Flight, hz: int) -> void:
	var dt := 1.0 / hz
	var split := 0.135
	var scheduled := split + Flight.REVEAL_GAP
	var plates: MultiMesh = flight.get_node("Plates").multimesh
	var gears: MultiMesh = flight.get_node("Gears").multimesh
	var traces: MultiMesh = flight.get_node("Traces").multimesh
	for delay in [0.0, 0.13, 0.33]:
		flight.clear()
		flight.note_wreck(Vector3.RIGHT, 1.0, 1.25, split)
		flight.credit(Vector3.ZERO, 1, 1, false, 1.0 + delay)
		var first := INF
		var first_trace := INF
		for tick in range(1, ceili(0.42 * hz)):
			flight.step(dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
			if plates.visible_instance_count + gears.visible_instance_count > 0:
				first = minf(first, tick * dt)
			if traces.visible_instance_count > 0:
				first_trace = minf(first_trace, tick * dt)
		var wait := maxf(0.0, scheduled - delay)
		_t.check("credit at %.2f s reveals metal after the casing at %d Hz" % [delay, hz],
			first >= wait - 0.00001 and first <= wait + dt + 0.00001 and first == first_trace, str(first))
	flight.clear()
	flight.note_wreck(Vector3.LEFT, 2.0, 1.0, split)
	flight.credit(Vector3.ZERO, 1, 0, false, 2.0)
	flight.step(0.15, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	flight.note_wreck(Vector3.RIGHT, 2.15, 1.0, split)
	flight.credit(Vector3.ZERO, 1, 0, false, 2.15)
	flight.step(scheduled - 0.15 + dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	var first_alone := plates.visible_instance_count == 1
	flight.step(0.15, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	var sources: PackedVector4Array = flight.get_node("Plates").material_override.get_shader_parameter("flights")
	_t.check("successive kills have separate launches at %d Hz" % hz, first_alone
		and plates.visible_instance_count == 2 and sources[0].x < 0.0 and sources[1].x > 0.0)
	flight.clear()
	flight.note_wreck(Vector3.RIGHT, 3.0, 1.0, split)
	flight.credit(Vector3.ZERO, 2, 2, false, 3.0)
	flight.clear()
	flight.step(scheduled + dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	_t.check("clear cancels pending arrivals at %d Hz" % hz,
		not flight.visible and plates.visible_instance_count + gears.visible_instance_count + traces.visible_instance_count == 0)


func _crossing(flight: Flight, hz: int) -> void:
	var dt := 1.0 / hz
	var split := 0.12
	var gap := split + Flight.REVEAL_GAP
	var plates: MultiMesh = flight.get_node("Plates").multimesh
	var gears: MultiMesh = flight.get_node("Gears").multimesh
	var start := Vector3.ZERO
	var second := Vector3.RIGHT * 7.5
	flight.clear()
	flight.note_wreck(start, 1.0, 1.0, split)
	flight.credit(start, 8, 8, false, 1.0)
	flight.step(0.13, second, Basis.IDENTITY, Vector3.ONE)
	flight.credit(Vector3.RIGHT * 4.7, 1, 0, false, 1.13)
	flight.step(0.03, second, Basis.IDENTITY, Vector3.ONE)
	flight.note_wreck(second, 1.16, 1.0, split)
	flight.credit(second, 6, 5, false, 1.16)
	flight.note_wreck(second + Vector3.LEFT, 1.16, 1.0, split)
	flight.credit(second, 6, 6, false, 1.16)
	flight.step(dt, second, Basis.IDENTITY, Vector3.ONE)
	var quiet := plates.visible_instance_count + gears.visible_instance_count == 0
	flight.step(gap - dt * 2.0, second, Basis.IDENTITY, Vector3.ONE)
	var first := plates.visible_instance_count == Flight.PER_KIND and gears.visible_instance_count == Flight.PER_KIND
	flight.step(5 * Flight.LAUNCH_STEP + 2.0 * dt, second, Basis.IDENTITY, Vector3.ONE)
	var paired := plates.visible_instance_count == Flight.PER_KIND + 3 and gears.visible_instance_count == Flight.PER_KIND + 3
	_t.check("a late scrap cannot steal the next double kill's timing at %d Hz" % hz, quiet and first and paired,
		"quiet %s, first %s, paired %s" % [quiet, first, paired])
	flight.clear()
	flight.credit(second, 1, 0, false, 2.0)
	flight.step(dt, second, Basis.IDENTITY, Vector3.ONE)
	flight.note_wreck(second, 2.0 + dt, 1.0, split)
	flight.credit(second, 4, 4, false, 2.0 + dt)
	flight.step(0.08, second, Basis.IDENTITY, Vector3.ONE)
	_t.check("a loose pickup stays separate from the next kill at %d Hz" % hz,
		plates.visible_instance_count == 1 and gears.visible_instance_count == 0)
	flight.clear()
	flight.credit(second, 20, 0, false, 3.0)
	flight.credit(second + Vector3.RIGHT, 0, 20, false, 3.0)
	flight.note_wreck(second, 3.0, 1.25, split)
	flight.credit(second, 2, 2, false, 3.0 + dt)
	flight.step(gap - dt, second, Basis.IDENTITY, Vector3.ONE)
	var held := plates.visible_instance_count == 0 and gears.visible_instance_count == 0
	flight.step((2 * Flight.PER_KIND - 1) * Flight.LAUNCH_STEP + 2.0 * dt, second, Basis.IDENTITY, Vector3.ONE)
	_t.check("a lethal counter-ram pays before the strike but launches once after the split at %d Hz" % hz,
		held and plates.visible_instance_count == Flight.PER_KIND and gears.visible_instance_count == Flight.PER_KIND)


func _catches(flight: RecordedFlight, hz: int) -> void:
	var dt := 1.0 / hz
	var traces: MultiMesh = flight.get_node("Traces").multimesh
	var plates: MultiMesh = flight.get_node("Plates").multimesh
	var gears: MultiMesh = flight.get_node("Gears").multimesh
	flight.clear()
	flight.credit(Vector3.LEFT, 4, 4, false)
	flight.step(0.15, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	var lanes := {}
	var ordered := plates.visible_instance_count == 4 and gears.visible_instance_count == 4
	for metal in [plates, gears]:
		var last := 0.0
		for i in metal.visible_instance_count:
			var piece: Color = flight.stamps[metal][i]
			ordered = ordered and (piece.a < 0.0 if metal == plates else piece.a > 0.0) and absf(piece.a) > last
			last = absf(piece.a)
			lanes[int(piece.b)] = piece.a
	_t.check("plates and cogs open to opposite shoulders at %d Hz" % hz, ordered)
	var caught := {}
	var separate := true
	var time := 0.15
	while time < 1.3:
		time += dt
		flight.step(dt, Vector3.RIGHT * time * 12.0, Basis(Vector3.UP, time), Vector3.ONE)
		for i in traces.visible_instance_count:
			var ray: Color = flight.stamps[traces][i]
			var rank := int(ray.b)
			separate = separate and ray.a == lanes.get(rank)
			if ray.r == 3.0 and not caught.has(rank):
				separate = separate and rank == caught.size() and absf(time - 0.56 - rank * 0.07) <= dt + 0.0001
				caught[rank] = time
	_t.check("each arrival lights its own shoulder on a separate beat at %d Hz" % hz,
		caught.size() == 8 and separate and not flight.visible, str(caught))
	flight.clear()
	flight.credit(Vector3.LEFT, 3, 3, false)
	flight.step(2.0 * Flight.STAGGER, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	flight.credit(Vector3.RIGHT, 2, 2, false)
	flight.step(dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	var metal_delays: PackedFloat32Array = flight.get_node("Plates").material_override.get_shader_parameter("delays")
	var trace_delays: PackedFloat32Array = flight.get_node("Traces").material_override.get_shader_parameter("delays")
	_t.check("a second wreck threads the gaps in the first stream at %d Hz" % hz,
		metal_delays == trace_delays and is_zero_approx(metal_delays[0])
		and is_equal_approx(metal_delays[1], Flight.STAGGER * 0.5))
	flight.credit(Vector3.RIGHT * 9.0, 2, 2, false)
	flight.step(dt, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	metal_delays = flight.get_node("Plates").material_override.get_shader_parameter("delays")
	var phase := fposmod(dt + metal_delays[2], Flight.STAGGER)
	_t.near("a third stream lands between both earlier catches at %d Hz" % hz,
		absf(phase - Flight.STAGGER * 0.5), Flight.STAGGER * 0.25, 0.00001)
