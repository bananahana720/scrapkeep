extends SceneTree

# Kit models laid along the ground (kit_dressing.gd): the length from one point to the other, the face to the right
# of that way, the top leaning back; and the Dam's lining lies on its wall, neither buried nor a metre off it.

const KitDressing := preload("res://src/world/kit_dressing.gd")
const GraphTool := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")

const HIGH_M := 8.0
const OFF_WALL_M := 1.2
const BURIED_M := 0.15

var t := preload("res://tests/support/t.gd").new("kit_dressing_test")


class Slope:
	func height(_x: float, z: float) -> float:
		return z * 0.1


class Baked:
	var grid: PackedFloat32Array

	func height(x: float, z: float) -> float:
		return Terrain.grid_height(grid, x, z)


func _initialize() -> void:
	var laid := KitDressing.place({"from": [5, 0], "to": [5, -40], "lean_deg": 20.0}, Slope.new())
	t.check("it runs along the ground", (laid * Vector3(-20, 0, 0)).distance_to(Vector3(5, 0, 0)) < 0.15 and (laid * Vector3(20, 0, 0)).distance_to(Vector3(5, -4, -40)) < 0.15)
	t.check("its face looks to the right of its way", (laid.basis * Vector3.FORWARD).x < -0.9, str(laid.basis * Vector3.FORWARD))
	t.check("its top leans back", (laid * Vector3(0, HIGH_M, 0)).x > 5.0 + 2.0)
	t.check("and is no mirror image", laid.basis.determinant() > 0.99)
	var ground := Baked.new()
	ground.grid = GraphTool.load_bake("res://assets/park/park_dam")["ground"]
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	for row in KitDressing.rows_in(park):
		var slab := KitDressing.place(row, ground)
		var least := INF
		var most := -INF
		for along in range(-20, 21, 4):
			for up in range(1, int(HIGH_M)):
				var at: Vector3 = slab * Vector3(along, up, 0)
				var x := at.x
				while ground.height(x, at.z) < at.y and x < at.x + 6.0:
					x += 0.05
				if x == at.x:
					while ground.height(x, at.z) > at.y:
						x -= 0.05
				least = minf(least, x - at.x)
				most = maxf(most, x - at.x)
		t.check("%s lies on its wall" % row.id, least > -BURIED_M and most < OFF_WALL_M, "%.2f to %.2f m before it" % [least, most])
	quit(t.verdict())
