extends RefCounted

## Stone that has spilled from a timber crib pier's rock fill, lying on the ground round its
## foot. It is drawn only: no stone is taller than STONE_M, and the ball rolls through them.

const PAINT := preload("res://assets/park/crib_timber.tres")
const RECIPES := ["crib_pier_28x28x6", "crib_pier_24x18x6", "crib_pier_20x28x6"]
const STONE_M := 0.3
const OUT_M := 1.1
const EVERY_M := 0.3
# The rock fill's vertex hue, which the pier's paint reads as rock, lighter than the fill: stone
# lying in the open catches the light.
const ROCK := Color(0.37, 0.29, 0.205)
const END_M := 180.0


## The spill round `box` (the pier's hit box in its own frame) as it is placed by `placed`,
## in the row node's frame `row_frame`. Null for any other recipe.
static func view(row: Dictionary, row_frame: Transform3D, placed: Transform3D, box: AABB, ground: Callable) -> MeshInstance3D:
	if not RECIPES.has(String(row.get("recipe", ""))) or not ground.is_valid() or box.size == Vector3.ZERO:
		return null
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
	surface.generate_normals()
	surface.set_material(PAINT)
	var mesh := MeshInstance3D.new()
	mesh.name = "Spill"
	mesh.mesh = surface.commit()
	mesh.visibility_range_end = END_M
	return mesh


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
