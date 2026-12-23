extends RefCounted

## Stone that has spilled from a timber crib pier's rock fill, lying on the ground round its
## foot, with fallen timbers below the corner that has broken off. It is drawn only: nothing
## stands taller than STONE_M, and the ball rolls through it.

const PAINT := preload("res://assets/park/crib_timber.tres")
const RECIPES := ["crib_pier_28x28x6", "crib_pier_24x18x6", "crib_pier_20x28x6"]
const STONE_M := 0.3
const OUT_M := 1.1
const EVERY_M := 0.3
# The rock fill's vertex hue, which the pier's paint reads as rock, lighter than the fill: stone
# lying in the open catches the light.
const ROCK := Color(0.37, 0.29, 0.205)
const END_M := 180.0
# A fallen timber lies half sunk: its section, and its vertex hue, which the paint reads as timber.
const BEAM_M := 0.46
const TIMBER := Color(0.085, 0.05, 0.027)


## The spill round the pier whose hit body has the corners `faces` (in its own frame) as it is
## placed by `placed`, in the row node's frame `row_frame`. Null for any other recipe.
static func view(row: Dictionary, row_frame: Transform3D, placed: Transform3D, faces: PackedVector3Array, ground: Callable) -> MeshInstance3D:
	if not RECIPES.has(String(row.get("recipe", ""))) or not ground.is_valid() or faces.is_empty():
		return null
	# The footprint only: the pier's built-out cells are hit bodies too, well above the ground.
	var box := AABB()
	for v in faces:
		if v.y < 1.0:
			box = AABB(v, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(v)
	# The broken corner is at the end whose top is lower.
	var tops := [0.0, 0.0]
	for v in faces:
		for side in 2:
			if absf(v.z - (box.position.z if side == 0 else box.end.z)) < 0.05:
				tops[side] = maxf(tops[side], v.y)
	var broke := -1.0 if tops[0] < tops[1] else 1.0
	var draw := RandomNumberGenerator.new()
	draw.seed = String(row.get("id", "")).hash()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var long := box.size.z
	var wide := box.size.x
	var around := 2.0 * (long + wide)
	var mid := box.get_center()
	var heaps: Array[float] = []
	for i in maxi(3, roundi(around / 9.0)):
		heaps.append(draw.randf() * around)
	# More lies below the broken corner: across that end and a little way along both long faces.
	var corner := long if broke > 0.0 else 2.0 * long + wide
	for t: float in [corner - 2.0, corner + wide * 0.5, corner + wide + 2.0]:
		for twice in 2:
			heaps.append(fposmod(t, around))
	var frame := row_frame * placed
	for i in roundi(around / EVERY_M):
		# Most stones lie in heaps; the rest are strewn along the foot.
		var t := fposmod(heaps[draw.randi() % heaps.size()] + draw.randfn(0.0, 1.3), around) if i % 4 != 0 else draw.randf() * around
		var out := minf(absf(draw.randfn(0.0, 0.4)), OUT_M)
		var at := Vector2.ZERO
		if t < long:
			at = Vector2(wide * 0.5 + out, -long * 0.5 + t)
		elif t < long + wide:
			at = Vector2(wide * 0.5 - (t - long), long * 0.5 + out)
		elif t < 2.0 * long + wide:
			at = Vector2(-wide * 0.5 - out, long * 0.5 - (t - long - wide))
		else:
			at = Vector2(-wide * 0.5 + (t - 2.0 * long - wide), -long * 0.5 - out)
		var spot := frame * Vector3(mid.x + at.x, box.position.y, mid.z + at.y)
		spot.y = float(ground.call(spot.x, spot.z))
		var size := maxf(0.1, draw.randf_range(0.2, 0.36) - 0.14 * out)
		_stone(surface, row_frame.affine_inverse() * spot, size, minf(STONE_M, size * draw.randf_range(0.6, 0.95)), draw)
	# Three timbers that came down with the corner, lying where they fell.
	for fallen: Array in [[Vector2(-1.9, 0.9), Vector2(1.4, 1.7)], [Vector2(wide * 0.5 + 0.7, -3.6), Vector2(wide * 0.5 + 1.6, -0.6)], [Vector2(-wide * 0.5 - 1.9, -1.2), Vector2(-wide * 0.5 - 0.5, 1.1)]]:
		var ends: Array[Vector3] = []
		for at: Vector2 in fallen:
			# x runs across the pier, y out past the broken end.
			var spot := frame * Vector3(mid.x + at.x, box.position.y, mid.z + broke * (long * 0.5 + at.y))
			spot.y = float(ground.call(spot.x, spot.z)) + 0.29 - BEAM_M * 0.5
			ends.append(row_frame.affine_inverse() * spot)
		_beam(surface, ends[0], ends[1])
	surface.generate_normals()
	surface.set_material(PAINT)
	var mesh := MeshInstance3D.new()
	mesh.name = "Spill"
	mesh.mesh = surface.commit()
	mesh.visibility_range_end = END_M
	return mesh


## A square timber from `a` to `b`.
static func _beam(surface: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var along := (b - a).normalized()
	var across := along.cross(Vector3.UP).normalized() * BEAM_M * 0.5
	var up := across.cross(along).normalized() * BEAM_M * 0.5
	var ring: Array[Vector3] = [-across - up, across - up, across + up, -across + up]
	surface.set_color(TIMBER)
	for i in 4:
		var j := (i + 1) % 4
		for corner in [a + ring[i], a + ring[j], b + ring[j], a + ring[i], b + ring[j], b + ring[i]]:
			surface.add_vertex(corner)
	for corner in [a + ring[0], a + ring[2], a + ring[1], a + ring[0], a + ring[3], a + ring[2],
			b + ring[0], b + ring[1], b + ring[2], b + ring[0], b + ring[2], b + ring[3]]:
		surface.add_vertex(corner)


## A lumpy five-sided stone bedded a little into the ground at `at`.
static func _stone(surface: SurfaceTool, at: Vector3, radius: float, height: float, draw: RandomNumberGenerator) -> void:
	var spin := draw.randf() * TAU
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	var shrink := draw.randf_range(0.45, 0.75)
	for i in 5:
		var way := Vector3(cos(spin + TAU * i / 5.0), 0.0, sin(spin + TAU * i / 5.0))
		low.append(at + way * radius * draw.randf_range(0.75, 1.0) + Vector3.DOWN * 0.08)
		high.append(at + way * radius * shrink * draw.randf_range(0.75, 1.0) + Vector3.UP * height * draw.randf_range(0.65, 1.0))
	surface.set_color(ROCK * draw.randf_range(0.82, 1.1))
	for i in 5:
		var j := (i + 1) % 5
		for corner in [low[i], low[j], high[j], low[i], high[j], high[i]]:
			surface.add_vertex(corner)
	for i in range(1, 4):
		for corner in [high[0], high[i], high[i + 1]]:
			surface.add_vertex(corner)
