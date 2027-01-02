# smoke: fixed-fps=90
extends SceneTree
# guards: src/combat/enemy.gd _is_custom_mid_script

# Out of the ball's reach a crowd walks in one shared step (horde_soa.gd), and only a machine that walks in a way of its
# own takes its whole step there. That costs a crowded fight a millisecond, so it is decided here for each kind: a kind
# that loses the shared step because a script under it got a function named _move turns this red.
# A machine that comes out of the shared step with the ball already held between it and another still lets it out.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const BallastHeavy := preload("res://src/combat/ballast_heavy.gd")
const Roster := preload("res://src/combat/roster.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 2
const RATES := [60, 90, 120]
# Kinds that walk in a way of their own, also far away and between two attacks.
const OWN_WAY := ["ballast_heavy", "dispatcher", "kite_drone", "swarm_remnant", "winch_drone"]
const CROWD := 12
const HOLDERS := ["mag_trapper", "ramp_flipper"]
const APART := 1.8
const FAR_BALL := Vector3(0.0, Tuning.RADIUS, 70.0)
const HELD_BALL := Vector3(-1.6, Tuning.RADIUS, 0.0)
const FULL := 48
const ROLL_MPS := 60.0
# Two machines part when the ball is within some 3 m of them.
const CLEAR_M := 8.0

var _t := T.new("crowd_cheap_step_test")
var _game
var _flat := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int, ball: Vector3) -> void:
	for i in count:
		_game.player.reset_to(ball, Vector3.ZERO)
		await physics_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.world.director.paused = true
	await _frames(30, _game.player.ball_position())
	_clear()
	_flat = _find_flat()
	_who_shares_the_step()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for kind: String in HOLDERS:
			await _a_far_one_lets_the_ball_out(kind, hz)
		await _none_is_shared_near_the_ball(hz)
		await _a_far_heavy_one_knows_its_floor(hz)
	_game.free()
	quit(_t.verdict())


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _packed(enemy) -> int:
	return enemy.soa_pack_flags(_game.player, Callable(), true)


func _who_shares_the_step() -> void:
	var kinds := {}
	for world in range(1, 5):
		for kind: String in Roster.world_kinds(world):
			kinds[kind] = true
	for kind: String in Roster.COUNTERS + Roster.ANCIENTS + Roster.PACK_LEADERS:
		kinds[kind] = true
	var own := []
	var seen := 0
	for kind: String in kinds:
		var enemy = _game.combat.spawn_enemy(kind, _flat)
		if not enemy is Enemy:
			continue
		seen += 1
		if _packed(enemy) & Enemy.SOA_FLAG_STD_FAR == 0:
			own.append(kind)
		_clear()
	own.sort()
	_t.check("the kinds of a park are asked", seen > 20, "%d of %d" % [seen, kinds.size()])
	_t.check("only the kinds that were chosen for it walk by themselves far away", own == OWN_WAY,
		"new: %s, no longer: %s" % [own.filter(func(k): return k not in OWN_WAY), OWN_WAY.filter(func(k): return k not in own)])


# The flattest open place in the park, so that a machine set on it by the ground's height stands like one that swept.
func _find_flat() -> Vector3:
	var home: Vector3 = _game.player.ball_position()
	var best := home
	var least := INF
	for x in range(-120, 121, 8):
		for z in range(-120, 121, 8):
			var low := INF
			var high := -INF
			for off in [Vector2.ZERO, Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5), Vector2(3, 3), Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3)]:
				var y: float = _game.combat.ground.height(home.x + x + off.x, home.z + z + off.y)
				low = minf(low, y)
				high = maxf(high, y)
			if high - low < least:
				least = high - low
				best = Vector3(home.x + x, _game.combat.ground.height(home.x + x, home.z + z), home.z + z)
	return best


func _stand(kind: String, off: Vector3) -> Node3D:
	var at := _flat + off
	var enemy = _game.combat.spawn_enemy(kind, Vector3(at.x, _game.combat.ground.height(at.x, at.z), at.z))
	enemy.hp = 1000000.0
	enemy.walk_speed = 0.0
	enemy.global_position = Vector3(at.x, _game.combat.ground.height(at.x, at.z) + enemy.half_height, at.z)
	return enemy


# The ball is held between two that were in the shared step a moment ago.
func _a_far_one_lets_the_ball_out(kind: String, hz: int) -> void:
	var pair := [_stand(kind, Vector3(0.0, 0.0, -APART)), _stand(kind, Vector3(0.0, 0.0, APART))]
	for i in CROWD:
		_stand(kind, Vector3(25.0 + 4.0 * i, 0.0, -30.0))
	await _frames(hz / 2, _flat + FAR_BALL)
	var ranks := pair.map(func(e): return [e.lod_tier, _packed(e) & Enemy.SOA_FLAG_CAN_FAST != 0])
	var before: float = pair[0].global_position.distance_to(pair[1].global_position)
	await _frames(hz * 2 / 5, _flat + HELD_BALL)
	var apart: float = pair[0].global_position.distance_to(pair[1].global_position) - before
	_t.check("two of %s are in the shared step while the ball is far (%d Hz)" % [kind, hz],
		ranks.all(func(r): return r[0] != Enemy.LodTier.NEAR and r[1]), "rank and shared step: %s" % [ranks])
	_t.check("two of %s let out a ball that is then held between them (%d Hz)" % [kind, hz], apart > 0.5, "%.2f m further apart" % apart)
	_clear()


# A ball that rolls fast through a full crowd: whoever is within its reach has left the shared step.
func _none_is_shared_near_the_ball(hz: int) -> void:
	for i in FULL:
		_stand(HOLDERS[i % HOLDERS.size()], Vector3(7.0 * (i % 8) - 24.5, 0.0, 7.0 * (i / 8)))
	var nearest := INF
	var outer := 0
	var roll := 3 * hz
	for i in roll:
		await _frames(1, _flat + Vector3(1.0, Tuning.RADIUS, -100.0 + ROLL_MPS * i / hz))
		var ball: Vector3 = _game.player.ball_position()
		for enemy in get_nodes_in_group("enemy"):
			if enemy.lod_tier != Enemy.LodTier.NEAR:
				outer += 1
				nearest = minf(nearest, enemy.global_position.distance_to(ball))
	_t.check("a part of the full crowd is in the outer ranks (%d Hz)" % hz, outer > 0, "%d machine steps" % outer)
	_t.check("no machine is there within the ball's reach (%d Hz)" % hz, nearest > CLEAR_M, "the nearest was %.1f m away" % nearest)
	_clear()


# No sweep has told it of a floor. Were that its only word, it would not know that it went over an edge.
func _a_far_heavy_one_knows_its_floor(hz: int) -> void:
	var heavy: BallastHeavy = _stand("ballast_heavy", Vector3.ZERO)
	for i in CROWD:
		var _filler: Node3D = _stand("mag_trapper", Vector3(25.0 + 4.0 * i, 0.0, -30.0))
	await _frames(int(hz / 2.0), _flat + FAR_BALL)
	var _outer: bool = _t.check("the heavy one is in an outer rank (%d Hz)" % hz, heavy.lod_tier != Enemy.LodTier.NEAR)
	var _marked: bool = _t.check("and has marked where it stands (%d Hz)" % hz, heavy.perch_y != INF)
	_clear()
