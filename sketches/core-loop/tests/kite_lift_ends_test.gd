# smoke: fixed-fps=90 timeout=600s
# guards: src/combat/kite_drone.gd _move_body _ball_hangs
# slow: the same rides at 60, 90 and 120 steps a second
extends SceneTree

# The kite drone flies above the ball and the ball can hang from it. The first bite of the line lifts both
# once. No later bite lifts further until the ball has landed. Every other machine that flies is tried the same way.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const KiteDrone := preload("res://src/combat/kite_drone.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Combat := preload("res://src/combat/combat.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")

const HOLD_S := 4.0
const RATES := [60, 90, 120]
# Seconds on the line for each bite, and seconds of it in all.
const TAPPING := {1.0: 5.0, 0.3: 4.0}
const OTHERS_HOLD_S := 3.0
const MARGIN_M := 1.0
# The ball swings up past the machine that it hangs from.
const SWING_M := 8.0
const LIFTS_M := 4.0
const SINK_MARGIN := 0.2
const HIGH_M := 45.0
const CATCH_M := 15.0
const SLOPE_DEG := 30.0
const SLOPE_LENGTH_M := 120.0
const DOWNHILL_MPS := 20.0
const SIDE := Vector3(7.0, 0.0, 3.0)
const SPAWN_UP_M := 6.0


class Yard:
	extends Game

	func _chosen_table() -> Variant:
		return load("res://src/dev/yard_table.gd")


var _t := T.new("kite_lift_ends_test")
var _game: Yard
var _player: Player
var _combat: Combat
var _run_state: RunState
var _terrain: Terrain
var _source := Intent.Scripted.new()
var _rest := Vector3.ZERO


# One flight of a ball that does not land: it may hold more than one bite.
class Ride:
	var held_s := 0.0
	var bites := 0
	# The lowest the machine has been with the ball off the ground on its line.
	var lowest := INF
	var machine_over := 0.0
	var ball_over := -INF
	var fastest_fall := 0.0
	var slowest_late := INF


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Yard.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_terrain = _game.ctx.terrain
	_player.source = _source
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	_run_state = _game.run
	_run_state.set_max_hp(99999.0)
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_rest = _terrain.drop_point(-60.0, -40.0, 1.05)
	var rate_before := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await _the_kite_lifts_once_a_landing()
		for each_s: float in TAPPING:
			await _tapping_climbs_no_higher(each_s)
		await _a_far_fall_gives_no_far_lift()
		await _the_kite_comes_downhill()
	Engine.physics_ticks_per_second = rate_before
	await _the_kite_follows_a_free_ball()
	await _no_other_flyer_lifts_without_end()
	_game.free()
	quit(_t.verdict())


func _the_kite_lifts_once_a_landing() -> void:
	var kite := await _meet("kite_drone")
	var ride := Ride.new()
	await _hang(kite, HOLD_S, ride)
	var _1 := _t.check("the ball is on the line for %.1f s" % ride.held_s, ride.held_s > HOLD_S * 0.9)
	var _2 := _t.check("the ball still swings at the end (slowest %.1f m/s)" % ride.slowest_late, ride.slowest_late > 2.0)
	_judge(ride, "the first bite")
	_judge_lift(ride, "the first bite")
	await _let_go()
	var _3 := _t.check("the second bite is in the air, up where the first one ended", kite.global_position.y > ride.lowest + LIFTS_M)
	await _hang(kite, 2.0, ride)
	_judge(ride, "a second bite without a landing")
	await _let_go()
	var landed := await _lands_under(kite)
	var _4 := _t.check("the ball lands and the kite comes down to it", landed)
	var under := kite.global_position - SIDE
	_player.reset_to(_terrain.drop_point(under.x, under.z, 1.05), Vector3.FORWARD * 13.0)
	await _frames(1)
	var fresh := Ride.new()
	await _hang(kite, HOLD_S, fresh)
	_judge(fresh, "a bite after the landing")
	_judge_lift(fresh, "a bite after the landing")
	await _let_go()
	kite.free()


# Let go and bite again at once: the fastest way up when every bite gave a lift of its own.
func _tapping_climbs_no_higher(each_s: float) -> void:
	var kite := await _meet("kite_drone")
	var ride := Ride.new()
	var seconds: float = TAPPING[each_s]
	var which := "taps of %.1f s" % each_s
	# The first one brings the ball off the ground.
	await _hang(kite, 1.5, ride)
	await _let_go()
	for tap in roundi(seconds / each_s):
		await _hang(kite, each_s, ride)
		await _let_go()
	var _5 := _t.check("%s bite again and again (%d bites)" % [which, ride.bites], ride.bites >= roundi(seconds / each_s * 0.8))
	_judge(ride, which)
	kite.free()


# A bite high up, a long way down with the line off, and a bite before the ball has landed.
func _a_far_fall_gives_no_far_lift() -> void:
	var kite := await _meet("kite_drone")
	var high := _rest + Vector3.UP * HIGH_M
	var _6 := _t.check("the kite comes up to a high ball", await _comes_to(kite, high))
	_player.reset_to(high, Vector3.FORWARD * 13.0)
	var ride := Ride.new()
	await _hang(kite, 1.0, ride)
	var first_low := ride.lowest
	await _let_go()
	# The ball is held at the end of its fall until the kite is there too, or the line would be too long to lift soon.
	var low := _rest + Vector3.UP * CATCH_M
	var _7 := _t.check("the kite comes down with a ball that has not landed", await _comes_to(kite, low) and not _player.state.grounded)
	_player.reset_to(low, Vector3.FORWARD * 13.0)
	var after := Ride.new()
	await _hang(kite, HOLD_S, after)
	var _8 := _t.check("the second bite is far below the first (%.1f m)" % (first_low - after.lowest), first_low - after.lowest > KiteDrone.CARRY_UP * 2.0)
	_judge(after, "a bite after a far fall")
	_judge_lift(after, "a bite after a far fall")
	await _let_go()
	kite.free()


# A ball on the ground does not hang. The kite comes down the slope with it, as fast as it rolls.
func _the_kite_comes_downhill() -> void:
	var kite := await _meet("kite_drone")
	var slope := _slope()
	var down := -slope.basis.z
	var top := slope.position - down * (SLOPE_LENGTH_M * 0.5 - 8.0) + slope.basis.y * 1.05
	var _9 := _t.check("the kite comes to the top of the slope", await _comes_to(kite, top))
	# The kite starts below the slope, so the slope is laid only now.
	_game.add_child(slope)
	_player.reset_to(top, down * DOWNHILL_MPS)
	await _frames(2)
	_player.grapple_to(kite.global_position, Vector3.UP, kite)
	var from_y := _player.ball_position().y
	var total := 2 * Engine.physics_ticks_per_second
	var on_ground := 0
	var hooked := 0
	var highest := -INF
	for i in total:
		await physics_frame
		_keep_alive(kite)
		on_ground += int(_player.state.grounded)
		hooked += int(_hooked())
		highest = maxf(highest, kite.global_position.y - _player.ball_position().y)
	var _10 := _t.check("downhill: the ball rolls on the ground with the line on the kite", mini(on_ground, hooked) > total * 0.8)
	var _11 := _t.check("downhill: the ball comes down far (%.1f m)" % (from_y - _player.ball_position().y), from_y - _player.ball_position().y > 15.0)
	var _12 := _t.check("%s: the kite stays %.1f m above the ball at most" % [_at_rate("downhill"), highest], highest < KiteDrone.HOVER + 6.0)
	await _let_go()
	kite.free()
	slope.free()


func _slope() -> StaticBody3D:
	var slope := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 2.0, SLOPE_LENGTH_M)
	shape.shape = box
	shape.position.y = -1.0
	slope.add_child(shape)
	slope.rotation.x = -deg_to_rad(SLOPE_DEG)
	slope.position = _rest + Vector3.UP * (SLOPE_LENGTH_M * 0.5 * sin(deg_to_rad(SLOPE_DEG)) + 2.0)
	return slope


func _comes_to(kite: Enemy, at: Vector3) -> bool:
	for i in 6 * Engine.physics_ticks_per_second:
		_player.reset_to(at)
		await physics_frame
		_keep_alive(kite)
		if absf(kite.global_position.y - at.y - KiteDrone.HOVER) < 0.3:
			return true
	return false


func _judge(ride: Ride, bite: String) -> void:
	var which := _at_rate(bite)
	var _13 := _t.check("%s: the kite gets %.1f m up, at most %.1f" % [which, ride.machine_over, KiteDrone.CARRY_UP + MARGIN_M], ride.machine_over <= KiteDrone.CARRY_UP + MARGIN_M)
	var _14 := _t.check("%s: the ball gets %.1f m up, at most %.1f" % [which, ride.ball_over, KiteDrone.CARRY_UP + SWING_M], ride.ball_over <= KiteDrone.CARRY_UP + SWING_M)
	var _15 := _t.check("%s: no jerk, the kite falls at %.1f m/s at most" % [which, ride.fastest_fall], ride.fastest_fall <= KiteDrone.CARRY_SINK + SINK_MARGIN)


func _judge_lift(ride: Ride, which: String) -> void:
	var _16 := _t.check("%s lifts (kite up %.1f m)" % [_at_rate(which), ride.machine_over], ride.machine_over > LIFTS_M)


func _at_rate(what: String) -> String:
	return "%s at %d Hz" % [what, Engine.physics_ticks_per_second]


func _lands_under(kite: Enemy) -> bool:
	for i in roundi(6.0 * Engine.physics_ticks_per_second):
		await physics_frame
		_keep_alive(kite)
		if _player.state.grounded and absf(kite.global_position.y - _player.ball_position().y - KiteDrone.HOVER) < 1.0:
			return true
	return false


# The ball is held still at a height, with no line on the kite. The kite dives at the ball now and then, so the
# wait ends as soon as it has come to its place.
func _the_kite_follows_a_free_ball() -> void:
	var kite := await _meet("kite_drone")
	for up: float in [0.0, 25.0, 10.0]:
		var came := await _comes_to(kite, _rest + Vector3.UP * up)
		var _17 := _t.check("no line: the kite flies above a ball %d m up" % int(up), came)
	kite.free()


func _no_other_flyer_lifts_without_end() -> void:
	var tried := 0
	for kind: String in Roster.ROWS:
		if kind == "kite_drone" or not Roster.built(kind) or Roster.row(kind).get("move_class", "") != "airborne":
			continue
		var machine := await _meet(kind)
		var ride := Ride.new()
		await _hang(machine, OTHERS_HOLD_S, ride)
		tried += 1
		var _18 := _t.check("%s: the line bites (%.1f s)" % [kind, ride.held_s], ride.held_s > 1.0)
		var _19 := _t.check("%s rises %.1f m with the ball on the line" % [kind, ride.machine_over], ride.machine_over <= KiteDrone.CARRY_UP + MARGIN_M)
		await _let_go()
		machine.free()
	var _20 := _t.check("the other flyers are tried (%d)" % tried, tried >= 3)


func _meet(kind: String) -> Enemy:
	_source.hold = {}
	_player.reset_to(_rest)
	await _frames(20)
	var at := _rest + SIDE
	at.y = _terrain.height(at.x, at.z) + SPAWN_UP_M
	var machine: Enemy = _combat.spawn_enemy(kind, at)
	_keep_alive(machine)
	await _frames(60)
	_player.reset_to(_rest, Vector3.FORWARD * 13.0)
	await _frames(1)
	return machine


func _hang(machine: Enemy, seconds: float, ride: Ride) -> void:
	_source.hold = {"harpoon_held": true}
	_player.grapple_to(machine.global_position, Vector3.UP, machine)
	var last_y := machine.global_position.y
	var since := 0
	var total := roundi(seconds * Engine.physics_ticks_per_second)
	for i in total:
		await physics_frame
		_keep_alive(machine)
		if not _hooked():
			# It also ends by itself, when the ball swings past the machine. Then it bites again.
			since = 0
			_player.grapple_to(machine.global_position, Vector3.UP, machine)
			continue
		ride.bites += int(since == 0 and not _player.state.grounded)
		since += 1
		ride.held_s += 1.0 / Engine.physics_ticks_per_second
		var y := machine.global_position.y
		if _player.state.grounded:
			ride.lowest = INF
			since = 0
		else:
			ride.lowest = minf(ride.lowest, y)
			ride.machine_over = maxf(ride.machine_over, y - ride.lowest)
			ride.ball_over = maxf(ride.ball_over, _player.ball_position().y - ride.lowest)
			# A fall from before ends with the first step of the ball on the line.
			if since > 2:
				ride.fastest_fall = maxf(ride.fastest_fall, (last_y - y) * Engine.physics_ticks_per_second)
		last_y = y
		if i > total - Engine.physics_ticks_per_second:
			ride.slowest_late = minf(ride.slowest_late, _player.state.velocity.length())


func _let_go() -> void:
	_source.hold = {}
	_source.press = {"harpoon_released": true}
	await _frames(3)


func _hooked() -> bool:
	return _player.kit.hooked


func _keep_alive(machine: Enemy) -> void:
	machine.hp = 1e9
	_run_state.hp = _run_state.max_hp


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
