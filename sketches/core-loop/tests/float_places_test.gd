extends SceneTree

# Where the Dam lets its tank floats go (ambient.json): the three quiet stretches of the canal and the ends of their way,
# measured against the park's own layout, so that neither moves without the other.

const T := preload("res://tests/support/t.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const FloatFlock := preload("res://src/presentation/float_flock.gd")
const LAYOUT := "res://src/world/park/park_dam.json"
const CANAL := [112.0, 144.0]
const MIDDLE_X := 128.0
# In the last quiet stretch they may run ahead along the walls, from here on and this far off the middle.
const AHEAD_FROM_Z := 0.0
const AHEAD_OFF_M := 7.0
const QUIET := [[-438.0, -364.0], [-335.0, -100.0], [-45.0, 34.0]]


func _initialize() -> void:
	var t := T.new("float_places_test")
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var behind := AmbientKinds.floats_behind("park_dam")
	var ends := AmbientKinds.floats_end("park_dam")
	for stretch: Array in QUIET:
		var open := 0
		for z in range(int(stretch[0]) + 1, int(stretch[1])):
			for x: float in CANAL:
				open += 0 if _in(behind, x, z) else 1
		t.eq("z %d to %d is a quiet stretch over the whole width" % stretch, open, 0)
	for row: Dictionary in layout["stoplog_rows"]:
		var pond: Array = row["pond"]
		var dry := 0
		for x in range(int(pond[0]), int(pond[0] + pond[2])):
			for z in range(int(pond[1]), int(pond[1] + pond[3]) + 6):
				dry += 0 if _in(ends, x, z) else 1
		t.eq("%s: neither the pond nor the timbers are theirs" % row["id"], dry, 0)
		t.check("%s: they still come up to it" % row["id"], not _in(ends, row["at"][0], pond[1] - 1.0))
	var yard: Array = layout["landmark"]["warden"]["anchor"]
	t.check("nor is the first Warden's yard", _in(ends, yard[0], yard[2]) and _in(ends, yard[0], yard[2] - 120.0))
	var ahead := AmbientKinds.floats_ahead("park_dam")
	for place in ahead:
		t.check("ahead only along the wall: %s" % place, place.position.y >= AHEAD_FROM_Z
			and (place.end.x <= MIDDLE_X - AHEAD_OFF_M or place.position.x >= MIDDLE_X + AHEAD_OFF_M), str(place))
	for row: Dictionary in AmbientKinds.floats_in("park_dam"):
		t.check("%s: does not wait on forbidden ground" % row["id"], not _in(ends, row["at"][0], row["at"][1]))
	var boards: Array = layout["destructible_rows"].filter(func(row: Dictionary) -> bool:
		return Rect2(105.0, AHEAD_FROM_Z, 46.0, 60.0).has_point(Vector2(row["at"][0], row["at"][2])) and row["size"][1] > 1.0)
	t.check("boards stand beside the last quiet stretch", boards.size() >= 4, str(boards.size()))
	for hz: int in [60, 90, 120]:
		for pace: float in [10.0, 18.0, 28.0]:
			_past_the_first_crew(t, hz, pace, behind, ends)
		for lane: float in [122.0, 128.0, 134.0]:
			for pace: float in [14.0, 22.0]:
				_goodbye_at_the_pond(t, hz, lane, pace, behind, ends, ahead, boards)
	quit(t.verdict())


# From the start past the group at the intake: the hook's aim at the crew before it stays free, and they still come along.
func _past_the_first_crew(t: T, hz: int, pace: float, behind: Array[Rect2], ends: Array[Rect2]) -> void:
	var before := 0
	var over := 0
	var along := 6
	for group in 3:
		var lane: float = [118.0, 128.0, 137.0][group]
		var flock := FloatFlock.new()
		flock.setup(AmbientKinds.floats_in("park_dam"), group, func(_x: float, _z: float) -> float: return 0.0, Callable(), behind, ends)
		var ball := Vector3(lane, 1.0, -450.0)
		while ball.z < -250.0:
			var braking := ball.z > -375.0 and ball.z < -366.0
			var velocity := Vector3.BACK * (pace * 0.4 if braking else pace)
			ball += velocity / hz
			flock.step(1.0 / hz, ball, velocity, true, PackedVector3Array(), Callable(), Vector3.BACK)
			if not QUIET.any(func(stretch: Array) -> bool: return ball.z >= stretch[0] and ball.z <= stretch[1]):
				continue
			for tin in flock.tins:
				var from: Vector3 = tin.pos - ball
				if tin.state == FloatFlock.REST or tin.state == FloatFlock.KNOCKED or from.length() > 40.0:
					continue
				before += 1 if from.z > 1.0 and absf(from.x) < 2.5 else 0
				over += 1 if absf(from.x) < 1.0 and absf(from.z) < 6.0 and from.y > 0.6 else 0
		along = mini(along, flock.beside().size())
	var what := "past the first crew at %d m/s, %d Hz" % [pace, hz]
	t.eq(what + ": nobody runs before the ball", before, 0)
	t.eq(what + ": nobody hops over it", over, 0)
	t.check(what + ": and they come along", along >= 3, str(along))


# With everybody along, on three lanes of the canal: they wave ahead of the ball for a second, and until the stretch
# ends nobody does so in the middle.
func _goodbye_at_the_pond(t: T, hz: int, lane: float, pace: float, behind: Array[Rect2], ends: Array[Rect2], ahead: Array[Rect2], boards: Array) -> void:
	var flock := FloatFlock.new()
	flock.setup(AmbientKinds.floats_in("park_dam"), 3, func(_x: float, _z: float) -> float: return 0.0, Callable(), behind, ends, ahead)
	flock.hurdles = AmbientKinds.floats_hurdles("park_dam")
	var ball := Vector3(lane, 1.0, -372.0)
	var waved := 0.0
	var middle := 0
	var wet := 0
	var through := 0
	var over := 0
	var last := {}
	while ball.z < 66.0:
		ball.z += pace / hz
		flock.step(1.0 / hz, ball, Vector3.BACK * pace, true, PackedVector3Array(), Callable(), Vector3.BACK)
		var waving := flock.tins.filter(func(tin) -> bool: return tin.state == FloatFlock.BYE)
		var before := waving.filter(func(tin) -> bool: return tin.pos.z > ball.z + 2.0 and tin.pos.z < ball.z + 16.0)
		waved += 1.0 / hz if before.size() >= 2 else 0.0
		wet += waving.filter(func(tin) -> bool: return _in(ends, tin.pos.x, tin.pos.z)).size()
		# The boards beside the last quiet stretch stand until the ball breaks them.
		for tin in flock.tins:
			for board: Dictionary in boards:
				var at: Array = board["at"]
				if ball.z < at[2] - 1.0 and float(last.get(tin.id, INF)) < at[2] and tin.pos.z >= at[2] and absf(tin.pos.x - at[0]) < board["size"][0] * 0.5 + FloatFlock.RADIUS:
					through += 1 if tin.pos.y - FloatFlock.RADIUS < board["size"][1] else 0
					over += 1
			last[tin.id] = tin.pos.z
		if ball.z < 34.0:
			middle += waving.filter(func(tin) -> bool: return tin.pos.z > ball.z + 1.0 and absf(tin.pos.x - MIDDLE_X) < AHEAD_OFF_M - 0.1).size()
	var what := "goodbye at the pond, ball at x %d, %d m/s, %d Hz" % [lane, pace, hz]
	t.check(what + ": they wave ahead of it for a second", waved >= 1.0, "%.2f s" % waved)
	t.eq(what + ": nobody ahead in the middle before the stretch ends", middle, 0)
	t.eq(what + ": nobody goes in", wet, 0)
	t.eq(what + ": and nobody runs through a board that still stands", through, 0)
	t.check(what + ": they jump over it", over >= 2, str(over))


func _in(places: Array[Rect2], x: float, z: float) -> bool:
	return places.any(func(place: Rect2) -> bool: return place.has_point(Vector2(x, z)))
