extends Node3D


signal built
# The rock hangs. It can be earlier than `built` or later.
signal rock_hung

static var draw_regions := true
# The whole ground is one body. Where two bodies meet on level ground, a fast ball also hits the hidden edge of the next
# one and hops. Within one body the engine takes such inner edges out. false gives every tile its own body.
static var one_body := true

const AppShell := preload("res://src/core/app_shell.gd")
const GroundTouch := preload("res://src/movement/ground_touch.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const MaterialSlots := preload("res://src/presentation/material_slots.gd")
const Palette := preload("res://src/core/palette.gd")
const PylonBite := preload("res://src/world/pylon_bite.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ThreadGuard := preload("res://src/core/thread_guard.gd")
const RockCover := preload("res://src/world/park/rock_cover.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const DrawnSquares := preload("res://src/world/park/drawn_squares.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const GROUND_FLOOR_ID := 0
const GROUND_STRATA_ID := 1
const GROUND_FLOOR_METRES := 5.0
const HALF := 800.0
const STEP := 2.0
const CELLS := 800
const SIDE := 801
const REGION_SIZE := 1024
# So deep that a deck's wall stays upright where the far-off ground is drawn in coarse cells.
const SKY_FLOOR_Y := -600.0
const VERTEX_SPACING := 1.0
const REGIONS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]
const APRON_HALF := 1024
const APRON_SIDE := 2048
const TILE_CELLS := 80
const TILE_SIDE := TILE_CELLS + 1
const TILE_M := TILE_CELLS * STEP
const TILES_PER_SIDE := CELLS / TILE_CELLS
const TILE_COUNT := TILES_PER_SIDE * TILES_PER_SIDE
const COLLISION_PIECES := TILE_COUNT
const REGION_COUNT := 4
const PIECES := REGION_COUNT + COLLISION_PIECES
const TILES_PER_FRAME := 5
const ATTACH_BUDGET_USEC := 8000
const SHAPE_BUDGET_USEC := 2000
const HOLE_BIT := 4
const AUTO_BIT := 1
const SLOT_CONCRETE := 2
const SLOT_TAILINGS := 3
const SLOT_BASALT := 4
const TAILINGS_NOON_SCALE := 0.65
const MULT_TAILINGS := Color(0.827, 0.730, 0.733, float(COLOR_ALPHA_BYTE) / 255.0)
const MULT_BASALT := Color(0.404, 0.522, 0.898, float(COLOR_ALPHA_BYTE) / 255.0)
const MULT_CONCRETE := Color(0.861, 0.880, 1.0, float(COLOR_ALPHA_BYTE) / 255.0)
const GROUND_FLOOR_MEAN := Color(0.7979, 0.6333, 0.4254)
const GROUND_STRATA_MEAN := Color(0.6592, 0.4518, 0.3277)
const FEATHER_PAD := 4
const FEATHER_LEVEL := 2
const FEATHER_MARGIN := 2 * FEATHER_PAD
const WEAR_DARKEN := 0.23
const WEAR_CORE := 0.25
const WEAR_RIPPLE := 0.21
const WEAR_RIPPLE_PER_M := 0.23
const COLOR_ALPHA_BYTE := 127
const BITE_G2 := 4.0 * STEP * STEP * (1.0 / (PylonBite.FACE * PylonBite.FACE) - 1.0)
const COLLISION_DISABLED := 0
const MESH_LODS := 7
const MESH_SIZE := 48
const MAP_TYPES := [2, 0, 1]
# On a render node: when its maps last went to the card, as LayeredTextures.now().
const UPLOADED := &"maps_uploaded"
# Three maps of four bytes a texel.
const MAPS_BYTES := 3 * REGION_COUNT * REGION_SIZE * REGION_SIZE * 4
const MAP_GAP_FRAMES := 10
# Nobody rolls behind a held picture, so an upload may follow the last one sooner.
const HELD_MAP_GAP_FRAMES := 2
# And one frame may put several pieces in place.
const HELD_ATTACH_USEC := 14000
static var build_tasks := maxi(1, OS.get_processor_count() / 2)


static func reset_for_tests() -> void:
	draw_regions = true
	one_body = true
	GroundSquares.reset_for_tests()
	build_tasks = maxi(1, OS.get_processor_count() / 2)
	_generated_shader_code = ""
	_override_shaders.clear()
	_stand_in = null
	_loose_materials.clear()
	_square_shaders.clear()
	_warm_textures.clear()
	_shared_shader_binds = 0
const SHAPE_TASKS := 2

enum Phase { IDLE, LOADING, BUILDING, ATTACHING, READY }

var map_id := ""
var baked := false
# The heights for the shaders.
var heights_picture: ImageTexture
var heights := PackedFloat32Array()
var berm_rows: Dictionary = PylonBite.BERM_ROWS
var bite_masked := 0
var holes := PackedByteArray()
var under := PackedFloat32Array()
var terrain3d: Node3D
# Id of the camera terrain3d follows. Its get_camera() crashes once that camera is freed.
var _followed := 0
var _tile_shapes: Array[Array] = []
# The body that takes the next shapes. It enters the tree with all of them: in there each shape would build it anew.
var _open_body: StaticBody3D
var worker_pieces := 0
var phase := Phase.IDLE
var slowest_usec := 0
var slowest_step := ""
var frame_usec_max := 0
var _last_frame_usec := 0
var _meter_frames := 0
var _tile_usec := 0

var _map: RefCounted
var _apron := PackedFloat32Array()
var _apron_rows := PackedInt32Array()
var _hole_cells := PackedInt32Array()
var _tints: Image
var _sunk := []
var _open_sky := -INF
var _surface_slots := PackedByteArray()
var _deck: Dictionary
var _regions: Array = []
var _skin: CliffSkin
var _collision_tiles: Array[CollisionTile] = []
# Loading, surface building and Jolt preparation can all be interrupted by a stage switch.
class BuildCancel extends RefCounted:
	var _lock := Mutex.new()
	var _stopped := false

	func stop() -> void:
		_lock.lock()
		_stopped = true
		_lock.unlock()

	func is_stopped() -> bool:
		_lock.lock()
		var stopped := _stopped
		_lock.unlock()
		return stopped


# Worker-safe snapshot of build data: avoids capturing `self` (Node3D) in WorkerThreadPool tasks.
class BuildState extends RefCounted:
	var map_id := ""
	var surface: RefCounted
	var baked := false
	var map: RefCounted
	var berm_rows: Dictionary = {}
	var draw_regions := true
	var use_region_bake := false
	var region_meta: Dictionary = {}
	var cancel: BuildCancel
	var lock := Mutex.new()
	var heights := PackedFloat32Array()
	var holes := PackedByteArray()
	var under := PackedFloat32Array()
	# A DrawnSquares.
	var drawn_squares: RefCounted
	var cover := {}  # see rock_cover.gd
	var hole_cells := PackedInt32Array()
	var apron := PackedFloat32Array()
	var apron_rows := PackedInt32Array()
	var surface_slots := PackedByteArray()
	var tints: Image
	var sunk := []  # [Rect2i, metres] pairs, see sink_drawn
	var open_sky := -INF  # see sink_under
	var deck: Dictionary = {}
	var bite_masked := 0
	var bite_mask := PackedByteArray()
	var regions: Array = []
	var collision_tiles: Array[CollisionTile] = []
	var worker_pieces := 0


var _cancel := BuildCancel.new()
var _build: BuildState
var _task := -1
var _group := -1
var _next_region := 0
var _next_map := 0
var _map_wait := 0
var _map_gap := MAP_GAP_FRAMES
# The maps went to the card without a wait, close behind everything else this park sent.
var _rushed := false
var _next_again := 0
var _held := false
var _next_tile := 0
var _tiles_root: Node3D
var _holders: Array = []
var _next_shape := 0
var _shape_group := -1
var _shape_space := RID()
var _shape_state: PhysicsDirectSpaceState3D
var _shape_rids: Array[RID] = []


static func slot_target(slot: int) -> Color:
	var m := slot_tint(slot)
	return Color(m.r * GROUND_FLOOR_MEAN.r, m.g * GROUND_FLOOR_MEAN.g, m.b * GROUND_FLOOR_MEAN.b)


static func slot_tint(slot: int, map_id := "") -> Color:
	if slot == SLOT_CONCRETE:
		return MULT_CONCRETE
	if slot == SLOT_TAILINGS:
		return MULT_TAILINGS
	if slot == SLOT_BASALT:
		if not map_id.is_empty():
			var ground: Dictionary = ParkDefs.FLOOR_PATCHES.get(map_id, {}).get("ground", {})
			if ground.has("basalt"):
				var b: Color = ground["basalt"]
				return Color(b.r, b.g, b.b, float(COLOR_ALPHA_BYTE) / 255.0)
		return MULT_BASALT
	return Color(1.0, 1.0, 1.0, float(COLOR_ALPHA_BYTE) / 255.0)


static func bite_multiplier(slot_mult: Color, n_y: float, w: float) -> Color:
	var a := clampf(2.0 * n_y - 1.0, 0.0, 1.0)
	var d := GROUND_STRATA_MEAN.lerp(GROUND_FLOOR_MEAN, a)
	var tint := PylonBite.tint()
	return Color(
			clampf(lerpf(slot_mult.r, tint.r / d.r, w), 0.0, 1.0),
			clampf(lerpf(slot_mult.g, tint.g / d.g, w), 0.0, 1.0),
			clampf(lerpf(slot_mult.b, tint.b / d.b, w), 0.0, 1.0),
			float(COLOR_ALPHA_BYTE) / 255.0)


static func _banks_of(row: Dictionary) -> ShaderInclude:
	return row.get("banks", SLICKROCK if bool(row.get("slickrock", false)) else null)


# A park with a stone of its own brings its functions in a second include, named on the first line.
static func _paint_of(banks: ShaderInclude) -> String:
	return WORLD_PAINT if not banks.code.begins_with("// Paint: ") else banks.code.get_slice("\n", 0).trim_prefix("// Paint: ")


## The ground of a park for a piece of it that is a mesh of its own. It is painted by the place in the world, by the
## same lines as the ground round it, so no seam shows. Paint that reads the height map of the drawn ground can not
## do without that ground: such a park gets the plain slot material.
static func loose_ground_material(id: String) -> ShaderMaterial:
	var banks := _banks_of(FLOOR_PATCHES.get(id, {}))
	if banks == null:
		return Palette.ground_material()
	# It only paints what the coarse far ground bridges.
	var paint := banks.code.replace(FAR_WALLS, "")
	if paint.contains("_height_maps"):
		return Palette.ground_material()
	if not _loose_materials.has(banks):
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = LOOSE_GROUND % [_paint_of(banks), paint, GROUND_ONCE]
		# As dress_floor gives it to the ground round it.
		mat.set_shader_parameter("noise_texture", EROSION_TILE)
		_loose_materials[banks] = mat
	return _loose_materials[banks]


# The paint of the ground for squares that a mesh draws in its place, with the same cuts. Null where the ground of this
# park has no paint of its own: there it is drawn whole.
static func _square_material(id: String) -> ShaderMaterial:
	var loose := loose_ground_material(id)
	if not loose.shader.code.contains(LOOSE_CUT):
		return null
	var mat: ShaderMaterial = loose.duplicate()
	if not _square_shaders.has(loose.shader):
		var shader := Shader.new()
		var code := loose.shader.code.replace(LOOSE_CUT, LOOSE_CUT + GROUND_CUTS)
		shader.code = code.insert(code.find("void vertex()"), GROUND_CUTS_NEED)
		_square_shaders[loose.shader] = shader
	mat.shader = _square_shaders[loose.shader]
	mat.set_shader_parameter("cliff_mask", CliffSkin.mask(id) if CliffSkin.has_bake(id) else null)
	mat.set_shader_parameter("lining_cover", CliffSkin.linings(id))
	return mat


static func overlay_material(finish: String) -> ShaderMaterial:
	if finish != "tailings":
		return Palette.ground_material()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/park/tailings.gdshader")
	return mat


static func board_multiplier(material: Vector3, ground: Vector3) -> Color:
	var m := material / 255.0
	var g := ground / 255.0
	var want := _luma(GROUND_FLOOR_MEAN.r, GROUND_FLOOR_MEAN.g, GROUND_FLOOR_MEAN.b) * _luma(m.x, m.y, m.z) / _luma(g.x, g.y, g.z)
	var gr := m.y / m.x
	var br := m.z / m.x
	var lo := 0.0
	var hi := 4.0
	for i in 60:
		var mid := (lo + hi) * 0.5
		if _luma(mid, mid * gr, mid * br) < want:
			lo = mid
		else:
			hi = mid
	var target := Vector3(lo, lo * gr, lo * br)
	var f := GROUND_FLOOR_MEAN
	var worst := maxf(target.x / f.r, maxf(target.y / f.g, target.z / f.b))
	if worst > 1.0:
		target /= worst
	return Color(target.x / f.r, target.y / f.g, target.z / f.b, float(COLOR_ALPHA_BYTE) / 255.0)


static func linear_scaled(mult: Color, k: float) -> Color:
	return Color(
			clampf(_encode(_linear(mult.r) * k), 0.0, 1.0),
			clampf(_encode(_linear(mult.g) * k), 0.0, 1.0),
			clampf(_encode(_linear(mult.b) * k), 0.0, 1.0),
			mult.a)


static func render_corrected(mult: Color, rendered_lab: Vector3, board_srgb: Vector3) -> Color:
	var rendered := _lab_to_linear(rendered_lab)
	var board := Vector3(_linear(board_srgb.x / 255.0), _linear(board_srgb.y / 255.0), _linear(board_srgb.z / 255.0))
	return Color(
			clampf(_encode(_linear(mult.r) * board.x / rendered.x), 0.0, 1.0),
			clampf(_encode(_linear(mult.g) * board.y / rendered.y), 0.0, 1.0),
			clampf(_encode(_linear(mult.b) * board.z / rendered.z), 0.0, 1.0),
			mult.a)


static func _lab_to_linear(lab: Vector3) -> Vector3:
	var fy := (lab.x + 16.0) / 116.0
	var fx := fy + lab.y / 500.0
	var fz := fy - lab.z / 200.0
	var x := 0.95047 * _lab_finv(fx)
	var y := _lab_finv(fy)
	var z := 1.08883 * _lab_finv(fz)
	return Vector3(
			3.2404542 * x - 1.5371385 * y - 0.4985314 * z,
			-0.9692660 * x + 1.8760108 * y + 0.0415560 * z,
			0.0556434 * x - 0.2040259 * y + 1.0572252 * z)


static func _lab_finv(t: float) -> float:
	return t * t * t if t * t * t > 0.008856 else (t - 16.0 / 116.0) / 7.787


static func _encode(c: float) -> float:
	return c * 12.92 if c <= 0.0031308 else 1.055 * pow(c, 1.0 / 2.4) - 0.055


static func _luma(r: float, g: float, b: float) -> float:
	return 0.2126 * _linear(r) + 0.7152 * _linear(g) + 0.0722 * _linear(b)


static func _linear(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


static func feather(cells: Image, cancel: BuildCancel = null) -> Image:
	var side := CELLS + 2 * FEATHER_PAD
	var padded := Image.create(side, side, false, Image.FORMAT_RGBA8)
	padded.fill(Color(1.0, 1.0, 1.0, float(COLOR_ALPHA_BYTE) / 255.0))
	padded.blit_rect(cells, Rect2i(0, 0, CELLS, CELLS), Vector2i(FEATHER_PAD, FEATHER_PAD))
	padded.generate_mipmaps()
	if is_instance_valid(cancel) and cancel.is_stopped():
		return null
	var texels := side >> FEATHER_LEVEL
	var from := padded.get_mipmap_offset(FEATHER_LEVEL)
	var level := Image.create_from_data(texels, texels, false, Image.FORMAT_RGBA8, padded.get_data().slice(from, from + texels * texels * 4))
	if not is_instance_valid(cancel):
		level.resize(texels * 8, texels * 8, Image.INTERPOLATE_BILINEAR)
		return level
	# Keep a texel on each side so bilinear sampling agrees across strip edges.
	const STRIP := 24
	var result := Image.create(texels * 8, texels * 8, false, Image.FORMAT_RGBA8)
	for y in range(0, texels, STRIP):
		if cancel.is_stopped():
			return null
		var end := mini(y + STRIP, texels)
		var start := maxi(0, y - 1)
		var part := level.get_region(Rect2i(0, start, texels, mini(end + 1, texels) - start))
		part.resize(texels * 8, part.get_height() * 8, Image.INTERPOLATE_BILINEAR)
		result.blit_rect(part, Rect2i(0, (y - start) * 8, texels * 8, (end - y) * 8), Vector2i(0, y * 8))
	return result


static func bake_dir(id: String) -> String:
	return "res://assets/park/%s" % id


static func has_bake(id: String) -> bool:
	return FileAccess.file_exists(bake_dir(id) + "/bake.json")


static func has_region_bake(id: String) -> bool:
	return FileAccess.file_exists(bake_dir(id) + "/terrain3d_bake.json")


static func build_region_maps(id: String, map: RefCounted) -> Dictionary:
	var state := BuildState.new()
	state.map_id = id
	state.baked = has_bake(id)
	state.map = map
	state.berm_rows = PylonBite.BERM_ROWS
	state.draw_regions = true
	state.use_region_bake = false
	state.cancel = BuildCancel.new()
	_load_state(state)
	var built: Array = []
	for loc: Vector2i in REGIONS:
		built.append(_build_region_state(state, loc))
	return {"regions": built, "bite_masked": state.bite_masked}


# The ground itself can be stood on and asked for its height. The rock on it may still be coming.
func stands() -> bool:
	return phase == Phase.READY


func is_ready() -> bool:
	return stands() and (_skin == null or _skin.is_ready())


static func make_render(parent: Node, label: String, id := "", ahead := "") -> Node3D:
	var node: Node3D = ClassDB.instantiate("Terrain3D")
	node.name = label
	node.mesh_lods = MESH_LODS
	node.mesh_size = MESH_SIZE
	node.visible = false
	var material: Object = ClassDB.instantiate("Terrain3DMaterial")
	material.auto_shader = true
	# No endless flat plane past the last region. Real land stands there (far_land.gd).
	material.world_background = 0
	# Terrain3D rewrites its live shader even for a disabled override.
	# Attach the next floor's shader before the slot has any pipelines.
	if not ahead.is_empty() and not _generated_shader_code.is_empty():
		_prime_override(material, FLOOR_PATCHES.get(ahead, {}))
	# Setting a material also creates an empty in-memory asset list.
	# Terrain3D otherwise tries to reload that list from an empty path.
	node.free_editor_textures = false
	node.material = material
	parent.add_child(node)
	node.collision.mode = COLLISION_DISABLED
	node.region_size = REGION_SIZE
	node.vertex_spacing = VERTEX_SPACING
	material.set_shader_param("auto_base_texture", GROUND_STRATA_ID)
	material.set_shader_param("auto_overlay_texture", GROUND_FLOOR_ID)
	material.set_shader_param("auto_slope", 1.0)
	material.set_shader_param("auto_height_reduction", 0.0)
	material.set_shader_param("enable_projection", true)
	material.set_shader_param("projection_threshold", 0.87)
	material.set_shader_param("blend_sharpness", 0.35)
	dress_floor(node, id)
	return node


const FLOOR_PATCHES := ParkDefs.FLOOR_PATCHES
const SLICKROCK := preload("res://assets/park/spillway_slickrock.gdshaderinc")
const EROSION_TILE := preload("res://assets/park/spillway_erosion.png")
const PATCH_NOISE_PX := 256
const WORLD_PAINT := "res://assets/shaders/world_surface.gdshaderinc"
const SUN_FLOOR := "res://assets/shaders/sun_floor.gdshaderinc"
# The line of Terrain3D's own vertex() after which the floor stands where it is drawn.
const FLOOR_PLACED := "VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;"
const SUN_FLOOR_LINE := "\n\tif (IN_SHADOW_PASS) VERTEX.z -= sun_floor_drop(PROJECTION_MATRIX, INV_VIEW_MATRIX);"
# Terrain3D halves its cells another way than the solid ground, so on a steep bank it stands out of the stone laid on it.
# There the drawn ground goes back along the line of sight, by a share of its distance: it keeps its place on the screen
# and the stone lies before it. A share does it because a flat look is long as well. At a sharp lip it stands out by half
# a metre, so it goes back farther there, but only where the stone lies on every side: the last points hold the open ground.
const LINING_LINE := """
	if (!IN_SHADOW_PASS) {
		vec2 stone_at = (v_vertex.xz + 801.0) / 1602.0;
		vec2 stone_step = vec2(1.0 / 1602.0, 0.0);
		float stone_here = textureLod(lining_cover, stone_at, 0.0).r;
		float stone_round = min(min(textureLod(lining_cover, stone_at + stone_step.xy, 0.0).r, textureLod(lining_cover, stone_at - stone_step.xy, 0.0).r),
				min(textureLod(lining_cover, stone_at + stone_step.yx, 0.0).r, textureLod(lining_cover, stone_at - stone_step.yx, 0.0).r));
		VERTEX *= 1.0 + 0.12 * step(0.9, stone_here) + 0.23 * step(0.9, min(stone_here, stone_round));
	}"""
# What the drawn ground leaves out: where rock or a lining is drawn, and what stands between the lens and the ball.
const GROUND_CUTS_NEED := """#include "res://assets/shaders/chase_clearance.gdshaderinc"
global uniform float chase_pass;
#include "res://assets/shaders/rib_window.gdshaderinc"
uniform sampler2D cliff_mask : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D lining_cover : filter_linear, repeat_disable, hint_default_black;
"""
const GROUND_CUTS := """	// Steep rock is drawn by cliff_skin.gd, see CliffShape.Ground.mask().
	vec2 on_mask = (v_vertex.xz + 801.0) / 1602.0;
	if (textureLod(cliff_mask, on_mask, 0.0).r * 255.0 > 220.0) { discard; }
	// A lining lies here, see CliffSkin.linings(). It opens only before the ball, and there this ground stays whole under it.
	if (textureLod(lining_cover, on_mask, 0.0).r > 0.9 && (IN_SHADOW_PASS || !chase_may_open(VERTEX, VIEW_MATRIX))) { discard; }
	// Light and shadow fall on the ground where it is, not where LINING_LINE draws it: there it is in the shadow of the stone.
	if (textureLod(lining_cover, on_mask, 0.0).r > 0.0) { LIGHT_VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz; }
	float lies = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW_MATRIX[1].xyz));
	if (!IN_SHADOW_PASS && horde_sight_ball.w > 0.0) {
		vec3 ray_to_bank = v_vertex - CAMERA_POSITION_WORLD;
		vec3 ray_to_ball = horde_sight_ball.xyz - CAMERA_POSITION_WORLD;
		float bank_dist_sq = dot(ray_to_bank, ray_to_bank);
		if (dot(ray_to_bank, ray_to_ball) > bank_dist_sq) {
			vec3 area = cross(ray_to_bank, ray_to_ball);
			if (dot(area, area) < bank_dist_sq * horde_sight_ball.w * horde_sight_ball.w) { discard; }
		}
		// A lens on its way through the ground: what lies before the ball is gone before the lens gets there.
		float bank_share = dot(ray_to_bank, ray_to_ball) / max(dot(ray_to_ball, ray_to_ball), 0.01);
		if (chase_pass * (1.0 - smoothstep(0.75, 0.9, bank_share)) > fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))))) { discard; }
		if (lies < 0.7 && rib_open(VERTEX, VIEW_MATRIX, PROJECTION_MATRIX, SCREEN_UV, FRAGCOORD.xy)) { discard; }
	}
"""
# The squares that drawn_squares.gd draws.
const SQUARE_CUT_NEEDS := "uniform sampler2D drawn_squares : filter_nearest, repeat_disable, hint_default_black;\n"
const SQUARE_CUT := """	if (textureLod(drawn_squares, (v_vertex.xz + 800.0) / 1600.0, 0.0).r > 0.5) { discard; }
"""
# With contact shadows on, the engine runs the ground twice for each pixel, first only for its face and roughness. That run
# gets the plain ones, and the painted ones go to light(): see stone_light.gdshaderinc. The wet line at a weir's water keeps
# its gloss, and other ground that mirrors the sky tells its face and roughness by GROUND_MIRROR.
const GROUND_LIGHT := "#define STONE_BURLEY\n#define STONE_MIXED\n#include \"res://assets/shaders/stone_light.gdshaderinc\"\n"
const GROUND_ONCE := """
	vec3 plain_face = normalize(w_normal);
	float plain_rough = STONE_PLAIN_ROUGH;
#ifdef WORLD_WATER_MARKS
	plain_rough = mix(plain_rough, 0.32, water_marks(v_vertex).x);
#endif
#ifdef GROUND_MIRROR
	GROUND_MIRROR(plain_face, plain_rough);
#endif
	stone_face = normalize(mat3(VIEW_MATRIX) * plain_face);
	stone_lean = NORMAL - stone_face;
	stone_rougher = ROUGHNESS - plain_rough;
	stone_shine = 0.16 * SPECULAR * SPECULAR;
	NORMAL = stone_face;
	ROUGHNESS = plain_rough;
"""
# Terrain3D's own relief lies in NORMAL_MAP, which the engine lays on after fragment().
const GROUND_RELIEF := """
	vec3 relief = NORMAL_MAP * 2.0 - 1.0;
	relief.z = sqrt(max(0.0, 1.0 - dot(relief.xy, relief.xy)));
	NORMAL = normalize(mix(NORMAL, mat3(TANGENT, BINORMAL, NORMAL) * relief, NORMAL_MAP_DEPTH));
	NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	NORMAL_MAP_DEPTH = 0.0;
"""
const FAR_WALLS := '#include "res://assets/park/far_walls.gdshaderinc"'
# The names are those of the ground's own shader, which the paint is written for. Its color_map holds the wear of the
# wheels: a loose piece is unworn.
const LOOSE_GROUND := """shader_type spatial;
#include "%s"
#include "res://assets/shaders/sun_floor.gdshaderinc"
#define STONE_MIXED
#include "res://assets/shaders/stone_light.gdshaderinc"
varying vec3 v_vertex;
varying vec3 w_normal;
uniform sampler2D noise_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

void vertex() {
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_normal = MODEL_NORMAL_MATRIX * NORMAL;
	if (IN_SHADOW_PASS) {
		VERTEX -= inverse(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[2].xyz * sun_floor_drop(PROJECTION_MATRIX, INV_VIEW_MATRIX);
	}
}

void fragment() {
	vec4 color_map = vec4(1.0);
	// What is left out
%s
%s}
"""
const LOOSE_CUT := "	// What is left out\n"
static var _patch_noise: Texture2D
static var _generated_shader_code := ""
static var _override_shaders: Dictionary = {}
static var _stand_in: Shader
static var _loose_materials: Dictionary = {}
# By the shader of the loose ground that each is made from.
static var _square_shaders: Dictionary[Shader, Shader] = {}
static var _warm_textures: Dictionary = {}
static var _shared_shader_binds := 0


static func prewarm_stats() -> Dictionary:
	return {
		"override_shaders": _override_shaders.size(),
		"square_shaders": _square_shaders.size(),
		"warm_textures": _warm_textures.size(),
		"has_generated_code": not _generated_shader_code.is_empty(),
		"shared_shader_binds": _shared_shader_binds,
	}


static func patch_noise() -> Texture2D:
	if _patch_noise == null:
		var noise := FastNoiseLite.new()
		noise.seed = 1871
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012
		noise.fractal_octaves = 3
		var image := noise.get_seamless_image(PATCH_NOISE_PX, PATCH_NOISE_PX)
		image.generate_mipmaps()
		_patch_noise = ImageTexture.create_from_image(image)
	return _patch_noise


static func dress_rock(root: Node) -> void:
	MaterialSlots.row("ground").park_surface.dress(root)


static func dress_secret(root: Node) -> void:
	MaterialSlots.row("ground").park_surface.dress_secret(root)


# Everything a park's ground is painted with, before that park is begun.
static func dress_ahead(render: Node3D, id: String) -> void:
	dress_floor(render, id)
	var _look := _square_material(id)


# Every shader of this park's ground that is made from text: the drawn ground, loose pieces of it and the squares a mesh
# draws in its place. tools/code_materials.gd ships them.
static func ground_shaders(parent: Node, id: String) -> Array[Shader]:
	var shaders: Array[Shader] = []
	var render := make_render(parent, "Shipped", id)
	var material: Object = render.get(&"material")
	if material.get(&"shader_override_enabled"):
		shaders.append(material.get(&"shader_override"))
	render.free()
	for mat: ShaderMaterial in [loose_ground_material(id), _square_material(id)]:
		if mat != null and mat.shader != null and mat.shader.resource_path.is_empty():
			shaders.append(mat.shader)
	return shaders


static func dress_floor(render: Node3D, id: String) -> void:
	var row: Dictionary = FLOOR_PATCHES.get(id, {})
	var ground: Dictionary = row.get("ground", {})
	# The high decks use smaller clipmap rings under their separate ride meshes.
	# Restore the default when this render slot is reused in another park.
	var mesh_size := int(ground.get("mesh_size", MESH_SIZE))
	if render.mesh_size != mesh_size:
		render.mesh_size = mesh_size
	var material: Object = render.material
	var banks := _banks_of(row)
	var shader := _override_shader(material, banks, true) if banks != null else null
	var base: Dictionary = MaterialSlots.row("ground")
	var ids: Array = ground.get("maps", [base.textures.floor_map, base.textures.strata_map])
	if render.assets.get_texture_count() == 0 or render.assets.get_texture(0).name != ids[0] \
			or (not ground.is_empty() and not render.assets.get_texture(0).albedo_color.is_equal_approx(ground.tint)):
		var metres: Array = ground.get("metres", [GROUND_FLOOR_METRES, float(base.triplanar_scale)])
		LayeredTextures.hold(render.assets, looks_bytes(render.assets))
		# Terrain3D compiles its shader five times as it gets new looks. An empty one stands in until it has them.
		if shader != null:
			@warning_ignore("unsafe_property_access")
			material.shader_override = _stand_in_shader()
			@warning_ignore("unsafe_property_access")
			material.shader_override_enabled = true
		render.assets = ground_assets(ids, metres, ground)
	if shader != null:
		if material.shader_override != shader:
			material.shader_override = shader
		if not material.shader_override_enabled:
			material.shader_override_enabled = true
	elif material.shader_override_enabled:
		material.shader_override_enabled = false
	material.set_shader_param("enable_macro_variation", not row.is_empty())
	material.set_shader_param("macro_variation1", row.get("scour", Color.WHITE))
	material.set_shader_param("macro_variation2", row.get("stain", Color.WHITE))
	material.set_shader_param("noise1_scale", float(row.get("scour_scale", 0.04)))
	material.set_shader_param("noise2_scale", float(row.get("stain_scale", 0.076)))
	material.set_shader_param("macro_variation_slope", 0.25 if not row.is_empty() else 0.0)
	if shader != null:
		var mat_rid: RID = material.get_material_rid()
		var sh_rid: RID = shader.get_rid()
		if mat_rid.is_valid() and sh_rid.is_valid():
			RenderingServer.material_set_shader(mat_rid, sh_rid)
			_shared_shader_binds += 1
	material.set_shader_param("noise_texture", EROSION_TILE if banks != null else patch_noise())
	material.set_shader_param("cliff_mask", CliffSkin.mask(id) if banks != null and CliffSkin.has_bake(id) else null)
	material.set_shader_param("lining_cover", CliffSkin.linings(id) if banks != null else null)
	material.set_shader_param("drawn_squares", null)


static func _stand_in_shader() -> Shader:
	if _stand_in == null:
		_stand_in = Shader.new()
		_stand_in.code = "shader_type spatial;"
	return _stand_in


static func _override_shader(material: Object, banks: ShaderInclude, keep_enabled: bool) -> Shader:
	if _override_shaders.has(banks):
		return _override_shaders[banks]
	var shader: Shader
	if _generated_shader_code.is_empty():
		var was_enabled: bool = material.shader_override_enabled
		if not was_enabled:
			material.shader_override_enabled = true
		var generated: Shader = material.shader_override
		if generated != null:
			_generated_shader_code = generated.get_meta(&"generated", generated.code)
			shader = generated
		if not was_enabled and not keep_enabled:
			material.shader_override_enabled = false
	if shader == null:
		shader = Shader.new()
	var code := _generated_shader_code
	# A concave bank can rise between a legal lens position and the pod,
	# especially when looking up from below. Cut only rays through the
	# sphere, only before the closest approach. Keep its floor and shadow.
	code = code.insert(code.find("void vertex()"), GROUND_CUTS_NEED + SQUARE_CUT_NEEDS)
	var fragment := code.find("{", code.find("void fragment()"))
	code = code.insert(fragment + 1, "\n" + SQUARE_CUT + GROUND_CUTS)
	# A park whose wall a model draws names on the first line the include that draws its floor back behind it.
	if banks.code.begins_with("// Behind: "):
		var behind := banks.code.get_slice("\n", 0).trim_prefix("// Behind: ")
		var at_line := code.find("VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;")
		assert(at_line >= 0, "the floor shader no longer places its points as it did")
		code = code.insert(at_line, "v_vertex = behind_walls(v_vertex);\n\t")
		code = code.insert(code.find("void vertex()"), '#include "%s"\n' % behind)
	code = code.insert(code.find("void vertex()"), '#include "%s"\n' % _paint_of(banks))
	code = code.insert(code.find("void vertex()"), '#include "%s"\n' % SUN_FLOOR)
	var placed := code.find(FLOOR_PLACED)
	assert(placed >= 0, "Terrain3D no longer places its floor with that line")
	code = code.insert(placed + FLOOR_PLACED.length(), SUN_FLOOR_LINE + LINING_LINE)
	code = code.insert(code.find("void vertex()"), GROUND_LIGHT)
	shader.code = code.insert(code.rfind("}"), banks.code + GROUND_RELIEF + GROUND_ONCE)
	shader.set_meta(&"generated", _generated_shader_code)
	shader.set_meta(&"banks", banks)
	_override_shaders[banks] = shader
	return shader


static func prewarm_render(render: Node3D, id: String) -> void:
	if render == null or id.is_empty():
		return
	var row: Dictionary = FLOOR_PATCHES.get(id, {})
	var ground: Dictionary = row.get("ground", {})
	var base: Dictionary = MaterialSlots.row("ground")
	var ids: Array = ground.get("maps", [base.textures.floor_map, base.textures.strata_map])
	for tex_id in ids:
		var key := String(tex_id)
		if _warm_textures.has(key):
			continue
		var albedo: Texture2D = Palette.look_texture(key) if ground.is_empty() else load("res://assets/textures/pbr/nb3_%s_albedo.png" % key)
		var normal: Texture2D = Palette.look_normal(key)
		_warm_textures[key] = [albedo, normal]
	_prime_override(render.material, row)


static func _prime_override(material: Object, row: Dictionary) -> void:
	if material == null or material.shader_override_enabled:
		return
	var banks := _banks_of(row)
	if banks != null:
		var shader := _override_shader(material, banks, false)
		if material.shader_override != shader:
			material.shader_override = shader


static func ground_assets(ids: Array, metres: Array, ground: Dictionary) -> Object:
	var assets: Object = ClassDB.instantiate("Terrain3DAssets")
	for i in ids.size():
		var asset: Object = ClassDB.instantiate("Terrain3DTextureAsset")
		asset.name = ids[i]
		if ground.is_empty():
			asset.albedo_texture = Palette.look_texture(ids[i])
		else:
			asset.albedo_texture = load("res://assets/textures/pbr/nb3_%s_albedo.png" % ids[i])
			asset.albedo_color = ground.tint
		asset.normal_texture = Palette.look_normal(ids[i])
		asset.uv_scale = 2.0 / float(metres[i])
		assets.set_texture(i, asset)
	return assets


# What the two arrays of these ground looks take on the card: Terrain3D copies the pictures as they are.
# All have smaller copies, which an imported picture does not tell: its has_mipmaps() is always false (Godot 4.7.2).
static func looks_bytes(assets: Object) -> int:
	var bytes := 0
	for i in int(assets.get_texture_count()):
		var look: Object = assets.get_texture(i)
		for picture: Texture2D in [look.albedo_texture, look.normal_texture]:
			if is_instance_valid(picture):
				bytes += LayeredTextures.size_on_card(picture.get_width(), picture.get_height(), picture.get_format(), true)
	return bytes


# A render node that has made way for another and goes when LayeredTextures lets go of this.
class SetAside:
	extends RefCounted

	var _render: Node3D

	func _init(render: Node3D) -> void:
		_render = render

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and is_instance_valid(_render):
			_render.queue_free()


# The node to draw the next park with. Terrain3D frees the maps of a node as soon as it gets new ones, and freed soon
# after their upload they can crash the graphics driver (see LayeredTextures). So a node with young maps is set aside
# whole, and another takes its place. On a normal ride they are minutes old: it takes a death soon after the next park was built.
static func rested(render: Node3D, id: String) -> Node3D:
	if not render.has_meta(UPLOADED) or LayeredTextures.is_over(render.get_meta(UPLOADED)):
		return render
	var label := String(render.name)
	render.name = "SetAside"
	LayeredTextures.hold(SetAside.new(render), MAPS_BYTES + looks_bytes(render.assets))
	return make_render(render.get_parent(), label, id, id)


static func clear_render(render: Node3D) -> void:
	render.visible = false
	if render.data != null:
		# has_region() still uses the last uploaded map while removals are batched.
		for loc: Vector2i in render.data.get_region_locations().duplicate():
			render.data.remove_regionl(loc, false)


func start(id: String, map: RefCounted, threaded: bool, render: Node3D = null) -> void:
	if _cancel.is_stopped():
		_cancel = BuildCancel.new()
	_surface_slots = PackedByteArray()
	map_id = id
	_map = map
	terrain3d = render if draw_regions else null
	if terrain3d != null:
		dress_floor(render, id)
		if not RenderingServer.frame_pre_draw.is_connected(_align_on_cut):
			RenderingServer.frame_pre_draw.connect(_align_on_cut)
	baked = has_bake(id)
	name = "Ground"
	if terrain3d != null and CliffSkin.has_bake(id):
		hang_rock(id, threaded)
		var stones := Rubble.new()
		add_child(stones)
		stones.start(id, threaded, map != null and "park" in map and Rubble.has_stands(map.park))
	_regions.resize(REGION_COUNT)
	_collision_tiles.resize(COLLISION_PIECES)
	_build = _make_build_state()
	if threaded:
		phase = Phase.LOADING
		if _build.surface != null:
			_build.surface.ask(id)
		_read_when_scans_are_here(false)
		BuildBudget.mark_priority(1)
		set_process(true)
	else:
		_load_state(_build)
		_let_card_catch_up()
		_adopt_load(_build)
		_start_build(-1)
		_let_card_catch_up()
		finish()


# A ground built on the spot sends its scans and 48 MB of maps in one frame. Three pictures, as many as can be on their way
# at once, drawn and not shown, make the game wait until the card has taken in what came before.
func _let_card_catch_up() -> void:
	if terrain3d == null or AppShell.headless():
		return
	for picture in 3:
		RenderingServer.force_draw(false)


func _read_when_scans_are_here(block: bool) -> void:
	if _build.surface != null:
		if not block and not _build.surface.has_arrived():
			return
		_build.surface.receive()
	_task = WorkerThreadPool.add_task(_load_state.bind(_build), false, "park_terrain load %s" % map_id)


func _make_build_state() -> BuildState:
	var state := BuildState.new()
	state.map_id = map_id
	if terrain3d != null:
		state.surface = MaterialSlots.row("ground").park_surface.new()
	state.baked = baked
	state.map = _map
	state.berm_rows = berm_rows
	state.draw_regions = draw_regions
	state.use_region_bake = baked and draw_regions and _map != null and "park" in _map \
			and berm_rows == PylonBite.BERM_ROWS and has_region_bake(map_id)
	state.cancel = _cancel
	state.regions.resize(REGION_COUNT)
	state.collision_tiles.resize(COLLISION_PIECES)
	return state


func _adopt_load(state: BuildState) -> void:
	if state.surface != null:
		terrain3d.visibility_changed.connect(_show_surface)
		_show_surface()
	heights = state.heights
	heights_picture = ImageTexture.create_from_image(_heights_image())
	if _skin != null:
		_skin.set_solid(heights_picture)
	# Without the drawn ground there is nothing to cut them out of.
	if state.drawn_squares != null and terrain3d != null:
		_draw_squares(state.drawn_squares)
	if not state.cover.is_empty():
		var cover := RockCover.new()
		cover.hang(state.cover)
		add_child(cover)
		state.cover = {}
	holes = state.holes
	under = state.under
	bite_masked = state.bite_masked
	_apron = state.apron
	_apron_rows = state.apron_rows
	_hole_cells = state.hole_cells
	_tints = state.tints
	_sunk = state.sunk
	_open_sky = state.open_sky
	_surface_slots = state.surface_slots
	_deck = state.deck


func _draw_squares(own: DrawnSquares) -> void:
	var look := _square_material(map_id)
	var view := own.view(look) if look != null else null
	if view == null:
		return
	add_child(view)
	terrain3d.material.set_shader_param("drawn_squares", own.picture())


# Not zero at every point of the height map that lies under drawn rock or a lining.
static func covered_points(id: String) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(SIDE * SIDE)
	var rock := CliffSkin.mask_bytes(id)
	for k in rock.size():
		out[k] = int(rock[k] > 220)
	for k in CliffSkin.lined(id):
		out[k] = 1
	return out


func _show_surface() -> void:
	if terrain3d.is_visible_in_tree():
		_build.surface.activate()


func _adopt_build(state: BuildState) -> void:
	_regions = state.regions
	_collision_tiles = state.collision_tiles
	worker_pieces = state.worker_pieces


func _start_build(tasks: int) -> void:
	phase = Phase.BUILDING
	var workers := mini(2, tasks) if tasks > 0 else tasks
	_group = WorkerThreadPool.add_group_task(_build_piece_state.bind(_build), PIECES, workers, tasks < 0, "park_terrain build %s" % map_id)


# The game stands still behind a picture: this ground goes on building, and faster than beside a rolling ball.
func build_while_held() -> void:
	if phase == Phase.READY:
		return
	_map_gap = HELD_MAP_GAP_FRAMES
	_held = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	built.connect(func():
		_held = false
		process_mode = Node.PROCESS_MODE_INHERIT, CONNECT_ONE_SHOT)


func hang_rock(map_id: String, threaded: bool) -> CliffSkin:
	_skin = CliffSkin.new()
	add_child(_skin)
	_skin.hung.connect(rock_hung.emit)
	_skin.start(map_id, threaded)
	return _skin


func finish() -> void:
	while phase != Phase.IDLE and phase != Phase.READY:
		_pump(true)
	if _skin != null:
		_skin.finish()


func _ready() -> void:
	set_process(phase == Phase.LOADING or phase == Phase.BUILDING or phase == Phase.ATTACHING)


func has_active_workers() -> bool:
	return phase == Phase.LOADING or _group != -1 or _shape_group != -1 or _shape_space.is_valid()


# Terrain3D 1.0.2 recentres only on physics ticks. A camera can cut after the
# last tick of this frame. Notify the collision-disabled render node alone.
func _align_on_cut() -> void:
	if not is_instance_valid(terrain3d) or not terrain3d.is_visible_in_tree():
		return
	var camera := terrain3d.get_viewport().get_camera_3d()
	if camera == null:
		return
	if camera.get_instance_id() != _followed:
		_followed = camera.get_instance_id()
		terrain3d.set_camera(camera)
	var offset: Vector3 = camera.global_position - terrain3d.get_snapped_position()
	if maxf(absf(offset.x), absf(offset.z)) < terrain3d.mesh_size * VERTEX_SPACING * 0.5:
		return
	terrain3d.notification(NOTIFICATION_PHYSICS_PROCESS)


func stop_build() -> void:
	if _skin != null:
		_skin.set_process(false)
	if is_instance_valid(terrain3d) and terrain3d.visibility_changed.is_connected(_show_surface):
		terrain3d.visibility_changed.disconnect(_show_surface)
	if RenderingServer.frame_pre_draw.is_connected(_align_on_cut):
		RenderingServer.frame_pre_draw.disconnect(_align_on_cut)
	if RenderingServer.frame_post_draw.is_connected(_send_again):
		RenderingServer.frame_post_draw.disconnect(_send_again)
	_cancel.stop()
	set_process(false)
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _group != -1:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
	if _build != null and _build.surface != null:
		_build.surface.release()
	_end_shape_build()
	for holder_group in _holders:
		if holder_group is Array:
			for h in holder_group:
				if h != null:
					(h as Node).free()
		elif holder_group != null:
			(holder_group as Node).free()
	_holders.clear()
	if is_instance_valid(_open_body):
		_open_body.free()
	if phase != Phase.READY:
		phase = Phase.IDLE


func _exit_tree() -> void:
	stop_build()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		stop_build()


func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	if _last_frame_usec > 0:
		frame_usec_max = maxi(frame_usec_max, t0 - _last_frame_usec)
	_last_frame_usec = t0
	var was := phase
	var active_before := was == Phase.LOADING or was == Phase.BUILDING or was == Phase.ATTACHING
	if active_before:
		BuildBudget.mark_priority(1)
	_pump()
	var spent := Time.get_ticks_usec() - t0
	var active_after := phase == Phase.LOADING or phase == Phase.BUILDING or phase == Phase.ATTACHING
	if active_before or active_after:
		BuildBudget.record(spent)
		if active_after:
			BuildBudget.mark_priority(1)
	if spent > slowest_usec:
		slowest_usec = spent
		slowest_step = "%s region %d map %d tile %d" % [Phase.keys()[was], _next_region, _next_map, _next_tile]
	if phase == Phase.READY:
		_meter_frames -= 1
		if _meter_frames <= 0:
			_last_frame_usec = 0
			set_process(false)


func meter(frames: int) -> void:
	frame_usec_max = 0
	_last_frame_usec = 0
	_meter_frames = frames
	set_process(true)


func _pump(block := false) -> void:
	match phase:
		Phase.LOADING:
			if _task == -1:
				_read_when_scans_are_here(block)
			if _task != -1 and (block or WorkerThreadPool.is_task_completed(_task)):
				WorkerThreadPool.wait_for_task_completion(_task)
				_task = -1
				_adopt_load(_build)
				_start_build(-1 if block else build_tasks)
		Phase.BUILDING:
			if block or WorkerThreadPool.is_group_task_completed(_group):
				WorkerThreadPool.wait_for_group_task_completion(_group)
				_group = -1
				_adopt_build(_build)
				phase = Phase.ATTACHING
		Phase.ATTACHING:
			var until := Time.get_ticks_usec() + HELD_ATTACH_USEC
			_attach_step(-1 if block else Time.get_ticks_usec() + ATTACH_BUDGET_USEC)
			while _held and not block and phase == Phase.ATTACHING and not _shapes_on_their_way() and Time.get_ticks_usec() < until:
				_attach_step(Time.get_ticks_usec() + ATTACH_BUDGET_USEC)


static func hole_floor(hole_bytes: PackedByteArray, floors: PackedFloat32Array, x: float, z: float) -> float:
	if hole_bytes.is_empty():
		return NAN
	var i := clampi(int(floorf((x + HALF) / STEP)), 0, CELLS - 1)
	var j := clampi(int(floorf((z + HALF) / STEP)), 0, CELLS - 1)
	var k := j * CELLS + i
	return floors[k] if hole_bytes[k] == GroundSquares.HOLE else NAN


func _load() -> void:
	_build = _make_build_state()
	_load_state(_build)
	_adopt_load(_build)


static func _load_state(state: BuildState) -> void:
	if state.cancel.is_stopped():
		return
	if is_instance_valid(state.surface):
		var park: Dictionary = state.map.park if is_instance_valid(state.map) and typeof(state.map.get("park")) == TYPE_DICTIONARY else {}
		var tracks: Array = park.get("trace_rows", []).filter(func(row: Dictionary) -> bool: return String(row["kind"]) == "track").map(func(row: Dictionary) -> Array: return row["points"])
		state.surface.load_park(state.map_id, park.get("park_rows", []), tracks)
	var dir := bake_dir(state.map_id)
	if state.baked:
		state.heights = _read_zstd(dir + "/ground.bin", SIDE * SIDE * 4).to_float32_array()
		if state.cancel.is_stopped():
			return
		state.holes = GroundSquares.read(dir)
		var floors := FileAccess.get_file_as_bytes(dir + "/under.bin").to_float32_array()
		state.under.resize(CELLS * CELLS)
		state.hole_cells.clear()
		var k := state.holes.find(1)
		while k >= 0:
			state.under[k] = floors[state.hole_cells.size()]
			state.hole_cells.append(k)
			k = state.holes.find(1, k + 1)
		if state.draw_regions:
			state.drawn_squares = DrawnSquares.of(state.heights, state.holes, covered_points(state.map_id))
			if is_instance_valid(state.map) and state.map.has_method("sky_below"):
				var park: Dictionary = state.map.get("park")
				state.cover = RockCover.shape(state.heights, state.holes, park.get("sunk_rows", []), state.map.call("sky_below"))
		else:
			var surface := FileAccess.get_file_as_bytes(dir + "/surface.bin")
			if surface.size() == CELLS * CELLS:
				state.surface_slots = surface
			return
		if state.use_region_bake:
			var meta = JSON.parse_string(FileAccess.get_file_as_string(dir + "/terrain3d_bake.json"))
			if meta is Dictionary and String((meta as Dictionary).get("schema", "")) == "scrapkeep-terrain3d-bake/1" \
					and (meta.get("regions", []) as Array).size() == REGION_COUNT:
				state.region_meta = meta
				state.bite_masked = int(meta.get("bite_masked", 0))
				var surface := FileAccess.get_file_as_bytes(dir + "/surface.bin")
				if surface.size() == CELLS * CELLS:
					state.surface_slots = surface
				return
			state.use_region_bake = false
		state.apron = _read_zstd(dir + "/apron.bin", (APRON_SIDE * APRON_SIDE - (SIDE * 2 - 1) * (SIDE * 2 - 1)) * 4).to_float32_array()
		if state.cancel.is_stopped():
			return
		_load_tints_state(state, dir + "/surface.bin")
		state.apron_rows.resize(APRON_SIDE)
		var at := 0
		for j in APRON_SIDE:
			state.apron_rows[j] = at
			at += APRON_SIDE if absi(j - APRON_HALF) > int(HALF) else APRON_SIDE - (SIDE * 2 - 1)
	else:
		state.heights.resize(SIDE * SIDE)
		for j in SIDE:
			if state.cancel.is_stopped():
				return
			var z := -HALF + j * STEP
			for i in SIDE:
				state.heights[j * SIDE + i] = float(state.map.sample(-HALF + i * STEP, z)[0])
	if not state.cancel.is_stopped():
		_apply_bite_state(state)


# Presentation can read the baker's surface without changing gameplay materials.
func finish_at(point: Vector3, fallback: String) -> String:
	if _surface_slots.is_empty():
		return fallback
	var x := floori((point.x + HALF) / STEP)
	var z := floori((point.z + HALF) / STEP)
	if x < 0 or x >= CELLS or z < 0 or z >= CELLS:
		return fallback
	var slot := _surface_slots[z * CELLS + x]
	return ParkStamps.SURFACE_SLOTS[slot] if slot < ParkStamps.SURFACE_SLOTS.size() else fallback


static func _load_tints_state(state: BuildState, path: String) -> void:
	var surface := FileAccess.get_file_as_bytes(path)
	if surface.size() != CELLS * CELLS:
		return
	state.surface_slots = surface
	var lookup := PackedByteArray()
	for slot in 6:
		var c := slot_tint(slot, state.map_id)
		lookup.append_array(PackedByteArray([roundi(c.r * 255.0), roundi(c.g * 255.0), roundi(c.b * 255.0), COLOR_ALPHA_BYTE]))
	var pixels := PackedByteArray()
	pixels.resize(CELLS * CELLS * 4)
	pixels.fill(255)
	for k in surface.size():
		if (k & 8191) == 0 and state.cancel.is_stopped():
			return
		var slot := surface[k]
		pixels[k * 4 + 3] = COLOR_ALPHA_BYTE
		if slot >= SLOT_CONCRETE and slot <= SLOT_BASALT:
			var at := k * 4
			var from := slot * 4
			pixels[at] = lookup[from]
			pixels[at + 1] = lookup[from + 1]
			pixels[at + 2] = lookup[from + 2]
	var image := Image.create_from_data(CELLS, CELLS, false, Image.FORMAT_RGBA8, pixels)
	if state.cancel.is_stopped():
		return
	state.tints = feather(image, state.cancel if OS.get_thread_caller_id() != OS.get_main_thread_id() else null)
	if state.cancel.is_stopped():
		return
	if is_instance_valid(state.map) and typeof(state.map.get("park")) == TYPE_DICTIONARY:
		var patch: Dictionary = FLOOR_PATCHES.get(state.map_id, {})
		var ground_cfg: Dictionary = patch.get("ground", {})
		var wear := paint_wear(state.tints, (state.map.park.get("wear_rows", []) as Array) + (patch.get("aprons", []) as Array), state.cancel, bool(ground_cfg.get("cloth_load", false)))
		if bool(ground_cfg.get("cloth_load", false)):
			paint_cloth_load(state.tints, state.map.park.get("park_rows", []), state.cancel)
		if state.draw_regions and ground_cfg.get("deck_lanes", false):
			state.deck = wear
		for row: Dictionary in state.map.park.get("sunk_rows", []):
			state.sunk.append([Rect2i(int(row.rect[0]), int(row.rect[1]), int(row.rect[2]) + 1, int(row.rect[3]) + 1), row.drop_m])
		state.open_sky = state.map.sky_below()


static func paint_wear(tints: Image, rows: Array, cancel: BuildCancel = null, brighten := false) -> Dictionary:
	var origin := Vector2i.ONE * (int(HALF) + FEATHER_MARGIN)
	var size := tints.get_size()
	var strength := {}
	for row: Dictionary in rows:
		var line := PackedVector2Array()
		for p in row["points"]:
			line.append(Vector2(p[0], p[1]))
		var length := 0.0
		for i in range(1, line.size()):
			length += line[i - 1].distance_to(line[i])
		if length <= 0.0:
			continue
		var half_mean: float = float(row["width_m"]) * 0.5
		var plated: bool = row.get("plated", false)
		var ripple := 0.0 if plated else WEAR_RIPPLE
		var core := 0.8 if plated else WEAR_CORE
		var reach := half_mean * (1.0 + ripple)
		var fade := minf(2.0 * half_mean, length * 0.5)
		var base := 0.0
		for i in range(1, line.size()):
			var a := line[i - 1]
			var seg := line[i] - a
			var seg_len := seg.length()
			if seg_len <= 0.0:
				continue
			var lo := (Vector2(minf(a.x, line[i].x), minf(a.y, line[i].y)) - Vector2.ONE * reach).floor()
			var hi := (Vector2(maxf(a.x, line[i].x), maxf(a.y, line[i].y)) + Vector2.ONE * reach).ceil()
			for z in range(maxi(int(lo.y), -origin.y), mini(int(hi.y), size.y - 1 - origin.y) + 1):
				if is_instance_valid(cancel) and cancel.is_stopped():
					return {}
				for x in range(maxi(int(lo.x), -origin.x), mini(int(hi.x), size.x - 1 - origin.x) + 1):
					var at := Vector2(x, z)
					var along := clampf((at - a).dot(seg) / (seg_len * seg_len), 0.0, 1.0)
					var arc := base + along * seg_len
					var half := half_mean * (1.0 + ripple * sin(arc * WEAR_RIPPLE_PER_M))
					var edge := 1.0 - smoothstep(core, 1.0, at.distance_to(a + seg * along) / half)
					if edge <= 0.0:
						continue
					var depth := smoothstep(0.0, fade, minf(arc, length - arc))
					var pixel := Vector2i(x, z) + origin
					strength[pixel] = maxf(strength.get(pixel, 0.0), depth * edge)
			base += seg_len
	var count := 0
	for pixel: Vector2i in strength:
		if (count & 2047) == 0 and is_instance_valid(cancel) and cancel.is_stopped():
			return {}
		count += 1
		var amount := float(strength[pixel]) * WEAR_DARKEN
		var old_c := tints.get_pixelv(pixel)
		tints.set_pixelv(pixel, old_c.lerp(Color(1.0, 0.96, 0.88), float(strength[pixel]) * 0.45) if brighten else old_c.darkened(amount))
	return strength


# Darker sagging pools along canopy sides and subtle seams along the pull (zero extra draw calls).
static func paint_cloth_load(tints: Image, rows: Array, cancel: BuildCancel = null) -> void:
	var origin := Vector2i.ONE * (int(HALF) + FEATHER_MARGIN)
	var size := tints.get_size()
	var pool_tint := Color(0.30, 0.33, 0.46)
	var seam_tint := Color(0.36, 0.31, 0.27)
	for row: Dictionary in rows:
		if String(row.get("stamp", "")) != "canopy":
			continue
		var sz: Array = row.get("size", [0.0, 0.0, 0.0])
		if sz.size() < 3 or float(sz[0]) < 160.0:
			continue
		var f := ParkStamps.frame(row)
		var box := ParkStamps.bounds(f)
		var half_w := maxf(float(sz[2]) * 0.5, 1.0)
		var x0 := maxi(0, int(floor(float(box[0]))) + origin.x)
		var x1 := mini(size.x - 1, int(ceil(float(box[2]))) + origin.x)
		var z0 := maxi(0, int(floor(float(box[1]))) + origin.y)
		var z1 := mini(size.y - 1, int(ceil(float(box[3]))) + origin.y)
		for z in range(z0, z1 + 1):
			if (z & 15) == 0 and is_instance_valid(cancel) and cancel.is_stopped():
				return
			var wz := float(z - origin.y)
			for x in range(x0, x1 + 1):
				var wx := float(x - origin.x)
				var loc := ParkStamps.local(f, wx, wz)
				if absf(loc.x) > 0.5 or absf(loc.y) > 0.5:
					continue
				var across_m := loc.y * float(sz[2])
				var t_side := clampf(absf(across_m) / half_w, 0.0, 1.0)
				# Bright center lane; darker indigo-slate sagging pools toward the edges.
				var pool := smoothstep(0.14, 0.92, t_side)
				pool = pool * pool * 0.34
				# Subtle tension seams running along the pull every 16 m across width.
				var seam_d := absf(fposmod(across_m + 8.0, 16.0) - 8.0)
				var seam := (1.0 - smoothstep(0.0, 0.9, seam_d)) * 0.14
				if pool <= 0.001 and seam <= 0.001:
					continue
				var c := tints.get_pixel(x, z)
				if pool > 0.001:
					c = c.lerp(pool_tint, pool)
				if seam > 0.001:
					c = c.lerp(seam_tint, seam)
				tints.set_pixel(x, z, c)


static func _normal_y_state(heights_buf: PackedFloat32Array, i: int, j: int) -> float:
	var idx := j * SIDE + i
	var dx := heights_buf[idx - (1 if i > 0 else 0)] - heights_buf[idx + (1 if i < SIDE - 1 else 0)]
	var dz := heights_buf[idx - (SIDE if j > 0 else 0)] - heights_buf[idx + (SIDE if j < SIDE - 1 else 0)]
	return 2.0 * STEP / sqrt(dx * dx + 4.0 * STEP * STEP + dz * dz)


static func _berm_mask_state(state: BuildState) -> PackedByteArray:
	state.bite_masked = 0
	var ids: Array = state.berm_rows.get(state.map_id, [])
	if ids.is_empty():
		return PackedByteArray()
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % state.map_id))
	var mask := PackedByteArray()
	if not data is Dictionary:
		return mask
	mask.resize(SIDE * SIDE)
	for row: Dictionary in data.get("park_rows", []):
		if not ids.has(String(row["id"])):
			continue
		var f := ParkStamps.frame(row)
		var box := PackedFloat64Array(ParkStamps.bounds(f))
		var pad := PylonBite.BERM_PAD_M
		var reach := pad * sqrt(2.0)
		var i0 := maxi(floori((box[0] - reach + HALF) / STEP), 0)
		var i1 := mini(ceili((box[2] + reach + HALF) / STEP), SIDE - 1)
		var j0 := maxi(floori((box[1] - reach + HALF) / STEP), 0)
		var j1 := mini(ceili((box[3] + reach + HALF) / STEP), SIDE - 1)
		var rel_x: float = float(f["length"]) * 0.5 + pad
		var rel_z: float = float(f["width"]) * 0.5 + pad
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var d: Vector2 = Vector2(-HALF + i * STEP, -HALF + j * STEP) - (f["at"] as Vector2)
				if absf(d.dot(f["along"])) <= rel_x and absf(d.dot(f["across"])) <= rel_z and mask[j * SIDE + i] == 0:
					mask[j * SIDE + i] = 1
					state.bite_masked += 1
	return mask


static func _mark_state(state: BuildState, i: int, j: int, dx: float, dz: float, weights: PackedFloat32Array, ny: PackedFloat32Array, flagged: PackedByteArray, cells: PackedInt32Array) -> void:
	if not state.bite_mask.is_empty() and state.bite_mask[j * SIDE + i] == 1:
		return
	var y := 2.0 * STEP / sqrt(dx * dx + 4.0 * STEP * STEP + dz * dz)
	ny[j * SIDE + i] = y
	weights[j * SIDE + i] = PylonBite.weight(y)
	for cj in range(maxi(j - 1, 0), mini(j, CELLS - 1) + 1):
		for ci in range(maxi(i - 1, 0), mini(i, CELLS - 1) + 1):
			var k := cj * CELLS + ci
			if flagged[k] == 0:
				flagged[k] = 1
				cells.append(k)


static func _apply_bite_state(state: BuildState) -> void:
	state.bite_mask = _berm_mask_state(state)
	var weights := PackedFloat32Array()
	var ny := PackedFloat32Array()
	weights.resize(SIDE * SIDE)
	ny.resize(SIDE * SIDE)
	var flagged := PackedByteArray()
	flagged.resize(CELLS * CELLS)
	var cells := PackedInt32Array()
	var h := state.heights
	for j in SIDE:
		if state.cancel.is_stopped():
			return
		var up := SIDE if j > 0 else 0
		var down := SIDE if j < SIDE - 1 else 0
		var row := j * SIDE
		for i in range(1, SIDE - 1):
			var idx := row + i
			var dx := h[idx - 1] - h[idx + 1]
			var dz := h[idx - up] - h[idx + down]
			if dx * dx + dz * dz > BITE_G2:
				_mark_state(state, i, j, dx, dz, weights, ny, flagged, cells)
		for i: int in [0, SIDE - 1]:
			var idx := row + i
			var dx := h[idx - (1 if i > 0 else 0)] - h[idx + (1 if i < SIDE - 1 else 0)]
			var dz := h[idx - up] - h[idx + down]
			if dx * dx + dz * dz > BITE_G2:
				_mark_state(state, i, j, dx, dz, weights, ny, flagged, cells)
	state.bite_mask = PackedByteArray()
	if cells.is_empty():
		return
	var pixels := PackedByteArray()
	if is_instance_valid(state.tints):
		pixels = state.tints.get_data()
	else:
		pixels.resize((CELLS * 2 + 2 * FEATHER_MARGIN) * (CELLS * 2 + 2 * FEATHER_MARGIN) * 4)
		pixels.fill(255)
		for p in range(3, pixels.size(), 4):
			if (p & 32767) == 3 and state.cancel.is_stopped():
				return
			pixels[p] = COLOR_ALPHA_BYTE
	var row_px := CELLS * 2 + 2 * FEATHER_MARGIN
	for index in cells.size():
		if (index & 255) == 0 and state.cancel.is_stopped():
			return
		var k := cells[index]
		var j := floori(float(k) / CELLS)
		var i := k - j * CELLS
		var a := j * SIDE + i
		var b := a + 1
		var c := a + SIDE
		var ya := ny[a] if weights[a] > 0.0 else _normal_y_state(h, i, j)
		var yb := ny[b] if weights[b] > 0.0 else _normal_y_state(h, i + 1, j)
		var yc := ny[c] if weights[c] > 0.0 else _normal_y_state(h, i, j + 1)
		for q in 4:
			var w := 0.0
			var y := 0.0
			match q:
				0:
					w = weights[a]
					y = ya
				1:
					w = (weights[a] + weights[b]) * 0.5
					y = (ya + yb) * 0.5
				2:
					w = (weights[a] + weights[c]) * 0.5
					y = (ya + yc) * 0.5
				3:
					w = (weights[b] + weights[c]) * 0.5
					y = (yb + yc) * 0.5
			var at := ((2 * j + (q >> 1) + FEATHER_MARGIN) * row_px + 2 * i + (q & 1) + FEATHER_MARGIN) * 4
			var m := bite_multiplier(Color(pixels[at] / 255.0, pixels[at + 1] / 255.0, pixels[at + 2] / 255.0), y, w)
			pixels[at] = roundi(m.r * 255.0)
			pixels[at + 1] = roundi(m.g * 255.0)
			pixels[at + 2] = roundi(m.b * 255.0)
			pixels[at + 3] = COLOR_ALPHA_BYTE
	state.tints = Image.create_from_data(row_px, row_px, false, Image.FORMAT_RGBA8, pixels)


static func _read_zstd(path: String, size: int) -> PackedByteArray:
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if not is_instance_valid(file):
		push_error("park_terrain: cannot read %s" % path)
		return PackedByteArray()
	var bytes := file.get_buffer(size)
	file.close()
	return bytes


class CollisionTile:
	var map_width: int
	var map_depth: int
	var map_data: PackedFloat32Array
	var position: Vector3
	var bounds: AABB
	var collar: PackedVector3Array
	var collar_bounds: AABB

	func _init(w: int, d: int, data: PackedFloat32Array, pos: Vector3, local_bounds: AABB, rim := PackedVector3Array()) -> void:
		map_width = w
		map_depth = d
		map_data = data
		position = pos
		bounds = local_bounds
		collar = rim
		collar_bounds = ShapeBounds.vertices(rim) if not rim.is_empty() else AABB()


static func _build_piece_state(p: int, state: BuildState) -> void:
	if state.cancel.is_stopped():
		return
	if p < REGION_COUNT:
		if state.draw_regions:
			state.regions[p] = _load_region_bake(state, p) if state.use_region_bake else _build_region_state(state, REGIONS[p])
	else:
		var index := p - REGION_COUNT
		state.collision_tiles[index] = _build_heightmap_tile_state(state, posmod(index, TILES_PER_SIDE), floori(float(index) / TILES_PER_SIDE))
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		state.lock.lock()
		state.worker_pieces += 1
		state.lock.unlock()


func _build_region(location: Vector2i) -> Array:
	var state := _build if _build != null else _make_build_state()
	state.heights = heights
	state.apron = _apron
	state.apron_rows = _apron_rows
	state.hole_cells = _hole_cells
	state.tints = _tints
	state.sunk = _sunk
	state.open_sky = _open_sky
	state.deck = _deck
	return _build_region_state(state, location)


static func _load_region_bake(state: BuildState, p: int) -> Array:
	var dir := bake_dir(state.map_id)
	var row: Dictionary = (state.region_meta["regions"] as Array)[p]
	var loc_arr: Array = row["location"]
	var loc := Vector2i(int(loc_arr[0]), int(loc_arr[1]))
	var range_arr: Array = row["height_range"]
	var map_bytes := REGION_SIZE * REGION_SIZE * 4
	var h_bytes := _read_zstd(dir + "/" + String(row["height"]), map_bytes)
	if state.cancel.is_stopped():
		return []
	var c_name := String(row.get("control", ""))
	var c_bytes: PackedByteArray
	if c_name.is_empty():
		var control := PackedInt32Array()
		control.resize(REGION_SIZE * REGION_SIZE)
		control.fill(AUTO_BIT)
		c_bytes = control.to_byte_array()
	else:
		c_bytes = _read_zstd(dir + "/" + c_name, map_bytes)
	if state.cancel.is_stopped():
		return []
	var color_bytes := int(state.region_meta.get("color_bytes", REGION_SIZE * REGION_SIZE * 4))
	var col_bytes := _read_zstd(dir + "/" + String(row["color"]), color_bytes)
	var has_mips := color_bytes > REGION_SIZE * REGION_SIZE * 4
	var col_img := Image.create_from_data(REGION_SIZE, REGION_SIZE, has_mips, Image.FORMAT_RGBA8, col_bytes)
	if not has_mips:
		col_img.generate_mipmaps()
	return [
		loc,
		Image.create_from_data(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF, h_bytes),
		Image.create_from_data(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF, c_bytes),
		col_img,
		Vector2(float(range_arr[0]), float(range_arr[1])),
	]


static func _build_region_state(state: BuildState, location: Vector2i) -> Array:
	var x0 := location.x * REGION_SIZE
	var z0 := location.y * REGION_SIZE
	var h := state.heights
	var data := PackedFloat32Array()
	data.resize(REGION_SIZE * REGION_SIZE)
	var inner := int(HALF)
	var low := INF
	var high := -INF
	for row in REGION_SIZE:
		if state.cancel.is_stopped():
			return []
		var z := z0 + row
		var base := row * REGION_SIZE
		var z_in := absi(z) <= inner
		var gz := z + inner
		var j := gz >> 1
		var odd_z := (gz & 1) == 1
		for col in REGION_SIZE:
			var x := x0 + col
			var v := 0.0
			if z_in and absi(x) <= inner:
				var gx := x + inner
				var i := gx >> 1
				var a := j * SIDE + i
				if (gx & 1) == 0:
					v = h[a] if not odd_z else (h[a] + h[a + SIDE]) * 0.5
				else:
					v = (h[a] + h[a + 1]) * 0.5 if not odd_z else (h[a + 1] + h[a + SIDE]) * 0.5
			else:
				v = _outside_state(state, x, z)
			data[base + col] = v
			if v < low:
				low = v
			if v > high:
				high = v
	low = minf(low, sink_drawn(data, x0, z0, state.sunk))
	if state.open_sky > -INF:
		low = minf(low, sink_under(data, state.open_sky))
	var control := PackedInt32Array()
	control.resize(REGION_SIZE * REGION_SIZE)
	if state.deck.is_empty():
		control.fill(AUTO_BIT)
	else:
		var blend: int = Terrain3DUtil.enc_base(GROUND_STRATA_ID) | Terrain3DUtil.enc_overlay(GROUND_FLOOR_ID)
		control.fill(blend)
		var rect := Rect2i(x0 + inner + FEATHER_MARGIN, z0 + inner + FEATHER_MARGIN, REGION_SIZE, REGION_SIZE)
		for pixel: Vector2i in state.deck:
			if rect.has_point(pixel):
				var local := pixel - rect.position
				control[local.y * REGION_SIZE + local.x] = blend | Terrain3DUtil.enc_blend(roundi(float(state.deck[pixel]) * 255.0))
	for k in state.hole_cells:
		var row := floori(float(k) / CELLS)
		var px := -inner + 2 * (k - row * CELLS) - x0
		var pz := -inner + 2 * row - z0
		for dz in 2:
			for dx in 2:
				var cx := px + dx
				var cz := pz + dz
				if cx >= 0 and cx < REGION_SIZE and cz >= 0 and cz < REGION_SIZE:
					control[cz * REGION_SIZE + cx] = AUTO_BIT | HOLE_BIT
	return [location, Image.create_from_data(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF, data.to_byte_array()),
		Image.create_from_data(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF, control.to_byte_array()),
		color_map(state.tints, -inner - FEATHER_MARGIN - x0, -inner - FEATHER_MARGIN - z0), Vector2(low, high)]


# Far terrain rings skip vertices, so the drawn ground bridges a concave floor and shows through the thin skin laid on it.
# A sunk row lowers the drawn ground under such a skin. Heights that the game reads and the ball rolls on stay as baked.
static func sink_drawn(data: PackedFloat32Array, x0: int, z0: int, sunk: Array) -> float:
	var low := INF
	for spot: Array in sunk:
		var rect := Rect2i((spot[0] as Rect2i).position - Vector2i(x0, z0), (spot[0] as Rect2i).size) \
			.intersection(Rect2i(0, 0, REGION_SIZE, REGION_SIZE))
		for z in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				data[z * REGION_SIZE + x] -= float(spot[1])
				low = minf(low, data[z * REGION_SIZE + x])
	return low


# Land under a park's net is sky (stage_map.gd sky_below()), so no plain is drawn there: from the net on down, the walls of
# the decks go on into the cloud, and land at 0 m lies at SKY_FLOOR_Y, below all of it.
static func sink_under(data: PackedFloat32Array, net: float) -> float:
	var low := INF
	var steep := (net - SKY_FLOOR_Y) / net
	for i in data.size():
		if data[i] < net:
			data[i] = net - (net - data[i]) * steep
			low = minf(low, data[i])
	return low


static func color_map(tints: Image = null, x := 0, z := 0) -> Image:
	if not is_instance_valid(tints):
		var white := Image.create_empty(REGION_SIZE, REGION_SIZE, true, Image.FORMAT_RGBA8)
		white.fill(Color(1.0, 1.0, 1.0, float(COLOR_ALPHA_BYTE) / 255.0))
		return white
	var color := Image.create_empty(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RGBA8)
	color.fill(Color(1.0, 1.0, 1.0, float(COLOR_ALPHA_BYTE) / 255.0))
	color.blit_rect(tints, Rect2i(Vector2i.ZERO, tints.get_size()), Vector2i(x, z))
	color.generate_mipmaps()
	return color


static func _make_region(maps: Array) -> Object:
	if not ThreadGuard.main_only("park_terrain region"):
		return null
	var region: Object = ClassDB.instantiate("Terrain3DRegion")
	region.set_region_size(REGION_SIZE)
	region.set_vertex_spacing(VERTEX_SPACING)
	region.set_location(maps[0])
	if maps.size() > 4:
		var data: Dictionary = region.get_data()
		data["height_map"] = maps[1]
		data["control_map"] = maps[2]
		data["color_map"] = maps[3]
		data["height_range"] = maps[4]
		data["modified"] = true
		region.set_data(data)
		return region
	region.set_height_map(maps[1])
	region.set_control_map(maps[2])
	if maps.size() > 3:
		region.set_color_map(maps[3])
	return region


static func _outside_state(state: BuildState, x: int, z: int) -> float:
	if state.apron.is_empty():
		var cx := clampf(float(x), -HALF, HALF)
		var cz := clampf(float(z), -HALF, HALF)
		var i := clampi(int((cx + HALF) / STEP), 0, CELLS)
		var j := clampi(int((cz + HALF) / STEP), 0, CELLS)
		return state.heights[j * SIDE + i]
	var ja := z + APRON_HALF
	var ia := x + APRON_HALF
	var start := state.apron_rows[ja]
	if absi(z) > int(HALF):
		return state.apron[start + ia]
	var left := APRON_HALF - int(HALF)
	return state.apron[start + ia] if ia < left else state.apron[start + left + ia - (APRON_HALF + int(HALF) + 1)]


# The squares of this tile that are split along the other diagonal. A height map splits every square the same way, so on
# a bank that runs across that diagonal single triangles stand out of its foot like teeth. These squares leave the
# height map and go into the mesh that also closes the rim of a hole.
static func _turned_in(state: BuildState, i0: int, j0: int) -> Array[int]:
	var out: Array[int] = []
	for cj in range(j0, j0 + TILE_CELLS):
		var row := cj * CELLS
		var k := state.holes.find(GroundSquares.TURNED, row + i0)
		while k >= 0 and k < row + i0 + TILE_CELLS:
			out.append(k)
			k = state.holes.find(GroundSquares.TURNED, k + 1)
	return out


static func _build_heightmap_tile_state(state: BuildState, tx: int, ty: int) -> CollisionTile:
	var i0 := tx * TILE_CELLS
	var j0 := ty * TILE_CELLS
	var h := state.heights
	var data := PackedFloat32Array()
	data.resize(TILE_SIDE * TILE_SIDE)
	var lo := INF
	var hi := -INF
	for lj in TILE_SIDE:
		if (lj & 15) == 0 and state.cancel.is_stopped():
			return null
		var src := (j0 + lj) * SIDE + i0
		var dst := lj * TILE_SIDE
		for li in TILE_SIDE:
			var v := h[src + li]
			data[dst + li] = v
			if v < lo:
				lo = v
			if v > hi:
				hi = v
	if lo > hi:
		lo = 0.0
		hi = 0.0
	var collar := PackedVector3Array()
	var tile_holes: Array[int] = _turned_in(state, i0, j0)
	if not state.hole_cells.is_empty() or not tile_holes.is_empty():
		for hc in state.hole_cells:
			var cj := floori(float(hc) / CELLS)
			var ci := hc - cj * CELLS
			if ci >= i0 and ci < i0 + TILE_CELLS and cj >= j0 and cj < j0 + TILE_CELLS:
				tile_holes.append(hc)
		if not tile_holes.is_empty():
			var nan_v := PackedByteArray()
			nan_v.resize(TILE_SIDE * TILE_SIDE)
			var touched := {}
			for hc in tile_holes:
				var cj := floori(float(hc) / CELLS)
				var ci := hc - cj * CELLS
				var li := ci - i0
				var lj := cj - j0
				var v0 := lj * TILE_SIDE + li
				nan_v[v0] = 1
				nan_v[v0 + 1] = 1
				nan_v[v0 + TILE_SIDE] = 1
				nan_v[v0 + TILE_SIDE + 1] = 1
				data[v0] = NAN
				data[v0 + 1] = NAN
				data[v0 + TILE_SIDE] = NAN
				data[v0 + TILE_SIDE + 1] = NAN
				for dj in range(-1, 2):
					var nj := cj + dj
					if nj < j0 or nj >= j0 + TILE_CELLS:
						continue
					for di in range(-1, 2):
						var ni := ci + di
						if ni >= i0 and ni < i0 + TILE_CELLS and state.holes[nj * CELLS + ni] != GroundSquares.HOLE:
							touched[nj * CELLS + ni] = true
			for tc: int in touched:
				var cj := floori(float(tc) / CELLS)
				var ci := tc - cj * CELLS
				var li := ci - i0
				var lj := cj - j0
				var v0 := lj * TILE_SIDE + li
				if nan_v[v0] == 0 and nan_v[v0 + 1] == 0 and nan_v[v0 + TILE_SIDE] == 0 and nan_v[v0 + TILE_SIDE + 1] == 0:
					continue
				var a := cj * SIDE + ci
				var x := -HALF + ci * STEP
				var z := -HALF + cj * STEP
				var va := Vector3(x, h[a], z)
				var vb := Vector3(x + STEP, h[a + 1], z)
				var vc := Vector3(x, h[a + SIDE], z + STEP)
				var vd := Vector3(x + STEP, h[a + SIDE + 1], z + STEP)
				if state.holes[tc] == GroundSquares.TURNED:
					collar.append_array([va, vb, vd, va, vd, vc])
				else:
					collar.append_array([va, vb, vc, vb, vd, vc])
	var cx := -HALF + (float(tx) + 0.5) * TILE_M
	var cz := -HALF + (float(ty) + 0.5) * TILE_M
	var span := float(TILE_CELLS)
	var local_bounds := AABB(Vector3(-span * 0.5, lo, -span * 0.5), Vector3(span, maxf(hi - lo, 0.001), span))
	return CollisionTile.new(TILE_SIDE, TILE_SIDE, data, Vector3(cx, 0.0, cz), local_bounds, collar)


func _attach_step(deadline: int) -> void:
	if _tiles_root == null:
		_deck.clear()
		_tiles_root = Node3D.new()
		_tiles_root.name = "Tiles"
		add_child(_tiles_root)
		if terrain3d == null or terrain3d.data == null:
			if draw_regions:
				push_warning("park_terrain: %s has no Terrain3D render node; collider only" % map_id)
			terrain3d = null
			_regions.fill(null)
			_next_region = REGION_COUNT
			_next_map = MAP_TYPES.size()
		if deadline >= 0:
			return
	if _next_region < _regions.size():
		var region: Object = _make_region(_regions[_next_region])
		region.sanitize_maps()
		if region.get_location() in terrain3d.data.get_region_locations():
			terrain3d.data.remove_regionl(region.get_location(), false)
		terrain3d.data.add_region(region, false)
		_regions[_next_region] = null
		_next_region += 1
		if deadline >= 0:
			return
	if _next_region < _regions.size():
		return
	if _next_map < MAP_TYPES.size():
		if deadline >= 0 and _map_wait < _map_gap:
			_map_wait += 1
			_shapes_ahead(deadline)
			return
		_map_wait = 0
		_rushed = _rushed or deadline < 0
		_next_map = renew_map(terrain3d.data, _next_map)
		terrain3d.set_meta(UPLOADED, LayeredTextures.now())
		if deadline >= 0:
			return
	if _next_map < MAP_TYPES.size():
		return
	if deadline >= 0 and not _shapes_ahead(deadline):
		return
	_end_shape_build()
	var added := 0
	while _next_tile < COLLISION_PIECES:
		var now := Time.get_ticks_usec()
		if deadline >= 0 and not tile_fits(added, now, deadline, _tile_usec):
			return
		_add_tile(_next_tile)
		_tile_usec = Time.get_ticks_usec() - now
		_collision_tiles[_next_tile] = null
		_next_tile += 1
		added += 1
	if added > 0 and deadline >= 0:
		return
	phase = Phase.READY
	set_process(false)
	if _build != null and is_instance_valid(_build.surface):
		_build.surface.call(&"send_again")
	if _rushed and terrain3d != null and not RenderingServer.frame_post_draw.is_connected(_send_again):
		_map_wait = 0
		var _linked := RenderingServer.frame_post_draw.connect(_send_again)
	built.emit()


# What was rushed goes out once more, a piece every MAP_GAP_FRAMES pictures. Where Godot 4.7.2 gives up waiting for the
# card, it writes over what was still on its way, and that ground or its rock colours would be gone for the whole run.
func _send_again() -> void:
	_map_wait += 1
	if _map_wait < MAP_GAP_FRAMES:
		return
	_map_wait = 0
	if _next_again < MAP_TYPES.size() and is_instance_valid(terrain3d):
		refill_map(terrain3d.get(&"data"), _next_again)
		_next_again += 1
		return
	RenderingServer.frame_post_draw.disconnect(_send_again)
	if heights_picture != null:
		heights_picture.update(_heights_image())
	if _build != null and is_instance_valid(_build.surface):
		_build.surface.call(&"send_again")


func _heights_image() -> Image:
	return Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())


# Writes one ground map into the array the card already has. No array is made or freed, unlike in renew_map.
static func refill_map(data: Object, at: int) -> void:
	var regions: Array = data.call(&"get_regions_active")
	for region: Object in regions:
		region.call(&"set_edited", true)
	data.call(&"update_maps", MAP_TYPES[at], false, false)
	for region: Object in regions:
		region.call(&"set_edited", false)


# Uploads one ground map, in the order of MAP_TYPES, and returns which comes next.
# A Terrain3D without any maps makes all three at the first call. Asked for the next ones, it would throw away
# two that the card has only just been given. Freeing an array that soon can crash the graphics driver (Godot 4.7.2).
static func renew_map(data: Object, at: int) -> int:
	var makes_all: bool = not data.get_height_maps_rid().is_valid()
	data.update_maps(MAP_TYPES[at], true, false)
	return MAP_TYPES.size() if makes_all else at + 1


static func tile_fits(added: int, now: int, deadline: int, last_usec: int) -> bool:
	return added < TILES_PER_FRAME and now <= deadline and (added == 0 or now + last_usec <= deadline)


func _shapes_on_their_way() -> bool:
	return _shape_group != -1 and not WorkerThreadPool.is_group_task_completed(_shape_group)


func _shapes_ahead(deadline: int) -> bool:
	if _next_shape < COLLISION_PIECES:
		if _holders.is_empty():
			_holders.resize(COLLISION_PIECES)
			_shape_rids.clear()
		var made := 0
		var last := 0
		var end := mini(deadline, Time.get_ticks_usec() + SHAPE_BUDGET_USEC)
		while _next_shape < COLLISION_PIECES:
			var now := Time.get_ticks_usec()
			if not tile_fits(made, now, end, last):
				return false
			var group := _holder(_collision_tiles[_next_shape])
			_holders[_next_shape] = group
			for h: CollisionShape3D in group:
				if h.shape != null:
					_shape_rids.append(h.shape.get_rid())
			last = Time.get_ticks_usec() - now
			_next_shape += 1
			made += 1
		if not _shape_rids.is_empty():
			_shape_space = PhysicsServer3D.space_create()
			_shape_state = PhysicsServer3D.space_get_direct_state(_shape_space)
			_shape_group = WorkerThreadPool.add_group_task(_build_shape.bind(_shape_state, _shape_rids, _cancel), _shape_rids.size(), mini(SHAPE_TASKS, build_tasks), false, "park_terrain shapes %s" % map_id)
		return false
	return _shape_group == -1 or WorkerThreadPool.is_group_task_completed(_shape_group)


# Static worker: Godot debug builds forbid free() on a node mid-call ("Attempted to free a locked object"), which hangs if freed mid-build.
static func _build_shape(i: int, state: PhysicsDirectSpaceState3D, rids: Array[RID], cancel: BuildCancel) -> void:
	if cancel.is_stopped() or not rids[i].is_valid():
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape_rid = rids[i]
	state.intersect_shape(query, 1)


func _end_shape_build() -> void:
	if _shape_group != -1:
		WorkerThreadPool.wait_for_group_task_completion(_shape_group)
		_shape_group = -1
	if _shape_space.is_valid():
		_shape_state = null
		PhysicsServer3D.free_rid(_shape_space)
		_shape_space = RID()


static func _holder(tile: CollisionTile) -> Array[CollisionShape3D]:
	var out: Array[CollisionShape3D] = []
	var shape := HeightMapShape3D.new()
	shape.map_width = tile.map_width
	shape.map_depth = tile.map_depth
	shape.map_data = tile.map_data
	var holder := CollisionShape3D.new()
	# Assign shape before Jolt prebuild: Godot debug builds set debug color on CollisionShape3D.set_shape(), invalidating the built shape.
	holder.shape = shape
	holder.position = tile.position
	holder.scale = Vector3(STEP, 1.0, STEP)
	out.append(holder)
	if not tile.collar.is_empty():
		var rim := ConcavePolygonShape3D.new()
		rim.set_faces(tile.collar)
		var rim_holder := CollisionShape3D.new()
		rim_holder.shape = rim
		out.append(rim_holder)
	return out


# The bodies the ball rolls on, for a query that asks about everything else.
func tile_rids() -> Array[RID]:
	var out: Array[RID] = []
	if _tiles_root != null:
		for body in _tiles_root.get_children():
			if body is CollisionObject3D:
				out.append((body as CollisionObject3D).get_rid())
	return out


func _add_tile(t: int) -> void:
	var tile := _collision_tiles[t]
	var group: Array[CollisionShape3D]
	if t < _holders.size() and _holders[t] != null:
		group = _holders[t]
		_holders[t] = null
	else:
		group = _holder(tile)
	if _open_body == null:
		_open_body = StaticBody3D.new()
		_open_body.physics_material_override = GroundTouch.material()
		_open_body.name = "TileAll" if one_body else "Tile%d_%d" % [t % TILES_PER_SIDE, t / TILES_PER_SIDE]
	for h in group:
		_open_body.add_child(h)
	# Remember bounds after set_shape() so debug-color setup cannot fire shape.changed and clear them.
	ShapeBounds.remember(group[0].shape, tile.bounds)
	if group.size() > 1:
		ShapeBounds.remember(group[1].shape, tile.collar_bounds)
	_tile_shapes.append(group)
	if one_body and _tile_shapes.size() < TILE_COUNT:
		return
	_tiles_root.add_child(_open_body)
	ShapeBounds.seal_static(_open_body)
	_open_body = null


func tile_count() -> int:
	return _tile_shapes.size()


# What is solid in one tile, counted row by row: its height map, then the rim of its holes if it has any.
func tile_shapes(t: int) -> Array[CollisionShape3D]:
	return _tile_shapes[t]


# The squares that stand in a mesh beside the height map take the carved heights too.
func _carve_rim(tile: int) -> void:
	if _tile_shapes[tile].size() < 2:
		return
	var rim: ConcavePolygonShape3D = _tile_shapes[tile][1].shape
	var faces := rim.get_faces()
	for k in faces.size():
		faces[k].y = heights[roundi((faces[k].z + HALF) / STEP) * SIDE + roundi((faces[k].x + HALF) / STEP)]
	rim.set_faces(faces)
	var bounds := AABB(faces[0], Vector3.ZERO)
	for corner in faces:
		bounds = bounds.expand(corner)
	ShapeBounds.remember(rim, bounds)


# One call costs about 1.5 ms, because the whole ground is one body and is put together again: never call it in a fight.
func carve_heights(center: Vector2, radius_m: float, depth_m: float) -> Dictionary:
	var started := Time.get_ticks_usec()
	if _tile_shapes.size() != TILE_COUNT or heights.size() != SIDE * SIDE or radius_m <= 0.0:
		return {"usec": 0, "vertices": 0, "shapes": 0, "mode": "option_b_100x81"}
	var i0 := maxi(0, floori((center.x - radius_m + HALF) / STEP))
	var i1 := mini(CELLS, ceili((center.x + radius_m + HALF) / STEP))
	var j0 := maxi(0, floori((center.y - radius_m + HALF) / STEP))
	var j1 := mini(CELLS, ceili((center.y + radius_m + HALF) / STEP))
	var r2 := radius_m * radius_m
	var changed := 0
	for j in range(j0, j1 + 1):
		var z := -HALF + j * STEP
		var dz := z - center.y
		for i in range(i0, i1 + 1):
			var x := -HALF + i * STEP
			var dx := x - center.x
			var d2 := dx * dx + dz * dz
			if d2 >= r2:
				continue
			var k := j * SIDE + i
			var drop := depth_m * 0.5 * (1.0 + cos(PI * sqrt(d2) / radius_m))
			heights[k] -= drop
			changed += 1
	if changed == 0:
		return {"usec": Time.get_ticks_usec() - started, "vertices": 0, "shapes": 0, "mode": "option_b_100x81"}
	var tx0 := clampi(maxi(i0 - 1, 0) / TILE_CELLS, 0, TILES_PER_SIDE - 1)
	var tx1 := clampi(i1 / TILE_CELLS, 0, TILES_PER_SIDE - 1)
	var ty0 := clampi(maxi(j0 - 1, 0) / TILE_CELLS, 0, TILES_PER_SIDE - 1)
	var ty1 := clampi(j1 / TILE_CELLS, 0, TILES_PER_SIDE - 1)
	var shapes_rebuilt := 0
	for ty in range(ty0, ty1 + 1):
		var tj0 := ty * TILE_CELLS
		var lj_lo := maxi(0, j0 - tj0)
		var lj_hi := mini(TILE_CELLS, j1 - tj0)
		for tx in range(tx0, tx1 + 1):
			var ti0 := tx * TILE_CELLS
			var li_lo := maxi(0, i0 - ti0)
			var li_hi := mini(TILE_CELLS, i1 - ti0)
			var hm: HeightMapShape3D = _tile_shapes[ty * TILES_PER_SIDE + tx][0].shape
			var old_bounds := ShapeBounds.of(hm)
			var min_y := old_bounds.position.y
			var max_y := old_bounds.end.y
			var data := hm.map_data
			var touched := false
			for lj in range(lj_lo, lj_hi + 1):
				var gj := tj0 + lj
				var dz := (-HALF + gj * STEP) - center.y
				for li in range(li_lo, li_hi + 1):
					var gi := ti0 + li
					var dx := (-HALF + gi * STEP) - center.x
					if dx * dx + dz * dz >= r2:
						continue
					var lk := lj * TILE_SIDE + li
					if not is_nan(data[lk]):
						var hv := heights[gj * SIDE + gi]
						data[lk] = hv
						min_y = minf(min_y, hv)
						max_y = maxf(max_y, hv)
						touched = true
			_carve_rim(ty * TILES_PER_SIDE + tx)
			if touched:
				hm.map_data = data
				ShapeBounds.remember(hm, AABB(Vector3(old_bounds.position.x, min_y, old_bounds.position.z),
						Vector3(old_bounds.size.x, maxf(max_y - min_y, 0.001), old_bounds.size.z)))
				shapes_rebuilt += 1
	return {"usec": Time.get_ticks_usec() - started, "vertices": changed, "shapes": shapes_rebuilt, "mode": "option_b_100x81"}
