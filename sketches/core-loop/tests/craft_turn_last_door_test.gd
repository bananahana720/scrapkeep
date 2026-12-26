# smoke: solo timeout=400s (walks every park, gate, way out and boss of the long run at wall pace)
# old map: none, every game here is given the long table by name before it starts
extends "res://tests/alpha_flow_run_test.gd"

# The last turn of the craft reaches a player who plays the run: from the title through every park and every boss to the last
# fight, and nobody but the game itself opens a card. The hands here only choose.
# - Who rolls straight through the last arches is asked on the ground behind them, before the first blow.
# - WANTED, do not repair: who still owes an earlier turn at the last boss of the short run gets that one there, before the first
#   blow and with time stopped. It is late, but the other way is to lose it.
# - Who stays a while between the last Warden's fall and the arches is asked there, and not again behind them.
# PLANT --plant-shut-door -> [the last turn is asked for on the ground of the last fight]: the ground behind the door asks nothing
# PLANT --plant-shut-arches -> [who stays at the last arches is asked there]: the way out asks nothing

const Parks := preload("res://src/core/park_defs.gd")
const LAST := 8
const SHORT_LAST := 6
const SABLE := "pylon_engineer"
const STAYS_S := 40.0
const CIRCLE_S := 3.0


class Hands extends Node:
	var game
	var shop
	var asked: Array = []
	# Since the last fight began: what the ball was dealt and what it dealt the boss.
	var blows := 0

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _physics_process(_delta: float) -> void:
		if shop.pick.is_open():
			asked.append({"stage": game.run.stage, "state": game.flow.state_name(), "depth": shop.pick.depth, "held": shop.held(), "stopped": get_tree().paused,
				"blows": blows})
			shop.choose(0)


var _hands: Hands


func _run() -> void:
	_t = T.new("craft_turn_last_door_test")
	_game.table = "beyond"
	await _boot()
	if not T.plant_active("--plant-shut-arches"):
		await _walk()
	await _again("park")
	await _earlier_turn_still_owed()
	await _again("beyond")
	await _stay_at_the_arches()
	_game.free()
	_clean_store()
	quit(_t.verdict())


func _again(table: String) -> void:
	_game.free()
	_clean_store()
	DirAccess.make_dir_recursive_absolute(STORE_DIR)
	# The table is one for all games of a process.
	Parks.reset(Parks.PARKS)
	_game = _make_game()
	_game.test_mode = true
	_game.run_store_path = STORE_PATH
	_game.table = table
	root.add_child(_game)
	await _boot()


func _boot() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = _source
	_hands = Hands.new()
	_hands.game = _game
	_hands.shop = _game.get_node("Workshop")
	_hands.shop.armed = true
	_game.add_child(_hands)
	_game.events.boss_arena_entered.connect(func(): _hands.blows = 0)
	_game.events.player_hit.connect(func(_amount: float, _source: String): _hands.blows += 1)
	_game.events.boss_weak_point_hit.connect(func(_point: String): _hands.blows += 1)
	if T.plant_active("--plant-shut-door"):
		for link in _game.events.boss_arena_entered.get_connections():
			if link["callable"].get_object() == _hands.shop:
				_game.events.boss_arena_entered.disconnect(link["callable"])


func _walk() -> void:
	var flow = _game.flow
	var stages = _game.ctx.stages
	_game.events.stage_entered.connect(func(s: int, _retry: bool): _entered.append(s))
	_game.events.world_entered.connect(func(w: int): _worlds.append(w))
	_t.eq("boots on the title", flow.state_name(), "title")
	_game.screen_key(KEY_P)
	_game.screen_key(KEY_1)
	_t.eq("the run is Sable's", _game.run.class_id(), SABLE)
	for w in stages.worlds():
		for s in range(stages.first_of(w), stages.last_of(w) + 1):
			_began = Engine.get_physics_frames()
			if not await _clear_stage(s):
				return
		_began = Engine.get_physics_frames()
		if w < stages.worlds()[-1] and not await _beat_boss(w):
			return
	var turns := _hands.asked.filter(func(card): return card.depth < 0)
	print("turns asked: %s" % [turns])
	_t.eq("every turn is asked once, in order", turns.map(func(card): return card.depth), [-1, -2, -3, -4])
	var last: Dictionary = turns.back() if not turns.is_empty() else {}
	_t.check("the last turn is asked for on the ground of the last fight", last.get("depth") == -4 and last.stage == LAST and last.state == "boss" and last.held, str(last))
	_t.eq("and it is in the hand", _game.player.tree.turns.size(), 4)
	_t.eq("with the longest chain", _game.player.chain.cap, 24)
	_t.check("the fight goes on", flow.state_name() == "boss" and _game.ctx.boss.active() and not _hands.shop.held())


# A park without a Warden opens its way out by itself, once the ball has stood in its ring.
func _clear_stage(s: int) -> bool:
	var flow = _game.flow
	if not flow.sealed and flow.state_name() == "stage":
		_t.check("stage %d entered" % s, _game.run.stage == s)
		flow.unseal()
		await _roll_out()
		await _until(func(): return _game.run.stage == s + 1 and flow.state_name() == "stage")
		return _t.check("stage %d leads on" % s, _game.run.stage == s + 1, "%s on stage %d" % [flow.state_name(), _game.run.stage])
	return await super(s)


func _roll_out() -> void:
	var placed := -GATE_RETRY
	for frame in STATE_FRAMES:
		if _game.flow.state_name() != "gates":
			break
		if frame - placed >= GATE_RETRY and _game.build.gates.is_open():
			placed = frame
			_approach(_game.build.gates.offers[0], _game.ctx.terrain)
		await physics_frame
	_source.hold = {}


func _earlier_turn_still_owed() -> void:
	var flow = _game.flow
	_began = Engine.get_physics_frames()
	_game.screen_key(KEY_P)
	_game.screen_key(KEY_1)
	_game.player.tree.restore_turns(["turn_s_standing"])
	_game.run.craft_turns.assign(_game.player.tree.turns)
	_hands.shop.armed = false
	flow.enter_stage(SHORT_LAST, Vector3.ZERO, false)
	await physics_frame
	WonRun.fell(flow.warden)
	await _until(func(): return flow.state_name() == "gates")
	_hands.shop.armed = true
	await _roll_out()
	await _until(func(): return flow.state_name() == "boss")
	for i in 30:
		await physics_frame
	var asked := _hands.asked.filter(func(card): return card.depth < 0)
	print("owed: %s" % [asked])
	_t.check("WANTED: a turn still owed is asked for at the last boss of the short run, before the first blow and with time stopped", asked.size() == 1 and asked[0].depth == -2 and asked[0].state == "boss" and asked[0].stopped and asked[0].blows == 0, str(asked))
	_t.check("and the fight goes on", flow.state_name() == "boss" and _game.ctx.boss.active() and not paused)


func _stay_at_the_arches() -> void:
	var flow = _game.flow
	_began = Engine.get_physics_frames()
	_game.screen_key(KEY_P)
	_game.screen_key(KEY_1)
	_game.player.tree.restore_turns(["turn_s_standing", "turn_s_fence", "turn_s_home"])
	_game.run.craft_turns.assign(_game.player.tree.turns)
	flow.enter_stage(LAST, Vector3.ZERO, false)
	await physics_frame
	_hands.shop.armed = not T.plant_active("--plant-shut-arches")
	WonRun.fell(flow.warden)
	await _until(func(): return flow.state_name() == "gates")
	_t.eq("no last turn before the last Warden falls", _hands.asked.filter(func(card): return card.depth == -4).size(), 0)
	for i in roundi(STAYS_S * Engine.physics_ticks_per_second):
		if _hands.asked.any(func(card): return card.depth == -4) or flow.state_name() != "gates":
			break
		_source.hold = {"move": Vector2(0.0, 1.0 if i / roundi(CIRCLE_S * Engine.physics_ticks_per_second) % 2 == 0 else -1.0)}
		await physics_frame
	_source.hold = {}
	_hands.shop.armed = true
	var asked := _hands.asked.filter(func(card): return card.depth < 0)
	_t.check("who stays at the last arches is asked there", asked.size() == 1 and asked[0].depth == -4 and asked[0].state == "gates", str(asked))
	await _roll_out()
	await _until(func(): return flow.state_name() == "boss")
	for i in 30:
		await physics_frame
	_t.eq("and not again behind them", _hands.asked.filter(func(card): return card.depth < 0).size(), 1)
	_t.check("the last fight is on", flow.state_name() == "boss" and _game.ctx.boss.active(), flow.state_name())
