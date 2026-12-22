extends SceneTree
# The rock of the Crown's spire: the fight runs round its foot, and in the end it breaks into the parts it is made of.
#   room    nothing stands out farther than the ball, the camera and the Warden leave free
#   break   foot and halves meet at the cut without a gap, and each has a closed end there
#   crack   the dark seam runs up the whole height, told by its own second texture axis
#   levels  the coarse shapes are the same needle

const T := preload("res://tests/support/t.gd")

const FOLDER := "res://assets/models/park/landmark_spire"
const CUT := 38.0
const TOP := 330.0
const FOOT_M := 17.0
const SHAFT_M := 15.0
const RUBBLE_TOP := 6.0
const FIGHT_TOP := 60.0
const FREE_M := 28.0
# The rock is 400 m2 across at the cut.
const LID_M2 := 380.0

var _t := T.new("spire_rock_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var spire: Node3D = (load(FOLDER + ".glb") as PackedScene).instantiate()
	root.add_child(spire)
	var foot := _faces(spire, "landmark_spire_foot")
	var left := _faces(spire, "landmark_spire_left")
	var right := _faces(spire, "landmark_spire_right")
	_room(foot + left + right)
	_t.check("the foot ends in a lid", _lid(foot) > LID_M2, "%.0f m2" % _lid(foot))
	_t.check("the halves end in lids", -_lid(left) - _lid(right) > LID_M2, "%.0f m2" % (-_lid(left) - _lid(right)))
	_t.eq("the parts meet at the cut", _missing(_rim(left + right), _rim(foot)), 0)
	_crack(spire)
	for level: String in ["_mid", "_far"]:
		var coarse: Node3D = (load(FOLDER + level + ".glb") as PackedScene).instantiate()
		root.add_child(coarse)
		var far := _box(_faces(coarse, "landmark_spire" + level))
		var near := _box(foot + left + right)
		_t.check("%s: the same needle from afar" % level, far.position.distance_to(near.position) < 3.0 and far.end.distance_to(near.end) < 4.0, "%s, %s" % [far, near])
		coarse.free()
	spire.free()
	quit(_t.verdict())


func _faces(spire: Node3D, named: String) -> PackedVector3Array:
	var view := spire.find_child(named, true, false) as MeshInstance3D
	return view.global_transform * view.mesh.get_faces()


func _room(points: PackedVector3Array) -> void:
	var at := {"foot": 0.0, "shaft": 0.0, "above": 0.0}
	for p in points:
		var part := "foot" if p.y < RUBBLE_TOP else ("shaft" if p.y < FIGHT_TOP else "above")
		at[part] = maxf(at[part], Vector2(p.x, p.z).length())
	_t.check("the rubble leaves the fight its room", at["foot"] <= FOOT_M, "%.2f m" % at["foot"])
	_t.check("the shaft leaves the fight its room", at["shaft"] <= SHAFT_M, "%.2f m" % at["shaft"])
	_t.check("nothing hangs out over the fight too far", at["above"] <= FREE_M, "%.2f m" % at["above"])
	_t.check("it stands to its full height", absf(_box(points).end.y - TOP) < 3.0, "%.1f m" % _box(points).end.y)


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
		off = maxf(off, absf(along[i].y - points[i].y / TOP))
	_t.check("the crack tells its height from 0 to 1", off < 0.01, "%.3f off" % off)
	var box := _box(points)
	_t.check("the crack runs from the foot to the tip", box.position.y < 3.0 and box.end.y > TOP - 25.0, "%s" % box)


func _box(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	return box
