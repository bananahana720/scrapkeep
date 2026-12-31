extends RefCounted

# Finds on worker threads what of a cut the ground leaves lit. On rugged ground that takes one worker
# seconds, so the cells are shared out. The cells come out in the order and shape SectorCarver.carve gives.

const SectorCarver := preload("res://src/combat/sector_carver.gd")
const TerrainFaces := preload("res://src/combat/terrain_faces.gd")

const WORKERS := 8

var shadows: Array = []
# For each cell what is lit of it, null until it is known. Empty until the cells are handed out.
var lit: Array = []

var _origin: Vector3
var _cells: Array
var _hull: Array
var _found: Dictionary
var _cuts: Array = []
var _task := -1
var _group := -1
var _stop := false


# `cuts` are what the ground cuts of it, where that is known already.
func _init(origin: Vector3, cells: Array, hull: Array, found: Dictionary, cuts: Array = []) -> void:
	_origin = origin
	_cells = cells
	_hull = hull
	_found = found
	if not cuts.is_empty():
		_cuts = cuts
		_hand_out()
		return
	_task = WorkerThreadPool.add_task(_find_shadows, true, "rivet full cut")


# Ask once a step: the cells are handed out in here. With `wait` it is true at once.
func done(wait: bool) -> bool:
	if _task >= 0:
		if not wait and not WorkerThreadPool.is_task_completed(_task):
			return false
		var _joined := WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _stop:
			return true
		_hand_out()
	if _group >= 0:
		if not wait and not WorkerThreadPool.is_group_task_completed(_group):
			return false
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
	return true


func lit_cells() -> Array:
	var all: Array = []
	if not _stop and not _found.has("unreadable"):
		for parts: Array in lit:
			all.append_array(parts)
	return all


# Nobody wants it any more. What is under way ends by itself: ask done() until it is.
func stop() -> void:
	_stop = true


func _hand_out() -> void:
	var _sized := lit.resize(_cells.size())
	# Not urgent: urgent work fills every worker, and the engine's own look at what a picture shows would wait for it.
	_group = WorkerThreadPool.add_group_task(_shade_one, _cells.size(), WORKERS, false, "rivet full cut")


func _find_shadows() -> void:
	var faces: Array = _found.get("merged", _found["faces"])
	_cuts = SectorCarver.cuts(_origin, TerrainFaces.merge(faces), _cells, shadows, _hull)


func _shade_one(index: int) -> void:
	if _stop:
		lit[index] = []
		return
	var cell: Dictionary = _cells[index]
	lit[index] = SectorCarver.new().shade_cell(_origin, SectorCarver.cell_cuts(_cuts, cell), [cell])
