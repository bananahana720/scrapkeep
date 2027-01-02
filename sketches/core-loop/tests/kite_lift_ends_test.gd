# smoke: fixed-fps=90 timeout=300s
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

const HOLD_S := 8.0
const TAPPING_S := 20.0
const TAP_HOLD_S := 1.0
const OTHERS_HOLD_S := 3.0
const MARGIN_M := 1.0
# The ball swings up past the machine that it hangs from.
const SWING_M := 8.0
const LIFTS_M := 4.0
const SINK_MARGIN := 0.2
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


class Ride:
	var held_s := 0.0
	var hooked_y := 0.0
	# The machine's height when the line bit, or when the ball last touched the ground on the line.
	var bite_y := 0.0
	var touched := false
	var machine_over := -INF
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
	await _the_kite_lifts_once_a_landing()
	await _tapping_climbs_no_higher()
	await _the_kite_follows_a_free_ball()
	await _no_other_flyer_lifts_without_end()
	_game.free()
	quit(_t.verdict())


func _the_kite_lifts_once_a_landing() -> void:
	var kite := await _meet("kite_drone")
	var first := await _hang(kite, HOLD_S)
	var _1 := _t.check("the line holds for %d s (held %.1f s)" % [int(HOLD_S), first.held_s], first.held_s > HOLD_S - 0.1)
	_judge(first, first.bite_y, "the first bite")
	_judge_lift(first, "the first bite")
	var _2 := _t.check("the ball still swings at the end (slowest %.1f m/s)" % first.slowest_late, first.slowest_late > 2.0)
	await _let_go()
	var second := await _hang(kite, 3.0)
	var _3 := _t.check("the second bite is in the air, up where the first one ended (%.1f m above it)" % (second.hooked_y - first.bite_y), second.hooked_y > first.bite_y + LIFTS_M and not second.touched)
	_judge(second, first.bite_y, "a second bite without a landing")
	await _let_go()
	var landed := await _lands_under(kite)
	var _4 := _t.check("the ball lands and the kite comes down to it", landed)
	_player.reset_to(_player.ball_position(), Vector3.FORWARD * 13.0)
	await _frames(1)
	var third := await _hang(kite, 3.0)
	_judge(third, third.bite_y, "a bite after the landing")
	_judge_lift(third, "a bite after the landing")
	await _let_go()
	kite.free()


# Let go and bite again at once, each second: the fastest way up when every bite gave a lift of its own.
func _tapping_climbs_no_higher() -> void:
	var kite := await _meet("kite_drone")
	var all := Ride.new()
	var bites := 0
	for tap in roundi(TAPPING_S / TAP_HOLD_S):
		var ride := await _hang(kite, TAP_HOLD_S)
		bites += int(ride.held_s > TAP_HOLD_S * 0.5)
		if tap == 0 or ride.touched:
			all.bite_y = ride.bite_y
			all.machine_over = maxf(all.machine_over, ride.machine_over)
			all.ball_over = maxf(all.ball_over, ride.ball_over)
		else:
			all.machine_over = maxf(all.machine_over, ride.machine_over + ride.bite_y - all.bite_y)
			all.ball_over = maxf(all.ball_over, ride.ball_over + ride.bite_y - all.bite_y)
		all.fastest_fall = maxf(all.fastest_fall, ride.fastest_fall)
		await _let_go()
	var _5 := _t.check("tapping bites again and again (%d bites)" % bites, bites >= 15)
	all.held_s = TAPPING_S
	_judge(all, all.bite_y, "tapping")
	_judge_lift(all, "tapping")
	kite.free()


func _judge(ride: Ride, from_y: float, which: String) -> void:
	var kite_up := ride.machine_over + ride.bite_y - from_y
	var ball_up := ride.ball_over + ride.bite_y - from_y
	var _6 := _t.check("%s: the kite gets %.1f m up, at most %.1f" % [which, kite_up, KiteDrone.CARRY_UP + MARGIN_M], kite_up <= KiteDrone.CARRY_UP + MARGIN_M)
	var _7 := _t.check("%s: the ball gets %.1f m up, at most %.1f" % [which, ball_up, KiteDrone.CARRY_UP + SWING_M], ball_up <= KiteDrone.CARRY_UP + SWING_M)
	var _8 := _t.check("%s: no jerk, the kite falls at %.1f m/s at most" % [which, ride.fastest_fall], ride.fastest_fall <= KiteDrone.CARRY_SINK + SINK_MARGIN)


func _judge_lift(ride: Ride, which: String) -> void:
	var _9 := _t.check("%s lifts (kite up %.1f m)" % [which, ride.machine_over], ride.machine_over > LIFTS_M)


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
		var at := _rest + Vector3.UP * up
		for i in roundi(4.0 * Engine.physics_ticks_per_second):
			_player.reset_to(at)
			await physics_frame
			_keep_alive(kite)
			if absf(kite.global_position.y - at.y - KiteDrone.HOVER) < 0.3:
				break
		var _10 := _t.near("no line: the kite flies above a ball %d m up" % int(up), kite.global_position.y - at.y, KiteDrone.HOVER, 0.3)
	kite.free()


func _no_other_flyer_lifts_without_end() -> void:
	var tried := 0
	for kind: String in Roster.ROWS:
		if kind == "kite_drone" or not Roster.built(kind) or Roster.row(kind).get("move_class", "") != "airborne":
			continue
		var machine := await _meet(kind)
		var ride := await _hang(machine, OTHERS_HOLD_S)
		tried += 1
		var _11 := _t.check("%s: the line bites (%.1f s)" % [kind, ride.held_s], ride.held_s > 1.0)
		var _12 := _t.check("%s rises %.1f m with the ball on the line" % [kind, ride.machine_over], ride.machine_over <= KiteDrone.CARRY_UP + MARGIN_M)
		await _let_go()
		machine.free()
	var _13 := _t.check("the other flyers are tried (%d)" % tried, tried >= 3)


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


func _hang(machine: Enemy, seconds: float) -> Ride:
	var ride := Ride.new()
	_source.hold = {"harpoon_held": true}
	ride.hooked_y = machine.global_position.y
	ride.bite_y = ride.hooked_y
	var last_y := ride.hooked_y
	_player.grapple_to(machine.global_position, Vector3.UP, machine)
	var total := roundi(seconds * Engine.physics_ticks_per_second)
	for i in total:
		await physics_frame
		_keep_alive(machine)
		if not _hooked():
			break
		ride.held_s = float(i + 1) / Engine.physics_ticks_per_second
		var y := machine.global_position.y
		ride.fastest_fall = maxf(ride.fastest_fall, (last_y - y) * Engine.physics_ticks_per_second)
		last_y = y
		if _player.state.grounded:
			ride.touched = true
			ride.bite_y = y
		ride.machine_over = maxf(ride.machine_over, y - ride.bite_y)
		ride.ball_over = maxf(ride.ball_over, _player.ball_position().y - ride.bite_y)
		if i > total - Engine.physics_ticks_per_second:
			ride.slowest_late = minf(ride.slowest_late, _player.state.velocity.length())
	return ride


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
