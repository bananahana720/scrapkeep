extends SceneTree

# Rule: a row of trace_rows leaves its mark in the ground where the row says, without a gap, on slopes too, drawn for
# the ground it crosses, and nothing a ball could touch.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const TraceThings := preload("res://src/presentation/trace_things.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("ground_traces_test")


func _initialize() -> void:
	# From the first frame on the root stands in the tree, and only there has a mark a place in the world.
	await process_frame
	var track := {"id": "bend", "kind": "track", "points": [[0, 0], [8, 40], [0, 80]]}
	var marks := _marks([track])
	_t.check("a bending track over humps has no gap", _covered(marks, GroundTraces.way(track["points"])))
	marks.remove_at(marks.size() / 2)
	_t.check("a missing piece would show", not _covered(marks, GroundTraces.way(track["points"])))

	_far_lines_checks(track)

	marks = _marks([{"id": "slide", "kind": "skid", "at": [20, 60], "yaw_deg": 90}])
	_t.near("a skid ends where the row says", _far_end(marks, Vector2(1, 0)), 20.0, GroundTraces.LAP_M)
	_t.near("and lies on that line", (marks[0] as Decal).position.z, 60.0, 0.1)

	marks = _marks([{"id": "wait", "kind": "stop", "at": [50, 0], "yaw_deg": 0}])
	var ovals := marks.filter(func(mark: Decal) -> bool: return "_stop_" in mark.texture_albedo.resource_path)
	_t.eq("a stop has one oval", ovals.size(), 1)
	_t.check("at its place", Vector2(ovals[0].position.x, ovals[0].position.z).distance_to(Vector2(50, 0)) < 0.1)
	_t.check("the way in and the way out join it", _covered(marks, GroundTraces.way([[50, -20], [50, 20]])))

	marks = _marks([{"id": "tries", "kind": "scratches", "at": [0, 30], "yaw_deg": 0}])
	_t.eq("nine starts side by side", marks.size(), 9)
	_t.near("as wide as a road", _far_end(marks, Vector2(1, 0)) + _far_end(marks, Vector2(-1, 0)), 15.2, 1.0)

	marks = _marks([{"id": "wall", "kind": "knocks", "at": [30, 10], "yaw_deg": 90}])
	_t.check("the dents lie on the wall", marks.all(func(mark: Decal) -> bool: return absf(mark.position.x - 30.0) < 0.01))
	_t.check("low on it", marks.all(func(mark: Decal) -> bool: return absf(mark.position.y - _ground(29, mark.position.z, 0.0).y - 0.85) < 0.3))
	_t.check("and are lit from the side the ball came from", marks.all(func(mark: Decal) -> bool: return mark.basis.y.x < -0.99))

	marks = _marks([{"id": "post", "kind": "arrow", "at": [30, 10], "yaw_deg": 90, "beside": "hello", "beside_at": [28, 10]}])
	_t.check("the arrow points where the row says", (marks[0] as Decal).basis.z.x > 0.99)
	_t.eq("with the small mark beside it", (marks[1] as Decal).position.x, 28.0)

	marks = _marks([{"id": "left", "kind": "dent", "at": [0, 0], "yaw_deg": 90, "beside": "glove", "beside_at": [4, 10]}])
	_t.check("a thing beside a mark stands on the ground", (marks[0] as Node3D).position.is_equal_approx(_ground(4, 10, 0.0)))
	_t.check("turned the way the ball rolled", (marks[0] as Node3D).basis.z.x > 0.99)

	var trough := FlumeChute.trough_of({"id": "trough", "points": [[0, 60, 0], [0, 60, 200]], "radius_m": 7, "flat_m": 2, "arc_deg": 110, "bend_radius_m": 55, "ease_m": 12})
	var planks := {"id": "planks", "kind": "track", "points": [[2, 60], [2, 120]]}
	marks = _marks([planks], [trough])
	_t.check("a track in a trough lies on its planks", marks.all(func(mark: Decal) -> bool: return absf(mark.position.y - 60.07) < 0.05))
	_t.check("and leans with the wall", (marks[0] as Decal).basis.y.x < -0.1 and "/hard_" in (marks[0] as Decal).texture_albedo.resource_path)
	planks["points"][1] = [40, 120]
	_t.check("a track that only crosses under it stays on the ground", (_marks([planks], [trough])[0] as Decal).position.y < 30.0)

	marks = _marks([{"id": "canal", "kind": "track", "points": [[200, 0], [200, 60]]}])
	_t.check("concrete takes no relief", marks.all(func(mark: Decal) -> bool: return mark.texture_normal == null))
	_t.eq("a net takes no mark", _marks([{"id": "net", "kind": "track", "points": [[400, 0], [400, 60]]}]).size(), 0)

	var early := StubTerrain.new()
	early.ready = true
	GroundTraces.hook(early)
	_t.eq("a park that stood before anybody listened has its marks", early.home.get_child_count(), 1)
	early.stage_built.emit(1)
	_t.eq("and has them once", early.home.get_child_count(), 1)
	var late := StubTerrain.new()
	GroundTraces.hook(late)
	_t.eq("a park that is not built has none", late.home.get_child_count(), 0)
	late.stage_built.emit(1)
	_t.eq("until it is", late.home.get_child_count(), 1)
	_steps_checks()
	_loose_checks()
	_idle_and_settle_checks()
	for stub in [early, late]:
		stub.home.free()
	quit(_t.verdict())


func _loose_checks() -> void:
	for kind: String in GroundTraces.THINGS:
		var thing: Node3D = _marks([{"id": "left", "kind": "dent", "at": [0, 0], "yaw_deg": 0, "beside": kind, "beside_at": [4, 10]}])[0]
		var home := thing.transform
		var things := TraceThings.new()
		things.stand([thing])
		_t.eq("%s: a ball that rolls past leaves it standing" % kind, _roll_by(things, 9.0), 0)
		_t.check("%s: on its place" % kind, thing.transform.is_equal_approx(home))
		_t.eq("%s: a ball that touches it knocks it away once" % kind, _roll_by(things, 4.5), 1)
		_t.check("%s: it lies somewhere else" % kind, thing.position.distance_to(home.origin) > 3.0 and thing.basis.y.y < 0.7, str(thing.transform))
		things.stand([thing])
		_t.check("%s: on a retry it stands again" % kind, thing.transform.is_equal_approx(home))
		things.free()


# How often a ball at 24 m/s along x knocks something.
func _roll_by(things: TraceThings, x: float) -> int:
	var knocks := []
	var count := func(_at: Vector3, _mode: String, _speed: float, _stuff: String): knocks.append(1)
	things.prop_kicked.connect(count)
	for step in 240:
		var z := -20.0 + step * 0.48
		things.roll(0.02, _ground(x, z, 1.0), Vector3(0, 0, 24), _ground)
	things.prop_kicked.disconnect(count)
	return knocks.size()


func _idle_and_settle_checks() -> void:
	# 1. Idle frames skip overwriting static Node3D transforms.
	var idle_thing: Node3D = _marks([{"id": "idle_left", "kind": "dent", "at": [0, 0], "yaw_deg": 0, "beside": "glove", "beside_at": [4, 10]}])[0]
	var things := TraceThings.new()
	things.stand([idle_thing])
	things.roll(0.02, _ground(60.0, 60.0, 1.0), Vector3(0, 0, 18), _ground)
	var sentinel := Transform3D(Basis.IDENTITY, Vector3(777.0, 0.0, 0.0))
	idle_thing.transform = sentinel
	for _i in 5:
		things.roll(0.02, _ground(60.0, 60.0, 1.0), Vector3(0, 0, 18), _ground)
	_t.check("trace things skip idle transform writes", idle_thing.transform.is_equal_approx(sentinel))

	# 2. Final settle tick of a kicked flying prop writes the exact settled ground transform.
	things.stand([idle_thing])
	var home := idle_thing.transform
	var kicked := []
	var on_kick := func(_at: Vector3, _mode: String, _speed: float, _stuff: String): kicked.append(1)
	things.prop_kicked.connect(on_kick)
	things.roll(0.02, _ground(4.4, 10.0, 1.0), Vector3(0, 0, 24), _ground)
	things.prop_kicked.disconnect(on_kick)
	_t.eq("glove kicks when struck directly", kicked.size(), 1)
	for _step in 200:
		things.roll(0.02, _ground(80.0, 80.0, 1.0), Vector3(0, 0, 1), _ground)
	var high_m := float(idle_thing.get_meta("high_m"))
	var lie := minf(clampf(high_m * 0.4, 0.35, 1.0), high_m * 0.3)
	var want_y := _ground(idle_thing.position.x, idle_thing.position.z, 0.0).y + lie
	_t.check("kicked trace thing applies exact final settled angle on stop tick",
		idle_thing.position.distance_to(home.origin) > 3.0 and absf(idle_thing.basis.y.y) < 0.001,
		"basis.y.y=%.4f" % idle_thing.basis.y.y)
	_t.near("kicked trace thing settles at exact ground lie height", idle_thing.position.y, want_y, 0.002)

	# 3. A passing wake rocks the prop and restores exact home transform on its final settle tick.
	things.stand([idle_thing])
	var wake_kicks := []
	var on_wake_kick := func(_at: Vector3, _mode: String, _speed: float, _stuff: String): wake_kicks.append(1)
	things.prop_kicked.connect(on_wake_kick)
	things.roll(0.02, _ground(6.2, 10.0, 1.0), Vector3(0, 0, 20), _ground)
	things.prop_kicked.disconnect(on_wake_kick)
	var tilted := not idle_thing.transform.is_equal_approx(home)
	for _step in 40:
		things.roll(0.02, _ground(80.0, 80.0, 1.0), Vector3(0, 0, 1), _ground)
	_t.check("passing wake tilts trace thing without kicking and settles back to exact home",
		wake_kicks.is_empty() and tilted and idle_thing.transform.is_equal_approx(home))
	things.free()


func _steps_checks() -> void:
	var next := StubTerrain.new()
	next.park["trace_rows"] = [0, 100, 200].map(func(x: int) -> Dictionary: return {"id": "way", "kind": "track", "points": [[x, 0], [x, 40]]})
	next.home.visible = false
	root.add_child(next.home)
	GroundTraces.hook(next)
	next.stage_built.emit(1)
	var traces := next.home.get_node("GroundTraces")
	var marks := func() -> int: return traces.get_children().filter(func(mark: Node) -> bool: return mark is Decal).size()
	var steps: Node = traces.get_node("Steps")
	_t.eq("the next park has no mark at first", marks.call(), 0)
	steps._process(0.0)
	var one: int = marks.call()
	_t.check("one row comes a frame", one > 0)
	steps._process(0.0)
	_t.eq("then the next", marks.call(), one * 2)
	paused = true
	_t.check("a held game does not hold them back", steps.can_process())
	paused = false
	next.home.visible = true
	steps._process(0.0)
	_t.eq("whoever gets there early finds them all", marks.call(), one * 3)
	_t.check("and nothing goes on counting", steps.is_queued_for_deletion())
	next.home.free()


class StubTerrain:
	signal stage_built(index: int)

	var park := {"map": "park_dam", "trace_rows": [{"id": "way", "kind": "track", "points": [[0, 0], [0, 40]]}]}
	var maps := [null]
	var home := Node3D.new()
	var ready := false

	func is_ready(_stage: int) -> bool:
		return ready

	func map_for(_stage: int) -> StubTerrain:
		return self

	func geometry_root(_stage: int) -> Node3D:
		return home

	func ground_callable(_stage: int) -> Callable:
		return func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z)

	func park_ground(_stage: int) -> StubTerrain:
		return self

	func finish_at(_at: Vector3, _fallback: String) -> String:
		return "sand"


func _ground(x: float, z: float, lift: float) -> Vector3:
	return Vector3(x, 0.12 * z + 0.8 * sin(z * 0.12) + 0.05 * x + lift, z)


func _surface(at: Vector3) -> String:
	return "net" if at.x > 300.0 else ("concrete" if at.x > 100.0 else "sand")


func _marks(rows: Array, troughs := []) -> Array:
	var park := Node3D.new()
	root.add_child(park)
	var built := GroundTraces.build(park, rows, _ground, _surface, 1, troughs)
	_t.check("nothing solid", built.find_children("*", "CollisionObject3D", true, false).is_empty())
	return built.get_children().filter(func(mark: Node) -> bool: return mark.name != "Far")


# From far away a track has a second, darker and wider drawing. Close by there is none, and it comes without a step.
func _far_lines_checks(track: Dictionary) -> void:
	var park := Node3D.new()
	root.add_child(park)
	var far: Node3D = GroundTraces.build(park, [track, {"id": "wait", "kind": "stop", "at": [50, 0], "yaw_deg": 0}], _ground, _surface, 1, [], PI / 2.0).get_node("Far")
	var lines := far.get_children()
	_t.check("the far drawing lies along the whole track", _covered(lines, GroundTraces.way(track["points"])))
	_t.check("and only there", lines.all(func(line: Decal) -> bool: return line.position.x < 20.0))
	var line: Decal = lines[lines.size() / 2]
	var seen_from := func(metres: float) -> float:
		far.show_from(line.global_position + Vector3(0.0, 0.0, -metres))
		return line.modulate.a if line.visible else 0.0
	_t.eq("close by it is not there", seen_from.call(15.0), 0.0)
	_t.near("far away it is all there", seen_from.call(55.0), 1.0, 0.001)
	_t.check("and wider", line.size.x > GroundTraces.WIDE_M * 1.2)
	var most := 0.0
	for k in 100:
		most = maxf(most, absf(seen_from.call(15.0 + k * 0.4) - seen_from.call(15.4 + k * 0.4)))
	_t.check("it comes without a step", most < 0.03)
	_t.check("the light lies on the edge away from the sun", lines.all(func(one: Decal) -> bool:
		return ("_left_" in one.texture_albedo.resource_path) == (one.basis.x.x > 0.0)))


# Every half metre of the line, the ground there lies well inside one of the boxes.
func _covered(marks: Array, way: Curve2D) -> bool:
	for k in int(way.get_baked_length() * 2.0):
		var at := way.sample_baked(k * 0.5)
		var spot := _ground(at.x, at.y, 0.0)
		if not marks.any(func(mark: Decal) -> bool:
				var inside := mark.transform.affine_inverse() * spot
				return absf(inside.z) <= mark.size.z * 0.5 and absf(inside.x) < 0.25 and absf(inside.y) < mark.size.y * 0.3):
			return false
	return true


func _far_end(marks: Array, ahead: Vector2) -> float:
	var far := -INF
	for mark: Decal in marks:
		var tip := mark.position + mark.basis.z * mark.size.z * 0.5
		far = maxf(far, Vector2(tip.x, tip.z).dot(ahead))
	return far
