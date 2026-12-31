extends RefCounted

# The timber, iron, canvas and paint of the throwing machines, and what cuts and welds them. All pieces of one
# material on one moving part end up in one surface. Only a picture: nothing here is solid.

const Palette := preload("res://src/core/palette.gd")

const PBR := "res://assets/textures/pbr/"
const WORN_PLATE := "res://assets/textures/rusted-salvaged-plate-worn.webp"
# One arrow of the canvas, along the belt.
const ARROW_GAP := 3.5
const CANVAS_PX := 192
const CANVAS := Color(0.36, 0.32, 0.27)
const CREAM := Color("f7f1e3")
# How light a piece is on its faces and on its cut edges: iron and timber are rubbed bright there, paint is rubbed off.
const RUBBED := [Color(0.72, 0.72, 0.72), Color.WHITE]
const PAINTED := [Color.WHITE, Color(0.42, 0.33, 0.25)]
const IRON := "nb3_w2_quarry_iron"
const POST := "w2_timber_post"
const FACE := "throw_face"
const EDGE := "throw_edge"

var _paint := {}


## The pictures of iron() and of post(), for whoever asks for them before they are needed.
static func iron_files() -> Array[String]:
	return _files(IRON)


static func post_files() -> Array[String]:
	return _files(POST)


static func _files(scan: String) -> Array[String]:
	var out: Array[String] = []
	for map in ["albedo", "normal", "roughness"]:
		out.append(PBR + scan + "_%s.png" % map)
	return out


# Beams that lie, posts that stand: the grain runs along both.
func beam() -> StandardMaterial3D:
	return _scanned("w2_timber_beam", Color(0.95, 1.2, 1.55), 3.0, 0.0, 0.88)


func post() -> StandardMaterial3D:
	return _scanned(POST, Color(0.95, 1.2, 1.55), 3.0, 0.0, 0.88)


func iron() -> StandardMaterial3D:
	return _scanned(IRON, Color(0.5, 0.55, 0.61), 2.6, 0.25, 0.8)


func ore() -> StandardMaterial3D:
	return _scanned("nb3_w2_cinder_slag", Color(0.8, 0.8, 0.76), 3.4, 0.0, 0.95)


# Worn cream paint on iron or board: what a player can use.
func cream() -> StandardMaterial3D:
	if _paint.has("cream"):
		return _paint["cream"]
	var mat := _surface("cream", "nb3_rusted_salvaged_plate_worn", CREAM, 4.0, 0.0, 0.8)
	if ResourceLoader.exists(WORN_PLATE):
		mat.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
	return mat


# The same paint where the sun does not reach, with a little light of its own.
func cream_lit() -> StandardMaterial3D:
	if not _paint.has("cream_lit"):
		var mat := cream().duplicate() as StandardMaterial3D
		mat.emission_enabled = true
		mat.emission = CREAM
		mat.emission_energy_multiplier = 0.4
		_paint["cream_lit"] = mat
	return _paint["cream_lit"]


func lamp_lit(glow: float) -> StandardMaterial3D:
	return Palette.solid(Palette.AMBER, glow, false)


func lamp_dark() -> StandardMaterial3D:
	return Palette.solid(Color(0.17, 0.13, 0.08), 0.0, false)


# Canvas with cream arrows painted on it. Shifting its texture runs both along together.
func canvas() -> StandardMaterial3D:
	if _paint.has("canvas"):
		return _paint["canvas"]
	var mat := _surface("canvas", "nb3_w3_sailcloth_canopy", Color.WHITE, 1.0, 0.0, 0.95)
	mat.uv1_triplanar = false
	mat.albedo_texture = _arrow_cloth()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _scanned(id: String, tint: Color, metres: float, metal: float, rough: float) -> StandardMaterial3D:
	return _paint[id] if _paint.has(id) else _surface(id, id, tint, metres, metal, rough)


# A scanned surface under this colour, kept as `key`. Without the picture files only its colour is left.
func _surface(key: String, scan: String, tint: Color, metres: float, metal: float, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "throw_" + key
	mat.albedo_color = tint
	mat.metallic = metal
	mat.roughness = rough
	mat.vertex_color_use_as_albedo = true
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / metres
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(PBR + scan + "_albedo.png"):
		mat.albedo_texture = load(PBR + scan + "_albedo.png")
	mat.normal_texture = Palette.look_normal(scan.trim_prefix("nb3_")) if scan.begins_with("nb3_") else _picture(scan + "_normal.png")
	mat.normal_enabled = mat.normal_texture != null
	mat.roughness_texture = Palette.look_roughness(scan.trim_prefix("nb3_")) if scan.begins_with("nb3_") else _picture(scan + "_roughness.png")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	var shades: Array = PAINTED if key == "cream" else RUBBED
	mat.set_meta(FACE, shades[0])
	mat.set_meta(EDGE, shades[1])
	_paint[key] = mat
	return mat


static func _picture(file: String) -> Texture2D:
	return load(PBR + file) if ResourceLoader.exists(PBR + file) else null


# One arrow, worn where the ore rubs it, on dusty cloth with a sewn seam.
static func _arrow_cloth() -> ImageTexture:
	var image := Image.create_empty(CANVAS_PX, CANVAS_PX, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 1910
	noise.frequency = 0.045
	noise.fractal_octaves = 2
	for y in CANVAS_PX:
		var v := (y + 0.5) / CANVAS_PX
		for x in CANVAS_PX:
			var u := (x + 0.5) / CANVAS_PX
			var worn := noise.get_noise_2d(x, y)
			var weave := 0.06 if ((x >> 1) + (y >> 1)) % 2 == 0 else -0.03
			var tone := CANVAS * (1.0 + worn * 0.14 + weave)
			if u < 0.03 or v < 0.035 or v > 0.965:
				tone *= 0.55
			# The point of the arrow runs ahead of its two ends.
			var back := absf(v - 0.5) * 0.9
			if absf(v - 0.5) < 0.39 and u > 0.6 - back and u < 0.86 - back:
				tone = tone.lerp(CREAM, clampf(0.96 - maxf(worn, 0.0) * 0.45, 0.6, 0.96))
			image.set_pixel(x, y, Color(tone, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# The pieces of one part. `tint` shades a whole piece, its cut edges are worn lighter.
class Weld:
	extends RefCounted

	var _skins := {}

	func box(mat: Material, size: Vector3, at: Vector3, turn := Basis.IDENTITY, tint := Color.WHITE) -> void:
		var half := size * 0.5
		var cut := clampf(minf(size.x, minf(size.y, size.z)) * 0.14, 0.015, 0.07)
		var place := Transform3D(turn, at)
		for axis in 3:
			var one := (axis + 1) % 3
			var two := (axis + 2) % 3
			for side: float in [-1.0, 1.0]:
				var face := []
				for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					face.append(place * _corner(half, cut, axis, side, c, one, two))
				var n := Vector3.ZERO
				n[axis] = side
				quad(mat, face, turn * n, tint)
				# The bevel this face shares with the next one round.
				for other: float in [-1.0, 1.0]:
					var edge := []
					for c: Array in [[axis, -1.0], [axis, 1.0], [one, 1.0], [one, -1.0]]:
						var p := Vector3.ZERO
						p[two] = c[1] * (half[two] - cut)
						p[axis] = side * (half[axis] if c[0] == axis else half[axis] - cut)
						p[one] = other * (half[one] - cut if c[0] == axis else half[one])
						edge.append(place * p)
					n = Vector3.ZERO
					n[axis] = side
					n[one] = other
					quad(mat, edge, (turn * n).normalized(), tint, EDGE)
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					var s := Vector3(x, y, z)
					var inner := half - Vector3.ONE * cut
					var tip := []
					for axis in 3:
						var p := inner
						p[axis] = half[axis]
						tip.append(place * (p * s))
					_tri(mat, tip[0], tip[1], tip[2], (turn * s).normalized(), tint, EDGE)

	static func _corner(half: Vector3, cut: float, axis: int, side: float, c: Vector2, one: int, two: int) -> Vector3:
		var p := Vector3.ZERO
		p[axis] = side * half[axis]
		p[one] = c.x * (half[one] - cut)
		p[two] = c.y * (half[two] - cut)
		return p

	# A squared timber or bar between two places. `wide` lies level, `deep` across it.
	func bar(mat: Material, a: Vector3, b: Vector3, wide: float, deep: float, tint := Color.WHITE) -> void:
		box(mat, Vector3(wide, a.distance_to(b), deep), (a + b) * 0.5, _along(b - a), tint)

	func rod(mat: Material, a: Vector3, b: Vector3, radius: float, sides := 12, tint := Color.WHITE, head := -1.0) -> void:
		var turn := _along(b - a)
		var far := radius if head < 0.0 else head
		for k in sides:
			var p := turn * Vector3.RIGHT.rotated(Vector3.UP, TAU * k / sides)
			var q := turn * Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / sides)
			_smooth(mat, [a + p * radius, a + q * radius, b + q * far, b + p * far], [p, q, q, p], tint)
			_tri(mat, b, b + p * far, b + q * far, turn.y, tint)
			_tri(mat, a, a + p * radius, a + q * radius, -turn.y, tint)

	# A flat iron hoop about `axis`, or a piece of one. `flat` is where it starts.
	func hoop(mat: Material, at: Vector3, axis: Vector3, flat: Vector3, inner: float, outer: float, wide: float, parts := 28, sweep := TAU, tint := Color.WHITE) -> void:
		var half := axis * wide * 0.5
		for k in parts:
			var p := flat.rotated(axis, sweep * k / parts)
			var q := flat.rotated(axis, sweep * (k + 1) / parts)
			var mid := (p + q).normalized()
			quad(mat, [at + p * outer - half, at + q * outer - half, at + q * outer + half, at + p * outer + half], mid, tint, EDGE)
			quad(mat, [at + p * inner - half, at + q * inner - half, at + q * inner + half, at + p * inner + half], -mid, tint)
			for side: float in [-1.0, 1.0]:
				quad(mat, [at + p * inner + half * side, at + q * inner + half * side, at + q * outer + half * side, at + p * outer + half * side], axis * side, tint)

	func disc(mat: Material, at: Vector3, radius: float, sides := 32, tint := Color.WHITE) -> void:
		for k in sides:
			var p := Vector3.RIGHT.rotated(Vector3.BACK, TAU * k / sides) * radius
			var q := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (k + 1) / sides) * radius
			_tri(mat, at, at + p, at + q, Vector3.BACK, tint)

	# A coil spring along z.
	func coil(mat: Material, from: Vector3, long: float, radius: float, thick: float, turns: float, tint := Color.WHITE) -> void:
		var steps := roundi(turns * 16.0)
		var rings := []
		for i in steps + 1:
			var a := TAU * turns * i / steps
			var out := Vector3(cos(a), sin(a), 0.0)
			var ring := []
			for k in 8:
				var b := TAU * k / 8.0
				var n := out * cos(b) + Vector3.BACK * sin(b)
				ring.append([from + out * radius + Vector3.BACK * (long * i / steps) + n * thick, n])
			rings.append(ring)
		for i in steps:
			for k in 8:
				var j := (k + 1) % 8
				var four := [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
				_smooth(mat, four.map(func(e): return e[0]), four.map(func(e): return e[1]), tint)

	func rivets(mat: Material, a: Vector3, b: Vector3, count: int, out: Vector3, radius := 0.09) -> void:
		var turn := _along(out)
		for i in count:
			var at := a.lerp(b, (i + 0.5) / count)
			for k in 6:
				var p := turn * Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 6.0)
				var q := turn * Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / 6.0)
				_tri(mat, at + out * radius * 0.7, at + p * radius, at + q * radius, (p + q + out).normalized(), Color.WHITE, EDGE)

	# Broken rock: flat faces, no two alike.
	func lump(mat: Material, at: Vector3, radius: float, turn: int, tint: Color) -> void:
		var rough := func(k: int) -> float: return radius * (0.62 + 0.38 * absf(sin(k * 37.0 + turn * 11.0 + 3.0)))
		var ring := func(k: int, up: float, wide: float, first: int) -> Vector3:
			return Vector3(wide, up, 0.0).rotated(Vector3.UP, TAU * k / 5.0 + turn) * rough.call(k % 5 + first)
		for k in 5:
			var faces := [[Vector3.UP * rough.call(10), ring.call(k, 0.45, 0.8, 0), ring.call(k + 1, 0.45, 0.8, 0)],
				[ring.call(k, 0.45, 0.8, 0), ring.call(k + 1, 0.45, 0.8, 0), ring.call(k, -0.5, 0.95, 5)],
				[ring.call(k + 1, 0.45, 0.8, 0), ring.call(k, -0.5, 0.95, 5), ring.call(k + 1, -0.5, 0.95, 5)]]
			for f: Array in faces:
				var n: Vector3 = (f[1] - f[0]).cross(f[2] - f[0]).normalized()
				if n.dot(f[0] + f[1] + f[2]) < 0.0:
					n = -n
				_tri(mat, at + f[0], at + f[1], at + f[2], n, tint)

	func quad(mat: Material, p: Array, n: Vector3, tint := Color.WHITE, shade := FACE) -> void:
		_tri(mat, p[0], p[1], p[2], n, tint, shade)
		_tri(mat, p[0], p[2], p[3], n, tint, shade)

	func _smooth(mat: Material, p: Array, n: Array, tint: Color) -> void:
		for three: Array in [[0, 1, 2], [0, 2, 3]]:
			_put(mat, three.map(func(i): return p[i]), three.map(func(i): return n[i]), tint)

	func _tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, n: Vector3, tint: Color, shade := FACE) -> void:
		_put(mat, [a, b, c], [n, n, n], tint, shade)

	# Godot shows the face whose corners run clockwise to the eye.
	func _put(mat: Material, p: Array, n: Array, tint: Color, shade := FACE) -> void:
		var tone: Color = tint * (mat.get_meta(shade, Color.WHITE) as Color)
		if not _skins.has(mat):
			_skins[mat] = Seams.new()
		var skin: Seams = _skins[mat]
		for i: int in ([0, 1, 2] if (p[1] - p[0]).cross(p[2] - p[0]).dot(n[0]) < 0.0 else [0, 2, 1]):
			skin.points.append(p[i])
			skin.normals.append(n[i])
			skin.tints.append(tone)

	static func _along(way: Vector3) -> Basis:
		var up := way.normalized()
		var side := up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.UP).normalized()
		return Basis(side, up, side.cross(up))

	func mesh() -> ArrayMesh:
		var out := ArrayMesh.new()
		for mat: Material in _skins:
			var skin: Seams = _skins[mat]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = skin.points
			arrays[Mesh.ARRAY_NORMAL] = skin.normals
			arrays[Mesh.ARRAY_COLOR] = skin.tints
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			out.surface_set_material(out.get_surface_count() - 1, mat)
		return out

	func mount(parent: Node3D, label: String) -> MeshInstance3D:
		var view := MeshInstance3D.new()
		view.name = label
		view.mesh = mesh()
		parent.add_child(view)
		return view


class Seams:
	extends RefCounted

	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()


# An endless band round two drums that stand `reach` either side of the middle.
static func band(mat: Material, reach: float, radius: float, low: float, high: float) -> ArrayMesh:
	var line := [[Vector2(-reach, radius), Vector2(0, 1)], [Vector2(reach, radius), Vector2(0, 1)]]
	for k in range(1, 9):
		var out := Vector2(sin(PI * k / 8.0), cos(PI * k / 8.0))
		line.append([Vector2(reach, 0.0) + out * radius, out])
	line.append([Vector2(-reach, -radius), Vector2(0, -1)])
	for k in range(1, 9):
		var out := -Vector2(sin(PI * k / 8.0), cos(PI * k / 8.0))
		line.append([Vector2(-reach, 0.0) + out * radius, out])
	var long := 4.0 * reach + TAU * radius
	var arrows := roundf(long / ARROW_GAP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gone := 0.0
	for i in line.size() - 1:
		var next: float = gone + line[i][0].distance_to(line[i + 1][0])
		for corner: Array in [[i, high, gone, 0.0], [i + 1, high, next, 0.0], [i + 1, low, next, 1.0], [i, high, gone, 0.0], [i + 1, low, next, 1.0], [i, low, gone, 1.0]]:
			var at: Array = line[corner[0]]
			st.set_normal(Vector3(at[1].x, 0.0, at[1].y))
			st.set_color(Color.WHITE)
			st.set_uv(Vector2(corner[2] / long * arrows, corner[3]))
			st.add_vertex(Vector3(at[0].x, corner[1], at[0].y))
		gone = next
	st.set_material(mat)
	return st.commit()
