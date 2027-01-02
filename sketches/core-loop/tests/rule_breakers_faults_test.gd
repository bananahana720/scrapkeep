extends "res://tests/support/rule_breakers_yard.gd"
# guards: src/build/rule_breakers/effect.gd drop_beaten drop_all
# guards: src/build/rule_breakers/rules.gd hold let_go forget
# guards: src/movement/player_ball.gd roll_past rolled_past rolls_past
# guards: src/movement/exception_hold.gd not_ground
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# What one beaten machine, one new run or one second item must not spoil: the rest of the pack still falls and is still
# caught, a run starts with its own scrap only, and a machine two items hold stays let through until the last one is done.

const TOUGH := 9999.0
# With this word it prints how fast a throw is for a jump pressed at each step around the landing.
const JUMPS := "jumps"
const JUMPS_AROUND := 5
const HEIGHTS: Array[float] = [9.0, 9.12, 9.24, 9.36]
# When the key that slams is let go.
const TAPPED := "at once"
const LANDING := "at the landing"
const HELD := "later"

var _landings := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _stand("rule_breakers_faults_test")
	if T.plays(JUMPS, false):
		await _jumps()
	else:
		await _wall_loses_one()
		await _air_loses_one()
		await _dive_loses_one()
		await _slam_past_it()
		await _two_hold()
		await _somebody_elses()
		await _hovering()
		await _landing_jump()
		await _next_run()
	await _close()


func _tough(pack: Array[Node3D]) -> void:
	for enemy in pack:
		enemy.hp = TOUGH


# Beaten by a blow, as in play, and then waited for until the game has freed it.
func _beat(enemy: Node3D) -> bool:
	var id := enemy.get_instance_id()
	_game.build.item_hit(enemy, TOUGH * 100.0)
	for i in Engine.physics_ticks_per_second:
		if not is_instance_id_valid(id):
			return true
		await physics_frame
	return false


# As the yard's _none_held, but it goes on as soon as it is so.
func _all_free(pack: Array[Node3D]) -> bool:
	for i in 2 * Engine.physics_ticks_per_second:
		if pack.all(func(enemy: Variant) -> bool: return not is_instance_valid(enemy) or not _game.player.exceptions.holding(enemy)):
			return true
		await physics_frame
	return false


func _others(pack: Array[Node3D], gone: int) -> Array[Node3D]:
	var left: Array[Node3D] = []
	for enemy: Variant in pack:
		if is_instance_valid(enemy) and enemy.get_instance_id() != gone:
			left.append(enemy)
	return left


# A slam from above, and the jump that turns it into a throw.
func _throw() -> void:
	_game.player.reset_to(_base + Vector3(0, 9, 0))
	await _ticks(3)
	await _slam()
	_source.press["jump_pressed"] = true
	await _seconds(0.1)


func _wall_loses_one() -> void:
	var it: Node3D = _hold("wrong_way_down")
	_game.player.reset_to(_base)
	var pack := _crowd(8, 4.0)
	await _seconds(0.5)
	_tough(pack)
	# The blow on the wall, far enough off that nobody is there before the end.
	_game.events.bumped.emit(_base + Vector3(0, 1, 26.0), Vector3(0, 0, -1), 20.0)
	var fell: Array[Node3D] = it.falling().duplicate()
	_t.check("wall: several machines fall", fell.size() >= 3, "%d" % fell.size())
	await _ticks(2)
	var gone := fell[0].get_instance_id()
	_t.check("wall: one of them is beaten and freed", await _beat(fell[0]), "")
	fell = _others(fell, gone)
	# Nobody pulls them any more: then they only roll out, at half this speed by now.
	await _seconds(0.6)
	var least := INF
	for enemy in fell:
		least = minf(least, enemy.velocity.z)
	_t.check("wall: the others go on falling after that", least > it.p("fall_speed") * 0.85, "the slowest at %.1f m/s" % least)
	await _seconds(it.p("seconds"))
	_t.check("wall: and are let go", it.falling().is_empty() and await _all_free(pack), "")
	_clear(pack)
	_drop("wrong_way_down")


func _air_loses_one() -> void:
	var it: Node3D = _hold("no_floor")
	_game.player.reset_to(_base)
	var pack := _crowd(8, 3.0)
	await _seconds(0.5)
	_tough(pack)
	await _throw()
	var up: Array[Node3D] = it.in_air().duplicate()
	_t.check("air: several machines go up", up.size() >= 4, "%d" % up.size())
	await _seconds(0.3)
	var gone := up[0].get_instance_id()
	_t.check("air: one of them is beaten and freed up there", await _beat(up[0]), "")
	up = _others(up, gone)
	_tough(up)
	_game.player.reset_to(_base + Vector3(0, 14, 0))
	_source.hold["brake_held"] = true
	await _ticks(4)
	_source.hold["brake_held"] = false
	_t.check("air: the next slam still catches the others", it.caught >= 2, "%d of %d" % [it.caught, up.size()])
	var fast := up.filter(func(enemy: Node3D) -> bool: return enemy.velocity.y < -20.0).size()
	_t.check("air: and drives them down", fast >= 2, "%d" % fast)
	await _seconds(1.5)
	_t.check("air: nobody is kept", it.in_air().is_empty() and await _all_free(pack), "")
	_clear(pack)
	_drop("no_floor")


# The same for one that is beaten on its way down.
func _dive_loses_one() -> void:
	var _it: Node3D = _hold("no_floor")
	_game.player.reset_to(_base)
	var pack := _crowd(8, 3.0)
	await _seconds(0.5)
	_tough(pack)
	await _throw()
	await _seconds(0.5)
	_game.player.reset_to(_base + Vector3(0, 14, 0))
	_source.hold["brake_held"] = true
	await _ticks(4)
	_source.hold["brake_held"] = false
	var down := pack.filter(func(enemy: Node3D) -> bool: return enemy.velocity.y < -20.0)
	_t.check("dive: several machines are driven down", down.size() >= 3, "%d" % down.size())
	if down.size() >= 3:
		var gone: int = down[0].get_instance_id()
		_t.check("dive: one of them is beaten and freed on the way", await _beat(down[0]), "")
		down = down.filter(func(enemy: Variant) -> bool: return is_instance_valid(enemy) and enemy.get_instance_id() != gone)
	# Some bounce off each other first.
	var kept := down.size()
	for i in 3 * Engine.physics_ticks_per_second:
		kept = down.filter(func(enemy: Node3D) -> bool: return _let_through(enemy)).size()
		if kept == 0:
			break
		await physics_frame
	_t.eq("dive: the others come down and are let go", kept, 0)
	_clear(pack)
	_drop("no_floor")


# A thrown machine under the ball is no ground: the slam goes on past it. One machine alone, so that the ball can land
# on no other.
func _slam_past_it() -> void:
	var it: Node3D = _hold("no_floor")
	_game.player.reset_to(_base)
	var pack := _crowd(1, 3.0)
	await _seconds(0.3)
	_tough(pack)
	it.throw_up()
	_t.check("past: a machine is up", it.in_air().size() == 1, "%d" % it.in_air().size())
	await _seconds(0.3)
	var under := pack[0]
	_game.player.reset_to(under.global_position + Vector3.UP * 1.2, Vector3(0, under.velocity.y, 0))
	_source.hold["brake_held"] = true
	var begun := false
	var stood := 0
	for i in ceili(Engine.physics_ticks_per_second * 0.25):
		await physics_frame
		begun = begun or _game.player.kit.slamming
		if _let_through(under) and not under.is_on_floor() and _game.player.state.grounded:
			stood += 1
	_source.hold["brake_held"] = false
	_t.check("past: the slam begins over it", begun, "")
	_t.eq("past: and the ball never stands on it in the air", stood, 0)
	await _seconds(1.5)
	_t.check("past: nobody is kept", it.in_air().is_empty() and await _all_free(pack), "")
	_clear(pack)
	_drop("no_floor")


# Let through the ball for an item's sake, not only until the two are clear of each other.
func _let_through(enemy: Node3D) -> bool:
	return _game.player.exceptions.holding(enemy) and not _game.player.exceptions.releasing(enemy)


func _two_hold() -> void:
	var wall: Node3D = _hold("wrong_way_down")
	var spring: Node3D = _hold("no_floor")
	_game.player.reset_to(_base)
	var pack := _crowd(8, 3.0)
	await _seconds(0.5)
	_tough(pack)
	await _throw()
	_game.events.bumped.emit(_base + Vector3(0, 1, 26.0), Vector3(0, 0, -1), 20.0)
	var both: Array[Node3D] = []
	for enemy: Node3D in wall.falling():
		if enemy in spring.in_air():
			both.append(enemy)
	_t.check("both: a wall takes machines that are up", both.size() >= 3, "%d" % both.size())
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		if wall.falling().is_empty():
			break
	both = both.filter(func(enemy: Node3D) -> bool: return enemy in spring.in_air())
	_t.check("both: the wall is done first", wall.falling().is_empty() and both.size() >= 3, "%d still up" % both.size())
	var kept := both.filter(_let_through).size()
	_t.eq("both: who is still up stays let through the ball", kept, both.size())
	await _seconds(2.5)
	_t.check("both: after the last item nobody is", spring.in_air().is_empty() and await _all_free(pack), "")
	_clear(pack)
	_drop("wrong_way_down")
	_drop("no_floor")


# A drone sets its own height, so it would never come down to be let go.
func _hovering() -> void:
	var it: Node3D = _hold("no_floor")
	_game.player.reset_to(_base)
	var pack := _crowd(3, 3.0)
	var drone: Node3D = _game.ctx.spawner.spawn_enemy("winch_drone", _base + Vector3(2.5, 4, 1))
	pack.append(drone)
	await _seconds(0.3)
	_tough(pack)
	it.throw_up()
	_t.check("drone: the others go up, it does not", it.in_air().size() == 3 and not drone in it.in_air(), "%d" % it.in_air().size())
	_clear(pack)
	_drop("no_floor")


# Whoever holds it gives it back while the wall still pulls it, as the ball's own ram does after a moment.
func _given_back(wall: Node3D, enemy: Node3D) -> void:
	_game.player.hold_ahead(enemy)
	wall.turn_down(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1))
	_game.player.put_down(enemy)
	await _ticks(3)
	_t.check("rammed: it stays let through for as long as the wall pulls it", enemy in wall.falling() and _let_through(enemy), "")
	wall.forget()
	_t.check("rammed: and is let go after that", not _let_through(enemy), "")


# As one that the ball rammed, nobody threw and that falls out of its way: the wall's hold is the only one left then.
func _fell_aside(wall: Node3D, enemy: Node3D) -> void:
	_game.player.roll_past(enemy)
	wall.turn_down(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1))
	_game.player.rolled_past(enemy.get_instance_id())
	_t.check("fell aside: the wall keeps what the ball is past", enemy in wall.falling() and _let_through(enemy), "")
	wall.forget()
	await _ticks(3)
	_t.check("fell aside: and is let go after that", not _let_through(enemy), "")


# As one that the ball carries ahead to throw it.
func _somebody_elses() -> void:
	var wall: Node3D = _hold("wrong_way_down")
	_game.player.reset_to(_base)
	var pack := _crowd(3, 5.0)
	await _seconds(0.5)
	_tough(pack)
	_game.player.hold_ahead(pack[0])
	_game.events.bumped.emit(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1), 20.0)
	_t.check("carried: the wall takes it too", pack[0] in wall.falling(), "")
	wall.forget()
	_t.check("carried: who held it first still does", _let_through(pack[0]) and not _let_through(pack[1]), "")
	_game.player.put_down(pack[0])
	await _given_back(wall, pack[2])
	await _fell_aside(wall, pack[1])
	_clear(pack)
	_drop("wrong_way_down")


# The boulder is scrap of the run that made it: neither the next run nor another try gets it.
func _next_run() -> void:
	_game.flow.new_run()
	await _seconds(0.3)
	var own: int = _game.run.scrap
	var id: String = _game.run.run_id
	_load_boulder("new run")
	_game.flow.new_run()
	_t.check("new run: another run has begun", _game.run.run_id != id and not "the_pot" in _game.run.parts, "")
	_t.eq("new run: it starts with its own scrap only", _game.run.scrap, own)
	await _seconds(0.3)
	# Found after the park was entered, so another try does not have it.
	var start: int = _game.run.snapshot_value("scrap")
	_load_boulder("retry")
	_game.flow.retry_stage()
	_t.check("retry: the item is gone with the try", _game.build.rules.item("the_pot") == null, "")
	_t.eq("retry: the scrap is what it was at the entrance", _game.run.scrap, start)
	await _seconds(0.3)


func _load_boulder(when: String) -> void:
	var it: Node3D = _hold("the_pot")
	it.take(_game.player.ball_position() + Vector3(0, 0, 25), 60)
	_t.eq("%s: a boulder stands there" % when, it.worth, 60)


# A slam from `high` up with a jump that reaches the ball in step `press` of the fall, none for a negative one. `brake`
# says when the key that slams is let go. Returns the step it landed in and the top speed upwards.
func _slam_jump(high: float, press: int, brake: String) -> Dictionary:
	_game.player.reset_to(_base)
	await _seconds(0.4)
	_game.build.rules.item("no_floor").forget()
	_game.player.reset_to(_base + Vector3(0, high, 0))
	await _ticks(3)
	var began := Engine.get_physics_frames()
	var out := {"landed": -1, "top": 0.0, "slams": 0}
	var on_slam := func(_at: Vector3, _s: float, _f: float) -> void:
		out.slams += 1
		if out.landed < 0:
			out.landed = Engine.get_physics_frames() - began
	_game.events.slammed.connect(on_slam)
	_source.hold["brake_held"] = true
	for i in Engine.physics_ticks_per_second:
		var now := Engine.get_physics_frames() - began
		if brake == TAPPED and now >= 3 or brake == LANDING and out.landed >= 0:
			_source.hold["brake_held"] = false
		# Polled in this step, it reaches the ball in the next one.
		if now + 1 == press:
			_source.press["jump_pressed"] = true
		await physics_frame
		out.top = maxf(out.top, _game.player.state.velocity.y)
		if out.landed >= 0 and now > maxi(out.landed, press) + roundi(0.2 * Engine.physics_ticks_per_second):
			break
	_source.hold["brake_held"] = false
	_game.events.slammed.disconnect(on_slam)
	return out


# The ball meets the ground anywhere within its last step, so a few heights are tried. The lowest throw counts.
func _lowest(offset: int, brake: String) -> Dictionary:
	var least := INF
	var tops := []
	var slams := []
	for high: float in HEIGHTS:
		if not _landings.has(high):
			_landings[high] = (await _slam_jump(high, -1, TAPPED)).landed
		var made: Dictionary = await _slam_jump(high, _landings[high] + offset, brake)
		tops.append(snappedf(made.top, 0.1))
		slams.append(made.slams)
		least = minf(least, made.top)
	return {"least": least, "text": "top speeds %s m/s, slams landed %s" % [tops, slams]}


func _landing_jump() -> void:
	var it: Node3D = _hold("no_floor")
	var want: float = it.p("throw_speed")
	var after := await _lowest(1, HELD)
	_t.check("jump: a step after the landing it throws as its number says", absf(after.least - want) < 3.0, after.text)
	var on_it := await _lowest(0, HELD)
	# With the slam key still down the slam would begin again in the next step and eat the throw.
	_t.check("jump: in the step of the landing it throws as its number says", absf(on_it.least - want) < 3.0, on_it.text)
	_drop("no_floor")


func _jumps() -> void:
	var _it := _hold("no_floor")
	for brake: String in [TAPPED, LANDING, HELD]:
		for offset in range(-JUMPS_AROUND, JUMPS_AROUND + 1):
			var made := await _lowest(offset, brake)
			print("JUMPS key let go %s, step %+d: %s" % [brake, offset, made.text])
	_t.check("jumps: every fall landed", _landings.values().all(func(step: int) -> bool: return step > 0), str(_landings))
