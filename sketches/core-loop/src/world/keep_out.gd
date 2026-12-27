extends Node
# Round places no pack walks into. They come as far as the edge, wait there, and shoot from there if they can shoot at all.
# Rows as in the crews' own table: "id", "at" Vector2 in map metres, "radius_m".

# Whoever is thrown in or dragged in is brought back to the edge no faster than this.
const OUT_MPS := 20.0

var rows: Array = []:
	set(value):
		rows = value
		_sync_rows()

var _at: PackedVector2Array = PackedVector2Array()
var _radius: PackedFloat32Array = PackedFloat32Array()
var _radius_sq: PackedFloat32Array = PackedFloat32Array()


func setup(places: Array) -> void:
	rows = places


func _sync_rows() -> void:
	_at.clear()
	_radius.clear()
	_radius_sq.clear()
	for row: Dictionary in rows:
		var r: float = row.radius_m
		if r <= 0.0:
			continue
		_at.append(row.at)
		_radius.append(r)
		_radius_sq.append(r * r)


func _physics_process(delta: float) -> void:
	var count := _at.size()
	if count == 0:
		return
	var max_step := OUT_MPS * delta
	for unit: Node3D in get_tree().get_nodes_in_group(&"enemy"):
		var pos := unit.global_position
		var p2 := Vector2(pos.x, pos.z)
		var moved := false
		for i in count:
			if p2.distance_squared_to(_at[i]) >= _radius_sq[i]:
				continue
			var off := p2 - _at[i]
			var dist := off.length()
			var inside := _radius[i] - dist
			if inside > 0.0:
				var step := minf(inside, max_step)
				p2 += (off / dist if dist > 0.01 else Vector2.DOWN) * step
				moved = true
		if moved:
			unit.global_position = Vector3(p2.x, pos.y, p2.y)
