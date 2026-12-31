extends SceneTree
# guards: src/presentation/dig_scenery.gd _leave_clear build_park _put

# A small place may ask for clear ground around it (clear_m in set_rows). The park's scattered rock is built twice, once
# with the wish and once without:
# (a) no rock lies on the ground that was asked for, and the lamps along the road stand as before, also on it;
# (b) everywhere else each piece lies exactly where it lay without the wish. The pieces are drawn by lot one after the
#     other, so a wish that takes part in the draw makes boulders vanish at the far end of the map.
# PLANT --plant-draw -> [park_sinkhole: and each where it was], [park_sinkhole: as many pieces everywhere else]: the wish takes part in the draw

const T := preload("res://tests/support/t.gd")
const SceneSet := preload("res://src/world/scene_set.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkGraph := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const PARKS := {"park_sinkhole": 4}

var t := T.new("clear_ground_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: String in PARKS:
		var spots := SceneSet.clear_ground(id)
		t.check(id + " has a place that asks for clear ground", not spots.is_empty())
		var there := _pieces(id, spots)
		var before := _pieces(id, [])
		var is_lamp := func(piece: Array) -> bool: return "lamp" in piece[2]
		var is_rock := func(piece: Array) -> bool: return not is_lamp.call(piece)
		t.check(id + ": every lamp stands where it stood", before.any(is_lamp) and there.filter(is_lamp) == before.filter(is_lamp),
				"%d of %d" % [there.filter(is_lamp).size(), before.filter(is_lamp).size()])
		there = there.filter(is_rock)
		before = before.filter(is_rock)
		t.check(id + " is strewn with rock", before.size() > 100, str(before.size()))
		var on_it := func(piece: Array) -> bool:
			return spots.any(func(spot: Dictionary) -> bool: return Vector2(piece[1].origin.x, piece[1].origin.z).distance_to(spot["at"]) < spot["radius"])
		t.eq(id + ": the ground asked for is clear", there.filter(on_it).size(), 0)
		t.check(id + ": without the wish it is not", not before.filter(on_it).is_empty())
		var kept := before.filter(func(piece: Array) -> bool: return not on_it.call(piece))
		t.eq(id + ": as many pieces everywhere else", there.size(), kept.size())
		t.check(id + ": and each where it was", there == kept)
	quit(t.verdict())


func _pieces(id: String, spots: Array) -> Array:
	var map := ParkMap.new("res://src/world/park/%s.json" % id)
	var bake := ParkGraph.load_bake("res://assets/park/" + id)
	var under := PackedFloat32Array()
	under.resize(bake.holes.size())
	var index := 0
	var cell: int = bake.holes.find(1)
	while cell >= 0:
		under[cell] = bake.under[index]
		index += 1
		cell = bake.holes.find(1, cell + 1)
	var holder := Node3D.new()
	root.add_child(holder)
	if T.plant_active("--plant-draw") and not spots.is_empty():
		map.park = map.park.duplicate()
		map.park["smash_rows"] = map.park.get("smash_rows", []) + [{"at": spots.map(func(spot: Dictionary) -> Array: return [spot["at"].x, spot["at"].y])}]
	var scenery := DigScenery.build_park(holder, map, Terrain.park_ground_callable(bake.ground, bake.holes, under), PARKS[id], spots)
	var out := []
	for view in scenery.find_children("*", "MultiMeshInstance3D", true, false):
		for xf: Transform3D in view.get_meta("placements", []):
			out.append([view.multimesh.mesh.get_aabb(), xf, String(view.name).to_lower()])
	holder.free()
	return out
