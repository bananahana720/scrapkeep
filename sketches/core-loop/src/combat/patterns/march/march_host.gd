extends Node3D

# Calls the marching crowd into the fights of the game while the dial patterns.system asks for it: round the heaviest
# machine of a pack that stands before the ball, one figure after the other while a horde is on, and into a boss's ring.
# It reads the ball and the fight and tells the crowd; the crowd decides what it does with that (march_crowd.gd).

const Danger := preload("res://src/combat/patterns/danger.gd")
const MarchLook := preload("res://src/combat/patterns/march/march_look.gd")
const MarchCrowd := preload("res://src/combat/patterns/march/march_crowd.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const DrawnBetween := preload("res://src/core/drawn_between.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const Baton := preload("res://src/combat/patterns/march/baton.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const GameContext := preload("res://src/core/context.gd")
const GameEvents := preload("res://src/core/game_events.gd")

# What a cut costs: 10 is a heavy blow.
const CUT_HURTS := 8.0
# The blades are down this long after the call, so a ball at any speed has read the figure before it gets there.
const AHEAD_S := 3.6
const NEAREST_M := 52.0
# In a boss's ring: how far past its middle, and how near the ball may be.
const ACROSS_M := 10.0
const RING_NEAREST_M := 40.0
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
# So long the ranks stand without their leader: time to throw him through them. Then they run.
const HEADLESS_S := 1.5
const FLOWN_S := 0.9
const HEAVY := 2.5
const DROP_M := 2.4
const COGS_EVERY := 24

## Figures called, and the leaders that fell in them.
var called := 0
var leaders_down := 0
var crowd := MarchCrowd.new()
## (figure, at, way) -> void: another order than the one by itself, for a stand or a test. -1 is its own.
var only := -1
## (amount, shove, source) hurts the ball.
var hurt := Callable()

var _ctx: GameContext
var _baton := Baton.new()
var _look_of := MarchLook.new()
var _picture := DrawnBetween.new()
var _wait := 1.0
var _look := 0.0
var _left := 0.0
var _unpaid := 0
var _leader: EnemyBase
# The same one, for when he is a wreck, where he was struck, and how long the ranks still stand without him.
var _leader_id := 0
var _fell_from := Vector3.ZERO
var _headless := 0.0
var _leader_live := Callable()


func setup(ctx_ref: GameContext) -> void:
	name = "MarchHost"
	_ctx = ctx_ref
	add_child(crowd)
	add_child(_baton)
	_picture.drawn = [crowd.draw, _baton.draw]
	add_child(_picture)
	_baton.share = crowd.clock.share
	crowd.setup(_heights, get_world_3d().direct_space_state, _ctx.player.Tuning.RADIUS)
	var _a := crowd.cut.connect(_on_cut)
	var _b := crowd.mown.connect(_on_mown)
	var bus: GameEvents = _ctx.events
	SignalLifetime.listen(self, bus.machine_thrown, _on_thrown)
	SignalLifetime.listen(self, bus.slammed, _on_slammed)
	SignalLifetime.listen(self, bus.boss_reeled, _on_reeled)
	SignalLifetime.listen(self, bus.flow_changed, _on_flow)


func _on_slammed(at: Vector3, strength: float, _flat: float) -> void:
	var _fell := crowd.blast(at, 3.0 + strength * 4.0, Vector3.UP * 4.0)


func _on_reeled(at: Vector3, _scrap: int) -> void:
	crowd.break_up(at)


func _on_flow(_state: String) -> void:
	send_home()


func dangers(within_s: float) -> Array[Danger]:
	return crowd.dangers(within_s, _ctx.player.ball_position(), _ctx.player.state.velocity)


func step(delta: float) -> void:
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
		_mind_leader(delta)
		_take_flown(delta)
		var far := crowd.middle().distance_to(ball)
		var off := crowd.middle() - ball
		_left = _left + delta if far > 35.0 and off.dot(speed) < 0.0 else 0.0
		if far > LEFT_M and off.dot(speed) < 0.0 or _left > LEFT_S:
			send_home()
	var was_on := crowd.is_on()
	crowd.step(delta, ball, speed)
	if was_on and not crowd.is_on():
		_wait = REST_S


func send_home() -> void:
	_drop_leader()
	crowd.clear()
	_wait = REST_S
	_left = 0.0


func _call(ball: Vector3, speed: Vector3) -> void:
	var arena := _arena()
	if arena != null:
		# Across the middle from the ball, and only while the ball is far enough away to read it.
		var way := _flat_way(ball, arena.global_position)
		var spot := _ground(arena.global_position + way * ACROSS_M)
		if spot.distance_to(ball) >= RING_NEAREST_M:
			var _stands := _muster(spot, way, null)
		return
	if not _fights():
		return
	var ahead := clampf(Vector2(speed.x, speed.z).length() * AHEAD_S, NEAREST_M, FARTHEST_M)
	var found := _heaviest(ball, speed, ahead)
	if found != null:
		var at := found.global_position
		if _muster(_ground(at), _flat_way(ball, at), found):
			return
	if not _ctx.build.call(&"horde_active"):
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
	var state: String = _ctx.flow.call(&"state_name")
	return state == "stage"


# A boss's ring while its fight is on, else null.
func _arena() -> Node3D:
	var boss: Object = _ctx.boss
	if boss == null or not boss.call(&"active"):
		return null
	return boss.get(&"arena")


func _roomy(at: Vector3, way: Vector3) -> bool:
	return crowd.room_for(_figure(), at, way) >= ROOM


func _figure() -> int:
	return only if only >= 0 else called % Figures.NAMES.size()


func _muster(at: Vector3, way: Vector3, led_by: EnemyBase) -> bool:
	if not _roomy(at, way):
		return false
	crowd.dress(_look_of.of_world(_world()), MarchLook.loose())
	crowd.muster(_figure(), at, way, led_by)
	called += 1
	_headless = 0.0
	_left = 0.0
	_leader = led_by
	_leader_id = led_by.get_instance_id() if led_by != null else 0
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
	var kind: String = PackMuster.KIN[mini(_world(), 3)]["heavy"]
	var rank := PackMuster.recruit(kind)
	rank["size"] = PackMuster.size_of(kind, true)
	return PackMuster.send(_ctx.spawner, rank, at + Vector3.UP * DROP_M) as EnemyBase


func _world() -> int:
	return maxi(1, int(_ctx.stages.world_of(_ctx.run.stage)))


func _mind_leader(delta: float) -> void:
	if _headless > 0.0:
		_headless -= delta
		if _headless <= 0.0:
			crowd.break_up(_fell_from)
	elif _leader_id == 0 or not crowd.holds():
		return
	elif not is_instance_valid(_leader) or _leader.is_dead() or _leader.knocked_speed() > KNOCKED_MPS:
		_lose_leader(_baton.global_position, HEADLESS_S)


func _lose_leader(at: Vector3, stands_s: float) -> void:
	leaders_down += 1
	_fell_from = at
	_headless = stands_s
	_drop_leader()
	crowd.falter()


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


# A wreck comes without its machine. Then it is the leader's only if he has just been struck.
func _is_leader(enemy: Node3D) -> bool:
	return _headless > 0.0 if enemy == null else enemy.get_instance_id() == _leader_id


func _on_thrown(enemy: Node3D, from: Vector3, way: Vector3, on_beat: bool) -> void:
	if not crowd.holds() or _leader_id == 0 or not _is_leader(enemy):
		return
	if _headless <= 0.0:
		_lose_leader(from, FLOWN_S)
	_headless = FLOWN_S
	# While no music plays the ranks' own step is the beat.
	if on_beat or (MusicBeat.now() == Vector2.ZERO and crowd.clock.near_beat()):
		var _fell := crowd.fell_row(from, way)


# The ball keeps its speed and its way: a cut costs health, and what hangs on health.
func _on_cut(_from: Vector3) -> void:
	hurt.call(CUT_HURTS, Vector3.ZERO, "march")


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
	var arena := _arena()
	if arena == null:
		var park: Object = _ctx.terrain
		return park.call(&"heights", points)
	var out := PackedFloat64Array()
	var _sized := out.resize(points.size())
	for i: int in points.size():
		out[i] = arena.call(&"ground", Vector3(points[i].x, 0.0, points[i].y))
	return out


func _ground(at: Vector3) -> Vector3:
	var level := _heights(PackedVector2Array([Vector2(at.x, at.z)]))
	return Vector3(at.x, level[0], at.z)


static func _flat_way(from: Vector3, to: Vector3) -> Vector3:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	return way.normalized() if way.length() > 0.1 else Vector3.FORWARD
