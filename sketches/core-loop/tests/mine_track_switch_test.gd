extends SceneTree

# A mine track that forks: how the second track of the Pit's start leaves the first one.
# 1. A track without a switch runs where its bend and its yaw put it, corner and all.
# 2. With a switch both lie on one line up to the fork, then the second swings out in a curve and runs on.
# 3. No sleeper of one track lies across a sleeper of the other. Planted fault: the same two tracks without a switch.
# 4. The second cart keeps its half width and 2 m from the main line from the ball's drop-in on.

const T := preload("res://tests/support/t.gd")
const MineTrack := preload("res://src/world/mine_track.gd")

const FIRST := {"at": Vector2(0.0, -676.0), "bends": [Vector2(3.6, -608.0)], "yaw_deg": 0.5, "roll_m": 351.0}
const SECOND := {"at": Vector2(-0.3, -682.0), "bends": [Vector2(3.6, -608.0), Vector2(7.2, -578.0)], "yaw_deg": 1.8, "roll_m": 290.0}
const DROP_IN_Z := -607.9
const CART_HALF_M := 1.5
const CLEAR_M := 2.0

var _t := T.new("mine_track_switch_test")


func _initialize() -> void:
	var plain := func(along: float) -> Vector2: return MineTrack.way(FIRST.at, PackedVector2Array(FIRST.bends), _onward(FIRST), along)
	var leg: float = FIRST.at.distance_to(FIRST.bends[0])
	_t.check("a plain track passes through its bend", plain.call(leg).distance_to(FIRST.bends[0]) < 0.001)
	_t.check("and runs on along its yaw", plain.call(leg + 100.0).distance_to(FIRST.bends[0] + _onward(FIRST) * 100.0) < 0.001)

	var widest := 0.0
	var nearest := INF
	var sharpest := 0.0
	var fork: float = SECOND.at.distance_to(SECOND.bends[0])
	for i in int(SECOND.roll_m) * 2:
		var along := i * 0.5
		var at := _at(SECOND, along)
		if along < fork - MineTrack.SWITCH_EASE_M and along > 8.0:
			var beside := Geometry2D.get_closest_point_to_segment(at, FIRST.at, FIRST.bends[0])
			widest = maxf(widest, at.distance_to(beside))
		if at.y >= DROP_IN_Z:
			nearest = minf(nearest, absf(at.x))
		sharpest = maxf(sharpest, absf((_at(SECOND, along + 1.0) - at).angle_to(_at(SECOND, along + 2.0) - _at(SECOND, along + 1.0))))
	_t.check("both tracks lie on one line up to the switch", widest < MineTrack.ONE_LINE_M * 2.0, "%.2f m apart" % widest)
	_t.check("the switch is a curve, not a corner", rad_to_deg(sharpest) < 1.0, "%.2f degrees in a metre" % rad_to_deg(sharpest))
	_t.check("the second cart keeps clear of the main line", nearest >= CART_HALF_M + CLEAR_M, "%.2f m" % nearest)

	var tangled := _crossings(false)
	_t.check("planted: without a switch the sleepers lie across one another", tangled > 0, str(tangled))
	_t.eq("no sleeper lies across one of the other track", _crossings(true), 0)
	quit(_t.verdict())


func _onward(row: Dictionary) -> Vector2:
	return Vector2(0.0, 1.0).rotated(-deg_to_rad(row.yaw_deg))


func _at(row: Dictionary, along: float) -> Vector2:
	return MineTrack.way(row.at, PackedVector2Array(row.bends), _onward(row), along, MineTrack.SWITCH_EASE_M if row.bends.size() > 1 else 0.0)


# Lays both tracks on level ground and counts the pairs of sleepers that overlap.
func _crossings(forks: bool) -> int:
	var roots: Array[Node3D] = []
	var lines: Array[PackedVector2Array] = []
	for row: Dictionary in [FIRST, SECOND]:
		var under := Node3D.new()
		root.add_child(under)
		roots.append(under)
		var place := func(along: float) -> Transform3D:
			var a := _at(row, along)
			var b := _at(row, along + 2.0)
			return Transform3D(Basis.looking_at(Vector3(a.x - b.x, 0.0, a.y - b.y), Vector3.UP), Vector3(a.x, 0.0, a.y))
		lines.append(MineTrack.lay(under, place, 0.0, 200.0, roots.size(), lines, forks and row == SECOND))
	if forks:
		MineTrack.share(roots[0], lines[1], SECOND.bends[0], SECOND.bends[1])
	var beds := roots.map(func(under: Node3D) -> Array: return under.get_node("Sleepers").get_meta("placements"))
	var found := 0
	for one: Transform3D in beds[0]:
		for other: Transform3D in beds[1]:
			if absf(one.origin.z - other.origin.z) < 2.0 and not Geometry2D.intersect_polygons(_outline(one), _outline(other)).is_empty():
				found += 1
	for under in roots:
		under.free()
	return found


func _outline(bed: Transform3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var p := bed * Vector3(corner.x * MineTrack.SLEEPER_SIZE.x, 0.0, corner.y * MineTrack.SLEEPER_SIZE.z)
		out.append(Vector2(p.x, p.z))
	return out
