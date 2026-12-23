extends Node
# Round places no pack walks into. They come as far as the edge, wait there, and shoot from there if they can shoot at all.
# Rows as in the crews' own table: "id", "at" Vector2 in map metres, "radius_m".

# Whoever is thrown in or dragged in is brought back to the edge no faster than this.
const OUT_MPS := 20.0

var rows: Array = []


func setup(places: Array) -> void:
	rows = places


func _physics_process(delta: float) -> void:
	for unit: Node3D in get_tree().get_nodes_in_group("enemy"):
		for row: Dictionary in rows:
			var off: Vector2 = Vector2(unit.global_position.x, unit.global_position.z) - row.at
			var inside: float = row.radius_m - off.length()
			if inside > 0.0:
				var out := (off.normalized() if off.length() > 0.01 else Vector2.DOWN) * minf(inside, OUT_MPS * delta)
				unit.global_position += Vector3(out.x, 0.0, out.y)
