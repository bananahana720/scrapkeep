extends SceneTree

# Rule: the file of materials built in code holds one of each kind. What does not change the
# shader, such as a note on a material, makes no new kind. A label counts by its switches.

const T := preload("res://tests/support/t.gd")
const Collector := preload("res://tools/code_materials.gd")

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
