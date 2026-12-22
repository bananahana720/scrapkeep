extends SceneTree

# PLANT --plant-level-block -> [tilted beds follow a loose block]

const T := preload("res://tests/support/t.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const ROCK := preload("res://assets/shaders/world_rock.gdshader")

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
	housing.free()
	WorldSurface.reset()
	quit(t.verdict())
