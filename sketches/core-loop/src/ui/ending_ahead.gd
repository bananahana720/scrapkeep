extends RefCounted

# What ending_prep.gd does while the last boss still stands: first it loads the far lands, the ground scans and the
# models, then it builds the three pictures from them. It names every script of the ending, so nothing may preload it:
# ending_prep.gd has it read in the background.

const FarLand := preload("res://src/presentation/far_land.gd")
const EndingPlaces := preload("res://src/presentation/ending_places.gd")
const EndingStage := preload("res://src/presentation/ending_stage.gd")
const CraterScenery := preload("res://src/presentation/crater_scenery.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const EndingSequence := preload("res://src/ui/ending_sequence.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
# Scripts the win starts with and nobody has read before, and the one files() itself looks into.
const SCRIPTS: Array[String] = [CampSurfaces.DIG_SCENERY, "res://src/world/victory_lap.gd", "res://src/world/old_hole.gd", EndingSequence.QUIET_GUN_PATH]

var _wanted: Array[String] = []
var _claims := {}
var _sequence: EndingSequence
var _set_out := false
var _listed := false
var _reading := -1
var _marks := {}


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
	for model in EndingStage.BUILT:
		wanted[EndingStage.MODELS + model + ".glb"] = true
	for path: String in EndingPlaces.shaders() + CraterScenery.shaders() + EndingPlaces.files() + CraterScenery.files() + SCRIPTS:
		wanted[path] = true
	# The far lands' own list.
	for map in maps():
		for path: String in FarLand.files(map):
			wanted.erase(path)
	var paths: Array[String] = []
	paths.assign(wanted.keys())
	return paths


# How many files are held for the win.
func held() -> int:
	return _claims.size()


# One step, true once the pictures stand.
func step(game) -> bool:
	if _sequence == null:
		if _bring():
			_sequence = EndingSequence.new()
			game.screens.add_child(_sequence)
			_sequence.set_out(game)
		return false
	_set_out = _set_out or _sequence.set_out_step()
	return _set_out


func is_set_out() -> bool:
	return _set_out


# The ending as far as it stands, still the last fight's.
func sequence() -> EndingSequence:
	return _sequence


# One file or one map at a time, so that no frame takes more than one of them over. The list reads a long script,
# so that one comes first.
func _bring() -> bool:
	if not _listed:
		if _claims.is_empty():
			BackgroundLoads.claim(_claims, CampSurfaces.DIG_SCENERY)
		elif not _is_coming(CampSurfaces.DIG_SCENERY):
			_wanted = files()
			_listed = true
		return false
	if not _wanted.is_empty():
		BackgroundLoads.claim(_claims, _wanted.pop_back())
		return false
	for map in maps():
		if not FarLand.bring_ahead(map):
			return false
	for place: String in EndingPlaces.ROWS:
		if not EndingPlaces.bring_ahead(place):
			return false
	if _claims.keys().any(_is_coming):
		return false
	if _reading < 0:
		_reading = WorkerThreadPool.add_task(_read.bind(_shaders(), _marks), false, "ending shaders and credits")
	if not WorkerThreadPool.is_task_completed(_reading):
		return false
	MusicCredit.know(_marks)
	return true


# They are in hand, so load() only looks them up.
static func _shaders() -> Array[Resource]:
	var found: Array[Resource] = []
	for path: String in EndingPlaces.shaders() + CraterScenery.shaders():
		found.append(load(path))
	return found


# A shader is read when it is first asked for its id, and one of these takes up to 20 ms. The music's manifests
# are 150 small files, and the disk may keep the game waiting for any of them.
static func _read(shaders: Array[Resource], marks: Dictionary) -> void:
	for each in shaders:
		if each is Shader:
			each.get_rid()
	MusicCredit.read_all(marks)


func _end_reading() -> void:
	if _reading >= 0:
		WorkerThreadPool.wait_for_task_completion(_reading)
		_reading = -1


func _is_coming(path: String) -> bool:
	return BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS


func take_sequence() -> EndingSequence:
	var taken := _sequence
	_sequence = null
	_set_out = false
	return taken


# Gives back what nobody took. Ending a load that is under way would hold the main thread, so false until none is.
func let_go() -> bool:
	_wanted.clear()
	_listed = false
	if _sequence != null:
		# Freed over many frames: it is a whole park's worth of nodes.
		StageReaper.take(_sequence.get_parent(), [take_sequence()])
	var given := FarLand.give_up_ahead()
	given = EndingPlaces.give_up_ahead() and given
	if _claims.keys().any(_is_coming):
		return false
	if _reading >= 0 and not WorkerThreadPool.is_task_completed(_reading):
		return false
	_end_reading()
	BackgroundLoads.drop_claims(_claims)
	return given


# The same, waiting for what is under way: for leaving the game.
func release() -> void:
	FarLand.release_ahead()
	EndingPlaces.release_ahead()
	_end_reading()
	BackgroundLoads.drop_claims(_claims)
