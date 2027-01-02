extends SceneTree

# Rule: an export ships a finished shader for everything the game draws with. What the code has, the export reads for
# itself; the file in the repository holds the rest, one of each kind. What does not change the shader, such as a note
# on a material, makes no new kind. A label counts by its switches.
# guards: src/world/park/park_terrain.gd ground_shaders loose_ground_material
# PLANT --plant-left-out -> [every shader file, ground and effect of the game is on the list an export makes]
# PLANT --plant-old-ground -> [the file holds no ground: the export reads today's]

const T := preload("res://tests/support/t.gd")
const Collector := preload("res://tools/code_materials.gd")
const TitleReveal := preload("res://src/boot/title_reveal.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Vfx := preload("res://src/presentation/vfx.gd")

var t := T.new("code_materials_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# One shader that is gone, and the export ships none of them.
	var file := load(Collector.OUT)
	t.check("the shipped file loads, so every shader it names is there", file != null)
	if file == null:
		quit(t.verdict())
		return
	var collector := Collector.new()
	root.add_child(collector)
	_whole(collector.all_kinds(), file.get(&"materials"))
	var shipped := collector.count()
	t.check("the shipped file holds no kind twice", shipped > 0 and not Collector.repeats(file.get(&"materials")))
	await _show(_block(1))
	t.check("a kind the file lacks is collected", collector.count() == shipped + 1)
	await _show(_block(2))
	t.check("a note on a material makes no new kind", collector.count() == shipped + 1)
	await _show(_label())
	t.check("a label's shader is collected", collector.count() == shipped + 2)
	await _show(_label())
	t.check("the same label again makes no new kind", collector.count() == shipped + 2)
	quit(t.verdict())


# Counted here in other ways than the list is made, so that a hole in the one shows in the other.
func _whole(listed: Array, kept: Array[Material]) -> void:
	var wanted := {"shader " + TitleReveal.POSTER: "the boot card's poster", "shader " + String(CliffSkin.PAINTS.granite): "the granite"}
	for path in _files("res://src") + _files("res://assets"):
		wanted["shader " + path] = path
	for id: String in ParkTerrain.FLOOR_PATCHES:
		var render := ParkTerrain.make_render(root, "Asked", id)
		var material: Object = render.get(&"material")
		var drawn: Shader = material.get(&"shader_override")
		wanted["shader " + drawn.code] = "the ground of " + id
		render.free()
	for id: String in FxLibrary.SPECS:
		wanted["shader " + FxLibrary.look_material(FxLibrary.look(id), FxLibrary.spec(id)["blend"]).shader.code] = id
	for kind: String in Vfx.BURST_LOOKS:
		wanted["shader " + FxLibrary.look_material(Vfx.BURST_LOOKS[kind]).shader.code] = kind
	wanted["shader " + Bolts.TICK_SHADER] = "a shader written in the code"
	if T.plant_active("--plant-left-out"):
		listed.erase("shader " + String(CliffSkin.PAINTS.granite))
	var has := {}
	for kind: String in listed:
		has[kind] = true
	var missing := wanted.keys().filter(func(kind: String) -> bool: return not has.has(kind)).map(func(kind: String) -> String: return wanted[kind])
	var _all := t.check("every shader file, ground and effect of the game is on the list an export makes", wanted.size() > 250 and missing.is_empty(), "%d wanted, missing %s" % [wanted.size(), missing])
	var grounds := kept.filter(Collector.is_ground).size() + (1 if T.plant_active("--plant-old-ground") else 0)
	var _none := t.check("the file holds no ground: the export reads today's", grounds == 0, "%d" % grounds)


func _files(folder: String) -> Array[String]:
	var found: Array[String] = []
	for inner in DirAccess.get_directories_at(folder):
		if folder.path_join(inner) != Collector.BENCH:
			found.append_array(_files(folder.path_join(inner)))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gdshader"):
			found.append(folder.path_join(file))
	return found


func _show(node: Node3D) -> void:
	root.add_child(node)
	await process_frame
	await process_frame
	node.queue_free()


func _block(note: int) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_SUB
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.set_meta(&"note", note)
	var block := MeshInstance3D.new()
	block.mesh = BoxMesh.new()
	block.material_override = mat
	return block


func _label() -> Label3D:
	var label := Label3D.new()
	label.text = "A"
	label.shaded = true
	label.fixed_size = true
	label.alpha_cut = Label3D.ALPHA_CUT_HASH
	return label
