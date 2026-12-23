extends RefCounted

const Props := preload("res://src/core/craft_prop_meshes.gd")
const FINISHES := {"sluice": Color("4d8982"), "bore": Color("c47a39"), "wind": Color("9c907b"), "brass": Color("d39a50"),
		"galvanised": Color("8d877c")}
# Finishes whose pier footings use weathered concrete with a dirty ground edge instead of paint.
const FOOTING_COLORS := {"sluice": Color("5e554a")}
const LINES := {
	"sluice_trestle": ["flume_bent_32", 0.14],
	# A third field: the line runs along a concrete road, so its rail is bare galvanised steel.
	"sluice_conduit": ["flume_pour_spout", 0.28, "road", "solid"],
	"bore_rail": ["ore_bin", 0.26],
	"bore_portal": ["timber_portal", 0.65],
	"wind_mooring": ["hd_sheerlegs_40", 0.2],
}

const ROAD_MATERIAL := "res://assets/park/road_concrete.tres"
const ROAD_LIFT_M := 0.07
const SLAB_M := 6.0
const JOINT_M := 0.05
# Slabs that have lost a corner: [slab, side, at its far end, metres along each edge].
const BROKEN := [[2, 1.0, false, 2.6], [9, -1.0, true, 2.4], [15, 1.0, true, 3.0], [21, -1.0, false, 2.2]]

var steel := SurfaceTool.new()
var paint := SurfaceTool.new()
var footing := SurfaceTool.new()
var _footings: Array[Dictionary] = []


func _init() -> void:
	for surface in [steel, paint, footing]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)


static func beam(surface: SurfaceTool, a: Vector3, b: Vector3, width: float) -> void:
	var span := b - a
	if span.length_squared() < 0.0001:
		return
	var frame := Transform3D(Basis(Quaternion(Vector3.UP, span.normalized())), (a + b) * 0.5)
	Props.bevel_box(surface, Vector3.ZERO, Vector3(width, span.length() + width * 0.25, width), width * 0.12, 0.4, frame)


func mount(parent: Node3D, label: String, finish: String, at := Vector3.ZERO) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	var concrete_foot: bool = FOOTING_COLORS.has(finish)
	for entry: Dictionary in _footings:
		var base: Vector3 = entry["base"]
		var width: float = float(entry["width"])
		if concrete_foot:
			Props.bevel_box(steel, base + Vector3.UP * 0.48, Vector3(width * 1.56, 1.15, width * 1.56), 0.1)
			Props.bevel_box(footing, base + Vector3.UP * 0.92, Vector3(width * 1.78, 0.42, width * 1.78), 0.1)
		else:
			Props.bevel_box(paint, base + Vector3.UP * 0.45, Vector3(width * 1.7, 1.25, width * 1.7), 0.1)
	steel.set_material(Props.weathered_material(Color("6e6357"), 0.78, 0.34))
	paint.set_material(Props.weathered_material(FINISHES[finish], 0.64, 0.38))
	steel.commit(mesh)
	paint.commit(mesh)
	if concrete_foot and not _footings.is_empty():
		footing.set_material(Props.weathered_material(FOOTING_COLORS[finish], 0.94, 0.06))
		footing.commit(mesh)
	_footings.clear()
	view.mesh = mesh
	view.name = label
	view.position = at
	view.visibility_range_end = 260.0
	view.visibility_range_end_margin = 22.0
	parent.add_child(view, true)
	return view


func line(parent: Node3D, row: Dictionary, ground: Callable) -> Transform3D:
	var recipe := String(row.edge_kit)
	var run := minf(float(row.size[0]) * 0.85, 108.0)
	var side := float(row.size[2]) * 0.5 + 0.65
	var bays := clampi(ceili(run / 9.0), 2, 12)
	var height := 1.25
	if recipe == "wind_mooring":
		height = 3.8
	elif recipe == "bore_portal":
		height = 2.8
	var paved: bool = (LINES[recipe] as Array).has("road")
	var solid: bool = (LINES[recipe] as Array).has("solid")
	var body: StaticBody3D = null
	if solid:
		body = StaticBody3D.new()
		body.name = recipe + "_solid"
		body.collision_layer = 1
		body.collision_mask = 0
		var slide := PhysicsMaterial.new()
		slide.friction = 0.0
		body.physics_material_override = slide
		parent.add_child(body)
	if paved:
		road(parent, row, ground)
	var terminal := Transform3D.IDENTITY
	var last := Vector3.ZERO
	for i in bays + 1:
		var foot := Vector3(side, 0, run * (float(i) / bays - 0.5))
		var p := parent.transform * foot
		if ground.is_valid():
			foot.y = float(ground.call(p.x, p.z)) - parent.position.y
		if i == 0:
			var scale: float = LINES[recipe][1]
			terminal = Transform3D(Basis.from_scale(Vector3.ONE * scale), foot)
		var head := foot + Vector3.UP * height
		beam(steel, foot - Vector3.UP * 0.55, head, 0.32)
		Props.bevel_box(paint, head, Vector3(0.64, 0.42, 0.68))
		if i > 0:
			if recipe == "wind_mooring":
				var sag := (last + head) * 0.5 - Vector3.UP * 0.85
				beam(steel, last, sag, 0.16)
				beam(steel, sag, head, 0.16)
			else:
				var thick := 0.5 if recipe == "sluice_conduit" else 0.23
				beam(paint, last, head, thick)
				if recipe in ["sluice_trestle", "bore_portal"]:
					beam(steel, last, foot, 0.18)
				else:
					beam(steel, last - Vector3.UP * 0.6, head - Vector3.UP * 0.6, 0.16)
				if body != null:
					_solid_bay(body, last, head, height, thick)
		last = head
	mount(parent, recipe, "galvanised" if paved else recipe.get_slice("_", 0))
	return terminal


static func _solid_bay(body: StaticBody3D, last: Vector3, head: Vector3, height: float, thick: float) -> void:
	var span := head - last
	if span.length_squared() < 0.0001:
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bay_h := height + 0.21
	box.size = Vector3(thick, bay_h, span.length())
	shape.shape = box
	var mid := (last + head) * 0.5 - Vector3.UP * (height * 0.5 - 0.105)
	shape.transform = Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), mid)
	body.add_child(shape)


## Cast slabs laid on the ground the row covers: joints every SLAB_M, two darker wheel tracks and
## edges broken short of the line. Drawn only; the ball rolls on the ground itself, ROAD_LIFT_M below.
static func road(parent: Node3D, row: Dictionary, ground: Callable) -> void:
	var half_l := float(row.size[0]) * 0.5
	var half_w := float(row.size[2]) * 0.5
	var along: Array[float] = []
	var z := -half_l
	while z < half_l:
		along.append(z)
		z += 1.0
	along.append(half_l)
	var joint := -half_l + SLAB_M
	while joint < half_l - 1.0:
		along.append_array([joint - JOINT_M, joint + JOINT_M])
		joint += SLAB_M
	along.sort()
	var cols := ceili(half_w * 2.0)
	var at := func(i: int, k: int) -> Vector3:
		var x := -half_w + half_w * 2.0 * k / cols
		# The outer edges have broken back unevenly, in long bites with small chips in them.
		if k == 0 or k == cols:
			x -= signf(x) * (0.8 * _drift(along[i] / 4.7, k) + 0.15 * _scatter(i, k))
		var w := parent.transform * Vector3(x, 0.0, along[i])
		var y := float(ground.call(w.x, w.z)) - parent.position.y if ground.is_valid() else 0.0
		return Vector3(x, y + ROAD_LIFT_M, along[i])
	# Laid out once: every point asks the ground its height.
	var rows: Array[PackedVector3Array] = []
	for i in along.size():
		var line := PackedVector3Array()
		for k in cols + 1:
			line.append(at.call(i, k))
		rows.append(line)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in along.size() - 1:
		var middle := (along[i] + along[i + 1]) * 0.5
		var slab := floori((middle + half_l) / SLAB_M)
		var seam := along[i + 1] - along[i] < JOINT_M * 2.5
		for k in cols:
			var x := -half_w + half_w * 2.0 * (k + 0.5) / cols
			var tone := 0.47 + 0.12 * _scatter(slab, 91)
			if absf(absf(x) - half_w * 0.36) < 0.8:
				tone -= 0.09
			if seam:
				tone = 0.22
			# Each corner carries how far in from the slab's edge it lies, and how far from a broken-off corner.
			for tri: Array in [[[i, k], [i, k + 1], [i + 1, k + 1]], [[i, k], [i + 1, k + 1], [i + 1, k]]]:
				var p: Array[Vector3] = [rows[tri[0][0]][tri[0][1]], rows[tri[1][0]][tri[1][1]], rows[tri[2][0]][tri[2][1]]]
				st.set_normal((p[2] - p[0]).cross(p[1] - p[0]).normalized())
				for n in 3:
					var left: Vector3 = rows[tri[n][0]][0]
					var right: Vector3 = rows[tri[n][0]][cols]
					var gone := 10.0
					for corner: Array in BROKEN:
						if int(corner[0]) != slab:
							continue
						var joint_z := -half_l + SLAB_M * (slab + (1 if corner[2] else 0))
						var from_side := right.x - p[n].x if float(corner[1]) > 0.0 else p[n].x - left.x
						gone = absf(p[n].z - joint_z) + from_side - float(corner[3])
					st.set_color(Color(tone, tone, tone))
					st.set_uv(Vector2(minf(p[n].x - left.x, right.x - p[n].x), gone))
					st.add_vertex(p[n])
	st.set_material(load(ROAD_MATERIAL) as Material)
	var view := MeshInstance3D.new()
	view.mesh = st.commit()
	view.name = "Road"
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = 420.0
	view.visibility_range_end_margin = 22.0
	parent.add_child(view, true)


## Uneven ground noise along one line: scattered values a step apart, eased between.
static func _drift(t: float, k: int) -> float:
	var i := floori(t)
	return lerpf(_scatter(i, k), _scatter(i + 1, k), smoothstep(0.0, 1.0, t - i))


static func _scatter(i: int, k: int) -> float:
	return fposmod(sin(float(i) * 12.989 + float(k) * 78.233) * 43758.5453, 1.0)


func pier(top: Vector3, bottom: float, width: float) -> void:
	var base := Vector3(top.x, minf(bottom, top.y - 0.6), top.z)
	beam(steel, base, top, width)
	_footings.append({"base": base, "width": width})
	Props.bevel_box(paint, top, Vector3(width * 1.5, 0.55, width * 1.5))


func barrier(parent: Node3D, finish: String, size: Vector3, at: Vector3) -> void:
	var mine := finish == "bore"
	var half := size * 0.5
	if mine:
		Props.bevel_box(steel, Vector3.ZERO, size * Vector3(0.94, 0.92, 0.9), 0.12)
	for sign_x: float in [-1.0, 1.0]:
		var edge := Vector3.RIGHT * sign_x * half.x * 0.86
		Props.bevel_box(paint, edge, Vector3(size.x * 0.14, size.y, size.z))
		var rail := Vector3.UP * sign_x * half.y * 0.88
		Props.bevel_box(steel, rail, Vector3(size.x, size.y * 0.12, size.z))
		for sign_z: float in [-1.0, 1.0]:
			var face := Vector3.BACK * sign_z * half.z
			beam(paint, face + edge - rail, face - edge + rail, minf(0.18, size.x * 0.15))
	if not mine:
		for i in range(-3, 4):
			Props.bevel_box(steel, Vector3.UP * half.y * i / 4, Vector3(size.x, size.y * 0.065, size.z * 0.66))
	mount(parent, "BoreShoring" if mine else "WindLouvres", finish, at)


func net_bollards(parent: Node3D, span: Rect2, height: float) -> void:
	for x in [span.position.x, span.end.x]:
		for z in [span.position.y, span.end.y]:
			var foot := Vector3(x, height, z)
			var inward := Vector3(span.get_center().x - x, 0, span.get_center().y - z).sign()
			# Weathered timber mooring post bound with dark wrought-iron collars (no candy stripes).
			Props.bevel_cyl(steel, foot + Vector3.UP * 1.55, 0.92, 0.68, 3.4, 8, 0.08)
			for y in [0.35, 2.85]:
				Props.bevel_cyl(paint, foot + Vector3.UP * y, 0.98, 0.98, 0.22, 8, 0.04)
			for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
				var cleat := foot + axis * inward * 7.0
				beam(steel, foot + Vector3.UP * 2.55, cleat, 0.16)
				Props.bevel_box(paint, cleat, Vector3(0.66, 0.54, 0.66))
	mount(parent, "GuyBollards", "wind")


static func impact_rim(bowl: MeshInstance3D, faces: PackedVector3Array) -> void:
	var rock := Props.weathered_material(Color("594138"), 0.82, 0.12)
	var glass := Props.weathered_material(Color("bc683d"), 0.26, 0.62)
	var center := bowl.mesh.get_aabb().get_center()
	var rng := RandomNumberGenerator.new()
	rng.seed = 235060
	# Seat each outcrop on the authored collision triangles, clear of the two fall lines.
	for angle: int in [32, 60, 83, 116, 143, 214, 251, 279, 303, 329]:
		var radial := Basis(Vector3.UP, deg_to_rad(angle))
		var ray := center + radial.z * rng.randf_range(143.0, 204.0)
		ray.y = 80.0
		var seat := Vector3.INF
		for i in range(0, faces.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(ray, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
			if hit != null and (seat == Vector3.INF or hit.y > seat.y):
				seat = hit
		if seat == Vector3.INF:
			continue
		var stone := SurfaceTool.new()
		var slag := SurfaceTool.new()
		stone.begin(Mesh.PRIMITIVE_TRIANGLES)
		slag.begin(Mesh.PRIMITIVE_TRIANGLES)
		var height := rng.randf_range(24.0, 48.0)
		var lean := rng.randf_range(-0.22, 0.45)
		var count := rng.randi_range(4, 8)
		for j in count:
			var width := rng.randf_range(5.0, 9.5)
			var h := height * (1.0 - 0.75 * j / count)
			var tilt := Basis(Vector3.RIGHT, lean + rng.randf_range(-0.18, 0.18))
			var frame := Transform3D(tilt, Vector3((j - count * 0.5) * 6.5, -10, rng.randf_range(-5, 5)))
			Props.bevel_cyl(stone, Vector3.UP * h * 0.5, width, width * 0.68, h, 6, 0.85, 0.12, frame)
			Props.bevel_cyl(slag, Vector3.UP * h * 0.78, width * 0.8, width * 0.79, 1.35, 6, 0.14, 0.12, frame)
		for j in 8:
			var debris := Vector3(rng.randf_range(-20, 22), -5, rng.randf_range(-10, 9))
			var width := rng.randf_range(3.0, 8.0)
			Props.bevel_cyl(stone, debris, width, width * 0.6, 13.0 + width, 5, 0.7)
		var ridge := MeshInstance3D.new()
		stone.set_material(rock)
		slag.set_material(glass)
		var mesh := stone.commit()
		slag.commit(mesh)
		ridge.mesh = mesh
		ridge.name = "Basalt%d" % angle
		ridge.transform = Transform3D(radial, seat)
		bowl.add_child(ridge)
