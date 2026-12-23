extends SceneTree

# The Sinkhole's great hole: the drawn rock on its west side, and on the north end of its east side, is solid. The
# park's ground runs on level behind both, so the landmark's own body is all that holds a ball there. It is open only
# where a water tube runs through, and neither the body nor the drawn rock stands in a bore.
# Planted: with the body away, and with a slab across a bore, the same looks find it.

const T := preload("res://tests/support/t.gd")
const WaterTube := preload("res://src/world/water_tube.gd")

const PARK := "res://src/world/park/park_sinkhole.json"
const WALLS := "res://assets/models/park/landmark_sinkhole.glb"
# The walls lean out: x = side * (FOOT_X + LEAN * (y - FLOOR_Y)).
const FOOT_X := 124.0
const LEAN := 0.02
const FLOOR_Y := -100.0
# [side, from z, to z] of the walls with no ground behind them.
const OPEN_BEHIND := [[-1.0, 252.0, 396.0], [1.0, 252.0, 292.0]]
const HEIGHTS := [-99.6, -99.0, -97.0, -94.0, -90.0, -86.0, -80.0, -72.0, -64.0, -56.0, -45.0, -30.0, -15.0, -3.0]
const Z_STEP := 1.0
# The rock's broken edge stands this far off a bore, at the most. A ball is 0.9 m.
const EDGE_M := 1.8
const STATION_M := 0.5
# Shares of the bore's size the looks down a tube run at.
const RADII := [0.0, 0.5, 0.8, 0.97]

var _t := T.new("park_sinkhole_hole_walls_test")


func _initialize() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var tubes: Array[WaterTube.Course] = []
	for row: Dictionary in park["contraption_rows"]:
		if row["kind"] == WaterTube.KIND and row.has("return_m"):
			tubes.append(WaterTube.Course.new(row))
	_t.check("the Warden's tubes are in the map", tubes.size() > 0, str(tubes.size()))
	var places := _places(tubes)

	var at := Vector3(park["landmark"]["at"][0], 0.0, park["landmark"]["at"][1])
	var views: Node3D = (load(WALLS) as PackedScene).instantiate()
	var body := PackedVector3Array()
	for node: CollisionShape3D in views.find_children("*", "CollisionShape3D", true, false):
		body.append_array(Transform3D(Basis.IDENTITY, at) * (_local(node, views) * (node.shape as ConcavePolygonShape3D).get_faces()))
	var drawn := PackedVector3Array()
	for node: MeshInstance3D in views.find_children("*", "MeshInstance3D", true, false):
		drawn.append_array(Transform3D(Basis.IDENTITY, at) * (_local(node, views) * node.mesh.get_faces()))
	views.free()

	for wall: Array in OPEN_BEHIND:
		var side := "west" if wall[0] < 0.0 else "east"
		var found := _ways_through(_mesh(body), wall, places)
		_t.check("the %s wall is solid but for the tubes" % side, found["through"].is_empty(), "%d ways through, the first %s" % [found["through"].size(), found["through"].slice(0, 6)])
		_t.check("the %s wall is open where a tube runs" % side, found["open"] > 0, "%d ways" % found["open"])
		_t.check("PLANTED: with the body away the %s wall is found open" % side, not _ways_through(_mesh(PackedVector3Array()), wall, places)["through"].is_empty())

	var solid := _mesh(body)
	var rock := _mesh(drawn)
	for n in tubes.size():
		var course := tubes[n]
		var stood := _in_bore(solid, course)
		_t.check("tube %d: no body in the bore" % n, stood.is_empty(), "%d places, the first %s" % [stood.size(), stood.slice(0, 4)])
		stood = _in_bore(rock, course)
		_t.check("tube %d: no drawn rock in the bore" % n, stood.is_empty(), "%d places, the first %s" % [stood.size(), stood.slice(0, 4)])
		var slab := _slab(course, course.straight * 0.5)
		_t.check("PLANTED: tube %d, a slab across it is found" % n, not _in_bore(_mesh(slab), course).is_empty())
	quit(_t.verdict())


func _local(node: Node3D, top: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	var up: Node = node
	while up != top:
		out = (up as Node3D).transform * out
		up = up.get_parent()
	return out


static func _mesh(faces: PackedVector3Array) -> TriangleMesh:
	var mesh := TriangleMesh.new()
	if not faces.is_empty():
		mesh.create_from_faces(faces)
	return mesh


# Every station of every tube: {into the station's frame, the bore's half size, its middle's lift}.
func _places(tubes: Array[WaterTube.Course]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for course in tubes:
		for s in _stations(course):
			var turned := course.frame(s) * Transform3D(Basis(Vector3.BACK, course.twist(s)), Vector3.ZERO)
			var middle := course.frame(s) * (Basis(Vector3.BACK, course.twist(s)) * Vector3(0.0, course.lift(s), 0.0))
			out.append({"into": Transform3D(turned.basis, middle).affine_inverse(), "half": course.half(s), "middle": middle})
	return out


static func _stations(course: WaterTube.Course) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var steps := ceili(course.total / STATION_M)
	for j in steps + 1:
		out.append(course.total * j / steps)
	return out


static func _by_a_tube(point: Vector3, places: Array[Dictionary]) -> bool:
	for place in places:
		if point.distance_squared_to(place["middle"]) > 144.0:
			continue
		var local: Vector3 = place["into"] * point
		var size: Vector2 = place["half"] + Vector2(EDGE_M, EDGE_M)
		if absf(local.z) < STATION_M and Vector2(local.x / size.x, local.y / size.y).length_squared() < 1.0:
			return true
	return false


# Level looks from inside the hole out through a wall: {through: [(z, y)] that meet no body and pass no tube, open: ways
# a tube takes}.
func _ways_through(body: TriangleMesh, wall: Array, places: Array[Dictionary]) -> Dictionary:
	var through: Array[Vector2] = []
	var open := 0
	for y: float in HEIGHTS:
		var plane: float = wall[0] * (FOOT_X + LEAN * (y - FLOOR_Y))
		var z: float = wall[1]
		while z <= wall[2]:
			var from := Vector3(plane - wall[0] * 3.0, y, z)
			var to := Vector3(plane + wall[0] * 1.0, y, z)
			if body.get_faces().is_empty() or body.intersect_segment(from, to).is_empty():
				var tube := false
				for k in 9:
					tube = tube or _by_a_tube(from.lerp(to, k / 8.0), places)
				if tube:
					open += 1
				else:
					through.append(Vector2(z, y))
			z += Z_STEP
	return {"through": through, "open": open}


# Where a mesh stands in the bore: looks from station to station down the tube, and round it at each station.
func _in_bore(mesh: TriangleMesh, course: WaterTube.Course) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var last := {}
	for s in _stations(course):
		var rings := {}
		for share: float in RADII:
			rings[share] = course.ring(s, 0.0)
			var middle := Vector3.ZERO
			for point in rings[share]:
				middle += point / rings[share].size()
			for i in rings[share].size():
				rings[share][i] = middle.lerp(rings[share][i], share)
			for i in rings[share].size():
				var pairs := [[rings[share][i], rings[share][(i + 1) % rings[share].size()]]]
				if not last.is_empty():
					pairs.append([last[share][i], rings[share][i]])
				for pair: Array in pairs:
					if pair[0] != pair[1]:
						var hit := mesh.intersect_segment(pair[0], pair[1])
						if not hit.is_empty():
							found.append((hit["position"] as Vector3).snappedf(0.1))
		last = rings
	return found


# A flat slab across the whole bore at s.
static func _slab(course: WaterTube.Course, s: float) -> PackedVector3Array:
	var frame := course.frame(s)
	var half := 20.0
	var a := frame * Vector3(-half, -half, 0.0)
	var b := frame * Vector3(half, -half, 0.0)
	var c := frame * Vector3(half, half, 0.0)
	var d := frame * Vector3(-half, half, 0.0)
	return PackedVector3Array([a, b, c, a, c, d])
