extends SceneTree

# The line over the part a guard wears (pair_loop.gd), with no game, at 60, 90 and 120 Hz.
# (a) it comes three times for one sighting, then rests until the guard was out of view for ten seconds;
# (b) it starts within 150 m, ends past 165 m, ends within 40 m and does not start again before 46 m;
# (c) it never starts while the ball is in a turn, and a turn does not cut one that shows;
# (d) it neither starts nor stays in a big fight, and never shows over two guards at once;
# (e) it runs round the worn half, then round the other; with reduced motion it stands still, once;
# (f) the first outline lies on the part, the other beside it is broken and open, and the line keeps its width round corners;
# (g) past 165 m nobody asks whether the guard is in view.

const PairLoop := preload("res://src/world/pair_loop.gd")
const PairShapes := preload("res://src/build/pair_shapes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const HZ := [60, 90, 120]
const PACE := 20.0

var t := preload("res://tests/support/t.gd").new("pair_loop_test")


# One ball in front of one guard.
class Sight:
	var loop := PairLoop.new()
	var hz := 60
	var away := 100.0
	var seen := true
	var fight := false
	var turn := 0.0
	var heading := 0.0
	var starts := 0
	var asked := 0

	func _init(root: Node, at_hz: int) -> void:
		hz = at_hz
		root.add_child(loop)
		loop.trace("bayonet", 1)

	func tick() -> void:
		var before := loop.showing()
		heading += turn / hz
		loop.follow(1.0 / hz, away, Vector3(PACE, 0.0, 0.0).rotated(Vector3.UP, heading), fight, _look)
		starts += int(loop.showing() and not before)

	func _look() -> bool:
		asked += 1
		return seen

	func go(seconds: float) -> int:
		starts = 0
		for i in roundi(seconds * hz):
			tick()
		return starts

	func paint(what: String) -> float:
		return (loop.material_override as ShaderMaterial).get_shader_parameter(what)


func _initialize() -> void:
	await process_frame
	for hz: int in HZ:
		_three_times(hz)
		_reach(hz)
		_turns(hz)
		_held_back(hz)
		_runs(hz)
	_shape()
	quit(t.verdict())


func _sight(hz: int) -> Sight:
	return Sight.new(root, hz)


func _three_times(hz: int) -> void:
	var sight := _sight(hz)
	t.eq("(a) %d Hz: three times in a minute of looking" % hz, sight.go(60.0), 3)
	sight.seen = false
	t.eq("(a) %d Hz: nothing behind the rock" % hz, sight.go(8.0), 0)
	sight.seen = true
	t.eq("(a) %d Hz: eight seconds out of view are the same sighting" % hz, sight.go(20.0), 0)
	sight.seen = false
	sight.go(11.0)
	sight.seen = true
	t.eq("(a) %d Hz: eleven seconds out of view, three more" % hz, sight.go(60.0), 3)
	sight.away = 30.0
	sight.go(20.0)
	sight.away = 100.0
	t.eq("(a) %d Hz: standing close to it is no new sighting" % hz, sight.go(20.0), 0)
	sight.loop.free()
	sight = _sight(hz)
	for i in 40:
		sight.seen = not sight.seen
		sight.go(1.0)
		t.check("(a) %d Hz: none while it is out of view" % hz, sight.seen or not sight.loop.showing())
	t.eq("(a) %d Hz: blinking in and out of view uses them up" % hz, sight.go(20.0), 0)
	sight.loop.free()


func _reach(hz: int) -> void:
	var sight := _sight(hz)
	sight.away = 155.0
	t.eq("(b) %d Hz: not from 155 m" % hz, sight.go(5.0), 0)
	sight.away = 149.0
	t.eq("(b) %d Hz: from 149 m" % hz, sight.go(1.0), 1)
	var gone := 0
	for i in hz:
		sight.away = 160.0 if i % 2 == 0 else 149.0
		sight.tick()
		gone += int(not sight.loop.showing())
	t.eq("(b) %d Hz: no flicker between 149 and 160 m" % hz, gone, 0)
	sight.away = 166.0
	sight.tick()
	t.check("(b) %d Hz: gone past 165 m" % hz, not sight.loop.showing())
	sight.asked = 0
	sight.go(5.0)
	t.eq("(g) %d Hz: no question past 165 m" % hz, sight.asked, 0)
	sight.away = 160.0
	sight.go(5.0)
	t.eq("(g) %d Hz: four a second nearer" % hz, sight.asked, 20)
	sight.loop.free()
	sight = _sight(hz)
	sight.away = 48.0
	t.eq("(b) %d Hz: from 48 m" % hz, sight.go(1.0), 1)
	sight.away = 42.0
	sight.tick()
	t.check("(b) %d Hz: still there at 42 m" % hz, sight.loop.showing())
	sight.away = 39.0
	sight.tick()
	t.check("(b) %d Hz: gone within 40 m" % hz, not sight.loop.showing())
	sight.away = 44.0
	t.eq("(b) %d Hz: not again at 44 m" % hz, sight.go(5.0), 0)
	sight.loop.free()


func _turns(hz: int) -> void:
	for turn: float in [0.6, -0.6, 2.0]:
		var sight := _sight(hz)
		sight.turn = turn
		t.eq("(c) %d Hz: never in a turn of %.1f" % [hz, turn], sight.go(20.0), 0)
		sight.turn = 0.0
		t.eq("(c) %d Hz: once it rolls straight" % hz, sight.go(1.0), 1)
		sight.turn = turn
		t.eq("(c) %d Hz: a turn does not cut it" % hz, [sight.go(1.0), sight.loop.showing()], [0, true])
		sight.loop.free()


func _held_back(hz: int) -> void:
	var sight := _sight(hz)
	sight.fight = true
	t.eq("(d) %d Hz: never in a big fight" % hz, sight.go(20.0), 0)
	sight.fight = false
	t.eq("(d) %d Hz: after it" % hz, sight.go(1.0), 1)
	sight.fight = true
	sight.tick()
	t.check("(d) %d Hz: a fight that begins ends it" % hz, not sight.loop.showing())
	sight.fight = false
	var other := _sight(hz)
	var both := 0
	for i in 60 * hz:
		sight.tick()
		other.tick()
		both += int(sight.loop.showing() and other.loop.showing())
	t.eq("(d) %d Hz: never two at once" % hz, both, 0)
	t.eq("(d) %d Hz: the other guard still gets its three" % hz, other.starts, 3)
	sight.loop.free()
	other.loop.free()


func _runs(hz: int) -> void:
	var sight := _sight(hz)
	while not sight.loop.showing():
		sight.tick()
	var runs: Array[float] = [sight.paint("run")]
	while sight.loop.showing():
		runs.append(sight.paint("run"))
		sight.tick()
	var sorted := runs.duplicate()
	sorted.sort()
	t.check("(e) %d Hz: it runs on and never back" % hz, runs == sorted and runs[0] < 0.1 and runs[-1] == 2.0, str([runs[0], runs[-1]]))
	sight.loop.free()
	MotionPrefs.reduced_motion = true
	sight = _sight(hz)
	while not sight.loop.showing():
		sight.tick()
	var looks := {}
	sight.starts = 0
	for i in 60 * hz:
		if sight.loop.showing():
			looks[[sight.paint("run"), sight.paint("strength"), sight.loop.transform]] = true
		sight.tick()
	t.eq("(e) %d Hz: reduced motion, one still picture" % hz, looks.keys(), [[2.0, 1.0, Transform3D.IDENTITY]])
	t.eq("(e) %d Hz: reduced motion, it does not come back" % hz, sight.starts, 0)
	sight.loop.free()
	MotionPrefs.reset_for_tests()


func _shape() -> void:
	for side in 2:
		var arrays := PairShapes.open_line("bayonet", side).surface_get_arrays(0)
		var first := AABB()
		var ends := [INF, -INF]
		var dashes := 0.0
		for i in arrays[Mesh.ARRAY_VERTEX].size():
			var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
			var way: float = arrays[Mesh.ARRAY_TEX_UV][i].x
			dashes = maxf(dashes, arrays[Mesh.ARRAY_TEX_UV2][i].x)
			if way < 1.0:
				first = first.expand(at)
			ends = [minf(ends[0], way), maxf(ends[1], way)]
		var part := PairShapes.loose("bayonet", side).get_aabb()
		t.check("(f) side %d: the first outline lies on the part" % side, absf(first.get_center().z) < 0.01 and absf(first.size.z - part.size.z) < 0.02, str([first, part]))
		t.eq("(f) side %d: both outlines, one after the other" % side, ends, [0.0, 2.0])
		t.check("(f) side %d: the other is broken" % side, dashes >= 6.0, str(dashes))
		var widths := [INF, -INF]
		var corner := 0.0
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for piece in range(0, at.size(), 6):
			var across := (at[piece + 2] - at[piece]).cross(Vector3.UP).normalized()
			for i in range(piece, piece + 6):
				var out: float = arrays[Mesh.ARRAY_TEX_UV2][i].y
				var width := absf((arrays[Mesh.ARRAY_NORMAL][i].normalized() * out).dot(across))
				widths = [minf(widths[0], width), maxf(widths[1], width)]
				corner = maxf(corner, out)
		t.check("(f) side %d: as wide at a corner as beside it" % side, widths[0] > 0.98 and widths[1] < 1.02 and corner > 1.05, str([widths, corner]))
