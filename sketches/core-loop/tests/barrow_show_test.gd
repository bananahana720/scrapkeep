extends SceneTree
# guards: src/presentation/plain_shapes.gd coat piece
# guards: src/presentation/barrow_show.gd _make_drops

# What the racing wheelbarrow carries (barrow_show.gd): beaten, it throws out four big things that come down ahead of the
# ball, bounce with a clatter, never sink into the ground, and lie still while the ball can still see them.

const T := preload("res://tests/support/t.gd")
const BarrowShow := preload("res://src/presentation/barrow_show.gd")

const LEAST_M := 0.8

var _t := T.new("barrow_show_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in [60, 90, 120]:
		for slope: float in [0.0, -0.08]:
			_throws_its_load(hz, slope)
		_is_heard_to_topple(hz)
	_leaves_nothing_behind()
	quit(_t.verdict())


func _throws_its_load(hz: int, slope: float) -> void:
	var what := "%d Hz, slope %.2f" % [hz, slope]
	var ground := func(_x: float, z: float) -> float: return z * slope
	var show := BarrowShow.new()
	var asked := {}
	show.open = func(path: String) -> AudioStream:
		asked[path] = FileAccess.file_exists(path)
		return AudioStreamGenerator.new()
	root.add_child(show)
	show.setup({"way": [[0.0, 0.0], [0.0, 100.0]], "wide_m": 8.0}, 3, ground)
	for loose in show.load_out():
		var size: Vector3 = _bounds(loose)
		_t.check("%s: %s can be told from 20 m" % [what, loose.name], maxf(size.x, maxf(size.y, size.z)) >= LEAST_M, str(size))
	_t.check("%s: four pieces, four sounds, and every file is there" % what, asked.size() == 4 and asked.values().all(func(there: bool) -> bool: return there), str(asked))
	var ball := Vector3(0.0, 1.0, -40.0)
	var heard := 0
	var clatters := 0
	var first := INF
	var ahead := INF
	var under := INF
	var still := INF
	for i in hz * 9:
		ball.z += 24.0 / hz
		ball.y = 1.0 + ball.z * slope
		show.step(1.0 / hz, ball, Vector3.BACK * 24.0)
		var at := float(i) / hz
		for thing in show.happened.filter(func(one: Array) -> bool: return one[0] == "clatter"):
			clatters += 1
			heard += 1 if show.load_out().any(func(loose: Node3D) -> bool: return loose.position == thing[1] and _voice(loose).playing) else 0
			first = minf(first, at)
			if clatters <= 4:
				ahead = minf(ahead, thing[1].z - ball.z)
		show.happened.clear()
		if first < INF:
			for loose in show.load_out():
				under = minf(under, loose.position.y - float(ground.call(0.0, loose.position.z)))
		if show.settled():
			still = minf(still, at)
	_t.check("%s: each of the four hits the ground twice at least" % what, clatters >= 8 and clatters <= 24, str(clatters))
	_t.eq("%s: and each hit is heard from where it lands" % what, heard, clatters)
	_t.check("%s: none sinks in" % what, under > 0.0, "%.2f m" % under)
	_t.check("%s: they come down ahead of the ball" % what, ahead > 1.0, "%.1f m" % ahead)
	_t.check("%s: and lie still soon after" % what, still - first < 2.6 and first < INF, "%.1f s" % (still - first))
	show.free()


# It wins against a slow ball, and topples over on its lap of honour.
func _is_heard_to_topple(hz: int) -> void:
	var show := BarrowShow.new()
	show.open = func(_path: String) -> AudioStream: return AudioStreamGenerator.new()
	root.add_child(show)
	show.setup({"way": [[0.0, 0.0], [0.0, 60.0]], "wide_m": 8.0}, 3, func(_x: float, _z: float) -> float: return 0.0)
	var ball := Vector3(0.0, 1.0, -40.0)
	var falls := 0
	var early := 0
	var ringing := 0
	var over := 0.0
	for i in hz * 16:
		ball.z += 12.0 / hz
		show.step(1.0 / hz, ball, Vector3.BACK * 12.0)
		var now := show.happened.any(func(one: Array) -> bool: return one[0] == "falls")
		show.happened.clear()
		var loud := show.load_out().filter(func(loose: Node3D) -> bool: return _voice(loose).playing).size()
		falls += 1 if now else 0
		if ringing == 0:
			ringing = loud
			over = absf(show.race.roll)
		if falls == 0:
			early = maxi(early, loud)
	_t.eq("%d Hz: the winner topples over once" % hz, falls, 1)
	_t.eq("%d Hz: and all it carries is heard, which was quiet until then" % hz, [early, ringing], [0, 4])
	_t.check("%d Hz: as its side meets the ground" % hz, over > 1.2, "%.2f rad" % over)
	show.free()


func _voice(thing: Node3D) -> AudioStreamPlayer3D:
	return thing.find_children("*", "AudioStreamPlayer3D", true, false)[0]


func _bounds(thing: Node3D) -> Vector3:
	var box := AABB()
	for view: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(view.transform * view.mesh.get_aabb())
	return box.size


# It is set up again on every entry to its park, so whatever it left behind would pile up over a run.
func _leaves_nothing_behind() -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var show := BarrowShow.new()
	show.open = func(_path: String) -> AudioStream: return AudioStreamGenerator.new()
	root.add_child(show)
	show.setup({"way": [[0.0, 0.0], [0.0, 60.0]], "wide_m": 8.0}, 3, func(_x: float, _z: float) -> float: return 0.0)
	show.free()
	_t.eq("set up and freed, it leaves nothing behind", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), before)
