extends RefCounted

# The loading that ending_prep.gd does while the last boss still stands: the far lands, the ground scans, the models.
# It names every script of the ending, so nothing may preload it: ending_prep.gd has it read in the background.

const FarLand := preload("res://src/presentation/far_land.gd")
const EndingPlaces := preload("res://src/presentation/ending_places.gd")
const EndingStage := preload("res://src/presentation/ending_stage.gd")
const CraterScenery := preload("res://src/presentation/crater_scenery.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")

var _claims := {}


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


# One step, true once everything is in hand. One map at a time, so that no frame takes more than one of them over.
func bring() -> bool:
	if _claims.is_empty():
		for path in files():
			BackgroundLoads.claim(_claims, path)
	for map in maps():
		if not FarLand.bring_ahead(map):
			return false
	return true


# Gives back what nobody took. Ending a load that is under way would hold the main thread, so false until none is.
func let_go() -> bool:
	var lands := FarLand.give_up_ahead()
	for path: String in _claims:
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	BackgroundLoads.drop_claims(_claims)
	return lands


# The same, waiting for what is under way: for leaving the game.
func release() -> void:
	FarLand.release_ahead()
	BackgroundLoads.drop_claims(_claims)
