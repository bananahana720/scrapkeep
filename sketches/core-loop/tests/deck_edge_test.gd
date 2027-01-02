# smoke: fixed-fps=90
extends SceneTree
# guards: src/combat/enemy.gd _arrival_visible _back_on_deck _short_of_sky

# Machines over open sky. One that walks stops where its deck or its bridge ends: before this guard whole packs went
# over the rim or through a bridge on their way to the ball, and each counted as the pilot's kill. The kinds that are
# never rung out (a Rogue, a splitter, a foreman) come back up when something throws them off: before this guard they
# lived on far under the islands, where no ball can go, and whatever waited for their end waited for good.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const DECK := Vector2(-40.0, -50.0)

const RATES := [60, 90, 120]

var _t := T.new("deck_edge_test")
var _game
var _ball := Vector3.ZERO
var _sky := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


func _over_deck(at: Vector2) -> bool:
	return _game.ctx.terrain.height(at.x, at.y) >= _sky


# Nothing solid from above the decks down to the net: no deck, no bridge.
func _open_sky(at: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 200.0, at.y), Vector3(at.x, _sky, at.y), Augments.WORLD_MASK)
	return root.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# From the middle of the deck out: the last ground before open sky, its way out, and the next ground beyond it. No
# bridge anywhere near.
func _find_gap() -> Dictionary:
	for turn in 48:
		var way := Vector2.from_angle(TAU * turn / 48.0)
		var rim := Vector2.INF
		for step in range(2, 120):
			var at := DECK + way * step * 2.0
			if rim == Vector2.INF:
				if not _over_deck(at):
					rim = at - way * 2.0
				continue
			if _over_deck(at) and _over_deck(at + way * 6.0):
				if at.distance_to(rim) >= 16.0:
					return {"rim": rim, "way": way, "beyond": at + way * 6.0}
				break
			var across := way.orthogonal() * 12.0
			if not (_open_sky(at) and _open_sky(at + across) and _open_sky(at - across)) and at.distance_to(rim) > 4.0:
				break
	return {}


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_ball = _game.ctx.terrain.drop_point(DECK.x, DECK.y, 1.05)
	await _frames(60)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_sky = _game.ctx.terrain.map().sky_below()


# Lowest it went, and whether it stands on a deck at the end.
func _watch(unit: Node3D, seconds: float) -> Dictionary:
	var lowest := INF
	for tick in int(seconds * Engine.physics_ticks_per_second):
		await _frames(1)
		if not is_instance_valid(unit) or unit.is_dead():
			return {"lowest": lowest, "gone": true, "on_deck": false}
		lowest = minf(lowest, unit.global_position.y)
	var at := unit.global_position
	return {"lowest": lowest, "gone": false, "at": at, "on_deck": at.y > _sky and _over_deck(Vector2(at.x, at.z))}


func _run() -> void:
	await _boot()
	var gap := _find_gap()
	_t.check("the rogue's deck has a rim with a deck beyond it", not gap.is_empty(), str(gap))
	if gap.is_empty():
		quit(_t.verdict())
		return
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pass("%d Hz: " % hz, gap)
	_game.free()
	quit(_t.verdict())


func _pass(rate: String, gap: Dictionary) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_game.ctx.calm = true
	var land = _game.ctx.terrain
	var rim: Vector2 = gap.rim
	var way: Vector2 = gap.way
	var void_at := rim + way * 8.0
	# The ball goes over to the next deck and the tender comes after it.
	var stand := rim - way * 14.0
	var tender = _game.combat.spawn_enemy("rogue_tender", land.drop_point(stand.x, stand.y, 4.0))
	tender.hp = 1000000.0
	_ball = land.drop_point(gap.beyond.x, gap.beyond.y, 1.05)
	var walked := await _watch(tender, 20.0)
	_t.check(rate + "a stalking tender stays on its deck", walked.on_deck and walked.lowest > _sky, str(walked))
	tender.free()

	for kind in ["line_cutter", "anchor_crew", "chaser"]:
		var walker = _game.combat.spawn_enemy(kind, land.drop_point(stand.x, stand.y, 4.0))
		walker.hp = 1000000.0
		var went := await _watch(walker, 14.0)
		_t.check(rate + "%s stays on its deck" % kind, went.on_deck, str(went))
		if is_instance_valid(walker):
			walker.free()

	# Thrown over the rim, the kinds that are never rung out come back up.
	for kind in ["rogue_tender", "splitter"]:
		var unit = _game.combat.spawn_enemy(kind, land.drop_point(rim.x - way.x * 5.0, rim.y - way.y * 5.0, 4.0))
		unit.hp = 1000000.0
		await _frames(60)
		_t.check(rate + "%s is not a kind that is rung out" % kind, not unit.ring_outs_here(), "")
		unit.global_position = Vector3(void_at.x, unit.global_position.y + 1.0, void_at.y)
		var thrown := await _watch(unit, 12.0)
		_t.check(rate + "%s thrown off the deck comes back onto one" % kind, thrown.on_deck, str(thrown))
		if is_instance_valid(unit):
			unit.free()
	# The director's own packs, on their way over the bridges to a ball that stands in the middle of the next deck.
	var rung := []
	_game.events.enemy_ringed_out.connect(func(kind: String, _at: Vector3): rung.append(kind))
	_ball = land.drop_point(DECK.x, DECK.y, 1.05)
	_game.ctx.calm = false
	await _frames(20 * Engine.physics_ticks_per_second)
	var crowd := get_nodes_in_group("enemy").size()
	_t.check(rate + "packs came", crowd + rung.size() >= 8, "%d there" % crowd)
	_t.check(rate + "and none of them walked off a deck or through a bridge", rung.is_empty(), str(rung))
