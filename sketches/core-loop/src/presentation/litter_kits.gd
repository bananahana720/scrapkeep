extends RefCounted

const WorldSurface := preload("res://src/presentation/world_surface.gd")
const FLORA_BARK := preload("res://assets/shaders/flora_bark.gdshader")
const FLORA_LEAF := preload("res://assets/shaders/flora_leaf.gdshader")

const RUBBLE_DIR := "res://assets/models/rubble/"
const LITTER_DIR := "res://assets/models/litter/"
const PLANT_DIR := "res://assets/plants/"

const CELL_M := 100.0
const LOD1_M := 40.0
const LOD2_M := 90.0
const SMALL_FAR_M := 180.0
const BLOCK_FAR_M := 350.0
const LOD_MARGIN_1 := 6.0
const LOD_MARGIN_2 := 8.0
const FAR_MARGIN := 16.0

# World-specific stone, scrap, and grass kits. Nothing is ever scaled outside 0.7..1.3.
const WORLDS := {
	1: {
		"anchors": ["w1_block_a", "w1_block_b", "w1_block_c", "w1_block_d"],
		"mid": ["w1_stone_a", "w1_stone_b"],
		"small": ["w1_stone_c", "w1_stone_d", "w1_scree_a", "w1_scree_b", "w1_scree_c"],
		"scrap": ["w1_scrap_plate", "w1_scrap_pipe", "w1_scrap_angle", "w1_scrap_rebar_slab"],
		"big_scrap": ["w1_scrap_rebar_slab", "w1_scrap_plate"],
		"tufts": ["w1_bunchgrass_a", "w1_sagebrush_a"],
	},
	2: {
		"anchors": ["w2_block_a", "w2_block_b", "w2_block_c"],
		"mid": ["w2_stone_a", "w2_scree_a"],
		"small": ["w2_stone_b", "w2_scree_b", "w2_scree_c"],
		"scrap": ["w2_scrap_timber", "w2_scrap_wedge", "w2_scrap_chain", "w2_scrap_lamp"],
		"big_scrap": ["w2_scrap_timber"],
		"tufts": [],
	},
	3: {
		"anchors": ["w3_slab_b", "w3_slab_c", "w3_slab_d"],
		"mid": ["w3_slab_a", "w3_stone_a"],
		"small": ["w3_stone_a", "w3_stone_b"],
		"scrap": ["w3_scrap_rope", "w3_scrap_block", "w3_scrap_canvas", "w3_scrap_spar"],
		"big_scrap": ["w3_scrap_spar", "w3_scrap_canvas"],
		"tufts": ["w1_bunchgrass_a"],
	},
}

# Real-size physical bounds: [dir, radius_m, height_m, sink_frac, far_m, kind].
# Stones < 0.6 m and scrap cut off at 180 m; blocks/slabs >= 0.6 m cut off at 350 m.
const SPECS := {
	"w1_block_a": [RUBBLE_DIR, 2.5, 1.46, 0.24, BLOCK_FAR_M, "rock"],
	"w1_block_b": [RUBBLE_DIR, 2.2, 1.94, 0.25, BLOCK_FAR_M, "rock"],
	"w1_block_c": [RUBBLE_DIR, 1.8, 1.57, 0.24, BLOCK_FAR_M, "rock"],
	"w1_block_d": [RUBBLE_DIR, 2.6, 1.76, 0.24, BLOCK_FAR_M, "rock"],
	"w1_stone_a": [RUBBLE_DIR, 0.80, 0.52, 0.22, SMALL_FAR_M, "rock"],
	"w1_stone_b": [RUBBLE_DIR, 0.94, 0.64, 0.22, BLOCK_FAR_M, "rock"],
	"w1_stone_c": [RUBBLE_DIR, 0.58, 0.38, 0.20, SMALL_FAR_M, "rock"],
	"w1_stone_d": [RUBBLE_DIR, 0.46, 0.32, 0.20, SMALL_FAR_M, "rock"],
	"w1_scree_a": [RUBBLE_DIR, 2.75, 0.41, 0.18, SMALL_FAR_M, "rock"],
	"w1_scree_b": [RUBBLE_DIR, 3.60, 0.52, 0.18, SMALL_FAR_M, "rock"],
	"w1_scree_c": [RUBBLE_DIR, 4.55, 0.45, 0.18, SMALL_FAR_M, "rock"],
	"w2_block_a": [RUBBLE_DIR, 2.15, 2.07, 0.26, BLOCK_FAR_M, "rock"],
	"w2_block_b": [RUBBLE_DIR, 2.25, 2.11, 0.26, BLOCK_FAR_M, "rock"],
	"w2_block_c": [RUBBLE_DIR, 1.55, 1.69, 0.24, BLOCK_FAR_M, "rock"],
	"w2_stone_a": [RUBBLE_DIR, 0.68, 0.44, 0.22, SMALL_FAR_M, "rock"],
	"w2_stone_b": [RUBBLE_DIR, 0.44, 0.33, 0.20, SMALL_FAR_M, "rock"],
	"w2_scree_a": [RUBBLE_DIR, 2.65, 0.75, 0.20, BLOCK_FAR_M, "rock"],
	"w2_scree_b": [RUBBLE_DIR, 3.55, 1.04, 0.20, BLOCK_FAR_M, "rock"],
	"w2_scree_c": [RUBBLE_DIR, 4.40, 1.17, 0.20, BLOCK_FAR_M, "rock"],
	"w3_slab_a": [RUBBLE_DIR, 1.40, 0.71, 0.22, BLOCK_FAR_M, "rock"],
	"w3_slab_b": [RUBBLE_DIR, 2.10, 1.05, 0.24, BLOCK_FAR_M, "rock"],
	"w3_slab_c": [RUBBLE_DIR, 2.40, 0.78, 0.24, BLOCK_FAR_M, "rock"],
	"w3_slab_d": [RUBBLE_DIR, 1.70, 0.67, 0.22, BLOCK_FAR_M, "rock"],
	"w3_stone_a": [RUBBLE_DIR, 0.54, 0.20, 0.20, SMALL_FAR_M, "rock"],
	"w3_stone_b": [RUBBLE_DIR, 0.35, 0.16, 0.20, SMALL_FAR_M, "rock"],
	"w1_scrap_plate": [LITTER_DIR, 0.85, 0.22, 0.08, SMALL_FAR_M, "scrap"],
	"w1_scrap_pipe": [LITTER_DIR, 0.52, 0.38, 0.12, SMALL_FAR_M, "scrap"],
	"w1_scrap_angle": [LITTER_DIR, 0.90, 0.18, 0.08, SMALL_FAR_M, "scrap"],
	"w1_scrap_rebar_slab": [LITTER_DIR, 0.95, 0.42, 0.16, SMALL_FAR_M, "scrap"],
	"w2_scrap_timber": [LITTER_DIR, 0.98, 0.26, 0.10, SMALL_FAR_M, "scrap"],
	"w2_scrap_wedge": [LITTER_DIR, 0.42, 0.16, 0.10, SMALL_FAR_M, "scrap"],
	"w2_scrap_chain": [LITTER_DIR, 0.58, 0.16, 0.08, SMALL_FAR_M, "scrap"],
	"w2_scrap_lamp": [LITTER_DIR, 0.28, 0.26, 0.10, SMALL_FAR_M, "scrap"],
	"w3_scrap_rope": [LITTER_DIR, 0.62, 0.14, 0.06, SMALL_FAR_M, "scrap"],
	"w3_scrap_block": [LITTER_DIR, 0.38, 0.18, 0.08, SMALL_FAR_M, "scrap"],
	"w3_scrap_canvas": [LITTER_DIR, 0.78, 0.16, 0.05, SMALL_FAR_M, "scrap"],
	"w3_scrap_spar": [LITTER_DIR, 1.08, 0.22, 0.10, SMALL_FAR_M, "scrap"],
	"w1_bunchgrass_a": [PLANT_DIR, 0.55, 0.88, 0.05, 95.0, "plant"],
	"w1_sagebrush_a": [PLANT_DIR, 0.46, 0.53, 0.08, 90.0, "plant"],
}

# Metres each step of detail of a tuft reaches, as where the same plant grows (flora_rows.gd).
const TUFT_REACH := {"w1_bunchgrass_a": [16.0, 45.0, 96.0], "w1_sagebrush_a": [30.0, 96.0]}
const TUFT_FADE_M := 4.0
const TUFT_CELL_M := 20.0
const TUFT_PAD_M := 8.0
const TUFT_LAST_FADE_M := 18.0

const PBR_SLOTS := {
	"litter_steel": ["nb3_w1_sluice_iron", 0.72, 0.78],
	"litter_concrete": ["w1_concrete", 0.92, 0.0],
	"litter_timber": ["w2_timber_beam", 0.90, 0.0],
	"litter_iron": ["nb3_w2_quarry_iron", 0.64, 0.82],
	"litter_brass": ["w3_cast_bronze", 0.50, 0.86],
	"litter_rope": ["w3_tarred_rope", 0.94, 0.0],
	"litter_spar": ["w3_ash_spar", 0.88, 0.0],
	"litter_canvas": ["nb3_w3_sailcloth_canopy", 0.94, 0.0],
}

static var _mat_cache := {}
static var _mesh_cache := {}


static func kit_for(world_id: int) -> Dictionary:
	return WORLDS.get(clampi(world_id, 1, 3), WORLDS[1])


static func all_ids(world_id: int) -> Array[String]:
	var kit := kit_for(world_id)
	var out: Array[String] = []
	for key in ["anchors", "mid", "small", "scrap", "tufts"]:
		for id in kit[key]:
			if id not in out:
				out.append(String(id))
	return out


static func steps_of(id: String) -> int:
	var reach: Array = TUFT_REACH.get(id, [])
	return reach.size() if not reach.is_empty() else 3 if SPECS.has(id) else 1


static func cell_m(id: String) -> float:
	return TUFT_CELL_M if TUFT_REACH.has(id) else CELL_M


static func lod_suffix(lod: int) -> String:
	return "_lod1" if lod == 1 else ("_lod2" if lod == 2 else "")


static func warm_paths(world_id: int) -> Array[String]:
	var out: Array[String] = []
	for id in all_ids(world_id):
		if not SPECS.has(id):
			continue
		var dir := String(SPECS[id][0])
		out.append(dir + id + ".glb")
		if not TUFT_REACH.has(id):
			out.append(dir + id + "_lod1.glb")
			out.append(dir + id + "_lod2.glb")
	return out


static func load_mesh(id: String, lod := 0) -> Mesh:
	var tuft := TUFT_REACH.has(id)
	var key := id + lod_suffix(lod)
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	if not SPECS.has(id):
		return null
	var spec: Array = SPECS[id]
	var path := String(spec[0]) + (id if tuft else key) + ".glb"
	if not ResourceLoader.exists(path):
		if lod > 0:
			return load_mesh(id, 0)
		_mesh_cache[key] = null
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		_mesh_cache[key] = null
		return null
	var scene := packed.instantiate()
	var view := scene.find_child("lod%d" % lod if tuft else "*", true, false) as MeshInstance3D
	var mesh: Mesh = view.mesh.duplicate() if view != null and view.mesh != null else null
	scene.free()
	if mesh == null:
		_mesh_cache[key] = null
		return null
	var kind := String(spec[5])
	if kind == "scrap":
		for si in mesh.get_surface_count():
			var orig := mesh.surface_get_material(si)
			var sname := String(orig.resource_name) if orig != null else ""
			var pbr := _pbr_material(sname)
			if pbr != null:
				mesh.surface_set_material(si, pbr)
	elif kind == "plant":
		for si in mesh.get_surface_count():
			var orig := mesh.surface_get_material(si)
			var sname := String(orig.resource_name) if orig != null else ""
			mesh.surface_set_material(si, _flora_material(sname, id, lod))
	_mesh_cache[key] = mesh
	return mesh


static func dress_batch(id: String, batch: MultiMeshInstance3D, lod := 0) -> void:
	if not SPECS.has(id):
		return
	var spec: Array = SPECS[id]
	var kind := String(spec[5])
	if TUFT_REACH.has(id):
		# The shader hands each tuft from step to step; this only drops the draws of a cell none of them can show in.
		var reach: Array = TUFT_REACH[id]
		var wide := _spread(batch.get_meta("instance_buffer"))
		batch.visibility_range_end = float(reach[lod]) + wide
		batch.visibility_range_begin = maxf(0.0, float(reach[lod - 1]) - TUFT_FADE_M - wide) if lod > 0 else 0.0
		return
	var far_m := float(spec[4])
	batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if lod == 0:
		batch.visibility_range_begin = 0.0
		batch.visibility_range_begin_margin = 0.0
		batch.visibility_range_end = LOD1_M
		batch.visibility_range_end_margin = LOD_MARGIN_1
	elif lod == 1:
		batch.visibility_range_begin = LOD1_M
		batch.visibility_range_begin_margin = LOD_MARGIN_1
		batch.visibility_range_end = LOD2_M
		batch.visibility_range_end_margin = LOD_MARGIN_2
	else:
		batch.visibility_range_begin = LOD2_M
		batch.visibility_range_begin_margin = LOD_MARGIN_2
		batch.visibility_range_end = far_m
		batch.visibility_range_end_margin = FAR_MARGIN
	if kind == "rock":
		WorldSurface.dress(batch)


# How far a cell's tufts stand from its middle, and the camera above them.
static func _spread(buffer: PackedFloat32Array) -> float:
	var box := AABB(Vector3(buffer[3], buffer[7], buffer[11]), Vector3.ZERO)
	for o in range(0, buffer.size(), 12):
		box = box.expand(Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11]))
	return box.size.length() * 0.5 + TUFT_PAD_M


static func _pbr_material(slot: String) -> StandardMaterial3D:
	if _mat_cache.has(slot):
		return _mat_cache[slot]
	if not PBR_SLOTS.has(slot):
		return null
	var row: Array = PBR_SLOTS[slot]
	var stem := String(row[0])
	var mat := StandardMaterial3D.new()
	mat.resource_name = slot
	mat.roughness = float(row[1])
	mat.metallic = float(row[2])
	var alb := "res://assets/textures/pbr/%s_albedo.png" % stem
	var nrm := "res://assets/textures/pbr/%s_normal.png" % stem
	var rgh := "res://assets/textures/pbr/%s_roughness.png" % stem
	if ResourceLoader.exists(alb):
		mat.albedo_texture = load(alb)
	if ResourceLoader.exists(nrm):
		mat.normal_enabled = true
		mat.normal_texture = load(nrm)
	if ResourceLoader.exists(rgh):
		mat.roughness_texture = load(rgh)
	_mat_cache[slot] = mat
	return mat


static func _flora_material(slot: String, id: String, step: int) -> ShaderMaterial:
	var key := "flora_%s_%s_%d" % [slot, id, step]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := ShaderMaterial.new()
	if slot == "leaf":
		mat.shader = FLORA_LEAF
		if ResourceLoader.exists(PLANT_DIR + "w1_leaf.png"):
			mat.set_shader_parameter("albedo_tex", load(PLANT_DIR + "w1_leaf.png"))
		if ResourceLoader.exists(PLANT_DIR + "w1_leaf_n.png"):
			mat.set_shader_parameter("normal_tex", load(PLANT_DIR + "w1_leaf_n.png"))
	else:
		mat.shader = FLORA_BARK
		if ResourceLoader.exists(PLANT_DIR + "w1_bark.png"):
			mat.set_shader_parameter("albedo_tex", load(PLANT_DIR + "w1_bark.png"))
		if ResourceLoader.exists(PLANT_DIR + "w1_bark_n.png"):
			mat.set_shader_parameter("normal_tex", load(PLANT_DIR + "w1_bark_n.png"))
	var reach: Array = TUFT_REACH[id]
	var end: float = reach[step]
	if step > 0:
		mat.set_shader_parameter("near_fade", Vector2(reach[step - 1] - TUFT_FADE_M, reach[step - 1]))
	mat.set_shader_parameter("far_fade", Vector2(end - (TUFT_LAST_FADE_M if step == reach.size() - 1 else TUFT_FADE_M), end))
	_mat_cache[key] = mat
	return mat


static func reset_cache() -> void:
	_mat_cache.clear()
	_mesh_cache.clear()
