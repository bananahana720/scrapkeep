extends SceneTree

# The polish bake shows through runtime materials (BakeLook): the UV2 shade lands on the faces
# outside the vertex-colour slots, owned materials change in place so the hit flash still shows,
# shared ones get twins, the vertex-colour slots only lose the world grain, and the hazard stripe
# and unbaked meshes stay as they are. Also pins the grain opt-out that keeps UV1 masks mapped.
# Last, the worn paint on machines: the bake keeps it, and what glows or is glass stays clean.
const T := preload("res://tests/support/t.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const Palette := preload("res://src/core/palette.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Brute := preload("res://src/combat/plated_brute.gd")
const Cast := preload("res://src/combat/salvage_cast.gd")
const LaidPart := preload("res://src/combat/laid_part.gd")

var t := T.new("bake_look_test")


func _initialize() -> void:
	_run.call_deferred()


func _surface(mesh: ArrayMesh, slot: String, baked: bool, mat: Material) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	# What the importer derives from the polished GLBs' single-point UV1: a tangent along the normal.
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	if baked:
		arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(1, 0.5), Vector2(0.4, 0.5), Vector2(1, 0)])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var i := mesh.get_surface_count() - 1
	mesh.surface_set_name(i, slot)
	mesh.surface_set_material(i, mat)


func _shade(ramp: Image, open: float, wear_v: float) -> float:
	return ramp.get_pixel(roundi(open * (BakeLook.RAMP - 1)), roundi(wear_v * (BakeLook.RAMP - 1))).r


func _run() -> void:
	var ramp := BakeLook.ramp().get_image()
	t.near("open, unworn: no shade", _shade(ramp, 1.0, 0.5), 1.0, 0.02)
	t.near("fully covered: the bake's AO multiplier", _shade(ramp, 0.0, 0.5), 1.0 - BakeLook.AO_STRENGTH, 0.02)
	t.near("glTF V 1 is the crease: the bake's wear multiplier", _shade(ramp, 1.0, 1.0), 1.0 - BakeLook.EDGE, 0.02)
	t.near("glTF V 0 is the worn convex edge: a multiply stops at neutral", _shade(ramp, 1.0, 0.0), 1.0, 0.02)

	var flash := Palette.solid(Color.WHITE)
	var paint := Palette.solid(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	var rubber := Palette.solid(Palette.CHARCOAL)
	var both := Palette.solid(Palette.BRASS)
	var stripe := Palette.hazard_stripe()
	var grain := rubber.normal_texture
	var body := ArrayMesh.new()
	_surface(body, "fleet_paint", true, paint)
	_surface(body, "paint", true, paint)
	_surface(body, "rubber", true, rubber)
	_surface(body, "bare_metal", true, stripe)
	_surface(body, "brass", true, both)
	var warning := StandardMaterial3D.new()
	warning.albedo_texture = Threat.Painter.stripe_texture()
	_surface(body, "bare_metal", true, warning)
	var bare := ArrayMesh.new()
	_surface(bare, "brass", false, both)
	var root := Node3D.new()
	var view := MeshInstance3D.new()
	view.mesh = body
	view.set_surface_override_material(0, flash)
	root.add_child(view)
	# A surface with a real UV1 and sound tangents, as an authored normal map needs them.
	var authored := ArrayMesh.new()
	var mapped_arrays := []
	mapped_arrays.resize(Mesh.ARRAY_MAX)
	mapped_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	mapped_arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	mapped_arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	mapped_arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	mapped_arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(1, 0.5), Vector2(1, 0.5), Vector2(1, 0.5)])
	authored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mapped_arrays)
	authored.surface_set_name(0, "rubber")
	authored.surface_set_material(0, rubber)
	var mapped := MeshInstance3D.new()
	mapped.mesh = authored
	root.add_child(mapped)
	var plain := MeshInstance3D.new()
	plain.mesh = bare
	root.add_child(plain)

	t.eq("baked surfaces dressed, stripes and the mixed owned material skipped", BakeLook.dress(root, [flash, both]), 4)
	var safe := view.mesh as ArrayMesh
	t.check("a shaded mesh with tangents along its normals is swapped for a rebuilt copy", safe != body and safe.get_surface_count() == body.get_surface_count())
	var good := true
	for i in safe.get_surface_count():
		var arrays := safe.surface_get_arrays(i)
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for v in normals.size():
			var tangent := Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2])
			var square := absf(tangent.length() - 1.0) < 0.01 and absf(tangent.dot(normals[v])) < 0.01
			# Vertex-colour slots draw no shade layer, so theirs may stay as imported.
			good = good and (square or BakeLook.vertex_baked(safe, i))
		good = good and safe.surface_get_name(i) == body.surface_get_name(i) and (safe.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0
	t.check("its tangents are square to the normals (the detail layer's NORMAL_MAP drew such quads black); names and UV2 kept", good)
	t.check("the rebuilt copy is shared, so every instance of a kind draws one mesh", BakeLook.tangent_safe(body) == safe and BakeLook.tangent_safe(safe) == safe)
	t.check("an unshaded mesh keeps its own resource", plain.mesh == bare)
	t.check("a mesh with a real UV1 and sound tangents keeps its own resource and tangents", mapped.mesh == authored)
	t.check("owned flash paint shaded in place, so the hit flash still shows", view.get_active_material(0) == flash
		and flash.get_meta("bake_look", false) and flash.detail_albedo == BakeLook.ramp()
		and flash.detail_uv_layer == BaseMaterial3D.DETAIL_UV_2 and flash.detail_blend_mode == BaseMaterial3D.BLEND_MODE_MUL
		and not flash.uv2_triplanar)
	t.check("the shade samples texel centres, so an open face never wraps to the covered column",
		flash.uv2_offset.x > 0.0 and flash.uv2_scale.x < 1.0)
	t.check("shaded paint loses the world grain (soft toy)", flash.normal_texture == null and not flash.uv1_triplanar)
	var vc := safe.surface_get_material(1) as StandardMaterial3D
	t.check("vertex-colour slot gets a smooth twin: grain off, no second shade", vc != paint
		and vc.get_meta("bake_smooth", false) and not vc.detail_enabled and vc.normal_texture == null and vc.vertex_color_use_as_albedo)
	var twin := safe.surface_get_material(2) as StandardMaterial3D
	t.check("shared rubber swapped for a shaded twin; the original keeps its grain", twin != rubber
		and twin.get_meta("bake_look", false) and rubber.normal_texture == grain and not rubber.get_meta("bake_look", false))
	t.check("hazard stripe stays flat", safe.surface_get_material(3) == stripe and not stripe.get_meta("bake_look", false))
	t.check("a script's own stripe (the threat texture) stays flat", safe.surface_get_material(5) == warning and not warning.get_meta("bake_look", false))
	t.check("owned material that also draws an unbaked mesh stays as it is, so its changes keep drawing",
		safe.surface_get_material(4) == both and not both.get_meta("bake_look", false) and bare.surface_get_material(0) == both)
	var debris := BakeLook.unbaked(flash) as StandardMaterial3D
	t.check("a mesh with no UV2 borrows the material without the shade", debris != flash and not debris.detail_enabled
		and debris.albedo_color == flash.albedo_color and BakeLook.unbaked(rubber) == rubber)
	t.eq("dressing again changes nothing", BakeLook.dress(root, [flash, both]), 0)
	t.check("twins are shared between instances", BakeLook.twin(rubber) == twin)

	var ungrained := Palette.solid(Palette.BRASS, 0.0, false)
	t.check("solid without grain keeps plain UV1 for its own mask", not ungrained.uv1_triplanar and ungrained.normal_texture == null
		and not ungrained.detail_enabled and ungrained.get_meta("palette_solid", false))
	var enemy := Enemy.new()
	var plate: StandardMaterial3D = enemy._plate_material()
	t.check("plate rim mask maps on the mesh's UV1, not world grain (it striped the plates)", not plate.uv1_triplanar and plate.emission_texture != null)
	t.eq("edge lift shader is loaded from a decoupled .gdshader file", BakeLook.edge_lift().shader.resource_path, "res://assets/shaders/edge_lift.gdshader")
	enemy.free()
	root.free()
	_worn_paint()
	quit(t.verdict())


func _worn_paint() -> void:
	var stand := Node3D.new()
	var owned := Palette.solid(Color.WHITE)
	var shared := Palette.solid(Palette.BRASS)
	Palette.machine_grain(owned)
	Palette.machine_grain(shared)
	var body := ArrayMesh.new()
	_surface(body, "fleet_paint", true, owned)
	_surface(body, "brass", true, shared)
	var view := MeshInstance3D.new()
	view.mesh = body
	stand.add_child(view)
	var _ok1 := t.eq("worn paint is still dressed with the baked shade", BakeLook.dress(stand, [owned]), 2)
	for i in 2:
		var mat := view.get_active_material(i) as StandardMaterial3D
		var _ok2 := t.check("and keeps its tint, relief and shine through it (surface %d)" % i, mat.detail_albedo == BakeLook.ramp()
			and mat.albedo_texture == Palette.COAT_TINT and mat.normal_enabled and mat.normal_texture == Palette.COAT_RELIEF
			and mat.roughness_texture == Palette.COAT_RELIEF)
		# A pattern laid in the world would slide over a machine that moves.
		var _ok3 := t.check("lying on the model, not in the world (surface %d)" % i, mat.uv1_triplanar and not mat.uv1_world_triplanar)
	var _laid_down := LaidPart.new([view], Vector2.ONE, 0.1)
	var _ok4 := t.check("a part in worn paint can still go thin before the lens", view.get_active_material(0) is ShaderMaterial)
	stand.free()

	var plain := EnemyModelKit.dress_plate(Palette.solid(Palette.RUST))
	var lit := EnemyModelKit.dress_plate(Palette.solid(Palette.HAZARD, 0.6))
	var _ok5 := t.check("plain plate of a machine wears it too, in its own size", plain.albedo_texture == Palette.COAT_TINT
		and not plain.uv1_world_triplanar and plain.uv1_scale.is_equal_approx(Vector3.ONE / 1.4))
	var _ok6 := t.check("a warning mark never does", lit.albedo_texture != Palette.COAT_TINT and lit.normal_texture != Palette.COAT_RELIEF)

	var recoated := Palette.solid(Color.WHITE)
	Palette.machine_grain(recoated)
	Palette.surface_grain(recoated)
	var _bare := t.check("a machine that goes back to the plain grain keeps no piece of the coat", recoated.albedo_texture == null)

	# The paint only darkens, so a dark tile would dull every warning on a machine.
	var tile := Palette.COAT_TINT.get_image()
	if tile.is_compressed():
		var _plain_now := tile.decompress()
	var light := 0.0
	for y in tile.get_height():
		for x in tile.get_width():
			light += tile.get_pixel(x, y).get_luminance()
	var _ok7 := t.check("the worn paint is light on average", light / (tile.get_width() * tile.get_height()) > 0.85)

	var yard := Node3D.new()
	get_root().add_child(yard)
	var brute := Brute.new()
	yard.add_child(brute)
	brute.setup(null, null, yard, func() -> bool: return true, 1.0, {"kind": "plated_brute"})
	var plates := brute.find_child("BrutePlates", true, false) as MeshInstance3D
	var enamel := plates.material_override as StandardMaterial3D
	var _ok8 := t.check("the brute's armour wears it on its second layout", enamel.detail_enabled and enamel.detail_albedo == Palette.COAT_TINT
		and enamel.detail_normal == Palette.COAT_RELIEF and enamel.detail_uv_layer == BaseMaterial3D.DETAIL_UV_2)
	var mesh := plates.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var finishes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var places: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var laid := places.size() == points.size() and tangents.size() == points.size() * 4
	var unworn := 0
	var stained := 0
	var skewed := 0
	for corner in range(0, indices.size() if laid else 0, 3):
		var a := points[indices[corner]]
		var axis := (points[indices[corner + 2]] - a).cross(points[indices[corner + 1]] - a).abs().max_axis_index()
		for index in range(corner, corner + 3):
			var at := indices[index]
			var tangent := Vector3(tangents[at * 4], tangents[at * 4 + 1], tangents[at * 4 + 2])
			skewed += int(absf(tangent.length() - 1.0) > 0.01 or absf(tangent[axis]) > 0.01)
			if int(finishes[at].y * Cast.FINISHES.size()) in [Cast.BONE, Cast.GLASS, Cast.RIM, Cast.LENS]:
				unworn += 1
				stained += int(not places[at].is_equal_approx(Cast.COAT_CLEAN))
	var _ok9 := t.check("what glows or is glass on it stays clean", laid and unworn > 0 and stained == 0, "%d of %d worn" % [stained, unworn])
	var _ok10 := t.check("its tangents lie flat in their faces", laid and skewed == 0, "%d skewed" % skewed)
	var _ok11 := t.check("and it keeps both its faces", mesh.get_blend_shape_count() == 2)
	yard.free()
