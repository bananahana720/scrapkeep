extends SceneTree
# The blast's clock, crank and lamp rows on a made-up slope, with a ball that is only a point.
# 0. The Pit's file of rows has every field, and a wrong one is found.
# 1. The first hit starts the siren, the next two wind it back to full, a third wind does nothing.
#    Before the first hit and from the first shot on, winding does nothing either.
# 2. One more lamp row is lit with each hit, and the rows stand along the front edge, one above the other.
# 3. A ball rolling through the crank turns it once per pass at 60, 90 and 120 Hz. One that is placed
#    there, one that leans on it and one that passes wide do not. The hook turns it too.
# 4. The face comes down at the same tick of its clock at every rate, and nothing in the module stands up.
# 5. The drawn bulbs: dark glass before the first hit, then white row by row, and no other light.
# 6. A ball that rocks to and fro on the crank counts once until it has really gone.

const PitBlast := preload("res://src/world/pit_blast.gd")
const BlastLamps := preload("res://src/world/blast_lamps.gd")
const BlastRows := preload("res://src/world/blast_rows.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

const ID := "face"
const ROW := {"id": ID, "at": [0, 0], "yaw_deg": 90, "size": [57, 20, 62], "post": [-5, 34], "siren_s": 9}
const HOME := Vector3(-60, 1, 0)

var _t := T.new("pit_blast_test")
var _blast: PitBlast
var _player: StubPlayer
var _events: StubEvents
var _lids := {}
var _told: Array[String] = []


class StubState:
	var velocity := Vector3.ZERO


class StubPlayer extends RefCounted:
	var state := StubState.new()
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at

	func add_external_accel(_accel: Vector3) -> void:
		pass


class StubEvents extends RefCounted:
	signal harpoon_bit(body: Node3D, at: Vector3)

	func bite(body: Node3D) -> void:
		harpoon_bit.emit(body, body.global_position)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rows()
	_check_winding()
	_check_too_late()
	_check_lamps()
	_check_bulbs()
	for hz: int in [60, 90, 120]:
		_check_passes(hz)
		_check_fall(hz)
	_check_misses()
	_check_hook()
	_check_rocking()
	_drop()
	quit(_t.verdict())


# The hidden slope, and the block's top over it while the lid is on.
func _height(x: float, z: float) -> float:
	for lid: Array in _lids.values():
		if (lid[0] as Rect2).has_point(Vector2(x, z)):
			return lid[1]
	return -20.0 * clampf(x / 57.0, 0.0, 1.0)


func _set_lid(id: String, area: Rect2, top: float) -> void:
	if top == -INF:
		_lids.erase(id)
	else:
		_lids[id] = [area, top]


func _drop() -> void:
	if _blast != null:
		_blast.teardown()
		_blast.free()
		_blast = null
	_lids.clear()


func _fresh(draw := false) -> void:
	_drop()
	_told.clear()
	_player = StubPlayer.new()
	_player.at = HOME
	_events = StubEvents.new()
	_blast = PitBlast.new()
	root.add_child(_blast)
	_blast.moment.connect(func(_id: String, what: String, _at: Vector3) -> void: _told.append(what))
	_blast.build([ROW], {"height": _height, "lid": _set_lid, "player": _player, "events": _events, "draw": draw}, {})


func _wait(seconds: float, hz := 90) -> void:
	for i in roundi(seconds * hz):
		_blast.step(1.0 / hz)


func _pass(speed: float, hz: int, wide := 0.0) -> void:
	var mid := _blast.post_of(ID) + Vector3.UP
	_player.state.velocity = Vector3(speed, 0, 0)
	for i in roundi(20.0 / speed * hz) + 1:
		_player.at = mid + Vector3(-10.0 + speed * i / hz, 0, wide)
		_blast.step(1.0 / hz)
	_player.state.velocity = Vector3.ZERO
	_player.at = HOME


func _check_rows() -> void:
	var data := BlastRows.read(BlastRows.PATH % "park_pit")
	_t.eq("the Pit's rows can be built", BlastRows.faults(data, "park_pit"), [] as Array[String])
	_t.eq("the Pit has one face", BlastRows.of("park_pit").size(), 1)
	_t.eq("a park without a file has none", BlastRows.of("park_dam"), [])
	var row: Dictionary = data["blast_rows"][0]
	for wrong: Array in [["a field nothing reads", {"sirens": 9.0}, ""], ["a misspelt field", {"sirens": 9.0}, "siren_s"], ["a missing field", {}, "post"], ["a wrong type", {"size": [57.0, 20.0]}, ""],
			["a word for a number", {"yaw_deg": "east"}, ""]]:
		var bad := row.merged(wrong[1], true)
		bad.erase(wrong[2])
		_t.check("%s is found" % wrong[0], not BlastRows.faults(data.merged({"blast_rows": [bad]}, true), "park_pit").is_empty())
	_t.check("a row that stands twice is found", not BlastRows.faults(data.merged({"blast_rows": [row, row]}, true), "park_pit").is_empty())
	_t.check("a file for another park is found", not BlastRows.faults(data, "park_dam").is_empty())


func _check_winding() -> void:
	_fresh()
	_t.check("winding before the first hit does nothing", not _blast.wind(ID) and _blast.phase_of(ID) == PitBlast.Phase.WHOLE)
	_t.check("the first hit starts the siren", _blast.crank(ID) and not _blast.crank(ID))
	for k in 2:
		_wait(5.0)
		_t.near("%d: five seconds are gone" % k, _blast.fuse_left(ID), 4.0, 0.02)
		_t.check("%d: winding works" % k, _blast.wind(ID))
		_t.near("%d: the siren has its full length again" % k, _blast.fuse_left(ID), 9.0)
		_t.eq("%d: the count can be read" % k, _blast.winds_of(ID), k + 1)
	_wait(5.0)
	_t.check("a third wind does nothing", not _blast.wind(ID) and _blast.winds_of(ID) == 2)
	_t.near("a third wind leaves the clock alone", _blast.fuse_left(ID), 4.0, 0.02)
	_t.eq("each wind is told once", _told.count("wound"), 2)


func _check_too_late() -> void:
	_fresh()
	_blast.crank(ID)
	_wait(9.1)
	_t.eq("the first shot has gone", _told.count("shot"), 1)
	_t.check("winding after the first shot does nothing", not _blast.wind(ID) and _blast.winds_of(ID) == 0)
	_wait(5.0)
	_t.check("the face is down and stays down", _blast.phase_of(ID) == PitBlast.Phase.DOWN and not _blast.wind(ID) and not _blast.crank(ID))


func _check_lamps() -> void:
	_fresh()
	var lit: Array[int] = [_blast.lamps_lit(ID)]
	_blast.crank(ID)
	lit.append(_blast.lamps_lit(ID))
	for k in 3:
		_blast.wind(ID)
		lit.append(_blast.lamps_lit(ID))
	_t.eq("one more row with each hit, three at most", lit, [0, 1, 2, 3, 3] as Array[int])
	var top := -INF
	for k in PitBlast.LAMP_ROWS:
		var row := _blast.lamp_row(ID, k)
		var places: PackedVector3Array = row.get_meta("places")
		var ends := [_blast.local_of(ID, row.global_transform * places[0]), _blast.local_of(ID, row.global_transform * places[-1])]
		_t.check("row %d runs along the front edge" % k, ends[0].z > 53.0 and ends[0].z < 57.0
			and absf(ends[0].x + ends[1].x) < 0.01 and absf(ends[0].x) > 26.0 and absf(ends[0].x) < 31.0, str(ends))
		_t.check("row %d stands above the one before" % k, ends[0].y > top + 1.0 and row.get_child_count() == 0, str(ends[0].y))
		top = ends[0].y


func _lit_rows() -> Array:
	return range(PitBlast.LAMP_ROWS).map(func(k: int) -> bool: return BlastLamps.is_lit(_blast.lamp_row(ID, k)))


func _check_bulbs() -> void:
	_fresh(true)
	_t.eq("no bulb shines before the first hit", _lit_rows(), [false, false, false])
	_blast.crank(ID)
	_t.eq("the first hit lights the lowest row", _lit_rows(), [true, false, false])
	_blast.wind(ID)
	_t.eq("the second hit lights the next", _lit_rows(), [true, true, false])
	_blast.wind(ID)
	_t.eq("the third hit lights the last", _lit_rows(), [true, true, true])
	_t.check("lit bulbs are white", BlastLamps.WHITE.s < 0.1 and BlastLamps.WHITE.v > 0.9)
	_t.eq("nothing but the bulbs gives light", _blast.find_children("*", "Light3D", true, false).size(), 0)
	for k in PitBlast.LAMP_ROWS:
		var row := _blast.lamp_row(ID, k)
		var box: AABB = row.get_node("Fittings").get_aabb()
		_t.near("row %d stands on the block" % k, row.position.y + box.position.y, 0.0, 0.05)
		_t.check("row %d stays on the block's width" % k, box.position.x > -31.0 and box.end.x < 31.0, str(box))
	_wait(13.0)
	_t.check("the lamps are gone with the rock", not _blast.lamp_row(ID, 0).is_visible_in_tree())


func _check_passes(hz: int) -> void:
	_fresh()
	for k in 3:
		_pass(30.0, hz)
		_t.eq("%d Hz: pass %d turns the crank once" % [hz, k + 1], _blast.lamps_lit(ID), k + 1)
	_pass(30.0, hz)
	_t.eq("%d Hz: a fourth pass does nothing" % hz, _blast.winds_of(ID), 2)


func _check_fall(hz: int) -> void:
	_fresh()
	_blast.crank(ID)
	var tops: Array[float] = []
	var rose := false
	for body in _blast.find_children("Blast_*_top*", "AnimatableBody3D", true, false):
		tops.append(body.position.y)
	var ticks := 0
	while _blast.phase_of(ID) != PitBlast.Phase.DOWN and ticks < 20 * hz:
		_blast.step(1.0 / hz)
		ticks += 1
		var i := 0
		for body in _blast.find_children("Blast_*_top*", "AnimatableBody3D", true, false):
			rose = rose or body.position.y > tops[i] + 0.0001
			tops[i] = body.position.y
			i += 1
	_t.near("%d Hz: it is down after the same time" % hz, float(ticks) / hz, 12.5, 0.03)
	_t.check("%d Hz: no solid rises" % hz, not rose and tops.size() == PitBlast.STRIPS)
	_t.eq("%d Hz: six shots, one slide, one rest" % hz, [_told.count("shot"), _told.count("slide"), _told.count("rest")], [6, 1, 1])
	_t.check("%d Hz: the block no longer counts as ground" % hz, _lids.is_empty())


func _check_misses() -> void:
	_fresh()
	_player.at = _blast.post_of(ID) + Vector3.UP
	_wait(1.0)
	_t.eq("a ball placed at the crank at rest does not turn it", _blast.phase_of(ID), PitBlast.Phase.WHOLE)
	_player.at = HOME
	_wait(0.1)
	_player.state.velocity = Vector3(14, 0, 0)
	_player.at = Vector3(40, 1, 34)
	_wait(0.1)
	_t.eq("a ball placed on the far side does not turn it", _blast.phase_of(ID), PitBlast.Phase.WHOLE)
	_pass(14.0, 90, 3.0)
	_t.eq("a ball that passes 3 m wide does not turn it", _blast.phase_of(ID), PitBlast.Phase.WHOLE)


func _check_hook() -> void:
	_fresh()
	var other := StaticBody3D.new()
	root.add_child(other)
	_events.bite(other)
	_t.eq("a hook in something else does nothing", _blast.phase_of(ID), PitBlast.Phase.WHOLE)
	other.free()
	var bites := _blast.find_children("Blast_*_crank", "StaticBody3D", true, false)
	_t.eq("the crank has one body for the hook", bites.size(), 1)
	_t.eq("only the hook finds it", bites[0].collision_layer, Augments.GRAPPLE_HANDLE_MASK)
	_events.bite(bites[0])
	_t.eq("the hook turns the crank", _blast.phase_of(ID), PitBlast.Phase.SIREN)
	_events.bite(bites[0])
	_t.eq("the hook winds it", _blast.winds_of(ID), 1)


func _check_rocking() -> void:
	_fresh()
	var mid := _blast.post_of(ID) + Vector3.UP
	_player.state.velocity = Vector3(14, 0, 0)
	for off: float in [0.0, 3.0, 0.0, -3.0, 0.0]:
		_player.at = mid + Vector3(off, 0, 0)
		_wait(0.05)
	_t.check("rocking on the crank counts once", _blast.phase_of(ID) == PitBlast.Phase.SIREN and _blast.winds_of(ID) == 0)
	for off: float in [5.0, 0.0]:
		_player.at = mid + Vector3(off, 0, 0)
		_wait(0.05)
	_t.eq("coming back from 5 m counts again", _blast.winds_of(ID), 1)
