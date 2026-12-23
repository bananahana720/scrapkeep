extends SceneTree

const Clear := preload("res://tools/flora_clear.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const Rows := preload("res://src/world/flora_rows.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const Scenery := preload("res://src/presentation/spillway_scenery.gd")
const TreeRoom := preload("res://src/presentation/tree_room.gd")
const T := preload("res://tests/support/t.gd")

# No trunk or crown within reach of a low trough, and nothing at all in front of a start.

var _t := T.new("flora_clearance_test")


func _initialize() -> void:
	(func() -> void:
		for map: String in Clear.MAPS:
			var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Clear.LAYOUT % map))
			var troughs := Clear.bands(layout, ParkProps.world_for(map)["ground"])
			var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(Rows.STANDS_FILE % map))
			var bad := Clear.blocked(map, layout, troughs, stands)
			var shown := Array(bad.slice(0, 4)).map(func(i: int) -> Array: return stands[i])
			_t.check("%s: no plant stands where a ball rides or looks ahead" % map, bad.is_empty(), "%d, such as %s" % [bad.size(), shown])
			# Planted: a tree under the first low stretch of trough and grass at the start are both caught.
			var spawn: Array = layout.spawn.at
			var planted := [["bunchgrass", spawn[0], spawn[1], 0.0, 1.0]]
			if not troughs.is_empty():
				planted.append(["juniper", troughs[0][0].x, troughs[0][0].y, 0.0, 1.0])
				planted.append(["bunchgrass", troughs[0][0].x, troughs[0][0].y, 0.0, 1.0])
			var caught := Clear.blocked(map, layout, troughs, planted)
			_t.check("%s: a planted tree under a trough and grass at the start are caught, grass under a trough is not" % map,
					caught.has(0) and (troughs.is_empty() or (caught.has(1) and (not caught.has(2) or troughs[0][0].distance_to(Vector2(spawn[0], spawn[1])) < Clear.AHEAD_M))))
			_cottonwoods(map, layout)
		quit(_t.verdict())).call_deferred()


# The scenery's cottonwoods are not in flora.json; they keep a room of their own.
func _cottonwoods(map: String, layout: Dictionary) -> void:
	var world := ParkProps.world_for(map)
	var ground: Callable = world["ground"]
	var height := func(x: float, z: float) -> float: return (ground.call(x, z, 0.0) as Vector3).y
	var room := TreeRoom.of(layout, height)
	var tally := {}
	var trees := Scenery.park_trees(ParkSites.new(world["map"], ground, int(world["stage"])), world["map"], tally)
	print("%s cottonwoods: %d planned, %d moved for room, %d left out, %d stand" % [
		map, tally.planned, tally.moved, tally.dropped, trees.size()])
	var bad := trees.filter(func(tree: Dictionary) -> bool:
		var reach := Scenery.tree_reach(tree.size)
		return TreeRoom.crowds(room, tree.foot, reach.x, reach.y))
	_t.check("%s: no cottonwood crown comes near a trough, a ride or the start" % map, bad.is_empty() and not trees.is_empty(),
			"%d of %d, such as %s" % [bad.size(), trees.size(), bad.slice(0, 3)])
	var reach := Scenery.tree_reach(1.0)
	var spawn: Array = layout.spawn.at
	var on_a_ride: Dictionary = room.rides[0]
	var planted := [Vector3(spawn[0], height.call(spawn[0], spawn[1]), spawn[1]),
		Vector3(on_a_ride.at[0], height.call(on_a_ride.at[0], on_a_ride.at[1]), on_a_ride.at[1])]
	if not room.walls.is_empty():
		var wall: Vector3 = room.walls[0][0]
		planted.append(Vector3(wall.x + float(room.walls[0][1]) + 2.0, wall.y - 5.0, wall.z))
	_t.check("%s: a planted cottonwood at the start, on a ride or 2 m off a trough's wall is caught" % map,
			planted.all(func(foot: Vector3) -> bool: return TreeRoom.crowds(room, foot, reach.x, reach.y)))
