extends Node3D
## Rising air over bare ground: dust goes round and up as wide as the air that lifts, darker at the foot, with
## loose cloth and paper in it. Nothing here is solid.

const Dust := preload("res://src/world/dust_devil.gdshader")
const Scraps := preload("res://src/world/dust_scraps.gdshader")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const COLUMN_PUFFS := 44
const SKIRT_PUFFS := 22
const SCRAPS := 26
const SCRAP_FOLDS := 4
## How high the scraps fly, as a share of the column.
const SCRAP_SHARE := 0.45
const CALM_RATE := 0.2
const GOLDEN := 0.618034
const CLOTHS := [Color("d8cdb4"), Color("c9b48a"), Color("6f8796"), Color("9c5a3c"), Color("e4dcc8")]


## What the tiring of the air is drawn with.
var looks: Array[ShaderMaterial] = []


func build(radius: float, height: float, erosion: Texture2D) -> void:
	var rate := CALM_RATE if MotionPrefs.reduced_motion else 1.0
	_add("Dust", dust_mesh(), Dust, {"erosion": erosion, "radius": radius, "height": height, "rate": rate}, radius, height)
	_add("Scraps", scrap_mesh(), Scraps, {"radius": radius, "height": height * SCRAP_SHARE, "rate": rate}, radius, height)


func _add(part: String, mesh: ArrayMesh, shader: Shader, values: Dictionary, radius: float, height: float) -> void:
	var view := MeshInstance3D.new()
	view.name = part
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	view.material_override = material
	looks.append(material)
	# The shader moves every point, so the box is the whole column.
	view.custom_aabb = AABB(Vector3(-1.4 * radius, -2.0, -1.4 * radius), Vector3(2.8 * radius, height * 1.2, 2.8 * radius))
	add_child(view)


static func dust_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in COLUMN_PUFFS + SKIRT_PUFFS:
		var low := k >= COLUMN_PUFFS
		st.set_color(Color(1.0 if low else 0.0, 0.0, 0.0))
		var spot := Vector2(k * TAU * GOLDEN if not low else (k - COLUMN_PUFFS) * TAU / SKIRT_PUFFS, fposmod(k * GOLDEN * 1.7, 1.0))
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			st.set_uv(uv)
			st.set_uv2(spot)
			st.add_vertex(Vector3(uv.x - 0.5, float(k) / COLUMN_PUFFS, uv.y - 0.5))
	return st.commit()


static func scrap_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in SCRAPS:
		st.set_color((CLOTHS[k % CLOTHS.size()] as Color).srgb_to_linear())
		var spot := Vector2(k * TAU * GOLDEN, fposmod(k * GOLDEN * 1.7, 1.0))
		var long := 0.7 + 0.6 * fposmod(k * 0.37, 1.0)
		var wide := long * (0.45 + 0.4 * fposmod(k * 0.71, 1.0))
		for fold in SCRAP_FOLDS:
			var from := (float(fold) / SCRAP_FOLDS - 0.5) * long
			var to := (float(fold + 1) / SCRAP_FOLDS - 0.5) * long
			for at: Vector2 in [Vector2(from, -0.5), Vector2(to, -0.5), Vector2(to, 0.5), Vector2(from, -0.5), Vector2(to, 0.5), Vector2(from, 0.5)]:
				st.set_uv2(spot)
				st.add_vertex(Vector3(at.x, float(k) / SCRAPS, at.y * wide))
	return st.commit()
