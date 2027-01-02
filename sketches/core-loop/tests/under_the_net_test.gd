extends SceneTree
# guards: src/world/contraptions.gd _machine_frame

# In a park with a net the land under it is never ground to look at: there is cloud. So nothing stands down there.
#   - no plant, no litter, no bullwheel, and on the decks no bullwheel where a ball and its camera ride a cable;
#   - a tower that hangs its rope there stands on legs that end under the cloud's lowest top (far_cloud.gdshaderinc);
#   - a rope's machine stands on a deck or not at all;
#   - no butte grows up through the net from the baked land around the square;
#   - a park without a net keeps every plant and gets no such legs.

const T := preload("res://tests/support/t.gd")
const RadioCache := preload("res://src/world/radio_cache.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Flora := preload("res://src/world/flora.gd")
const NearPlants := preload("res://src/world/near_plants.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")
const Terrain := preload("res://src/world/terrain.gd")

const CLOUD_LOWEST_TOP := -54.0
const APRON_SIDE := 2048
const SQUARE_SIDE := 1601

var _t := T.new("under_the_net_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain := Terrain.new(Parks)
	terrain.build(world)
	var netted := 0
	for i in terrain.maps.size():
		var map = terrain.maps[i]
		var stands := Flora.stands_for(map)
		if map.sky_below() == -INF:
			var pit := func(x: float, z: float, _lift: float) -> Vector3: return Vector3(x, -500.0, z)
			_t.check("%s keeps every plant" % map.title, Flora.above(stands, pit, map.sky_below()).size() == stands.size())
			continue
		netted += 1
		_park(terrain, i + 1, map, stands)
	_t.eq("both sky parks are looked at", netted, 2)
	_no_legs_on_ground()
	_t.eq("a cache over the cloud has its aerial down in it, one over land stands on the land",
		[RadioCache.aerial_m(60.0, 0.0, 18.0) >= 60.0 - CLOUD_LOWEST_TOP, RadioCache.aerial_m(60.0, 50.0, 18.0), RadioCache.aerial_m(60.0, 0.0, -INF)], [true, 10.0, 60.0])
	quit(_t.verdict())


func _park(terrain, stage: int, map, stands: Array) -> void:
	var net: float = map.sky_below()
	var ground: Callable = terrain.ground_callable(stage)
	var up := Flora.above(stands, ground, net)
	_t.check("%s has plants on its decks" % map.title, up.size() > 20, "%d of %d" % [up.size(), stands.size()])
	var plants: Node = terrain.geometry_root(stage).get_node("Flora")
	# A batch has no size without a screen, so plants are counted: those in the nearest step of detail, once each.
	var low := INF
	var grown := 0
	for view: GeometryInstance3D in plants.get_children():
		if view is MeshInstance3D:
			low = minf(low, view.get_aabb().position.y)
		elif view is NearPlants:
			@warning_ignore("integer_division")
			grown += (view as NearPlants).plants().size() / NearPlants.STRIDE if String(view.name).ends_with("_0") else 0
		elif view.has_meta("band") and (view.get_meta("band") as Vector3).x == 0.0:
			grown += (view as MultiMeshInstance3D).multimesh.instance_count
	_t.eq("%s: only the plants on its decks grow" % map.title, grown, up.size())
	_t.check("%s: no litter under the net" % map.title, low > net - 3.0 and low < INF, "lowest %.1f m, net %.1f m" % [low, net])
	var stood := Node3D.new()
	root.add_child(stood)
	var scenery := Scenery.build_park(stood, map, null, ground)
	var wheels := scenery.find_child("HdBullwheels", true, false)
	var lowest := INF
	var in_way := []
	var wood := 0
	for wheel: Node in wheels.get_children() if wheels != null else []:
		for part: MeshInstance3D in wheel.find_children("*", "MeshInstance3D", true, false):
			var box := part.global_transform * part.get_aabb()
			lowest = minf(lowest, box.position.y)
			wood += 1
			in_way.append_array(_cables_through(map, box))
	_t.check("%s: no bullwheel under the net" % map.title, lowest > net - 1.0, "lowest %.1f m" % lowest)
	_t.check("%s: a big wheel stands by its cables" % map.title, wood > 0)
	_t.eq("%s: no wheel where a ball and its camera ride a cable" % map.title, in_way, [])
	for pair: Array in [["TramTowers", "TramTrestles"], ["GroundingRods", "RodTrestles"]]:
		var tops := scenery.find_child(pair[0], true, false)
		if tops == null:
			continue
		var hung := _feet(tops).filter(func(foot: Vector3) -> bool: return foot.y < net)
		var legs := scenery.find_child(pair[1], true, false)
		_t.eq("%s: every one of the %s over the cloud has legs" % [map.title, pair[0]], _feet(legs) if legs != null else [], hung)
		if legs != null:
			var foot: float = hung[0].y + legs.multimesh.mesh.get_aabb().position.y
			_t.check("%s: the %s end under the cloud" % [map.title, pair[1]], foot < CLOUD_LOWEST_TOP, "%.1f m" % foot)
	stood.free()
	var works := Contraptions.new()
	root.add_child(works)
	works.setup(map, ground, 14.0, 26.0)
	var framed := 0
	var hung := 0
	for spec: Dictionary in map.contraptions:
		if spec.kind == "cable" and spec.has("finish"):
			framed += int((ground.call(spec.from.x, spec.from.z, 0.0) as Vector3).y >= net)
	for view: Node in works.get_children():
		if String(view.name).begins_with("gauge"):
			hung += int(view.position.y < net)
			framed -= int(view.position.y >= net)
	_t.eq("%s: no rope's machine under the net, one on every deck" % map.title, [hung, framed], [0, 0])
	works.free()
	var ring := FileAccess.open_compressed("res://assets/park/%s/apron.bin" % map.title, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var land := ring.get_buffer((APRON_SIDE * APRON_SIDE - SQUARE_SIDE * SQUARE_SIDE) * 4).to_float32_array()
	var high := -INF
	for y in land:
		high = maxf(high, y)
	_t.check("%s: no butte around the square" % map.title, high < net, "highest %.1f m" % high)


# The cables whose way, run-up and flight off the end included, comes within a metre of the box, seen from above.
func _cables_through(map, box: AABB) -> Array:
	var out := []
	for row: Dictionary in map.park["contraption_rows"]:
		if row["kind"] == "cable":
			var from := Vector3(row["from"][0], box.get_center().y, row["from"][2])
			var to := Vector3(row["to"][0], box.get_center().y, row["to"][2])
			var way := (to - from).normalized() * 40.0
			if box.grow(1.0).intersects_segment(from - way, to + way):
				out.append(row["id"])
	return out


func _feet(view: Node) -> Array:
	return (view.get_meta("placements") as Array[Transform3D]).map(func(at: Transform3D) -> Vector3: return at.origin)


func _no_legs_on_ground() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	Scenery.trestles(holder, "Legs", BoxMesh.new(), [Transform3D.IDENTITY] as Array[Transform3D], Vector2.ONE, -INF)
	_t.eq("a tower where there is no net gets no legs", holder.get_child_count(), 0)
	holder.free()
