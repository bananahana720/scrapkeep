extends RefCounted

const Props := preload("res://src/core/craft_prop_meshes.gd")
const FINISHES := {"sluice": Color("4d8982"), "bore": Color("c47a39"), "wind": Color("c2d4cb")}
const LINES := {
	"sluice_trestle": ["flume_bent_32", 0.14],
	"sluice_conduit": ["flume_pour_spout", 0.28],
	"bore_rail": ["ore_bin", 0.26],
	"bore_portal": ["timber_portal", 0.65],
	"wind_mooring": ["survey_mast_40", 0.2],
}

var steel := SurfaceTool.new()
var paint := SurfaceTool.new()


func _init() -> void:
	for surface in [steel, paint]:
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
	steel.set_material(Props.weathered_material(Color("493f37"), 0.75, 0.48))
	paint.set_material(Props.weathered_material(FINISHES[finish], 0.64, 0.38))
	steel.commit(mesh)
	paint.commit(mesh)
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
				beam(steel, last, sag, 0.11)
				beam(steel, sag, head, 0.11)
			else:
				beam(paint, last, head, 0.5 if recipe == "sluice_conduit" else 0.23)
				if recipe in ["sluice_trestle", "bore_portal"]:
					beam(steel, last, foot, 0.18)
				else:
					beam(steel, last - Vector3.UP * 0.6, head - Vector3.UP * 0.6, 0.16)
		last = head
	mount(parent, recipe, recipe.get_slice("_", 0))
	return terminal


func pier(top: Vector3, bottom: float, width: float) -> void:
	var base := Vector3(top.x, minf(bottom, top.y - 0.6), top.z)
	beam(steel, base, top, width)
	Props.bevel_box(paint, base + Vector3.UP * 0.45, Vector3(width * 1.7, 1.25, width * 1.7), 0.1)
	Props.bevel_box(paint, top, Vector3(width * 1.5, 0.55, width * 1.5))


func barrier(parent: Node3D, world: int, size: Vector3, at: Vector3) -> void:
	var mine := world == 2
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
	mount(parent, "BoreShoring" if mine else "WindLouvres", "bore" if mine else "wind", at)
