extends SceneTree
# smoke: timeout=60s

# A hull read off a mesh lists each corner once a triangle. The face search runs on a worker thread,
# and one that does not end keeps the game from quitting. Without the repeat removal the spoil heap
# below takes hours, so this test runs into its time limit.
# Planted by hand: drop the repeat removal in SectorCarver.convex_faces_uncached, and the test does not end.

const T := preload("res://tests/support/t.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const HEAP_MODEL := "res://assets/models/world_one/works_conveyor.glb"

var _t := T.new("convex_faces_repeats_test")


func _initialize() -> void:
	_small_solid()
	var model: Node = load(HEAP_MODEL).instantiate()
	var view := model.find_child("HeapSolid", true, false) as MeshInstance3D
	var points: PackedVector3Array = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	model.free()
	var once := {}
	for point in points:
		once[point] = true
	var corners := PackedVector3Array(once.keys())
	_t.check("the heap's list repeats its corners", points.size() > 4 * corners.size(), "%d points, %d corners" % [points.size(), corners.size()])
	var faces: Array = SectorCarver.convex_faces_uncached(points)
	_t.check("the search ends with the faces of the corners alone",
		not faces.is_empty() and var_to_str(faces) == var_to_str(SectorCarver.convex_faces_uncached(corners)), "%d faces" % faces.size())
	var outside := 0.0
	var middle := Vector3.ZERO
	for corner in corners:
		middle += corner / corners.size()
	for face: Array in faces:
		var normal := ((face[1] as Vector3) - (face[0] as Vector3)).cross((face[2] as Vector3) - (face[0] as Vector3)).normalized()
		if normal.dot(middle - (face[0] as Vector3)) > 0.0:
			normal = -normal
		for corner in corners:
			outside = maxf(outside, normal.dot(corner - (face[0] as Vector3)))
	_t.check("the faces enclose every corner", outside < 0.001, "furthest outside %.5f m" % outside)
	quit(_t.verdict())


# A corner of a cube, every corner listed twice: its four faces, written out.
func _small_solid() -> void:
	var o := Vector3.ZERO
	var x := Vector3(2, 0, 0)
	var y := Vector3(0, 2, 0)
	var z := Vector3(0, 0, 2)
	var faces: Array = SectorCarver.convex_faces_uncached(PackedVector3Array([o, x, y, z, o, x, y, z]))
	var expected := [[y, x, o], [o, x, z], [z, y, o], [x, y, z]]
	var same := faces.size() == expected.size()
	for f in mini(faces.size(), expected.size()):
		same = same and (faces[f] as Array).size() == 3
		for c in mini((faces[f] as Array).size(), 3):
			same = same and (faces[f][c] as Vector3).is_equal_approx(expected[f][c])
	_t.check("a small solid with repeats has its four faces", same, str(faces))
