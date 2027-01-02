extends SceneTree

# PLANT --plant-level-block -> [tilted beds follow a loose block]

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const ROCK := preload("res://assets/shaders/world_rock.gdshader")
const SHARED := ["world_surface.gdshaderinc", "world_concrete.gdshaderinc", "highdraft_", "crown_gran", "crown_glass"]
const SCANS := "res://assets/textures/surfaces/surfaces.json"
const Finishes := preload("res://src/presentation/highdraft_finishes.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")

var t := T.new("world_surface_test")


func _slot(label: String) -> Material:
	var material := StandardMaterial3D.new()
	material.resource_name = label
	return material


func _initialize() -> void:
	var housing := Node3D.new()
	var rock := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	var surfaces := [_slot("world_rock"), _slot("sluice_iron"), _slot("world_rock_loose")]
	for i in surfaces.size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().surface_get_arrays(0))
		mesh.surface_set_material(i, surfaces[i])
	rock.mesh = mesh
	housing.add_child(rock)
	rock.rotate_z(0.61)
	var block := MeshInstance3D.new()
	block.mesh = mesh
	block.material_override = surfaces[2]
	rock.add_child(block)
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.mesh = BoxMesh.new()
	batch.multimesh.mesh.surface_set_material(0, surfaces[0])
	housing.add_child(batch)
	WorldSurface.dress(housing)
	var fixed := rock.get_active_material(0) as ShaderMaterial
	var loose := rock.get_active_material(2) as ShaderMaterial
	t.check("fixed stone uses the shared shader and world beds",
		fixed != null and fixed.shader == ROCK and fixed.get_shader_parameter("loose") == false)
	t.check("non-rock trim keeps its loaded material", rock.get_active_material(1) == surfaces[1])
	t.check("the instance swap leaves the imported mesh untouched",
		mesh.surface_get_material(0) == surfaces[0] and mesh.surface_get_material(2) == surfaces[2])
	t.check("a nested override and a stone batch share their respective finishes",
		block.material_override == loose and batch.material_override == fixed)
	WorldSurface.dress(rock)
	t.check("dressing a mesh root again reuses both finishes",
		rock.get_active_material(0) == fixed and rock.get_active_material(2) == loose)
	if T.plant_active("--plant-level-block"):
		rock.set_surface_override_material(2, fixed)
		loose = rock.get_active_material(2) as ShaderMaterial
	t.check("tilted beds follow a loose block",
		loose != null and loose.shader == ROCK and loose.get_shader_parameter("loose") == true)
	for id: String in ParkDefs.SURFACES:
		t.check("%s: granite belongs to World 3 alone" % id, WorldSurface.is_granite(id) == (id in ["park_islands", "park_crown"]))
	var hung := Finishes.park_surface("landmark_sky_island_mid", StandardMaterial3D.new()) as ShaderMaterial
	t.check("the hanging isle is the rock of its world and its paint is no mask", hung != null and hung.shader == ROCK
		and hung.get_shader_parameter("loose") == true and hung.get_shader_parameter("painted") == false)
	var spire := Finishes.park_surface("landmark_spire", StandardMaterial3D.new()) as ShaderMaterial
	t.check("the spire is granite, in a shader of its own", spire != null and spire.shader.resource_path.ends_with("crown_spire.gdshader")
		and "crown_granite(" in spire.shader.code)
	t.check("and reads its fresh breaks and wet ledges from a volume", spire != null and spire.get_shader_parameter("marks") is Texture3D)
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var posts := 0
	for row: Dictionary in park.park_rows:
		if row.recipe != "anchor_hoodoo" or posts == 3:
			continue
		posts += 1
		var stand := Node3D.new()
		root.add_child(stand)
		var field := Recipes.place_anchor_field(row, stand)
		var bare := field.find_children("*", "MultiMeshInstance3D", true, false).filter(func(view: MultiMeshInstance3D) -> bool:
			var post := view.material_override as ShaderMaterial
			return post == null or post.shader != ROCK or not post.get_shader_parameter("foot_m") > 0.0)
		t.eq("%s wears the rock of its world and a dark foot" % row.id, bare, [])
		stand.free()
	t.eq("the Crown has rock posts", posts, 3)
	housing.free()
	WorldSurface.reset()
	var cover := WorldSurface.cover_map([], {}, [[[0, -40], [0, 0], [30, 40]]]).get_image()
	var ruts_gone := func(x: int, z: int) -> float: return cover.get_pixel((x >> 1) + 400, (z >> 1) + 400).g
	t.near("beside a ball's track the road has no ruts", ruts_gone.call(6, -20), 1.0, 0.01)
	t.near("round its bend neither", ruts_gone.call(16, 16), 1.0, 0.01)
	t.check("they come back bit by bit", ruts_gone.call(12, -20) > 0.2 and ruts_gone.call(12, -20) < 0.8)
	t.eq("and further off they are all there", ruts_gone.call(-18, -20), 0.0)
	_check_scan_sizes()
	_check_scan_levels()
	t.eq("every shader on the shared rock code compiles", _broken_shaders(), [])
	quit(t.verdict())


# Read from the first 30 bytes of each WebP (VP8X: width and height less one, 24 bits each), so no scan is loaded.
func _check_scan_sizes() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCANS))
	var stacks: Dictionary = table.stacks
	var sizes: Dictionary = table.sizes
	var _some := t.check("surfaces.json has stacks", not stacks.is_empty())
	for stack: String in stacks:
		for kind: String in ["_ah.webp", "_nr.webp"]:
			var path := SCANS.get_base_dir().path_join(stack + kind)
			var head := FileAccess.open(path, FileAccess.READ).get_buffer(30)
			var sheet := Vector2(head.decode_u32(23) >> 8, head.decode_u32(26) >> 8) + Vector2.ONE
			var slices := ConfigFile.new()
			var _read := slices.load(path + ".import")
			var grid := Vector2(slices.get_value("params", "slices/horizontal"), slices.get_value("params", "slices/vertical"))
			var _same := t.eq("%s has layers of the size surfaces.json gives it" % path.get_file(), sheet / grid, Vector2.ONE * sizes.get(stack, table.size))


# A fixed level is another number of pixels once a stack changes size. 0 is the whole scan, 12 always ends at the last level.
func _check_scan_levels() -> void:
	var read := RegEx.create_from_string("textureLod\\(\\s*world_(?:ah|nr)\\s*,\\s*\\w*(\\((?:[^()]|(?1))*\\))?\\s*,\\s*([\\d.]+)\\s*\\)")
	var levels := 0
	var fixed := []
	for folder: String in ["res://assets/shaders", "res://assets/park"]:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() in ["gdshader", "gdshaderinc"]:
				for found in read.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
					levels += 1
					if found.get_string(2).to_float() > 0.0 and found.get_string(2).to_float() < 12.0:
						fixed.append("%s: %s" % [file, found.get_string()])
	var _found := t.check("shaders that read a scan at a level of their own are found", levels > 0, "%d" % levels)
	var _none := t.eq("none reads a scan at a level that hangs on its size", fixed, [])


# A shader that fails to compile has no uniforms, so one is added to each to ask for.
func _broken_shaders() -> Array:
	var broken := []
	var count := 0
	var folders := ["res://assets/shaders", "res://assets/park", "res://assets/park/camp", "res://src/presentation", "res://src/world"]
	for folder: String in folders:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() != "gdshader":
				continue
			var code := FileAccess.get_file_as_string(folder.path_join(file))
			if not SHARED.any(func(part: String) -> bool: return part in code):
				continue
			count += 1
			var probe := Shader.new()
			probe.code = code + "\nuniform float compiled_probe;\n"
			if not probe.get_shader_uniform_list().any(func(row: Dictionary) -> bool: return row.name == "compiled_probe"):
				broken.append(file)
	t.check("they are found", count > 20, "%d" % count)
	return broken
