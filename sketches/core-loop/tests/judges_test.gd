extends SceneTree

# The three judges at the dam: their numbers, and that they stand before the ball is past.

const Judges := preload("res://src/presentation/judges.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const PaintedNumber := preload("res://src/presentation/painted_number.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("judges_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_verdicts()
	_every_number_can_be_painted()
	_ready_in_time()
	_a_ball_that_drops_back()
	_the_real_way()
	_read_from_the_water()
	quit(_t.verdict())


func _verdicts() -> void:
	var alike := 0
	var kind_strict := 0
	var top := 0
	for step in 11:
		for number in 6:
			var marks := Judges.verdict(step / 10.0, number)
			alike += int(marks[0] == marks[1] or marks[0] == marks[2] or marks[1] == marks[2])
			kind_strict += int(marks[Judges.STRICT] >= mini(marks[0], marks[1]) - 1)
			top += int(marks.max() >= Judges.TOP)
	_t.eq("they never agree", alike, 0)
	_t.eq("one is always clearly too strict", kind_strict, 0)
	_t.eq("nobody gives the top one", top, 0)
	_t.check("a better ride gets more from everybody", range(3).all(func(i: int) -> bool: return Judges.verdict(1.0, 4)[i] > Judges.verdict(0.0, 4)[i]))


func _every_number_can_be_painted() -> void:
	for number in Judges.TOP:
		_t.check("%d has strokes" % number, PaintedNumber.STROKES.has(str(number)))


func _judges() -> Judges:
	var bodies := []
	for i in 3:
		var body := Node3D.new()
		var view := MeshInstance3D.new()
		view.mesh = BoxMesh.new()
		body.add_child(view)
		bodies.append([body, null])
	var judges := Judges.new()
	root.add_child(judges)
	judges.setup(bodies, Judges.verdict(0.5, 1))
	return judges


func _ready_in_time() -> void:
	var judges := _judges()
	_t.check("nothing can be read before the ball sets off", not judges.all_up())
	var early := false
	for i in 90:
		judges.step(1.0 / 90.0, 0.0)
		early = early or not judges.happened.is_empty()
	_t.check("and nobody works while it is not coming", not early)
	var stood := []
	for i in 101:
		judges.step(1.0 / 90.0, i / 100.0)
		stood.append_array(judges.happened.filter(func(thing: Array) -> bool: return thing[0] == "up").map(func(_thing) -> int: return i))
		judges.happened.clear()
	_t.eq("three numbers stand, one after the other", stood.size(), 3)
	_t.check("the strict one last", stood[0] < stood[1] and stood[1] < stood[2], str(stood))
	_t.check("all of them when the ball has come up", judges.all_up())
	judges.free()
	# One long frame must not swallow a number.
	judges = _judges()
	judges.step(0.5, 1.0)
	_t.check("also after one long frame", judges.all_up() and judges.happened.size() == 3)
	judges.free()


func _a_ball_that_drops_back() -> void:
	var judges := _judges()
	judges.step(0.1, 0.5)
	var cover: Node3D = judges.find_child("Cover", true, false)
	var held := cover.rotation.x
	judges.step(0.1, 0.2)
	_t.check("the pawl holds when the ball drops back", is_equal_approx(cover.rotation.x, held))
	judges.free()


# The Dam's own water: 147 m up its face, then 96 m on over the crest at 19 m/s until the park changes.
func _the_real_way() -> void:
	var from := Vector2(147.0, 96.0)
	_t.eq("at the foot they have not begun", Judges.way_up(from, from), 0.0)
	_t.check("at the top of the climb none of them is done", Judges.way_up(Vector2(0.0, 96.0), from) < Judges.SPANS[0].y)
	var done := 0.0
	var left := 96.0
	while left > 0.0:
		left -= 19.0 / 90.0
		done += 1.0 / 90.0 if Judges.way_up(Vector2(0.0, left), from) >= 1.0 else 0.0
	_t.check("all three stand a second and a half before the park changes", done >= 1.5, "%.2f s" % done)


# Where the Dam has them, from the chase camera behind a ball in the middle of the stream or near its banks, as the ball
# skims from the crest to the park's end: big enough to read, and in the picture.
func _read_from_the_water() -> void:
	var row := AmbientKinds.judges("park_dam")
	var from := Vector2(row["from_m"][0], row["from_m"][1])
	for lane: float in [0.0, 14.0, 30.0]:
		for pace: float in [19.0, 24.0]:
			var read := 0.0
			var left := from.y
			while left > 3.5:
				left -= pace / 90.0
				var depth: float = left + row["at"][1] + 7.7
				var px: float = Judges.COVER_M * 2.0 * row["size"] / depth / tan(deg_to_rad(40.0)) * 540.0
				var aside: float = (row["at"][0] - lane + Judges.APART_M * row["size"]) / depth / tan(deg_to_rad(40.0))
				read += 1.0 / 90.0 if px >= 42.0 and aside < 16.0 / 9.0 and Judges.way_up(Vector2(0.0, left), from) >= 1.0 else 0.0
			_t.check("%d m/s at x %d: all three can be read before the park changes" % [pace, lane], read >= 1.2, "%.2f s" % read)
