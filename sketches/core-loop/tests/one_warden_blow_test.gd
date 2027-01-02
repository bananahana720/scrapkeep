# smoke: timeout=120s fixed-fps=60
# slow: the park alone takes about 45 s to come up.
extends SceneTree
# guards: src/combat/warden.gd _step_counter
# guards: src/combat/caisson_rig.gd _erupt
# guards: src/combat/attack_budget.gd yield_to_warden
# guards: src/combat/combat.gd _watch_ball _wardens_mark_covers
# guards: src/combat/enemy.gd deal_big_hit _step_elite_attack

# The Warden's counter and the caisson's jet are marked blows like his others: speed is no armour, and a refused one
# neither costs nor lifts. While a mark of his covers the ball nobody of his crowd starts an attack, and a machine that
# is off its feet loses its elite trick.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Affixes := preload("res://src/combat/elite_affixes.gd")
const CaissonRig := preload("res://src/combat/caisson_rig.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const RunState := preload("res://src/core/run_state.gd")
const Warden := preload("res://src/combat/warden.gd")
const T := preload("res://tests/support/t.gd")

const HP := 100000.0
const FAST := 24.0
# Too fast for a slow ball's bookings, too slow to be armoured.
const ROLLS := 8.0
const LEAD := 0.8
const TRICK := "stamp"
const DOWN_S := 1.0
const SWIFT := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]


# A Warden's machine that shows one sign of its own.
class Sign extends RefCounted:
	var covers := true

	func telegraphs(_warden: Warden, _ball: Vector3) -> Array[Dictionary]:
		return [{"id": 1, "covers": covers}]


var _t := T.new("one_warden_blow_test")
var _game: Game
var _spot := Vector3.ZERO
var _sources: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded")


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	_game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	_game.run.set_max_hp(HP)
	ChallengeDials.set_overrides({"warden.counter_delay_by_stage": SWIFT})
	_game.events.player_blow.connect(func(blow: Dictionary) -> void: _sources.append(blow["source"]))
	var at: Vector3 = _game.player.ball_position()
	_spot = _game.ctx.terrain.drop_point(at.x, at.z, 1.05)
	await _check_blows()
	await _check_yield()
	await _check_off_its_feet()
	_game.free()
	ChallengeDials.reset()
	quit(_t.verdict())


func _clear() -> void:
	for node in get_nodes_in_group("enemy"):
		if node != _game.flow.warden:
			node.free()
	_game.flow.warden.set_physics_process(false)
	AttackBudget.reset_tree(self)


func _spawn(kind: String, at: Vector3) -> Enemy:
	var foe: Enemy = _game.ctx.spawner.spawn_enemy(kind, at)
	foe.set_physics_process(false)
	# A Warden comes to his own place, and who has just arrived waits until the player has seen it.
	foe.global_position = at
	foe.remove_meta(AttackBudget.ARRIVAL_META)
	return foe


# A plain Warden over the ball, on the tick his counter's ring comes up.
func _countering() -> Warden:
	var warden: Warden = _spawn("warden", _spot + Vector3(0.5, 1.0, 0.0))
	warden.set_mount_driver(null)
	warden.spec = warden.spec.merged({"park_landmark": false, "colossal": false}, true)
	warden.collision_layer = 0
	warden.collision_mask = 0
	warden.open_guard(4.0)
	warden.set_physics_process(true)
	while warden.counters == 0:
		await _hold(warden, _spot + Vector3(0.5, 1.0, 0.0), 0.0)
	return warden


func _hold(foe: Enemy, at: Vector3, speed: float) -> void:
	foe.global_position = at
	Harness.put_ball(_game, _spot, Vector3.RIGHT * speed)
	await physics_frame


func _ring() -> Telegraph:
	for mark: Node in get_nodes_in_group(Threat.GROUP):
		if mark is Telegraph and mark.struck_by == "warden" and not mark.is_queued_for_deletion():
			return mark
	return null


func _check_blows() -> void:
	var run: RunState = _game.run
	var refusals := {
		"shielded": func() -> void: run.grant_consumable_grace(1.0),
		"just after another": func() -> void: run.claim_big_hit(),
		"after the fight": func() -> void: AttackBudget.make_peace(1.0),
	}
	for source: String in ["warden_counter", "caisson_jet"]:
		for refusal: String in refusals:
			var up := await _blow(source, 0.0, refusals[refusal])
			_t.check("%s, %s: costs nothing and does not lift" % [source, refusal], run.hp == HP and _sources.is_empty() and up < 1.0, "health %.1f, %.1f m/s up, %s" % [run.hp, up, _sources])
		for speed: float in [0.0, FAST]:
			var _up := await _blow(source, speed, func() -> void: pass)
			_t.check("%s at %d m/s: costs, once, by its own name" % [source, speed], run.hp < HP and _sources == [source], "health %.1f, %s" % [run.hp, _sources])


# Lands the blow on the ball, with `before` said on every tick until it does. Returns how fast the ball goes up after it.
func _blow(source: String, speed: float, before: Callable) -> float:
	_clear()
	_game.run.advance(3.0)
	_game.run.hp = HP
	_sources.clear()
	var rig := CaissonRig.new()
	_game.add_child(rig)
	if source == "caisson_jet":
		var warden := _spawn("warden", _spot + Vector3.RIGHT * 50.0)
		rig.build(_spot, [], _game.ctx.terrain, Vector2(40.0, 4.0))
		await _hold(warden, warden.global_position, speed)
		await _hold(warden, warden.global_position, speed)
		before.call()
		rig.loosen(_game.ctx.terrain, _spot, true)
		rig.drop(CaissonRig.WARN, warden, null)
	else:
		var warden := await _countering()
		_t.check("the counter's ring lies under the ball", _ring() != null and _ring().contains(_game.player.ball_position()))
		while _ring() != null:
			before.call()
			await _hold(warden, _spot + Vector3(0.5, 1.0, 0.0), speed)
		warden.set_physics_process(false)
	await physics_frame
	await physics_frame
	var up: float = _game.player.state.velocity.y
	rig.free()
	return up


func _check_yield() -> void:
	_clear()
	_t.check("no Warden's fight yet", not _game.flow.big_fight_on())
	var warden := await _countering()
	warden.set_physics_process(false)
	_t.eq("outside his fight his mark holds nobody back", await _may_start(), [true, true])
	_game.flow.open_warden_fight()
	_t.check("his fight is on", _game.flow.big_fight_on())
	_t.eq("his mark covers the ball: nobody starts", await _may_start(), [false, false])
	warden.set_physics_process(true)
	while _ring() != null:
		await physics_frame
	warden.set_physics_process(false)
	_t.eq("his mark is gone: they start again", await _may_start(), [true, true])
	var beside := Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.INSTANT, _spot + Vector3.RIGHT * 30.0, 4.0)
	beside.struck_by = "warden"
	_t.eq("a mark beside the ball holds nobody back", await _may_start(), [true, true])
	beside.free()
	var others := Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.INSTANT, _spot, 6.0)
	others.struck_by = "chaser"
	_t.eq("nor does another machine's mark", await _may_start(), [true, true])
	others.free()
	var own: Variant = _game.flow.warden.mount_driver
	var machine := Sign.new()
	_game.flow.warden.mount_driver = machine
	_t.eq("a sign of his machine covers the ball: nobody starts", await _may_start(), [false, false])
	machine.covers = false
	_t.eq("the sign is beside it: they start again", await _may_start(), [true, true])
	_t.check("a booked elite starts on a stopped ball", await _booked_may_start())
	machine.covers = true
	_t.check("a booked elite waits as well while the sign covers the ball", not await _booked_may_start())
	_game.flow.warden.mount_driver = own


# Whether an ordinary machine and an elite may start, three ticks on.
func _may_start() -> Array[bool]:
	for i in 3:
		Harness.put_ball(_game, _spot, Vector3.RIGHT * ROLLS)
		await physics_frame
	var out: Array[bool] = []
	for elite: bool in [false, true]:
		var foe := _spawn("chaser", _spot + Vector3.BACK * 9.0)
		out.append(AttackBudget.ask_elite(foe, LEAD) if elite else AttackBudget.ask(foe, LEAD))
		AttackBudget.forget(foe)
		foe.free()
		root.remove_meta(AttackBudget.LAST_META)
	return out


func _booked_may_start() -> bool:
	Harness.put_ball(_game, _spot, Vector3.ZERO)
	await physics_frame
	var foe := _spawn("chaser", _spot + Vector3.BACK * 9.0)
	LandingBook.reserve(foe, LEAD, LandingBook.ELITE)
	var starts := false
	for i in ceili(3.0 * LEAD * Engine.physics_ticks_per_second):
		Harness.put_ball(_game, _spot, Vector3.ZERO)
		await physics_frame
		starts = starts or AttackBudget.ask_elite(foe, LEAD)
	AttackBudget.forget(foe)
	foe.free()
	root.remove_meta(AttackBudget.LAST_META)
	return starts


func _check_off_its_feet() -> void:
	for kind: String in ["swatter", "chaser"]:
		_clear()
		_game.run.advance(3.0)
		var foe := _spawn(kind, _spot + Vector3.BACK * 3.0)
		foe.world_root.set_meta(AttackBudget.OFF_META, true)
		foe.set_physics_process(true)
		_t.check("%s: it gets its trick" % kind, Affixes.apply_to_enemy(foe, TRICK))
		_down(foe)
		_t.eq("%s, down: it starts nothing" % kind, await _ticks_marked(foe, DOWN_S * 0.9), 0)
		_t.check("%s, up again: its mark warns" % kind, await _ticks_marked(foe, 0.9) > 0 and foe.elite_warning())
		var mark := foe.elite_mark()
		var hits: Array[float] = []
		foe.hit_player.connect(func(amount: float, _shove: Vector3) -> void: hits.append(amount))
		_down(foe)
		_t.check("%s, down again: its mark is gone" % kind, await _ticks_marked(foe, 0.04) <= 1 and not is_instance_valid(mark))
		await _ticks_marked(foe, DOWN_S * 0.9)
		_t.check("%s, down again: it strikes nobody" % kind, hits.is_empty() and foe.affix_attacks == 0, "%d tricks, %s" % [foe.affix_attacks, hits])
		_t.eq("%s, up again: it rests before it tries another" % kind, await _ticks_marked(foe, 3.0), 0)
		_t.check("%s, rested: its mark warns again" % kind, await _ticks_marked(foe, 1.5) > 0)
		foe.call(&"_clear_elite_warning")
		foe.set(&"_elite_rest", 0.0)
		LandingBook.reserve(foe, LEAD, LandingBook.ELITE)
		_down(foe)
		await _ticks_marked(foe, 0.04)
		_t.check("%s, down before its mark shows: nothing of it is booked any more" % kind, LandingBook.entry_of(foe, LandingBook.ELITE).is_empty())
		_t.eq("%s, up from that: it rests as well" % kind, await _ticks_marked(foe, DOWN_S + 2.0), 0)


# Stunned where it can be, else knocked down.
func _down(foe: Enemy) -> void:
	if "stun_left" in foe:
		foe.stun_left = DOWN_S
	else:
		foe.knockdown(DOWN_S, Vector3.UP, 0.0)


func _ticks_marked(foe: Enemy, seconds: float) -> int:
	var marked := 0
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await _hold(foe, _spot + Vector3.BACK * 3.0, 0.0)
		marked += int(foe.elite_warning())
	return marked
