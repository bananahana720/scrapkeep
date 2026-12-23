extends Node

# The export translates only the shaders of materials it finds in resource files. This gathers
# the materials the game builds in code while it plays, one of each kind, for a file that the
# export does find: res://assets/generated/code_materials.tres.

const OUT := "res://assets/generated/code_materials.tres"
const CodeMaterials := preload("res://src/presentation/code_materials.gd")
const LOOK_S := 1.0
const UNREAD := ["render_priority", "resource_local_to_scene", "resource_name", "resource_path", "script"]

var _found := {}
var _shipped := 0
var _wearer: Object
var _seen := {}
var _wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(OUT):
		for mat: Material in load(OUT).materials:
			_keep(mat)
	_shipped = _found.size()
	get_tree().node_added.connect(func(node: Node): _look.call_deferred(weakref(node)))


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_S
	_look_around()


func _look_around() -> void:
	for node in get_tree().root.find_children("*", "", true, false):
		_look(weakref(node))


func save() -> void:
	# Switches may have changed since a material was first seen.
	_seen.clear()
	_look_around()
	var file := CodeMaterials.new()
	var keys := _found.keys()
	keys.sort()
	for key in keys:
		file.materials.append(_found[key])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var error := ResourceSaver.save(file, OUT)
	print("CODE_MATERIALS count=%d error=%d" % [keys.size(), error])


func _look(ref: WeakRef) -> void:
	var node: Object = ref.get_ref()
	_wearer = node
	if node is CanvasItem:
		_take(node.material)
	elif node is WorldEnvironment:
		_sky(node.environment)
	elif node is Camera3D:
		_sky(node.environment)
	elif node is GeometryInstance3D:
		_take(node.material_override)
		_take(node.material_overlay)
		if node is MeshInstance3D and node.mesh != null:
			for i in node.mesh.get_surface_count():
				_take(node.get_active_material(i))
		elif node is MultiMeshInstance3D and node.multimesh != null:
			_mesh(node.multimesh.mesh)
		elif node is CPUParticles3D:
			_mesh(node.mesh)
		elif node is GPUParticles3D:
			_take(node.process_material)
			for i in node.draw_passes:
				_mesh(node.get_draw_pass_mesh(i))
	elif node is GPUParticles2D:
		_take(node.process_material)


func _mesh(mesh: Mesh) -> void:
	if mesh != null:
		for i in mesh.get_surface_count():
			_take(mesh.surface_get_material(i))


func _sky(environment: Environment) -> void:
	if environment != null and environment.sky != null:
		_take(environment.sky.sky_material)


func _take(mat: Material) -> void:
	if mat == null or _seen.has(mat.get_instance_id()):
		return
	_seen[mat.get_instance_id()] = true
	_take(mat.next_pass)
	# The export finds a file's own materials, but not what code switched on in one after loading it.
	if mat.resource_path == "" or mat is BaseMaterial3D:
		_keep(_bare(mat))


# In an export the file is fixed, so what counts there is the line that says what it lacks.
func _keep(mat: Material) -> void:
	var kind := _kind(mat)
	if _found.has(kind):
		return
	_found[kind] = mat
	if _shipped > 0:
		print("CODE_MATERIAL_NEW %s: %s" % [_wearer.get_path() if _wearer is Node and _wearer.is_inside_tree() else _wearer, kind.left(300).c_escape()])


# Only what decides the shader's code: switches and modes. Colours, numbers and pictures do not.
static func _bare(mat: Material) -> Material:
	if mat is ShaderMaterial:
		var bare := ShaderMaterial.new()
		if mat.shader != null and _written_in_code(mat.shader):
			bare.shader = Shader.new()
			bare.shader.code = mat.shader.code
		else:
			bare.shader = mat.shader
		return bare
	var copy: Material = ClassDB.instantiate(mat.get_class())
	for row in mat.get_property_list():
		if not row.usage & PROPERTY_USAGE_STORAGE or row.name in UNREAD:
			continue
		var value: Variant = mat.get(row.name)
		if value is bool or value is int:
			copy.set(row.name, value)
		elif value is Texture and mat is ParticleProcessMaterial:
			copy.set(row.name, PlaceholderTexture2D.new())
	return copy


static func _written_in_code(shader: Shader) -> bool:
	return shader.resource_path == "" or shader.resource_path.contains("::")


static func _kind(mat: Material) -> String:
	if mat is ShaderMaterial:
		if mat.shader == null:
			return "empty"
		return "shader " + (mat.shader.code if _written_in_code(mat.shader) else mat.shader.resource_path)
	var words := [mat.get_class()]
	for row in mat.get_property_list():
		if row.usage & PROPERTY_USAGE_STORAGE and not row.name in UNREAD:
			var value: Variant = mat.get(row.name)
			if value is bool or value is int or value is Texture:
				words.append("%s=%s" % [row.name, value if not value is Texture else "picture"])
	return " ".join(words)
