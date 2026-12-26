extends RefCounted
## A pile of plates that becomes one draw. Every piece is made of flat or bent plates that carry their own size in
## metres. assets/shaders/works_steel.gdshader puts paint, seams, rivets and rust on them from that, and
## works_concrete.gdshader reads the same plates as poured panels.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const STEEL := preload("res://assets/shaders/works_steel.gdshader")
const CONCRETE := preload("res://assets/shaders/works_concrete.gdshader")
const GLASS := preload("res://assets/shaders/works_glass.gdshader")
const SCANS := preload("res://assets/textures/surfaces/works_ah.webp")
const SCAN_RELIEF := preload("res://assets/textures/surfaces/works_nr.webp")
const WEAR := preload("res://assets/textures/pbr/works_steel_wear.webp")
const DENTS := preload("res://assets/textures/pbr/works_steel_dents.webp")

enum Paint { TEAL, CREAM, ORANGE, IRON, PRIMER, YELLOW }
enum Rivets { NONE, EDGE, ROWS, GRID }
## What the shaders of steel and concrete call SHELL.
const SHELL := 4
enum Scan { STAINED, LAYERS, BOARDS, CRACKED }

const PAINTS := [Color(0.24, 0.52, 0.50), Color(0.86, 0.82, 0.72), Color(0.94, 0.56, 0.26),
	Color(0.42, 0.50, 0.50), Color(0.50, 0.30, 0.22), Color(0.86, 0.62, 0.16)]
## Far from every edge, so a round bar shows no seam.
const NO_EDGE := Vector2(400.0, 400.0)

static var _steel: ShaderMaterial
static var _bleached: ShaderMaterial
static var _concrete: ShaderMaterial
static var _glass: ShaderMaterial

var at := PackedVector3Array()
var normal := PackedVector3Array()
var tangent := PackedFloat32Array()
var place := PackedVector2Array()
var size := PackedVector2Array()
var plate := PackedColorArray()
var way := PackedFloat32Array()
var lane := PackedFloat32Array()
var index := PackedInt32Array()

## How much daylight reaches this pile: 1 outdoors, little in a closed hall.
var daylight := 1.0
## 1 where the water on a ridden face covers the whole plate.
var sheet := 0.0
## Whether what is piled up next hangs outside a channel, as `shell` marks it.
var outside := false

var _dice: RandomNumberGenerator


func _init(dice: RandomNumberGenerator) -> void:
	_dice = dice


static func reset() -> void:
	_steel = null
	_bleached = null
	_concrete = null
	_glass = null


static func steel() -> ShaderMaterial:
	if not is_instance_valid(_steel):
		_steel = _painted("works_steel", PackedColorArray(PAINTS))
	return _steel


## The same steel where a wall stands in the shade of the dam all day: its teal and its cream are bleached and chalky, and it
## takes more of the daylight that the ground throws back, so that its shape can be read from its dark side.
static func bleached() -> ShaderMaterial:
	if not is_instance_valid(_bleached):
		var paints := PackedColorArray(PAINTS)
		paints[Paint.TEAL] = Color("6f9088")
		paints[Paint.CREAM] = Color("d6cbae")
		paints[Paint.IRON] = Color("8d9a94")
		_bleached = _painted("works_steel_bleached", paints)
		_bleached.set_shader_parameter("age", 0.24)
		_bleached.set_shader_parameter("shade_fill", 1.4)
	return _bleached


static func _painted(title: String, paints: PackedColorArray) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = STEEL
	out.resource_name = title
	out.set_shader_parameter("wear_tex", WEAR)
	out.set_shader_parameter("lens_fade", LoosePaint.WHOLE)
	out.set_shader_parameter("dents_tex", DENTS)
	out.set_shader_parameter("paints", paints)
	return out


static func concrete() -> ShaderMaterial:
	if not is_instance_valid(_concrete):
		_concrete = ShaderMaterial.new()
		_concrete.shader = CONCRETE
		_concrete.resource_name = "works_concrete"
		_concrete.set_shader_parameter("surface_ah", SCANS)
		_concrete.set_shader_parameter("surface_nr", SCAN_RELIEF)
		_concrete.set_shader_parameter("wear_tex", WEAR)
	return _concrete


static func glass() -> ShaderMaterial:
	if not is_instance_valid(_glass):
		_glass = ShaderMaterial.new()
		_glass.shader = GLASS
		_glass.resource_name = "works_glass"
		_glass.set_shader_parameter("wear_tex", WEAR)
	return _glass


## A new concrete panel's colour: its own number, its scan, how open it lies, and whether it is a painted deck.
func pour(scan: Scan, open := 1.0, deck := false) -> Color:
	return Color(_dice.randf(), scan / 8.0, open * daylight, 0.125 if deck else 0.0)


## A pane of glass. `lit` when the day stands behind it.
func pane(lit: bool, number := _dice.randf()) -> Color:
	return Color(number, 1.0 if lit else 0.0, 1.0, 1.0)


## A new plate's colour: its own number, its rivets, how open it lies and its paint.
func tone(rivets: Rivets, paint: Paint, open := 1.0) -> Color:
	return Color(_dice.randf(), rivets / 8.0, open * daylight, paint / 8.0)


## The same plate on the outside of a channel, which OpenShell opens up. In concrete, the narrow side of a buttress,
## which opens with the wall it stands on.
static func shell(look: Color) -> Color:
	return Color(look.r, look.g + SHELL / 8.0, look.b, look.a)


func point(p: Vector3, n: Vector3, along: Vector3, across: Vector3, uv: Vector2, of: Vector2, look: Color) -> int:
	at.append(p)
	normal.append(n)
	tangent.append(along.x)
	tangent.append(along.y)
	tangent.append(along.z)
	tangent.append(1.0 if n.cross(along).dot(across) > 0.0 else -1.0)
	place.append(uv)
	size.append(of)
	plate.append(shell(look) if outside and look.g < SHELL / 8.0 else look)
	return at.size() - 1


## A point of a face that balls or water run on: where it lies along the channel and across it, and `rub`, the lanes.
func ridden(p: Vector3, n: Vector3, along: Vector3, across: Vector3, uv: Vector2, of: Vector2, look: Color, run: float,
		aside: float, rub: Vector4) -> int:
	for v: float in [run, aside, 1.0, sheet]:
		way.append(v)
	for v: float in [rub.x, rub.y, rub.z, rub.w]:
		lane.append(v)
	return point(p, n, along, across, uv, of, look)


func quad(a: int, b: int, c: int, d: int) -> void:
	var facing := (at[c] - at[a]).cross(at[b] - at[a]).dot(normal[a])
	index.append(a)
	index.append(b if facing > 0.0 else c)
	index.append(c if facing > 0.0 else b)
	index.append(a)
	index.append(c if facing > 0.0 else d)
	index.append(d if facing > 0.0 else c)


## A flat plate from a corner, seen from the side `out` points to.
func flat(corner: Vector3, along: Vector3, across: Vector3, out: Vector3, look: Color) -> void:
	var n := along.cross(across).normalized()
	if n.dot(out) < 0.0:
		n = -n
	var of := Vector2(along.length(), across.length())
	var x := along / of.x
	var y := across / of.y
	quad(point(corner, n, x, y, Vector2.ZERO, of, look), point(corner + along, n, x, y, Vector2(of.x, 0.0), of, look),
		point(corner + along + across, n, x, y, of, of, look), point(corner + across, n, x, y, Vector2(0.0, of.y), of, look))


## A plate between four corners in order round its edge, for neighbours that meet in a mitre.
func mitred(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, look: Color) -> void:
	var n := (b - a).cross(d - a).normalized()
	if n.dot(out) < 0.0:
		n = -n
	var of := Vector2(a.distance_to(b), a.distance_to(d))
	var x := (b - a) / of.x
	var y := (d - a) / of.y
	quad(point(a, n, x, y, Vector2.ZERO, of, look), point(b, n, x, y, Vector2(of.x, 0.0), of, look),
		point(c, n, x, y, of, of, look), point(d, n, x, y, Vector2(0.0, of.y), of, look))


## A number between 0 and 1 from the pile's own dice.
func roll() -> float:
	return _dice.randf()


## A torn piece of plate through four points that need not lie in one plane: `a` to `b` is the edge it hung on.
func torn(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, paint: Paint) -> void:
	var look := tone(Rivets.NONE, paint)
	var x := (b - a).normalized()
	var y := (out.cross(x)).normalized()
	var ends := PackedInt32Array()
	for p: Vector3 in [a, b, d, c]:
		var n := (b - a).cross(c - a).normalized()
		ends.append(point(p, n if n.dot(out) > 0.0 else -n, x, y, Vector2((p - a).dot(x), (p - a).dot(y)) + NO_EDGE * 0.5, NO_EDGE, look))
	quad(ends[0], ends[1], ends[2], ends[3])


## A bar with an I section between two points. `up` is the way its web stands.
func bar(a: Vector3, b: Vector3, up: Vector3, wide: float, deep: float, paint := Paint.IRON, open := 0.8) -> void:
	var along := b - a
	var side := along.cross(up).normalized()
	var stand := side.cross(along).normalized()
	var flange := tone(Rivets.ROWS, paint, open)
	var web := tone(Rivets.EDGE if deep > 0.45 else Rivets.NONE, paint, open * 0.9)
	var thick := 0.035
	for way_out: float in [-1.0, 1.0]:
		var far := stand * way_out * deep * 0.5
		var near := stand * way_out * (deep * 0.5 - thick)
		flat(a + far - side * wide * 0.5, along, side * wide, stand * way_out, flange)
		flat(a + near - side * wide * 0.5, along, side * wide, -stand * way_out, flange)
		for edge: float in [-1.0, 1.0]:
			flat(a + near + side * edge * wide * 0.5, along, far - near, side * edge, web)
		flat(a - stand * deep * 0.5 + side * way_out * 0.02, along, stand * deep, side * way_out, web)


## A flat bar, drawn as a thin box.
func strap(a: Vector3, b: Vector3, out: Vector3, wide: float, paint := Paint.IRON) -> void:
	var along := b - a
	var side := along.cross(out).normalized()
	var face := side.cross(along).normalized()
	var look := tone(Rivets.NONE, paint, 0.85)
	for way_out: float in [-1.0, 1.0]:
		flat(a - side * wide * 0.5 + face * way_out * 0.015, along, side * wide, face * way_out, look)
		flat(a + side * way_out * wide * 0.5 - face * 0.015, along, face * 0.03, side * way_out, look)


## A box of plates, `half` metres each way from its middle along the axes of `turn`.
func box(middle: Vector3, half: Vector3, turn: Basis, paint: Paint, rivets := Rivets.EDGE, open := 0.9) -> void:
	for axis in 3:
		var out := turn[axis]
		var x := turn[posmod(axis + 1, 3)]
		var y := turn[posmod(axis + 2, 3)]
		var wide := half[posmod(axis + 1, 3)]
		var tall := half[posmod(axis + 2, 3)]
		# The long side of a plate runs along its U, where the shader scores it.
		if tall > wide:
			var swap := x
			x = y
			y = swap
			var other := wide
			wide = tall
			tall = other
		for way_out: float in [-1.0, 1.0]:
			flat(middle + out * way_out * half[axis] - x * wide - y * tall, x * wide * 2.0, y * tall * 2.0, out * way_out,
				tone(rivets, paint, open if out.y * way_out > -0.5 else open * 0.7))


func gusset(middle: Vector3, along: Vector3, out: Vector3, wide: float, tall: float, paint := Paint.IRON) -> void:
	var x := along.normalized()
	var y := out.cross(x).normalized()
	var look := tone(Rivets.GRID, paint, 0.85)
	for way_out: float in [-1.0, 1.0]:
		flat(middle + out * way_out * 0.2 - x * wide * 0.5 - y * tall * 0.5, x * wide, y * tall, out * way_out, look)


## Four corner angles held together by crossed flats, as the bridges of the time were built.
func laced(foot: Vector3, head: Vector3, side: Vector3, ahead: Vector3, thick: float, paint := Paint.IRON) -> void:
	var half := thick * 0.5
	var up := head - foot
	var corner := thick * 0.19
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var edge := foot + side * x * half + ahead * z * half
			var look := tone(Rivets.ROWS, paint, 0.9)
			flat(edge, up, -side * x * corner, ahead * z, look)
			flat(edge, up, -ahead * z * corner, side * x, look)
			flat(edge - ahead * z * 0.03, up, -side * x * corner, -ahead * z, look)
			flat(edge - side * x * 0.03, up, -ahead * z * corner, -side * x, look)
	var rungs := maxi(2, roundi(up.length() / (thick * 1.17)))
	for face in 4:
		var out: Vector3 = [side, -side, ahead, -ahead][face]
		var wide := ahead if face < 2 else side
		var reach := half - 0.1
		for k in rungs:
			var low := foot + up * (float(k) / rungs) + out * (half - 0.05)
			var high := foot + up * (float(k + 1) / rungs) + out * (half - 0.05)
			strap(low - wide * reach, high + wide * reach, out, thick * 0.11, paint)
			strap(low + wide * reach - out * 0.03, high - wide * reach - out * 0.03, out, thick * 0.11, paint)
		for end: float in [0.0, 1.0]:
			var y := foot + up * end - up.normalized() * (thick * end)
			flat(y + out * (half + 0.012) - wide * half, wide * half * 2.0, up.normalized() * thick, out,
				tone(Rivets.GRID, paint, 0.9))


## A round bar, cable or drum along a line of points, each with its own radius.
func round_bar(line: PackedVector3Array, radii: PackedFloat32Array, sides: int, paint: Paint, open := 0.9) -> void:
	var look := tone(Rivets.NONE, paint, open)
	var side := Vector3.UP.cross(line[1] - line[0])
	if side.length() < 0.001:
		side = Vector3.RIGHT
	var run := 0.0
	var rings := []
	for i in line.size():
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		side = (side - along * side.dot(along)).normalized()
		var other := along.cross(side)
		if i > 0:
			run += line[i].distance_to(line[i - 1])
		var ring := PackedInt32Array()
		for k in sides + 1:
			var turn := TAU * k / sides
			var out := side * cos(turn) + other * sin(turn)
			ring.append(point(line[i] + out * radii[i], out, along, other * cos(turn) - side * sin(turn),
				Vector2(run, turn * radii[i]) + NO_EDGE * 0.5, NO_EDGE, look))
		rings.append(ring)
	for i in line.size() - 1:
		for k in sides:
			quad(rings[i][k], rings[i + 1][k], rings[i + 1][k + 1], rings[i][k + 1])
	for end: int in [0, line.size() - 1]:
		if radii[end] < 0.06:
			continue
		var out := (line[end] - line[1 if end == 0 else end - 1]).normalized()
		for k in range(0, sides, 2):
			var corners := PackedInt32Array()
			for p: Vector3 in [line[end], at[rings[end][k]], at[rings[end][k + 1]], at[rings[end][k + 2 if k + 2 <= sides else k + 1]]]:
				corners.append(point(p, out, side, out.cross(side), Vector2((p - line[end]).dot(side), (p - line[end]).dot(out.cross(side))) + NO_EDGE * 0.5,
					NO_EDGE, look))
			quad(corners[0], corners[1], corners[2], corners[3])


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = normal
	arrays[Mesh.ARRAY_TANGENT] = tangent
	arrays[Mesh.ARRAY_TEX_UV] = place
	arrays[Mesh.ARRAY_TEX_UV2] = size
	arrays[Mesh.ARRAY_COLOR] = plate
	arrays[Mesh.ARRAY_INDEX] = index
	var format := 0
	if not way.is_empty():
		arrays[Mesh.ARRAY_CUSTOM0] = way
		arrays[Mesh.ARRAY_CUSTOM1] = lane
		format = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT \
			| Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	return out


## Adds what was piled up to `parent` as one draw, seen from as far as `reach` (0 is any distance).
func show(parent: Node3D, reach := 0.0, material := steel()) -> void:
	if index.is_empty():
		return
	var view := MeshInstance3D.new()
	view.mesh = mesh()
	view.material_override = material
	view.visibility_range_end = reach
	parent.add_child(view)
