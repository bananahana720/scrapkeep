extends Node3D

# What makes the Hanging Isle a place and not a shape: lighter rock, a lamplit walk round its rim, a small town with a
# great wheel on top, and halfway down a lamplit terrace with houses, from which the Warden's mark hangs on a cloth. From
# the start the objective plates cover the rim whenever the view tips down, and the terrace stays in sight below them.
# It all hangs on the isle, so it tilts with it. The air
# between it and the player is thinner than the rest of the haze, and thickens with the weather.

const ROCK := preload("res://assets/materials/highdraft/isle_rock.gdshader")
const GALLERY := preload("res://assets/materials/highdraft/isle_gallery.gdshader")
const BANNER := preload("res://assets/materials/highdraft/isle_banner.gdshader")
const KIT := "res://assets/models/world_three/"

const RIM_M := 90.0
const RIM_Y := 200.0
const GALLERY_M := 9.0
const GALLERY_SIDES := 72
const TERRACE_Y := 118.0
const TERRACE_M := 85.0
const TERRACE_IN_M := 58.0
const TERRACE_FOOT := Vector2(62.0, 98.0)
const BANNER_M := Vector2(66.0, 96.0)
const BANNER_OUT_M := 3.0
# Of the haze the rest of the world gets over the same distance.
const HAZE_SHARE := 0.27
const LOOK_EVERY_S := 0.25
const COLOURS := {
	"canvas": Color("f1ddb2"), "ash_planks": Color("b98352"), "ash_beam": Color("7a4a2e"), "ash_spar": Color("94603a"),
	"tarred_rope": Color("4a3b2e"), "cast_bronze": Color("c98b3f"), "lamp": Color("ffb04a"),
	"worn_iron": Color("4b4d50"),
}
const LAMP_GLOW := 1.6
# Water that falls this far breaks up white.
const SPRAY := {"deep": Vector3(0.60, 0.69, 0.71), "broken": Vector3(0.95, 0.98, 0.97)}
# Piece, metres across the face (+ is the player's left), metres behind the front rim, turn, size, stands upright.
const TOWN := [
	["crown_meter_house", 52.0, 34.0, 200.0, 2.4, false],
	["crown_meter_house", 18.0, 40.0, 172.0, 3.4, false],
	["crown_meter_house", -4.0, 24.0, 186.0, 2.0, false],
	["crown_meter_house", -62.0, 44.0, 158.0, 2.2, false],
	["hd_mast_lod1", 66.0, 52.0, 20.0, 1.7, false],
	["hd_mast_lod1", 4.0, 58.0, -15.0, 2.5, false],
	["hd_bullwheel_lod1", -34.0, 40.0, 0.0, 4.4, true],
]
# Degrees round from the face toward the player's left, turn, size.
const TERRACE_HOUSES := [[-52.0, 20.0, 1.7], [-27.0, -8.0, 2.2], [24.0, 12.0, 1.9], [47.0, -15.0, 2.4]]

var _materials: Array[ShaderMaterial] = []
var _paints := {}
var _look_left := 0.0


static func dress(isle: Node3D, viewer: Vector3) -> Node3D:
	var crown := (load("res://src/presentation/isle_crown.gd") as GDScript).new() as Node3D
	crown.name = "IsleCrown"
	isle.add_child(crown)
	var to_viewer := isle.global_transform.affine_inverse() * viewer
	crown.rotation.y = atan2(-to_viewer.x, -to_viewer.z)
	crown._paint(isle)
	crown._gallery("Gallery", RIM_M + 1.5, RIM_Y - 2.0)
	crown._terrace()
	crown._banner()
	crown._town()
	crown._look_at_the_air()
	return crown


func _process(delta: float) -> void:
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = LOOK_EVERY_S
		_look_at_the_air()


func _look_at_the_air() -> void:
	var air := get_world_3d().environment if is_inside_tree() else null
	if air == null:
		return
	for material in _materials:
		material.set_shader_parameter("haze", air.fog_light_color)
		material.set_shader_parameter("haze_per_m", air.fog_density * HAZE_SHARE if air.fog_enabled else 0.0)


func _finish(shader: Shader, values := {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	_materials.append(material)
	return material


func _paint(isle: Node3D) -> void:
	var rock := _finish(ROCK, {"tint": Color(1.22, 1.02, 0.90), "rim_y": RIM_Y})
	for view: MeshInstance3D in isle.find_children("landmark_sky_island*", "MeshInstance3D", true, false):
		for s in view.mesh.get_surface_count():
			var water := view.get_active_material(s) as ShaderMaterial
			if water != null and water.get_shader_parameter("falling"):
				view.set_surface_override_material(s, _spray(water))
			elif view.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR and view.get_active_material(s) is BaseMaterial3D:
				view.set_surface_override_material(s, rock)


func _spray(water: ShaderMaterial) -> ShaderMaterial:
	if not _paints.has(water):
		var spray := water.duplicate() as ShaderMaterial
		for key: String in SPRAY:
			spray.set_shader_parameter(key, SPRAY[key])
		_paints[water] = spray
	return _paints[water]


func _gallery(label: String, radius: float, foot_y: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in GALLERY_SIDES + 1:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / GALLERY_SIDES)
		for up in 2:
			tool.set_uv(Vector2(TAU * radius * k / GALLERY_SIDES, GALLERY_M * up))
			tool.set_normal(way)
			tool.add_vertex(way * radius + Vector3.UP * (foot_y + GALLERY_M * up))
	for k in GALLERY_SIDES:
		for i: int in [0, 1, 2, 2, 1, 3]:
			tool.add_index(k * 2 + i)
	_show(label, tool.commit(), _finish(GALLERY, {"tall_m": GALLERY_M}))


# A ledge round the rock with lamps along its front, planks on top and dark iron under it: orange means danger here.
func _terrace() -> void:
	_gallery("TerraceGallery", TERRACE_M, TERRACE_Y)
	var top := TERRACE_Y + GALLERY_M
	_band("TerracePlanks", Vector2(TERRACE_M + 1.0, top), Vector2(TERRACE_IN_M, top + 1.0), "ash_planks")
	_band("TerraceBeams", TERRACE_FOOT, Vector2(TERRACE_M, TERRACE_Y), "worn_iron")


# A ring of cloth or wood between two circles, each given as its radius and its height.
func _band(label: String, a: Vector2, b: Vector2, slot: String) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in GALLERY_SIDES + 1:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / GALLERY_SIDES)
		for at: Vector2 in [a, b]:
			tool.add_vertex(way * at.x + Vector3.UP * at.y)
	for k in GALLERY_SIDES:
		for i: int in [0, 1, 2, 2, 1, 3]:
			tool.add_index(k * 2 + i)
	tool.generate_normals()
	_show(label, tool.commit(), _paint_of(slot))


func _banner() -> void:
	var cloth := PlaneMesh.new()
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.size = BANNER_M
	cloth.subdivide_width = 7
	cloth.subdivide_depth = 15
	var view := _show("WardenBanner", cloth, _finish(BANNER, {"size_m": BANNER_M}))
	view.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, TERRACE_Y + 1.0 - BANNER_M.y * 0.5, -TERRACE_M - BANNER_OUT_M))


func _town() -> void:
	for row: Array in TERRACE_HOUSES:
		var way := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(row[0]))
		_piece("crown_meter_house", way * (TERRACE_M - 9.0) + Vector3.UP * (TERRACE_Y + GALLERY_M), 180.0 - row[0] + row[1], row[2])
	for row: Array in TOWN:
		var source := _piece(row[0], Vector3(row[1], RIM_Y, -RIM_M + float(row[2])), row[3], row[4])
		if row[5]:
			# The wheel's open spokes face the player and it stands half sunk in the roofs, without its dark foot.
			source.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
			source.position.y += 4.6 * float(row[4])
			source.find_child("Base", true, false).free()


func _piece(kind: String, at: Vector3, turn_deg: float, size: float) -> Node3D:
	var source := (load(KIT + kind + ".glb") as PackedScene).instantiate() as Node3D
	source.position = at
	source.rotation.y = deg_to_rad(turn_deg)
	source.scale = Vector3.ONE * size
	add_child(source)
	for view: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in view.mesh.get_surface_count():
			view.set_surface_override_material(s, _paint_of(view.mesh.surface_get_material(s).resource_name))
	return source


func _paint_of(slot: String) -> ShaderMaterial:
	var known := slot if COLOURS.has(slot) else "ash_beam"
	if not _paints.has(known):
		_paints[known] = _finish(ROCK, {"tint": COLOURS[known], "painted": 0.0, "glow": LAMP_GLOW if known == "lamp" else 0.0})
	return _paints[known]


func _show(label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view
