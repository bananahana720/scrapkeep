extends SceneTree

# The rock under the Crown's decks (tools/far_flank.py, far_land.gd). It hides that no land lies under the net, so:
#   - it stands round every deck and goes down under the cloud's lowest top;
#   - it never comes up through a deck or level with a rim, and keeps close enough above the net for a ball to fall clear;
#   - a piece far off shows its coarse mesh, so a view never draws all of it finely;
#   - it leaves with the decks when an arena borrows the land, and comes back with them;
#   - a park without such rock gets none.

const T := preload("res://tests/support/t.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Terrain := preload("res://src/world/terrain.gd")

const PARK := "park_crown"
const CLOUD_LOWEST_TOP := -54.0
const MOST_DRAWN := 90000
# Of the rock above the net: no higher than this under the nearest rim, and no farther out than this for each metre down.
const UNDER_RIM := 0.6
const CLEAR_SLOPE := 0.6
const CLEAR_M := 7.0
# Ground that differs this much within 2 m is a wall.
const WALL_M := 6.0

var _t := T.new("far_flank_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain := Terrain.new(Parks)
	terrain.build(world)
	var titles: Array = terrain.maps.map(func(map) -> String: return map.title)
	var stage: int = titles.find(PARK) + 1
	var net: float = terrain.maps[stage - 1].sky_below()
	var land := _land(PARK)
	var rock: Node3D = land.get_node("Flank")
	land.show_levels(Vector3(0.0, 100.0, 0.0))
	_shape(rock, terrain.ground_callable(stage), net)
	_levels(land, rock)
	_lent(land, rock)
	_taken_apart(land, rock)
	var other := _land("park_pit")
	_t.check("a park on the ground gets no such rock", not other.has_node("Flank"))
	other.get_parent().free()
	land.get_parent().free()
	quit(_t.verdict())


func _land(park: String) -> Node3D:
	var stood := Node3D.new()
	root.add_child(stood)
	FarLand.stand(stood, park, Environment.new())
	var land: Node3D = stood.get_node(FarLand.NAME)
	land.finish()
	return land


# Decks on a grid of 4 m, so the nearest rim of a point is found among few.
func _shape(rock: Node3D, ground: Callable, net: float) -> void:
	const STEP := 4
	var heights := {}
	for x in range(-400, 401, STEP):
		for z in range(-800, 801, STEP):
			var y := (ground.call(float(x), float(z), 0.0) as Vector3).y
			if y >= net:
				heights[Vector2i(x, z) / STEP] = y
	var low := INF
	var through := PackedStringArray()
	var high := 0
	var wide := 0
	var near := {}
	for view: MeshInstance3D in rock.get_children():
		for own: Vector3 in view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p := view.transform * own
			low = minf(low, p.y)
			var here := Vector2i(roundi(p.x / STEP), roundi(p.z / STEP))
			for i in range(-3, 4):
				for j in range(-3, 4):
					near[here + Vector2i(i, j)] = true
			if p.y <= net:
				continue
			# The last 2 m of a deck are its wall, which falls from the rim. Only level ground is deck here.
			var floors := [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)].map(func(by: Vector2) -> float: return (ground.call(p.x + by.x, p.z + by.y, 0.0) as Vector3).y)
			if floors.max() - floors.min() < WALL_M and floors[0] >= net and p.y > floors[0] - 0.3:
				through.append("%.0v at %.1f m, floor %.1f m" % [p, p.y, floors[0]])
			var off := INF
			var rim := -INF
			for i in range(-12, 13):
				for j in range(-12, 13):
					var spot := here + Vector2i(i, j)
					if heights.has(spot):
						var far := Vector2(spot * STEP).distance_to(Vector2(p.x, p.z))
						if far < off:
							off = far
							rim = heights[spot]
			high += int(p.y > rim - UNDER_RIM and off < INF)
			wide += int(off > CLEAR_M + maxf(rim - p.y, 0.0) * CLEAR_SLOPE)
	_t.check("it goes down under the cloud", low < CLOUD_LOWEST_TOP - 10.0, "%.1f m" % low)
	_t.check("no rock comes up through a deck", through.is_empty(), "; ".join(through.slice(0, 6)))
	_t.check("no rock stands level with a rim", high <= 20, "%d points" % high)
	_t.eq("above the net a ball that rolls off falls clear of it", wide, 0)
	var bare := 0
	for spot: Vector2i in heights:
		var edge := not (heights.has(spot + Vector2i.UP) and heights.has(spot + Vector2i.DOWN) and heights.has(spot + Vector2i.LEFT) and heights.has(spot + Vector2i.RIGHT))
		bare += int(edge and not near.has(spot))
	_t.eq("it stands round every deck", bare, 0)


func _levels(land: Node3D, rock: Node3D) -> void:
	var count := func() -> int:
		var sum := 0
		for view: MeshInstance3D in rock.get_children():
			sum += view.mesh.get_faces().size() / 3
		return sum
	land.show_levels(Vector3(0.0, 200.0, 9000.0))
	var far: int = count.call()
	land.show_levels(Vector3(0.0, 140.0, 470.0))
	var near: int = count.call()
	_t.check("from afar all of it is coarse", far < 20000, "%d triangles" % far)
	_t.check("on the summit only what is near is fine", near > far * 2 and near < MOST_DRAWN, "%d triangles" % near)


# A park the ball has left is freed piece by piece, over many frames.
func _taken_apart(land: Node3D, rock: Node3D) -> void:
	rock.get_child(0).free()
	var last: MeshInstance3D = rock.get_child(-1)
	land.show_levels(Vector3(0.0, 200.0, 9000.0))
	var far := last.mesh
	land.show_levels(last.get_aabb().get_center())
	_t.check("what is left still changes with distance while a park is taken apart", last.mesh != far)


func _lent(land: Node3D, rock: Node3D) -> void:
	var stage := land.get_parent()
	var arena := Node3D.new()
	root.add_child(arena)
	FarLand.lend(stage, arena, PARK, Environment.new())
	_t.check("an arena gets the far land without the rock", land.get_parent() == arena and not rock.visible)
	land.give_back(stage)
	_t.check("the rock comes back with the decks", land.get_parent() == stage and rock.visible)
	arena.free()
