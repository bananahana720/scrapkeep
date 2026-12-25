extends SceneTree

# The big things beside the road answer the ball (src/presentation/prop_heaves.gd). The real dressing of the Dig, built as
# the game builds it. A ball bowls in under a truck: the near side goes up at once and lets it through, the truck comes
# down behind it once and hard, bounces small, and stands level a hand further on. Even a slow ball gets it off the ground
# and nowhere rolls through it. A ball beside it, over it or standing moves nothing. Every big thing of every park has its drawn copies. Not covered: the look, which needs a drawn run.

const T := preload("res://tests/support/t.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const PropHeaves := preload("res://src/presentation/prop_heaves.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const RADIUS := 1.0
const SPEED := 22.0
const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]

var t := T.new("prop_heaves_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	MotionPrefs.reset_for_tests()
	for park: String in PARKS:
		_stands(park)
	var made := _dress("park_pit")
	var heaves: PropHeaves = made[0]
	var truck := _find(made[1], "haul_truck")
	for hz in [60, 90, 120]:
		_ride(heaves, truck, hz)
		_clears(heaves, truck, hz, 4.0)
		_clears(heaves, truck, hz, 12.0)
	_leaves_alone(heaves, truck)
	_shoves_no_further(_dress("park_pit")[0], truck)
	MotionPrefs.reduced_motion = true
	var calm := _ride_through(_dress("park_pit")[0], truck, 90)
	t.check("with little motion it goes up less and still answers", not calm["said"].is_empty() and calm["top"] > 0.1 and calm["top"] < 1.0, "%.2f m" % calm["top"])
	MotionPrefs.reset_for_tests()
	var row := EventKinds.juice("prop_heaved")
	for what in ["up", "down"]:
		t.check("every stuff has a sound for %s" % what, ["iron", "tin", "stone", "soft", "wood"].all(func(stuff: String) -> bool: return String(row[what][stuff]) != ""))
	quit(t.verdict())


func _dress(park: String) -> Array:
	var world := ParkProps.world_for(park)
	var file := ParkProps.load_json(ParkProps.FILE_DIR + park + ".json")
	var kit := ParkProps.load_json(String(file.get("kit", "")))
	var c := ParkProps.context(world["map"], world["ground"], world["stage"])
	var list := ParkProps.expand(file, kit, world["map"], world["ground"], c)
	var built := ParkProps.build_nodes(list, kit)
	root.add_child(built)
	var views: Array = built.find_children("*", "GeometryInstance3D", true, false)
	var heaves := PropHeaves.new()
	heaves.index(list, ParkProps.heavable, views)
	return [heaves, list, views]


func _stands(park: String) -> void:
	var made := _dress(park)
	var heaves: PropHeaves = made[0]
	var big: Array = made[1].filter(ParkProps.heavable)
	var bare := range(heaves.count()).filter(func(id: int) -> bool: return not heaves.box_of(id).has_volume())
	t.check("%s: every big thing has its place and its drawn copies" % park, heaves.count() == big.size() and bare.is_empty(), "%d big, %d without a copy" % [big.size(), bare.size()])


# The number of the first big thing of this kind.
func _find(list: Array, kind: String) -> int:
	return list.filter(ParkProps.heavable).find_custom(func(inst: Dictionary) -> bool: return inst["kind"] == kind)


# A ball straight through the middle of it, from outside to outside.
func _ride_through(heaves: PropHeaves, id: int, hz: int, speed := SPEED, over := 0.0) -> Dictionary:
	var base := heaves.start_of(id)
	var box := base * heaves.box_of(id)
	var way := Vector3.RIGHT
	var half := box.size.x * 0.5 + 3.0
	var ball := Vector3(box.get_center().x, base.origin.y + RADIUS + over, box.get_center().z) - way * half
	var said := []
	var top := 0.0
	var first_in := -1
	var gone := -1
	for tick in hz * 4:
		ball += way * speed / hz
		if first_in < 0 and ball.x > box.position.x:
			first_in = tick
		if gone < 0 and ball.x > box.end.x + RADIUS:
			gone = tick
		for one: Dictionary in heaves.step(1.0 / hz, ball, way * speed, RADIUS):
			said.append([one["what"], float(tick - first_in) / hz if first_in >= 0 else 0.0, float(tick - gone) / hz if gone >= 0 else -1.0, one["speed"]])
		top = maxf(top, (heaves.place_of(id) * _near_foot(heaves, id)).y - (base * _near_foot(heaves, id)).y)
		if tick > hz and heaves.live_count() == 0:
			break
	return {"said": said, "top": top, "live": heaves.live_count()}


# The corner at the foot that the ball comes to first, in the thing's own space.
func _near_foot(heaves: PropHeaves, id: int) -> Vector3:
	var base := heaves.start_of(id)
	var box := heaves.box_of(id)
	var best := Vector3.ZERO
	var least := INF
	for i in 8:
		var corner := box.get_endpoint(i)
		if corner.y <= box.position.y + 0.01 and (base * corner).x < least:
			least = (base * corner).x
			best = corner
	return best


func _ride(heaves: PropHeaves, id: int, hz: int) -> void:
	var before := heaves.start_of(id)
	var ride := _ride_through(heaves, id, hz)
	var said: Array = ride["said"]
	var what := "%d Hz: " % hz
	t.check(what + "it answers within 0.1 s of the touch", not said.is_empty() and said[0][0] == "up" and said[0][1] <= 0.1, str(said))
	t.check(what + "the near side goes up far enough for the ball", ride["top"] > RADIUS * 2.0, "%.2f m" % ride["top"])
	t.check(what + "it goes up once and comes down hard behind the ball", said.filter(func(one: Array) -> bool: return one[0] == "up").size() == 1
		and said.size() >= 2 and said[1][0] == "down" and said[1][2] >= 0.0 and said[1][3] > 6.0, str(said))
	t.check(what + "it bounces smaller and rests", ride["live"] == 0 and said.size() <= 4 and said[-1][3] < said[1][3], str(said))
	var after := heaves.start_of(id)
	t.check(what + "it stands level again", after.basis.is_equal_approx(before.basis) and is_equal_approx(after.origin.y, before.origin.y))


# From a radius behind the near edge to the far edge the underside is over the ball. The first moments, in which it still
# comes up, do not count: nothing in the game goes up at once.
func _clears(heaves: PropHeaves, id: int, hz: int, speed: float) -> void:
	var base := heaves.start_of(id)
	var box := base * heaves.box_of(id)
	var ball := Vector3(box.position.x - 3.0, base.origin.y + RADIUS, box.get_center().z)
	var since := 0.0
	var least := INF
	while ball.x < box.end.x:
		ball.x += speed / hz
		heaves.step(1.0 / hz, ball, Vector3.RIGHT * speed, RADIUS)
		since += 1.0 / hz if heaves.live_count() > 0 else 0.0
		if since > PropHeaves.UP_SLOW_S and ball.x > box.position.x + RADIUS:
			var turned := heaves.place_of(id)
			var foot := heaves.box_of(id).position.y
			var normal := turned.basis.y.normalized()
			var under := turned * Vector3(0.0, foot, 0.0)
			least = minf(least, (under - ball).dot(normal) * signf(normal.y) - RADIUS)
	t.check("%d Hz: at %d m/s it stays off the ball" % [hz, int(speed)], least > -0.1 and least < INF, "%.2f m" % least)
	for tick in hz * 3:
		heaves.step(1.0 / hz, ball + Vector3.RIGHT * 9.0, Vector3.RIGHT * speed, RADIUS)
	t.check("%d Hz: after %d m/s it rests" % [hz, int(speed)], heaves.live_count() == 0)


func _leaves_alone(heaves: PropHeaves, id: int) -> void:
	var box := heaves.start_of(id) * heaves.box_of(id)
	t.check("a ball that all but stands moves nothing", _ride_through(heaves, id, 90, PropHeaves.HEAVE_SPEED - 0.5)["said"].is_empty())
	t.check("a ball over it moves nothing", _ride_through(heaves, id, 90, SPEED, box.size.y + 1.0)["said"].is_empty())
	var beside := heaves.step(1.0 / 90.0, Vector3(box.get_center().x, box.position.y + RADIUS, box.end.z + 3.0), Vector3.RIGHT * SPEED, RADIUS)
	t.check("a ball beside it moves nothing", beside.is_empty())


func _shoves_no_further(heaves: PropHeaves, id: int) -> void:
	var first := heaves.start_of(id).origin
	for i in 8:
		_ride_through(heaves, id, 90)
	var gone := first.distance_to(heaves.start_of(id).origin)
	t.check("rammed again and again it stays near its place", gone > PropHeaves.SHOVED_M and gone <= PropHeaves.SHOVED_MAX_M + 0.001, "%.2f m" % gone)
