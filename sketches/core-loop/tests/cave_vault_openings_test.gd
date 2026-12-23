extends SceneTree

# The openings in the Sinkhole's roof as the eye finds them from below. A look that leaves an opening just over the
# roof's edge ends on the opening's wall: nothing shows between the two, neither the sky nor the back of the roof.
# And beside the opening the wall stays over the roof: where it came through, the sun drew white splinters on the rock.
# The land over the cave shows its upper side only: a piece that lies upside down hangs in an opening as a pale splinter.
# Planted: the walls lifted off the roof's edge, the walls sunk through the roof, and one piece of land turned over.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")

const PARK := "park_sinkhole"
const TURNS := 120
# A little beside the round angles: a look exactly along the diagonal of the roof's grid can slip between two faces that share it.
const ASIDE := 0.0004
# How far over the roof's edge a look leaves, and how steeply it climbs.
const OVER_M: Array[float] = [0.1, 0.3, 0.6]
const CLIMBS: Array[float] = [0.08, 0.2, 0.45, 0.9]
# How far out the wall of an opening stands at most: this share of the opening and the ragged edge.
const WALL_SHARE := 1.24
const WALL_M := 2.0
const PAST_M := 1.5
const BESIDE_M := 1.0
const LIFT_M := 0.8
const SINK_M := 3.0

var _t := T.new("cave_vault_openings_test")
var _roof := PackedVector3Array()
var _walls := PackedVector3Array()
var _land := PackedVector3Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	var terrain := Terrain.new({"DEFS": Parks.DEFS.filter(func(row: Dictionary) -> bool: return row["map"] == PARK)})
	terrain.build(world)
	terrain.use(1)
	var row: Dictionary = CaveVault.PARKS[PARK]
	var ground := func(at: Vector2) -> float: return terrain.height(at.x, at.y)
	var vault := CaveVault.new(row, terrain.map().park["park_rows"], ground)
	vault.start()
	var parent := Node3D.new()
	while vault.build_next(parent):
		pass
	for view: MeshInstance3D in parent.get_children():
		if String(view.name).begins_with("Vault"):
			_roof.append_array(view.mesh.get_faces())
		elif String(view.name).begins_with("Throat"):
			_walls.append_array(view.mesh.get_faces())
		elif String(view.name).begins_with("Land"):
			_land.append_array(view.mesh.get_faces())
	parent.free()
	_t.check("the roof and the openings' walls are drawn", _roof.size() > 3000 and _walls.size() > 3000, "%d and %d" % [_roof.size() / 3, _walls.size() / 3])
	var slits := _slits(row, vault, ground, _walls)
	for at: Vector2 in slits:
		_t.check("opening at %s: no look passes between roof and wall" % at, slits[at].is_empty(), "%d of %d, first %s" % [slits[at].size(), TURNS * OVER_M.size() * CLIMBS.size(), slits[at].slice(0, 3)])
	var through := _through(row, _walls)
	for at: Vector2 in through:
		_t.check("opening at %s: the wall stays over the roof" % at, through[at][0].is_empty() and through[at][1] > 20, "%d of %d, first %s" % [through[at][0].size(), through[at][1], through[at][0].slice(0, 3)])
	var lifted := _slits(row, vault, ground, _moved(LIFT_M))
	_t.check("planted, walls %.1f m over the roof's edge: every opening has a slit" % LIFT_M, lifted.values().all(func(found: Array) -> bool: return not found.is_empty()))
	var sunk := _through(row, _moved(-SINK_M))
	_t.check("planted, walls sunk by %.0f m: they come through the roof at every opening" % SINK_M, sunk.values().all(func(found: Array) -> bool: return not found[0].is_empty()))
	var turned := _turned(_land)
	_t.check("no piece of the land hangs upside down", _land.size() > 3000 and turned.is_empty(), "%d of %d, first %s" % [turned.size(), _land.size() / 3, turned.slice(0, 6)])
	_t.check("planted, one piece of land turned over: it is found", _turned(PackedVector3Array([_land[0], _land[2], _land[1]])).size() == 1)
	quit(_t.verdict())


# The middles of all pieces that show their front to the cave below.
func _turned(faces: PackedVector3Array) -> Array:
	var found := []
	for k in range(0, faces.size(), 3):
		if (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).y <= 0.0:
			var middle := (faces[k] + faces[k + 1] + faces[k + 2]) / 3.0
			found.append(Vector2(middle.x, middle.z).round())
	return found


func _moved(up: float) -> PackedVector3Array:
	return Transform3D(Basis.IDENTITY, Vector3.UP * up) * _walls


func _mesh(faces: PackedVector3Array) -> TriangleMesh:
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(faces)
	return mesh


# Where a look ends: on the first face turned to it. The back of a face is not drawn, so the look goes on through it.
func _look(mesh: TriangleMesh, faces: PackedVector3Array, from: Vector3, way: Vector3) -> Vector3:
	while true:
		var hit := mesh.intersect_ray(from, way)
		if hit.is_empty():
			break
		var k: int = hit["face_index"] * 3
		if (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).dot(way) < 0.0:
			return hit["position"]
		from = hit["position"] + way * 0.001
	return Vector3.INF


# For every opening the looks from its middle outward that do not end on its wall: where the edge is, how far over it the
# look leaves and how steeply.
func _slits(row: Dictionary, vault: CaveVault, ground: Callable, walls: PackedVector3Array) -> Dictionary:
	var faces := _roof + walls
	var mesh := _mesh(faces)
	var roof := _mesh(_roof)
	var found := {}
	for hole: Dictionary in row["holes"]:
		var open := []
		for turn in TURNS:
			var a := TAU * turn / TURNS + ASIDE
			var out := Vector2.from_angle(a)
			var reach := CaveVault.rim(hole, a)
			var edge: Vector2 = hole["at"] + out * reach
			var low := vault.ceiling(edge.x, edge.y)
			for over: float in OVER_M:
				for climb: float in CLIMBS:
					var way := Vector3(out.x, climb, out.y)
					var ends := _look(mesh, faces, Vector3(edge.x, low + over, edge.y) - way * reach, way.normalized())
					if Vector2(ends.x, ends.z).distance_to(hole["at"]) <= reach * WALL_SHARE + WALL_M:
						continue
					# Where the rock of the wall reaches over the roof's edge, it is the rock that ends the look.
					if low + over < float(ground.call(edge)):
						continue
					# Between two of its points the roof's edge hangs higher or lower. A look with the roof over it left below the edge.
					if roof.intersect_ray(Vector3(edge.x, low + over, edge.y) + way * PAST_M, Vector3.UP).is_empty():
						open.append([edge.round(), over, climb])
		found[hole["at"]] = open
	return found


# For every opening the places beside it where the wall is the lowest thing over the cave though the roof is there too,
# with how far it hangs below the roof, and how many places have both.
func _through(row: Dictionary, walls: PackedVector3Array) -> Dictionary:
	var roof := _mesh(_roof)
	var wall := _mesh(walls)
	var found := {}
	for hole: Dictionary in row["holes"]:
		var low := []
		var both := 0
		var reach := float(hole["r"]) * 1.7
		var steps := int(reach / BESIDE_M)
		for j in range(-steps, steps + 1):
			for i in range(-steps, steps + 1):
				var at := Vector2(i + 0.37, j + 0.41) * BESIDE_M
				var from := Vector3(hole["at"].x + at.x, -300.0, hole["at"].y + at.y)
				var up := wall.intersect_ray(from, Vector3.UP)
				if up.is_empty():
					continue
				var rock := roof.intersect_ray(from, Vector3.UP)
				if rock.is_empty():
					continue
				both += 1
				var under: float = rock["position"].y - up["position"].y
				if under > 0.01:
					low.append([Vector2(from.x, from.z).round(), snappedf(under, 0.1)])
		found[hole["at"]] = [low, both]
	return found
