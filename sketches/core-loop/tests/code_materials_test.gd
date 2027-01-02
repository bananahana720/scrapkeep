extends SceneTree

# Rule: the file of materials built in code holds one of each kind. What does not change the
# shader, such as a note on a material, makes no new kind. A label counts by its switches.
# PLANT --plant-stale -> [every effect's shader is shipped as the game builds it]
# PLANT --plant-left -> [no effect's shader is shipped that the game no longer builds]
# PLANT --plant-old-text -> [every shader written in the code is shipped as it is written]
# PLANT --plant-old-ground -> [no ground is shipped that no park has any more]

const T := preload("res://tests/support/t.gd")
const Collector := preload("res://tools/code_materials.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
# Only the shaders of FxLibrary have it.
const FX_MARK := "instance uniform float fx_style"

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
	t.check("the boot card's poster is shipped with the text it has today", load(Collector.OUT).materials.any(func(mat: Material) -> bool:
		return mat is ShaderMaterial and mat.shader != null and mat.shader.code == Collector.TitleReveal.POSTER))
	_effects(file)
	_written(file.get(&"materials"))
	var shipped := collector.count()
	t.check("the shipped file holds no kind twice", shipped > 0 and shipped == load(Collector.OUT).materials.size())
	await _show(_block(1))
	t.check("a kind the file lacks is collected", collector.count() == shipped + 1)
	await _show(_block(2))
	t.check("a note on a material makes no new kind", collector.count() == shipped + 1)
	await _show(_label())
	t.check("a label's shader is collected", collector.count() == shipped + 2)
	await _show(_label())
	t.check("the same label again makes no new kind", collector.count() == shipped + 2)
	quit(t.verdict())


# The game builds an effect's shader from text. One letter off in the shipped file and the game builds it anew in play.
func _effects(file: Resource) -> void:
	var built := {}
	for id: String in FxLibrary.SPECS:
		built[FxLibrary.look_material(FxLibrary.look(id), FxLibrary.spec(id)["blend"]).shader.code] = id
	for kind: String in Vfx.BURST_LOOKS:
		built[FxLibrary.look_material(Vfx.BURST_LOOKS[kind]).shader.code] = kind
	var listed := {}
	for mat: Material in file.materials:
		if mat is ShaderMaterial and mat.shader != null and FX_MARK in mat.shader.code:
			listed[mat.shader.code] = true
	if T.plant_active("--plant-stale"):
		var first: String = listed.keys()[0]
		listed.erase(first)
	if T.plant_active("--plant-left"):
		listed[listed.keys()[0] + "\n"] = true
	var missing := built.keys().filter(func(code: String) -> bool: return not listed.has(code)).map(func(code: String) -> String: return built[code])
	var left := listed.keys().filter(func(code: String) -> bool: return not built.has(code)).size()
	t.check("every effect's shader is shipped as the game builds it", built.size() > 1 and missing.is_empty(), "%d kinds, missing for %s" % [built.size(), missing])
	t.check("no effect's shader is shipped that the game no longer builds", left == 0, "%d left over" % left)


# A changed line in a park's ground or in an effect leaves the old text in the file, and a first start translates the new one in play.
func _written(shipped: Array[Material]) -> void:
	var texts := Collector.written_texts(root)
	if T.plant_active("--plant-old-text"):
		texts[texts.keys()[0] + "\n"] = "planted"
	var listed := {}
	for mat: Material in shipped:
		var drawn := mat as ShaderMaterial
		if drawn != null and drawn.shader != null:
			listed[drawn.shader.code] = true
	if T.plant_active("--plant-old-ground"):
		listed[texts.keys()[0] + "\n"] = true
	var missing := {}
	for code: String in texts:
		if not listed.has(code):
			missing[texts[code]] = true
	var old := listed.keys().filter(func(code: String) -> bool: return Collector.is_ground(code) and not texts.has(code)).size()
	var cure := "godot --headless --path . --script res://tools/ship_shaders.gd"
	var _all := t.check("every shader written in the code is shipped as it is written", texts.size() > 60 and missing.is_empty(), "%d texts, missing from %s; cure: %s" % [texts.size(), missing.keys(), cure])
	var _none := t.check("no ground is shipped that no park has any more", old == 0, "%d left over; cure: %s" % [old, cure])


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
