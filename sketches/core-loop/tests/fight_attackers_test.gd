# smoke: solo timeout=600s fixed-fps=360
extends SceneTree
# guards: src/combat/attack_budget.gd at_the_ball

# Hands off the keys for half a minute beside an awake Warden, nine small machines
# round the ball: never more than the fight's row lets in attack at once, and it
# stays a fight. In the open park the row does not count.
# PLANT --plant-forgetful -> [60 Hz: never more than three at once beside the Warden]

const HandsOff := preload("res://tests/support/hands_off.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const WATCH_S := 30.0
const PARK_S := 5.0

var _t := T.new("fight_attackers_test")
var _yard := HandsOff.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _yard.boot(self)
	for row in LandingBook.STAGES:
		_t.eq("every fight's row says three", row.in_fight, 3)
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		await _beside_the_warden(hz)
	await _yard.begin(hz_before, false)
	for i in roundi(PARK_S * hz_before):
		await _yard.tick()
	_t.eq("no such limit in the open park", LandingBook.fight_cap(), 0)
	Engine.physics_ticks_per_second = hz_before
	_yard.game.free()
	quit(_t.verdict())


func _beside_the_warden(hz: int) -> void:
	await _yard.begin(hz, true)
	var most := 0
	var who := []
	var attacks := 0
	var before := {}
	var awake := 0
	var ticks := roundi(WATCH_S * hz)
	for i in ticks:
		if T.plant_active("--plant-forgetful"):
			AttackBudget.reset_tree(self)
		await _yard.tick()
		awake += int(_yard.game.flow.big_fight_on())
		var now := _yard.attackers()
		for id in now:
			attacks += int(not before.has(id))
		before = now
		if now.size() > most:
			most = now.size()
			who = now.keys().map(_yard.why)
	_t.eq("%d Hz: the Warden is awake all along" % hz, awake, ticks)
	_t.check("%d Hz: never more than three at once beside the Warden" % hz, most <= 3, "%d: %s" % [most, who])
	_t.check("%d Hz: but one after another they keep coming" % hz, attacks >= 6, "%d attacks in %.0f s" % [attacks, WATCH_S])
