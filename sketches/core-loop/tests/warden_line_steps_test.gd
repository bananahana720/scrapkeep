extends SceneTree
# guards: src/build/scrap_field.gd lying laid_gone _waiting _waiting_row _lay _come_out

# The hundreds of pieces and gears a Warden drops come out over several steps, never all in one picture. Nothing of them is
# lost on the way: whoever asks for what lies there, saves it or pulls it in has all of it, and a new park has none.

const T := preload("res://tests/support/t.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")

const PIECES := 750
const COGS := 150
const BURSTS := 6
const BURST_PIECES := 30
const BURST_COGS := 5
# The middle of the highest piece is this far over what it lies on.
const GAP_M := 0.27
const AT_ONCE := 60
const FAR := Vector3(900.0, 0.0, 900.0)
const LAID_LINES := 9
const STEP_S := 1.0 / 64.0


class Ground:
	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, lift, z)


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
	var out := _drawn(field)
	var _gone := field.laid_gone()
	_t.eq("a run saved in the same moment holds it all", _held(field), {"scrap": PIECES, "cogs": COGS})
	_t.eq("and the save brings none of it out", _drawn(field), out)
	field.free()

	# The same for a crowd beaten in one step, so close that their loot falls in one heap: a save moves none of it.
	await _slope()
	var unsaved := _crowd_drop()
	_step_on(unsaved)
	field = _crowd_drop()
	out = _drawn(field)
	_t.eq("a crowd's drop is saved whole", _held(field), {"scrap": BURSTS * BURST_PIECES, "cogs": BURSTS * BURST_COGS})
	_t.eq("and the save brings none of that out", _drawn(field), out)
	var gaps := field.lying().map(func(row: Array) -> float: return _gap(row))
	_t.check("every piece is saved on its ground", gaps.min() > 0.0 and gaps.max() < GAP_M, "%.2f to %.2f m over it" % [gaps.min(), gaps.max()])
	_step_on(field)
	_t.eq("and the save moves none of them", _places(field), _places(unsaved))
	unsaved.free()
	field.free()

	# Laid pieces are folded into the new ones where there are too many. A save must not count such a piece twice.
	for steps_before: int in [0, 3, 8, 30]:
		field = _field()
		var laid := _lay_the_park(field)
		field.drop_line(Vector3.ZERO, Vector3.FORWARD, 30.0, PIECES, _luck(), 6.0)
		for _i: int in steps_before:
			field.step(FAR, 0.0, STEP_S)
		var gone := field.laid_gone()
		var left := field.lying()
		field.free()
		var again := _field()
		_lay_the_park(again, gone)
		again.lay_again(left)
		# Laying it again may fold more of the park's own.
		_t.eq("saved %d steps after the fall, the park comes back with as much scrap" % steps_before, _worth(again, again.laid_gone().size(), laid), laid + PIECES)
		again.free()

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


# A park's own scrap, but for the spots that were taken. Says how many pieces it has.
func _lay_the_park(field: ScrapField, gone: Array = []) -> int:
	var lines: Array = []
	for i: int in LAID_LINES:
		lines.append([Vector2(-60.0, 100.0 + i * 9.0), Vector2(60.0, 100.0 + i * 9.0)])
	field.lay_out(Ground.new(), lines, 1.0, _luck())
	var laid := field.count()
	field.note_laid(gone)
	return laid


# The worth of all scrap there: what the park still lays, and what lies there besides.
func _worth(field: ScrapField, gone: int, laid: int) -> int:
	return laid - gone + int(_held(field)["scrap"])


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


func _slope() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -4.0, 0.0)
	ground.rotation.z = 0.2
	root.add_child(ground)
	for _i: int in 2:
		await physics_frame


# How far the middle of what lies there is over the slope.
func _gap(row: Array) -> float:
	var from := Vector3(float(row[1]), 50.0, float(row[3]))
	var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 100.0))
	return float(row[2]) - (hit["position"] as Vector3).y


func _crowd_drop() -> ScrapField:
	var field := _field()
	for i: int in BURSTS:
		field.drop(Vector3(i * 0.8, 0.0, 0.0), BURST_PIECES, _luck(), true)
		field.drop_cogs(Vector3(i * 0.8, 0.0, 0.0), BURST_COGS, true)
	return field


func _step_on(field: ScrapField) -> void:
	for _i: int in 60:
		field.step(FAR, 0.0, STEP_S)


func _places(field: ScrapField) -> Array:
	var spots := field.lying().map(func(row: Array) -> String: return "%s %.2f %.2f %.2f %d" % row)
	spots.sort()
	return spots


func _held(field: ScrapField) -> Dictionary:
	var out := {"scrap": 0, "cogs": 0}
	for row: Array in field.lying():
		out[row[0]] += int(row[4])
	return out
