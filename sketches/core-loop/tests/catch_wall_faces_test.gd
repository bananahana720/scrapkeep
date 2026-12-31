extends SceneTree
# guards: src/world/catch_wall.gd build
# A curved wall shows the side that the ball meets. Drawn inside out, the player saw through its rounded foot to the
# inside of its back, up to 15 m behind the place where the ball was turned.
# An end that a ball rolls past runs down to a point in the ground (nose_m). Cut square, it stood in the way as a stub.
# PLANT --plant-inside-out -> [great_room_catch: the face looks at the ball]
# PLANT --plant-square-end -> [mouth_wing_west: its end lies in the ground]
const T := preload("res://tests/support/t.gd")
const CatchWall := preload("res://src/world/catch_wall.gd")
const Map := preload("res://src/world/park/park_map.gd")
const Parks := preload("res://src/core/park_defs.gd")
# Places along the wall, as a share of its length.
const LOOKS := [0.3, 0.4, 0.5, 0.6, 0.7]

var t := T.new("catch_wall_faces_test")


func _initialize() -> void:
	var walls := 0
	var noses := 0
	for park: Dictionary in Parks.DEFS:
		var map := Map.new("res://src/world/park/%s.json" % park["map"])
		for row: Dictionary in map.contraptions:
			if row["kind"] == CatchWall.KIND:
				walls += 1
				_look_at_wall(row)
				if row.has("nose_m"):
					noses += 1
					_look_at_end(row)
	var _found := t.check("the parks have curved walls", walls >= 3, "%d" % walls)
	var _ends := t.check("two walls end where a ball rolls past", noses >= 2, "%d" % noses)
	quit(t.verdict())


# On flat ground. The ball comes from the middle of the arc.
func _look_at_wall(row: Dictionary) -> void:
	var wall := CatchWall.new()
	root.add_child(wall)
	wall.build(row, func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z))
	var turn := signf(float(row["turn_deg"]))
	var first := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(float(row["heading_deg"])))
	var radius: float = row["radius"]
	var from: Vector2 = row["from"]
	var middle := Vector3(from.x, 0.0, from.y) + first.rotated(Vector3.UP, PI * 0.5 * turn) * radius
	var view: MeshInstance3D = wall.find_children("*", "MeshInstance3D", true, false)[0]
	var faces := view.mesh.get_faces()
	var id := String(row["id"])
	var looks := 0
	var seen := 0
	for share: float in LOOKS:
		var from_middle := middle + Vector3.UP * float(row["height"]) * 0.4
		var way := -first.rotated(Vector3.UP, PI * 0.5 * turn + deg_to_rad(float(row["turn_deg"])) * share)
		var nearest := INF
		var out := Vector3.ZERO
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(from_middle, way, faces[i], faces[i + 1], faces[i + 2])
			if hit is Vector3 and from_middle.distance_to(hit) < nearest:
				nearest = from_middle.distance_to(hit)
				out = (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i])
		if T.plant_active("--plant-inside-out"):
			out = -out
		seen += int(nearest < INF)
		looks += int(out.dot(way) < 0.0)
	var _face := t.check(id + ": the face looks at the ball", seen == LOOKS.size() and looks == seen, "%d of %d places, met at %d" % [looks, LOOKS.size(), seen])
	wall.free()


# The last piece closes to one point, on flat ground at height 0.
func _look_at_end(row: Dictionary) -> void:
	var spec := row.duplicate()
	if T.plant_active("--plant-square-end"):
		var _gone := spec.erase("nose_m")
	var wall := CatchWall.new()
	root.add_child(wall)
	wall.build(spec, func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z))
	var view: MeshInstance3D = wall.find_children("*", "MeshInstance3D", true, false)[0]
	var faces := view.mesh.get_faces()
	var turn := deg_to_rad(float(row["turn_deg"]))
	var first := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(float(row["heading_deg"])))
	var radius: float = row["radius"]
	var from: Vector2 = row["from"]
	var out := -first.rotated(Vector3.UP, PI * 0.5 * signf(turn))
	var end := Vector3(from.x, 0.0, from.y) - out * radius + out.rotated(Vector3.UP, turn) * radius
	var ahead := first.rotated(Vector3.UP, turn)
	var tip := faces[0]
	for at in faces:
		if (at - end).dot(ahead) > (tip - end).dot(ahead):
			tip = at
	var _low := t.check(String(row["id"]) + ": its end lies in the ground", tip.y < 0.0 and (tip - end).dot(ahead) > 2.0, "%.2f m up, %.1f m past the wall" % [tip.y, (tip - end).dot(ahead)])
	wall.free()
