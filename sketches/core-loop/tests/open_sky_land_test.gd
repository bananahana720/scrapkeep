extends SceneTree

# Land under a park's net is sky. Where the park's walls are no models (cliff_skin.gd), the drawn land goes on down below
# the cloud (park_terrain.gd sink_under); every deck and every height the ball rolls on stays, and so does the drawn land
# of a park without a net.

const T := preload("res://tests/support/t.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Parks := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")

const CLOUD_LOWEST_TOP := -54.0

var _t := T.new("open_sky_land_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain := Terrain.new(Parks)
	terrain.build(world)
	for i in terrain.maps.size():
		var map = terrain.maps[i]
		if map.sky_below() > -INF and not CliffSkin.has_bake(map.title):
			_land(map, terrain.ground_callable(i + 1))
	_land_without_a_net(terrain)
	quit(_t.verdict())


func _land(map, ground: Callable) -> void:
	var net: float = map.sky_below()
	var plain := 0
	var moved := 0
	var decks := 0
	for region: Array in ParkTerrain.build_region_maps(map.title, map)["regions"]:
		var heights: PackedFloat32Array = region[1].get_data().to_float32_array()
		for z in range(0, ParkTerrain.REGION_SIZE, 8):
			for x in range(0, ParkTerrain.REGION_SIZE, 8):
				var at := Vector2(region[0] * ParkTerrain.REGION_SIZE) + Vector2(x, z)
				var drawn := heights[z * ParkTerrain.REGION_SIZE + x]
				if maxf(absf(at.x), absf(at.y)) > ParkTerrain.HALF:
					plain += int(drawn > CLOUD_LOWEST_TOP)
					continue
				var rolled: float = (ground.call(at.x, at.y, 0.0) as Vector3).y
				if rolled >= net:
					decks += 1
					moved += int(absf(rolled - drawn) > 0.05)
				elif rolled < 1.0:
					plain += int(drawn > CLOUD_LOWEST_TOP)
	_t.eq("%s: no plain is drawn above the cloud's lowest top" % map.title, plain, 0)
	_t.check("%s: every deck is drawn where it is rolled on" % map.title, decks > 1000 and moved == 0, "%d of %d moved" % [moved, decks])


func _land_without_a_net(terrain) -> void:
	for i in terrain.maps.size():
		var map = terrain.maps[i]
		if map.sky_below() > -INF:
			continue
		var ground: Callable = terrain.ground_callable(i + 1)
		var rolled := INF
		for z in range(-ParkTerrain.HALF, ParkTerrain.HALF, 4):
			for x in range(-ParkTerrain.HALF, ParkTerrain.HALF, 4):
				rolled = minf(rolled, (ground.call(float(x), float(z), 0.0) as Vector3).y)
		var low := INF
		for region: Array in ParkTerrain.build_region_maps(map.title, map)["regions"]:
			low = minf(low, region[4].x)
		_t.check("%s: land without a net is drawn no deeper than it is rolled on" % map.title, low >= rolled - 3.0, "lowest %.1f m, rolled %.1f m" % [low, rolled])
