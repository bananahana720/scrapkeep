extends Node

# What the ending and the ride in the crater are built from, brought in while the last boss still stands,
# so that the win does not stop the game to load it: the far lands, the ground scans, the models. Nothing
# happens in the first seconds of the fight. The loads and the unpacking run off the main thread; a death
# or a new run gives everything back.

const FarLand := preload("res://src/presentation/far_land.gd")
const EndingPlaces := preload("res://src/presentation/ending_places.gd")
const EndingStage := preload("res://src/presentation/ending_stage.gd")
const CraterScenery := preload("res://src/presentation/crater_scenery.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")

const QUIET_S := 20.0

var _game
# Seconds of the last fight so far, below zero outside its quiet start.
var _fought := -1.0
var _bringing := false
var _giving_up := false
var _claims := {}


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


# The files asked for ahead; the far lands have their own list (maps).
static func files() -> Array[String]:
	var wanted := {}
	var grounds: Array[String] = [String(CraterScenery.MAP)]
	for row: Dictionary in EndingPlaces.ROWS.values():
		grounds.append(String(row.surface))
	for ground in grounds:
		for path: String in WorldSurface.files(ground):
			wanted[path] = true
	for row: Dictionary in EndingStage.ROWS.values():
		for piece: Array in row.pieces:
			wanted[EndingStage.MODELS + String(piece[0]) + ".glb"] = true
		for paint: String in row.paint.values():
			for path: String in CampSurfaces.w2_files(EndingStage.W2_PAINTS.get(paint, "")):
				wanted[path] = true
	for path: String in [CraterScenery.VENT, CraterScenery.DEBRIS, CraterScenery.RIM]:
		wanted[path] = true
	var paths: Array[String] = []
	for path: String in wanted:
		if ResourceLoader.exists(path):
			paths.append(path)
	return paths


# How many files are held for the win.
func held() -> int:
	return _claims.size()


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
	FarLand.release_ahead()
	BackgroundLoads.drop_claims(_claims)


func _give_up() -> void:
	_fought = -1.0
	_bringing = false
	_giving_up = true


func _physics_process(delta: float) -> void:
	if _giving_up:
		var lands := FarLand.give_up_ahead()
		_giving_up = not _let_go() or not lands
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
		# The ride and the pictures stand: what they use is theirs now.
		if is_instance_valid(_game.screens.ending_sequence):
			_let_go()


# One map at a time, so that no frame takes more than one of them over.
func _bring() -> void:
	if _claims.is_empty():
		for path in files():
			BackgroundLoads.claim(_claims, path)
	for map in maps():
		if not FarLand.bring_ahead(map):
			return
	_bringing = false


# Ending a load that is under way would hold the main thread, so false until none is.
func _let_go() -> bool:
	for path: String in _claims:
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	BackgroundLoads.drop_claims(_claims)
	return true
