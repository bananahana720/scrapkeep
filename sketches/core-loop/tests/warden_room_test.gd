# smoke: solo timeout=600s fixed-fps=360
extends SceneTree

# A Warden's fight with room for one attacker ("crowd": {"attackers": 1}, combat/fight_room.gd), in the real game
# beside the awake Warden of the Dam. Round a rolling ball one machine strikes at a time, round one that has stood
# still for two seconds two do, and within half a minute each of six has had its turn. While the Warden shows its
# opening a standing ball faces one. A row that says "still_extra": 0 lets only one strike there at any time. A machine that is refused stays in the fight.
# --hz=60, 90 or 120 runs one rate alone, --only=rolling, standing, alone or shows one part of it.
# PLANT --plant-no-room -> [round a rolling ball never more than one strikes]
# PLANT --plant-still-extra -> [where no one more may come, a standing ball faces one]
# PLANT --plant-forgotten -> [each of six has had its turn]

const HandsOff := preload("res://tests/support/hands_off.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const FightRoom := preload("res://src/combat/fight_room.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const SIX := ["chaser", "chaser", "chaser", "boom_tender", "plated_brute", "lobber"]
const TURNS_S := 30.0
const ROLL_S := 20.0
const SHOWN_S := 6.0
# Faster than a slow ball, slower than one that strikes glance off.
const ROLL_MPS := 9.0
const ROLL_M := 8.0

var _t := T.new("warden_room_test")
var _yard := HandsOff.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _yard.boot(self)
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		if not Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg.begins_with("--hz=")) \
				or T.plant_active("--hz=%d" % hz):
			if _wanted("rolling"):
				await _rolling(hz)
			if _wanted("standing"):
				await _standing(hz)
			if _wanted("alone"):
				await _alone(hz)
			if _wanted("shows"):
				await _while_it_shows(hz)
	Engine.physics_ticks_per_second = hz_before
	_yard.game.free()
	quit(_t.verdict())


func _wanted(part: String) -> bool:
	return not Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg.begins_with("--only=")) \
			or T.plant_active("--only=" + part)


func _begin(hz: int, more := {}) -> void:
	_yard.held = false
	await _yard.begin(hz, true, SIX)
	var rule := {} if T.plant_active("--plant-no-room") else {"attackers": 1}.merged(more)
	_yard.game.world.director.near_warden({"crowd": rule}, 0.0)
	_quiet_water()
	_yard.move_to(_yard.game.flow.warden.home + Vector3(0.0, 0.0, -85.0))


# The Warden's own clock stands before its first lamp.
func _quiet_water() -> void:
	_yard.game.flow.warden.mount_driver.count.time = -2.0


# Runs the fight and gives back the most that struck at once and how often each began.
func _watch(hz: int, seconds: float, each_tick: Callable, settle := 0.0) -> Dictionary:
	var most := 0
	var who := []
	var turns := {}
	for enemy in _yard.pack:
		turns[enemy.get_instance_id()] = 0
	var before := {}
	for i in roundi(seconds * hz):
		each_tick.call(float(i) / hz)
		if T.plant_active("--plant-forgotten"):
			AttackBudget.clock_out(_yard.pack[4], 1.0)
		await _yard.tick()
		var now := _yard.attackers()
		for id in now:
			turns[id] += int(not before.has(id))
		before = now
		if now.size() > most and i >= settle * hz:
			most = now.size()
			who = now.keys().map(_yard.why)
	return {"most": most, "who": who, "turns": turns.values(), "all": turns.values().reduce(func(a: int, b: int) -> int: return a + b)}


func _rolling(hz: int) -> void:
	await _begin(hz)
	var middle: Vector3 = _yard.game.player.shown_position()
	var seen := await _watch(hz, ROLL_S, func(at_s: float) -> void:
		_quiet_water()
		var turn := at_s * ROLL_MPS / ROLL_M
		var at := middle + Vector3(cos(turn), 0.0, sin(turn)) * ROLL_M
		at.y = _yard.game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS
		_yard.game.player.reset_to(at, Vector3(-sin(turn), 0.0, cos(turn)) * ROLL_MPS))
	_t.check("%d Hz: round a rolling ball never more than one strikes" % hz, seen.most <= 1, "%d: %s" % [seen.most, seen.who])
	_t.check("%d Hz: and the strikes keep coming" % hz, seen.all >= 6, "%s in %.0f s" % [seen.turns, ROLL_S])


func _standing(hz: int) -> void:
	await _begin(hz)
	_yard.held = true
	var seen := await _watch(hz, TURNS_S, func(_at_s: float) -> void: _quiet_water())
	_t.check("%d Hz: round a standing ball two strike at once, never three" % hz, seen.most == 2, "%d: %s" % [seen.most, seen.who])
	_t.check("%d Hz: each of six has had its turn" % hz, seen.turns.min() >= 1, "%s in %.0f s" % [seen.turns, TURNS_S])
	_t.check("%d Hz: nobody was taken out of the fight" % hz, _yard.pack.all(func(e) -> bool: return is_instance_valid(e) and not e.is_dead()))


func _alone(hz: int) -> void:
	await _begin(hz, {} if T.plant_active("--plant-still-extra") else {"still_extra": 0})
	_yard.held = true
	var seen := await _watch(hz, ROLL_S, func(_at_s: float) -> void: _quiet_water())
	_t.check("%d Hz: where no one more may come, a standing ball faces one" % hz, LandingBook.slow_for() > 2.0 and seen.most == 1, "%d: %s" % [seen.most, seen.who])
	_t.check("%d Hz: and there too the strikes keep coming" % hz, seen.all >= 6, "%s in %.0f s" % [seen.turns, ROLL_S])


func _while_it_shows(hz: int) -> void:
	await _begin(hz)
	_yard.held = true
	var count = _yard.game.flow.warden.mount_driver.count
	var seen := await _watch(hz, SHOWN_S, func(_at_s: float) -> void:
		count.time = count.COUNT + 0.5
		count.duration = 5.0, 2.5)
	_t.check("%d Hz: while the opening shows a standing ball faces one" % hz, FightRoom.opening() and LandingBook.slow_for() > 2.0 and seen.most <= 1,
		"%d: %s" % [seen.most, seen.who])
