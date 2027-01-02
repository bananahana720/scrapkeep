extends RefCounted

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Spillway := preload("res://src/world/map_spillway.gd")
const StageMap := preload("res://src/world/stage_map.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const TreeRoom := preload("res://src/presentation/tree_room.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Flora := preload("res://src/world/flora.gd")
const PbrPomLibrary := preload("res://src/presentation/pbr_pom_library.gd")

const PROP_SHADER_PATH := "res://assets/materials/wog_signal.gdshader"
const W1_POM_SLOTS: Dictionary = {
	"brick_infill": {
		"archetype": "kiln_industrial_brick",
		"tile_metres": 2.6,
		"metallic_scale": 0.0,
		"ao_strength": 0.80,
		"roughness_scale": 1.0,
		"specular_strength": 0.32,
		"pom_self_shadow": 0.72,
	},
	"sluice_iron": {
		"archetype": "salvage_riveted_plate",
		"tile_metres": 2.8,
		"metallic_scale": 0.38,
		"ao_strength": 0.55,
		"roughness_scale": 0.88,
		"specular_strength": 0.62,
		"pom_self_shadow": 0.58,
	},
	"penstock_iron": {
		"archetype": "salvage_riveted_plate",
		"tile_metres": 4.2,
		"metallic_scale": 0.42,
		"ao_strength": 0.60,
		"roughness_scale": 0.90,
		"specular_strength": 0.60,
		"pom_self_shadow": 0.62,
	},
}
const W1_PBR_DIR := "res://assets/textures/pbr/nb3_w1_"
const W1_PBR_SETS := {
	"dam_concrete": {"tex": "dam_concrete", "kind_id": 0, "scale": 7.5, "normal_scale": 0.86, "roughness": 0.92, "metallic": 0.0, "tint": Color(1.16, 1.13, 1.09)},
	"dam_landmark": {"tex": "dam_concrete", "kind_id": 1, "scale": 15.0, "normal_scale": 0.95, "roughness": 0.90, "metallic": 0.0, "tint": Color(1.18, 1.14, 1.08)},
	"sluice_iron": {"tex": "sluice_iron", "kind_id": 2, "scale": 4.6, "normal_scale": 0.90, "roughness": 0.82, "metallic": 0.36, "tint": Color(1.18, 1.14, 1.10)},
	"penstock_iron": {"tex": "sluice_iron", "kind_id": 3, "scale": 8.5, "normal_scale": 0.94, "roughness": 0.78, "metallic": 0.42, "tint": Color(1.16, 1.12, 1.06)},
	"canyon_curb": {"tex": "canyon_curb", "kind_id": 4, "scale": 8.5, "normal_scale": 0.84, "roughness": 0.94, "metallic": 0.0, "tint": Color(1.14, 1.12, 1.08)},
	"spillway_water": {"tex": "spillway_water", "kind_id": 5, "scale": 6.5, "normal_scale": 0.72, "roughness": 0.28, "metallic": 0.14, "tint": Color(1.06, 1.14, 1.12)},
	# Powerhouse building sets (Blender procedural bake, seamless 1024).
	"brick_infill": {"tex": "brick", "dir": "res://assets/textures/pbr/w1_", "kind_id": 6, "scale": 6.38, "normal_scale": 0.95, "roughness": 0.90, "metallic": 0.0, "tint": Color(1.12, 1.08, 1.04)},
	"window_glass": {"tex": "window_glass", "dir": "res://assets/textures/pbr/w1_", "kind_id": 7, "scale": 3.0, "normal_scale": 0.65, "roughness": 0.18, "metallic": 0.16, "tint": Color(1.04, 1.08, 1.10)},
	"teal_paint": {"tex": "teal_paint", "dir": "res://assets/textures/pbr/w1_", "kind_id": 8, "scale": 4.2, "normal_scale": 0.88, "roughness": 0.60, "metallic": 0.28, "tint": Color(1.10, 1.12, 1.10)},
	# Powerhouse machine sets (tools/blender/world_one/ph_textures.py).
	"hot_steel": {"tex": "hot_steel", "kind_id": 9, "scale": 4.2, "normal_scale": 0.82, "roughness": 0.72, "metallic": 0.22, "tint": Color(1.38, 1.35, 1.33)},
	"soot": {"tex": "soot", "kind_id": 10, "scale": 5.0, "normal_scale": 0.60, "roughness": 0.98, "metallic": 0.0, "tint": Color(1.10, 1.08, 1.07)},
	# Flat vertex colour with no maps, for what has no material of its own: enamel, brass, wood trim, weed.
	"flat_paint": {"tex": "", "kind_id": 11, "scale": 1.0, "normal_scale": 0.0, "roughness": 0.8, "metallic": 0.0, "tint": Color(1, 1, 1)},
	"timber": {"tex": "timber", "dir": "res://assets/textures/pbr/w1_", "kind_id": 14, "scale": 4.8, "normal_scale": 1.05, "roughness": 0.86, "metallic": 0.0, "tint": Color(0.96, 0.94, 0.92), "grain": "vertical"},
	"timber_beam": {"tex": "timber_beam", "dir": "res://assets/textures/pbr/w1_", "kind_id": 14, "scale": 4.8, "normal_scale": 1.05, "roughness": 0.86, "metallic": 0.0, "tint": Color(0.96, 0.94, 0.92), "grain": "horizontal"},
	"trough_staves": {"tex": "trough_staves", "dir": "res://assets/textures/pbr/w1_", "kind_id": 14, "scale": 3.5, "normal_scale": 1.12, "roughness": 0.84, "metallic": 0.0, "tint": Color(1.02, 1.00, 0.98), "grain": "vertical"},
	"concrete": {"tex": "concrete", "dir": "res://assets/textures/pbr/w1_", "kind_id": 0, "scale": 10.0, "normal_scale": 0.90, "roughness": 0.90, "metallic": 0.0, "tint": Color(1.06, 1.04, 1.00)},
	"signal_orange": {"tex": "signal_orange", "dir": "res://assets/textures/pbr/w1_", "kind_id": 8, "scale": 4.2, "normal_scale": 0.65, "roughness": 0.54, "metallic": 0.08, "tint": Color(1.12, 1.04, 0.98)},
	"mooring_rope": {"tex": "mooring_rope", "dir": "res://assets/textures/pbr/w1_", "kind_id": 15, "scale": 1.2, "normal_scale": 0.92, "roughness": 0.88, "metallic": 0.0, "tint": Color(1.04, 1.02, 0.98)},
	# The canal kit's hewn timber: the timber maps lifted to dry weathered wood. Vertex colour is a shade
	# multiplier (dry, wet, fresh split), so each piece paints its own water line.
	"canal_timber": {"tex": "timber", "dir": "res://assets/textures/pbr/w1_", "kind_id": 16, "scale": 4.8, "normal_scale": 1.05, "roughness": 0.86, "metallic": 0.0, "tint": Color(2.06, 2.02, 1.86)},
	# The same planks for timbers that lie, the grain along them.
	"canal_beam": {"tex": "timber_beam", "dir": "res://assets/textures/pbr/w1_", "kind_id": 16, "scale": 4.8, "normal_scale": 1.05, "roughness": 0.86, "metallic": 0.0, "tint": Color(2.06, 2.02, 1.86), "grain": "horizontal"},
	# Painted boards. The wood itself is dark brown and would turn any paint brown, so the tint lifts its average to a warm white.
	"whitewash": {"tex": "timber", "dir": "res://assets/textures/pbr/w1_", "kind_id": 16, "scale": 4.8, "normal_scale": 1.05, "roughness": 0.92, "metallic": 0.0, "tint": Color(2.33, 2.80, 3.12)},
	"whitewash_beam": {"tex": "timber_beam", "dir": "res://assets/textures/pbr/w1_", "kind_id": 16, "scale": 4.8, "normal_scale": 1.05, "roughness": 0.92, "metallic": 0.0, "tint": Color(2.33, 2.80, 3.12), "grain": "horizontal"},
}
# The sets whose pieces are masonry or curb: they take the poured concrete, whose vertex colour keeps their paint.
const W1_POURED_KINDS := ["dam_concrete", "dam_landmark", "concrete", "canyon_curb"]
const W1_CONCRETE_ROWS := ["headrace", "intake_deck", "intake_chute", "gatehouse", "annex", "powerhouse", "west_wash", "half_pipe_concrete", "wasteway_chute", "weir_chute", "weir_apron", "main_canal", "lateral_canal", "butte_gap", "plunge_pool", "training_wall", "abutment", "service_ledge", "lobber_ledge", "dam_spillway_tunnel", "spillway_tunnel", "anchor_block"]
const W1_IRON_ROWS := ["kicker", "mast", "pylon", "crane", "bridge", "rail", "truss", "intake", "spout", "reach", "siphon_span", "crib", "valve", "survey", "flume_ride_pier", "bend_zip_pier", "bluff_ride_pier", "siphon_ride_pier", "gap_work_deck", "crew_ledges"]
const W1_CURB_ROWS := ["slot_canyon", "upper_slot", "corkscrew_slot", "fin", "spire", "pool_rock", "cliff_rooms", "viga", "trestle_hollow", "bench_run_wash", "gap_wash", "mesa_spill", "bend_return_wash", "tailwater", "eye_mouth", "the_eye", "toe_vent"]
const W1_WATER_ROWS := ["water", "spill_sheet", "tailrace", "weir_pond"]
const SANDSTONE := preload("res://assets/park/spillway_wall.tres")
const CHANNEL := preload("res://assets/park/spillway_channel.tres")
const LINER := preload("res://assets/park/spillway_chute_liner.tres")
const CONDUIT := preload("res://assets/park/spillway_conduit.tres")
const CRIB := preload("res://assets/park/crib_timber.tres")
const GALLERY := preload("res://assets/park/spillway_gallery.tres")
const FOUNDRY := preload("res://assets/park/spillway_foundry.tres")
const PAINTED_DECK := preload("res://assets/park/spillway_painted_deck.tres")
const DECK := preload("res://assets/park/spillway_deck.tres")
# Deck ramps whose take-off the paint marks (spillway_deck.gdshader lip_m).
const MARKED_LIP := ["dam_apron_kicker"]
const CANAL := preload("res://assets/park/canal_lining.tres")
const POURED := preload("res://assets/park/poured_concrete.tres")
# Recipes whose origin is the level ground they stand on, so their concrete gets a dirty, sanded foot.
const FOOTED := ["flume_bent_50", "flume_bent_32", "weir_gatehouse", "annex_hall", "anchor_block_16x28x8", "surge_pylon_28", "surge_pylon_48"]
const FIELD_MATERIALS := {
	"anchor_saguaro": preload("res://assets/park/spillway_saguaro.tres"),
	"anchor_timber": preload("res://assets/park/spillway_timber.tres"),
}
const WATER_SURFACES := {
	"dam_tailwater_bar": preload("res://assets/park/spillway_tailwater.tres"),
	"liner_weir_pond": preload("res://assets/park/spillway_weir.tres"),
}
# Floor-only drape meshes hidden while keeping their arch and collider intact.
const HIDDEN_DRAPE_MESHES := {
	"dam_the_eye": ["dam_the_eye", "dam_the_eye_detail1", "dam_the_eye_detail2"],
}
# Draped concrete decks lifted slightly (<= 0.3 m) to clear Terrain3D's finer grid, with ragged sand over edges.
const SANDED_DRAPE_LIFT_M := 0.16
const SANDED_DRAPE_RECIPES := ["dam_spillway_tunnel"]
# Poured slabs whose flush front edge meets flat sand: Vector4(local_z_edge, inward_sign, reach_m, 1.0).
const FRONT_SAND_EDGES := {
	"dam_east_abutment": Vector4(30.0, -1.0, 2.0, 1.0),
}
# Detail shells that keep their authored vertex colours (e.g. timber ties and concrete rail bed on a sandstone ridge).
const KEEP_DETAIL_PAINT := ["dam_incline_spine_detail1"]
# The general enamel slot covers everything from canyon fins to ceramic flumes.
const EXPOSED_FACES := {
	"dam_domes_fin_east": SANDSTONE,
	"dam_domes_fin_mid": SANDSTONE,
	"dam_domes_fin_west": SANDSTONE,
	"dam_wash_fin_west": SANDSTONE,
	"dam_slot_fin_west": SANDSTONE,
	"dam_slot_fin_east": SANDSTONE,
	"dam_slot_fin_far": SANDSTONE,
	"dam_eye_fin_east": SANDSTONE,
	"dam_eye_fin_far": SANDSTONE,
	"dam_eye_fin_west": SANDSTONE,
	"dam_eye_mouth": SANDSTONE,
	"dam_incline_spine": SANDSTONE,
	"dam_eye_fall_spire_east": SANDSTONE,
	"dam_eye_fall_spire_west": SANDSTONE,
	"dam_the_eye": SANDSTONE,
	"dam_west_lane_fin": SANDSTONE,
	"dam_east_lane_fin": SANDSTONE,
	"dam_training_wall_west": SANDSTONE,
	"dam_training_wall_east": SANDSTONE,
	"dam_plunge_pool": SANDSTONE,
	"dam_pool_rock": SANDSTONE,
	"dam_pool_pillar": SANDSTONE,
	"liner_main_canal": CHANNEL,
	"liner_lateral_canal": CHANNEL,
	"liner_bend_return_wash": CHANNEL,
	"liner_gap_wash": CHANNEL,
	"liner_trestle_hollow": CHANNEL,
	"liner_mesa_spill": CHANNEL,
	"liner_butte_gap": CHANNEL,
	"liner_bench_run_wash": CHANNEL,
	"slot_canyon_flow": CHANNEL,
	"liner_weir_chute": LINER,
	"liner_wasteway_chute": LINER,
	"half_pipe_concrete": LINER,
	"weir_apron": preload("res://assets/park/weir_apron.tres"),
	"dam_spillway_tunnel": preload("res://assets/park/weir_apron.tres"),
	"dam_east_abutment": preload("res://assets/park/weir_apron.tres"),
	"dam_cliff_rooms_west": SANDSTONE,
	"flume_intake_16": CONDUIT,
	"flume_reach_120": CONDUIT,
	"flume_siphon_span": CONDUIT,
	"flume_pour_spout": CONDUIT,
	"flume_bent_50": POURED,
	"flume_bent_32": POURED,
	"weir_gatehouse": POURED,
	"annex_hall": POURED,
	"dam_eye_chute_east": SANDSTONE,
	"dam_eye_chute_west": SANDSTONE,
	"dam_domes_kicker": DECK,
	"dam_wash_kicker": DECK,
	"dam_shelf_lip": DECK,
	"dam_upper_slot_step": DECK,
	"dam_corkscrew_step": DECK,
	"plate_kicker_10x3x8": DECK,
	"plate_kicker_30x8x18": DECK,
	"plate_kicker_28x14x34": DECK,
	"plate_kicker_24x3x20": DECK,
	"plate_kicker_24x4x18": DECK,
	"plate_kicker_18x4x10": DECK,
	"plate_kicker_16x6x24": DECK,
	"plate_kicker_8x3x20": DECK,
	"dam_survey_gate_red": PAINTED_DECK,
	"dam_survey_gate_blue": PAINTED_DECK,
	"dam_pipeline_bridge": PAINTED_DECK,
	"dam_pipeline_bridge_north_lip": PAINTED_DECK,
	"dam_pipeline_bridge_south_lip": PAINTED_DECK,
	"dam_pipeline_bridge_south_end": PAINTED_DECK,
	"dam_crest_rail": PAINTED_DECK,
	"gap_work_deck": CONDUIT,
	"surge_pylon_28": POURED,
	"surge_pylon_48": POURED,
	"crib_pier_28x28x6": CRIB,
	"crib_pier_24x18x6": CRIB,
	"crib_pier_20x28x6": CRIB,
	"crib_pier_12x28x6": CONDUIT,
	"crib_pier_24x28x20": CONDUIT,
	"crib_wall_60x24x6": CONDUIT,
	"anchor_block_16x28x8": POURED,
	"dam_apron_kicker": DECK,
	"landmark_dam": preload("res://assets/park/dam_concrete.tres"),
	"dam_intake_deck": CANAL,
	"dam_intake_chute": CANAL,
	"dam_headrace": CANAL,
	"dam_headrace_step_1": CANAL,
	"dam_headrace_step_2": CANAL,
	"dam_headrace_drop_1": CANAL,
	"dam_headrace_drop_2": CANAL,
}
const SKY_LIGHT := preload("res://assets/park/spillway_skylight.tres")
# Each cell holds the actual silhouette and height of the rock or steel overhead.
# Outlines enclose the penumbra in metres on the projection plane.
const CROSSINGS := {
	"landmark_dam": [
		{"site": "Window", "at": Vector3(-4, 0, 459), "size": Vector3(106, 24, 94), "projection": Vector4(0.42, -1, 0, 0), "strength": 0.64,
			"outline": [Vector2(-23, -24), Vector2(23, -36), Vector2(40, -26), Vector2(40, -3), Vector2(15, 23), Vector2(-39, 53), Vector2(-39, 3)]},
		{"site": "Eye", "at": Vector3(9, 100, 139), "size": Vector3(154, 42, 101), "projection": Vector4(0.42, -1, 1, 0), "strength": 0.53,
			"outline": [Vector2(-71, -8), Vector2(-57, -33), Vector2(1, -49), Vector2(63, -32), Vector2(63, 9), Vector2(50, 32), Vector2(-71, 32)]},
	],
	"landmark_penstock_tower": [
		{"site": "Siphon", "at": Vector3(80, 1, 269), "size": Vector3(214, 62, 256), "projection": Vector4(0.76, -0.54, 0, 1), "strength": 0.46,
			"outline": [Vector2(-91, -39), Vector2(-91, -129), Vector2(-51, -129), Vector2(-13, -91), Vector2(79, 70), Vector2(51, 86), Vector2(11, 63)]},
		{"site": "Penstock", "at": Vector3(270, 0, 462), "size": Vector3(254, 76, 243), "projection": Vector4(0.76, -0.54, 1, 1), "strength": 0.50,
			"outline": [Vector2(-128, -68), Vector2(-128, -127), Vector2(-71, -112), Vector2(142, 12), Vector2(102, 81), Vector2(36, 119), Vector2(-86, 87)]},
	],
}
const RELIEF := {
	"landmark_dam": [
		{"path": "res://assets/models/park/spillway_eye_shelves.glb", "feet": [Vector3(-29, 121, 148), Vector3(19, 121, 148)], "range_m": 310.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_cableway.glb", "feet": [Vector3(60, 18, 530)], "range_m": 237.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_apron_banks.glb", "range_m": 225.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_slot_banks.glb", "range_m": 263.0, "shadow": false, "bank": true},
		{"path": "res://assets/models/park/spillway_outfall.glb", "range_m": 450.0, "shadow": true, "bank_surface": "Cutbank"},
		{"path": "res://assets/models/park/spillway_sluice_mouth.glb", "range_m": 450.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_shingle.glb", "range_m": 242.0, "shadow": true, "bank": true},
		{"path": "res://assets/models/park/spillway_hanging_gardens.glb", "range_m": 187.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_seep.glb", "range_m": 222.0, "shadow": false},
	],
	"landmark_penstock_tower": [
		{"path": "res://assets/models/park/spillway_penstock.glb", "range_m": 568.0, "shadow": true},
		{"path": "res://assets/models/park/spillway_weir_reach.glb", "range_m": 370.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_penstock_banks.glb", "range_m": 295.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_canal_banks.glb", "range_m": 315.0, "shadow": false},
		{"path": "res://assets/models/park/spillway_weir_cascade.glb", "range_m": 413.0, "shadow": true},
		{"path": "res://assets/models/park/spillway_weir_cliff.glb", "range_m": 320.0, "shadow": true, "bank_surface": "Spring"},
		{"path": "res://assets/models/park/spillway_weir_marsh.glb", "range_m": 294.0, "shadow": false, "planted": "SeepGarden"},
		{"path": "res://assets/models/park/spillway_weir_bank.glb", "range_m": 255.0, "shadow": false, "planted": "SeepGarden"},
	],
}
const RELIEF_SURFACES := {
	"Spring": preload("res://assets/park/spillway_spring.tres"),
	"PondBank": preload("res://assets/park/spillway_pond_bank.tres"),
	"Cutbank": SANDSTONE,
	"Foundry": FOUNDRY,
	"SluiceMouth": preload("res://assets/park/spillway_sluice_mouth.tres"),
	"Spindrift": preload("res://assets/park/spillway_chute.tres"),
	"SeepGarden": preload("res://assets/park/spillway_rosette.tres"),
	"Drift": preload("res://assets/park/spillway_spray.tres"),
}
const W1_ARCH_SHADER_CODE := """shader_type spatial;
render_mode diffuse_burley;
#include "res://assets/shaders/env_weathering.gdshaderinc"

global uniform float water_flow_scale;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(1.14, 1.12, 1.08, 1.0);
uniform float tile_metres = 7.5;
uniform float normal_strength = 0.85;
uniform float base_roughness = 0.92;
uniform float base_metallic = 0.0;
// 0 dam_concrete, 1 dam_landmark, 2 sluice_iron, 3 penstock_iron, 4 canyon_curb, 5 spillway_water,
// 6 brick_infill, 7 window_glass, 8 teal_paint, 9 hot_steel, 10 soot,
// 11 flat_paint, 14 timber, 15 mooring_rope,
// 16 canal_timber.
uniform int kind_id = 0;

varying vec3 w_pos;
varying vec3 w_nrm;
#ifdef RIDES_PIECE
varying vec3 t_pos;
varying vec3 t_nrm;
varying mat3 t_turn;
#endif

vec3 _sample_tri_rgb(sampler2D tex, vec3 p, vec3 w) {
	vec3 acc = vec3(0.0);
	if (w.x > 0.04) { acc += texture(tex, p.zy).rgb * w.x; }
	if (w.y > 0.04) { acc += texture(tex, p.xz).rgb * w.y; }
	if (w.z > 0.04) { acc += texture(tex, p.xy).rgb * w.z; }
	return acc;
}

float _sample_tri_r(sampler2D tex, vec3 p, vec3 w) {
	float acc = 0.0;
	if (w.x > 0.04) { acc += texture(tex, p.zy).r * w.x; }
	if (w.y > 0.04) { acc += texture(tex, p.xz).r * w.y; }
	if (w.z > 0.04) { acc += texture(tex, p.xy).r * w.z; }
	return acc;
}

vec3 _sample_tri_nrm_delta(sampler2D tex, vec3 p, vec3 w, vec3 sn) {
	vec3 acc = vec3(0.0);
	if (w.x > 0.04) {
		vec3 nx = texture(tex, p.zy).xyz * 2.0 - 1.0;
		acc += vec3(0.0, nx.y, nx.x * sn.x) * w.x;
	}
	if (w.y > 0.04) {
		vec3 ny = texture(tex, p.xz).xyz * 2.0 - 1.0;
		acc += vec3(ny.x, 0.0, ny.y * sn.y) * w.y;
	}
	if (w.z > 0.04) {
		vec3 nz = texture(tex, p.xy).xyz * 2.0 - 1.0;
		acc += vec3(nz.x * sn.z, nz.y, 0.0) * w.z;
	}
	return acc;
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
#ifdef RIDES_PIECE
	t_pos = VERTEX + float(INSTANCE_ID) * vec3(3.7, 0.0, 1.9);
	t_nrm = NORMAL;
	t_turn = MODEL_NORMAL_MATRIX;
#endif
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) { discard; }
	vec3 wp = w_pos;
	vec3 wn = normalize(w_nrm);
#ifdef RIDES_PIECE
	vec3 tp = t_pos;
	vec3 tn = normalize(t_nrm);
#else
	vec3 tp = wp;
	vec3 tn = wn;
#endif
	vec3 an = abs(tn);
	vec3 w = pow(an, vec3(5.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 sn = vec3(tn.x >= 0.0 ? 1.0 : -1.0, tn.y >= 0.0 ? 1.0 : -1.0, tn.z >= 0.0 ? 1.0 : -1.0);
	vec2 plane = w.y > 0.5 ? tp.xz : (w.x > w.z ? tp.zy : tp.xy);
	float upright = clamp(1.0 - abs(wn.y), 0.0, 1.0);
	float inv_tile = 1.0 / max(tile_metres, 0.5);
	vec3 sp = tp * inv_tile;

	if (kind_id == 5) {
		float drift = TIME * max(water_flow_scale, 0.25) * 0.42;
		vec3 sp_a = sp + vec3(0.0, drift * 1.4, -drift);
		vec3 sp_b = sp * 1.65 + vec3(drift * 0.35, drift * 2.1, -drift * 1.35);
		vec3 water_a = _sample_tri_rgb(albedo_tex, sp_a, w);
		vec3 water_b = _sample_tri_rgb(albedo_tex, sp_b, w);
		vec3 col = mix(water_a, water_b, 0.42) * mix(vec3(1.0), COLOR.rgb, 0.35) * tint_color.rgb;
		float foam_ridge = smoothstep(0.58, 0.86, env_luma(water_a) * 0.65 + env_luma(water_b) * 0.55);
		col = mix(vec3(0.06, 0.30, 0.34), col, 0.78);
		col = mix(col, vec3(0.76, 0.90, 0.88), foam_ridge * 0.55);
		vec3 bump = _sample_tri_nrm_delta(normal_tex, sp_a, w, sn) * (normal_strength * 0.42);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + bump), 0.0)).xyz);
		ALBEDO = col;
		ROUGHNESS = clamp(mix(base_roughness, 0.52, foam_ridge), 0.18, 0.65);
		METALLIC = base_metallic;
		AO = 1.0;
	} else {
		vec3 tex_alb = _sample_tri_rgb(albedo_tex, sp, w);
		float tex_r = _sample_tri_r(rough_tex, sp, w);
		// Dust settles where the tile is darker than its surroundings: joints, checks, pits.
		float around = env_luma(textureLod(albedo_tex, plane * inv_tile, 5.0).rgb);
		float low = smoothstep(0.02, 0.35, (around - env_luma(tex_alb)) / max(around, 0.02));
		float bump_fade = env_footprint_fade(wp, inv_tile * 1.2, 0.25, 1.35);
		vec3 wn_lit = wn;
		if (bump_fade > 0.04) {
			vec3 bump = _sample_tri_nrm_delta(normal_tex, sp, w, sn) * (normal_strength * 0.34 * bump_fade);
#ifdef RIDES_PIECE
			bump = t_turn * bump;
#endif
			wn_lit = normalize(wn + bump);
			NORMAL = normalize((VIEW_MATRIX * vec4(wn_lit, 0.0)).xyz);
		}

		vec3 vc = COLOR.rgb;
		if (kind_id == 4) {
			vc = env_compress_midtone(vc, 0.16, 0.42, 0.14);
		}
		vec3 alb = vc * tex_alb * tint_color.rgb;
		float micro = env_micro_grain(tp, 1.6);
		float ao_val = 1.0;

		if (kind_id == 2 || kind_id == 3) {
			alb = env_top_dust(alb, wn.y, 0.55 * low);
		} else if (kind_id == 6) {
			// Powerhouse brick: the baked bond and mortar, times the vertex-colour tide line and batch.
			alb = env_top_dust(alb, wn.y, 0.60 * low);
			ao_val = clamp(0.88 + 0.12 * env_luma(tex_alb), 0.68, 1.0);
		} else if (kind_id == 7) {
			// Wired industrial window glass.
			alb = mix(alb, vec3(0.56, 0.68, 0.72), 0.22);
		} else if (kind_id == 8) {
			alb = env_top_dust(alb, wn.y, 0.50 * low);
			ao_val = clamp(0.90 + 0.10 * env_luma(tex_alb), 0.58, 1.0);
		} else if (kind_id == 9) {
			alb = env_top_dust(alb, wn.y, 0.45 * low);
		} else if (kind_id == 10 || kind_id == 11) {
			// Soot and flat paint: matte, no dust.
		} else if (kind_id == 14 || kind_id == 16) {
			// Timber. Wetness and water lines are painted on the pieces, never read from world height.
			alb = env_top_dust(alb, wn.y, 0.60 * low);
			ao_val = clamp(0.86 + 0.6 * env_luma(tex_alb), 0.70, 1.0);
		} else if (kind_id == 15) {
			// Pale dry 3-strand mooring rope: helical UV-mapped strands.
			alb = COLOR.rgb * texture(albedo_tex, UV).rgb * tint_color.rgb;
			tex_r = texture(rough_tex, UV).r;
			ao_val = clamp(0.82 + 0.18 * env_luma(alb), 0.58, 1.0);
		} else {
			// Concrete (0), landmark (1), canyon curb (4).
			alb = env_top_dust(alb, wn.y, 0.60 * low);
		}
		ALBEDO = alb * (0.96 + micro * 0.05);
		ROUGHNESS = clamp(base_roughness * mix(0.72, 1.12, tex_r), 0.36, 0.98);
		METALLIC = base_metallic;
		AO = ao_val;
		AO_LIGHT_AFFECT = 0.34;
	}
}
"""
const W1_PROP_PBR_SHADER_CODE := """shader_type spatial;
render_mode diffuse_burley;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform vec4 base_color : source_color;
instance uniform vec3 half_extents = vec3(1.0);
// 0 concrete, 1 painted iron beam/barrier, 2 shutter, 3 recess.
uniform int role_kind = 1;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 local_at;
varying vec3 local_nrm;
varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	local_at = VERTEX;
	local_nrm = NORMAL;
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 wp = w_pos;
	vec3 wn = normalize(w_nrm);
	vec3 lw = pow(abs(local_nrm), vec3(5.0));
	lw /= max(lw.x + lw.y + lw.z, 0.0001);
	vec3 an = abs(wn);
	bool dom_y = an.y >= an.x && an.y >= an.z;
	bool dom_x = !dom_y && an.x >= an.z;
	vec2 plane = dom_y ? wp.xz : (dom_x ? wp.zy : wp.xy);
	float inv_tile = role_kind == 0 ? (1.0 / 6.0) : (1.0 / 3.8);
	vec2 uv = plane * inv_tile;

	vec3 tex_alb = texture(albedo_tex, uv).rgb;
	float tex_r = texture(rough_tex, uv).r;
	float bump_fade = env_footprint_fade(wp, 0.35, 0.25, 1.3);
	vec3 wn_lit = wn;
	if (bump_fade > 0.04) {
		vec3 nm = texture(normal_tex, uv).xyz * 2.0 - 1.0;
		vec3 bump;
		if (dom_y) {
			bump = vec3(nm.x, 0.0, nm.y * (wn.y >= 0.0 ? 1.0 : -1.0));
		} else if (dom_x) {
			bump = vec3(0.0, nm.y, nm.x * (wn.x >= 0.0 ? 1.0 : -1.0));
		} else {
			bump = vec3(nm.x * (wn.z >= 0.0 ? 1.0 : -1.0), nm.y, 0.0);
		}
		wn_lit = normalize(wn + bump * (0.34 * bump_fade));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn_lit, 0.0)).xyz);
	}

	// Structural edge frame & bolted corner gusset bands around box edges so barriers read as framed steel beams!
	vec3 edges = max(half_extents - abs(local_at), vec3(0.0));
	float edge_d = dot(lw, vec3(min(edges.y, edges.z), min(edges.x, edges.z), min(edges.x, edges.y)));
	float corner_d = dot(lw, vec3(max(edges.y, edges.z), max(edges.x, edges.z), max(edges.x, edges.y)));
	float flange_w = clamp(min(half_extents.x, min(half_extents.y, half_extents.z)) * 0.26, 0.14, 0.45);
	float flange = 1.0 - smoothstep(flange_w * 0.72, flange_w * 1.08, edge_d);
	float gusset = (1.0 - smoothstep(flange_w * 1.4, flange_w * 1.7, corner_d)) * flange;

	vec3 base = base_color.rgb * COLOR.rgb;
	vec3 col = base * mix(vec3(0.95), tex_alb * 1.24, 0.85);
	vec3 flange_col = mix(col * 0.76, vec3(0.24, 0.22, 0.20), role_kind == 0 ? 0.18 : 0.36);
	col = mix(col, flange_col, flange * 0.78);
	col = mix(col, vec3(0.32, 0.24, 0.18), gusset * 0.42);
	float around = env_luma(textureLod(albedo_tex, uv, 5.0).rgb);
	float low = smoothstep(0.02, 0.35, (around - env_luma(tex_alb)) / max(around, 0.02));
	col = env_top_dust(col, wn.y, 0.55 * low);

	ALBEDO = col;
	ROUGHNESS = clamp((role_kind == 0 ? 0.92 : 0.78) * mix(0.75, 1.12, tex_r), 0.36, 0.98);
	METALLIC = role_kind == 0 ? 0.0 : mix(0.24, 0.44, flange);
	AO = clamp(1.0 - flange * 0.10, 0.52, 1.0);
	AO_LIGHT_AFFECT = 0.34;
}
"""
static var prop_shader_path := PROP_SHADER_PATH
static var _prop_shaders := {}
static var _prop_warnings := {}
static var _prop_materials := {}
static var _w1_pbr_tex := {}
static var _w1_park_mats := {}
static var _w1_arch_shader_cache: Shader = null
static var _w1_riding_shader_cache: Shader = null
static var _w1_prop_pbr_shader_cache: Shader = null


static func reset_for_tests() -> void:
	prop_shader_path = PROP_SHADER_PATH
	_prop_materials.clear()
	_w1_pbr_tex.clear()
	_w1_park_mats.clear()
	_w1_arch_shader_cache = null
	_w1_riding_shader_cache = null
	_w1_prop_pbr_shader_cache = null
	set_water_calm(false)


static func _w1_arch_shader() -> Shader:
	if _w1_arch_shader_cache == null:
		_w1_arch_shader_cache = Shader.new()
		_w1_arch_shader_cache.code = W1_ARCH_SHADER_CODE
	return _w1_arch_shader_cache


# The same finish with its maps fixed to the piece, for what swings, rolls or flies. The other one fixes them to the world.
static func _w1_riding_shader() -> Shader:
	if _w1_riding_shader_cache == null:
		_w1_riding_shader_cache = Shader.new()
		_w1_riding_shader_cache.code = W1_ARCH_SHADER_CODE.replace("shader_type spatial;", "shader_type spatial;\n#define RIDES_PIECE")
	return _w1_riding_shader_cache


# The finish of one named surface on a piece that may move, or null when World 1 has none of that name.
# The poured concrete is fixed to the world, so concrete that moves wears its own maps.
static func w1_riding_material(slot: String) -> Material:
	var kind := "timber" if slot == "paint" else slot
	if slot == "window_glass" or not W1_PBR_SETS.has(kind):
		return w1_piece_material(slot)
	var key := "riding:" + kind
	if not _w1_park_mats.has(key):
		_w1_park_mats[key] = _w1_set_material(kind, _w1_riding_shader())
	return _w1_park_mats[key]


static func _w1_prop_pbr_shader() -> Shader:
	if _w1_prop_pbr_shader_cache == null:
		_w1_prop_pbr_shader_cache = Shader.new()
		_w1_prop_pbr_shader_cache.code = W1_PROP_PBR_SHADER_CODE
	return _w1_prop_pbr_shader_cache


static func w1_pbr_texture(kind: String, channel: String, dir: String = W1_PBR_DIR) -> Texture2D:
	var key := dir + kind + ":" + channel
	if _w1_pbr_tex.has(key):
		return _w1_pbr_tex[key]
	var path := "%s%s_%s.png" % [dir, kind, channel]
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_w1_pbr_tex[key] = tex
	return tex


static func w1_pbr_material(kind: String) -> ShaderMaterial:
	if _w1_park_mats.has(kind):
		return _w1_park_mats[kind]
	if kind in W1_POURED_KINDS:
		_w1_park_mats[kind] = POURED
		return POURED
	if W1_POM_SLOTS.has(kind):
		var pom_mat: ShaderMaterial = _w1_pom_material(kind)
		if pom_mat != null:
			_w1_park_mats[kind] = pom_mat
			return pom_mat
	_w1_park_mats[kind] = _w1_set_material(kind, _w1_arch_shader())
	return _w1_park_mats[kind]


static func _w1_pom_material(kind: String) -> ShaderMaterial:
	var slot_raw: Variant = W1_POM_SLOTS.get(kind, {})
	if not (slot_raw is Dictionary):
		return null
	var slot: Dictionary = slot_raw
	var base: ShaderMaterial = PbrPomLibrary.material(String(slot["archetype"]))
	if base == null:
		return null
	var dup: Resource = base.duplicate(false)
	if not (dup is ShaderMaterial):
		return null
	var mat: ShaderMaterial = dup
	mat.resource_name = "w1_" + kind
	mat.set_shader_parameter("tint_color", Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter("use_vertex_color", true)
	mat.set_shader_parameter("triplanar_mode", true)
	mat.set_shader_parameter("triplanar_world_space", true)
	mat.set_shader_parameter("tile_metres", float(slot["tile_metres"]))
	mat.set_shader_parameter("metallic_scale", float(slot["metallic_scale"]))
	mat.set_shader_parameter("ao_strength", float(slot["ao_strength"]))
	mat.set_shader_parameter("roughness_scale", float(slot["roughness_scale"]))
	mat.set_shader_parameter("specular_strength", float(slot["specular_strength"]))
	mat.set_shader_parameter("pom_self_shadow", float(slot["pom_self_shadow"]))
	mat.set_shader_parameter("lens_fade", Vector2(-1.0, 0.0))
	return mat


static func _w1_set_material(kind: String, shader: Shader) -> ShaderMaterial:
	var spec: Dictionary = W1_PBR_SETS.get(kind, W1_PBR_SETS["dam_concrete"])
	var tex_key := String(spec.get("tex", "dam_concrete"))
	var tex_dir := String(spec.get("dir", W1_PBR_DIR))
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.resource_name = "w1_" + kind
	mat.set_shader_parameter("tint_color", spec["tint"])
	mat.set_shader_parameter("tile_metres", float(spec["scale"]))
	mat.set_shader_parameter("normal_strength", float(spec["normal_scale"]))
	mat.set_shader_parameter("base_roughness", float(spec["roughness"]))
	mat.set_shader_parameter("base_metallic", float(spec["metallic"]))
	mat.set_shader_parameter("kind_id", int(spec["kind_id"]))
	mat.set_shader_parameter("lens_fade", Vector2(-1.0, 0.0))
	var albedo := w1_pbr_texture(tex_key, "albedo", tex_dir)
	if albedo != null:
		mat.set_shader_parameter("albedo_tex", albedo)
	var norm := w1_pbr_texture(tex_key, "normal", tex_dir)
	if norm != null:
		mat.set_shader_parameter("normal_tex", norm)
	var rough := w1_pbr_texture(tex_key, "roughness", tex_dir)
	if rough != null:
		mat.set_shader_parameter("rough_tex", rough)
	return mat


static func w1_glass_material() -> StandardMaterial3D:
	var key := "__w1_glass_alpha"
	if _w1_park_mats.has(key):
		return _w1_park_mats[key]
	var spec: Dictionary = W1_PBR_SETS["window_glass"]
	var tex_dir := String(spec.get("dir", W1_PBR_DIR))
	var mat := StandardMaterial3D.new()
	mat.resource_name = "w1_window_glass"
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.86, 0.94, 0.96, 0.46)
	mat.roughness = float(spec["roughness"])
	mat.metallic = float(spec["metallic"])
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / float(spec["scale"])
	var albedo := w1_pbr_texture("window_glass", "albedo", tex_dir)
	if albedo != null:
		mat.albedo_texture = albedo
	var norm := w1_pbr_texture("window_glass", "normal", tex_dir)
	if norm != null:
		mat.normal_enabled = true
		mat.normal_texture = norm
		mat.normal_scale = float(spec["normal_scale"])
	var rough := w1_pbr_texture("window_glass", "roughness", tex_dir)
	if rough != null:
		mat.roughness_texture = rough
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_w1_park_mats[key] = mat
	return mat


static func w1_rope_material() -> StandardMaterial3D:
	var key := "__w1_mooring_rope_uv"
	if _w1_park_mats.has(key):
		return _w1_park_mats[key]
	var spec: Dictionary = W1_PBR_SETS["mooring_rope"]
	var tex_dir := String(spec.get("dir", W1_PBR_DIR))
	var mat := StandardMaterial3D.new()
	mat.resource_name = "w1_mooring_rope"
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = spec["tint"]
	mat.roughness = float(spec["roughness"])
	mat.metallic = float(spec["metallic"])
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_triplanar = false
	var albedo := w1_pbr_texture("mooring_rope", "albedo", tex_dir)
	if albedo != null:
		mat.albedo_texture = albedo
	var norm := w1_pbr_texture("mooring_rope", "normal", tex_dir)
	if norm != null:
		mat.normal_enabled = true
		mat.normal_texture = norm
		mat.normal_scale = float(spec["normal_scale"])
	var rough := w1_pbr_texture("mooring_rope", "roughness", tex_dir)
	if rough != null:
		mat.roughness_texture = rough
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_w1_park_mats[key] = mat
	return mat


static func _apply_w1_pbr(mat: StandardMaterial3D, kind: String, metres: float, normal_scale: float) -> void:
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / metres
	var albedo := w1_pbr_texture(kind, "albedo")
	if albedo != null:
		mat.albedo_texture = albedo
	if normal_scale > 0.0:
		var norm := w1_pbr_texture(kind, "normal")
		if norm != null:
			mat.normal_enabled = true
			mat.normal_texture = norm
			mat.normal_scale = normal_scale
		var rough := w1_pbr_texture(kind, "roughness")
		if rough != null:
			mat.roughness_texture = rough
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED


## A surface named after a World 1 set takes that set. Park rows do this as they arrive; anything that
## stands a kit piece up another way calls this on it.
static func dress_w1_slots(root: Node) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for i in view.mesh.get_surface_count():
			var mat := view.mesh.surface_get_material(i)
			if mat != null:
				_dress_w1_slot(view, i, mat.resource_name)


static func w1_piece_material(slot: String) -> Material:
	if slot == "window_glass":
		return w1_glass_material()
	if slot == "mooring_rope":
		return w1_rope_material()
	if slot == "paint":
		return w1_pbr_material("timber")
	if W1_PBR_SETS.has(slot):
		return w1_pbr_material(slot)
	return null


static func _dress_w1_slot(view: MeshInstance3D, surface: int, slot: String) -> bool:
	var mat := w1_piece_material(slot)
	if mat == null or slot == "paint" or slot == "mooring_rope":
		return false
	view.set_surface_override_material(surface, mat)
	return true


static func dress_park_architecture(stage_root: Node3D) -> void:
	if stage_root == null or not is_instance_valid(stage_root):
		return
	var rows := stage_root.get_node_or_null("ParkRows")
	if rows == null:
		return
	if rows.get_meta("w1_pbr_hooked", false):
		return
	for child in rows.get_children():
		_dress_park_row_node(child)
	rows.set_meta("w1_pbr_hooked", true)
	rows.child_entered_tree.connect(_dress_park_row_node)


static func _reflect_park_row(row_node: Node, pool: Node) -> void:
	if not (row_node is Node3D) or pool == null or not row_node.get_meta("w1_pbr_dressed", false):
		return
	var recipe: String = row_node.get_meta("park_recipe", "")
	var hidden_meshes: Array = HIDDEN_DRAPE_MESHES.get(recipe, [])
	if FIELD_MATERIALS.has(recipe):
		return
	for view: MeshInstance3D in row_node.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or view.name == "Greybox" or view.name == "Footings":
			continue
		if view.get_parent() is CollisionObject3D:
			continue
		if String(view.name) in hidden_meshes:
			view.visible = false
			continue
		for i in view.mesh.get_surface_count():
			var active := view.get_surface_override_material(i)
			if active == null:
				active = view.mesh.surface_get_material(i)
			if active == DECK or active == SANDSTONE:
				pool.reflect_on(view, active == DECK)


static func _dress_park_row_node(row_node: Node) -> void:
	if not (row_node is Node3D) or row_node.get_meta("w1_pbr_dressed", false):
		return
	row_node.set_meta("w1_pbr_dressed", true)
	var row_lower := String(row_node.name).to_lower()
	var recipe: String = row_node.get_meta("park_recipe", "")
	var hidden_meshes: Array = HIDDEN_DRAPE_MESHES.get(recipe, [])
	if FIELD_MATERIALS.has(recipe):
		for view in row_node.get_children():
			if view is MultiMeshInstance3D:
				view.material_override = FIELD_MATERIALS[recipe]
		return
	var face: Material = WATER_SURFACES.get(recipe, EXPOSED_FACES.get(recipe))
	var pool := row_node.get_node_or_null("../../SurfaceWater")
	for view: MeshInstance3D in row_node.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or view.name == "Greybox" or view.name == "Footings":
			continue
		if view.get_parent() is CollisionObject3D:
			continue
		if String(view.name) in hidden_meshes:
			view.visible = false
			continue
		if String(view.name) in KEEP_DETAIL_PAINT:
			# Match the parent drape's skin_lift so ties, rails and concrete edge stay above the rock skin.
			view.position.y += 0.075
			continue
		var row_face: Material = null if String(view.name) == "dam_spillway_tunnel_arch" else face
		var view_lower := String(view.name).to_lower()
		for i in view.mesh.get_surface_count():
			var active := view.get_surface_override_material(i)
			if active == null:
				active = view.mesh.surface_get_material(i)
			if active == null:
				continue
			var slot := String(active.resource_name).to_lower()
			if active == SANDSTONE or active == row_face or slot == "slickrock" or (row_face != null and slot == "enamel") or ((row_face == FOUNDRY or row_face == PAINTED_DECK) and slot == "steel"):
				var finish := SANDSTONE if slot == "slickrock" or active == SANDSTONE else row_face
				view.set_surface_override_material(i, finish)
				if finish == POURED and recipe in FOOTED:
					view.set_instance_shader_parameter(&"foot_y", (row_node as Node3D).position.y)
				if row_face == SANDSTONE and slot == "enamel":
					# Leave room for the terrain's finer triangles between baked samples.
					view.set_instance_shader_parameter(&"skin_lift", 0.065)
				if FRONT_SAND_EDGES.has(recipe):
					view.set_instance_shader_parameter(&"front_sand_edge", FRONT_SAND_EDGES[recipe])
				if recipe in SANDED_DRAPE_RECIPES and String(view.name) in [recipe, recipe + "_detail1", recipe + "_detail2"]:
					var ext := view.mesh.get_aabb().size * 0.5
					view.set_instance_shader_parameter(&"skin_lift", SANDED_DRAPE_LIFT_M)
					view.set_instance_shader_parameter(&"slab_half_m", Vector2(maxf(4.0, ext.x), maxf(4.0, ext.z)))
					view.set_instance_shader_parameter(&"slope_drift", 1.0)
				if pool != null and (finish == DECK or finish == SANDSTONE):
					pool.reflect_on(view, finish == DECK)
				if WATER_SURFACES.has(recipe):
					view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif row_face == DECK:
					view.set_instance_shader_parameter(&"half_m", maxf(1.0, view.mesh.get_aabb().size.x * 0.5))
					if recipe in MARKED_LIP:
						view.set_instance_shader_parameter(&"lip_m", view.mesh.get_aabb().end.z)
				elif row_face == CHANNEL or row_face == LINER:
					view.set_instance_shader_parameter(&"bank_m", maxf(3.0, view.mesh.get_aabb().size.x * 0.5 - 2.5))
				continue
			if _dress_w1_slot(view, i, slot):
				continue
			if slot not in ["enamel", "steel", "elastomer", "water"]:
				continue
			var kind := _w1_row_pbr_kind(row_lower, view_lower, slot)
			view.set_surface_override_material(i, w1_pbr_material(kind))


static func _w1_row_pbr_kind(row_lower: String, view_lower: String, slot: String) -> String:
	if slot == "water" or view_lower.contains("water"):
		return "spillway_water"
	if row_lower.contains("penstock") or view_lower.contains("penstock"):
		return "penstock_iron"
	if row_lower.contains("landmark_spillway_dam") or view_lower.contains("landmark_dam"):
		return "sluice_iron" if slot == "steel" or view_lower.contains("gate") else "dam_landmark"
	if slot == "steel":
		return "sluice_iron"
	if slot == "elastomer":
		return "canyon_curb"
	for tag in W1_WATER_ROWS:
		if row_lower.contains(tag) or view_lower.contains(tag):
			return "spillway_water"
	for tag in W1_CONCRETE_ROWS:
		if row_lower.contains(tag) or view_lower.contains(tag):
			return "dam_concrete"
	for tag in W1_CURB_ROWS:
		if row_lower.contains(tag) or view_lower.contains(tag):
			return "canyon_curb"
	for tag in W1_IRON_ROWS:
		if row_lower.contains(tag) or view_lower.contains(tag):
			return "sluice_iron"
	return "dam_concrete"


static func dress_props(parent: Node, keep: Node = null) -> void:
	var shader := _prop_shader()
	if shader == null:
		return
	for view: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		var original := view.material_override as StandardMaterial3D
		if keep != null and keep.is_ancestor_of(view):
			continue
		if original == null or original.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		if not view.mesh is PrimitiveMesh and not original.get_meta("greybox_checker", false):
			continue
		if original.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL:
			continue
		var size := view.mesh.get_aabb().size
		var color := original.albedo_color
		var second := Palette.CHARCOAL
		var role := "paint"
		if original.get_meta("greybox_checker", false):
			var image := original.albedo_texture.get_image()
			if image == null:
				continue
			color = image.get_pixel(0, 0)
			second = image.get_pixel(image.get_width() / 4, 0)
			if color.is_equal_approx(Palette.AMBER):
				role = "safety"
			elif color.is_equal_approx(Palette.COPPER):
				role = "grate" if view.mesh is CylinderMesh else "shutter"
			elif second.is_equal_approx(Palette.SAND):
				role = "grate"
			elif color.is_equal_approx(Palette.SANDSTONE):
				role = "cracked_cast"
			else:
				role = "concrete"
				color = second
		elif original.albedo_texture != null:
			continue
		elif original.emission_enabled:
			role = "lens"
		elif color.is_equal_approx(Palette.CHARCOAL):
			role = "recess"
		view.material_override = _prop_material(shader, original, role, color, second, size)
		if role in ["paint", "concrete", "shutter", "recess"]:
			view.set_instance_shader_parameter("half_extents", size * 0.5)
		view.set_meta("spillway_finish", role)
		view.set_meta("spillway_role_color", color)


static func _prop_shader() -> Shader:
	if _prop_shaders.has(prop_shader_path):
		return _prop_shaders[prop_shader_path]
	var shader: Shader
	if ResourceLoader.exists(prop_shader_path, "Shader"):
		shader = load(prop_shader_path) as Shader
	if shader == null or shader.code.is_empty():
		if not _prop_warnings.has(prop_shader_path):
			_prop_warnings[prop_shader_path] = true
			push_warning("spillway_scenery: missing or invalid prop finish " + prop_shader_path + "; original greybox retained")
		return null
	_prop_shaders[prop_shader_path] = shader
	return shader


static func _prop_material(shader: Shader, original: StandardMaterial3D, role: String,
		color: Color, second: Color, size: Vector3) -> Material:
	var shared_prop := role in ["paint", "concrete", "shutter", "recess"]
	var key := (prop_shader_path + ":pbr:" + role + ":" + color.to_html()) if shared_prop else (prop_shader_path + ":" + role + ":" + color.to_html() + ":" + second.to_html() + ":" + str(size) + ":" + str(original.emission_energy_multiplier))
	if _prop_materials.has(key):
		return _prop_materials[key]
	var mat: Material
	if shared_prop:
		var tex_key := "dam_concrete" if role == "concrete" else "sluice_iron"
		var prop_mat := ShaderMaterial.new()
		prop_mat.shader = _w1_prop_pbr_shader()
		prop_mat.resource_name = "spillway_" + role
		prop_mat.set_shader_parameter("base_color", color)
		prop_mat.set_shader_parameter("role_kind", ["concrete", "paint", "shutter", "recess"].find(role))
		var alb := w1_pbr_texture(tex_key, "albedo")
		if alb != null:
			prop_mat.set_shader_parameter("albedo_tex", alb)
		var nrm := w1_pbr_texture(tex_key, "normal")
		if nrm != null:
			prop_mat.set_shader_parameter("normal_tex", nrm)
		var rgh := w1_pbr_texture(tex_key, "roughness")
		if rgh != null:
			prop_mat.set_shader_parameter("rough_tex", rgh)
		mat = prop_mat
	else:
		var insert := ShaderMaterial.new()
		insert.shader = shader
		insert.resource_name = "spillway_" + role
		insert.set_shader_parameter("base_color", color)
		insert.set_shader_parameter("secondary_color", second)
		insert.set_shader_parameter("half_extents", size * 0.5)
		insert.set_shader_parameter("finish_kind", ["lens", "safety", "grate", "cracked_cast"].find(role))
		insert.set_shader_parameter("emission_energy", original.emission_energy_multiplier if original.emission_enabled else 0.0)
		mat = insert
	_prop_materials[key] = mat
	return mat

const RIM_WIDTH := [48.0, 36.0, 24.0]
const RIM_DEPTH := [16.0, 12.0, 14.0]
const RIM_ADD := [18.0, 6.0, 12.0]
const RIM_GULLY := 6.0
const RIM_FAMILY_PITCH := 126.0
const RIM_START_Z := -186.0
const RIM_WEST_X := -167.0
const RIM_EAST_X := [192.0, 194.0, 193.0]
const RIM_WEST_ORDER := [[0, 1, 2], [0, 2, 1], [0, 1, 2]]
const RIM_EAST_ORDER := [[2, 1, 0], [2, 0, 1], [0, 1, 2]]
const RIM_RING_Y := [0.0, 0.0, 0.35, 0.70, 1.0]
const RIM_CREST := [
	[Vector2(0, 8), Vector2(0.20, 16), Vector2(0.38, 18), Vector2(0.64, 17), Vector2(0.85, 12), Vector2(1, 8)],
	[Vector2(0, 3), Vector2(0.20, 5), Vector2(0.40, 6), Vector2(0.60, 5.5), Vector2(0.85, 4), Vector2(1, 3)],
	[Vector2(0, 5), Vector2(0.20, 10), Vector2(0.38, 12), Vector2(0.64, 12), Vector2(0.85, 10), Vector2(1, 6)],
]
const RIM_PLAN := [
	{"plan": [Vector2(-3.8857, -21.8841), Vector2(6.0186, -20.1818), Vector2(4.6834, -3.8842), Vector2(7.4083, 7.5523), Vector2(2.5292, 20.1855), Vector2(8, 21.5691), Vector2(1.6873, 24), Vector2(-6.8807, 21.516), Vector2(-4.599, 11.216), Vector2(-8, -3.2799), Vector2(-6.4321, -10.1929), Vector2(-6.2417, -12.0995)],
	 "batter": [0.0778, 0.2858, 0.1053, 0.02, 0.1028, 0.2007, 0.2948, 0.0926, 0.0537, 0.272, 0.2475, 0.1651]},
	{"plan": [Vector2(-5.3384, -18), Vector2(5.0068, -7.8037), Vector2(4.0388, -1.4971), Vector2(6, 8.1457), Vector2(5.499, 11.9715), Vector2(-0.0322, 18), Vector2(-2.9332, 18), Vector2(-6, 9.5838), Vector2(-4.2738, 7.8286), Vector2(-5.5903, 1.2087), Vector2(-6, -8.7386), Vector2(-2.8077, -13.1506)],
	 "batter": [0.02, 0.2324, 0.1959, 0.0433, 0.1852, 0.2431, 0.2651, 0.3045, 0.3005, 0.048, 0.0768, 0.32]},
	{"plan": [Vector2(2.5445, -12), Vector2(7, -6.9406), Vector2(4.0358, -0.9369), Vector2(7, 4.372), Vector2(4.4128, 5.4377), Vector2(-1.2843, 12), Vector2(-6.4143, 9.2166), Vector2(-6.207, 1.4193), Vector2(-7, -2.7744), Vector2(-3.9308, -5.5223), Vector2(-4.4633, -6.6451), Vector2(-2.7144, -12)],
	 "batter": [0.02, 0.1009, 0.2302, 0.0529, 0.2369, 0.0261, 0.1525, 0.1863, 0.169, 0.0707, 0.2332, 0.2826]},
]
const HULL_PLAN := [
	{"plan": [Vector2(-4.332, -26), Vector2(-19.7882, -19.525), Vector2(-29.6859, -10.3039), Vector2(-27.946, 10.5188), Vector2(-13.0824, 22.1212), Vector2(0.4141, 26), Vector2(28.9284, 7.5273), Vector2(22.0613, -9.4136), Vector2(21.4312, -18.4303), Vector2(13.978, -20.3406)],
	 "batter": [0.1797, 0.3018, 0.1882, 0.073, 0.0669, 0.0222, 0.0197, 0.0209, 0.0125, 0.01]},
	{"plan": [Vector2(-9.4633, -25.6169), Vector2(-27.9152, -14.8311), Vector2(-31.1228, 0.0565), Vector2(-18.7477, 13.1224), Vector2(-2.2894, 25.6612), Vector2(20.3481, 19.6373), Vector2(35, 9.3607), Vector2(35, -9.6425), Vector2(25.5241, -26), Vector2(7.1036, -21.8069)],
	 "batter": [0.1778, 0.2965, 0.154, 0.1128, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01]},
	{"plan": [Vector2(-5.8695, -26), Vector2(-25.0628, -13.6264), Vector2(-29.6513, 0.8798), Vector2(-21.2899, 16.0649), Vector2(-14.8329, 25.8409), Vector2(7.7628, 24.3933), Vector2(32.0479, 10.0798), Vector2(27.4522, 3.8008), Vector2(21.164, -15.3955), Vector2(17.9963, -17.4291)],
	 "batter": [0.1325, 0.2552, 0.2846, 0.2816, 0.0507, 0.01, 0.01, 0.0137, 0.01, 0.01]},
	{"plan": [Vector2(-3.9122, -22.5991), Vector2(-26.4237, -9.3698), Vector2(-29.5856, 5.5511), Vector2(-18.2767, 17.5192), Vector2(-2.779, 21.7131), Vector2(15.7282, 23.8975), Vector2(35, 8.1077), Vector2(26.7593, -13.9213), Vector2(11.3319, -26), Vector2(6.89, -12.2567)],
	 "batter": [0.0826, 0.0818, 0.1351, 0.112, 0.085, 0.01, 0.01, 0.0459, 0.0145, 0.1785]},
]

static func build(stage_root: Node3D) -> Node3D:
	var scenery := Node3D.new()
	scenery.name = "SpillwayScenery"
	stage_root.add_child(scenery)
	var stone: Array[Transform3D] = []
	var trim: Array[Transform3D] = []
	var recess: Array[Transform3D] = []
	var metal: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var banners: Array[Transform3D] = []
	var water: Array[Transform3D] = []
	var pools: Array[Transform3D] = []
	var mist: Array[Transform3D] = []
	var cables: Array[Transform3D] = []
	var cabins: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	var glyphs: Array[Transform3D] = []

	_place(stone, Vector3(0, 70, 247), Vector3(270, 100, 22))
	_place(trim, Vector3(0, 122, 247), Vector3(282, 5, 28))
	for x in [-112.0, -84.0, -56.0, -28.0, 0.0, 28.0, 56.0, 84.0, 112.0]:
		_place(trim, Vector3(x, 71, 230), Vector3(8, 94, 12))
		_place(recess, Vector3(x + 11, 109, 235.5), Vector3(10, 13, 1))
		_place(stone, Vector3(x, 128, 247), Vector3(7, 8, 25))
	for x in [-90.0, 0.0, 90.0]:
		_place(stone, Vector3(x, 138, 247), Vector3(27, 35, 32))
		_place(trim, Vector3(x, 157, 247), Vector3(33, 4, 38))
		_place(stone, Vector3(x, 165, 247), Vector3(19, 12, 23))
		_place(metal, Vector3(x, 173, 247), Vector3(24, 4, 28))
		for dx in [-7.0, 0.0, 7.0]:
			_place(recess, Vector3(x + dx, 143, 230.5), Vector3(3, 12, 1))
		_place(metal, Vector3(x, 94, 224), Vector3(3, 40, 3))

	for x in [-90.0, 0.0, 90.0]:
		_place(banners, Vector3(x + 12, 106, 228), Vector3(7, 26, 0.25))
		_place(metal, Vector3(x + 12, 120, 228), Vector3(11, 0.7, 1.0))
		for floor_index in 3:
			_place(trim, Vector3(x, 132 + floor_index * 10, 229), Vector3(28, 1.0, 2.0))

	for x in [-103.0, -47.0, 37.0, 93.0]:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(absf(x) * 31.0) + 7
		for j in 11:
			_place_mist(mist, Vector3(x + rng.randf_range(-15.0, 15.0), rng.randf_range(30.0, 42.0), 211.0 + rng.randf_range(0.0, 11.0)),
				Vector2(rng.randf_range(10.0, 22.0), rng.randf_range(6.0, 13.0)), rng.randf_range(-0.7, 0.7))
		for j in 8:
			_place_mist(mist, Vector3(x + rng.randf_range(-8.0, 8.0), rng.randf_range(38.0, 58.0), 222.0 + rng.randf_range(0.0, 3.0)),
				Vector2(rng.randf_range(8.0, 16.0), rng.randf_range(5.0, 11.0)), rng.randf_range(-1.0, 1.0))
	_place(water, Vector3.ZERO, Vector3.ONE)
	_place(pools, Vector3.ZERO, Vector3.ONE)
	for side in [-1.0, 1.0]:
		for i in 8:
			var z := -176.0 + i * 56.0
			for j in 3:
				_place(rocks, Vector3(side * (206 + j * 2), 31, z + j * 2), Vector3(0.5, 0.3, 0.7), j)
	var rim := rim_plan(Spillway.new())
	for x in [-90.0, 0.0, 90.0]:
		_place(metal, Vector3(x, 91, 221), Vector3(29, 1, 8))
		for dx in [-12.0, 12.0]:
			_place(metal, Vector3(x + dx, 99, 218), Vector3(0.7, 16, 0.7))
			_place(lamps, Vector3(x + dx, 104, 217), Vector3(1.1, 1.8, 1.1))
		_place(metal, Vector3(x, 107, 218), Vector3(26, 0.6, 0.6))
		_place(glyphs, Vector3(x + 12, 106, 227.6), Vector3(2.6, 2.6, 0.5))
		for k in 16:
			var a := k * TAU / 16.0
			var tr := Transform3D(Basis(Vector3.FORWARD, -a).scaled(Vector3(0.27, 1.3, 0.2)), Vector3(x + 12 + cos(a) * 2.5, 106 + sin(a) * 4.1, 227.3))
			cables.append(tr)
	for k in 36:
		var x := -250.0 + k * 14.0
		_place(cables, Vector3(x, 157 - 16 * (1.0 - pow(x / 260.0, 2)), 267), Vector3(14.2, 0.24, 0.24))
	for x in [-171.0, -24.0, 137.0]:
		var cable_y := 157 - 16 * (1.0 - pow(x / 260.0, 2))
		_place(cables, Vector3(x, cable_y - 4, 267), Vector3(0.3, 8, 0.3))
		_place(cabins, Vector3(x, cable_y - 11, 267), Vector3(8, 6, 6))
		_place(metal, Vector3(x, cable_y - 7.5, 267), Vector3(10, 0.7, 8))
		_place(recess, Vector3(x, cable_y - 10, 263.9), Vector3(6, 2.7, 0.2))

	var box := _unit_bevel_block()
	var rock := _eroded_rock()
	var cliff := SurfaceTool.new()
	cliff.begin(Mesh.PRIMITIVE_TRIANGLES)
	for placement in rocks:
		cliff.append_from(_placed_rock(rock, placement), 0, Transform3D.IDENTITY)
	for crown in rim:
		cliff.append_from(crown_mesh(crown), 0, crown_transform(crown))
	for hull in shoulder_plan():
		cliff.append_from(shoulder_mesh(hull), 0, Transform3D.IDENTITY)
	cliff.index()
	var canopy := _insignia_medallion()
	var puff := QuadMesh.new()
	puff.size = Vector2(2, 2)
	puff.flip_faces = true
	_batch(scenery, "Masonry", box, stone, Color("b79468"))
	_batch(scenery, "LimestoneCaps", box, trim, Color("d5b785"))
	_batch(scenery, "Recesses", box, recess, Color("454943"))
	_batch(scenery, "CopperValves", box, metal, Color("885e43"))
	_batch(scenery, "SandstoneShoulders", cliff.commit(), [Transform3D.IDENTITY], Color("b37d50"))
	_dam_detail(scenery)
	_batch(scenery, "ValvePennants", box, banners, Color("6e8982"))
	var sheets := _water_edge_mesh("SpillSheets", box)
	var tailrace := _water_edge_mesh("Tailrace", box)
	_batch(scenery, "SpillSheets", sheets, water, Color.WHITE)
	_batch(scenery, "Tailrace", tailrace, pools, Color.WHITE)
	(scenery.get_node("Tailrace").material_override as ShaderMaterial).set_shader_parameter("drift", tailrace_drift(sheets, tailrace))
	_batch(scenery, "WaterMist", puff, mist, Color("bcd4da"))
	_batch(scenery, "CablesAndGyros", box, cables, Color("c7b18c"))
	_batch(scenery, "CableCars", box, cabins, Color("537b72"))
	_batch(scenery, "LanternLenses", box, lamps, Color("f2cc88"))
	_batch(scenery, "BallInsignia", canopy, glyphs, Color("e2ceb0"))
	_merge_opaque(scenery)
	_cottonwoods(stage_root)
	return scenery


static func hook(ctx, connect_stage_entered := true) -> void:
	for row in ctx.stages.DEFS:
		var stage_id := int(row["stage"])
		if ctx.terrain.map_for(stage_id) is Spillway:
			build(ctx.terrain.geometry_root(stage_id))
	if connect_stage_entered:
		ctx.events.stage_entered.connect(_on_stage_entered.bind(ctx))
	ctx.terrain.stage_built.connect(_on_stage_built_weak.bind(weakref(ctx)))


static func on_stage_entered(stage: int, retry: bool, ctx) -> void:
	_on_stage_entered(stage, retry, ctx)


static func _on_stage_built_weak(stage: int, ctx_ref: WeakRef) -> void:
	var ctx = ctx_ref.get_ref()
	if ctx != null:
		_on_stage_built(stage, ctx)


static func _on_stage_built(stage: int, ctx) -> void:
	if not ctx.terrain.built_threaded(stage):
		return
	for row in ctx.stages.DEFS:
		if int(row["stage"]) != stage:
			continue
		var root: Node3D = ctx.terrain.geometry_root(stage)
		var map = ctx.terrain.map_for(stage)
		if not ParkSites.is_park(map) or int(row.get("world", 0)) != 1 or root.get_node_or_null("SpillwayScenery") != null:
			return
		if root.visible and (ctx.flow == null or not ctx.flow.can_prepare_stage()):
			return
		var pass_ := ParkPass.new(root, map, ctx.terrain.ground_callable(stage), stage)
		var step := ParkBuild.new()
		step.name = "ParkBuild"
		step.pass_ = pass_
		step.flow = ctx.flow
		step.ctx = ctx
		pass_.scenery.add_child(step)
		return


class ParkBuild extends Node:
	var pass_
	var flow
	var ctx
	var active_stage := false
	var skip_frame := -1

	func _process(_delta: float) -> void:
		prepare_frame()

	func prepare_frame() -> void:
		if skip_frame == Engine.get_process_frames():
			return
		skip_frame = -1
		if not active_stage and (ctx == null or not ctx.calm) and flow != null and not flow.can_prepare_stage():
			return
		if not active_stage and ctx != null and (BuildBudget.priority_active() or not BuildBudget.has_room()):
			return
		var t0 := Time.get_ticks_usec()
		var more: bool = pass_.step(false)
		BuildBudget.record(Time.get_ticks_usec() - t0)
		if not more:
			finish()

	func finish() -> void:
		while pass_.step(true):
			pass
		queue_free()
		set_process(false)

	func _exit_tree() -> void:
		if pass_ != null:
			pass_.drop_loads()


static func is_park_built(stage_root: Node3D) -> bool:
	if stage_root == null or not is_instance_valid(stage_root):
		return true
	var ahead := stage_root.get_node_or_null("SpillwayScenery/ParkBuild")
	return ahead == null or ahead.is_queued_for_deletion()


static func prepare_park_frame(stage_root: Node3D) -> bool:
	if not is_park_built(stage_root):
		var builder := stage_root.get_node("SpillwayScenery/ParkBuild")
		if not builder.can_process():
			builder.prepare_frame()
		return false
	var fx := stage_root.get_node_or_null("SpillwayScenery/SpillwayFx")
	if fx != null and fx.is_processing():
		fx.prepare_landmark()
	return true


static func _on_stage_entered(stage: int, _retry: bool, ctx) -> void:
	for row in ctx.stages.DEFS:
		if int(row["stage"]) != stage:
			continue
		var map = ctx.terrain.map_for(stage)
		if ParkSites.is_park(map) and int(row.get("world", 0)) == 1:
			var root: Node3D = ctx.terrain.geometry_root(stage)
			var threaded: bool = ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds()
			var ahead := root.get_node_or_null("SpillwayScenery/ParkBuild") as ParkBuild
			if threaded:
				var spawn_pt: Vector3 = ctx.terrain.spawn_point(stage) if ctx.terrain.has_method("spawn_point") else Vector3.ZERO
				var spawn_xz := Vector2(spawn_pt.x, spawn_pt.z)
				if ahead == null or ahead.is_queued_for_deletion():
					if root.get_node_or_null("SpillwayScenery") == null:
						var pass_ := ParkPass.new(root, map, ctx.terrain.ground_callable(stage), stage)
						ahead = ParkBuild.new()
						ahead.name = "ParkBuild"
						ahead.pass_ = pass_
						ahead.flow = ctx.flow
						ahead.ctx = ctx
						pass_.scenery.add_child(ahead)
				if ahead != null and not ahead.is_queued_for_deletion():
					ahead.active_stage = true
					ahead.skip_frame = Engine.get_process_frames()
					ahead.pass_.place_smoke_column()
					ahead.pass_.ensure_near(spawn_xz, 180.0)
				else:
					dress_park_architecture(root)
			else:
				if ahead != null and not ahead.is_queued_for_deletion():
					ahead.finish()
				if root.get_node_or_null("SpillwayScenery") == null:
					build_park(root, map, ctx.terrain.ground_callable(stage), stage)
				dress_park_architecture(root)
			if ctx.get("root") != null and ctx.root.get("world") != null:
				var runoff := root.get_node_or_null("SpillwayScenery/Runoff")
				if runoff == null:
					runoff = preload("res://src/presentation/spillway_runoff.gd").new()
					runoff.name = "Runoff"
					root.get_node("SpillwayScenery").add_child(runoff)
				runoff.bind(ctx, stage)
		return


const PARK_WET := ["river_canyon", "canal", "slot_canyon", "dry_wash", "arroyo", "flume", "dam_face"]
const PARK_TREES_MAX := 24
const COTTONWOOD := "cottonwood"
const VIEW_TREE_OFF_M := 8.0
const VIEW_TREE_SIZE := 0.8
const COTTONWOOD_SIZE := 0.8		# the model stands 16.7 m; a full-size tree here, 13 m
const COTTONWOOD_RADIUS := 7.4		# crown of a full-size tree
const COTTONWOOD_TALL_M := 16.7 * COTTONWOOD_SIZE
const TREE_MOVE_M := 30				# how far a tree is carried to give it room before it is left out
const TREE_APART_M := 6.0
const COTTONWOOD_CROWN_M := 12.0
const PARK_MIST_ROWS_MAX := 10
const PARK_SPRAY_OUT_M := 4.0
const PARK_DRESS_BUDGET_USEC := 2000


static func build_park(stage_root: Node3D, map, ground: Callable, stage: int) -> Node3D:
	var pass_ := ParkPass.new(stage_root, map, ground, stage)
	while pass_.step(true):
		pass
	return pass_.scenery


const PARK_TREES_PER_STEP := 4


class ParkPass extends RefCounted:
	const Scenery := preload("res://src/presentation/spillway_scenery.gd")
	var scenery: Node3D
	var _stage_root: Node3D
	var _map
	var _sites
	var _water = null
	var _landmark := ""
	var _relief_list: Array = []
	var _relief_index := 0
	var _relief_loading: Array[String] = []
	var _relief_scenes := {}
	var _trees := []
	var _group: Node3D
	var _next_tree := 0
	var _dress_rows: Array = []
	var _dress_index := 0
	var _phase := 0

	func _init(stage_root: Node3D, map, ground: Callable, stage: int) -> void:
		_stage_root = stage_root
		_map = map
		scenery = Node3D.new()
		scenery.name = "SpillwayScenery"
		stage_root.add_child(scenery)
		_sites = ParkSites.new(map, ground, stage)
		_landmark = String(map.park["landmark"]["recipe"])
		_relief_list = Scenery.relief_rows(String(map.park["map"]), _landmark)
		if not AppShell.headless():
			for relief in _relief_list:
				var path := String(relief.path)
				if not _relief_loading.has(path) and ResourceLoader.exists(path):
					BackgroundLoads.request(path)
					_relief_loading.append(path)

	func drop_loads() -> void:
		for path: String in _relief_loading:
			BackgroundLoads.drop(path)
		_relief_loading.clear()

	func _poll_relief_loads() -> void:
		for path: String in _relief_loading.duplicate():
			var status := BackgroundLoads.status(path)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				_relief_scenes[path] = BackgroundLoads.take(path) as PackedScene
			elif status == ResourceLoader.THREAD_LOAD_FAILED:
				BackgroundLoads.drop(path)
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_relief_loading.erase(path)

	func ensure_near(spawn_xz: Vector2, radius_m := 180.0) -> void:
		var rows := _stage_root.get_node_or_null("ParkRows")
		if rows == null or rows.get_meta("w1_pbr_hooked", false):
			return
		var r2 := radius_m * radius_m
		for child in rows.get_children():
			if child is Node3D:
				var p: Vector3 = (child as Node3D).position
				var dx := p.x - spawn_xz.x
				var dz := p.z - spawn_xz.y
				if dx * dx + dz * dz <= r2:
					Scenery._dress_park_row_node(child)

	func _step_water_and_crossings() -> void:
		for row in _sites.rows(["flow_line", "bowl"]):
			if Scenery.WATER_SURFACES.has(row.recipe):
				_water = preload("res://src/presentation/spillway_wake.gd").new()
				_water.name = "SurfaceWater"
				scenery.get_parent().add_child(_water)
				_water.setup(row, _sites, Scenery.WATER_SURFACES[row.recipe])
				var rows := _stage_root.get_node_or_null("ParkRows")
				if rows != null:
					for child in rows.get_children():
						Scenery._reflect_park_row(child, _water)
		Scenery._crossings(scenery, _landmark)

	func place_smoke_column() -> void:
		if scenery.get_node_or_null("SmokeColumn") == null:
			preload("res://src/presentation/smoke_column.gd").place(scenery, _map, _sites.height)

	func step(blocking := false) -> bool:
		match _phase:
			0:
				place_smoke_column()
				_step_water_and_crossings()
				_phase = 1
			1:
				_trees = Scenery._plan_trees_and_mist(scenery, _sites, _map)
				_phase = 2 if not _trees.is_empty() else 4
			2:
				_group = Scenery._cottonwood_group(_stage_root, _trees)
				_phase = 3
			3:
				var to := mini(_next_tree + PARK_TREES_PER_STEP, _trees.size())
				Scenery._cottonwood_near(_group, _trees, _next_tree, to)
				Scenery._cottonwood_litter(_group, _trees.slice(_next_tree, to), _sites)
				_next_tree = to
				if _next_tree >= _trees.size():
					_phase = 4
			4:
				_poll_relief_loads()
				if _relief_index >= _relief_list.size():
					_phase = 5
					return true
				var relief: Dictionary = _relief_list[_relief_index]
				var path := String(relief.path)
				if not blocking and _relief_loading.has(path):
					return true
				var packed := _relief_scenes.get(path) as PackedScene
				if packed == null:
					if _relief_loading.has(path):
						_relief_loading.erase(path)
						packed = BackgroundLoads.take(path) as PackedScene
					else:
						packed = load(path) as PackedScene
					_relief_scenes[path] = packed
				if packed != null:
					Scenery._place_relief(scenery, packed, relief, _water, _sites)
				_relief_index += 1
				if _relief_index >= _relief_list.size():
					_phase = 5
			5:
				preload("res://src/presentation/spillway_fx.gd").place(scenery, _stage_root, _map, _sites)
				_phase = 6
			6:
				var rows := _stage_root.get_node_or_null("ParkRows")
				if rows != null and not rows.get_meta("w1_pbr_hooked", false):
					_dress_rows = rows.get_children()
					_dress_index = 0
					_phase = 7
				else:
					_phase = 8
			7:
				var rows := _stage_root.get_node_or_null("ParkRows")
				if rows == null or rows.get_meta("w1_pbr_hooked", false):
					_phase = 8
					return false
				var deadline := Time.get_ticks_usec() + PARK_DRESS_BUDGET_USEC
				while _dress_index < _dress_rows.size():
					var child = _dress_rows[_dress_index]
					_dress_index += 1
					if is_instance_valid(child):
						Scenery._dress_park_row_node(child)
					if not blocking and Time.get_ticks_usec() >= deadline:
						return true
				# The park may still be growing: rows that came in since the list was made get their coat too.
				_dress_rows = rows.get_children().filter(func(row: Node) -> bool: return row is Node3D and not row.get_meta("w1_pbr_dressed", false))
				_dress_index = 0
				if not _dress_rows.is_empty():
					return true
				Scenery.dress_park_architecture(_stage_root)
				_phase = 8
		return _phase < 8


# Extrude along the light ray so empty corners of a crossing never need
# a screen-depth read. Keep the atlas frame independent of the tight hull.
static func _shade_volume(row: Dictionary) -> ArrayMesh:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var half_ray: Vector3 = Vector3(-row.projection.x, 1, -row.projection.y) * (0.5 * row.size.y)
	for point: Vector2 in row.outline:
		var middle := Vector3(point.x, 0, point.y)
		low.append((middle - half_ray) / row.size)
		high.append((middle + half_ray) / row.size)
	var tris := PackedVector3Array()
	_wall(tris, low, high)
	_fan_cap(tris, high, Vector3.UP)
	_fan_cap(tris, low, Vector3.DOWN)
	tris.reverse() # Clockwise outer faces, so only the far side draws from inside.
	var volume := _solid(tris)
	volume.surface_set_material(0, SKY_LIGHT)
	return volume


static func _crossings(scenery: Node3D, recipe: String) -> void:
	for row in CROSSINGS.get(recipe, []):
		var cut := MeshInstance3D.new()
		cut.name = "Shade" + row.site
		cut.mesh = _shade_volume(row)
		cut.position = row.at
		cut.scale = row.size
		cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cut.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var offset := (cut.get_aabb().get_center() * cut.scale).length()
		cut.visibility_range_end = 180.0 + 0.5 * Vector2(row.size.x, row.size.z).length() + offset
		cut.set_instance_shader_parameter(&"projection", row.projection)
		cut.set_instance_shader_parameter(&"strength", row.strength)
		scenery.add_child(cut)


# The models made for this park. A `dry` surface is never drawn: the Dam's Warden pours his own water where the
# outlets' jets stood. Banks that dress a wall stay out where the wall itself is drawn as rock.
static func relief_rows(map_id: String, landmark: String) -> Array:
	var rows: Array = RELIEF.get(landmark, [])
	if CliffSkin.has_bake(map_id):
		return rows.filter(func(relief: Dictionary) -> bool: return not relief.get("bank", false))
	return rows.map(func(relief: Dictionary) -> Dictionary:
		var whole := relief.duplicate()
		whole.erase("bank_surface")
		return whole)


# Takes a bank out of a model that also holds other things.
static func drop_surface(works: Node, slot: String) -> void:
	if slot.is_empty():
		return
	for part: MeshInstance3D in works.find_children("*", "MeshInstance3D", true, false):
		for i in range(part.mesh.get_surface_count() - 1, -1, -1):
			if part.mesh.surface_get_material(i).resource_name == slot:
				(part.mesh as ArrayMesh).surface_remove(i)


static func _place_relief(scenery: Node3D, packed: PackedScene, relief: Dictionary, water, sites: ParkSites) -> void:
	var works := packed.instantiate()
	drop_surface(works, relief.get("bank_surface", ""))
	drop_surface(works, relief.get("planted", ""))	# flora.json's own plants grow there
	scenery.add_child(works)
	for part: MeshInstance3D in works.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = relief.range_m
		part.visibility_range_end_margin = 24.0
		# Keep the outlines of the large shadow casters. Fine bank cover
		# has shaded roots baked into its leaves and can simplify earlier.
		part.lod_bias = 0.48 if relief.shadow else 0.25
		part.set_meta(RecipeProps.META_FADE, true)
		if not relief.shadow:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		GraphicsPreset.register_scenery(part)
		for i in part.mesh.get_surface_count():
			var slot := part.mesh.surface_get_material(i).resource_name
			part.set_surface_override_material(i, RELIEF_SURFACES[slot])
			if water != null and slot in ["Cutbank", "PondBank", "Spring"]:
				water.reflect_on(part)
	if relief.has("feet"):
		var kit := IndustrialKit.new()
		var foot_width := 1.3
		var foot_half := foot_width * 0.89 + 0.4
		for foot: Vector3 in relief.feet:
			var low := INF
			for dx: float in [-foot_half, 0.0, foot_half]:
				for dz: float in [-foot_half, 0.0, foot_half]:
					low = minf(low, sites.height(Vector2(foot.x + dx, foot.z + dz)))
			kit.pier(foot, low - 1.0, foot_width)
		# These stand on a roof, whose height is the fourth number, and not on the ground under it.
		for foot: Vector4 in relief.get("roof_feet", []):
			kit.pier(Vector3(foot.x, foot.y, foot.z), foot.w - 0.2, 1.3)
		var piers := kit.mount(works, "Piers", "sluice")
		piers.visibility_range_end = relief.range_m


static func _plan_trees_and_mist(scenery: Node3D, sites, map) -> Array:
	var rng := _park_rng(map)
	var trees := park_trees(sites, map, {}, rng)
	var rows: Array = sites.rows([], PARK_WET).filter(func(row): return row["element"] != "anchor_field")
	var mist: Array[Transform3D] = []
	# Spray hangs at the foot of a row that water falls over, and nowhere else.
	var falls: Array = rows.filter(func(row): return row.get("water_falls", false))
	for row in falls.slice(0, PARK_MIST_ROWS_MAX):
		var f := ParkSites.frame(row)
		var foot: Vector2 = f["at"] + f["run"] * float(f["half_length"])
		var y: float = sites.height(foot)
		var face := Basis(Vector3.UP, ParkSites.yaw_toward(-f["run"]))
		var across := minf(float(f["half_width"]), 180.0)
		for j in ceili(across * 0.8):
			var at := Vector3(foot.x, 0.0, foot.y) + face * Vector3(rng.randf_range(-across, across), 0.0, rng.randf_range(-PARK_SPRAY_OUT_M, 1.0))
			var puff_m := rng.randf_range(1.6, 3.4)
			at.y = y + puff_m * rng.randf_range(0.3, 0.8)
			mist.append(Transform3D(face * Basis(Vector3.BACK, rng.randf_range(-0.7, 0.7)).scaled(
				Vector3(puff_m, puff_m * 0.75, 1.0)), at))
	if not mist.is_empty():
		var puff := QuadMesh.new()
		puff.size = Vector2(2, 2)
		puff.flip_faces = true
		_batch(scenery, "WaterMist", puff, mist, Color("bcd4da"))
	return trees


static func _park_rng(map) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("spillway_scenery_" + String(map.park["map"])).hash()
	return rng


# The park's cottonwoods, {"foot": Vector3, "size": float}, beside its washes and channels, each with the
# room tree_room.gd asks for. `tally` is told how many were planned, moved for that room and left out.
static func park_trees(sites, map, tally := {}, rng: RandomNumberGenerator = null) -> Array:
	if rng == null:
		rng = _park_rng(map)
	var planted := []
	# A clear view is cut through a planted bank, so a tree stands on either side of it.
	for row: Dictionary in map.park["park_rows"]:
		if row.has("clear_view"):
			planted.append_array(_trees_beside_view(sites, row))
	for row in sites.rows([], PARK_WET).filter(func(row): return row["element"] != "anchor_field"):
		for seat in sites.flank(row, 2, rng.randf_range(4.0, 12.0), rng):
			if planted.size() >= PARK_TREES_MAX:
				break
			var foot: Variant = _tree_foot(sites, seat["at"])
			if foot != null:
				planted.append({"foot": foot, "size": rng.randf_range(0.6, 1.0)})
	var room := TreeRoom.of(map.park, func(x: float, z: float) -> float: return sites.height(Vector2(x, z)))
	var trees := []
	tally.merge({"planned": 0, "moved": 0, "dropped": 0}, true)
	for tree: Dictionary in planted:
		if not _tree_allowed(map, tree["foot"], tree["size"]):
			continue
		tally["planned"] += 1
		var reach := tree_reach(tree["size"])
		if TreeRoom.crowds(room, tree["foot"], reach.x, reach.y):
			var foot: Variant = _room_beside(sites, map, room, tree, planted)
			if foot == null:
				tally["dropped"] += 1
				continue
			tree["foot"] = foot
			tally["moved"] += 1
		trees.append(tree)
	return trees


# The first level, free ground along each side of a clear view, from its near end on.
static func _trees_beside_view(sites: ParkSites, row: Dictionary) -> Array:
	var f := ParkSites.frame(row)
	var view: Dictionary = row["clear_view"]
	var beside: float = float(view["half_width_m"]) + VIEW_TREE_OFF_M
	var out := []
	for side: float in [-1.0, 1.0]:
		for back in range(0, int(view["depth_m"]) + 1, 4):
			var at: Vector2 = f["at"] - f["run"] * (float(f["half_length"]) + back) + f["cross"] * side * beside
			var foot: Variant = _tree_foot(sites, at) if sites.clear(at) else null
			if foot != null:
				out.append({"foot": foot, "size": VIEW_TREE_SIZE})
				break
	return out


# How far round a cottonwood of this size stands, and how high.
static func tree_reach(size: float) -> Vector2:
	return Vector2(COTTONWOOD_RADIUS, COTTONWOOD_TALL_M) * maxf(0.5, size)


# Where a tree at `at` stands, or null where the ground falls away too much for one.
static func _tree_foot(sites, at: Vector2) -> Variant:
	var low := INF
	var high := -INF
	for probe in [Vector2.ZERO, Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
		var h: float = sites.height(at + probe)
		low = minf(low, h)
		high = maxf(high, h)
	return Vector3(at.x, low, at.y) if high - low <= 1.5 else null


static func _tree_allowed(map, foot: Vector3, size: float) -> bool:
	var at := Vector2(foot.x, foot.z)
	for row in map.park["park_rows"]:
		if row.has("clear_view") and ParkSites.in_clear_view(ParkSites.frame(row), row["clear_view"], at):
			return false
		# The ball rolls through a channel. A long one is not among the footprints that ParkSites.clear() keeps free.
		if String(row.get("element", "")) == "half_pipe" and ParkSites.ParkMap.footprint_contains(row, at, ParkSites.MARGIN):
			return false
	# Keep the whole crown out of each wash, even while the valve is closed.
	for works in map.park.get("contraption_rows", []):
		if works.kind != "sluice_valve":
			continue
		var lane: Dictionary = works.lane
		var bank := Geometry2D.get_closest_point_to_segment(at, Vector2(lane.from[0], lane.from[1]), Vector2(lane.to[0], lane.to[1]))
		if at.distance_to(bank) <= lane.half_width + COTTONWOOD_RADIUS * size:
			return false
	return true


# The nearest flat, free ground beside a crowding tree where it has its room, or null.
static func _room_beside(sites, map, room: Dictionary, tree: Dictionary, others: Array) -> Variant:
	var from := Vector2(tree["foot"].x, tree["foot"].z)
	var reach := tree_reach(tree["size"])
	for out in range(1, TREE_MOVE_M + 1):
		for k in 16:
			var at := from + Vector2.from_angle(TAU * k / 16.0) * out
			# The cheap question first: most spots beside a crowding tree are too near as well.
			if TreeRoom.crowds(room, Vector3(at.x, sites.height(at), at.y), reach.x, reach.y) or not sites.clear(at) \
					or others.any(func(other: Dictionary) -> bool:
						return not is_same(other, tree) and Vector2(other["foot"].x, other["foot"].z).distance_to(at) < TREE_APART_M):
				continue
			var foot: Variant = _tree_foot(sites, at)
			if foot != null and _tree_allowed(map, foot, tree["size"]) and not TreeRoom.crowds(room, foot, reach.x, reach.y):
				return foot
	return null


static func _cottonwoods(stage_root: Node3D, trees: Array = []) -> Node3D:
	if trees.is_empty():
		trees = cottonwood_trees()
	var group := _cottonwood_group(stage_root, trees)
	_cottonwood_near(group, trees, 0, trees.size())
	return group


# The far step of every tree in one batch; the near step stands one instance a
# tree, so the engine leaves out those that are far or behind.
static func _cottonwood_group(stage_root: Node3D, trees: Array) -> Node3D:
	var group := Node3D.new()
	group.name = "Cottonwoods"
	stage_root.add_child(group)
	group.set_meta("near", Flora.plant_mesh(COTTONWOOD, 0))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = Flora.plant_mesh(COTTONWOOD, 1)
	multi.instance_count = trees.size()
	var origins := PackedVector3Array()
	for i in trees.size():
		var placed := cottonwood_frame(trees[i])
		multi.set_instance_transform(i, placed)
		origins.append(placed.origin)
	var batch := MultiMeshInstance3D.new()
	batch.name = "Far"
	batch.multimesh = multi
	# Godot headless Dummy renderer keeps no MultiMesh instance buffer for readback.
	batch.set_meta("origins", origins)
	group.add_child(batch)
	GraphicsPreset.register_scenery(batch)
	return group


static func _cottonwood_litter(group: Node3D, trees: Array, sites) -> void:
	var stands := trees.map(func(tree: Dictionary) -> Array:
		var frame := cottonwood_frame(tree)
		return [COTTONWOOD, frame.origin.x, frame.origin.z, rad_to_deg(frame.basis.get_euler().y), frame.basis.get_scale().y])
	Flora.litter(group, stands, func(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, sites.height(Vector2(x, z)) + lift, z))


static func _cottonwood_near(group: Node3D, trees: Array, from: int, to: int) -> void:
	var reach: float = Flora.near_reach(COTTONWOOD)
	for i in range(from, to):
		var tree := MeshInstance3D.new()
		tree.name = "Cottonwood%02d" % i
		tree.mesh = group.get_meta("near")
		tree.transform = cottonwood_frame(trees[i])
		# Its own reach, not the preset's: past it the far batch has taken over.
		tree.visibility_range_end = reach + COTTONWOOD_CROWN_M
		tree.set_meta(RecipeProps.META_FADE, true)
		group.add_child(tree)
		GraphicsPreset.register_scenery(tree)


const WATER_FALL_SPEED := 2.4
const WATER_LEVEL := 0.05
const WATER_SLOPED := 0.15
const WATER_VERTICAL := 0.98
const TAILRACE_DRIFT := 0.35
const CALM_FLOW := 0.35
static var flow_scale := 1.0


static func flow_at(normal: Vector3, drift: Vector2) -> Vector3:
	var n := normal.normalized()
	var steep := sqrt(maxf(0.0, 1.0 - n.y * n.y))
	var downhill := Vector3(n.x * n.y, n.y * n.y - 1.0, n.z * n.y)
	var sloped := smoothstep(WATER_LEVEL, WATER_SLOPED, steep)
	var fall_dir := downhill.lerp(Vector3.DOWN, smoothstep(0.95, WATER_VERTICAL, steep))
	return fall_dir * WATER_FALL_SPEED * sloped + Vector3(drift.x, 0.0, drift.y) * (1.0 - sloped)


static func flow_offset(normal: Vector3, drift: Vector2, time_s: float) -> Vector3:
	return flow_at(normal, drift) * time_s * flow_scale


static func tailrace_drift(sheets: Mesh, tailrace: Mesh) -> Vector2:
	var from := sheets.get_aabb().get_center()
	var to := tailrace.get_aabb().get_center()
	var away := Vector2(to.x - from.x, to.z - from.z)
	return away.normalized() * TAILRACE_DRIFT if away.length() > 0.01 else Vector2.ZERO


# Godot headless Dummy renderer stores no shader globals for readback.
static func set_water_calm(on: bool) -> void:
	flow_scale = CALM_FLOW if on else 1.0
	RenderingServer.global_shader_parameter_set("water_flow_scale", flow_scale)


static func _water_edge_mesh(node_name: String, fallback: Mesh) -> Mesh:
	var packed := load("res://assets/models/world_one/water_edges.glb") as PackedScene
	if packed == null:
		return fallback
	var scene := packed.instantiate()
	var found: Mesh = null
	for candidate in scene.find_children(node_name, "MeshInstance3D", true, false):
		found = (candidate as MeshInstance3D).mesh
	scene.free()
	return found if found != null else fallback


const DAM_PATH := "res://assets/models/world_one/dam.glb"
const DAM_FACE := Vector3(0, 0, 236)
const DAM_TINT := {"paint": Color.WHITE, "bare_metal": Color("7a7a70"), "rubber": Color("454943")}
const DAM_ROUGHNESS := {"paint": 0.8, "bare_metal": 0.45, "rubber": 0.95}


static func _dam_detail(parent: Node3D) -> void:
	var packed := load(DAM_PATH) as PackedScene
	if packed == null:
		push_warning("spillway_scenery: dam.glb missing, the dam face stays bare")
		return
	var scene := packed.instantiate()
	var mesh := ArrayMesh.new()
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in vertices.size():
				vertices[i] += DAM_FACE
			arrays[Mesh.ARRAY_VERTEX] = vertices
			var slot: String = view.mesh.surface_get_material(surface).resource_name
			var material := StandardMaterial3D.new()
			material.resource_name = slot
			material.albedo_color = DAM_TINT.get(slot, Color.WHITE)
			material.roughness = DAM_ROUGHNESS.get(slot, 1.0)
			material.vertex_color_use_as_albedo = true
			if slot == "paint":
				_apply_w1_pbr(material, "dam_concrete", 16.0, 0.0)
			else:
				if slot == "bare_metal":
					material.metallic = 0.40
				_apply_w1_pbr(material, "sluice_iron", 6.5 if slot == "bare_metal" else 5.0, 0.88 if slot == "bare_metal" else 0.0)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	scene.free()
	var node := MeshInstance3D.new()
	node.name = "DamDetail"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	GraphicsPreset.register_scenery(node)


static func _place(into: Array[Transform3D], at: Vector3, size: Vector3, turn := 0.0) -> void:
	into.append(Transform3D(Basis(Vector3.UP, turn).scaled(size), at))


static func _place_mist(into: Array[Transform3D], at: Vector3, half: Vector2, roll: float) -> void:
	into.append(Transform3D(Basis(Vector3.BACK, roll).scaled(Vector3(half.x, half.y, 1.0)), at))


static func _merge_opaque(parent: Node3D) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var material: StandardMaterial3D = null
	for child in parent.get_children():
		var mat = child.material_override
		if not mat is StandardMaterial3D or mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var arrays: Array = child.mesh.surface_get_arrays(0)
		var offset := vertices.size()
		vertices.append_array(arrays[Mesh.ARRAY_VERTEX])
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		for color in arrays[Mesh.ARRAY_COLOR]:
			colors.append(color * mat.albedo_color.srgb_to_linear())
		for index in arrays[Mesh.ARRAY_INDEX]:
			indices.append(index + offset)
		if material == null:
			material = mat.duplicate()
			material.albedo_color = Color.WHITE
		child.free()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 0.0, [])
	var view := MeshInstance3D.new()
	view.name = "DamAndLedgeDressing"
	view.mesh = importer.get_mesh()
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	GraphicsPreset.register_scenery(view)


static func _batch(parent: Node3D, label: String, mesh: Mesh, placements: Array[Transform3D], tint: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 1.0
	material.vertex_color_use_as_albedo = true
	if label != "WaterMist":
		var pbr_kind := "sluice_iron" if label in ["CopperValves", "CablesAndGyros", "CableCars"] else "dam_concrete"
		_apply_w1_pbr(material, pbr_kind, 16.0 if pbr_kind == "dam_concrete" else 6.5, 0.0)
		if material.albedo_texture == null:
			material.albedo_texture = Palette.look_texture("sandstone-strata")
			material.uv1_scale = Vector3.ONE / 6.0
	var source := mesh.surface_get_arrays(0)
	var source_vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var source_normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var source_indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for placement in placements:
		var offset := vertices.size()
		if label == "WaterMist":
			uvs.append_array(source[Mesh.ARRAY_TEX_UV])
		var variation := 0.91 + 0.09 * sin(placement.origin.x * 4.7 + placement.origin.z * 2.3 + placement.origin.y)
		var normal_basis := placement.basis.inverse().transposed()
		for i in source_vertices.size():
			vertices.append(placement * source_vertices[i])
			var shade := variation * (0.84 + 0.16 * clampf(source_vertices[i].y + 0.5, 0.0, 1.0))
			colors.append(Color(shade, shade, shade))
			normals.append((normal_basis * source_normals[i]).normalized())
		for index in source_indices:
			indices.append(offset + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if label == "WaterMist":
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var view := MeshInstance3D.new()
	view.name = label
	if label == "WaterMist":
		var direct := ArrayMesh.new()
		direct.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		view.mesh = direct
	else:
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(60.0, 0.0, [])
		view.mesh = importer.get_mesh()
	view.material_override = material
	if label == "SandstoneShoulders":
		view.material_override = Palette.rock_material()
	elif label in ["SpillSheets", "Tailrace"]:
		var flowing := Palette.slot_material("falling_water") as ShaderMaterial
		if label == "Tailrace":
			flowing = flowing.duplicate() as ShaderMaterial
			flowing.set_shader_parameter("falling", false)
		view.material_override = flowing
	elif label == "WaterMist":
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color("bcd4da", 0.12)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.normal_enabled = false
		material.normal_texture = null
		material.roughness_texture = null
		var soft := Gradient.new()
		material.uv1_triplanar = false
		material.uv1_world_triplanar = false
		material.uv1_scale = Vector3.ONE
		soft.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 0.85, 1.0])
		soft.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.06), Color(1, 1, 1, 0)])
		var falloff := GradientTexture2D.new()
		falloff.gradient = soft
		falloff.fill = GradientTexture2D.FILL_RADIAL
		falloff.fill_from = Vector2(0.5, 0.5)
		falloff.fill_to = Vector2(1.0, 0.5)
		material.albedo_texture = falloff
	elif label == "LanternLenses":
		material.emission_enabled = true
		material.emission = tint
		material.emission_energy_multiplier = FlashGuard.emit(1.1)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	GraphicsPreset.register_scenery(view)


static func _placed_rock(rock: ArrayMesh, placement: Transform3D) -> ArrayMesh:
	var source := rock.surface_get_arrays(0)
	var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var normal_basis := placement.basis.inverse().transposed()
	var out_vertices := PackedVector3Array()
	var out_normals := PackedVector3Array()
	for i in vertices.size():
		out_vertices.append(placement * vertices[i])
		out_normals.append((normal_basis * normals[i]).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_vertices
	arrays[Mesh.ARRAY_NORMAL] = out_normals
	arrays[Mesh.ARRAY_INDEX] = source[Mesh.ARRAY_INDEX]
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return baked


static func _unit_bevel_block() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3.ONE, 0.055, 0.5)
	st.index()
	return st.commit()


static func _insignia_medallion() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, 0.96, 0.96, 1.5, 8, 0.24, 0.6, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	st.index()
	return st.commit()


static func _eroded_rock() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for row in 5:
		var ring := PackedVector3Array()
		var y := -1.0 + row / 2.0
		for col in 8:
			var a := col * TAU / 8.0
			var lip := 1.0 if row % 2 == 0 else 0.92
			var r := (0.91 + 0.09 * sin(col * 2.7 + row * 0.4)) * lip * (1.0 - maxf(y, 0.0) * 0.12)
			ring.append(Vector3(cos(a) * r, y + sin(col * 2.1) * 0.05, sin(a) * r))
		rings.append(ring)
	for row in 4:
		for col in 8:
			var j := (col + 1) % 8
			for v in [rings[row][col], rings[row][j], rings[row + 1][col], rings[row][j], rings[row + 1][j], rings[row + 1][col]]:
				st.add_vertex(v)
	for col in 8:
		for v in [Vector3(0, 1, 0), rings[4][(col + 1) % 8], rings[4][col], Vector3(0, -1, 0), rings[0][col], rings[0][(col + 1) % 8]]:
			st.add_vertex(v)
	st.generate_normals()
	st.index()
	return st.commit()


static func cottonwood_trees() -> Array:
	var trees := []
	for hull in shoulder_plan():
		for j in 4:
			trees.append({"foot": hull["roots"][j], "size": 0.6 + 0.4 * sin(j * 2.3 + hull["i"])})
	return trees


static func cottonwood_frame(tree: Dictionary) -> Transform3D:
	var foot: Vector3 = tree["foot"]
	# Turned by where it stands, so no two neighbours show the same side.
	var turn := fposmod(foot.x * 0.37 + foot.z * 0.21, TAU)
	var size := maxf(0.5, float(tree["size"])) * COTTONWOOD_SIZE
	return Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), foot)


static func cottonwood_transforms() -> Dictionary:
	var trunks: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	for tree in cottonwood_trees():
		var foot: Vector3 = tree["foot"]
		var size: float = tree["size"]
		_place(trunks, foot + Vector3(0, 3, 0), Vector3(0.55, 3, 0.55))
		_place(leaves, foot + Vector3(-2, 6, 0), Vector3(5, 4, 4) * size)
		_place(leaves, foot + Vector3(2, 8, 1), Vector3(4, 5, 4) * size)
	return {"trunks": trunks, "leaves": leaves}


static func shoulder_plan() -> Array:
	var plan := []
	for side in [-1.0, 1.0]:
		for i in 8:
			var z := -176.0 + i * 56.0
			var h := 74.0 + 15.0 * sin(i * 1.8 + side)
			var x: float = side * (246.0 + 8.0 * sin(i * 2.1))
			var roots := []
			for j in 4:
				roots.append(Vector3(x + side * 15 + j * 3, h * 0.75 + h * 0.18 + 12, z - 15 + j * 7))
			plan.append({"side": side, "i": i, "x": x, "z": z, "h": h, "roots": roots})
	return plan


static func shelf_placements(hull: Dictionary) -> Array[Transform3D]:
	var shelves: Array[Transform3D] = []
	for shelf in 4:
		var width := 36.0 - shelf * 4.0
		_place(shelves, Vector3(hull["x"] + hull["side"] * shelf * 5, hull["h"] * 0.25 * shelf + 12, hull["z"]), Vector3(width, hull["h"] * 0.20, 32), hull["i"] * 0.27)
	return shelves


static func shoulder_envelope(hull: Dictionary) -> AABB:
	var rock := _eroded_rock()
	var box := AABB()
	var first := true
	for placement in shelf_placements(hull):
		var baked := _placed_rock(rock, placement)
		for v in baked.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if first:
				box = AABB(v, Vector3.ZERO)
				first = false
			else:
				box = box.expand(v)
	return box


static func hull_levels_y(hull: Dictionary, k: int) -> Array:
	var h: float = hull["h"]
	var bottom := 12.0 - h * 0.2 + 0.2
	var root_y: float = hull["roots"][0].y
	var top := root_y + 0.15 + 0.4 + 0.4 * sin(k * 2.7 + hull["i"])
	var span := top - bottom
	return [bottom, bottom + span * 0.34 + 1.2 * sin(k * 2.1 + hull["i"]), bottom + span * 0.68 + 1.2 * sin(k * 1.7 + hull["side"]), top]


static func hull_variant(hull: Dictionary) -> int:
	return (int(hull["i"]) + (0 if hull["side"] < 0 else 2)) % 4


static func corner_slopes(plan: Array, batter: Array) -> Array:
	var n := plan.size()
	var area := 0.0
	for i in n:
		var a: Vector2 = plan[i]
		var b: Vector2 = plan[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	var wind := 1.0 if area > 0.0 else -1.0
	var normals := []
	for i in n:
		var e: Vector2 = plan[(i + 1) % n] - plan[i]
		normals.append(Vector2(e.y, -e.x).normalized() * wind)
	var slopes := []
	for j in n:
		var n0: Vector2 = normals[(j - 1 + n) % n]
		var n1: Vector2 = normals[j]
		var r0: float = -batter[(j - 1 + n) % n]
		var r1: float = -batter[j]
		var det := n0.x * n1.y - n0.y * n1.x
		slopes.append(Vector2((r0 * n1.y - n0.y * r1) / det, (n0.x * r1 - n1.x * r0) / det))
	return slopes


static func hull_rings(hull: Dictionary) -> Array[PackedVector3Array]:
	var table: Dictionary = HULL_PLAN[hull_variant(hull)]
	var plan: Array = table["plan"]
	var slopes := corner_slopes(plan, table["batter"])
	var rings: Array[PackedVector3Array] = []
	for level in 4:
		rings.append(PackedVector3Array())
	for k in plan.size():
		var ys := hull_levels_y(hull, k)
		var d: Vector2 = plan[k]
		var m: Vector2 = slopes[k]
		for level in 4:
			var t: float = ys[level] - ys[0]
			rings[level].append(Vector3(hull["x"] + hull["side"] * (d.x + m.x * t), ys[level], hull["z"] + d.y + m.y * t))
	return rings


static func shoulder_mesh(hull: Dictionary) -> ArrayMesh:
	var rings := hull_rings(hull)
	var tris := PackedVector3Array()
	for band in 3:
		_wall(tris, rings[band], rings[band + 1])
	_fan_cap(tris, rings[3], Vector3.UP)
	_fan_cap(tris, rings[0], Vector3.DOWN)
	return _solid(tris)


static func _wall(tris: PackedVector3Array, ring_a: PackedVector3Array, ring_b: PackedVector3Array) -> void:
	var n := ring_a.size()
	var area := 0.0
	for i in n:
		var a := ring_a[i]
		var b := ring_a[(i + 1) % n]
		area += a.x * b.z - b.x * a.z
	var wind := 1.0 if area > 0.0 else -1.0
	for i in n:
		var j := (i + 1) % n
		var e := ring_a[j] - ring_a[i]
		var hint := Vector3(e.z, 0.0, -e.x) * wind
		if hint.length() < 0.000001:
			e = ring_b[j] - ring_b[i]
			hint = Vector3(e.z, 0.0, -e.x) * wind
		_oriented_tri(tris, ring_a[i], ring_a[j], ring_b[i], hint)
		_oriented_tri(tris, ring_a[j], ring_b[j], ring_b[i], hint)


static func _oriented_tri(tris: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
	if (b - a).cross(c - a).dot(hint) < 0.0:
		tris.append_array([a, c, b])
	else:
		tris.append_array([a, b, c])


static func _fan_cap(tris: PackedVector3Array, ring: PackedVector3Array, up: Vector3) -> void:
	var centre := Vector3.ZERO
	for p in ring:
		centre += p / ring.size()
	for i in ring.size():
		_oriented_tri(tris, centre, ring[i], ring[(i + 1) % ring.size()], up)


static func _solid(tris: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for p in tris:
		st.add_vertex(p)
	st.generate_normals()
	st.index()
	return st.commit()


static func rim_plan(map: RefCounted) -> Array:
	var plan := []
	for side in [-1, 1]:
		var orders: Array = RIM_WEST_ORDER if side < 0 else RIM_EAST_ORDER
		for f in 3:
			var z := RIM_START_Z + f * RIM_FAMILY_PITCH
			for v in orders[f]:
				var width: float = RIM_WIDTH[v]
				var cx: float = RIM_WEST_X if side < 0 else RIM_EAST_X[v]
				var entry := {"side": side, "variant": v, "family": f, "width": width, "depth": RIM_DEPTH[v], "add": RIM_ADD[v],
					"x": cx, "z": z + width * 0.5, "yaw": 0.0 if side < 0 else PI}
				var hi := -INF
				var lo := INF
				for xi in footprint_steps(RIM_DEPTH[v]):
					for zi in footprint_steps(width):
						var h: float = map.sample(cx + xi, entry["z"] + zi)[0]
						hi = maxf(hi, h)
						lo = minf(lo, h)
				entry["crest"] = hi
				entry["root"] = hi - lo + 5.0
				plan.append(entry)
				z += width + RIM_GULLY
	return plan


static func footprint_steps(length: float) -> Array:
	var steps := []
	var at := -length * 0.5
	while at < length * 0.5 - 0.001:
		steps.append(at)
		at += 2.0
	steps.append(length * 0.5)
	return steps


static func crown_transform(crown: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, crown["yaw"]), Vector3(crown["x"], crown["crest"], crown["z"]))


static func crest_rise(variant: int, u: float) -> float:
	var keys: Array = RIM_CREST[variant]
	u = clampf(u, 0.0, 1.0)
	for i in keys.size() - 1:
		var a: Vector2 = keys[i]
		var b: Vector2 = keys[i + 1]
		if u <= b.x:
			return lerpf(a.y, b.y, (u - a.x) / (b.x - a.x))
	return keys[keys.size() - 1].y


static func crown_rings(crown: Dictionary) -> Array[PackedVector3Array]:
	var v: int = crown["variant"]
	var table: Dictionary = RIM_PLAN[v]
	var plan: Array = table["plan"]
	var slopes := corner_slopes(plan, table["batter"])
	var zsign := 1.0 if crown["side"] < 0 else -1.0
	var rings: Array[PackedVector3Array] = []
	for k in 5:
		var ring := PackedVector3Array()
		for j in plan.size():
			var p: Vector2 = plan[j]
			var m: Vector2 = slopes[j]
			if k == 0:
				ring.append(Vector3(p.x, -crown["root"], zsign * p.y))
				continue
			var y := 0.0
			for _i in 8:
				y = crest_rise(v, (p.y + m.y * y) / crown["width"] + 0.5) * RIM_RING_Y[k]
			ring.append(Vector3(p.x + m.x * y, y, zsign * (p.y + m.y * y)))
		rings.append(ring)
	return rings


static func crown_mesh(crown: Dictionary) -> ArrayMesh:
	var rings := crown_rings(crown)
	var tris := PackedVector3Array()
	for k in 4:
		_wall(tris, rings[k], rings[k + 1])
	var zsign := 1.0 if crown["side"] < 0 else -1.0
	_zip_cap(tris, rings[4], zsign, Vector3.UP)
	_zip_cap(tris, rings[0], zsign, Vector3.DOWN)
	return _solid(tris)


static func _zip_cap(tris: PackedVector3Array, ring: PackedVector3Array, zsign: float, up: Vector3) -> void:
	var faces := ring.size() / 2
	var fi := 0
	var bi := ring.size() - 1
	while fi < faces - 1 or bi > faces:
		var next_f: float = zsign * ring[fi + 1].z if fi < faces - 1 else INF
		var next_b: float = zsign * ring[bi - 1].z if bi > faces else INF
		if next_f <= next_b:
			_oriented_tri(tris, ring[fi], ring[fi + 1], ring[bi], up)
			fi += 1
		else:
			_oriented_tri(tris, ring[fi], ring[bi - 1], ring[bi], up)
			bi -= 1
