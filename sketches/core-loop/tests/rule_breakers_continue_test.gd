extends SceneTree
# guards: src/build/rule_breakers/rules.gd boulder_now boulder_as_left
# guards: src/build/rule_breakers/the_pot.gd as_it_stands stand_as_left
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# A run that is closed while a boulder stands, or while a burst one still pays out, goes on with that scrap.

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")
const POT := "the_pot"

var _t := T.new("rule_breakers_continue_test")
var _c: Continued


func _initialize() -> void:
	_c = Continued.new(self, "rule_breakers_continue_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	_c.game.run.add_part(POT, "test")
	_c.game.build.recompute()
	await _closed("found in this park")
	# The next park is entered with it.
	_c.game.flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	await _closed("held at the entrance")
	_c.close()
	quit(_t.verdict())


func _pot() -> Node3D:
	return _c.game.build.rules.item(POT)


# One boulder has just burst and has paid nothing yet, the next one stands, and the game is closed.
func _closed(when: String) -> void:
	_c.game.ctx.calm = true
	var road: Vector3 = _c.game.ctx.terrain.spawn_point(_c.game.run.stage)
	await _c.roll_to(_c.game.ctx.terrain.drop_point(road.x, road.z, 1.1), 20)
	var it := _pot()
	var at: Vector3 = _c.game.player.ball_position() + Vector3(0, 0, 25)
	it.take(at, 50)
	it.burst(1.0)
	it.take(at, 60)
	it.hoops = 3
	at = it.global_position
	var lay := _near(at)
	_c.game.flow.keep_now()
	_t.check("%s: Continue goes on" % when, await _c.again())
	_c.game.ctx.calm = true
	it = _pot()
	if not _t.check("%s: the item is on the ball" % when, it != null, ""):
		return
	_t.eq("%s: the boulder holds its scrap and its hoops" % when, [it.worth, it.hoops], [60, 3])
	_t.check("%s: and stands where it stood" % when, it.global_position.distance_to(at) < 3.0, "%.1f m off" % it.global_position.distance_to(at))
	await _c.ticks(ceili(0.2 * Engine.physics_ticks_per_second))
	_t.eq("%s: the burst one still pays" % when, _near(at) - lay, 50)


# The scrap that lies around this place.
func _near(at: Vector3) -> int:
	var sum := 0
	for piece: Array in _c.game.build.scrap.lying():
		if piece[0] != "plate" and Vector2(piece[1] - at.x, piece[3] - at.z).length() < 15.0:
			sum += int(piece[4])
	return sum
