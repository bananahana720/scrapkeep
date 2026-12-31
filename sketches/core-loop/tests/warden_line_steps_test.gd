extends SceneTree

# The hundreds of pieces and gears a Warden drops come out over several steps, never all in one picture. Nothing of them is
# lost on the way: whoever asks for what lies there, saves it or pulls it in has all of it, and a new park has none.

const T := preload("res://tests/support/t.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")

const PIECES := 750
const COGS := 150
const AT_ONCE := 60
const FAR := Vector3(900.0, 0.0, 900.0)
const STEP_S := 1.0 / 64.0

var _t: T = T.new("warden_line_steps_test")


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_cast")
func _run() -> void:
	var field := _dropped()
	var before := _drawn(field)
	_t.check("the fall itself lays none or few of them", before <= AT_ONCE, "%d" % before)
	var most := 0
	for _i: int in 30:
		field.step(FAR, 0.0, STEP_S)
		var now := _drawn(field)
		most = maxi(most, now - before)
		before = now
	_t.check("no step lays more than a few", most > 0 and most <= AT_ONCE, "%d" % most)
	_t.eq("in the end all that fit are there", before, ScrapField.MAX_PIECES + COGS)
	_t.eq("and hold all that was dropped", _held(field), {"scrap": PIECES, "cogs": COGS})
	field.free()

	field = _dropped()
	_t.eq("a run saved in the same moment holds it all", _held(field), {"scrap": PIECES, "cogs": COGS})
	field.free()

	field = _dropped()
	var pulled := field.pull_along_segment(Vector3.ZERO, Vector3.FORWARD * 30.0, 20.0, 0.0)
	_t.eq("a card taken in the same moment pulls in all of them", pulled, ScrapField.MAX_PIECES + COGS)
	field.free()

	field = _dropped()
	field.clear()
	for _i: int in 5:
		field.step(FAR, 0.0, STEP_S)
	_t.eq("a new park has none of them", _drawn(field), 0)
	field.free()

	field = _field()
	field.drop_line(Vector3.ZERO, Vector3.FORWARD, 30.0, 20, _luck())
	_t.eq("a short line lies there at once", _drawn(field), 20)
	field.free()
	quit(_t.verdict())


func _field() -> ScrapField:
	var field := ScrapField.new()
	root.add_child(field)
	field.setup()
	return field


func _luck() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng


func _dropped() -> ScrapField:
	var field := _field()
	field.begin_batch()
	field.drop_line(Vector3.ZERO, Vector3.FORWARD, 30.0, PIECES, _luck(), 6.0)
	field.drop_cogs_line(Vector3.ZERO, Vector3.FORWARD, 30.0, COGS, 6.0)
	field.end_batch()
	return field


func _drawn(field: ScrapField) -> int:
	var total := 0
	for child: Node in field.find_children("*", "MultiMeshInstance3D", true, false):
		var many := (child as MultiMeshInstance3D).multimesh
		total += many.visible_instance_count if many.visible_instance_count >= 0 else many.instance_count
	return total


func _held(field: ScrapField) -> Dictionary:
	var out := {"scrap": 0, "cogs": 0}
	for row: Array in field.lying():
		out[row[0]] += int(row[4])
	return out
