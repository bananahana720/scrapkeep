extends RefCounted
## What the old works closed an opening with, and what a fast ball goes through: orange plates under a crossed
## brace. Upright it is a door of one or more leaves, flat it is a grate. The frame round the opening stays, with
## the torn roots of the plates still in it.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Iron := preload("res://src/presentation/riveted_iron.gd")
const WorksSound := preload("res://src/presentation/works_sound.gd")

const EDGE_M := 0.42
const BRACE_M := 0.46
const PANEL_M := 2.3
const SLACK_M := 0.09
const SKIN_M := 0.05
const GIRDER_M := 4.2
## How far the girders stand out of the solid plate. The brace over them adds the rest a ball may dip into.
const GIRDER_PROUD_M := 0.03
## The skin lies in the shade of its own ribs.
const SKIN_OPEN := 0.55
## Share of a leaf's plates that rusted out long ago. One sees through there.
const ROTTEN := 0.12
const SLAT_M := 0.42
const JAMB_M := 0.55
const PIECES := 26
const MOST_PIECES := 60
## Square metres of a plate that make one piece.
const PIECE_M2 := 6.0
## A piece still in the air after this long fell off the world.
const LIFE_S := 8.0
const GRAVITY := 26.0
const WORLD_MASK := 1
## A piece slower than this stays where it lands, and only on ground this level.
const SKIP_MPS := 9.0
const SKIP := 0.42
# A plate that stays low hops no faster than this.
const HOP_MPS := 2.0
const LIES_ON := 0.7
const PROUD_M := 0.06
## Where a torn leaf stands open, as shares of its width and height from its middle. It lies low, so that one sees
## the floor behind it from far off, and leaves the leaf's edge whole all round.
const TEAR: Array[Vector2] = [Vector2(0.09, 0.27), Vector2(-0.03, 0.16), Vector2(-0.11, 0.29), Vector2(-0.21, 0.13),
	Vector2(-0.35, 0.07), Vector2(-0.27, -0.08), Vector2(-0.38, -0.2), Vector2(-0.25, -0.31), Vector2(-0.12, -0.27),
	Vector2(-0.04, -0.41), Vector2(0.1, -0.32), Vector2(0.23, -0.36), Vector2(0.18, -0.17), Vector2(0.29, -0.03), Vector2(0.14, 0.09)]
const CELL_M := 0.5
## How far a torn edge curls out of the leaf. A ball touches these before the leaf, for one frame.
const CURL_M := 0.8
## How many of the broken bars stand bent. The rest have snapped off clean.
const BENT := 0.45


## One piece that flies on, falls, skips and stays lying where it came to rest. Nothing of it is solid.
class Shard extends Node3D:
	var speed := Vector3.ZERO
	var spin := Vector3.ZERO
	## The way its plate faces, in its own space. It comes to rest on that side.
	var face := Vector3.UP
	## Falls straight down at a wall and hardly hops on the floor, so it never comes back into the picture.
	var low := false
	var _age := 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age > LIFE_S:
			queue_free()
			return
		speed.y -= GRAVITY * delta
		var from := global_position
		var way := PhysicsRayQueryParameters3D.create(from, from + speed * delta, WORLD_MASK)
		var hit := get_world_3d().direct_space_state.intersect_ray(way) if speed.y < 0.0 else {}
		if hit.is_empty():
			global_position = from + speed * delta
			rotation += spin * delta
			return
		var up: Vector3 = hit["normal"]
		if speed.length() > SKIP_MPS or up.y < LIES_ON:
			global_position = hit["position"] + up * PROUD_M
			speed = speed.bounce(up) * SKIP
			if low:
				speed = Vector3(speed.x, minf(speed.y, HOP_MPS), speed.z) if up.y >= LIES_ON else Vector3.ZERO
			spin *= 0.6
			return
		var lies := global_basis * face
		global_basis = Basis(Quaternion(lies.normalized(), up if lies.dot(up) > 0.0 else -up)) * global_basis
		global_position = hit["position"] + up * PROUD_M
		set_process(false)


## The two ways a plate of `size` spreads, and the way it faces. An upright one has its height second.
static func _axes(size: Vector3) -> Array[Vector3]:
	match size.min_axis_index():
		Vector3.AXIS_X:
			return [Vector3.BACK * size.z, Vector3.UP * size.y, Vector3.RIGHT]
		Vector3.AXIS_Y:
			return [Vector3.RIGHT * size.x, Vector3.BACK * size.z, Vector3.UP]
	return [Vector3.RIGHT * size.x, Vector3.UP * size.y, Vector3.BACK]


static func _is_grate(size: Vector3) -> bool:
	return size.min_axis_index() == Vector3.AXIS_Y


static func _pile(size: Vector3) -> Iron:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(size)
	return Iron.new(dice)


## `torn` leaves the leaf half open, with its plates curled away from the hole and its bars broken off.
static func whole(size: Vector3, torn := false) -> ArrayMesh:
	var iron := _pile(size)
	var axes := _axes(size)
	var thick: float = size[size.min_axis_index()]
	if _is_grate(size):
		_grate(iron, axes, thick)
	else:
		var leaves := maxi(1, roundi(axes[0].length() / axes[1].length() / 0.8))
		var wide := axes[0] / leaves
		for k in leaves:
			var middle := wide * (k + 0.5) - axes[0] * 0.5
			_leaf(iron, middle, wide - wide.normalized() * SLACK_M * 2.0, axes[1] - Vector3.UP * SLACK_M * 2.0, axes[2], thick, k, torn)
	return _paint(iron)


static func _paint(iron: Iron) -> ArrayMesh:
	var mesh := iron.mesh()
	mesh.surface_set_material(0, Iron.steel())
	return mesh


## Built like a lock gate: a thin skin, uprights against it, girders across those and a crossed brace over all, the
## same on both faces. Where the skin has rusted out the ribs still stand.
static func _leaf(iron: Iron, middle: Vector3, wide: Vector3, tall: Vector3, out: Vector3, thick: float, side: int, torn: bool) -> void:
	var x := wide.normalized()
	var y := tall.normalized()
	var turn := Basis(x, y, out)
	var reach := thick * 0.5 + GIRDER_PROUD_M
	var inner_w := wide.length() - EDGE_M * 2.0
	var inner_h := tall.length() - EDGE_M * 2.0
	var across := maxi(2, roundi(inner_w / PANEL_M))
	var high := maxi(2, roundi(inner_h / PANEL_M))
	var step := Vector2(inner_w / across, inner_h / high)
	var corner := middle - x * inner_w * 0.5 - y * inner_h * 0.5
	var spans := maxi(2, roundi(inner_h / GIRDER_M))
	var tear := PackedVector2Array()
	if torn:
		for share in TEAR:
			tear.append(share * Vector2(wide.length(), tall.length()))
		_curl(iron, tear, middle, x, y, out)
	for i in across:
		for j in high:
			var low := Vector2(step.x * i - inner_w * 0.5, step.y * j - inner_h * 0.5)
			var plate := PackedVector2Array([low, low + Vector2(step.x, 0.0), low + step, low + Vector2(0.0, step.y)])
			var hurt := not Geometry2D.intersect_polygons(plate, tear).is_empty()
			if iron.roll() < ROTTEN and not hurt:
				continue
			_skin(iron, tear if hurt else PackedVector2Array(), middle, low, step, x, y, out)
	for way: float in [-1.0, 1.0]:
		iron.box(middle + x * way * (wide.length() - EDGE_M) * 0.5, Vector3(EDGE_M, tall.length(), reach * 2.0) * 0.5, turn, Iron.Paint.ORANGE)
		iron.box(middle + y * way * (tall.length() - EDGE_M) * 0.5, Vector3(inner_w, EDGE_M, reach * 2.0) * 0.5, turn, Iron.Paint.ORANGE)
		var deep := reach - SKIN_M
		for k in range(1, across * 2):
			var foot := corner + x * inner_w * k / (across * 2.0) + out * way * (SKIN_M + deep * 0.3)
			for part in _kept(iron, tear, middle, foot, foot + y * inner_h, x, y, out):
				iron.bar(part[0], part[1], out, 0.24, deep * 0.6, Iron.Paint.ORANGE, 0.75)
		for k in range(1, spans):
			var from := corner + y * inner_h * k / spans + out * way * (SKIN_M + deep * 0.5)
			for part in _kept(iron, tear, middle, from, from + x * inner_w, x, y, out):
				iron.bar(part[0], part[1], out, 0.5, deep, Iron.Paint.ORANGE, 0.95)
		for lean: float in [-1.0, 1.0]:
			var brace := x * inner_w + y * inner_h * lean
			var along := brace.normalized()
			var centre := middle + out * way * (reach + (0.05 if lean > 0.0 else 0.03))
			for part in _kept(iron, tear, middle, centre - along * (brace.length() * 0.5 - 0.1), centre + along * (brace.length() * 0.5 - 0.1), x, y, out):
				var run := part[1] - part[0]
				var lies := run.normalized()
				iron.box((part[0] + part[1]) * 0.5, Vector3(run.length(), BRACE_M, 0.1) * 0.5, Basis(lies, out.cross(lies).normalized(), lies.cross(out.cross(lies)).normalized()),
					Iron.Paint.IRON, Iron.Rivets.ROWS)
		if not torn:
			iron.box(middle + out * way * (reach + 0.12), Vector3(1.5, 1.5, 0.06) * 0.5, turn, Iron.Paint.IRON, Iron.Rivets.GRID)
	var hinge := middle + x * (wide.length() * 0.5 - 0.1) * (-1.0 if side == 0 else 1.0)
	for share: float in [-0.36, 0.0, 0.36]:
		iron.box(hinge + tall * share, Vector3(0.7, 0.5, reach * 2.0 + 0.12) * 0.5, turn, Iron.Paint.IRON, Iron.Rivets.GRID)


## One plate of the skin from `corner`, on both faces, without what the tear took. Along the tear it ends ragged.
static func _skin(iron: Iron, tear: PackedVector2Array, middle: Vector3, corner: Vector2, step: Vector2, x: Vector3, y: Vector3, out: Vector3) -> void:
	var cells := Vector2i(ceili(step.x / CELL_M), ceili(step.y / CELL_M))
	var row := cells.x + 1
	var spots := PackedVector2Array()
	var gone := PackedByteArray()
	if not tear.is_empty():
		for j in cells.y + 1:
			for i in row:
				var spot := corner + Vector2(i, j) / Vector2(cells) * step
				gone.append(int(Geometry2D.is_point_in_polygon(spot, tear)))
				spots.append(spot)
		if not gone.has(0):
			return
		for k in spots.size():
			if gone[k]:
				spots[k] = _rim(tear, spots[k])
	for way: float in [-1.0, 1.0]:
		var face := middle + out * way * SKIN_M
		var look := iron.tone(Iron.Rivets.EDGE, Iron.Paint.ORANGE, SKIN_OPEN)
		if tear.is_empty():
			iron.flat(face + x * corner.x + y * corner.y, x * step.x, y * step.y, out * way, look)
			continue
		var ends := PackedInt32Array()
		for spot in spots:
			ends.append(iron.point(face + x * spot.x + y * spot.y, out * way, x, y, spot - corner, step, look))
		for j in cells.y:
			for i in cells.x:
				var k := j * row + i
				if gone[k] + gone[k + 1] + gone[k + row] + gone[k + row + 1] < 4:
					iron.quad(ends[k], ends[k + 1], ends[k + row + 1], ends[k + row])


static func _rim(tear: PackedVector2Array, spot: Vector2) -> Vector2:
	var best := Vector2.INF
	for k in tear.size():
		var at := Geometry2D.get_closest_point_to_segment(spot, tear[k], tear[(k + 1) % tear.size()])
		if at.distance_squared_to(spot) < best.distance_squared_to(spot):
			best = at
	return best


## What the tear leaves of a bar from `a` to `b`, each part as [from, to]. A broken end stands bent out of the leaf.
static func _kept(iron: Iron, tear: PackedVector2Array, middle: Vector3, a: Vector3, b: Vector3, x: Vector3, y: Vector3, out: Vector3) -> Array[PackedVector3Array]:
	var whole_bar: Array[PackedVector3Array] = [PackedVector3Array([a, b])]
	if tear.is_empty():
		return whole_bar
	var parts: Array[PackedVector3Array] = []
	var line := PackedVector2Array([Vector2((a - middle).dot(x), (a - middle).dot(y)), Vector2((b - middle).dot(x), (b - middle).dot(y))])
	var lift := out * (a - middle).dot(out)
	for piece in Geometry2D.clip_polyline_with_polygon(line, tear):
		var from := middle + x * piece[0].x + y * piece[0].y + lift
		var to := middle + x * piece[-1].x + y * piece[-1].y + lift
		parts.append(PackedVector3Array([from, to]))
		for end: Array in [[from, from - to, a], [to, to - from, b]]:
			if (end[0] as Vector3).distance_to(end[2]) > 0.05 and iron.roll() < BENT:
				var bent: Vector3 = (end[1] as Vector3).normalized() * lerpf(0.35, 0.9, iron.roll()) + out * signf(lift.dot(out)) * CURL_M * iron.roll()
				parts.append(PackedVector3Array([end[0], end[0] + bent]))
	return parts


## The plates round the tear, peeled off it in tongues that roll back over the leaf.
static func _curl(iron: Iron, tear: PackedVector2Array, middle: Vector3, x: Vector3, y: Vector3, out: Vector3) -> void:
	var heart := Vector2.ZERO
	for p in tear:
		heart += p / tear.size()
	for k in tear.size():
		var a := tear[k]
		var b := tear[(k + 1) % tear.size()]
		var lift := out * CURL_M * (1.0 if iron.roll() < 0.35 else -1.0)
		var back := ((a + b) * 0.5 - heart).normalized()
		var long := minf(a.distance_to(b), 1.6) * lerpf(0.4, 0.9, iron.roll())
		var from := middle + x * a.x + y * a.y
		var to := middle + x * b.x + y * b.y
		var away := x * back.x + y * back.y
		for part: Array in [[0.7, 0.12, 0.2], [1.0, lerpf(0.35, 0.8, iron.roll()), 0.55]]:
			var tip := (from + to) * 0.5 + away * long * float(part[2])
			var rise: float = part[0]
			var height := middle + lift * rise + (tip - middle) - out * (tip - middle).dot(out)
			var half := (to - from) * 0.5 * (1.0 - float(part[1]))
			for face: float in [-1.0, 1.0]:
				var skin := out * face * 0.012
				iron.torn(from + skin, to + skin, height - half + skin, height + half + skin, out * face, Iron.Paint.ORANGE)
			from = height - half
			to = height + half


static func _grate(iron: Iron, axes: Array[Vector3], thick: float) -> void:
	var x := axes[0].normalized()
	var z := axes[1].normalized()
	var up := axes[2]
	var wide := axes[0].length()
	var long := axes[1].length()
	var turn := Basis(x, up, z)
	for way: float in [-1.0, 1.0]:
		iron.box(x * way * (wide - EDGE_M) * 0.5, Vector3(EDGE_M, thick, long) * 0.5, turn, Iron.Paint.ORANGE)
		iron.box(z * way * (long - EDGE_M) * 0.5, Vector3(wide - EDGE_M * 2.0, thick, EDGE_M) * 0.5, turn, Iron.Paint.ORANGE)
		var brace := x * (wide - EDGE_M) + z * (long - EDGE_M) * way
		iron.box(up * 0.02, Vector3(brace.length() - 0.3, thick - (0.0 if way > 0.0 else 0.02), BRACE_M) * 0.5,
			Basis(brace.normalized(), up, brace.normalized().cross(up)), Iron.Paint.ORANGE, Iron.Rivets.ROWS)
	var slats := roundi(long / SLAT_M)
	for k in range(1, slats):
		iron.box(z * (long * k / slats - long * 0.5) - up * 0.04, Vector3(wide - EDGE_M, thick - 0.1, 0.06) * 0.5, turn, Iron.Paint.IRON, Iron.Rivets.NONE)
	for k in range(1, 5):
		iron.box(x * (wide * k / 5.0 - wide * 0.5) - up * 0.07, Vector3(0.06, thick - 0.14, long - EDGE_M) * 0.5, turn, Iron.Paint.IRON, Iron.Rivets.NONE)


## The iron round the opening. What is left of the plates hides inside them until they go.
static func frame(size: Vector3) -> ArrayMesh:
	var iron := _pile(size * 1.01)
	var axes := _axes(size)
	var x := axes[0].normalized()
	var y := axes[1].normalized()
	var out := axes[2]
	var wide := axes[0].length()
	var tall := axes[1].length()
	var thick: float = size[size.min_axis_index()]
	var turn := Basis(x, y, out)
	var flush := _is_grate(size)
	var deep := thick * 0.9 if flush else thick + 0.9
	for way: float in [-1.0, 1.0]:
		iron.box(x * way * (wide + JAMB_M) * 0.5, Vector3(JAMB_M, tall + JAMB_M * 2.0, deep) * 0.5, turn, Iron.Paint.CREAM, Iron.Rivets.EDGE)
		if flush or way > 0.0:
			iron.box(y * way * (tall + JAMB_M) * 0.5, Vector3(wide, JAMB_M, deep) * 0.5, turn, Iron.Paint.CREAM, Iron.Rivets.EDGE)
	for edge in 4:
		var inward: Vector3 = [x, -x, y, -y][edge]
		var along := y if edge < 2 else x
		var length := tall if edge < 2 else wide
		var from := -inward * (wide if edge < 2 else tall) * 0.5
		var run := -length * 0.5
		while run < length * 0.5 - 1.0:
			var strip := lerpf(0.4, 1.3, iron.roll())
			if iron.roll() < 0.6:
				var root := from + along * run
				var bend := out * (iron.roll() - 0.5) * thick * 0.7
				var tip := inward * lerpf(0.25, 0.95, iron.roll()) + along * (iron.roll() - 0.5) * 0.5 + bend
				for way: float in [-1.0, 1.0]:
					iron.torn(root + out * way * 0.01, root + along * strip + out * way * 0.01, root + tip, root + along * strip * 0.7 + tip * 0.6, out * way,
						Iron.Paint.ORANGE)
			run += strip + 0.2
	return _paint(iron)


## Plates and bars fly on with the ball, away from the way it went. `at` is where it struck, in the plate's own space.
static func burst(parent: Node3D, place: Transform3D, size: Vector3, at: Vector3, carried: Vector3) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(place.origin)
	var axes := _axes(size)
	WorksSound.one_shot("works_grate_burst" if _is_grate(size) else "works_door_burst", parent, place * at)
	var kinds: Array[ArrayMesh] = []
	for k in 6:
		var iron := Iron.new(dice)
		if k < 4:
			var x := axes[0].normalized() * dice.randf_range(1.0, 2.3)
			var y := axes[1].normalized() * dice.randf_range(0.8, 2.0)
			for way: float in [-1.0, 1.0]:
				iron.torn((-x - y) * 0.5 + axes[2] * way * 0.02, (x - y * 0.8) * 0.5 + axes[2] * way * 0.02, (y - x * 0.7) * 0.5 + axes[2] * way * 0.02,
					(x * 0.9 + y) * 0.5 + axes[2] * (way * 0.02 + 0.25), axes[2] * way, Iron.Paint.ORANGE)
		else:
			iron.bar(-axes[k - 4].normalized() * 1.4, axes[k - 4].normalized() * 1.4, axes[2], 0.3, 0.24, Iron.Paint.IRON if k == 4 else Iron.Paint.ORANGE)
		kinds.append(_paint(iron))
	for k in clampi(roundi(axes[0].length() * axes[1].length() / PIECE_M2), PIECES, MOST_PIECES):
		var spot := axes[0] * dice.randf_range(-0.45, 0.45) + axes[1] * dice.randf_range(-0.45, 0.45)
		var away := spot - at
		away -= axes[2] * away.dot(axes[2])
		var reach := away.length() / size.length()
		var shard := Shard.new()
		var view := MeshInstance3D.new()
		view.mesh = kinds[k % kinds.size()]
		shard.add_child(view)
		LoosePaint.wear(shard)
		shard.face = axes[2]
		parent.add_child(shard)
		shard.transform = place * Transform3D(Basis(), spot)
		shard.speed = carried * lerpf(0.75, 0.2, sqrt(reach)) * dice.randf_range(0.7, 1.1) \
			+ place.basis * away.normalized() * dice.randf_range(6.0, 15.0) + Vector3.UP * dice.randf_range(0.0, 6.0)
		shard.spin = Vector3(dice.randf_range(-8.0, 8.0), dice.randf_range(-6.0, 6.0), dice.randf_range(-8.0, 8.0))
