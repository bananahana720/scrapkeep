# smoke: solo timeout=600s fixed-fps=90
extends "res://tests/park_cave_sides_test.gd"

# What is drawn of a roof that fell in is broken rock: thick plates that stand up at a slant, with dark ground between
# them. None of it is solid, so a ball never rolls into a plate that stands: each one is flat before the ball gets there.
# How far the lid is down alone says where they are, and a lid that waits holds them still. On their way down they stand up
# steeply. The cracks round the hole run out of its broken edge, or out of one that does.
# PLANT --plant-stiff -> [flat where the ball is]: the plates know of no ball
# PLANT --plant-dish -> [stand up]: every plate lies flat from the start
# PLANT --plant-solid -> [is solid]: a plate carries a collider
# PLANT --plant-drift -> [hold still]: the plates move while the lid waits
# PLANT --plant-gone -> [mostly rolls on the rock]: nothing is drawn of a plate laid down
# PLANT --plant-lift -> [stand up steeply]: the plates go down level, like a lift
# PLANT --plant-slivers -> [run out of the broken edge]: the cracks start in the open ground
# PLANT --plant-early -> [nothing shows]: the broken rock is drawn before the lid starts down

const HZ := 90
const STANDS_M := 0.5
const STAND_AT_LEAST := 12
const SLANT_DEG := 10.0
# So much of a plate under the ball may show over the ground that carries it.
const FLAT_M := 0.10
const DARK_M := 0.10
const TOUCHES_M := 0.7
const ON_ROCK := 0.6
# The plates are asked how they stand this often while the lid goes down.
const LOOKS := 20
const STEEP_DEG := 32.0
const STEEP_AT_LEAST := 8
# A crack starts where the ground of the hole has gone this deep, or this near to another crack.
const BROKEN_M := 0.08
const JOINS_M := 0.45
const CRACKS_AT_MOST := 20
const CROSSINGS := {"west to east at 14": [Vector2(1, 0), 14.0], "north to south at 45": [Vector2(0, 1), 45.0], "corner to corner at 30": [Vector2(-0.7, -0.7), 30.0]}


func _run() -> void:
	t = T.new("park_cave_break_test")
	_build_park()
	_add_ball()
	Engine.physics_ticks_per_second = HZ
	var broken: Node3D = roof.sides.get_node("Break")
	if T.plant_active("--plant-early"):
		broken.visible = true
	t.check("nothing shows of it while the roof is whole", not broken.visible)
	if T.plant_active("--plant-solid"):
		broken.get_node("Plate_3").add_child(StaticBody3D.new())
	t.eq("no part of it is solid", broken.find_children("*", "CollisionObject3D", true, false).size(), 0)
	if not T.plant_active("--plant-stiff"):
		EventGround.ready_roof(roof, ball)
	var plates := broken.get_children().filter(func(n): return n.name.begins_with("Plate_"))
	var pieces := broken.get_children().filter(func(n): return n.name.begins_with("Plate_") or n.name.begins_with("Heap_"))
	var far := Vector3(CENTRE.x + 60.0, _ground(CENTRE + Vector2(60.0, 0.0)) + 1.1, CENTRE.y)

	ball.reset_to(far, Vector3.ZERO)
	EventGround.lower_roof(roof, DEPTH_M * 0.5)
	await _drawn_anew()
	var held := pieces.map(func(p): return p.transform)
	for tick in HZ:
		await physics_frame
	if T.plant_active("--plant-drift"):
		EventGround.lower_roof(roof, DEPTH_M * 0.52)
		await _drawn_anew()
	t.check("they hold still while the lid waits", held == pieces.map(func(p): return p.transform))

	_cracks(broken.get_node("Cracks"))

	EventGround.lower_roof(roof, 0.0)
	var steep := {}
	for look in LOOKS:
		EventGround.lower_roof(roof, DEPTH_M * (look + 1) / LOOKS)
		await _drawn_anew()
		for plate: MeshInstance3D in plates:
			if T.plant_active("--plant-lift"):
				plate.basis = Basis.IDENTITY
			if plate.basis.y.normalized().angle_to(Vector3.UP) > deg_to_rad(STEEP_DEG):
				steep[plate] = true
	t.check("as they fall at least %d plates stand up steeply" % STEEP_AT_LEAST, steep.size() >= STEEP_AT_LEAST, "%d of %d" % [steep.size(), plates.size()])
	EventGround.lower_roof(roof, 0.0)

	await _whole_way()
	if T.plant_active("--plant-dish"):
		for plate: MeshInstance3D in plates:
			plate.transform = Transform3D(Basis.IDENTITY, Vector3(plate.position.x, _ground(Vector2(plate.position.x, plate.position.z)), plate.position.z))
	var standing := 0
	for plate: MeshInstance3D in plates:
		var up := 0.0
		for corner: Vector3 in plate.mesh.get_faces():
			var at: Vector3 = plate.global_transform * corner
			up = maxf(up, at.y - _ground(Vector2(at.x, at.z)))
		standing += int(up > STANDS_M and plate.basis.y.normalized().angle_to(Vector3.UP) > deg_to_rad(SLANT_DEG))
	t.check("at least %d plates stand up at a slant once it is down" % STAND_AT_LEAST, standing >= STAND_AT_LEAST, "%d of %d" % [standing, plates.size()])

	var dark := broken.get_node("Dark") as MeshInstance3D
	var worst := Vector2(INF, -INF)
	for corner: Vector3 in dark.mesh.get_faces():
		var at := dark.global_transform * corner
		var over := at.y - _ground(Vector2(at.x, at.z))
		worst = Vector2(minf(worst.x, over), maxf(worst.y, over))
	t.check("the dark ground lies on the ground that carries the ball", worst.x > -DARK_M and worst.y < DARK_M, str(worst))

	for label: String in CROSSINGS:
		EventGround.lower_roof(roof, 0.0)
		await _whole_way()
		if T.plant_active("--plant-gone"):
			for plate: MeshInstance3D in plates:
				plate.hide()
		var way: Vector2 = CROSSINGS[label][0].normalized()
		var speed: float = CROSSINGS[label][1]
		var from := CENTRE - way * 30.0
		ball.reset_to(Vector3(from.x, _ground(from) + tuning.RADIUS + 0.02, from.y), Vector3(way.x, 0.0, way.y) * speed)
		var over := 0.0
		var where := Vector2.ZERO
		var on_rock := 0
		var inside := 0
		for tick in int(60.0 / speed * HZ):
			await physics_frame
			var at := ball.ball_position()
			var top := -1000.0
			for piece: MeshInstance3D in pieces:
				var bounds := piece.global_transform * piece.get_aabb()
				if not Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z).grow(1.0).has_point(Vector2(at.x, at.z)):
					continue
				for off: Vector2 in [Vector2.ZERO, way, -way, way.orthogonal(), -way.orthogonal()]:
					var spot := Vector2(at.x, at.z) + off * TOUCHES_M
					var drawn := _drawn(piece, spot)
					var high := drawn - _ground(spot)
					if off == Vector2.ZERO:
						top = maxf(top, drawn)
					if high > over:
						over = high
						where = spot
			if absf(at.x - CENTRE.x) < HALF.x - 4.0 and absf(at.z - CENTRE.y) < HALF.y - 4.0:
				inside += 1
				on_rock += int(top > _drawn(dark, Vector2(at.x, at.z)))
		t.check("%s: the ball mostly rolls on the rock it laid down, not on the dark" % label, on_rock > ON_ROCK * inside, "%d of %d ticks" % [on_rock, inside])
		t.check("%s: every plate is flat where the ball is" % label, over <= FLAT_M, "%.2f m over the ground at %s" % [over, where.snappedf(0.1)])
	ball.free()
	w.free()
	quit(t.verdict())


# Every line of cracks by itself: triangles that share a corner.
func _cracks(view: MeshInstance3D) -> void:
	var faces := view.mesh.get_faces()
	var lines: Array[PackedVector3Array] = []
	for k in range(0, faces.size(), 3):
		var one := faces.slice(k, k + 3)
		for n in range(lines.size() - 1, -1, -1):
			if Array(one).any(func(corner: Vector3) -> bool: return lines[n].has(corner)):
				one.append_array(lines[n])
				lines.remove_at(n)
		lines.append(one)
	var ground = roof.sides.get_meta("ground")
	var hole := Rect2(CENTRE - HALF, HALF * 2.0)
	var from_edge := func(corner: Vector3) -> bool:
		var at := Vector2(corner.x, corner.z)
		return hole.has_point(at) and ground.deep_at(at) > BROKEN_M
	if T.plant_active("--plant-slivers"):
		for n in lines.size():
			lines[n] = PackedVector3Array(Array(lines[n]).filter(func(corner: Vector3) -> bool: return not from_edge.call(corner)))
	var out := lines.filter(func(line): return Array(line).any(from_edge))
	var loose := 0
	for line in lines:
		if out.has(line):
			continue
		loose += int(not Array(line).any(func(corner: Vector3) -> bool:
			return out.any(func(other): return Array(other).any(func(c: Vector3) -> bool: return c.distance_to(corner) < JOINS_M))))
	t.check("the cracks run out of the broken edge, or out of one that does", loose == 0 and not out.is_empty(), "%d of %d touch nothing" % [loose, lines.size()])
	t.check("they are few", lines.size() <= CRACKS_AT_MOST, str(lines.size()))


func _whole_way() -> void:
	for step in 20:
		EventGround.lower_roof(roof, DEPTH_M * (step + 1) / 20.0)
	await _drawn_anew()


func _drawn_anew() -> void:
	for frame in 2:
		await process_frame


# How high a piece is drawn over a place, far below everything where it is not.
func _drawn(piece: MeshInstance3D, at: Vector2) -> float:
	if not piece.visible:
		return -1000.0
	if not piece.mesh.has_meta("faces"):
		piece.mesh.set_meta("faces", piece.mesh.get_faces())
	var faces: PackedVector3Array = piece.global_transform * (piece.mesh.get_meta("faces") as PackedVector3Array)
	var best := -1000.0
	for k in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(at.x, faces[k].y + 20.0, at.y), Vector3(at.x, faces[k].y - 20.0, at.y), faces[k], faces[k + 1], faces[k + 2])
		if hit != null:
			best = maxf(best, hit.y)
	return best
