extends SceneTree

# The net over the hole in front of the Islands' loom, and the planks round that hole.
#   - every ring the net is tied to lies on a plank, and the edge of the net is near enough to be tied to it;
#   - the boards over the corners of the hole end where the deck ends, so nothing that looks like floor lies over air;
#   - the net's edge keeps clear of the planks, and its side at the hinge stays where it is when the net falls.
# Rings in the wrong place and boards pushed out over the hole must be caught.

const T := preload("res://tests/support/t.gd")
const Cloth := preload("res://src/presentation/highdraft_cloth.gd")
const LidNet := preload("res://src/world/lid_net.gd")
const Parks := preload("res://src/core/park_defs.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const Terrain := preload("res://src/world/terrain.gd")

const STAGE := 5
const HOLE := "loom_slot"
const MODELS := "res://assets/models/world_three/%s.glb"
const ON_WOOD_M := 0.04
const TIED_M := 1.15
const HOLDS_M := 0.4
const SPARE_M := 0.05

var _t := T.new("lid_net_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain := Terrain.new(Parks)
	terrain.build(world)
	var ground: Callable = terrain.ground_callable(STAGE)
	var height := func(x: float, z: float) -> float: return (ground.call(x, z, 0.0) as Vector3).y
	var row := {}
	for one: Dictionary in terrain.maps[STAGE - 1].park["park_rows"]:
		if one["id"] == HOLE:
			row = one
	var frame := ParkStamps.frame(row)
	var end: Vector2 = frame["at"] + frame["along"] * float(frame["length"]) * 0.5
	var hinge := Vector3(end.x, height.call(end.x + 20.0, end.y), end.y)
	var net := LidNet.new()
	world.add_child(net)
	net.setup(frame, height, hinge)
	var pieces := Cloth.edge_pieces(row, ground)
	_t.eq("planks along each side and boards over each corner", [pieces["hd_deck_edge"].size(), pieces["hd_deck_corner"].size()], [4, 4])

	var rings: Array[Vector3] = []
	for ring: Transform3D in net.ring_spots():
		rings.append(hinge + ring.origin)
	var off := _off_wood(rings, pieces)
	_t.check("every ring lies on a plank", rings.size() == 44 and off.is_empty(), "%d rings, off: %s" % [rings.size(), off.slice(0, 4)])
	_t.check("rings a hand higher are caught", _off_wood(_moved(rings, Vector3.UP * 0.1), pieces).size() == rings.size())

	var edge := net.outline()
	var loose := 0
	var touching := 0
	for ring in rings:
		loose += 1 if _to_edge(ring - hinge, edge) > TIED_M else 0
		touching += 1 if _to_edge(ring - hinge, edge) < 0.3 else 0
	_t.check("the edge of the net runs past every ring, and not over the planks", loose == 0 and touching == 0, "%d too far, %d too near" % [loose, touching])
	var still := 0
	var fallen := Basis(Vector3(frame["across"].x, 0.0, frame["across"].y), -1.48)
	for p in edge:
		still += 1 if p.distance_to(fallen * p) < 0.1 else 0
	_t.eq("both ends of its side at the hinge stay there when it falls", still, 2)

	var air := _over_air(pieces["hd_deck_corner"], height, 0.0)
	_t.check("the boards over the corners lie on the deck", air == 0, "%d places over air" % air)
	_t.check("boards pushed out by half a metre are caught", _over_air(pieces["hd_deck_corner"], height, 0.5) > 0)
	quit(_t.verdict())


func _moved(at: Array[Vector3], by: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in at:
		out.append(p + by)
	return out


# The rings that touch no board. A board is there where the model has one.
func _off_wood(rings: Array[Vector3], pieces: Dictionary) -> Array[Vector3]:
	var off: Array[Vector3] = []
	for ring in rings:
		var lies := false
		for piece: String in pieces:
			var tops := _tops(piece)
			for at: Transform3D in pieces[piece]:
				var p := at.affine_inverse() * ring
				lies = lies or absf(p.y) < ON_WOOD_M and _on_top(Vector2(p.x, p.z), tops)
		if not lies:
			off.append(ring)
	return off


func _on_top(p: Vector2, tops: PackedVector2Array) -> bool:
	for i in range(0, tops.size(), 3):
		if Geometry2D.point_is_inside_triangle(p, tops[i], tops[i + 1], tops[i + 2]):
			return true
	return false


# The upper faces of a piece's boards, seen from above.
func _tops(piece: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	var source: Node = (load(MODELS % piece) as PackedScene).instantiate()
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var faces := part.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			if absf(faces[i].y) < 0.001 and absf(faces[i + 1].y) < 0.001 and absf(faces[i + 2].y) < 0.001:
				for k in 3:
					out.append(Vector2(faces[i + k].x, faces[i + k].z))
	source.free()
	return out


func _to_edge(p: Vector3, edge: PackedVector3Array) -> float:
	var near := INF
	for i in edge.size():
		near = minf(near, p.distance_to(Geometry3D.get_closest_point_to_segment(p, edge[i], edge[(i + 1) % edge.size()])))
	return near


# Places on the boards that the deck under them would not carry a ball on. `out` pushes them over the hole.
func _over_air(corners: Array, height: Callable, out: float) -> int:
	var air := 0
	var tops := _tops("hd_deck_corner")
	for at: Transform3D in corners:
		for p in tops:
			var spot := at * Vector3(p.x, 0.0, p.y - SPARE_M + out)
			air += 1 if height.call(spot.x, spot.z) < spot.y - HOLDS_M else 0
	return air
