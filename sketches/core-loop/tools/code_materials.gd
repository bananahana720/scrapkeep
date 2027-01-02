extends Node

# The export translates only the shaders of materials it finds in resource files. This gathers
# the materials the game builds in code while it plays, one of each kind, for a file that the
# export does find: res://assets/generated/code_materials.tres.
# It starts from what that file holds, so an entry stays until someone takes it out. Some entries
# are only a shader's text: the poster of the boot card, which is gone before the sweep begins, the
# ground shaders Terrain3D writes for itself, and materials changed or replaced within one frame,
# which the sweep never sees. tools/unshipped_shaders.gd finds those in an export.
# The file holds only what play alone shows. All else written() reads from the code: the ground of every park, every shader
# file, every effect, and every shader written out in one piece. An export joins the two (tools/ship_shaders.gd), so a
# changed shader needs nothing rebuilt by hand.

const OUT := "res://assets/generated/code_materials.tres"
const CodeMaterials := preload("res://src/presentation/code_materials.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const TitleReveal := preload("res://src/boot/title_reveal.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const GAME := ["res://src", "res://assets"]
# Never in a player's hands.
const BENCH := "res://src/dev"
const QUOTES := "\"\"\""
const LOOK_S := 1.0
const UNREAD := ["render_priority", "resource_local_to_scene", "resource_name", "resource_path", "script"]

# A whole shader on one line of code.
static var _one_line := RegEx.create_from_string("= \"(shader_type[^\"]*)\"\\n")

var _found := {}
var _from_code: Dictionary[String, Material] = {}
var _shipped := 0
var _unread := false
var _wearer: Object
var _seen := {}
var _wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(OUT):
		var file := load(OUT)
		_unread = file == null
		if _unread:
			push_error("%s does not load, most likely because it names a shader that is gone. Nothing is saved over it." % OUT)
			return
		for mat: Material in file.materials:
			_keep(bare(mat))
	_from_code = written(self)
	for kind: String in _from_code:
		_keep(_from_code[kind])
	_shipped = _found.size()
	_wearer = self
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


func count() -> int:
	return _found.size()


func save() -> void:
	if _unread:
		return
	# Switches may have changed since a material was first seen.
	_seen.clear()
	_look_around()
	# A ground that is not in the code any more is an old one.
	var only_play := func(kind: String) -> bool: return not _from_code.has(kind) and not is_ground(_found[kind])
	var _error := _write(_found.keys().filter(only_play), OUT)


# The whole list, as an export reads it.
func save_whole(path: String) -> Error:
	return ERR_FILE_CORRUPT if _unread else _write(_found.keys(), path)


func all_kinds() -> Array:
	return _found.keys()


func _write(keys: Array, path: String) -> Error:
	var file := CodeMaterials.new()
	keys.sort()
	for key: String in keys:
		file.materials.append(_found[key])
	var _made := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var error := ResourceSaver.save(file, path)
	print("CODE_MATERIALS count=%d error=%d" % [keys.size(), error])
	return error


# Every kind of shader that can be known without playing.
static func written(parent: Node) -> Dictionary[String, Material]:
	var kinds: Dictionary[String, Material] = {}
	for id: String in ParkTerrain.FLOOR_PATCHES:
		for shader: Shader in ParkTerrain.ground_shaders(parent, id):
			_add(shader, kinds)
	for folder: String in GAME:
		_read_folder(folder, kinds)
	for id: String in FxLibrary.SPECS:
		_add(FxLibrary.look_material(FxLibrary.look(id), FxLibrary.spec(id)["blend"]).shader, kinds)
	for kind: String in Vfx.BURST_LOOKS:
		_add(FxLibrary.look_material(Vfx.BURST_LOOKS[kind]).shader, kinds)
	_add_text(TitleReveal.POSTER, kinds)
	return kinds


static func _add(shader: Shader, kinds: Dictionary[String, Material]) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var plain := bare(mat)
	kinds[kind_of(plain)] = plain


static func _add_text(code: String, kinds: Dictionary[String, Material]) -> void:
	# What is filled in or joined to another piece is no shader yet: only play shows those.
	if code.strip_edges().begins_with("shader_type") and code.contains("void fragment(") and not code.contains("%s"):
		var shader := Shader.new()
		shader.code = code
		_add(shader, kinds)


static func repeats(materials: Array[Material]) -> bool:
	var seen := {}
	for mat: Material in materials:
		seen[kind_of(mat)] = true
	return seen.size() != materials.size()


# A file's own shader may use the same includes, as the granite does: it is never out of date.
static func is_ground(mat: Material) -> bool:
	var drawn := mat as ShaderMaterial
	if drawn == null or drawn.shader == null or not _written_in_code(drawn.shader):
		return false
	var code := drawn.shader.code
	return code.contains(ParkTerrain.SUN_FLOOR) or code.contains(ParkTerrain.WORLD_PAINT) and code.contains("_height_maps")


static func _read_folder(folder: String, kinds: Dictionary[String, Material]) -> void:
	if folder == BENCH:
		return
	for inner in DirAccess.get_directories_at(folder):
		_read_folder(folder.path_join(inner), kinds)
	for file in DirAccess.get_files_at(folder):
		var path := folder.path_join(file)
		if file.get_extension() == "gdshader":
			var shader: Shader = load(path)
			_add(shader, kinds)
		elif file.get_extension() == "gd":
			_read_script(FileAccess.get_file_as_string(path), kinds)


static func _read_script(source: String, kinds: Dictionary[String, Material]) -> void:
	var parts := source.split(QUOTES)
	for i in range(1, parts.size() - 1, 2):
		var after := parts[i + 1].get_slice("\n", 0).strip_edges()
		if after == "" or after == ")":
			_add_text(parts[i].c_unescape(), kinds)
	for found in _one_line.search_all(source):
		_add_text(found.get_string(1).c_unescape(), kinds)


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
		if node is Label3D or node is SpriteBase3D:
			_keep(_lettering(node))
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
	elif node != null and node.is_class("Terrain3D") and node.material != null:
		# A park's own ground comes from written().
		var ground: Object = node.material
		if not ground.get(&"shader_override_enabled"):
			take_text(RenderingServer.shader_get_code(ground.call(&"get_shader_rid")))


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
		_keep(bare(mat))


func take_text(code: String) -> void:
	if code == "":
		return
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	_keep(mat)


# Labels and sprites have no material to read: the engine makes one from their switches
# (BaseMaterial3D::get_material_for_2d), and this has to come out as the same shader.
static func _lettering(node: GeometryInstance3D) -> Material:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if node.shaded else BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED if node.double_sided else BaseMaterial3D.CULL_BACK
	if node is Label3D or node.transparent:
		mat.transparency = {
			Label3D.ALPHA_CUT_DISCARD: BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,
			Label3D.ALPHA_CUT_OPAQUE_PREPASS: BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS,
			Label3D.ALPHA_CUT_HASH: BaseMaterial3D.TRANSPARENCY_ALPHA_HASH,
		}.get(node.alpha_cut, BaseMaterial3D.TRANSPARENCY_ALPHA)
	mat.vertex_color_is_srgb = true
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = node.no_depth_test
	mat.fixed_size = node.fixed_size
	mat.alpha_antialiasing_mode = node.alpha_antialiasing_mode
	mat.texture_filter = node.texture_filter
	mat.texture_repeat = false
	mat.billboard_mode = node.billboard
	mat.billboard_keep_scale = node.billboard != BaseMaterial3D.BILLBOARD_DISABLED
	return mat


# In an export the file is fixed, so what counts there is the line that says what it lacks.
func _keep(mat: Material) -> void:
	var kind := kind_of(mat)
	if _found.has(kind):
		return
	_found[kind] = mat
	if _shipped > 0:
		var plain := [] if mat is ShaderMaterial else Array(kind_of(ClassDB.instantiate(mat.get_class())).split(" ").slice(1))
		var words := Array(kind.split(" ")).filter(func(word: String): return not word in plain)
		print("CODE_MATERIAL_NEW %s: %s" % [_wearer.get_path() if _wearer is Node and _wearer.is_inside_tree() else _wearer, " ".join(words).left(300).c_escape()])


# Only what decides the shader's code: switches and modes. Colours, numbers and pictures do not.
static func bare(mat: Material) -> Material:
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
		if not _counts(row):
			continue
		var value: Variant = mat.get(row.name)
		if value is bool or value is int:
			copy.set(row.name, value)
		elif value is Texture and mat is ParticleProcessMaterial:
			copy.set(row.name, PlaceholderTexture2D.new())
	return copy


static func _counts(row: Dictionary) -> bool:
	return row.usage & PROPERTY_USAGE_STORAGE and not row.name in UNREAD and not row.name.begins_with("metadata/")


static func _written_in_code(shader: Shader) -> bool:
	return shader.resource_path == "" or shader.resource_path.contains("::")


static func kind_of(mat: Material) -> String:
	if mat is ShaderMaterial:
		if mat.shader == null:
			return "empty"
		return "shader " + (mat.shader.code if _written_in_code(mat.shader) else mat.shader.resource_path)
	var words := [mat.get_class()]
	for row in mat.get_property_list():
		if _counts(row):
			var value: Variant = mat.get(row.name)
			if value is bool or value is int or value is Texture:
				words.append("%s=%s" % [row.name, value if not value is Texture else "picture"])
	return " ".join(words)
