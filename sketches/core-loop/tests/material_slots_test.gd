# guards: src/world/scatter.gd coil_mesh
extends SceneTree

const Palette := preload("res://src/core/palette.gd")
const Slots := preload("res://src/presentation/material_slots.gd")
const Scatter := preload("res://src/world/scatter.gd")
const ROLES := ["nosing", "ground", "rock", "dam", "clutter", "dressing", "air", "hazard_stripe", "concrete", "stone", "steel", "enamel", "cable"]
var failed := false


func check(ok: bool, what: String) -> void:
	failed = failed or not ok
	print(what, " -> ", "PASS" if ok else "FAIL")


func _initialize() -> void:
	_check_tint()
	_check_cable()
	var roles_ok := true
	for role in ROLES:
		roles_ok = roles_ok and Slots.SLOTS.has(role)
	check(roles_ok, "the registry carries the required roles (the twelve named plus nosing)")
	check(Slots.SLOTS.size() == Slots.SLOTS.keys().size() and Slots.SLOTS.keys().size() == _unique(Slots.SLOTS.keys()).size(), "no duplicate role")
	var resolved := 0
	for role in Slots.SLOTS:
		var row: Dictionary = Slots.SLOTS[role]
		var material := Palette.slot_material(role)
		var ok := material != null and material.resource_name != "" and material == Palette.slot_material(role)
		match row.kind:
			"shader", "resource":
				if material is ShaderMaterial:
					var shader: Shader = (material as ShaderMaterial).shader
					ok = ok and shader != null and shader.code.length() > 20 and shader.get_shader_uniform_list() is Array
					ok = ok and (row.kind != "shader" or shader.resource_path == row.shader)
				else:
					ok = ok and row.kind == "resource" and material is StandardMaterial3D
				for key in row.textures:
					ok = ok and (material as ShaderMaterial).get_shader_parameter(key) is Texture2D
			_:
				ok = ok and material is StandardMaterial3D
		check(ok, "role " + role + " resolves to one shared, compiled material")
		resolved += 1 if ok else 0
	check(resolved == Slots.SLOTS.size() and resolved >= 13, "every role resolved (%d)" % resolved)
	var stripe := Palette.hazard_stripe()
	var image := stripe.albedo_texture.get_image()
	var one := image.get_pixel(0, 0)
	var two := image.get_pixel(image.get_width() / 4, 0)
	check(stripe == Palette.slot_material("hazard_stripe") and stripe.get_meta("greybox_checker", false) and one != two and one.is_equal_approx(Palette.HAZARD) and two.is_equal_approx(Palette.CHARCOAL), "hazard stripe is one cached material with the greybox_checker meta and two sampleable colours")
	check(Palette.ANCIENT.to_html(false) == "9dff3c", "ANCIENT is uranium-glass green #9dff3c")
	var ancient_ok := not Slots.ancient_roles().is_empty()
	for role in Slots.ancient_roles():
		ancient_ok = ancient_ok and String(Slots.SLOTS[role].get("pattern", "")) != ""
	check(ancient_ok, "every ancient slot has a pattern cue")
	var code := (Palette.slot_material("ancient_lens") as ShaderMaterial).shader.code
	check(code.contains("float chevron") and code.contains("glow = lens * (1.0 - chevron"), "the ancient lens shader carries the chevron term the pattern field names")
	var ground := Palette.ground_material()
	var rock := Palette.rock_material()
	check(ground != rock and ground.get_shader_parameter("cliff_only") == false and rock.get_shader_parameter("cliff_only") == true and ground.shader == rock.shader, "ground and rock share the sandstone shader and differ by the cliff flag")
	var floor_map := ground.get_shader_parameter("floor_map") as Texture2D
	var probe := floor_map.get_image().duplicate() as Image
	if probe.is_compressed():
		probe.decompress()
	probe.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	var mean := probe.get_pixel(0, 0)
	check(mean.h > 0.07 and mean.h < 0.14 and mean.s > 0.3 and mean.s < 0.65, "the floor map's mean hue stays in the sand band (h %.3f s %.3f)" % [mean.h, mean.s])
	print("material_slots_test: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


# The rope shader reads UV.x once round, UV.y in metres and the tangent along the rope.
func _check_cable() -> void:
	var rope := Palette.slot_material("cable") as ShaderMaterial
	check(rope != null and rope.shader.resource_path.ends_with("/ground_cable.gdshader"), "the cable slot wears the rope shader")
	var arrays := Scatter.coil_mesh().surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var ring := 1
	while is_equal_approx(uvs[ring].y, uvs[0].y):
		ring += 1
	var seam := true
	var metres := true
	var along := tangents.size() == verts.size() * 4
	# The last two vertices are the middles of the end caps.
	for i in range(0, verts.size() - 2, ring):
		var last := i + ring - 1
		seam = seam and verts[i].is_equal_approx(verts[last]) and is_zero_approx(uvs[i].x) and is_equal_approx(uvs[last].x, 1.0)
		if i == 0:
			continue
		var step := (verts[i] - normals[i] * Scatter.COIL_TUBE) - (verts[i - ring] - normals[i - ring] * Scatter.COIL_TUBE)
		metres = metres and absf(uvs[i].y - uvs[i - ring].y - step.length()) < 0.001
		for j in range(i, i + ring):
			along = along and Vector3(tangents[j * 4], tangents[j * 4 + 1], tangents[j * 4 + 2]).dot(step.normalized()) > 0.9
	check(seam, "the cable's seam has both ends of the way round")
	check(metres, "the cable's UV.y counts metres")
	check(along, "the cable's tangents run along the rope")


func _check_tint() -> void:
	var source := Palette.look_texture("packed-sand-floor")
	var original := source.get_image().duplicate() as Image
	var tinted := Palette.look_texture("packed-sand-floor", true)
	check(source.get_image().get_data() == original.get_data(), "preparing paint keeps the original ground texture intact")
	var image := tinted.get_image()
	check(tinted == Palette.look_texture("packed-sand-floor", true) and image.has_mipmaps() and image.get_size() == original.get_size(), "the tinted image is shared at full size with distant levels")
	if original.is_compressed():
		original.decompress()
	var probe := original.duplicate() as Image
	probe.convert(Image.FORMAT_RGB8)
	probe.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	var gain := 0.85 / maxf(probe.get_pixel(0, 0).get_luminance(), 0.05)
	var correct := true
	for i in 128:
		var at := Vector2i(i * 79 % original.get_width(), i * 227 % original.get_height())
		var c := original.get_pixelv(at)
		var l := c.get_luminance()
		var target := Color(l, l, l).lerp(c, 0.35) * gain
		var actual := image.get_pixelv(at)
		for channel in 3:
			correct = correct and absf(actual[channel] - minf(target[channel], 1.0)) <= 1.01 / 255.0
	check(correct, "the tint retains 35% of the colour at the original brightness within one byte")


func _unique(items: Array) -> Dictionary:
	var seen := {}
	for item in items:
		seen[item] = true
	return seen
