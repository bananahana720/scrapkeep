extends Node

# The ending's far lands, brought in while the last boss still stands, so that the win does not stop
# the game to load them. Nothing happens in the first seconds of the fight. The loads and the unpacking
# run off the main thread; a death or a new run gives everything back.

const FarLand := preload("res://src/presentation/far_land.gd")
const EndingPlaces := preload("res://src/presentation/ending_places.gd")

const QUIET_S := 20.0

var _game
# Seconds of the last fight so far, below zero outside its quiet start.
var _fought := -1.0
var _bringing := false
var _giving_up := false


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


static func maps() -> Array[String]:
	var wanted: Array[String] = []
	for row: Dictionary in EndingPlaces.ROWS.values():
		wanted.append(String(row.far))
	return wanted


func _on_arena_entered() -> void:
	if _game.flow.ending_due():
		_giving_up = false
		_fought = 0.0


# The boss fell before the quiet start was over: the seconds of the fall are what is left.
func _on_boss_defeated() -> void:
	if _game.flow.ending_due() and _fought >= 0.0:
		_fought = -1.0
		_bringing = true


func _give_up() -> void:
	_fought = -1.0
	_bringing = false
	_giving_up = true


func _physics_process(delta: float) -> void:
	if _giving_up:
		_giving_up = not FarLand.give_up_ahead()
		return
	if _fought >= 0.0:
		_fought += delta
		if _fought >= QUIET_S:
			_fought = -1.0
			_bringing = true
	# Once the ending is on the screen its lands ask for themselves.
	if _bringing and not is_instance_valid(_game.screens.ending_sequence):
		_bring()
	else:
		_bringing = false


# One map at a time, so that no frame takes more than one of them over.
func _bring() -> void:
	for map in maps():
		if not FarLand.bring_ahead(map):
			return
	_bringing = false
