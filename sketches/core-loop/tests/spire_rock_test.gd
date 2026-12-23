extends SceneTree
# The rock of the Crown's spire: the fight runs round its foot, and in the end it breaks into the parts it is made of.
#   room    what stands is inside the walls a ball meets and fills them at its height; outside lies only flat stone
#   break   foot and halves meet at the cut without a gap, and each has a closed end there
#   crack   the seam runs up the whole height, told by its own second texture axis, sunk between two lips of rock
#           and never behind a face; it does not glow by itself
#   levels  the coarse shapes are the same needle

const T := preload("res://tests/support/t.gd")

const FOLDER := "res://assets/models/park/landmark_spire"
const CUT := 38.0
const TOP := 330.0
const ParkGraphTool := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const PLACE := Vector3(0.0, 128.0, 470.0)
# A ball meets twelve upright walls; their corners stand this far out.
const WALL_M := 15.0
const WALLS := 12
const HAND_M := 0.22
const GAP_M := 0.9
const PLATES_M := 36.0
const LIP_M := 1.6
# The shard stands some metres before the torn face, that is no cover.
const FACE_M := 4.0
const FIGHT_TOP := 60.0
const FREE_M := 28.0
# The rock is 400 m2 across at the cut.
const LID_M2 := 380.0

var _t := T.new("spire_rock_test")
var _bake := ParkGraphTool.load_bake("res://assets/park/park_crown")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var spire: Node3D = (load(FOLDER + ".glb") as PackedScene).instantiate()
	root.add_child(spire)
	var foot := _faces(spire, "landmark_spire_foot")
	var left := _faces(spire, "landmark_spire_left")
	var right := _faces(spire, "landmark_spire_right")
	var rock := _rock_faces(spire, "landmark_spire_foot") + _rock_faces(spire, "landmark_spire_left") + _rock_faces(spire, "landmark_spire_right")
	_room(foot + left + right, rock)
	_walls(spire, foot + left + right)
	_plates()
	_t.check("the foot ends in a lid", _lid(foot) > LID_M2, "%.0f m2" % _lid(foot))
	_t.check("the halves end in lids", -_lid(left) - _lid(right) > LID_M2, "%.0f m2" % (-_lid(left) - _lid(right)))
	_t.eq("the parts meet at the cut", _missing(_rim(left + right), _rim(foot)), 0)
	_crack(spire)
	_sunk(spire, foot + left + right)
	for level: String in ["_mid", "_far"]:
		var coarse: Node3D = (load(FOLDER + level + ".glb") as PackedScene).instantiate()
		root.add_child(coarse)
		var far := _box(_faces(coarse, "landmark_spire" + level))
		var near := _box(rock)
		_t.check("%s: the same needle from afar" % level, far.position.distance_to(near.position) < 3.0 and far.end.distance_to(near.end) < 4.0, "%s, %s" % [far, near])
		coarse.free()
	spire.free()
	quit(_t.verdict())


func _faces(spire: Node3D, named: String) -> PackedVector3Array:
	var view := spire.find_child(named, true, false) as MeshInstance3D
	return view.global_transform * view.mesh.get_faces()


func _rock_faces(spire: Node3D, named: String) -> PackedVector3Array:
	var view := spire.find_child(named, true, false) as MeshInstance3D
	var out := PackedVector3Array()
	for s in view.mesh.get_surface_count():
		var mat := view.mesh.surface_get_material(s)
		if mat != null and mat.resource_name == "elastomer":
			var verts: PackedVector3Array = view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = view.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			for i in idx:
				out.append(view.global_transform * verts[i])
	return out


func _room(points: PackedVector3Array, rock: PackedVector3Array) -> void:
	var out := -INF
	var above := 0.0
	for p in points:
		if p.y > FIGHT_TOP:
			above = maxf(above, Vector2(p.x, p.z).length())
		elif p.y > HAND_M + _ground(p):
			out = maxf(out, _past_wall(p))
	_t.check("what stands is inside the walls", out <= 0.0, "%.2f m outside" % out)
	_t.check("nothing hangs out over the fight too far", above <= FREE_M, "%.2f m" % above)
	_t.check("it stands to its full height", absf(_box(rock).end.y - TOP) < 3.0, "%.1f m" % _box(rock).end.y)


# How far a point stands outside the walls, less than nothing inside.
func _past_wall(p: Vector3) -> float:
	var most := -INF
	for k in WALLS:
		var a := TAU * (k + 0.5) / WALLS
		most = maxf(most, p.x * sin(a) + p.z * cos(a) - WALL_M * cos(PI / WALLS))
	return most


func _ground(p: Vector3) -> float:
	return Terrain.grid_height(_bake["ground"], PLACE.x + p.x, PLACE.z + p.z, _bake["holes"], _bake["under"]) - PLACE.y


# Where a ball rolls against the foot it touches stone, not air: the rock comes close to its walls all round.
func _walls(spire: Node3D, points: PackedVector3Array) -> void:
	var solid := (spire.find_children("*-col*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_faces()
	var off := 0.0
	for p in solid:
		if p.y > -1.0 and p.y < FIGHT_TOP + 0.1:
			off = maxf(off, absf(Vector2(p.x, p.z).length() - WALL_M))
	_t.check("the walls stand where they stood", off < 0.01, "%.3f m off" % off)
	var rock := _mesh(points)
	var worst := 0.0
	for k in 90:
		var way := Vector3(sin(TAU * k / 90.0), 0.0, cos(TAU * k / 90.0))
		# The crack itself opens to the front and the back.
		if absf(way.x) < 0.1:
			continue
		var hit := rock.intersect_ray(way * 20.0 + Vector3.UP * 0.9, -way)
		worst = maxf(worst, INF if hit.is_empty() else -_past_wall(hit.position))
	_t.check("no wall of air at the foot", worst < GAP_M, "%.2f m" % worst)


func _plates() -> void:
	var shell: Node3D = (load(FOLDER + "_detail1.glb") as PackedScene).instantiate()
	root.add_child(shell)
	var stone := _faces(shell, "landmark_spire_detail1")
	shell.free()
	var high := -INF
	var low := INF
	var far := 0.0
	var in_wall := 0
	for p in stone:
		high = maxf(high, p.y - _ground(p))
		low = minf(low, p.y - _ground(p))
		far = maxf(far, Vector2(p.x, p.z).length())
		in_wall += int(_past_wall(p) < 0.0)
	_t.check("flat stone lies in the ground, a hand high at most", high > 0.02 and high < HAND_M and low < 0.0, "top %.2f, under %.2f" % [high, low])
	_t.check("and only near the foot, outside the rock", far < PLATES_M and in_wall * 50 < stone.size(), "%.1f m, %d inside" % [far, in_wall])


func _mesh(points: PackedVector3Array) -> TriangleMesh:
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(points)
	return mesh


func _near(hit: Dictionary, from: Vector3, most: float) -> bool:
	return not hit.is_empty() and (hit.position as Vector3).distance_to(from) <= most


# Each piece of the strip is open to the outside straight ahead and has rock standing up on both sides of it.
func _sunk(spire: Node3D, points: PackedVector3Array) -> void:
	var view := spire.find_child("landmark_spire_crack", true, false) as MeshInstance3D
	var rows := view.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var out: PackedVector3Array = rows[Mesh.ARRAY_NORMAL]
	var rock := _mesh(points)
	var hidden := 0
	var bare := 0
	var count := 0
	for i in range(0, at.size() - 1, 2):
		var mid := (at[i] + at[i + 1]) * 0.5
		var side := (at[i + 1] - at[i]).normalized()
		count += 1
		hidden += int(_near(rock.intersect_ray(mid + out[i] * 0.02, out[i]), mid, FACE_M))
		for way: Vector3 in [side, -side]:
			bare += int(not _near(rock.intersect_ray(mid + out[i] * 0.05, way), mid, LIP_M))
	_t.check("the crack is never behind a face", hidden * 20 <= count, "%d of %d" % [hidden, count])
	_t.check("the crack lies between two lips of rock", bare * 20 <= count, "%d of %d" % [bare, count * 2])
	var glass := view.mesh.surface_get_material(0) as BaseMaterial3D
	_t.check("the crack is dark by itself", not glass.emission_enabled or glass.emission.get_luminance() < 0.01)


# Level faces at the cut, up counts plus and down counts minus.
func _lid(points: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(0, points.size(), 3):
		if absf(points[i].y - CUT) + absf(points[i + 1].y - CUT) + absf(points[i + 2].y - CUT) < 0.01:
			sum -= (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).y * 0.5
	return sum


# Where the outside passes through the cut.
func _rim(points: PackedVector3Array) -> Dictionary:
	var out := {}
	for i in range(0, points.size(), 3):
		var level := [points[i], points[i + 1], points[i + 2]].filter(func(p: Vector3) -> bool: return absf(p.y - CUT) < 0.005)
		if level.size() < 3:
			for p: Vector3 in level:
				out[Vector2i(roundi(p.x * 20.0), roundi(p.z * 20.0))] = true
	return out


func _missing(ours: Dictionary, theirs: Dictionary) -> int:
	var count := 0
	for spot: Vector2i in ours:
		var met := false
		for i in range(-1, 2):
			for j in range(-1, 2):
				met = met or theirs.has(spot + Vector2i(i, j))
		count += int(not met)
	return count + int(ours.is_empty())


func _crack(spire: Node3D) -> void:
	var view := spire.find_child("landmark_spire_crack", true, false) as MeshInstance3D
	var rows := view.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var along: PackedVector2Array = rows[Mesh.ARRAY_TEX_UV]
	var off := 0.0
	for i in points.size():
		off = maxf(off, absf(along[i].y - (1.0 - points[i].y / TOP)))
	_t.check("the crack counts its height down, 1 on the ground and 0 at the tip", off < 0.01, "%.3f off" % off)
	var box := _box(points)
	_t.check("the crack runs from the foot to the tip", box.position.y < 3.0 and box.end.y > TOP - 25.0, "%s" % box)


func _box(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	return box
