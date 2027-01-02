extends SceneTree
# guards: src/world/flora.gd perch
# guards: src/world/park/cliff_skin.gd finish

# Rule: the plants on the cliffs of a park built ahead come piece by piece, one drawn cell in a piece at most, and
# the rock counts as hung only when the last of them is there. Whichever way they come, they are the plants that
# hang when nobody can wait. Pieces are counted, not timed.

const NearPlants := preload("res://src/world/near_plants.gd")
const Flora := preload("res://src/world/flora.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const ParkBake := preload("res://tools/park_region_bake.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("cliff_plants_in_pieces_test")
var _hung := 0
# What hung at the moment the skin said that all of it does.
var _told := {}
var _kinds := {}
var _ready_early := false
var _drained := false
var _late := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seen := 0
	for map_id: String in ParkBake.ALL_MAPS:
		if not CliffSkin.has_bake(map_id):
			continue
		var pack: Resource = load("res://assets/park/%s/cliffs.res" % map_id)
		var placed: Dictionary = pack.get_meta(&"plants", {})
		if placed.is_empty():
			continue
		seen += 1
		var place := Node3D.new()
		root.add_child(place)
		var at_once := Flora.perch(place, placed) as Flora
		var whole := _drawn(at_once)
		place.free()
		# Each way a skin can end, in turn.
		await _check_park(map_id, whole, seen % 2 == 1)
		if seen == 1:
			await _check_gap(map_id)
	var _both := _t.check("parks with plants on their cliffs were found", seen >= 2, "%d" % seen)
	quit(_t.verdict())


func _check_park(map_id: String, whole: Dictionary, hurried: bool) -> void:
	var hang_at_once: Dictionary = whole.cells
	var cells := hang_at_once.size()
	var skin := CliffSkin.new()
	root.add_child(skin)
	_hung = 0
	_told = {}
	var _linked := skin.hung.connect(_on_hung.bind(skin))
	skin.start(map_id, true)
	# By hand, so that nothing else moves between the rock's last tile and the look at its plants.
	skin.set_process(false)
	while not skin.has_node(^"Flora") and not skin.is_ready():
		await process_frame
		skin._process(0.0)
	var plants := skin.get_node_or_null(^"Flora") as Flora
	if not _t.check("%s: the rock gets its plants" % map_id, plants != null and cells > 1, "%d cells" % cells):
		skin.free()
		return
	var _ok := _t.eq("%s: none of them hangs in the picture of the last tile" % map_id, plants.get_child_count(), 0)
	_ok = _t.check("%s: the rock is not ready before its plants" % map_id, not skin.is_ready() and _hung == 0, "told %d times" % _hung)
	if hurried:
		_kinds = {}
		_ready_early = false
		_drained = false
		_late = 0
		var _heard := plants.child_entered_tree.connect(_on_cell.bind(plants, skin))
		skin.finish()
		_ok = _t.check("%s: a piece hangs one cell at most" % map_id, _kinds.size() > 1 and _late == 0,
				"%d cells in a piece with another, %d kinds" % [_late, _kinds.size()])
		_ok = _t.check("%s: with some of them there, the rock still waits" % map_id, not _kinds.is_empty() and not _ready_early)
	else:
		skin.set_process(true)
		while not plants.is_done() or not skin.is_ready() or _hung == 0:
			await process_frame
	_ok = _t.check("%s: then it is ready, and says so once" % map_id, skin.is_ready() and _hung == 1, "told %d times" % _hung)
	var told: Dictionary = _told.get("cells", {})
	_ok = _t.check("%s: when it says so, the plants are those that hang at once" % map_id, _told == whole,
			"%d cells, %d hang at once" % [told.size(), cells])
	skin.free()


# The last plant is there, the skin has not looked yet, and the park opens: whoever waits for the rock still hears of it.
func _check_gap(map_id: String) -> void:
	var skin := CliffSkin.new()
	root.add_child(skin)
	_hung = 0
	var _linked := skin.hung.connect(_on_hung.bind(skin))
	skin.start(map_id, true)
	skin.set_process(false)
	while not skin.has_node(^"Flora") and not skin.is_ready():
		await process_frame
		skin._process(0.0)
	(skin.get_node(^"Flora") as Flora).finish()
	var _ok := _t.check("%s: ready is never said before it is told" % map_id, not skin.is_ready() and _hung == 0)
	skin.finish()
	skin.finish()
	_ok = _t.check("%s: a park that opens just then is told once" % map_id, skin.is_ready() and _hung == 1, "told %d times" % _hung)
	skin.free()


func _on_hung(skin: CliffSkin) -> void:
	_hung += 1
	_told = _drawn(skin.get_node(^"Flora") as Flora)


# The first cell of each species and step has all other pieces run before its own goes on. What its own piece still
# hangs after that is one cell too many.
func _on_cell(cell: Node, plants: Flora, skin: CliffSkin) -> void:
	if _drained:
		_late += 1
		return
	var words := String(cell.name).split("_")
	var kind := "_".join(words.slice(0, -2))
	if _kinds.has(kind):
		return
	_kinds[kind] = true
	if _kinds.size() == 1:
		_ready_early = skin.is_ready()
	plants.finish()
	_drained = true


# Each cell by name, with how many plants it holds and how far they spread, and the top of every plant a ball can
# break. A headless renderer forgets where an instance stands.
func _drawn(plants: Flora) -> Dictionary:
	var cells := {}
	for child: Node in plants.get_children():
		var view := child as MultiMeshInstance3D
		if view is NearPlants:
			cells[String(view.name)] = [hash((view as NearPlants).plants()), view.cast_shadow]
			continue
		cells[String(view.name)] = [view.multimesh.instance_count, view.get_meta("band"), view.visibility_range_begin,
				view.visibility_range_end, view.cast_shadow]
	return {"cells": cells, "crowns": plants.crowns()}
