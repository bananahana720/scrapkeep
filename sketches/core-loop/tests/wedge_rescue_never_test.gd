extends SceneTree
# smoke: fixed-fps=60

# When the wedge rescue (core/wedge_rescue.gd) must keep its hands off, with the ball alone on a pad. What the game holds on
# purpose is in wedge_rescue_holds_test. Every case is played twice: as it is, and with the one rule it is about taken out
# of the rescue. The first run leaves the ball alone, the second moves it, so each case shows that it can fail.
#   no key, one way only, a brake held          the player does not try to get out
#   a pause                                     what was tried before it is forgotten
#   an open corner, two walls far apart         free ground lies behind the ball
#   three ways into a corner it can leave       two of them lie 120 degrees apart, and behind the ball 240 stay open
#   slow                                        it moves, if not fast
#   a current                                   water holds it against the keys
#   danger, no floor, a moved floor, no room    the last free place is not what it was
# PLANT --plant-always -> [the ball is left alone], every rule out at once

const Rig := preload("res://tests/support/wedge_rig.gd")
const T := preload("res://tests/support/t.gd")

const NO_SOUND := ["return _places[i].at if _sound(ctx, _places[i]) else Vector3.INF", "return _places[i].at"]
# Open ground overhead gives the player 3 s more (wedge_rescue_gap_test). Here that would hide the rule each case is about.
const NO_JUMP := ["_pushed_s < STUCK_S + JUMP_S and _jumps_out(player, ball)", "false"]
const ALWAYS_WEDGED := ["if not _wedged(ctx, ball, failed):", "if false:"]


var t := T.new("wedge_rescue_never_test")
var rig: Rig
# The slab the ball rolls over last before it is jammed.
var _slab: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	rig = Rig.new(self)
	rig.light()
	await _never("no key", _no_key, [["	if way == Vector3.ZERO:\n		return false\n", "	if way == Vector3.ZERO:\n		way = Vector3.FORWARD if _pushed_s < 2.0 else Vector3.BACK\n"]])
	await _never("one way only", _one_way, [["if failed.size() < 2:", "if failed.is_empty():"]])
	await _never("the brake is held", _brake, [["	if intent.brake_held:\n		return Vector3.ZERO\n", ""]])
	await _never("a pause in between", _pause, [["	elif tick - _last_tick > 1:\n		_forget()\n", ""]])
	await _never("an open corner", _open_corner, [ALWAYS_WEDGED])
	await _never("three ways into a corner", _three_ways, [["_widest_open(failed) <= ROUND_OPEN", "true"]])
	await _never("two walls far apart", _two_walls, [[" or ball.distance_to(_still_at) >= STILL_M", ""]])
	await _never("slow beside a wall", _slow, [["nearest.gain < nearest.s * CREEP_MPS", "true"]])
	await _never("against a current", _current, [["world.pushes_at(ball)", "false"]])
	await _never("the last place is in danger", _danger, [["world.harms_at(place.at)", "false"]])
	await _never("the last place has no floor", _slab_case.bind(func() -> void: _slab.free()), [NO_SOUND])
	await _never("the last place has moved", _slab_case.bind(func() -> void: _slab.global_position.x += 1.5), [["(now.floor != place.floor or now.lay.is_equal_approx(place.lay))", "true"]])
	await _never("something stands on the last place", _slab_case.bind(_fill_slab), [NO_SOUND])
	rig.free_all()
	quit(t.verdict())


# `play` returns where the rescue put the ball, INF when it left it alone.
func _never(label: String, play: Callable, without: Array) -> void:
	var always := T.plant_active("--plant-always")
	rig.rescue = Rig.planted([NO_JUMP] + (without if always else []))
	var to: Vector3 = await play.call()
	_tidy()
	t.check("%s: the ball is left alone" % label, not to.is_finite(), "put at %s" % to)
	if always:
		return
	rig.rescue = Rig.planted([NO_JUMP] + without)
	to = await play.call()
	_tidy()
	t.check("%s: without the rule it is moved" % label, to.is_finite())


func _tidy() -> void:
	rig.clear()
	if is_instance_valid(_slab):
		_slab.free()


func _jam() -> void:
	rig.low_deck()
	await rig.roll_in()


func _no_key() -> Vector3:
	await _jam()
	await rig.push(Rig.AHEAD, 1.0)
	await rig.push(Rig.BACK, 1.0)
	return await rig.push(Vector2.ZERO, 5.0)


# Back is the way out over free ground, so this is stuck by all but the count of ways.
func _one_way() -> Vector3:
	await _jam()
	await _break()
	return await rig.push(Rig.BACK, 6.0)


func _brake() -> Vector3:
	await _jam()
	var to: Vector3 = await rig.push(Rig.AHEAD, 2.2, {"brake_held": true})
	return to if to.is_finite() else await rig.push(Rig.BACK, 2.6, {"brake_held": true})


# Pushes ahead and back, a break, and less than the whole time again: what came before the break does not count.
func _pause() -> Vector3:
	await _jam()
	await rig.push(Rig.AHEAD, 1.6)
	await rig.push(Rig.BACK, 1.6)
	await _break()
	var to: Vector3 = await rig.push(Rig.AHEAD, 1.6)
	return to if to.is_finite() else await rig.push(Rig.BACK, 1.6)


func _break() -> void:
	paused = true
	await rig.wait(0.5)
	paused = false


func _open_corner() -> Vector3:
	rig.box(Vector3(40.0, 6.0, 1.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, -12.0)))
	rig.box(Vector3(1.0, 6.0, 40.0), Transform3D(Basis.IDENTITY, Vector3(4.1, 3.0, 0.0)))
	await rig.roll_in()
	rig.put(Vector3(2.55, 1.0, -10.45))
	var to: Vector3 = await rig.push(Rig.RIGHT, 2.4)
	return to if to.is_finite() else await rig.push(Rig.AHEAD, 2.4)


# Two walls that meet ahead at 50 degrees: nothing leads on, and back it rolls out freely.
func _three_ways() -> Vector3:
	for side: float in [-1.0, 1.0]:
		var lies := Basis(Vector3.UP, deg_to_rad(25.0) * side)
		rig.box(Vector3(0.6, 8.0, 16.0), Transform3D(lies, Vector3(0.0, 0.0, -24.0) + lies * Vector3(side * 0.3, 0.0, 8.0)))
	await rig.roll_in()
	var to := Vector3.INF
	for degrees: float in [0.0, -60.0, 60.0, 0.0, -60.0, 60.0]:
		if not to.is_finite():
			to = await rig.push(Vector2(sin(deg_to_rad(degrees)), cos(deg_to_rad(degrees))), 1.0)
	return to


# Two seconds into one wall, back over open ground, and two into the next: never four in one place.
func _two_walls() -> Vector3:
	rig.box(Vector3(40.0, 6.0, 1.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, -12.0)))
	rig.box(Vector3(1.0, 6.0, 60.0), Transform3D(Basis.IDENTITY, Vector3(22.0, 3.0, 20.0)))
	await rig.roll_in()
	await rig.push(Rig.AHEAD, 1.8)
	await rig.push(Rig.BACK, 1.2)
	return await rig.push(Rig.RIGHT, 4.5)


# As in deep sand: the ball creeps at a fifth of a metre a second along a wall and back, never half a metre off.
func _slow() -> Vector3:
	await rig.roll_in()
	rig.box(Vector3(1.0, 6.0, 4.0), Transform3D(Basis.IDENTITY, Vector3(1.55, 3.0, -17.0)))
	var to := rig.at()
	for lap in 2:
		for way: Vector2 in [Rig.AHEAD, Rig.BACK]:
			rig.source.hold = {"move": way}
			for i in roundi(1.4 * Engine.physics_ticks_per_second):
				to.z -= way.y * 0.2 / Engine.physics_ticks_per_second
				rig.put(to)
				await rig.tick()
				if rig.at().distance_to(to) > Rig.PUT_M:
					return rig.at()
	return Vector3.INF


# A stream presses the ball on a wall: the way back is free ground, and the stream is stronger than the keys.
func _current() -> Vector3:
	rig.box(Vector3(40.0, 6.0, 1.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, -12.0)))
	await rig.roll_in()
	rig.ctx.root.world.pushes = true
	var to := Vector3.INF
	for way: Vector2 in [Rig.AHEAD, Rig.BACK]:
		rig.source.hold = {"move": way}
		for i in roundi(2.5 * Engine.physics_ticks_per_second):
			rig.player.add_external_accel(Vector3.FORWARD * 90.0)
			var was := rig.at()
			await rig.tick()
			if not to.is_finite() and rig.at().distance_to(was) > 2.0:
				to = rig.at()
	rig.ctx.root.world.pushes = false
	return to


func _danger() -> Vector3:
	await _jam()
	rig.ctx.root.world.harms = true
	var to: Vector3 = await rig.struggle()
	rig.ctx.root.world.harms = false
	return to


func _slab_case(change: Callable) -> Vector3:
	_slab = rig.box(Vector3(8.0, 0.3, 24.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, 6.0)))
	rig.low_deck()
	rig.put(Rig.REST + Vector3(0.0, 0.3, 8.0), Vector3.FORWARD * 15.0)
	await rig.push(Rig.AHEAD, 1.8)
	change.call()
	await rig.wait(0.1)
	return await rig.struggle()


func _fill_slab() -> void:
	rig.box(Vector3(6.0, 3.0, 22.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.9, 6.0)))
