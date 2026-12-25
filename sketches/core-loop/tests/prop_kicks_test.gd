extends SceneTree

# PLANT --plant-level-board -> [park_dam: every post and board lies flat on the ground after a hit]
# PLANT --plant-on-edge -> [park_crown: every post and board lies flat on the ground after a hit]
# PLANT --plant-wander -> [knock: hit again and again it stays at its place, standing]

const T := preload("res://tests/support/t.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const PropKicks := preload("res://src/presentation/prop_kicks.gd")
const PropGoods := preload("res://src/core/prop_goods.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")

# The ball meets the dam's dressing (thread "Make collisions feel physical", 13 Nov 2026;
# src/presentation/prop_kicks.gd). The real park_dam vignette file and kit, built as the game builds
# them (ParkProps.build_nodes), on the dam's committed ground. Covers: heroes and tall props are not
# indexed and every indexed prop owns its drawn copies; a ball at 14 m/s through a light prop throws
# it ahead, where it comes to rest on the ground; a tall one on a narrow foot falls over and lies on the
# ground, and the next hit slides it; a heavier prop slides a little and stands; one too heavy to lift gives
# a hand's breadth and never leaves its place; what hangs swings back; what is grown in only sounds; a ball
# under KICK_SPEED moves nothing. In every park each of them has a stuff, a way to go and a sound. Evidence limit: transforms in a headless run, not the look, which needs the PC.

const RADIUS := 1.0
const PLANTS := {
	"--plant-level-board": ["const LEAN_MAX := 0.7\n", "const LEAN_MAX := 0.0\n"],
	"--plant-on-edge": ["	if maxf(size.x, size.z) < TIP_FLAT", "	if true or maxf(size.x, size.z) < TIP_FLAT"],
	"--plant-wander": ["const KNOCK_FAR_M := 0.9\n", "const KNOCK_FAR_M := 90.0\n"],
}

var t := T.new("prop_kicks_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seen := {}
	for park: String in ["dam", "flume", "pit", "sinkhole", "islands", "crown"]:
		_park("park_" + park, seen)
	for move: String in PropGoods.MOVES:
		t.check("%s: some park has one" % move, seen.has(move))
	_sounds()
	quit(t.verdict())


func _kicks():
	for flag: String in PLANTS:
		if T.plant_active(flag):
			var planted := GDScript.new()
			var code := (PropKicks as GDScript).source_code
			planted.source_code = code.replace(PLANTS[flag][0], PLANTS[flag][1])
			t.check("the plant is in the script", planted.source_code != code and planted.reload() == OK)
			return planted.new()
	return PropKicks.new()


func _park(id: String, seen: Dictionary) -> void:
	var world := ParkProps.world_for(id)
	var file := ParkProps.load_json(ParkProps.FILE_DIR + id + ".json")
	var kit := ParkProps.load_json(String(file.get("kit", "")))
	var c := ParkProps.context(world["map"], world["ground"], world["stage"])
	var list := ParkProps.expand(file, kit, world["map"], world["ground"], c)
	var built := ParkProps.build_nodes(list, kit)
	root.add_child(built)
	var views: Array = []
	_collect(built, views)
	var eligible: Callable = ParkProps.kickable
	var kicks = _kicks()
	kicks.index(list, eligible, views)
	var ground: Callable = world["ground"]
	var height := func(x: float, z: float) -> float: return (ground.call(x, z, 0.0) as Vector3).y
	var small := list.filter(eligible)
	t.check("%s: its small props are indexed, heroes and tall ones are not" % id, kicks.count() > 5 and kicks.count() == small.size(),
		"%d of %d indexed" % [kicks.count(), list.size()])
	var orphan := 0
	for one in kicks.count():
		if kicks.copies_of(one).is_empty():
			orphan += 1
	t.check("%s: each owns its drawn copies (its LOD batches or its litter batch)" % id, orphan == 0, "%d without a copy" % orphan)
	var nameless := {}
	for inst: Dictionary in small:
		if not PropGoods.GOODS.has(inst["kind"]):
			nameless[inst["kind"]] = true
	t.check("%s: each kind says what it is made of and how it goes" % id, nameless.is_empty(), str(nameless.keys()))
	if not seen.has("fly"):
		for inst: Dictionary in small:
			if PropKicks.mode_of(inst) == "fly":
				_clear_roll(inst, views)
				break
	for mode: String in PropGoods.MOVES:
		var one := _first(kicks, mode)
		if one >= 0 and not seen.has(mode):
			seen[mode] = true
			_hit(kicks, one, mode, height)
	_all_tip(id, kicks, height)
	built.free()


func _hit(kicks, id: int, mode: String, height: Callable) -> void:
	var from: Transform3D = kicks.base_of(id)
	var at := from.origin
	var slow: Array = kicks.step(1.0 / 90.0, at + Vector3.UP * RADIUS, Vector3(3, 0, 0), RADIUS, height)
	t.check("%s: a ball under KICK_SPEED moves nothing" % mode, slow.is_empty() and kicks.live_count() == 0, "%d kicks" % slow.size())
	var got: Array = kicks.step(1.0 / 90.0, at + Vector3.UP * RADIUS, Vector3(14, 0, 0), RADIUS, height)
	var said := got.filter(func(k: Dictionary) -> bool: return k["mode"] == mode)
	t.check("%s: a ball at 14 m/s is answered in the same step, by its stuff" % mode, not said.is_empty() and said[0]["stuff"] in PropGoods.STUFFS, str(got))
	var frames := _rest(kicks, height)
	var rest: Transform3D = kicks.base_of(id)
	var moved := rest.origin.distance_to(at)
	t.check("%s: comes to rest within %d frames" % [mode, frames], frames < 600, "%d frames" % frames)
	var ground_y: float = height.call(rest.origin.x, rest.origin.z)
	match mode:
		"fly":
			t.check("fly: thrown ahead along the push, at least 2 m", rest.origin.x - at.x >= 2.0, "%.1f m along, %.1f m in all" % [rest.origin.x - at.x, moved])
			t.check("fly: at rest on the ground, lying down", absf(rest.origin.y - ground_y) <= 1.0 and absf(rest.basis.y.normalized().y) < 0.5,
				"%.2f m over the ground, up %.2f" % [rest.origin.y - ground_y, rest.basis.y.normalized().y])
		"tip":
			kicks.step(1.0 / 90.0, rest.origin + Vector3.UP * RADIUS, Vector3(14, 0, 0), RADIUS, height)
			_rest(kicks, height)
			var next: Transform3D = kicks.base_of(id)
			t.check("tip: the next hit slides it and it still lies", next.origin.x - rest.origin.x > 0.3 and next.basis.is_equal_approx(rest.basis), "%.2f m" % (next.origin.x - rest.origin.x))
		"shove":
			t.check("shove: slides along the push, no more than SHOVE_MAX_M", rest.origin.x > at.x and Vector2(rest.origin.x - at.x, rest.origin.z - at.z).length() <= PropKicks.SHOVE_MAX_M + 0.05, "%.2f m" % moved)
			t.check("shove: still standing", rest.basis.is_equal_approx(from.basis), "basis kept")
		"knock":
			t.check("knock: it gives a hand's breadth", rest.origin.x - at.x > 0.05 and rest.origin.x - at.x <= PropKicks.KNOCK_MAX_M + 0.01, "%.2f m" % (rest.origin.x - at.x))
			for k in 12:
				kicks.step(1.0 / 90.0, kicks.base_of(id).origin + Vector3.UP * RADIUS, Vector3(24, 0, 0), RADIUS, height)
				_rest(kicks, height)
			var far: Vector3 = kicks.base_of(id).origin - at
			t.check("knock: hit again and again it stays at its place, standing", Vector2(far.x, far.z).length() <= 1.0
				and kicks.base_of(id).basis.is_equal_approx(from.basis), "%.2f m" % far.length())
		"swing", "still":
			t.check("%s: it is where it stood" % mode, rest.is_equal_approx(from), "%.3f m off" % moved)


# Every post and board of the park goes over flat: nothing of it stands on edge, hangs in the air or sinks.
func _all_tip(id: String, kicks, height: Callable) -> void:
	var bad := []
	var tipped := 0
	for one in kicks.count():
		if kicks.mode_at(one) != "tip":
			continue
		tipped += 1
		var from: Transform3D = kicks.base_of(one)
		for k in 4:
			if kicks.mode_at(one) == "tip":
				kicks.step(1.0 / 90.0, from.origin + Vector3.UP * RADIUS, Vector3(14, 0, 0).rotated(Vector3.UP, tipped * 0.7), RADIUS, height)
				_rest(kicks, height)
		var rest: Transform3D = kicks.base_of(one)
		var box: AABB = (kicks.copies_of(one)[0][0] as MultiMesh).mesh.get_aabb()
		var size := from.basis.get_scale() * box.size
		var reach := _reach(box, rest, height)
		# A board lies on its flat side. What is as deep as it is wide may be pushed over a corner.
		var flat := maxf(size.x, size.z) >= PropKicks.TIP_FLAT * minf(size.x, size.z)
		var thick := minf(size.x, size.z) if flat else Vector2(size.x, size.z).length()
		if rest.basis.y.normalized().y > 0.5 or reach.x < -0.5 or reach.x > 0.3 or reach.y > thick + 0.7:
			bad.append([kicks.kind_at(one), "%.1v up %.2f low %.2f high %.2f" % [size, rest.basis.y.normalized().y, reach.x, reach.y]])
	t.check("%s: every post and board lies flat on the ground after a hit" % id, bad.is_empty(), "%d tipped, bad %s" % [tipped, str(bad.slice(0, 6))])


func _rest(kicks, height: Callable) -> int:
	var frames := 0
	while kicks.live_count() > 0 and frames < 600:
		kicks.step(1.0 / 90.0, Vector3(1e6, 0, 1e6), Vector3.ZERO, RADIUS, height)
		frames += 1
	return frames


# How far the lowest and the highest corner are over the ground below them.
func _reach(box: AABB, place: Transform3D, height: Callable) -> Vector2:
	var out := Vector2(INF, -INF)
	for i in 8:
		var corner := place * box.get_endpoint(i)
		var over: float = corner.y - height.call(corner.x, corner.z)
		out = Vector2(minf(out.x, over), maxf(out.y, over))
	return out


func _sounds() -> void:
	var row: Dictionary = EventKinds.juice("prop_kicked")
	t.check("each way to go has its row", PropGoods.MOVES.all(func(move: String) -> bool: return row["moves"].has(move)), str(row["moves"].keys()))
	for stuff: String in PropGoods.STUFFS:
		t.check("%s has a sound that exists" % stuff, SfxBank.TRIM_DB.has(row["stuffs"].get(stuff, {}).get("sound", "")))
	var odd := PropGoods.GOODS.keys().filter(func(kind: String) -> bool:
		return not PropGoods.GOODS[kind][0] in PropGoods.STUFFS or not PropGoods.GOODS[kind][1] in PropGoods.MOVES + [""])
	t.check("every row of the goods is one of these", odd.is_empty(), str(odd))


func _clear_roll(inst: Dictionary, views: Array) -> void:
	var at: Vector3 = inst["pos"]
	var floor_y := func(_x: float, _z: float) -> float: return at.y
	var velocity := Vector3.FORWARD * 18.0
	var kicks = _kicks()
	for hz in [30, 60, 90, 120]:
		for side in [-1, 0, 1]:
			kicks.index([inst], func(_row): return true, views)
			var ball := at + Vector3(-side * 0.25, RADIUS, 1.0)
			for frame in roundi(hz * 0.2):
				kicks.step(1.0 / hz, ball, velocity, RADIUS, floor_y)
				ball += velocity / hz
			var gap: float = kicks.current_of(0).origin.x - ball.x
			var outward: float = absf(gap) if side == 0 else side * gap
			t.check("%d Hz a light prop clears the shell on the struck side (%d)" % [hz, side],
				outward > RADIUS * 1.6, "lateral clearance %.2f m" % outward)


func _collect(node: Node, out: Array) -> void:
	if node is MultiMeshInstance3D:
		out.append(node)
	for child in node.get_children():
		_collect(child, out)


func _first(kicks, mode: String) -> int:
	for id in kicks.count():
		if kicks.mode_at(id) == mode and not kicks.copies_of(id).is_empty():
			return id
	return -1
