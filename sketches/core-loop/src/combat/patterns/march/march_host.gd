extends Node3D

# Calls the marching crowd into the fights of the game while the dial patterns.system stands at 3: round the heaviest
# machine of a pack that stands before the ball, one figure after the other while a horde is on, and into a boss's ring.
# It reads the ball and the fight and tells the crowd; the crowd decides what it does with that (march_crowd.gd).

const MarchCrowd := preload("res://src/combat/patterns/march/march_crowd.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const Baton := preload("res://src/combat/patterns/march/baton.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const GameContext := preload("res://src/core/context.gd")
const GameEvents := preload("res://src/core/game_events.gd")

const DIAL := "patterns.system"
const MINE := 3.0
# A cut costs this share of a marked blow.
const CUT_SHARE := 0.5
# The blades are down this long after the call, so a ball at any speed has read the figure before it gets there.
const AHEAD_S := 3.6
const NEAREST_M := 52.0
const FARTHEST_M := 170.0
# So much of a figure must find room, or it is not called there.
const ROOM := 0.7
const REST_S := 3.0
const LOOK_S := 0.4
# A figure the ball has left this far behind, or this long, is sent home.
const LEFT_M := 110.0
const LEFT_S := 5.0
const FLOWN_WIDE_M := 1.1
const KNOCKED_MPS := 3.0
# A machine of this weight or more can lead.
const HEAVY := 2.5
const DROP_M := 2.4
const COGS_EVERY := 24

## Figures called, and the leaders that fell in them.
var called := 0
var leaders_down := 0
var crowd := MarchCrowd.new()
## (figure, at, way) -> void: another order than the one by itself, for a stand or a test. -1 is its own.
var only := -1
## Where a boss's ring lies: () -> Dictionary with "ground" (height(x, z)), "middle" and "room". Empty outside one.
var ring := Callable()
## () -> bool: a horde is on.
var horde_on := Callable()

var _ctx: GameContext
var _baton := Baton.new()
var _wait := 1.0
var _look := 0.0
var _left := 0.0
var _unpaid := 0
var _leader: EnemyBase
var _leader_live := Callable()


func setup(ctx_ref: GameContext) -> void:
	name = "MarchHost"
	_ctx = ctx_ref
	add_child(crowd)
	add_child(_baton)
	_baton.share = crowd.clock.share
	crowd.setup(_heights, get_world_3d().direct_space_state, _ctx.player.Tuning.RADIUS)
	var _a := crowd.cut.connect(_on_cut)
	var _b := crowd.mown.connect(_on_mown)
	var bus: GameEvents = _ctx.events
	var _c := bus.machine_thrown.connect(_on_thrown)
	var _d := bus.slammed.connect(func(at: Vector3, strength: float, _flat: float) -> void:
		var _fell := crowd.blast(at, 3.0 + strength * 4.0, Vector3.UP * 4.0))
	var _e := bus.boss_reeled.connect(func(at: Vector3, _scrap: int) -> void: crowd.break_up(at))
	var _f := bus.flow_changed.connect(func(_state: String) -> void: _go_home())


## What they wear: one of the horde's small machines.
func dress(look: Mesh, paint: Material) -> void:
	crowd.dress(look, paint)


func dangers(within_s: float) -> Array[Dictionary]:
	return crowd.dangers(within_s)


static func on() -> bool:
	return ChallengeDials.f(DIAL) == MINE


func _physics_process(delta: float) -> void:
	var flow: Object = _ctx.flow
	if not flow.call(&"in_play"):
		return
	var ball: Vector3 = _ctx.player.ball_position()
	var speed: Vector3 = _ctx.player.state.velocity
	_wait -= delta
	_look -= delta
	if not crowd.is_on():
		_drop_leader()
		if _look <= 0.0 and _wait <= 0.0:
			_look = LOOK_S
			_call(ball, speed)
	else:
		_mind_leader()
		_take_flown(delta)
		var far := crowd.middle().distance_to(ball)
		var off := crowd.middle() - ball
		_left = _left + delta if far > 35.0 and off.dot(speed) < 0.0 else 0.0
		if far > LEFT_M and off.dot(speed) < 0.0 or _left > LEFT_S:
			_go_home()
	var was_on := crowd.is_on()
	crowd.step(delta, ball, speed)
	if was_on and not crowd.is_on():
		_wait = REST_S


func _go_home() -> void:
	_drop_leader()
	crowd.clear()
	_wait = REST_S
	_left = 0.0


func _call(ball: Vector3, speed: Vector3) -> void:
	var bowl := _bowl()
	if not bowl.is_empty():
		_muster(bowl["middle"] + Vector3.ZERO, _flat_way(ball, bowl["middle"]), null)
		return
	if not _fights():
		return
	var ahead := clampf(Vector2(speed.x, speed.z).length() * AHEAD_S, NEAREST_M, FARTHEST_M)
	var found := _heaviest(ball, speed, ahead)
	if found != null:
		var at := found.global_position
		if _muster(_ground(at), _flat_way(ball, at), found):
			return
	elif not (horde_on.is_valid() and horde_on.call()):
		return
	var heading: Vector3 = Vector3(speed.x, 0.0, speed.z).normalized() if speed.length() > 6.0 else _ctx.heading()
	for turn: float in [0.0, 0.3, -0.3, 0.6, -0.6]:
		var way := Vector3(heading.x, 0.0, heading.z).normalized().rotated(Vector3.UP, turn)
		var at := _ground(ball + way * ahead)
		if _roomy(at, way):
			var sent := _send_leader(at)
			if _muster(at, way, sent):
				return


func _fights() -> bool:
	if AttackBudget.at_peace():
		return false
	var state: String = _ctx.flow.state_name()
	return state == "stage"


func _bowl() -> Dictionary:
	return ring.call() if ring.is_valid() else {}


func _roomy(at: Vector3, way: Vector3) -> bool:
	return crowd.room_for(_figure(), at, way) >= ROOM


func _figure() -> int:
	return only if only >= 0 else called % Figures.NAMES.size()


func _muster(at: Vector3, way: Vector3, led_by: EnemyBase) -> bool:
	if not _roomy(at, way):
		return false
	crowd.muster(_figure(), at, way, led_by)
	called += 1
	_left = 0.0
	_leader = led_by
	if led_by != null:
		# He beats time and does nothing else while his figure stands.
		_leader_live = led_by.live
		led_by.live = func() -> bool: return false
		led_by.drop_everything()
	_baton.lead(led_by)
	return true


# The heaviest machine in the ball's way that is far enough off for its figure to be read.
func _heaviest(ball: Vector3, speed: Vector3, ahead: float) -> EnemyBase:
	var best: EnemyBase = null
	for node in get_tree().get_nodes_in_group("enemy"):
		var one := node as EnemyBase
		if one == null or one.is_dead() or one.weight < HEAVY or not one.is_field_capturable() or one.is_arriving():
			continue
		var off := one.global_position - ball
		var far := off.length()
		if far < minf(ahead, NEAREST_M) or far > FARTHEST_M or off.dot(speed) < 0.0:
			continue
		if best == null or one.weight > best.weight:
			best = one
	return best


func _send_leader(at: Vector3) -> EnemyBase:
	var world := clampi(int(_ctx.stages.world_of(_ctx.run.stage)), 1, 3)
	var kind: String = PackMuster.KIN[world]["heavy"]
	var rank := PackMuster.recruit(kind)
	rank["size"] = PackMuster.size_of(kind, true)
	return PackMuster.send(_ctx.spawner, rank, at + Vector3.UP * DROP_M) as EnemyBase


func _mind_leader() -> void:
	if _leader == null and not _baton.leads():
		return
	if not is_instance_valid(_leader) or _leader.is_dead() or _leader.knocked_speed() > KNOCKED_MPS:
		var at := _baton.global_position
		leaders_down += 1
		_drop_leader()
		crowd.break_up(at)


func _drop_leader() -> void:
	if is_instance_valid(_leader):
		_leader.live = _leader_live
	_leader = null
	_baton.fall()


# What the player threw rides through the ranks.
func _take_flown(delta: float) -> void:
	var spawner: Object = _ctx.spawner
	if not spawner.has_method(&"thrown_flown"):
		return
	var flown: Array[PackedVector3Array] = spawner.call(&"thrown_flown", delta)
	for way in flown:
		var speed := (way[1] - way[0]) / delta
		for share: float in [0.5, 1.0]:
			var _fell := crowd.run_over(way[0].lerp(way[1], share), speed, FLOWN_WIDE_M)


func _on_thrown(enemy: Node3D, from: Vector3, way: Vector3, on_beat: bool) -> void:
	if enemy == _leader and crowd.holds():
		if on_beat:
			var _fell := crowd.fell_row(from, way)
		leaders_down += 1
		_drop_leader()
		crowd.break_up(from)


# The ball keeps its speed and its way: a cut costs health, and what hangs on health.
func _on_cut(from: Vector3) -> void:
	var run: Object = _ctx.run
	if AttackBudget.at_peace() or not run.call(&"claim_big_hit"):
		return
	var size: float = run.call(&"marked", CUT_SHARE)
	run.call(&"damage", size, "march", {"marked": true, "from": from})


func _on_mown(at: Vector3, count: int, _pace: float) -> void:
	_unpaid += count
	@warning_ignore("integer_division")
	var cogs := _unpaid / COGS_EVERY
	_unpaid -= cogs * COGS_EVERY
	var build: Object = _ctx.build
	if cogs > 0 and build != null and not build.call(&"scrapless"):
		var scrap: Object = build.get(&"scrap")
		scrap.call(&"drop_cogs", _ground(at), cogs)


func _heights(points: PackedVector2Array) -> PackedFloat64Array:
	var bowl := _bowl()
	if bowl.is_empty():
		var park: Object = _ctx.terrain
		return park.call(&"heights", points)
	var ground: Object = bowl["ground"]
	var out := PackedFloat64Array()
	var _sized := out.resize(points.size())
	for i: int in points.size():
		out[i] = ground.call(&"height", points[i].x, points[i].y)
	return out


func _ground(at: Vector3) -> Vector3:
	var level := _heights(PackedVector2Array([Vector2(at.x, at.z)]))
	return Vector3(at.x, level[0], at.z)


static func _flat_way(from: Vector3, to: Vector3) -> Vector3:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	return way.normalized() if way.length() > 0.1 else Vector3.FORWARD
