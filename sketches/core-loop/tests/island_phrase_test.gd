# smoke: timeout=200s
extends SceneTree
# PLANT --plant-blind -> [each weapon breaks the hanging stone]
# PLANT --plant-blind-coming -> [a ball that rolls clear of the stone is told nothing]
# PLANT --plant-cheap -> [the quiet is 3 s longer]
# PLANT --plant-high -> [the stone hangs below 14 m for 0.8 s before it lets go]
# PLANT --plant-jump -> [its height never jumps]
# PLANT --plant-keep -> [nothing of the phrase lands]
# PLANT --plant-late -> [a landed stone cannot be shot]
# PLANT --plant-no-turn -> [the stone misses a ball at 16 m/s that turns]
# PLANT --plant-small -> [the stone hits a ball at 16 m/s that holds its line]
# PLANT --plant-wide -> [a shot 6 m beside breaks nothing]

# The hanging island's two blows, driven tick by tick on a stub world: the stone that hangs, the shot that breaks it, the
# warning of the next blow, who is hit, and how the stone moves. No physics, so each clock is only a step length.

const T := preload("res://tests/support/t.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Lash := preload("res://src/combat/island_lash.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const Events := preload("res://src/core/game_events.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")

const GROUND := 46.0

# The real fight, with the few places the checks set up or read by hand.
class Fight extends Islands:
	# Where the last stone dropped by hand comes down.
	var spot := Vector3.ZERO

	func fresh(w: Warden, dt: float) -> void:
		_clear_marks()
		for k: int in ceili(5.0 / dt):
			_view.advance(dt)
		_start_phrase()
		_reload = 0.0
		_down = 10.0
		_still = 0.0
		_stands = false
		_next_string = _next_rope(0)
		w.target.state.grounded = true

	func ball_moves(at: Vector3, v: Vector3) -> void:
		_ball_at = at
		_speed_before = v

	func tick_fight(w: Warden, dt: float, attack: bool) -> void:
		var v: Vector3 = w.target.state.velocity
		if attack:
			_attack(w, w.target.at, v, dt)
		_step_marks(w, w.target.at, v, dt)
		_view.advance(dt)

	func drop(w: Warden) -> void:
		var v: Vector3 = w.target.state.velocity
		_drop_stone(w, w.target.at, v)
		spot = marks().back().center + _way_of(v) * STONE_AHEAD
		spot.y = w.terrain.height(spot.x, spot.z)

	func throw_at(w: Warden, string: int, v: Vector3) -> void:
		_throw_rope(w, string, w.target.at, v)

	func throw_next(w: Warden) -> void:
		throw_at(w, _next_rope(0), w.target.state.velocity)

	func stone() -> Vector3:
		return _view.stone_at()

	# The ropes on their way out that have not struck.
	func ropes_out() -> Array[Lash]:
		var out: Array[Lash] = []
		for node: Node in _view.get_children():
			var lash := node as Lash
			if lash != null and lash.visible and lash.age() < 1.0:
				out.append(lash)
		return out

	func shorten_wait(seconds: float) -> void:
		_reload -= seconds

	# Planted: the later blow comes first and passes for the sooner one.
	func muddle_blows() -> void:
		_hazards.reverse()
		_hazards[0].seconds = 0.1 + _hazards[0].age

class Bowl:
	func height(_x: float, _z: float) -> float:
		return 46.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		var _sized := out.resize(points.size())
		out.fill(46.0)
		return out

class Exceptions:
	func hold(_who: Variant) -> void:
		pass

class State:
	var grounded := true
	var velocity := Vector3.ZERO

class Ball:
	var state := State.new()
	var exceptions := Exceptions.new()
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at

class Fleet:
	var ctx: Variant = null
	var heard := Events.new()

	func events() -> Events:
		return heard

class Warden extends Node3D:
	var terrain := Bowl.new()
	var target := Ball.new()
	var fleet := Fleet.new()
	var kind := "warden"
	var home := Vector3(0, 66, 520)
	var landed_attack := ""
	var hits := 0

	func replace_posture(_posture: Variant) -> void:
		pass

	func deal_big_hit(_shove: Vector3) -> bool:
		hits += 1
		return true

var t := T.new("island_phrase_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in [60, 90, 120]:
		for cuts: int in [1, 2]:
			var w := Warden.new()
			root.add_child(w)
			var driver := Fight.new()
			driver.install(w)
			for i: int in cuts:
				driver.gone[i] = true
			driver.hits = cuts
			var dt := 1.0 / hz
			var tag := "%d Hz, %d cut" % [hz, cuts]
			_hang(w, driver, dt, tag)
			_shots(w, driver, dt, tag)
			_after_a_shot(w, driver, dt, tag)
			_coming(w, driver, dt, tag)
			_who_is_hit(w, driver, dt, tag)
			w.fleet.heard.free()
			w.free()
	quit(t.verdict())


# A clean floor with the ball rolling north through the middle of the bowl.
func _fresh(w: Warden, driver: Fight, speed: float, dt: float) -> void:
	driver.fresh(w, dt)
	w.target.state.velocity = Vector3.BACK * speed
	w.target.at = Vector3(0, GROUND + 0.5, 480)


# One tick: the ball rolls on, the marks fill, what hangs moves. With `attack` the Warden also starts what is due.
func _tick(w: Warden, driver: Fight, dt: float, attack := false) -> void:
	var ball: Ball = w.target
	ball.at += ball.state.velocity * dt
	driver.ball_moves(ball.at, ball.state.velocity)
	driver.tick_fight(w, dt, attack)


func _run_for(w: Warden, driver: Fight, seconds: float, dt: float, attack := false) -> void:
	for k: int in roundi(seconds / dt):
		_tick(w, driver, dt, attack)


# It hangs where a shot can reach it for long enough, and never moves farther in a tick than it can fall.
func _hang(w: Warden, driver: Fight, dt: float, tag: String) -> void:
	_fresh(w, driver, 16.0, dt)
	driver.drop(w)
	var low := 0.0
	var share := 0.0
	var worst := 0.0
	var was: float = driver.stone().y - GROUND
	for k: int in roundi(2.2 / dt) - 1:
		_tick(w, driver, dt)
		var stone: Vector3 = driver.stone()
		share = (k + 1) * dt / 2.2
		var high := stone.y - GROUND
		if T.plant_active("--plant-high"):
			high += 5.0
		if T.plant_active("--plant-jump") and k == roundi(1.0 / dt):
			high -= 3.0
		if share <= 0.76 and high < 14.0:
			low += dt
		# The fastest it goes: 114 m/s as it drops in, 9 m/s on the jerking line, 35 m/s once let go.
		var most := 115.0 if share <= 0.2 + dt / 2.2 else (10.0 if share <= 0.76 else 35.0)
		worst = maxf(worst, absf(high - was) / dt / most)
		was = high
	var _a := t.check("%s: the stone hangs below 14 m for 0.8 s before it lets go" % tag, low >= 0.8, "%.2f s" % low)
	var _b := t.check("%s: its height never jumps" % tag, worst <= 1.0, "%.2f of the fastest fall" % worst)
	_run_for(w, driver, 0.2, dt)


# A shot of this weapon from the ball, at its own range, that passes `beside` metres from the stone.
func _shoot(w: Warden, driver: Fight, weapon: String, beside: float) -> void:
	var stone: Vector3 = driver.stone()
	if not stone.is_finite():
		stone = driver.spot + Vector3.UP * 1.9
	var reach: float = Weapons.BASE[weapon].range_m
	var back := minf(20.0, reach * 0.6)
	var from := Vector3(stone.x, GROUND + 1.0, stone.z - back)
	var mark := stone + Vector3.RIGHT * beside
	var ground := weapon in HungLoad.GROUND_WEAPONS
	if ground:
		# These pass under it: the lane, the throw and the claw.
		mark.y = GROUND
		from = Vector3(mark.x, GROUND + 0.5, from.z)
	var long := minf(reach, from.distance_to(mark) + (4.0 if ground else 30.0))
	w.fleet.heard.shot_fired.emit(weapon, from, from + from.direction_to(mark) * long)


func _shots(w: Warden, driver: Fight, dt: float, tag: String) -> void:
	if T.plant_active("--plant-blind"):
		for row: Dictionary in w.fleet.heard.shot_fired.get_connections():
			w.fleet.heard.shot_fired.disconnect(row.callable)
	var missed: Array[String] = []
	var wide: Array[String] = []
	var late: Array[String] = []
	for weapon: String in Weapons.ALL:
		var aside := 0.0 if T.plant_active("--plant-wide") else 6.0
		for case: Array in [["beside", 1.0, aside], ["hung", 1.0, 0.0], ["landed", 2.4, 0.0]]:
			_fresh(w, driver, 16.0, dt)
			driver.drop(w)
			_run_for(w, driver, 1.0 if T.plant_active("--plant-late") else float(case[1]), dt)
			var before: int = driver.stones_shot
			_shoot(w, driver, weapon, case[2])
			var broke: bool = driver.stones_shot == before + 1 and not driver.stone().is_finite()
			if case[0] == "hung" and not broke:
				missed.append(weapon)
			elif case[0] == "beside" and driver.stones_shot != before:
				wide.append(weapon)
			elif case[0] == "landed" and driver.stones_shot != before:
				late.append(weapon)
	var _a := t.eq("%s: each weapon breaks the hanging stone" % tag, missed, [] as Array[String])
	var _b := t.eq("%s: a shot 6 m beside breaks nothing" % tag, wide, [] as Array[String])
	var _c := t.eq("%s: a landed stone cannot be shot" % tag, late, [] as Array[String])
	if T.plant_active("--plant-blind"):
		var _joined := w.fleet.heard.shot_fired.connect(driver.shot.bind(w))


# The Warden runs on by himself: a stone is shot, then nothing of its phrase lands and the quiet is 3 s longer.
func _after_a_shot(w: Warden, driver: Fight, dt: float, tag: String) -> void:
	# While it hangs, and after the second cut also while it falls with the rope already out.
	var times: Array[float] = [1.0]
	if driver.cuts() == 2:
		times.append(1.95)
	for since: float in times:
		_fresh(w, driver, 16.0, dt)
		var had: int = driver.stones
		for k: int in roundi(12.0 / dt):
			_tick(w, driver, dt, true)
			if driver.stones > had:
				break
		# The ball stays put in the picture of the marks from here on: slow enough to keep it on the floor of the test.
		_run_for(w, driver, since, dt, true)
		var out: Array[Lash] = driver.ropes_out()
		var rope_out: int = driver.marks().size() - 1
		var struck: int = driver.struck.pluck + driver.struck.ballast
		var hits: int = w.hits
		var thrown: int = driver.plucks + driver.stones
		_shoot(w, driver, Weapons.RAPID_LASER, 0.0)
		if T.plant_active("--plant-cheap"):
			driver.shorten_wait(3.0)
		var what := "%s, shot %.2f s after the stone started" % [tag, since]
		# Planted: the rope is thrown afresh, as if nobody had called it back.
		if T.plant_active("--plant-keep") and out.size() == 1:
			out[0].throw(Islands.FEET[0], Vector3.FORWARD, w.terrain, 1.0)
		if T.plant_active("--plant-keep"):
			driver.throw_next(w)
		var _b := t.eq("%s: no mark is left" % what, driver.threats(), 1 if T.plant_active("--plant-keep") else 0)
		var waited := 0.0
		# A rope that was called back is gone this soon. One on its way still shows.
		var still_out := false
		while driver.plucks + driver.stones == thrown + (1 if T.plant_active("--plant-keep") else 0) and waited < 14.0:
			_tick(w, driver, dt, true)
			waited += dt
			if waited < 0.7:
				still_out = out.size() == 1 and out[0].visible
		if since > 1.8:
			var _a := t.check("%s: the rope is out, and is called back" % what, rope_out == 1 and out.size() == 1
					and not still_out, "%d marks, %d ropes" % [rope_out, out.size()])
		var quiet: float = (3.5 if driver.cuts() == 1 else 3.3) + 3.0
		var _c := t.check("%s: nothing of the phrase lands" % what, driver.struck.pluck + driver.struck.ballast == struck and w.hits == hits,
				"%d blows" % (w.hits - hits))
		var _d := t.near("%s: the quiet is 3 s longer" % what, waited, quiet, 2.5 * dt)


# What `coming_blow` says for a ball that rolls on, rolls clear, or has both blows ahead of it.
func _coming(w: Warden, driver: Fight, dt: float, tag: String) -> void:
	var blind := T.plant_active("--plant-blind-coming")
	_fresh(w, driver, 16.0, dt)
	var _a := t.check("%s: nothing comes on a clean floor" % tag, driver.coming_blow().is_empty())
	driver.drop(w)
	_run_for(w, driver, 1.1, dt)
	var next: Dictionary = driver.coming_blow()
	var told: Vector3 = next.get("at", Vector3.INF)
	var stone_mark: Telegraph = driver.marks()[0]
	var _b := t.check("%s: a ball that holds its line is told of the stone" % tag, not next.is_empty()
			and absf(next.get("share", -1.0) - 0.5) < 0.03 and told.distance_to(stone_mark.center) < 0.1, str(next))
	w.target.state.velocity = Vector3.RIGHT * (0.0 if blind else 30.0)
	if blind:
		w.target.state.velocity = Vector3.BACK * 16.0
	driver.ball_moves(w.target.at, w.target.state.velocity)
	var _c := t.eq("%s: a ball that rolls clear of the stone is told nothing" % tag, driver.coming_blow(), {})
	_fresh(w, driver, 16.0, dt)
	driver.drop(w)
	_run_for(w, driver, 1.6, dt)
	driver.throw_at(w, 0, w.target.state.velocity * (0.6 / 1.0))
	_run_for(w, driver, 0.1, dt)
	# Stand under both: the stone falls in 0.5 s, the rope in 0.9 s.
	var first: Telegraph = driver.marks()[0]
	w.target.at = first.center + Vector3.UP * 0.5
	var lane: Telegraph = driver.marks()[1]
	w.target.state.velocity = Vector3.ZERO
	if not lane.contains(w.target.at):
		w.target.at = lane.center + lane.dir * (w.target.at - lane.center).dot(lane.dir) + Vector3.UP * 0.5
		first.radius = 30.0
	driver.ball_moves(w.target.at, Vector3.ZERO)
	if blind:
		driver.muddle_blows()
	next = driver.coming_blow()
	var _d := t.check("%s: of two blows the sooner one is named" % tag, lane.contains(w.target.at) and driver.marks().size() == 2
			and absf(next.get("share", -1.0) - 1.7 / 2.2) < 0.03, "%s" % next)


# A ball that holds its line is met by both blows. One that turns is not met by the stone, one that jumps not by the rope.
func _who_is_hit(w: Warden, driver: Fight, dt: float, tag: String) -> void:
	for speed: float in [16.0, 28.0]:
		for dodge: bool in [false, true]:
			_fresh(w, driver, speed, dt)
			driver.drop(w)
			if T.plant_active("--plant-small"):
				var small: Telegraph = driver.marks()[0]
				small.radius = 0.1
			var before: int = driver.struck.ballast
			for k: int in ceili(2.3 / dt):
				if dodge and not T.plant_active("--plant-no-turn"):
					w.target.state.velocity = w.target.state.velocity.rotated(Vector3.UP, deg_to_rad(45.0) * dt)
				_tick(w, driver, dt)
			var _a := t.eq("%s: the stone %s a ball at %d m/s that %s" % [tag, "misses" if dodge else "hits", speed,
					"turns" if dodge else "holds its line"], driver.struck.ballast - before, 0 if dodge else 1)
			_fresh(w, driver, speed, dt)
			driver.throw_at(w, 0, w.target.state.velocity)
			if T.plant_active("--plant-small"):
				var thin: Telegraph = driver.marks()[0]
				thin.width = 0.1
				thin.length = 0.1
			before = driver.struck.pluck
			for k: int in ceili(1.1 / dt):
				var up := dodge and k * dt > 0.7 and not T.plant_active("--plant-no-turn")
				w.target.at.y = GROUND + (6.0 if up else 0.5)
				w.target.state.grounded = not up
				_tick(w, driver, dt)
			var _b := t.eq("%s: the rope %s a ball at %d m/s that %s" % [tag, "misses" if dodge else "hits", speed,
					"jumps" if dodge else "holds its line"], driver.struck.pluck - before, 0 if dodge else 1)
