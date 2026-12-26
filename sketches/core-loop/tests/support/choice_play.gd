extends SceneTree

# Plays through parks for the tests of owed choices: a deck far above the ground, a ball that rolls on it and a player who
# steers, and a note of every card that opens.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const ChoiceWait := preload("res://src/core/choice_wait.gd")
const T := preload("res://tests/support/t.gd")

const SABLE := "pylon_engineer"
const START := Vector3(0.0, 901.5, 0.0)
const PARKS := 6
const RATES := [60, 90, 120]
const COMES_WITHIN_S := 45.0
# Long enough to see that nothing comes: the wait and a little more.
const NOTHING_S := ChoiceWait.STEERED_S + 1.5
const CROSSING := Vector3(0.0, 6.0, 30.0)


class AtOnce extends "res://src/core/choice_wait.gd":
	func due() -> bool:
		return _landed


var _t: T
var _dir := ""
var _game
var _shop
var _source := Intent.Scripted.new()
var _steered := 0.0
var _landed := false
var _opened: Array = []
var _was_open := false
var _speed := 0.0
var _slowed: Array = []
var _cards := 0
var _heard := 0
var _chimes: Array = []


func _open_game(suite: String) -> void:
	_t = T.new(suite)
	_dir = "user://%s/" % suite
	DirAccess.make_dir_recursive_absolute(_dir)
	_clean()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = _dir + "run.json"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.bot_driven = true
	_game.player.source = _source
	_shop = _game.get_node("Workshop")
	_shop.armed = true
	if T.plant_active("--plant-on-landing"):
		_game.flow.choice_wait = AtOnce.new()
	if T.plant_active("--plant-no-ahead"):
		_game.flow.before_ride = Callable()
	_deck()


func _close_game() -> void:
	_game.free()
	_clean()
	DirAccess.remove_absolute(_dir)


func _clean() -> void:
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + file)


func _deck() -> void:
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6000.0, 1.0, 6000.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = START + Vector3.DOWN * 1.5


# One tick of play: counts the steering as a player would, and notes every card that opens.
func _tick() -> void:
	var player = _game.player
	var before: float = player.state.velocity.length()
	await physics_frame
	var open: bool = _shop.pick.is_open()
	var audio = _game.presentation.audio
	for cue in audio.cues_since(_heard):
		if cue[0] == "tree_offered" and cue[2] != "skip":
			_chimes.append(open and not _was_open)
	_heard = audio.cue_log_total
	if open and not _was_open:
		_cards += 1
		_speed = before
		_opened.append({"stage": _game.run.stage, "state": _game.flow.state_name(), "steered": _steered, "depth": _shop.pick.depth, "page": _game.screens.visible})
	_was_open = open
	if not paused and _game.flow.in_stage():
		_landed = _landed or player.state.grounded
		if _landed:
			_steered += 1.0 / Engine.physics_ticks_per_second


func _play(seconds: float, done := Callable()) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if done.is_valid() and done.call():
			return
		await _tick()


# The sound of a choice belongs to its card: once for each, in the tick it opens.
func _sounds_with_the_card() -> void:
	_t.check("each card opens with its sound, and it is heard at no other time", _cards > 0 and _chimes.size() == _cards and not false in _chimes,
		"%d cards, heard %s" % [_cards, _chimes])


func _card_open() -> bool:
	return _shop.pick.is_open()


func _take_card() -> void:
	var held: float = _game.player.state.velocity.length()
	_shop.choose(0)
	_was_open = false
	_steered = 0.0
	if absf(held - _speed) > 1.0:
		_slowed.append("park %d: %.1f, then %.1f" % [_game.run.stage, _speed, held])


# The ball comes down on the deck, rolling, and the player steers.
func _arrive() -> void:
	_steered = 0.0
	_landed = false
	_was_open = _shop.pick.is_open()
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_game.player.reset_to(START)
	_game.player.set_velocity_now(Vector3.FORWARD * 25.0, "test")
	await _tick()


func _new_run(pilot: String) -> void:
	_source.hold = {}
	_opened = []
	_slowed = []
	_game.flow.show_title()
	_game.flow.press_start()
	var at: int = range(_game.flow.classes.size()).filter(func(i): return _game.flow.classes[i].id == pilot).front()
	if not _game.flow.launch_from_title(_game.flow.classes[at]):
		_game.flow.choose_class(at)
	await _tick()
	# A player's run starts with the kit kept from the last one.
	var tree = _game.player.tree
	while tree.pending():
		tree.pick(tree.offered(tree.class_id, tree.next_depth())[0]["id"])
	await _tick()
	_opened = []
	_was_open = false


func _fell_boss() -> void:
	_game.flow.state = _game.flow.BOSS
	_game.events.boss_defeated.emit()


# Out of the park by its own way: the launch, the flight and the arrival in the next.
func _cross() -> void:
	var stage: int = _game.run.stage
	_game.flow.state = _game.flow.GATES
	_game.events.launched.emit(CROSSING)
	await _play(COMES_WITHIN_S, func(): return _game.run.stage != stage)


# The way out of a park: straight on, or over the fallen boss of its world.
func _leave() -> void:
	var stage: int = _game.run.stage
	if not _game.ctx.stages.is_world_last(stage):
		await _cross()
		return
	_game.events.stage_cleared.emit(stage)
	_fell_boss()
	await _play(COMES_WITHIN_S, func(): return _card_open() or _game.run.stage != stage)
	if _card_open():
		_take_card()
		await _play(COMES_WITHIN_S, func(): return _game.run.stage != stage)


func _whole_run(pilot: String, shift: int) -> void:
	await _new_run(pilot)
	var tree = _game.player.tree
	for stage in range(1, PARKS + 1):
		Engine.physics_ticks_per_second = RATES[(shift + stage) % RATES.size()]
		await _arrive()
		var owed: bool = stage % 2 == 0
		await _play(COMES_WITHIN_S if owed else NOTHING_S, _card_open)
		if _card_open():
			_take_card()
			await _play(NOTHING_S, _card_open)
		if stage < PARKS:
			await _leave()
			_t.eq("%s leaves park %d for the next" % [pilot, stage], _game.run.stage, stage + 1)
	var turns: int = CraftTurns.due(pilot, 3)
	var ahead := _opened.filter(func(row): return row["state"] == "victory")
	_t.eq("%s: every turn is chosen where the world was won" % pilot, ahead.map(func(row): return [row["stage"], row["depth"]]),
		range(1, turns + 1).map(func(n): return [n * 2, -n]))
	_t.check("%s: the page of the won world has gone by then" % pilot, ahead.all(func(row): return not row["page"]))
	var there := _opened.filter(func(row): return row["state"] != "victory")
	_t.eq("%s: an upgrade in each second park and no other card" % pilot, there.map(func(row): return row["stage"]), [2, 4, 6])
	_t.check("%s: none before ten seconds of steering" % pilot, there.all(func(row): return row["steered"] >= ChoiceWait.STEERED_S - 0.05),
		str(there.map(func(row): return "park %d: %.2f s" % [row["stage"], row["steered"]])))
	_t.check("%s: no card slows the ball" % pilot, _slowed.is_empty(), str(_slowed))
	_t.check("%s: nothing is owed at the end" % pilot, not tree.pending() and tree.turns.size() == turns, "%s, %d of %d" % [tree.turns, tree.picks.size(), tree.allowed])


# The pilots with turns, every second one from `first` on.
func _runs(suite: String, first: int) -> void:
	await _open_game(suite)
	var usual := Engine.physics_ticks_per_second
	var pilots: Array = CraftTurns.ROWS.keys()
	for i in range(first, pilots.size(), 2):
		await _whole_run(pilots[i], i)
	Engine.physics_ticks_per_second = usual
	_close_game()
