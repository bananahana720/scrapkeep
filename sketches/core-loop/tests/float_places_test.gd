extends SceneTree

# Where the Dam lets its tank floats go (ambient.json): the three quiet stretches of the canal and the ends of their way,
# measured against the park's own layout, so that neither moves without the other.

const T := preload("res://tests/support/t.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const FloatFlock := preload("res://src/presentation/float_flock.gd")
const LAYOUT := "res://src/world/park/park_dam.json"
const CANAL := [112.0, 144.0]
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
	for row: Dictionary in AmbientKinds.floats_in("park_dam"):
		t.check("%s: does not wait on forbidden ground" % row["id"], not _in(ends, row["at"][0], row["at"][1]))
	for hz: int in [60, 90, 120]:
		for pace: float in [10.0, 18.0, 28.0]:
			_past_the_first_crew(t, hz, pace, behind, ends)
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


func _in(places: Array[Rect2], x: float, z: float) -> bool:
	return places.any(func(place: Rect2) -> bool: return place.has_point(Vector2(x, z)))
