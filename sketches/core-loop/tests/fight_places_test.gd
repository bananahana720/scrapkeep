# smoke: solo timeout=600s fixed-fps=15
extends SceneTree
# guards: src/combat/horde_soa.gd _rerank_roster

# In the real game: eight chasers, run by their own code, round a ball beside an awake Warden, with
# the ball held still, rolling and fast, and once in a flooded yard. A few seconds on, no more of them
# are at the ball than the stage allows, and the ones waiting for a turn keep apart instead of running
# in one bunch.

const HandsOff := preload("res://tests/support/hands_off.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const SETTLE_S := 3
const WATCH_S := 9
const CIRCLE_M := 14.0
# By the ball's speed: two waiting chasers are this far apart at all but the worst tick in twenty.
# Their places are 5 m apart. While the ball rolls they are all on the way there, and what holds them
# apart is that they lean off each other.
const APART_M := {0.0: 3.0, 6.0: 2.0, 12.0: 2.0}
# Clock, ball speed, flooded.
const RUNS := [[60, 0.0, false], [60, 6.0, false], [60, 12.0, false], [90, 6.0, false], [120, 0.0, true]]

var _t := T.new("fight_places_test")
var _yard := HandsOff.new()


# Shallow water over all the ground, as after the Dam's gate breaks.
class Flood:
	var terrain

	func water_surface(point: Vector3) -> float:
		return terrain.height(point.x, point.z) + 0.3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _yard.boot(self)
	var hz_before := Engine.physics_ticks_per_second
	for run: Array in RUNS:
		await _round_the_ball(run[0], run[1], run[2])
	Engine.physics_ticks_per_second = hz_before
	_yard.game.free()
	quit(_t.verdict())


func _round_the_ball(hz: int, speed: float, flooded: bool) -> void:
	var kinds := []
	kinds.resize(8)
	kinds.fill("chaser")
	await _yard.begin(hz, true, kinds)
	var game = _yard.game
	var flood := Flood.new()
	flood.terrain = game.ctx.terrain
	if flooded:
		game.ctx.terrain.add_water(flood)
	var start: Vector3 = game.player.ball_position()
	var angle := 0.0
	var least: Array = []
	var most := 0
	var cap := 0
	var lunged := 0
	for tick in (SETTLE_S + WATCH_S) * hz:
		if speed > 0.0:
			angle += speed / CIRCLE_M / hz
			var at := start + Vector3(cos(angle) - 1.0, 0.0, sin(angle)) * CIRCLE_M
			at.y = game.ctx.terrain.height(at.x, at.z) + 1.1
			game.player.reset_to(at, Vector3(-sin(angle), 0.0, cos(angle)) * speed)
		else:
			game.player.reset_to(start)
		await _yard.tick()
		if tick < SETTLE_S * hz:
			continue
		var busy := AttackBudget.at_the_ball(self)
		cap = LandingBook.fight_cap()
		most = maxi(most, busy.size())
		var waiting := _yard.pack.filter(func(e) -> bool:
			return is_instance_valid(e) and not e.is_dead() and e.state_name() == "chase" and not busy.has(e.get_instance_id()))
		var nearest := INF
		for a in waiting.size():
			for b in range(a + 1, waiting.size()):
				var gap: Vector3 = waiting[a].global_position - waiting[b].global_position
				nearest = minf(nearest, Vector2(gap.x, gap.z).length())
		if nearest < INF:
			least.append(nearest)
	for e in _yard.pack:
		if is_instance_valid(e):
			lunged += e.lunges + e.vaults
	game.ctx.terrain.remove_water(flood)
	least.sort()
	var where := "%d Hz, %d m/s%s" % [hz, int(speed), ", flooded" if flooded else ""]
	var all_but_the_worst: float = least[least.size() / 20] if not least.is_empty() else 0.0
	var smallest: float = least[0] if not least.is_empty() else 0.0
	var middle: float = least[least.size() / 2] if not least.is_empty() else 0.0
	_t.check("%s: no more at the ball than the stage allows" % where, cap > 0 and most <= cap, "%d, allowed %d" % [most, cap])
	_t.check("%s: waiting chasers keep apart" % where, all_but_the_worst >= APART_M[speed],
		"%.1f m at all but the worst tick in twenty (least %.1f, middle %.1f)" % [all_but_the_worst, smallest, middle])
	_t.check("%s: and they still attack" % where, lunged >= 3, "%d attacks" % lunged)
