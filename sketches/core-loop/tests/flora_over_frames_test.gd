extends SceneTree

# A park ahead of the player gets its plants over several frames.
#   - finished, they are the plants that one build of the whole park gives, in every park;
#   - a park the player enters is planted to the end before use() returns;
#   - a park left, or a game closed, in the middle of the work raises no script error.

const T := preload("res://tests/support/t.gd")
const Flora := preload("res://src/world/flora.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Terrain := preload("res://src/world/terrain.gd")

const FRAMES_MAX := 20000

var _t := T.new("flora_over_frames_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain = Terrain.new(Parks)
	terrain.build(world)
	for stage in range(2, terrain.maps.size() + 1):
		terrain.use(stage - 1)
		await _ahead(terrain, stage)
		var map = terrain.maps[stage - 1]
		var ahead := _plants_of(terrain, stage)
		if not _t.check("%s has its plants' holder" % map.title, ahead != null):
			continue
		if stage % 2 == 0:
			_t.check("%s: its plants come by themselves" % map.title, await _until(ahead.planted), "within %d frames" % FRAMES_MAX)
		else:
			terrain.use(stage)
			_t.check("%s: entered at once, all its plants stand" % map.title, ahead.planted())
		var whole := Node3D.new()
		world.add_child(whole)
		var reference := Flora.build(whole, Flora.stands_for(map), terrain.ground_callable(stage), map.sky_below())
		var want := _listed(reference)
		var got := _listed(ahead)
		_t.check("%s: a list of plants to compare" % map.title, want.size() > 20, "%d lines" % want.size())
		_t.check("%s: the same plants at the same places" % map.title, got == want, _first_difference(got, want))
		whole.free()

	# The gate, on a park with thousands of plants.
	terrain.use(1)
	await _ahead(terrain, 2)
	var flume := _plants_of(terrain, 2)
	_t.check("the park ahead is still being planted when its ground is ready", not flume.planted())
	terrain.use(2)
	_t.check("the gate opens on a park that is planted to the end", flume.planted())

	# Left in the middle of the work.
	terrain.use(1)
	terrain.use(3)		# lets park 2 go
	terrain.use(1)
	await _ahead(terrain, 2)
	flume = _plants_of(terrain, 2)
	await process_frame
	_t.check("park 2 is half planted", not flume.planted())
	terrain.use(3)
	for n in 120:
		await process_frame
	_t.check("the park left is gone", not is_instance_valid(flume))

	# Closed in the middle of the work: nothing is awaited after this.
	terrain.use(1)
	await _ahead(terrain, 2)
	_t.check("the game closes on a half planted park", not _plants_of(terrain, 2).planted())
	quit(_t.verdict())


func _ahead(terrain, stage: int) -> void:
	terrain.prepare(stage)
	await _until(terrain.is_ready.bind(stage))


func _until(done: Callable) -> bool:
	for n in FRAMES_MAX:
		if done.call():
			return true
		await process_frame
	return done.call()


func _plants_of(terrain, stage: int) -> Node3D:
	return terrain.geometry_root(stage).get_node_or_null("Flora")


# Sorted text: each plant with its whole transform, each draw with its count, each litter mesh by its corners.
func _listed(plants: Node3D) -> PackedStringArray:
	var lines := PackedStringArray()
	var feet: Dictionary = plants.feet()
	for species: String in feet:
		for xf: Transform3D in feet[species]:
			lines.append("%s %s" % [species, var_to_str(xf)])
	for view in plants.get_children():
		if view is MultiMeshInstance3D:
			lines.append("%s draws %d" % [view.name, view.multimesh.instance_count])
		elif view is MeshInstance3D:
			var corners: PackedVector3Array = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			lines.append("%s %s" % [view.name, corners.to_byte_array().hex_encode().md5_text()])
	lines.sort()
	return lines


func _first_difference(got: PackedStringArray, want: PackedStringArray) -> String:
	for i in mini(got.size(), want.size()):
		if got[i] != want[i]:
			return "line %d: %s, want %s" % [i, got[i], want[i]]
	return "%d lines, want %d" % [got.size(), want.size()]
