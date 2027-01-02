extends "res://tests/support/safe_return_case.gd"
# smoke: fixed-fps=15
# slow: every attack of five phases is waited out in game time
# guards: src/boss/safe_return.gd place clear_of
# guards: src/boss/boss.gd may_set_down
# guards: src/boss/mind.gd may_set_down
# guards: src/boss/bank_flood.gd will_burn
# guards: src/boss/hazard.gd will_burn

# PLANT --plant-old-place -> [the first boss: never in a pour that burns or will]
# PLANT --plant-old-place -> [the first boss: never beside him or in his lane]
# PLANT --plant-old-place -> [the first boss: never under a load]
# PLANT --plant-old-place -> [the first boss: never in any other lit mark]
# PLANT --plant-old-place -> [the third boss: never in a lit mark]

# PLANT --plant-old-way -> [the first boss: never sent into a mark]
# PLANT --plant-old-way -> [the third boss: never sent into a mark]

# While the first and the third boss attack, the place for a ball that comes back is asked for a few times a second, all the
# way round, and so is the way it is sent on. It is never in a mark, near the first boss, in the lane of his run or under what his crane has lifted.

const Boss := preload("res://src/boss/boss.gd")
const Mind := preload("res://src/boss/mind.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Arena := preload("res://src/boss/arena.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")

const WAYS := 12
const ASKED_EACH_S := 0.2
const SECONDS := 22.0
const BESIDE_HIM := 13.0
const UNDER_LOAD := 4.0
const SENT_M := 10.0
const SENT_EACH := 3

var _met := {}
var _bad := {}


func _suite() -> String:
	return "safe_return_marks_test"


func _cases() -> void:
	_game.ctx.calm = false
	Harness.enter_world(_game, 1)
	await physics_frame
	var boss: Boss = _game.ctx.boss
	var arena: Arena = boss.arena
	for phase: int in [1, 2, 3]:
		boss.jump_to_phase(phase)
		await _watch(boss, boss.ground_height_at, arena.global_position, 50.0, _brindle_blocked.bind(boss), boss if phase == 1 else null)
	_say("the first boss: never in a pour that burns or will", "pour")
	_say("the first boss: never beside him or in his lane", "him")
	_say("the first boss: never under a load", "load")
	_say("the first boss: never in any other lit mark", "mark")
	_say("the first boss: never sent into a mark", "sent")
	_bad.clear()
	_met.clear()
	boss.exit_arena()
	Harness.enter_world(_game, 3)
	await physics_frame
	var mind: Mind = Harness.module(_game, 3)
	for phase: int in [2, 4]:
		mind.jump_to_phase(phase)
		await _watch(mind, mind.ground_height_at, mind.pad.global_position, 26.0, _mind_blocked.bind(mind), null)
	_say("the third boss: never in a lit mark", "mark")
	_say("the third boss: never sent into a mark", "sent")


func _say(label: String, what: String) -> void:
	var _ok := _t.check(label, _bad.get(what, 0) == 0 and _met.get(what, 0) > 0, "%d times, the old place %d times" % [_bad.get(what, 0), _met.get(what, 0)])


# The ball is carried round on the ring, so that every attack has something to aim at.
func _watch(boss: Node, ground: Callable, mid: Vector3, ring: float, blocked: Callable, lifts: Boss) -> void:
	var run: RunState = _game.run
	var comes_back := Callable(boss, "rescue_point")
	var hz := Engine.physics_ticks_per_second
	var every := roundi(ASKED_EACH_S * hz)
	for i in roundi(SECONDS * hz):
		var turn := 0.3 * i / hz
		var here: Vector3 = mid + Arena.dir(turn) * ring
		here.y = _high(ground, here) + 1.1
		_ball.reset_to(here, Arena.tangent(turn) * SPEED)
		run.heal(100000.0)
		await physics_frame
		if lifts != null and i == hz:
			lifts.works.lift(0, here, run)
		if i % every != 0:
			continue
		for k in WAYS:
			var out := Arena.dir(TAU * k / WAYS)
			var old := mid + out * ring
			old.y = _high(ground, old)
			var found: Vector3 = old if T.plant_active("--plant-old-place") else comes_back.call(mid + out * 70.0)
			found.y = _high(ground, found)
			for what: String in blocked.call(old):
				_met[what] = _met.get(what, 0) + 1
			for what: String in blocked.call(found):
				_bad[what] = _bad.get(what, 0) + 1
			if i % (every * SENT_EACH) == 0:
				_send(boss, found, mid)
		if lifts != null:
			_under_loads(lifts, ground, mid + Arena.dir(turn) * ring, mid + Arena.dir(turn) * 70.0, blocked)


# Where his crane carries a load is up to the fight, and mostly it is nearer to the middle than a ball comes back. So each
# load that hangs is held over the wanted place for as long as one question takes.
func _under_loads(boss: Boss, ground: Callable, wanted: Vector3, fell: Vector3, blocked: Callable) -> void:
	for hung: Boss.Works.Load in boss.works.loads:
		if not hung.visible:
			continue
		var was := hung.global_position
		hung.global_position = Vector3(wanted.x, was.y, wanted.z)
		var found: Vector3 = wanted if T.plant_active("--plant-old-place") else boss.rescue_point(fell)
		_met["load"] = _met.get("load", 0) + int("load" in blocked.call(_on(ground, wanted)))
		_bad["load"] = _bad.get("load", 0) + int("load" in blocked.call(_on(ground, found)))
		hung.global_position = was


# Both ways round from the place it comes back to. The old way is straight along the ring.
func _send(boss: Node, from: Vector3, mid: Vector3) -> void:
	var out := (from - mid).slide(Vector3.UP).normalized()
	var marks: Array = Callable(boss, "active_hazards").call()
	for side: float in [1.0, -1.0]:
		var old := out.cross(Vector3.UP) * side * SPEED
		var now: Vector3 = old if T.plant_active("--plant-old-way") else Callable(boss, "rescue_velocity").call(from + Vector3.UP * 2.0, old)
		_met["sent"] = _met.get("sent", 0) + int(_burns_on(marks, from, old))
		_bad["sent"] = _bad.get("sent", 0) + int(_burns_on(marks, from, now))


static func _burns_on(marks: Array, from: Vector3, way: Vector3) -> bool:
	for mark: Hazard in marks:
		for i in roundi(SENT_M * 2.0):
			var at := from + way.normalized() * 0.5 * (i + 1)
			at.y = mark.ground_at(at) + 1.0
			if mark.will_burn(at):
				return true
	return false


func _brindle_blocked(at: Vector3, boss: Boss) -> Array[String]:
	var ship: Node3D = boss.ship
	var why: Array[String] = []
	if _flat(at - ship.global_position) < BESIDE_HIM:
		why.append("him")
	for hung: Boss.Works.Load in boss.works.loads:
		if hung.visible and _flat(at - hung.global_position) < UNDER_LOAD and not why.has("load"):
			why.append("load")
	for mark: Hazard in boss.active_hazards():
		if mark is BankFlood:
			var turn := mark.sweep_offset(at)
			var out := _flat(at - mark.centre)
			if mark.age < mark.warn_seconds + mark.live_seconds - BankFlood.CRUST_S and turn >= 0.0 and turn <= absf(mark.a_to - mark.a_from) \
					and out >= mark.r_in and out <= mark.r_out - BankFlood.JAG_TOP.y and not why.has("pour"):
				why.append("pour")
		elif mark.contains(at):
			var what := "him" if mark.attack_id == "charge" else "mark"
			if not why.has(what):
				why.append(what)
	return why


func _mind_blocked(at: Vector3, mind: Mind) -> Array[String]:
	var why: Array[String] = []
	if mind.active_hazards().any(func(mark: Hazard) -> bool: return mark.contains(at)):
		why.append("mark")
	return why


static func _on(ground: Callable, at: Vector3) -> Vector3:
	return Vector3(at.x, _high(ground, at), at.z)


static func _high(ground: Callable, at: Vector3) -> float:
	return ground.call(at)


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()
