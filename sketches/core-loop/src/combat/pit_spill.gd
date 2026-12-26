extends RefCounted

# What the ore carts left on the ground round the hoist's ramps: a road from the ore pile between them into the
# foot of each, and the rock that fell beside it and off the heaps. It has no body: a ball rolls over it as
# over bare ground.

const Look := preload("res://src/combat/pit_hoist_look.gd")

# The way of the carts in metres: x out along the ramp, y towards the other ramp. A curve through its two ends.
const WAY := [Vector2(91.0, 68.0), Vector2(88.0, 40.0), Vector2(86.0, 0.0), Vector2(72.0, 0.0)]
const WAY_PARTS := 96
const LIFT := 0.07
# Across the road: metres from the middle, how dark, how thick the dust lies, how high it is thrown up.
const RUT := [Vector4(-7.0, 0.0, 0.0, 0.0), Vector4(-5.6, 0.1, 0.9, 0.06), Vector4(-4.7, 0.0, 1.0, 0.2), Vector4(-3.7, 0.25, 0.95, 0.05),
	Vector4(-3.4, 1.0, 1.0, 0.0), Vector4(-1.7, 1.0, 1.0, 0.0), Vector4(-1.4, 0.25, 0.9, 0.06), Vector4(0.0, 0.1, 0.8, 0.08),
	Vector4(1.4, 0.25, 0.9, 0.06), Vector4(1.7, 1.0, 1.0, 0.0), Vector4(3.4, 1.0, 1.0, 0.0), Vector4(3.7, 0.25, 0.95, 0.05),
	Vector4(4.7, 0.0, 1.0, 0.2), Vector4(5.6, 0.1, 0.9, 0.06), Vector4(7.0, 0.0, 0.0, 0.0)]
const ROWS_AT := 4.9
const DUST := Color(0.74, 0.6, 0.48)
const PRESSED := Color(0.17, 0.14, 0.12)
# How far the heap's rock and dust run out over the ground.
const RUN_OUT := 7.0
const EDGE_PARTS := 48
const ROWS_AT_ONCE := 10
const ROWS_WOVEN := 25


# `edge` gives the points of a heap's rim on the ground, from one side of the ramp round its foot to the other, each
# with the way that leads off it: [point, way]. `on_ground` puts a point on what a ball would roll on.
# The hoist is built while the ball is already rolling, and asking for the ground is slow. So the work waits for
# `next` every few rows, and all of it is there at once when it is done. Empty if the hoist went away meanwhile.
# With an empty signal it waits for nothing and is done in the same call.
static func lay(bearings: Array[Vector3], edge: Callable, on_ground: Callable, look: Look, next: Signal) -> Array[GeometryInstance3D]:
	var none: Array[GeometryInstance3D] = []
	var sheet := []
	sheet.resize(Mesh.ARRAY_MAX)
	for part: Array in [[Mesh.ARRAY_VERTEX, PackedVector3Array()], [Mesh.ARRAY_NORMAL, PackedVector3Array()],
			[Mesh.ARRAY_COLOR, PackedColorArray()], [Mesh.ARRAY_INDEX, PackedInt32Array()]]:
		sheet[part[0]] = part[1]
	var places: Array[Transform3D] = []
	var dice := RandomNumberGenerator.new()
	dice.seed = 88
	if not await _still_there(on_ground, next):
		return none
	for i in bearings.size():
		var out := bearings[i]
		var other := bearings[(i + 1) % bearings.size()] if bearings.size() > 1 else out.cross(Vector3.UP)
		var road := []
		for k in WAY_PARTS + 1:
			road.append(_rut(k, out, other, on_ground, places, dice))
			if k % ROWS_AT_ONCE == ROWS_AT_ONCE - 1:
				if not await _still_there(on_ground, next):
					return none
		for k in range(0, road.size(), ROWS_WOVEN):
			_weave(sheet, road, k)
			if not await _still_there(on_ground, next):
				return none
		var rim: Array = edge.call(out, EDGE_PARTS)
		var apron := []
		for k in rim.size():
			if k % ROWS_AT_ONCE == 0:
				if not await _still_there(on_ground, next):
					return none
			apron.append(_run_out(rim[k], on_ground, places, dice))
		if not await _still_there(on_ground, next):
			return none
		for k in range(0, apron.size(), ROWS_WOVEN):
			_weave(sheet, apron, k)
			if not await _still_there(on_ground, next):
				return none
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sheet)
	var dust := Look.view(mesh, look.dust())
	dust.name = "Ruts"
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var parts: Array[GeometryInstance3D] = [dust]
	if not await _still_there(on_ground, next):
		dust.free()
		return none
	parts.append_array(Look.stones(places, look.ore()))
	return parts


# Waits for the next picture, and says if the hoist the road belongs to is still there after it.
static func _still_there(on_ground: Callable, next: Signal) -> bool:
	if not next.is_null():
		await next
	return on_ground.is_valid()


static func way_at(out: Vector3, other: Vector3, share: float) -> Vector3:
	var at: Vector2 = WAY[0].bezier_interpolate(WAY[1], WAY[2], WAY[3], share)
	return out * at.x + other * at.y


# One row of points across the road, and the rock beside it.
static func _rut(k: int, out: Vector3, other: Vector3, on_ground: Callable, places: Array[Transform3D], dice: RandomNumberGenerator) -> Array:
	var share := float(k) / WAY_PARTS
	var middle := way_at(out, other, share)
	var side := (way_at(out, other, share + 0.01) - way_at(out, other, share - 0.01)).normalized().cross(Vector3.UP)
	# The road fades in from the open floor and ends under the heap's first stones.
	var strength := smoothstep(0.0, 0.25, share)
	var thrown := strength * (0.8 + 0.3 * sin(k * 0.37) * sin(k * 0.13 + 1.0))
	var row := []
	for cut: Vector4 in RUT:
		# The wheels' cleats: every second step is pressed deeper.
		var dark := cut.y * (1.0 if k % 2 == 0 else 0.72)
		row.append([on_ground.call(middle + side * cut.x) + Vector3.UP * (LIFT + cut.w * thrown), Color(DUST.lerp(PRESSED, dark), cut.z * strength)])
	# Rock shaken off the carts, in a low row on either side, thicker towards the ramp.
	for hand in [-1.0, 1.0]:
		for n in 1 + int(share * 2.5):
			var far: float = ROWS_AT + dice.randf_range(-0.5, 0.9)
			_stone(places, on_ground.call(middle + side * hand * far), lerpf(0.25, 0.6, share) * dice.randf_range(0.6, 1.3), dice)
	return row


# One row of points from the heap's rim out over the ground, and the rock that rolled off there.
static func _run_out(spot: Array, on_ground: Callable, places: Array[Transform3D], dice: RandomNumberGenerator) -> Array:
	var reach := RUN_OUT * dice.randf_range(0.55, 1.0)
	var row := []
	for step: Vector2 in [Vector2(-0.15, 0.95), Vector2(0.2, 0.8), Vector2(0.55, 0.4), Vector2(1.0, 0.0)]:
		row.append([on_ground.call(spot[0] + spot[1] * reach * step.x) + Vector3.UP * LIFT, Color(DUST, step.y)])
	for n in 9:
		# Most of it lies close to the heap, and what rolled far is small.
		var far := pow(dice.randf(), 1.8)
		var along: Vector3 = spot[1].cross(Vector3.UP) * dice.randf_range(-1.6, 1.6)
		_stone(places, on_ground.call(spot[0] + along + spot[1] * far * RUN_OUT), lerpf(0.75, 0.16, sqrt(far)) * dice.randf_range(0.6, 1.2), dice)
	return row


static func _stone(places: Array[Transform3D], at: Vector3, wide: float, dice: RandomNumberGenerator) -> void:
	var turned := Basis(Vector3.UP, dice.randf() * TAU)
	places.append(Transform3D(turned * Basis.from_scale(Vector3(wide, wide * dice.randf_range(0.45, 0.75), wide)), at))


# Rows of [point, colour] as one sheet, facing up: ROWS_WOVEN of them, from row `from` on.
static func _weave(sheet: Array, rows: Array, from: int) -> void:
	var wide: int = rows[0].size()
	for k in range(from, mini(from + ROWS_WOVEN, rows.size())):
		for j in wide:
			var along: Vector3 = rows[mini(k + 1, rows.size() - 1)][j][0] - rows[maxi(k - 1, 0)][j][0]
			var across: Vector3 = rows[k][mini(j + 1, wide - 1)][0] - rows[k][maxi(j - 1, 0)][0]
			var up := along.cross(across).normalized()
			var n: int = sheet[Mesh.ARRAY_VERTEX].size()
			sheet[Mesh.ARRAY_VERTEX].append(rows[k][j][0])
			sheet[Mesh.ARRAY_NORMAL].append(up if up.y > 0.0 else -up)
			sheet[Mesh.ARRAY_COLOR].append(rows[k][j][1])
			if k > 0 and j > 0:
				for corner: int in [n - wide - 1, n - 1, n, n - wide - 1, n, n - wide]:
					sheet[Mesh.ARRAY_INDEX].append(corner)
