# smoke: fixed-fps=60 timeout=240s
# slow: it needs one real park, for its ground and a machine that is spawned like any other
extends SceneTree

@warning_ignore_start("return_value_discarded")

# From the second park of a run a machine stands braced against what the run breaks machines with most.
#   (a) the run counts what it really dealt, by ram and by shot, and keeps the count in its save;
#   (b) a young run and a first park have no such machine; later the steel is against the way that did more;
#   (c) from the front the steel stops that way and nothing else, from behind it stops nothing;
#   (d) at half the machine's health the steel is gone, and it goes with the machine and with the park;
#   (e) its post stays clear of the one that holds the last run's part.

const AnswerPost := preload("res://src/world/answer_post.gd")
const Brace := preload("res://src/combat/brace.gd")
const Combat := preload("res://src/combat/combat.gd")
const Context := preload("res://src/core/context.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const LeftPost := preload("res://src/world/left_post.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const Player := preload("res://src/movement/player_ball.gd")
const RunHabit := preload("res://src/core/run_habit.gd")
const RunState := preload("res://src/core/run_state.gd")
const Terrain := preload("res://src/world/terrain.gd")
const World := preload("res://src/world/world.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brace_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_counts()
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	var flow: Flow = game.flow
	flow.press_start()
	flow.choose_class(0)
	var ctx: Context = game.ctx
	var run: RunState = ctx.run
	var world: World = game.world
	var none: Array[Vector2] = []
	RunHabit.note(run.extra, RunHabit.RAM, RunHabit.LEAST)
	_t.check("(b) the first park has none", AnswerPost.row_in(ctx, _map(ctx, 1), none).is_empty())
	run.extra.erase(RunHabit.KEY)
	flow.enter_stage(2, Vector3.ZERO, false)
	await _ticks(60)
	_t.check("(b) a young run has none", _post(world) == null)
	RunHabit.note(run.extra, RunHabit.RAM, RunHabit.LEAST)
	for stage: int in range(2, ParkDefs.COUNT + 1):
		var map := _map(ctx, stage)
		var spot := AnswerPost.row_in(ctx, map, none)
		if not _t.check("(e) %s has a place" % map.park["map"], not spot.is_empty()):
			continue
		var first := Vector2(spot["at"][0], spot["at"][1])
		var other := AnswerPost.row_in(ctx, map, [first])
		_t.check("(e) %s: clear of the other post" % map.park["map"], other.is_empty() \
				or Vector2(other["at"][0], other["at"][1]).distance_to(first) >= LeftPost.FROM_GUARD_M)
	for way: String in [RunHabit.RAM, RunHabit.SHOT]:
		run.extra.erase(RunHabit.KEY)
		RunHabit.note(run.extra, way, RunHabit.LEAST)
		flow.enter_stage(2, Vector3.ZERO, false)
		await _ticks(60)
		await _stops(game, way)
	game.free()
	quit(_t.verdict())


func _counts() -> void:
	var extra := {}
	_t.eq("(a) nothing yet", RunHabit.most(extra), "")
	RunHabit.note(extra, RunHabit.SHOT, RunHabit.LEAST * 0.4)
	_t.eq("(a) too young", RunHabit.most(extra), "")
	RunHabit.note(extra, RunHabit.RAM, RunHabit.LEAST * 0.7)
	var back: Dictionary = JSON.parse_string(JSON.stringify(extra))
	_t.eq("(a) the way that did more, also from a save", RunHabit.most(back), RunHabit.RAM)
	for broken: Variant in [7, [], {"ram": "x"}, {"ram": -9999.0}]:
		_t.eq("(a) damaged: %s" % str(broken), RunHabit.most({RunHabit.KEY: broken}), "")


func _stops(game: Game, way: String) -> void:
	var ctx: Context = game.ctx
	var world: World = game.world
	var player: Player = ctx.player
	var combat: Combat = ctx.spawner
	var run: RunState = ctx.run
	var post := _post(world)
	if not _t.check("(b) %s: one stands ready" % way, post != null):
		return
	var at := post.offer_at()
	ctx.calm = false
	for i: int in 240:
		player.reset_to(at + Vector3(0.0, 0.5, 80.0))
		await physics_frame
		if post.state == PartGuard.WORN:
			break
	if not _t.check("(b) %s: it stands up as the ball comes" % way, post.state == PartGuard.WORN):
		return
	var guard: EnemyBase = post.guard
	var front := guard.crowd_model_root().global_basis.z.normalized() * 6.0
	player.reset_to(guard.global_position + front)
	var steel := guard.crowd_model_root().get_node_or_null("Brace") as Brace
	if not _t.check("(c) %s: it wears steel" % way, steel != null):
		return
	_t.eq("(c) %s: a ram from the front" % way, steel.blocks("ram"), way == RunHabit.RAM)
	_t.eq("(c) %s: a shot from the front" % way, steel.blocks("bolt"), way == RunHabit.SHOT)
	_t.check("(c) %s: a slam and a throw go past" % way, not steel.blocks("slam") and not steel.blocks("pin"))
	var full := guard.hp
	var sums := RunHabit.of(run.extra)
	_blow(combat, guard, way)
	_t.near("(c) %s: the steel stops it" % way, guard.hp, full, 0.01)
	_t.near("(a) %s: a stopped blow does not count" % way, RunHabit.of(run.extra)[way], sums[way], 0.01)
	player.reset_to(guard.global_position - front)
	_t.check("(c) %s: open from behind" % way, not steel.blocks("ram") and not steel.blocks("bolt"))
	player.reset_to(guard.global_position + front)
	var other := RunHabit.SHOT if way == RunHabit.RAM else RunHabit.RAM
	_blow(combat, guard, other)
	_t.check("(c) %s: the other hand hurts it" % way, guard.hp < full, "%.1f of %.1f" % [guard.hp, full])
	_t.check("(a) %s: and counts" % way, RunHabit.of(run.extra)[other] > sums[other])
	guard.hp = guard.max_hp * 0.4
	await _ticks(2)
	_t.check("(d) %s: at half its health the steel is gone" % way, not steel.blocks("ram") and not steel.blocks("bolt"))
	_t.check("(d) %s: and combat has let go" % way, combat.guard_of(guard) == null)
	await _ticks(120)
	_t.check("(d) %s: nothing of it is left" % way, not is_instance_valid(steel))


func _blow(combat: Combat, guard: EnemyBase, way: String) -> void:
	if way == RunHabit.RAM:
		combat.strike(guard, "ram", 30.0)
	else:
		combat.strike(guard, "bolt", 30.0, "", "weapon")


func _map(ctx: Context, stage: int) -> ParkMap:
	var run: RunState = ctx.run
	run.stage = stage
	var terrain: Terrain = ctx.terrain
	return terrain.map_for(stage)


func _post(world: World) -> PartGuard:
	for post: PartGuard in world.guards():
		if post.name == "Guard_" + AnswerPost.ID:
			return post
	return null


func _ticks(count: int) -> void:
	for i: int in count:
		await physics_frame
