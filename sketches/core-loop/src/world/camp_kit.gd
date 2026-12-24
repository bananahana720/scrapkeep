extends RefCounted

# Puts salvage together: bars, plates and rods of a few materials, drawn as one mesh for each
# material, with a plain solid shape where a ball can meet them.

const Recipes := preload("res://src/world/park/park_recipes.gd")

const FlashGuard := preload("res://src/core/flash_guard.gd")

const SCRAP := "res://assets/park/camp/camp_scrap.gdshader"
const CLOTH := "res://assets/park/camp/camp_cloth.gdshader"
const PLATE := "res://assets/textures/rusted-salvaged-plate-worn.webp"
const SOOT := Color(0.15, 0.11, 0.09)
const PBR := "res://assets/textures/pbr/%s_%s.png"
# name: scan, metres a tile of it covers, tint, metal, roughness times, and whether it is one plain colour
const MATERIALS := {
	"iron": ["nb3_w1_sluice_iron", 2.6, Color(0.70, 0.56, 0.48), 0.35, 1.0],
	"plate": ["nb3_rusted_salvaged_plate_worn", 3.2, Color(0.66, 0.46, 0.34), 0.30, 1.0],
	"worn": ["nb3_w1_sluice_iron", 1.7, Color(1.25, 1.18, 1.10), 0.75, 0.55],
	"timber": ["w1_timber_beam", 2.4, Color(1.15, 1.02, 0.90), 0.0, 1.0],
	"timber_v": ["w1_timber_beam", 2.4, Color(1.15, 1.02, 0.90), 0.0, 1.0],
	"plank": ["w1_timber", 2.2, Color(1.25, 1.12, 1.0), 0.0, 1.0],
	"new_plank": ["w1_timber", 2.6, Color(2.3, 1.85, 1.4), 0.0, 1.0],
	"oak": ["w1_timber_beam", 0.9, Color(1.35, 1.05, 0.80), 0.0, 0.62],
	"oak_dark": ["w1_timber_beam", 0.9, Color(0.80, 0.58, 0.42), 0.0, 0.62],
	"bench_plank": ["w1_timber", 1.4, Color(2.3, 1.85, 1.4), 0.0, 1.0],
	"concrete": ["nb3_w1_dam_concrete", 4.0, Color(0.62, 0.50, 0.42), 0.0, 1.0],
	"canvas": ["nb3_w3_sailcloth_canopy", 3.4, Color(0.52, 0.41, 0.28), 0.0, 1.0, true],
	"leather": ["nb3_w3_sailcloth_canopy", 1.1, Color(0.26, 0.145, 0.08), 0.0, 0.75, true],
	"denim": ["nb3_w3_sailcloth_canopy", 0.9, Color(0.17, 0.205, 0.26), 0.0, 1.0, true],
	"copper": ["w3_cast_bronze", 1.2, Color(1.52, 1.40, 1.52), 0.55, 0.7],
	"brass": ["w3_cast_bronze", 1.2, Color(1.1, 0.95, 0.70), 0.8, 0.8],
}
# Whose grain stands upright, and whose model has no dirt painted on it.
const STANDING := ["timber_v", "oak", "oak_dark"]
const CLEAN := ["oak", "oak_dark"]
const CARRIED_TINT := {"worn": Vector3(1.35, 1.45, 1.5), "iron": Vector3(0.30, 0.31, 0.34), "brass": Vector3(1.9, 1.75, 0.62)}
const GLOW := {"bulb": [Color("ffb45e"), 14.0], "lamp": [Color("ffe0ae"), 16.0], "dish": [Color("ffa045"), 1.5], "window": [Color("ff8a34"), 1.15], "ember": [Color("ff5a1c"), 3.0]}

static var _cache := {}

var _tools := {}
var _solids: Array[Dictionary] = []


static func material(key: String) -> Material:
	if _cache.has(key):
		return _cache[key]
	var made := _glowing(GLOW[key]) if GLOW.has(key) else _scanned(MATERIALS[key], key in STANDING, key not in CLEAN) if MATERIALS.has(key) else StandardMaterial3D.new()
	made.resource_name = "camp_" + key
	_cache[key] = made
	return made


# One of the scanned metals after somebody has rubbed it bright: no dirt left on it, and it takes the light.
static func polished(key: String) -> Material:
	var name := "clean_" + key
	if not _cache.has(name):
		var made := material(key).duplicate() as ShaderMaterial
		made.set_shader_parameter("weathered", 0.12)
		made.set_shader_parameter("roughness", float(MATERIALS[key][4]) * 0.6)
		made.set_shader_parameter("metal", float(MATERIALS[key][3]) * 0.5)
		made.set_shader_parameter("tint", Vector3(made.get_shader_parameter("tint")) * Vector3(1.4, 1.12, 0.95))
		_cache[name] = made
	return _cache[name]


# The same rubbed metal for what hangs on the ball, where the world's own paint would open up. Its colours keep away from
# the red ground it is seen against: steel is grey, brass is yellow.
static func carried(key: String) -> Material:
	var name := "carried_" + key
	if not _cache.has(name):
		var made := polished(key).duplicate() as ShaderMaterial
		made.set_shader_parameter("carried", true)
		made.set_shader_parameter("tint", CARRIED_TINT.get(key, made.get_shader_parameter("tint")))
		_cache[name] = made
	return _cache[name]


# Gives a model its surfaces: a slot named camp_iron gets "iron", and so on. Other slots keep their own. `clean`: the
# metals among them are rubbed bright, a lamp shines as ever. `on_ball`: so they are, and nothing opens in them.
static func dress(model: Node, clean := false, on_ball := false) -> void:
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var own := view.mesh.surface_get_material(i)
			var key := String(own.resource_name).trim_prefix("camp_") if own != null else ""
			if own != null and own.resource_name.begins_with("camp_") and (MATERIALS.has(key) or GLOW.has(key)):
				view.set_surface_override_material(i, material(key) if not MATERIALS.has(key) else carried(key) if on_ball else polished(key) if clean else material(key))


static func _glowing(row: Array) -> Material:
	var made := StandardMaterial3D.new()
	made.albedo_color = Color.BLACK
	made.emission_enabled = true
	made.emission = row[0]
	made.emission_energy_multiplier = FlashGuard.info(row[1])
	return made


# The scans all of this wears, each once, for whoever reads them in beforehand.
static func files() -> Array[String]:
	var out: Array[String] = [SCRAP, CLOTH]
	for row: Array in MATERIALS.values():
		for path in _scans(row):
			if path not in out:
				out.append(path)
	return out


# Relief, roughness and, but for cloth, the look.
static func _scans(row: Array) -> Array[String]:
	var out: Array[String] = [PBR % [row[0], "normal"], PBR % [row[0], "roughness"]]
	if row.size() <= 5:
		out.append(PLATE if row[0] == "nb3_rusted_salvaged_plate_worn" else PBR % [row[0], "albedo"])
	return out


static func _scanned(row: Array, vertical_grain := false, dirty := true) -> Material:
	var cloth := row.size() > 5
	var made := ShaderMaterial.new()
	var scans := _scans(row)
	made.shader = load(CLOTH if cloth else SCRAP)
	if not cloth:
		made.set_shader_parameter("look", load(scans[2]))
		made.set_shader_parameter("vertical_grain", vertical_grain)
	made.set_shader_parameter("relief", load(scans[0]))
	made.set_shader_parameter("rough", load(scans[1]))
	var tint: Color = row[2].srgb_to_linear()
	made.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	made.set_shader_parameter("tile_m", row[1])
	made.set_shader_parameter("metal", row[3])
	made.set_shader_parameter("roughness", row[4])
	made.set_shader_parameter("weathered", 1.0 if dirty and not cloth else 0.0)
	if row[3] <= 0.0:
		made.set_shader_parameter("stain", SOOT)
	return made


static func reset_for_tests() -> void:
	_cache.clear()


func box(size: Vector3, at: Transform3D, of: String, solid := false) -> void:
	var h := size * 0.5
	var b := minf(0.035, minf(h.x, minf(h.y, h.z)) * 0.35)
	# A box with its edges broken: each face pulled in, the gaps closed by narrow slopes.
	var tool := _tool(of)
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 1.0
			var mid := n * h[axis]
			var hu := u * (h[(axis + 1) % 3] - b)
			var hv := v * (h[(axis + 2) % 3] - b)
			_quad(tool, at, [mid - hu - hv, mid + hu - hv, mid + hu + hv, mid - hu + hv], n)
			var near := (axis + 1) % 3
			for turn: float in [-1.0, 1.0]:
				var m := Vector3.ZERO
				m[near] = turn
				var a := n * h[axis] + m * (h[near] - b)
				var c := n * (h[axis] - b) + m * h[near]
				_quad(tool, at, [a - hv, a + hv, c + hv, c - hv], (n + m).normalized())
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		_solids.append({"shape": shape, "at": at})


# A square bar from one point to another, `wide` across and `deep` along `up`.
func bar(from: Vector3, to: Vector3, wide: float, deep: float, of: String, solid := false, up := Vector3.UP) -> void:
	box(Vector3(wide, deep, from.distance_to(to)), Transform3D(_along(to - from, up), (from + to) * 0.5), of, solid)


# An angle iron: two thin legs at a right angle.
func angle(from: Vector3, to: Vector3, wide: float, of: String, up := Vector3.UP) -> void:
	var lie := _along(to - from, up)
	var long := from.distance_to(to)
	var thin := maxf(0.022, wide * 0.16)
	box(Vector3(wide, thin, long), Transform3D(lie, (from + to) * 0.5 - lie.y * (wide - thin) * 0.5), of)
	box(Vector3(thin, wide, long), Transform3D(lie, (from + to) * 0.5 - lie.x * (wide - thin) * 0.5), of)


# A round bar or tube, with one radius at each end.
func rod(from: Vector3, to: Vector3, radius: float, of: String, sides := 10, top_radius := -1.0, solid := false, capped := true) -> void:
	var lie := _along(to - from, Vector3.UP)
	var end := radius if top_radius < 0.0 else top_radius
	var tool := _tool(of)
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		var na := lie.x * cos(a) + lie.y * sin(a)
		var nb := lie.x * cos(b) + lie.y * sin(b)
		_corner(tool, from + na * radius, na)
		_corner(tool, to + nb * end, nb)
		_corner(tool, from + nb * radius, nb)
		_corner(tool, from + na * radius, na)
		_corner(tool, to + na * end, na)
		_corner(tool, to + nb * end, nb)
		if capped:
			_corner(tool, to, lie.z)
			_corner(tool, to + nb * end, lie.z)
			_corner(tool, to + na * end, lie.z)
			_corner(tool, from, -lie.z)
			_corner(tool, from + na * radius, -lie.z)
			_corner(tool, from + nb * radius, -lie.z)
	if solid:
		solid_rod(from, to, maxf(radius, end))


func solid_rod(from: Vector3, to: Vector3, radius: float) -> void:
	var lie := _along(to - from, Vector3.UP)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = from.distance_to(to)
	_solids.append({"shape": shape, "at": Transform3D(Basis(lie.x, lie.z, -lie.y), (from + to) * 0.5)})


# A hollow round piece, open at both ends.
func tube(from: Vector3, to: Vector3, radius: float, bore: float, of: String, sides := 14, solid := false) -> void:
	rod(from, to, radius, of, sides, -1.0, solid, false)
	var lie := _along(to - from, Vector3.UP)
	var tool := _tool(of)
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		var na := lie.x * cos(a) + lie.y * sin(a)
		var nb := lie.x * cos(b) + lie.y * sin(b)
		_quad(tool, Transform3D.IDENTITY, [from + na * bore, to + na * bore, to + nb * bore, from + nb * bore], -(na + nb).normalized())
		_quad(tool, Transform3D.IDENTITY, [to + na * bore, to + na * radius, to + nb * radius, to + nb * bore], lie.z)
		_quad(tool, Transform3D.IDENTITY, [from + na * bore, from + na * radius, from + nb * radius, from + nb * bore], -lie.z)


# The inside of a dish, seen from its open end at `to`.
func cup(from: Vector3, to: Vector3, radius: float, mouth: float, of: String, sides := 14) -> void:
	var lie := _along(to - from, Vector3.UP)
	var tool := _tool(of)
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		var na := lie.x * cos(a) + lie.y * sin(a)
		var nb := lie.x * cos(b) + lie.y * sin(b)
		_quad(tool, Transform3D.IDENTITY, [from + na * radius, to + na * mouth, to + nb * mouth, from + nb * radius], -(na + nb).normalized())


# A sheet with two sides and an edge.
func plate(rows: Array, thick: float, of: String) -> void:
	var tool := _tool(of)
	var last_j := rows.size() - 1
	var last_i: int = rows[0].size() - 1
	for j in last_j:
		for i in last_i:
			var a: Vector3 = rows[j][i]
			var b: Vector3 = rows[j][i + 1]
			var c: Vector3 = rows[j + 1][i + 1]
			var d: Vector3 = rows[j + 1][i]
			var n := (b - a).cross(d - a).normalized()
			var down := n * thick
			_quad(tool, Transform3D.IDENTITY, [a, b, c, d], n)
			_quad(tool, Transform3D.IDENTITY, [a - down, b - down, c - down, d - down], -n)
			for edge: Array in [[j == 0, a, b, c], [j == last_j - 1, d, c, b], [i == 0, a, d, b], [i == last_i - 1, b, c, a]]:
				if edge[0]:
					var along: Vector3 = edge[2] - edge[1]
					var out := along.cross(n).normalized()
					out = out if out.dot(edge[3] - edge[1]) < 0.0 else -out
					_quad(tool, Transform3D.IDENTITY, [edge[1], edge[2], edge[2] - down, edge[1] - down], out)


# A drawn sheet that a ball can also roll on.
func ramp(rows: Array, of: String) -> void:
	sheet(rows, of)
	var faces := PackedVector3Array()
	for j in rows.size() - 1:
		for i in rows[j].size() - 1:
			faces.append_array([rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j][i], rows[j + 1][i + 1], rows[j + 1][i]])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_solids.append({"shape": shape, "at": Transform3D.IDENTITY})


func solid_bar(from: Vector3, to: Vector3, wide: float, deep: float) -> void:
	solid_box(Vector3(wide, deep, from.distance_to(to)), Transform3D(_along(to - from, Vector3.UP), (from + to) * 0.5))


func solid_box(size: Vector3, at: Transform3D) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_solids.append({"shape": shape, "at": at})


# The solid of a heap: a low cone with its top cut off, that a ball can roll over. `foot` is how high the ground lies at x, z.
func mound(wide: float, top: float, high: float, foot: Callable) -> void:
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for k in 12:
		var way := Vector3(cos(TAU * k / 12.0), 0.0, sin(TAU * k / 12.0))
		points.append(way * wide + Vector3.UP * (foot.call(way.x * wide, way.z * wide) - 0.25))
		points.append(way * top + Vector3.UP * (foot.call(way.x * top, way.z * top) + high))
	shape.points = points
	_solids.append({"shape": shape, "at": Transform3D.IDENTITY})


# A bent flat bar round `centre` in the plane of `x` and `y`, from one angle to another in degrees.
func arc(centre: Vector3, x: Vector3, y: Vector3, radius: float, start: float, stop: float, wide: float, thick: float, of: String, solid := false, steps := 10) -> void:
	var across := x.cross(y).normalized()
	for k in steps:
		var a := deg_to_rad(lerpf(start, stop, float(k) / steps))
		var b := deg_to_rad(lerpf(start, stop, float(k + 1) / steps))
		var from := centre + (x * cos(a) + y * sin(a)) * radius
		var to := centre + (x * cos(b) + y * sin(b)) * radius
		var over := (to - from).normalized() * thick * 0.12
		var out := (x * cos((a + b) * 0.5) + y * sin((a + b) * 0.5)).normalized()
		box(Vector3(wide, thick, from.distance_to(to) + over.length() * 2.0),
			Transform3D(Basis(across, out, across.cross(out)).orthonormalized(), (from + to) * 0.5), of, solid)


# A cloth or sheet given as rows of points, with a lighting normal worked out from its shape.
func sheet(rows: Array, of: String) -> void:
	var tool := _tool(of)
	for j in rows.size() - 1:
		for i in rows[j].size() - 1:
			var a: Vector3 = rows[j][i]
			var b: Vector3 = rows[j][i + 1]
			var c: Vector3 = rows[j + 1][i + 1]
			var d: Vector3 = rows[j + 1][i]
			var n := (b - a).cross(d - a).normalized()
			_quad(tool, Transform3D.IDENTITY, [a, b, c, d], n if n.y >= 0.0 else -n)
			# Cloth is drawn from both sides already, a roof needs an underside.
			if MATERIALS[of].size() < 6:
				_quad(tool, Transform3D.IDENTITY, [a, b, c, d], -n if n.y >= 0.0 else n)


# Hangs everything made so far under a new node, drawn and solid at `size` times its measure, and starts afresh.
func finish(parent: Node3D, label: String, at := Transform3D.IDENTITY, shadows := true, size := 1.0) -> Node3D:
	var holder := Node3D.new()
	holder.name = label
	holder.transform = at
	parent.add_child(holder)
	for of: String in _tools:
		var view := MeshInstance3D.new()
		view.name = of
		view.mesh = _tools[of].commit()
		view.material_override = material(of)
		view.scale = Vector3.ONE * size
		if not shadows or GLOW.has(of):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(view)
	if not _solids.is_empty():
		var body := Recipes.solid_body(holder)
		for row in _solids:
			var collider := CollisionShape3D.new()
			if row.shape is BoxShape3D:
				row.shape.size *= size
			elif row.shape is ConvexPolygonShape3D:
				row.shape.points = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO) * row.shape.points
			elif row.shape is ConcavePolygonShape3D:
				row.shape.set_faces(Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO) * row.shape.get_faces())
			else:
				row.shape.radius *= size
				row.shape.height *= size
			collider.shape = row.shape
			collider.transform = Transform3D(row.at.basis, row.at.origin * size)
			body.add_child(collider)
	_tools = {}
	_solids = []
	return holder


func _tool(of: String) -> SurfaceTool:
	if not _tools.has(of):
		_tools[of] = SurfaceTool.new()
		_tools[of].begin(Mesh.PRIMITIVE_TRIANGLES)
	return _tools[of]


static func _along(way: Vector3, up: Vector3) -> Basis:
	var z := way.normalized()
	var side := up if absf(z.dot(up)) < 0.98 else (Vector3.RIGHT if absf(z.x) < 0.9 else Vector3.BACK)
	var x := side.cross(z).normalized()
	return Basis(x, z.cross(x), z)


static func _corner(tool: SurfaceTool, at: Vector3, normal: Vector3) -> void:
	tool.set_normal(normal)
	# Dust lies on whatever faces the sky (camp_scrap.gdshaderinc).
	tool.set_color(Color(smoothstep(0.35, 0.95, normal.y), 0.0, 0.0))
	tool.add_vertex(at)


static func _quad(tool: SurfaceTool, at: Transform3D, points: Array, normal: Vector3) -> void:
	var n := (at.basis * normal).normalized()
	var order := [0, 2, 1, 0, 3, 2]
	# The engine draws the side from which a face runs clockwise.
	if (points[1] - points[0]).cross(points[2] - points[0]).dot(normal) < 0.0:
		order = [0, 1, 2, 0, 2, 3]
	for k: int in order:
		_corner(tool, at * (points[k] as Vector3), n)
