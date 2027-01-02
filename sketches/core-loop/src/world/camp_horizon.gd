extends RefCounted

# What Camp sees of the worlds: the dam, the mine's hoist and the high mast, far off over the canyon's mouth.
# They stand dark until their world is beaten. Then their lamps burn, every evening from then on.

const WORKS := [
	{"world": 1, "far": 1900.0, "bearing": 12.6},
	{"world": 2, "far": 1550.0, "bearing": 30.5},
	{"world": 3, "far": 2250.0, "bearing": 35.2},
	{"world": 4, "far": 2600.0, "bearing": -16.0},
]
const CONCRETE := Color(0.50, 0.44, 0.40)
const IRON := Color(0.20, 0.15, 0.14)
const ROCK := Color(0.40, 0.20, 0.14)

var lamps := {}


# One view for each work, and one more for its lamps; the far land draws them in its own air.
func views(home: Vector3) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for row: Dictionary in WORKS:
		var body := SurfaceTool.new()
		body.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lit: Array[Vector3] = [_dam, _hoist, _mast, _kiln][int(row.world) - 1].call(body)
		var turn := deg_to_rad(row.bearing)
		var at := Transform3D(Basis(Vector3.UP, -turn), Vector3(sin(turn), 0.0, -cos(turn)) * float(row.far))
		var work := _view("Work%d" % row.world, body.commit(), "camp_horizon", at)
		work.material_override.set_shader_parameter("home", home)
		var lamp := _view("Lamps%d" % row.world, _cards(lit), "camp_horizon_lamp", at)
		lamps[int(row.world)] = lamp
		out.append_array([work, lamp])
	return out


func light(beaten: Array) -> void:
	for world: int in lamps:
		lamps[world].visible = world in beaten


static func _view(label: String, mesh: Mesh, shader: String, at: Transform3D) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.transform = at
	var paint := ShaderMaterial.new()
	paint.shader = load("res://assets/park/camp/%s.gdshader" % shader)
	view.material_override = paint
	return view


# Each work is drawn with its front to Camp (+Z), on ground nobody sees behind the last ridge.
static func _dam(st: SurfaceTool) -> Array[Vector3]:
	const WIDE := 292.0
	const CREST := 152.0
	const BAYS := 15
	var lit: Array[Vector3] = []
	var wall := func(t: float) -> Vector3: return Vector3((t - 0.5) * WIDE, 0.0, -58.0 * sin(t * PI))
	for k in BAYS:
		var a: Vector3 = wall.call(float(k) / BAYS)
		var b: Vector3 = wall.call(float(k + 1) / BAYS)
		var open := k >= 5 and k <= 9
		var top := CREST - (15.0 if open else 0.0)
		_slab(st, a, b, -10.0, top, 12.0, CONCRETE)
		if open:
			_slab(st, a + Vector3.UP * 0.1, b, top + 1.5, CREST - 4.0, 2.0, IRON)
		_slab(st, a, b, CREST - 3.0, CREST + 1.5, 15.0, CONCRETE * 1.15)
		var pier := a + Vector3(0.0, 0.0, 7.0)
		_beam(st, pier + Vector3.UP * -10.0 + Vector3.BACK * 26.0, pier + Vector3.UP * (CREST - 8.0), 6.5, CONCRETE * 0.9)
		lit.append(a + Vector3(0.0, CREST + 6.0, 8.0))
	for t: float in [0.32, 0.68]:
		var foot: Vector3 = wall.call(t)
		_beam(st, foot + Vector3.UP * (CREST - 24.0), foot + Vector3.UP * (CREST + 21.0), 15.0, CONCRETE)
		_beam(st, foot + Vector3.UP * (CREST + 20.0), foot + Vector3.UP * (CREST + 24.0), 19.0, IRON)
		lit.append(foot + Vector3(0.0, CREST + 13.0, 10.0))
	# It closes a gorge: the rock it is let into stands higher than its crest on both sides.
	for side: float in [-1.0, 1.0]:
		_shoulder(st, side, WIDE * 0.5 - 6.0, CREST)
	for k in 3:
		lit.append(Vector3(-52.0 + k * 52.0, 100.0, -20.0))
	return lit


# A cliff that starts at the dam's end: a broken brow, a flat top, then ledges down to a long slope of talus.
static func _shoulder(st: SurfaceTool, side: float, from: float, crest: float) -> void:
	const STEP := 6.0
	var brow := func(out: float) -> float:
		var rough := 3.0 * sin(out * 0.045 + side) + 0.8 * sin(out * 0.31 + side * 2.0)
		var top := crest + lerpf(3.0, 30.0 if side > 0.0 else 17.0, smoothstep(0.0, 20.0, out))
		var first := 92.0 if side > 0.0 else 150.0
		top -= 52.0 * smoothstep(first, first + 16.0, out) + 118.0 * smoothstep(first + 34.0, first + 190.0, out)
		return top + rough
	for k in 58:
		var a := k * STEP
		var b := a + STEP
		var rows: Array[Array] = []
		for out: float in [a, b]:
			var x := side * (from + out)
			var high: float = brow.call(out)
			var face := 14.0 + 6.0 * sin(out * 0.13) - 20.0 * smoothstep(0.0, 40.0, out)
			rows.append([Vector3(x, high, -face), Vector3(x, high * 0.62, 6.0 - face), Vector3(x, high * 0.56, 16.0 - face), Vector3(x, -10.0, 95.0 - face)])
		for level in 3:
			var tint := ROCK * (1.35 + 0.03 * sin(k * 1.9) + 0.10 * sin(level * 2.0))
			var quad: Array[Vector3] = [rows[0][level], rows[1][level], rows[1][level + 1], rows[0][level + 1]]
			var way := (quad[3] - quad[0]).cross(quad[1] - quad[0]).normalized()
			st.set_normal((way * signf(way.z) + Vector3.BACK * 1.6).normalized())
			st.set_color(tint)
			for corner: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(quad[corner])


static func _hoist(st: SurfaceTool) -> Array[Vector3]:
	const TOP := 158.0
	var lit: Array[Vector3] = []
	var leg := func(side: Vector2, high: float) -> Vector3:
		var t := high / TOP
		return Vector3(side.x * lerpf(24.0, 9.0, t), high, side.y * lerpf(24.0, 9.0, t))
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for k in 4:
		_beam(st, leg.call(corners[k], 0.0), leg.call(corners[k], TOP), 5.0, IRON)
		for bay in 5:
			var low := bay * TOP / 5.0
			_beam(st, leg.call(corners[k], low), leg.call(corners[(k + 1) % 4], low + TOP / 5.0), 2.6, IRON)
			_beam(st, leg.call(corners[(k + 1) % 4], low), leg.call(corners[k], low + TOP / 5.0), 2.6, IRON)
			_beam(st, leg.call(corners[k], low + TOP / 5.0), leg.call(corners[(k + 1) % 4], low + TOP / 5.0), 3.2, IRON)
	# Back legs down to the winding house, the wheels on top.
	for x: float in [-9.0, 9.0]:
		_beam(st, Vector3(x, TOP, 0.0), Vector3(x + 88.0, 40.0, -10.0), 5.0, IRON)
		_beam(st, Vector3(x + 1.0, TOP + 9.0, 0.0), Vector3(x + 104.0, 66.0, -10.0), 1.1, IRON)
	_beam(st, Vector3(-17.0, TOP, 0.0), Vector3(17.0, TOP, 0.0), 6.0, IRON)
	for k in 18:
		var a := k * TAU / 18.0
		var b := (k + 1) * TAU / 18.0
		var hub := Vector3(0.0, TOP + 17.0, 0.0)
		_beam(st, hub + Vector3(cos(a), sin(a), 0.0) * 16.0, hub + Vector3(cos(b), sin(b), 0.0) * 16.0, 2.6, IRON)
		if k % 3 == 0:
			_beam(st, hub, hub + Vector3(cos(a), sin(a), 0.0) * 16.0, 1.5, IRON)
	_beam(st, Vector3(112.0, -5.0, -12.0), Vector3(112.0, 84.0, -12.0), 46.0, ROCK * 0.8)
	_beam(st, Vector3(-62.0, -5.0, 4.0), Vector3(-62.0, 74.0, 4.0), 34.0, IRON * 1.3)
	for at: Vector3 in [Vector3(-12.0, TOP + 2.0, 10.0), Vector3(12.0, TOP + 2.0, 10.0), Vector3(0.0, TOP + 38.0, 2.0), Vector3(-16.0, 98.0, 16.0),
			Vector3(16.0, 98.0, 16.0), Vector3(104.0, 72.0, 14.0), Vector3(120.0, 72.0, 14.0), Vector3(-62.0, 78.0, 24.0)]:
		lit.append(at)
	return lit


static func _mast(st: SurfaceTool) -> Array[Vector3]:
	const TOP := 268.0
	var lit: Array[Vector3] = []
	for k in 9:
		var low := k * TOP / 9.0
		_beam(st, Vector3(0.0, low, 0.0), Vector3(0.0, low + TOP / 9.0, 0.0), 15.0 - k * 1.4, IRON)
	for row: Array in [[112.0, 30.0], [168.0, 23.0], [214.0, 15.0]]:
		for k in 8:
			var a := k * TAU / 8.0
			var rim := Vector3(cos(a), 0.0, sin(a)) * float(row[1])
			_beam(st, Vector3(0.0, row[0] - 16.0, 0.0), rim + Vector3.UP * float(row[0]), 1.8, IRON)
			_beam(st, rim + Vector3.UP * float(row[0]), Vector3(cos(a + TAU / 8.0), 0.0, sin(a + TAU / 8.0)) * float(row[1]) + Vector3.UP * float(row[0]), 3.4, IRON)
		for side: float in [-1.0, 1.0]:
			lit.append(Vector3(side * float(row[1]), float(row[0]) + 5.0, 4.0))
			_beam(st, Vector3(side * float(row[1]), row[0], 0.0), Vector3(side * (float(row[1]) + 96.0), 20.0, 0.0), 1.0, IRON)
	# Sails of the high world, furled along two yards.
	for row: Array in [[190.0, 34.0], [140.0, 44.0]]:
		_beam(st, Vector3(-float(row[1]), row[0], 6.0), Vector3(float(row[1]), float(row[0]) + 6.0, 6.0), 3.0, IRON)
	lit.append(Vector3(0.0, TOP + 5.0, 4.0))
	return lit


static func _kiln(st: SurfaceTool) -> Array[Vector3]:
	const STACK := 210.0
	const RING_Y := 148.0
	const RING_R := 34.0
	var lit: Array[Vector3] = []
	_slab(st, Vector3(-92.0, 0.0, 0.0), Vector3(92.0, 0.0, 0.0), -10.0, 62.0, 28.0, ROCK)
	_slab(st, Vector3(-68.0, 0.0, 6.0), Vector3(68.0, 0.0, 6.0), 62.0, 96.0, 20.0, CONCRETE)
	for side: float in [-1.0, 1.0]:
		var x := side * 54.0
		for k in 6:
			var low := 60.0 + k * (STACK - 60.0) / 6.0
			var high := 60.0 + (k + 1) * (STACK - 60.0) / 6.0
			_beam(st, Vector3(x, low, 0.0), Vector3(x, high, 0.0), 18.0 - k * 1.6, IRON)
		_beam(st, Vector3(x - 10.0, STACK - 4.0, 0.0), Vector3(x + 10.0, STACK - 4.0, 0.0), 6.0, IRON)
		lit.append(Vector3(x, STACK + 6.0, 8.0))
		lit.append(Vector3(x, 128.0, 14.0))
	var hub := Vector3(0.0, RING_Y, 6.0)
	_beam(st, Vector3(0.0, 90.0, 6.0), hub - Vector3.UP * RING_R, 10.0, IRON)
	for k in 16:
		var a := k * TAU / 16.0
		var b := (k + 1) * TAU / 16.0
		_beam(st, hub + Vector3(cos(a), sin(a), 0.0) * RING_R, hub + Vector3(cos(b), sin(b), 0.0) * RING_R, 4.4, IRON)
		if k % 4 == 0:
			lit.append(hub + Vector3(cos(a), sin(a), 0.0) * (RING_R + 4.0) + Vector3.BACK * 6.0)
	for x: float in [-28.0, 0.0, 28.0]:
		lit.append(Vector3(x, 78.0, 18.0))
	return lit


# A wall between two points on the ground.
static func _slab(st: SurfaceTool, a: Vector3, b: Vector3, low: float, high: float, thick: float, colour: Color) -> void:
	var along := (b - a).normalized()
	var lie := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), Vector3((a.x + b.x) * 0.5, (low + high) * 0.5, (a.z + b.z) * 0.5))
	_block(st, lie, Vector3(a.distance_to(b), high - low, thick), colour)


static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, wide: float, colour: Color) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	_block(st, Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5), Vector3(wide, a.distance_to(b), wide), colour)


static func _block(st: SurfaceTool, lie: Transform3D, size: Vector3, colour: Color) -> void:
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 1.0
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				st.set_normal(lie.basis * n)
				st.set_color(colour)
				st.add_vertex(lie * ((n + u * corner.x + v * corner.y) * size * 0.5))


static func _cards(lit: Array[Vector3]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in lit.size():
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(corner)
			st.set_uv2(Vector2(13.0 + 5.0 * absf(sin(k * 2.3)), float(k) / lit.size()))
			st.add_vertex(lit[k])
	return st.commit()
