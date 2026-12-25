extends Node

# What the ending and the ride in the crater are built from, brought in while the last boss still stands,
# so that the win does not stop the game to load it: the far lands, the ground scans, the models. Nothing
# happens in the first seconds of the fight. The loads and the unpacking run off the main thread; a death
# or a new run gives everything back. This says when, ending_ahead.gd says what; the title needs none of that, so
# it is read in the last fight only.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AHEAD := "res://src/ui/ending_ahead.gd"

const QUIET_S := 20.0

var _game
# Seconds of the last fight so far, below zero outside its quiet start.
var _fought := -1.0
var _bringing := false
var _giving_up := false
var _claims := {}
var _ahead


func setup(game_ref) -> void:
	_game = game_ref
	name = "EndingPrep"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var events = _game.events
	events.boss_arena_entered.connect(_on_arena_entered)
	events.boss_defeated.connect(_on_boss_defeated)
	events.player_died.connect(_give_up)
	events.stage_entered.connect(_give_up.unbind(2))
	events.run_started.connect(_give_up.unbind(1))


# How many files are held for the win.
func held() -> int:
	return _ahead.held() if _ahead != null else 0


func _on_arena_entered() -> void:
	if _game.flow.ending_due():
		_giving_up = false
		_fought = 0.0


# The boss fell before the quiet start was over: the seconds of the fall are what is left.
func _on_boss_defeated() -> void:
	if _game.flow.ending_due() and _fought >= 0.0:
		_fought = -1.0
		_bringing = true


# Quitting in the last fight: nothing may stay on its way, the engine aborts when it closes mid-load.
func _exit_tree() -> void:
	BackgroundLoads.drop_claims(_claims)
	if _ahead != null:
		_ahead.release()


func _give_up() -> void:
	_fought = -1.0
	_bringing = false
	_giving_up = true


func _physics_process(delta: float) -> void:
	if _giving_up:
		_giving_up = not _let_go()
		return
	if _fought >= 0.0:
		_fought += delta
		if _fought >= QUIET_S:
			_fought = -1.0
			_bringing = true
	# Once the ending is on the screen its lands ask for themselves.
	if _bringing and not is_instance_valid(_game.screens.ending_sequence):
		_bringing = not _bring()
	else:
		_bringing = false
		# The ride and the pictures stand: what they use is theirs now.
		if is_instance_valid(_game.screens.ending_sequence):
			_let_go()


# One step, true once there is nothing left to do.
func _bring() -> bool:
	if _ahead != null:
		return _ahead.bring()
	BackgroundLoads.claim(_claims, AHEAD)
	if BackgroundLoads.status(AHEAD) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	var script := BackgroundLoads.take_claimed(_claims, AHEAD) as Script
	if script == null:
		push_warning("ending_prep: %s did not load, the win loads for itself" % AHEAD)
		return true
	_ahead = script.new()
	return false


func _let_go() -> bool:
	if _claims.has(AHEAD) and BackgroundLoads.status(AHEAD) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	BackgroundLoads.drop_claims(_claims)
	return _ahead == null or _ahead.let_go()
