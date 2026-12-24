extends "res://tests/support/safe_return_case.gd"

# smoke: fixed-fps=90

# PLANT --plant-old-place -> [the first boss: never in a pour that burns or will]
# PLANT --plant-old-place -> [the first boss: never beside him or in his lane]
# PLANT --plant-old-place -> [the first boss: never under a load]
# PLANT --plant-old-place -> [the third boss: never in a lit mark]

# While the first and the third boss attack, the place for a ball that comes back is asked for a few times a second, all the
# way round. It is never in a mark, near the first boss, in the lane of his run or under what his crane has lifted.

const Arena := preload("res://src/boss/arena.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")

const WAYS := 12
const ASKED_EACH_S := 0.2
const SECONDS := 22.0
const BESIDE_HIM := 13.0
const UNDER_LOAD := 4.0

var _met := {}
var _bad := {}


func _suite() -> String:
	return "safe_return_marks_test"


func _cases() -> void:
	_game.ctx.calm = false
	Harness.enter_world(_game, 1)
	await physics_frame
	var boss = _game.ctx.boss
	for phase: int in [1, 2, 3]:
		boss.jump_to_phase(phase)
		await _watch(boss, boss.arena.global_position, 50.0, _brindle_blocked, phase == 1)
	_say("the first boss: never in a pour that burns or will", "pour")
	_say("the first boss: never beside him or in his lane", "him")
	_say("the first boss: never under a load", "load")
	boss.exit_arena()
	Harness.enter_world(_game, 3)
	await physics_frame
	boss = Harness.module(_game, 3)
	for phase: int in [2, 4]:
		boss.jump_to_phase(phase)
		await _watch(boss, boss.pad.global_position, 26.0, _mind_blocked, false)
	_say("the third boss: never in a lit mark", "mark")


func _say(label: String, what: String) -> void:
	_t.check(label, _bad.get(what, 0) == 0 and _met.get(what, 0) > 0, "%d times, the old place %d times" % [_bad.get(what, 0), _met.get(what, 0)])


# The ball is carried round on the ring, so that every attack has something to aim at.
func _watch(boss, mid: Vector3, ring: float, blocked: Callable, lifts: bool) -> void:
	var hz := Engine.physics_ticks_per_second
	var every := roundi(ASKED_EACH_S * hz)
	for i in roundi(SECONDS * hz):
		var turn := 0.3 * i / hz
		var here: Vector3 = mid + Arena.dir(turn) * ring
		here.y = boss.ground_height_at(here) + 1.1
		_game.player.reset_to(here, Arena.tangent(turn) * SPEED)
		_game.run.heal(100000.0)
		await physics_frame
		if lifts and i == hz:
			boss.works.lift(0, here, _game.run)
		if i % every != 0:
			continue
		for k in WAYS:
			var out := Arena.dir(TAU * k / WAYS)
			var old := mid + out * ring
			old.y = boss.ground_height_at(old)
			var found: Vector3 = old if T.plant_active("--plant-old-place") else boss.rescue_point(mid + out * 70.0)
			found.y = boss.ground_height_at(found)
			for what: String in blocked.call(boss, old):
				_met[what] = _met.get(what, 0) + 1
			for what: String in blocked.call(boss, found):
				_bad[what] = _bad.get(what, 0) + 1


func _brindle_blocked(boss, at: Vector3) -> Array[String]:
	var why: Array[String] = []
	if _flat(at - boss.ship.global_position) < BESIDE_HIM:
		why.append("him")
	for load in boss.works.loads:
		if load.visible and _flat(at - load.global_position) < UNDER_LOAD and not why.has("load"):
			why.append("load")
	for mark in boss.active_hazards():
		if mark is BankFlood:
			var turn: float = mark.sweep_offset(at)
			var out := _flat(at - mark.centre)
			if mark.age < mark.warn_seconds + mark.live_seconds - BankFlood.CRUST_S and turn >= 0.0 and turn <= absf(mark.a_to - mark.a_from) \
					and out >= mark.r_in and out <= mark.r_out - BankFlood.JAG_TOP.y and not why.has("pour"):
				why.append("pour")
		elif mark.attack_id == "charge" and mark.contains(at) and not why.has("him"):
			why.append("him")
	return why


func _mind_blocked(boss, at: Vector3) -> Array[String]:
	var why: Array[String] = []
	if boss.active_hazards().any(func(mark) -> bool: return mark.contains(at)):
		why.append("mark")
	return why


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()
