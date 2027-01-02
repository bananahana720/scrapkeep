extends RefCounted

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Props := preload("res://src/core/craft_prop_meshes.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Palette := preload("res://src/core/palette.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const Yard := preload("res://src/presentation/arena_bowl_yard.gd")
const River := preload("res://src/presentation/brindle_river.gd")
const BowlLighting := preload("res://src/presentation/arena_bowl_lighting.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const ASSET_DIR := "res://assets/models/bosses"
const SPILLWAY_DIR := "res://assets/models/world_one"
const FOUNDRY_PARTS := ["RimRepairs", "CraneRails", "PourSpouts", "CooledSlagPools", "CastFloorSeams", "MastCollars", "BankCopperCourses"]
const SPILLWAY_PARTS := ["rock_a", "rock_c", "slab_a", "slab_b"]
const ON_BOWL_PARTS := ["RimRepairs", "CooledSlagPools", "CastFloorSeams", "BankCopperCourses"]
const FLAT_FOUNDRY_PARTS := ["RimRepairs", "CraneRails", "CooledSlagPools", "CastFloorSeams", "BankCopperCourses"]
const SURFACE_STANDOFF_M := 0.02
const YARD_PARTS := ["YardDeck", "FleetStands", "CupolaFurnaces", "LadleCars", "LedgerBoard", "IngotStock", "CrewYard"]
const GLOW_PARTS := ["LadleMelt", "FurnaceGlow"]
const CREW_PARTS := ["CrewFan", "CrewPennant"]
const STANDS := [[300.0, 18.0, 0, 5], [4.0, 5.0, 3, 2], [95.0, 18.0, 0, 5], [163.0, 7.0, 4, 1]]
const TIERS := 5
const TIER_R0 := 69.0
const TIER_DR := 2.4
const TIER_Y0 := 18.0
const TIER_DY := 2.0
const SEAT_PITCH := 2.0
const CREW_SCALE := 1.35
const SEAT_FILL := 0.5
const PENNANT_SHARE := 0.2
const CROWD_SEED := 0x5b0b
const CREW_TINTS := [Color(0.92, 0.92, 0.92), Color(1.0, 0.82, 0.66), Color(0.78, 0.7, 0.64), Color(0.86, 0.78, 0.66), Color(0.95, 0.9, 0.82)]
const DECK_Y := 15.0
const LEDGER_ANGLE := 180.0
const LEDGER_R := 76.0
const SIGNS := [
	{"name": "LedgerTitle", "angle": 180.0, "r": 75.5, "y": 28.1, "size": 116, "text": "REQUISITION LEDGER", "lit": true},
	{"name": "SafetyTally", "angle": 279.5, "r": 70.06, "y": 18.6, "size": 46, "text": "SLAG BOWL\nDAYS WITHOUT A\nREQUISITION: 0"},
	{"name": "HiringNotice", "angle": 64.0, "r": 69.84, "y": 19.9, "size": 40, "text": "HANDS WANTED\nAPPLY WITHIN"},
]
const SIGN_FONT := "res://assets/fonts/NotoSans-Bold.ttf"
const SLOTS := {
	"foundry_steel": Vector2(0.87, 0.18), "foundry_copper": Vector2(0.76, 0.28),
	"cooled_slag": Vector2(0.97, 0.04), "paint": Vector2(0.95, 0.0),
	"bare_metal": Vector2(0.8, 0.15), "rubber": Vector2(0.98, 0.0),
	"slag_glow": Vector2(0.6, 0.0),
}

static var asset_dir := ASSET_DIR
static var spillway_dir := SPILLWAY_DIR
static var _rim_mesh_cache := {}


static func reset_for_tests() -> void:
	drop_ahead()
	asset_dir = ASSET_DIR
	spillway_dir = SPILLWAY_DIR
	_rim_mesh_cache.clear()
	_claims.clear()
	_held.clear()


static var _ahead := {}
static var _reading := {}
static var _held := {}
static var _claims := {}


# Godot headless Dummy rasterizer mesh RIDs are not thread-safe; load on main thread when headless.
static func warm() -> bool:
	for kit in _kits():
		if _ahead.has(kit[0]):
			continue
		if _reading.is_empty() or _reading.path != kit[0]:
			var packed = _read(kit[0])
			if packed is bool:
				return false
			_drop_reading()
			_reading = _open(kit[0], packed, kit[1])
			if _reading.is_empty():
				_ahead[kit[0]] = {}
			return false
		if not _reading.views.is_empty():
			_reading.ok = _reading.ok and new()._take(_reading.views.pop_back(), _reading.scene, _reading.result)
			return false
		_ahead[kit[0]] = _close(_reading, kit[1])
		_reading = {}
		return false
	return AppShell.headless() or _hold_files()


# The big files that the bowl and its steps load by themselves. Read beside the play and held here, they are there at once.
static func _hold_files() -> bool:
	var files: Array = [(load("res://src/boss/arena.gd") as GDScript).get_script_constant_map()["KIT"], FOUNDRY_SHADER, FOUNDRY_AH, FOUNDRY_NR]
	files.append_array(RecipeProps.base_paths("kicker_wedge"))
	for shell: Array in RecipeProps.shell_rows("kicker_wedge"):
		files.append(shell[0])
	for path: String in files:
		if _held.has(path):
			continue
		if not _claims.has(path):
			BackgroundLoads.claim(_claims, path)
		elif BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_held[path] = BackgroundLoads.take_claimed(_claims, path)
		return false
	return true


static func drop_ahead() -> void:
	_drop_kits()
	BackgroundLoads.drop_claims(_claims)


static func _drop_reading() -> void:
	if not _reading.is_empty() and is_instance_valid(_reading.scene):
		_reading.scene.free()
	_reading = {}


static func _read(path: String) -> Variant:
	if not ResourceLoader.exists(path):
		return null
	if AppShell.headless():
		return load(path) as PackedScene
	if not _claims.has(path):
		BackgroundLoads.claim(_claims, path)
		return false
	if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	return BackgroundLoads.take_claimed(_claims, path) as PackedScene


static func _kits() -> Array:
	return [[asset_dir.path_join("arena_bowl_foundry.glb"), FOUNDRY_PARTS], [spillway_dir.path_join("clutter_kit.glb"), SPILLWAY_PARTS],
		[asset_dir.path_join("arena_bowl_yard.glb"), YARD_PARTS + GLOW_PARTS + CREW_PARTS]]


# What the steps put up, or nothing when a kit is missing.
var dressing: Node3D
var _yard: Node3D
var _todo: Array[Callable] = []
var _foundry := {}
var _stone := {}
var _fleet := {}
var _paints := {}
var _mast_paint: StandardMaterial3D
var _wedge: Node3D
var _ramps: Array[Transform3D] = []


static func build(arena: Node3D) -> Node3D:
	var work := new()
	work.begin(arena)
	while not work.take_step():
		pass
	return work.dressing


# The bowl is dressed while the park before it is in play. All at once that held one picture for a quarter of a second,
# so whoever has time asks for one step after another.
func begin(arena: Node3D) -> void:
	_take_kits()
	if _foundry.is_empty() or _stone.is_empty():
		push_warning("arena_bowl_dress: missing or malformed foundry/Spillway kit; Slag Bowl keeps its greybox")
		_drop_kits()
		return
	dressing = Node3D.new()
	dressing.name = "ArenaBowlDress"
	arena.add_child(dressing)
	_todo = [_foundry_views, _rim_stones]
	if _fleet.is_empty():
		push_warning("arena_bowl_dress: missing or malformed arena_bowl_yard.glb; Slag Bowl dresses without its Fleet yard")
	else:
		_todo.append_array([_yard_views, _yard_crowd, _yard_signs])
	_todo.append_array([_phase_rim, _chimney_smoke, _dark_parts, _vents.bind(arena)])
	for view: MeshInstance3D in arena.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		_todo.append_array(_surface_steps(arena, view))
	_todo.append_array([_ramp_cheeks.bind(arena), func() -> void: River.new().build(arena)])


# Whether all of it stands.
func take_step() -> bool:
	if _todo.is_empty():
		return true
	var next: Callable = _todo.pop_front()
	next.call()
	if _todo.is_empty():
		_drop_kits()
	return _todo.is_empty()


# Only once all of it stands: warm() reads a kit again as soon as it is gone.
static func _drop_kits() -> void:
	_ahead.clear()
	_held.clear()
	_drop_reading()


func _take_kits() -> void:
	var kits := _kits()
	_foundry = _ahead[kits[0][0]] if _ahead.has(kits[0][0]) else _parts(kits[0][0], kits[0][1])
	_stone = _ahead[kits[1][0]] if _ahead.has(kits[1][0]) else _parts(kits[1][0], kits[1][1])
	_fleet = _ahead[kits[2][0]] if _ahead.has(kits[2][0]) else _parts(kits[2][0], kits[2][1])


func _foundry_views() -> void:
	var inward: float = 1.0 - SURFACE_STANDOFF_M / float((load("res://src/boss/arena.gd") as GDScript).BANK_R)
	var standoff := Transform3D(Basis.from_scale(Vector3(inward, 1.0, inward)), Vector3(0.0, SURFACE_STANDOFF_M, 0.0))
	for part in FOUNDRY_PARTS:
		var local: Transform3D = _foundry[part].local
		_view(dressing, part, _foundry[part].mesh, standoff * local if ON_BOWL_PARTS.has(part) else local, not FLAT_FOUNDRY_PARTS.has(part))


func _rim_stones() -> void:
	var rubble := Node3D.new()
	rubble.name = "SpillwayRimStone"
	dressing.add_child(rubble)
	var stone_xfs := {}
	for part in SPILLWAY_PARTS:
		stone_xfs[part] = []
	for i in 16:
		var angle := float(i) * TAU / 16.0 + 0.09 * sin(float(i) * 2.7)
		var size := 4.5 + 1.5 * sin(float(i) * 1.9)
		var at := Vector3(cos(angle), 0, sin(angle)) * (65.0 + 2.0 * sin(float(i) * 1.3))
		at.y = 9.0 + 0.4 * sin(float(i))
		var part: String = SPILLWAY_PARTS[i % SPILLWAY_PARTS.size()]
		var placement := Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(size, size * 0.7, size)), at)
		stone_xfs[part].append(placement * _stone[part].local)
	for part in SPILLWAY_PARTS:
		var xfs: Array = stone_xfs[part]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _stone[part].mesh
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "RimStone_%s" % part
		mmi.multimesh = mm
		mmi.set_meta("rim_xfs", xfs)
		rubble.add_child(mmi)


func _phase_rim() -> void:
	var phase_rim := SlagBowlPhaseRim.new()
	phase_rim.name = "SlagBowlPhaseRim"
	# In the tree it shows its glow once as it enters, and for that it has to be whole.
	phase_rim.build(_rim_mesh_cache)
	dressing.add_child(phase_rim)


# Tall drifting smoke plume atop the smelter chimney (118 deg, r=92, y=69 m; zero shadow/light cost).
func _chimney_smoke() -> void:
	var Fx := load("res://src/presentation/fx_library.gd")
	var smoke := Fx.build("steam_jet") as GPUParticles3D
	if smoke != null:
		smoke.name = "ChimneySmoke"
		var pm := smoke.process_material.duplicate() as ParticleProcessMaterial
		pm.direction = Vector3(0.45, 0.90, -0.25).normalized()
		pm.spread = 16.0
		pm.initial_velocity_min = 6.0
		pm.initial_velocity_max = 10.0
		pm.scale_min = 8.0
		pm.scale_max = 18.0
		pm.gravity = Vector3(1.8, 0.8, -0.6)
		smoke.process_material = pm
		smoke.lifetime = 7.0
		smoke.amount = 36
		smoke.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(160, 120, 160))
		smoke.set_instance_shader_parameter("tint", Color("2e2926"))
		var ch_a := deg_to_rad(118.0)
		smoke.position = Vector3(cos(ch_a) * 92.0, 66.5, sin(ch_a) * 92.0)
		smoke.emitting = true
		dressing.add_child(smoke)


static func bind_yard(arena: Node3D) -> BowlLighting:
	var dress := arena.get_node_or_null("ArenaBowlDress")
	if dress != null:
		for part in arena.get_children():
			if part.get_meta("bowl_surface", "") in ["Mast", "Crossbar", "Ramp", "Kicker", "RimWall"] or part.name.begins_with("KickerWedge"):
				ClearViewProps.mark(part)
		for label in ["RimRepairs", "BankCopperCourses", "PourSpouts", "CraneRails"]:
			ClearViewProps.mark(dress.get_node(label))
		for stone in dress.get_node("SpillwayRimStone").get_children():
			var rock: Mesh = stone.multimesh.mesh
			for i in rock.get_surface_count():
				rock.surface_set_material(i, ClearViewProps.material(rock.surface_get_material(i)))
	# The decorative riser has no collider. Seat its lip below the
	# ball centre, keeping the full width of the outlet and flange.
	for post: MeshInstance3D in arena.find_children("VentNozzle_*", "MeshInstance3D", false, false):
		var bounds := post.get_aabb()
		post.scale.y = 0.8 / bounds.size.y
		post.global_position.y = arena.ground(post.global_position) - bounds.position.y * post.scale.y
		var to_center := Vector3(-post.position.x, 0.0, -post.position.z)
		if to_center.length_squared() > 0.01:
			post.rotation.y = atan2(-to_center.x, -to_center.z)
		ClearViewProps.mark(post)
	var events = arena.get_parent().get("events") if arena.get_parent() != null else null
	var yard = arena.get_node_or_null("ArenaBowlDress/FleetYard")
	if yard != null:
		yard.bind(events)
	var rim = arena.get_node_or_null("ArenaBowlDress/SlagBowlPhaseRim")
	if rim != null:
		rim.bind(events)
	var lights := BowlLighting.new()
	lights.name = "BowlLighting"
	arena.add_child(lights)
	lights.bind(arena.get_parent(), arena.get_world_3d().environment)
	return lights


func _yard_views() -> void:
	_yard = Yard.new()
	_yard.name = "FleetYard"
	dressing.add_child(_yard)
	for part in YARD_PARTS:
		_view(_yard, part, _fleet[part].mesh, _fleet[part].local)
		if part != "CupolaFurnaces":
			(_yard.get_node(part) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_yard.melt_material = _slot_material("slag_glow")
	for part in GLOW_PARTS:
		_view(_yard, part, _fleet[part].mesh, _fleet[part].local)
		var view := _yard.get_node(part) as MeshInstance3D
		view.material_override = _yard.melt_material
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _yard_crowd() -> void:
	var rests := {"CrewFan": [], "CrewPennant": []}
	var tints := {"CrewFan": [], "CrewPennant": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = CROWD_SEED
	for stand: Array in STANDS:
		var lo := deg_to_rad(stand[0] - stand[1])
		var span := deg_to_rad(stand[1] * 2.0)
		for k in range(stand[2], stand[2] + stand[3]):
			var r := TIER_R0 + TIER_DR * k
			var count := floori(span * r / SEAT_PITCH)
			for j in count:
				var taken := rng.randf() < SEAT_FILL
				var kind := "CrewPennant" if rng.randf() < PENNANT_SHARE else "CrewFan"
				var turn := rng.randf_range(-0.18, 0.18)
				var size := CREW_SCALE * rng.randf_range(0.92, 1.08)
				var tint: Color = CREW_TINTS[rng.randi_range(0, CREW_TINTS.size() - 1)]
				if not taken:
					continue
				var angle := lo + span * (j + 0.5) / count
				var at := Vector3(cos(angle) * (r - 0.3), TIER_Y0 + TIER_DY * k, sin(angle) * (r - 0.3))
				rests[kind].append(Transform3D(Basis(Vector3.UP, PI - angle + turn).scaled(Vector3.ONE * size), at))
				tints[kind].append(tint)
	for kind in CREW_PARTS:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = _fleet[kind].mesh
		multi.instance_count = rests[kind].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, rests[kind][i])
			multi.set_instance_color(i, tints[kind][i])
		var crowd := MultiMeshInstance3D.new()
		crowd.name = kind + "s"
		crowd.multimesh = multi
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_yard.add_child(crowd)
		_yard.seat(crowd, rests[kind])


func _yard_signs() -> void:
	var font := load(SIGN_FONT) as Font
	_yard.ledger_line = _sign(_yard, font, {"name": "LedgerLine", "angle": LEDGER_ANGLE, "r": LEDGER_R - 0.5, "y": DECK_Y + 10.5,
		"size": 230, "text": "", "lit": true})
	_yard.ledger_caption = _sign(_yard, font, {"name": "LedgerCaption", "angle": LEDGER_ANGLE, "r": LEDGER_R - 0.5,
		"y": DECK_Y + 7.35, "size": 96, "text": "", "lit": true})
	for row in SIGNS:
		_sign(_yard, font, row)


func _sign(parent: Node3D, font: Font, row: Dictionary) -> Label3D:
	var angle := deg_to_rad(row.angle)
	var label := Label3D.new()
	label.name = row.name
	label.text = row.text
	label.font = font
	label.font_size = row.size
	label.pixel_size = 0.01
	label.outline_size = 0
	var lit: bool = row.get("lit", false)
	label.modulate = Palette.LEDGER if lit else Palette.LEDGER.darkened(0.12)
	label.double_sided = false
	label.shaded = not lit
	label.position = Vector3(cos(angle) * row.r, row.y, sin(angle) * row.r)
	label.basis = Basis(Vector3.UP, atan2(-cos(angle), -sin(angle)))
	parent.add_child(label)
	return label


func _parts(path: String, required: Array) -> Dictionary:
	var reading := _open(path, load(path) as PackedScene if ResourceLoader.exists(path) else null, required)
	if reading.is_empty():
		return {}
	for view in reading.views:
		reading.ok = reading.ok and _take(view, reading.scene, reading.result)
	return _close(reading, required)


static func _open(path: String, packed: PackedScene, required: Array) -> Dictionary:
	if packed == null:
		return {}
	var scene := packed.instantiate()
	if not scene.find_children("*", "CollisionObject3D", true, false).is_empty():
		scene.free()
		return {}
	var views := []
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if String(view.name) in required and view.mesh != null and view.mesh.get_surface_count() > 0:
			views.append(view)
	return {"path": path, "scene": scene, "views": views, "result": {}, "ok": true}


func _take(view: MeshInstance3D, scene: Node, result: Dictionary) -> bool:
	var mesh := view.mesh.duplicate() as ArrayMesh
	if mesh == null:
		return true
	for surface in mesh.get_surface_count():
		var source := view.mesh.surface_get_material(surface)
		if source == null or not SLOTS.has(String(source.resource_name)):
			return false
		var arrays := mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_COLOR] == null or arrays[Mesh.ARRAY_COLOR].size() != arrays[Mesh.ARRAY_VERTEX].size():
			return false
		mesh.surface_set_material(surface, _slot_material(String(source.resource_name)))
	result[String(view.name)] = {"mesh": mesh, "local": RecipeProps.relative_transform(view, scene)}
	return true


static func _close(reading: Dictionary, required: Array) -> Dictionary:
	reading.scene.free()
	return reading.result if reading.ok and reading.result.size() == required.size() else {}


func _slot_material(slot: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = slot
	material.vertex_color_use_as_albedo = true
	material.roughness = SLOTS[slot].x
	material.metallic = SLOTS[slot].y
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if slot in ["foundry_steel", "foundry_copper"]:
		material.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
		material.uv1_triplanar = true
		material.uv1_scale = Vector3.ONE / 4.0
	elif slot == "cooled_slag":
		material.albedo_color = Color("1b1a1d")
		material.roughness = 0.88
		material.metallic = 0.06
	elif slot == "slag_glow":
		material.emission_enabled = true
	return material


func _view(parent: Node3D, label: String, mesh: Mesh, transform: Transform3D, shadows := true) -> void:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.transform = transform
	if not shadows:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)


const FOUNDRY_SHADER := "res://assets/shaders/foundry_bowl.gdshader"
const FOUNDRY_AH := "res://assets/textures/surfaces/foundry_ah.webp"
const FOUNDRY_NR := "res://assets/textures/surfaces/foundry_nr.webp"


func _bowl_material(label: String, mode: int, ah: TextureLayered, nr: TextureLayered) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.resource_name = label
	mat.shader = load(FOUNDRY_SHADER)
	mat.set_shader_parameter("foundry_ah", ah)
	mat.set_shader_parameter("foundry_nr", nr)
	mat.set_shader_parameter("surface_mode", mode)
	return mat


func _calm_steel(color: Color, roughness := 0.50, metallic := 0.68) -> StandardMaterial3D:
	# Calm painted structural steel without Palette.surface_grain's crumpled 0.5 m bump map.
	var mat := StandardMaterial3D.new()
	mat.resource_name = "foundry_calm_steel"
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


# Slag that has cooled where it ran: cracked grey crust, clearly paler than a hole in the floor.
func _cold_crust() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "cooled_slag"
	mat.albedo_texture = load("res://assets/textures/pbr/nb3_w2_cinder_slag_albedo.png")
	mat.albedo_color = Color("53575e")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/pbr/nb3_w2_cinder_slag_normal.png")
	mat.roughness = 0.9
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / 5.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _vent_water_shader() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform float calm = 0.0;
varying vec3 v_local;
varying vec3 v_cam_local;
void vertex() {
	v_local = VERTEX;
	v_cam_local = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	// Parallax-depth shaft looking 0.40 m down past dark wet walls onto dark rippling water lit by a turquoise lamp underneath.
	vec3 dir = normalize(v_local - v_cam_local);
	float depth = 0.40;
	float t_water = (dir.y < -0.02) ? (-depth / dir.y) : 12.0;
	vec2 p_w = v_local.xz + dir.xz * t_water;
	float r_w = length(p_w);
	float R = 2.08;
	if (r_w < R) {
		float tm = TIME * mix(1.0, 0.18, calm);
		float rip1 = sin(p_w.x * 4.8 + tm * 1.45) * cos(p_w.y * 4.1 - tm * 1.15);
		float rip2 = sin((p_w.x * 3.1 - p_w.y * 5.2) + tm * 1.9);
		float rip3 = cos((p_w.x * 7.2 + p_w.y * 6.4) - tm * 2.3);
		float wave = rip1 * 0.45 + rip2 * 0.35 + rip3 * 0.20;
		// Dark cool water surface with a turquoise underwater lamp glowing from beneath the centre.
		float lamp = exp(-r_w * r_w * 0.55) * (0.85 + 0.15 * wave);
		float caustic = smoothstep(0.32, 0.92, wave) * exp(-r_w * r_w * 0.35);
		vec3 water_dark = vec3(0.015, 0.042, 0.052);
		vec3 turq = vec3(0.05, 0.72, 0.78);
		ALBEDO = mix(water_dark, vec3(0.028, 0.12, 0.14), lamp);
		EMISSION = turq * (lamp * 0.92 + caustic * 0.52) * mix(1.0, 0.5, calm);
		ROUGHNESS = mix(0.14, 0.05, smoothstep(-0.3, 0.6, wave));
		METALLIC = 0.08;
		vec3 wn = normalize(vec3((cos(p_w.x * 4.8 + tm * 1.45) * 0.08 + cos((p_w.x * 3.1 - p_w.y * 5.2) + tm * 1.9) * 0.05),
				1.0, (-sin(p_w.y * 4.1 - tm * 1.15) * 0.08 - cos((p_w.x * 3.1 - p_w.y * 5.2) + tm * 1.9) * 0.06)));
		NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * wn);
	} else {
		// Inside dark wet cast-iron shaft wall going down 0.40 m to the water.
		float t_a = dot(v_local.xz, dir.xz);
		float a = max(dot(dir.xz, dir.xz), 0.0001);
		float c = dot(v_local.xz, v_local.xz) - R * R;
		float disc = max(t_a * t_a - a * c, 0.0);
		float t_hit = (-t_a + sqrt(disc)) / a;
		float y_hit = clamp(-dir.y * t_hit, 0.0, depth);
		float wet_band = smoothstep(0.0, depth, y_hit);
		vec3 wall_col = vec3(0.026, 0.032, 0.036) * mix(1.0, 0.62, wet_band);
		float under_glow = exp(-(depth - y_hit) * 5.5) * 0.45;
		ALBEDO = wall_col;
		EMISSION = vec3(0.04, 0.55, 0.60) * under_glow * mix(1.0, 0.5, calm);
		ROUGHNESS = mix(0.55, 0.18, wet_band);
		METALLIC = 0.42;
	}
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.resource_name = "quench_vent_water_shaft"
	mat.set_shader_parameter("calm", 1.0 if FlashGuard.on else 0.0)
	return mat


func _slag_tongues(bank: MeshInstance3D, rules: GDScript) -> void:
	# Two real 3D solidified slag tongues (3-6 cm thick) seated proud below pour spouts at 15 and 165 deg.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var floor_r := float(rules.FLOOR_R)
	var bank_r := float(rules.BANK_R)
	var bank_h := float(rules.BANK_H)
	var segs_v := 20
	var segs_u := 8
	for spout_idx in 2:
		var base_deg: float = [15.0, 165.0][spout_idx]
		var a_center := deg_to_rad(base_deg)
		var rng_s := float(spout_idx) * 3.7 + 1.1
		var rows: Array = []
		for iv in segs_v + 1:
			var t := float(iv) / float(segs_v) # 0 = foot, 1 = rim under spout
			var r := lerpf(floor_r + 0.15, bank_r - 0.1, t)
			var y := bank_h * pow((r - floor_r) / (bank_r - floor_r), 2.0)
			var n_bank := Vector3(-cos(a_center) * 1.25 * t, 1.0, -sin(a_center) * 1.25 * t).normalized()
			var half_w := lerpf(1.45, 0.48, t) * (0.86 + 0.24 * sin(t * 9.0 + rng_s))
			var drift := sin(t * 6.5 + rng_s * 1.7) * 0.28 * (1.0 - t)
			var row: Array[Vector3] = []
			for iu in segs_u + 1:
				var u := float(iu) / float(segs_u) * 2.0 - 1.0
				var edge_fade := sqrt(maxf(0.0, 1.0 - u * u))
				var thick := (0.032 + 0.028 * (0.5 + 0.5 * sin(t * 15.0 + u * 4.0 + rng_s))) * edge_fade
				var ang := a_center + (drift + u * half_w) / r
				var p := Vector3(cos(ang) * r, y, sin(ang) * r) + n_bank * (0.012 + thick)
				row.append(p)
			rows.append(row)
		for iv in segs_v:
			for iu in segs_u:
				var p00: Vector3 = rows[iv][iu]
				var p10: Vector3 = rows[iv][iu + 1]
				var p01: Vector3 = rows[iv + 1][iu]
				var p11: Vector3 = rows[iv + 1][iu + 1]
				for v in [p00, p01, p11, p00, p11, p10]:
					st.set_uv(Vector2(v.x, v.z) * 0.4)
					st.add_vertex(v)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray foundry_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray foundry_nr : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	vec4 ah = texture(foundry_ah, vec3(UV, 10.0));
	vec4 nr = texture(foundry_nr, vec3(UV, 10.0));
	ALBEDO = ah.rgb * vec3(0.24, 0.22, 0.24);
	ROUGHNESS = clamp(nr.a * 0.42, 0.18, 0.46);
	METALLIC = 0.20;
	NORMAL_MAP = nr.rgb;
	NORMAL_MAP_DEPTH = 0.85;
}
"""
	mat.shader = sh
	mat.set_shader_parameter("foundry_ah", BackgroundLoads.scan(FOUNDRY_AH))
	mat.set_shader_parameter("foundry_nr", BackgroundLoads.scan(FOUNDRY_NR))
	mat.resource_name = "frozen_slag_tongues"
	st.generate_tangents()
	st.set_material(mat)
	var holder := MeshInstance3D.new()
	holder.name = "FrozenSlagTongues"
	holder.mesh = st.commit()
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	bank.add_child(holder)


func _ledger_supports(wall: MeshInstance3D) -> void:
	# Bold riveted steel masts & rim-coping brackets so the Ledger Board never looks airborne from inside the bowl (B2_02).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := deg_to_rad(LEDGER_ANGLE)
	var radial := Vector3(cos(a), 0.0, sin(a))
	var tang := Vector3(-sin(a), 0.0, cos(a))
	var board_y := DECK_Y + 10.0
	for sgn: float in [-1.0, 1.0]:
		var off: Vector3 = tang * (sgn * 5.6)
		var foot: Vector3 = radial * (LEDGER_R - 0.1) + off + Vector3.UP * (DECK_Y - 0.5)
		var top: Vector3 = radial * (LEDGER_R - 0.1) + off + Vector3.UP * (board_y + 4.35)
		var cope: Vector3 = radial * 61.6 + off + Vector3.UP * (DECK_Y + 0.6)
		IndustrialKit.beam(st, foot, top, 0.68)
		IndustrialKit.beam(st, cope, radial * (LEDGER_R - 0.2) + off + Vector3.UP * (board_y - 3.6), 0.42)
		IndustrialKit.beam(st, cope, radial * (LEDGER_R - 0.2) + off + Vector3.UP * (board_y + 0.4), 0.28)
	# Cross-tie truss bar between the two support masts just above the rim line.
	IndustrialKit.beam(st, radial * (LEDGER_R - 0.2) - tang * 5.6 + Vector3.UP * (DECK_Y + 2.8),
			radial * (LEDGER_R - 0.2) + tang * 5.6 + Vector3.UP * (DECK_Y + 2.8), 0.36)
	var mat := ClearViewProps.material(_calm_steel(Color("26282b"), 0.52, 0.68))
	st.set_material(mat)
	var holder := MeshInstance3D.new()
	holder.name = "LedgerSupports"
	holder.mesh = st.commit()
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	wall.add_child(holder)


# What one part of the bare bowl wears, heavy pieces apart.
func _surface_steps(arena: Node3D, view: MeshInstance3D) -> Array[Callable]:
	var rules := load("res://src/boss/arena.gd") as GDScript
	match view.get_meta("bowl_surface", ""):
		# Keep nodes intact for tests/fallback, but hide opaque black strips so worn steel rings show.
		"Channel": return [view.hide]
		"Floor": return [_paint.bind(view, "bowl_cast_floor", 1)]
		"Bank": return [_paint.bind(view, "bowl_sandstone_bank", 0), River.line_bank.bind(view), _slag_tongues.bind(view, rules)]
		"RimWall": return [_paint.bind(view, "bowl_rusted_rim", 2), _rim_structure.bind(view, float(rules.BANK_R), float(rules.BANK_H)), _ledger_supports.bind(view)]
		"Ramp":
			_ramps.append(view.transform * (view.get_meta(rules.WEDGE_FRAME) as Transform3D))
			return [_paint.bind(view, "bowl_cast_ramps", 3)]
		"Kicker": return [_paint.bind(view, "bowl_cast_ramps", 3), _kicker.bind(arena, view), _kicker_shells]
		"Mast": return [_mast_steel.bind(view), _mast_lamp.bind(view, float(rules.MAST_HEIGHT))]
		"Crossbar": return [_mast_steel.bind(view), _boom_braces.bind(view)]
	return []


func _paint(view: MeshInstance3D, label: String, mode: int) -> void:
	if not _paints.has(mode):
		_paints[mode] = _bowl_material(label, mode, BackgroundLoads.scan(FOUNDRY_AH), BackgroundLoads.scan(FOUNDRY_NR))
	view.material_override = _paints[mode]


func _mast_steel(view: MeshInstance3D) -> void:
	if _mast_paint == null:
		_mast_paint = _slot_material("foundry_steel")
		_mast_paint.albedo_color = Palette.MAST_STEEL
		_mast_paint.resource_name = "bowl_crane_masts"
	view.material_override = _mast_paint


func _mast_lamp(view: MeshInstance3D, height: float) -> void:
	# Low pale work lamp at ball height (no orange — orange is strictly for things that hurt!).
	var lamp_bulb := MeshInstance3D.new()
	lamp_bulb.name = "MastLamp"
	lamp_bulb.mesh = EnemyBossCraft.bowl_mast_lamp(0.22)
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color("eef2f0")
	lmat.emission_enabled = true
	lmat.emission = Color("e8edf0")
	lmat.emission_energy_multiplier = FlashGuard.emit(1.9)
	lamp_bulb.set_surface_override_material(0, lmat)
	# Bare iron: the mast's own steel paints by vertex colour, and the lamp's would come out orange.
	lamp_bulb.set_surface_override_material(1, _calm_steel(Color("34363a"), 0.52, 0.66))
	lamp_bulb.position = Vector3(0.0, -height * 0.5 + 3.1, 1.15)
	lamp_bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(lamp_bulb)


func _boom_braces(view: MeshInstance3D) -> void:
	var crane := SurfaceTool.new()
	crane.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1, 1]:
		IndustrialKit.beam(crane, Vector3.DOWN * 3.2, Vector3.RIGHT * side * 3.0, 0.22)
	crane.set_material(ClearViewProps.material(_calm_steel(Color("282a2c"), 0.50, 0.68)))
	var brace := MeshInstance3D.new()
	brace.name = "BoomBraces"
	brace.mesh = crane.commit()
	view.add_child(brace)


func _dark_parts() -> void:
	# Darken the flat copper bank bands and crane rail columns to calm painted soot-iron steel.
	for dark_name in ["BankCopperCourses", "CraneRails"]:
		var part := dressing.get_node_or_null(dark_name) as MeshInstance3D
		if part != null:
			var band_mat := _calm_steel(Color("34363a"), 0.52, 0.66)
			band_mat.resource_name = "foundry_steel"
			part.material_override = band_mat
	var pools := dressing.get_node_or_null("CooledSlagPools") as MeshInstance3D
	if pools != null:
		pools.material_override = _cold_crust()


func _vents(arena: Node3D) -> void:
	# Crisp 64-segment round rim + parallax 0.4 m deep rippling water shaft lit by a turquoise lamp underneath.
	var water_mat := _vent_water_shader()
	var rim_mat := _calm_steel(Color("b8bec2"), 0.44, 0.56)
	for vent: MeshInstance3D in arena.find_children("WaterVent*", "MeshInstance3D", false, false):
		if vent.get_node_or_null("DarkWaterPool") == null:
			var pool := MeshInstance3D.new()
			pool.name = "DarkWaterPool"
			pool.mesh = EnemyBossCraft.bowl_vent_pool(2.09)
			pool.material_override = water_mat
			pool.position = Vector3.UP * 0.011
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vent.add_child(pool)
			var rim := MeshInstance3D.new()
			rim.name = "LightFrameRim"
			rim.mesh = EnemyBossCraft.bowl_vent_rim(2.66, 2.94)
			rim.material_override = rim_mat
			rim.position = Vector3.UP * 0.045
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vent.add_child(rim)


# Dark riveted steel buttresses, rim catwalk with railing, access ladders, and unlit/emissive bulkhead lamps.
func _rim_structure(wall: MeshInstance3D, radius: float, base_y: float) -> void:
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lamp := SurfaceTool.new()
	lamp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := radius - 0.25
	var r_walk := radius - 1.05
	var y_walk := base_y + 4.0
	for i in 36:
		var a := TAU * float(i) / 36.0
		var a_next := TAU * float(i + 1) / 36.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var dir_n := Vector3(cos(a_next), 0.0, sin(a_next))
		# Vertical riveted steel I-beam column every 10 degrees.
		IndustrialKit.beam(iron, dir * r_in + Vector3.UP * (base_y - 0.3), dir * r_in + Vector3.UP * (base_y + 6.1), 0.42)
		# Catwalk deck & double safety rail spanning between columns.
		IndustrialKit.beam(iron, dir * r_walk + Vector3.UP * y_walk, dir_n * r_walk + Vector3.UP * y_walk, 0.72)
		IndustrialKit.beam(iron, dir * (r_walk - 0.48) + Vector3.UP * (y_walk + 1.15), dir_n * (r_walk - 0.48) + Vector3.UP * (y_walk + 1.15), 0.08)
		IndustrialKit.beam(iron, dir * (r_walk - 0.48) + Vector3.UP * (y_walk + 0.6), dir_n * (r_walk - 0.48) + Vector3.UP * (y_walk + 0.6), 0.06)
		IndustrialKit.beam(iron, dir * (r_walk - 0.48) + Vector3.UP * y_walk, dir * (r_walk - 0.48) + Vector3.UP * (y_walk + 1.2), 0.08)
		# Bracket arm under catwalk.
		if i % 2 == 0:
			IndustrialKit.beam(iron, dir * r_in + Vector3.UP * (y_walk - 0.9), dir * (r_walk - 0.3) + Vector3.UP * y_walk, 0.16)
		# Ladders every 90 deg reaching up from the bank rim.
		if i % 9 == 2:
			var t := Vector3(-dir.z, 0.0, dir.x) * 0.28
			for sgn: float in [-1.0, 1.0]:
				IndustrialKit.beam(iron, dir * (r_in - 0.28) + t * sgn + Vector3.UP * (base_y + 0.1),
					dir * (r_in - 0.28) + t * sgn + Vector3.UP * (y_walk + 1.25), 0.06)
			for rung in 11:
				var ry := base_y + 0.4 + float(rung) * 0.45
				IndustrialKit.beam(iron, dir * (r_in - 0.28) - t + Vector3.UP * ry,
					dir * (r_in - 0.28) + t + Vector3.UP * ry, 0.04)
		# Bulkhead cage lamp housing every 30 deg (pure emissive glow, zero shadow lights).
		if i % 3 == 1:
			var lp := dir * (r_in - 0.45) + Vector3.UP * (base_y + 5.2)
			Props.bevel_box(lamp, lp, Vector3(0.28, 0.42, 0.28))
	var iron_mat := _calm_steel(Color("8c857c"), 0.50, 0.66)
	iron.set_material(ClearViewProps.material(iron_mat))
	var mesh := iron.commit()
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color("e4ecef")
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color("dce6ea")
	lamp_mat.emission_energy_multiplier = FlashGuard.emit(1.5)
	lamp_mat.roughness = 0.28
	lamp.set_material(lamp_mat)
	lamp.commit(mesh)
	var holder := MeshInstance3D.new()
	holder.name = "RimButtresses"
	holder.mesh = mesh
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	wall.add_child(holder)


func _ramp_cheeks(arena: Node3D) -> void:
	if _ramps.is_empty():
		return
	var rules := load("res://src/boss/arena.gd") as GDScript
	var run: float = rules.RAMP_FROM - rules.RAMP_TO
	var rise: float = rules.RAMP_TOP
	var width: float = rules.RAMP_HALF_WIDTH
	var kit := IndustrialKit.new()
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(width * side, 0, 0)
		var lip := foot + Vector3(0, rise, run)
		IndustrialKit.beam(kit.steel, foot, lip, 0.54)
		IndustrialKit.beam(kit.steel, lip, lip - Vector3.UP * rise, 0.54)
		for i in range(1, 10):
			var at := foot.lerp(lip, i * 0.1)
			Props.bevel_box(kit.paint, at + Vector3.RIGHT * side * 0.28, Vector3.ONE * 0.20)
			if i % 2 == 0:
				IndustrialKit.beam(kit.steel, at, at - Vector3.UP * at.y, 0.35)
		for step: float in [0.3, 0.53, 0.76]:
			var tip := Vector3(0, rise, run) * step + Vector3.UP * 0.04
			var tail := tip + Vector3(side * 2.35, -rise * 0.1, -run * 0.1)
			IndustrialKit.beam(kit.paint, tail, tip, 0.26)
	kit.steel.set_material(_calm_steel(Color("282b2f"), 0.48, 0.72))
	kit.paint.set_material(_calm_steel(Color("a4acb0"), 0.46, 0.34))
	var mesh := kit.steel.commit()
	kit.paint.commit(mesh)
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, ClearViewProps.material(mesh.surface_get_material(i)))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = _ramps.size()
	for i in _ramps.size():
		batch.set_instance_transform(i, _ramps[i])
	var view := MultiMeshInstance3D.new()
	view.name = "RivetedRampChevrons"
	view.multimesh = batch
	arena.add_child(view)


# The iron cladding of the ramp or kicker nearest this point goes with it.
static func clear_wedge(arena: Node3D, at: Vector3) -> void:
	var nearest: Callable
	var closest := 9.0
	var cheeks := arena.get_node_or_null("RivetedRampChevrons") as MultiMeshInstance3D
	if cheeks != null:
		var frames := cheeks.multimesh
		var middle := frames.mesh.get_aabb().get_center()
		for i in frames.instance_count:
			var pose := frames.get_instance_transform(i)
			var gap := (cheeks.global_transform * pose * middle).distance_to(at)
			if gap < closest and absf(pose.basis.determinant()) > 0.001:
				closest = gap
				nearest = frames.set_instance_transform.bind(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), pose.origin))
	for holder in arena.get_children():
		if holder is Node3D and String(holder.name).begins_with("KickerWedge") and holder.global_position.distance_to(at) < closest:
			closest = holder.global_position.distance_to(at)
			nearest = holder.hide
	if nearest.is_valid():
		nearest.call()


func _kicker(arena: Node3D, view: MeshInstance3D) -> void:
	var holder := Node3D.new()
	holder.name = "KickerWedge"
	holder.transform = view.transform * (view.get_meta((load("res://src/boss/arena.gd") as GDScript).WEDGE_FRAME) as Transform3D)
	arena.add_child(holder, true)
	_wedge = holder
	RecipeProps.base("kicker_wedge", holder, Transform3D.IDENTITY)
	view.visible = false


# For the kicker that has just been put up.
func _kicker_shells() -> void:
	RecipeProps.shells("kicker_wedge", _wedge, Transform3D.IDENTITY)


class SlagBowlPhaseRim extends Node3D:
	const VENT_COUNT := 8
	const RIM_R := 65.5
	const RIM_Y := 10.2
	const PHASE_SHUTTER_DEG := [6.0, 36.0, 62.0]
	const STAGGER_SHUTTER_DEG := 70.0

	var _phase := 1
	var _staggered := false
	var _clock := 0.0
	var _shutter_deg := 6.0
	var _vent_mat: StandardMaterial3D
	# What the outlets wear. A lens behind a ball high on the bank stands right among them.
	var _vent_paint: ShaderMaterial
	var _shutters: Array[Node3D] = []
	var _core_mesh: ArrayMesh

	func _ready() -> void:
		if AppShell.headless() or _vent_mat == null or _core_mesh == null:
			return
		var warm_mat := _vent_paint.duplicate() as ShaderMaterial
		warm_mat.set_shader_parameter("glow", Palette.AMBER)
		warm_mat.set_shader_parameter("energy", 1.0)
		var warm := MeshInstance3D.new()
		warm.name = "RimVentGlowWarm"
		warm.process_mode = Node.PROCESS_MODE_DISABLED
		warm.position = Vector3(0.0, -10000.0, 0.0)
		warm.mesh = _core_mesh
		warm.material_override = warm_mat
		warm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warm.extra_cull_margin = 16384.0
		add_child(warm)
		_drop_warm_later(warm)

	func _drop_warm_later(node: Node3D) -> void:
		var tree := get_tree()
		if tree == null:
			return
		for _i in 3:
			await tree.process_frame
		if is_instance_valid(node):
			node.queue_free()

	func build(mesh_cache: Dictionary) -> void:
		var housing_mat := Palette.solid(Palette.CHARCOAL.lightened(0.06))
		housing_mat.resource_name = "foundry_steel"
		housing_mat.vertex_color_use_as_albedo = true
		housing_mat.roughness = 0.62
		housing_mat.metallic = 0.42
		_vent_mat = Palette.solid(Palette.AMBER, 0.0)
		_vent_mat.resource_name = "slag_glow"
		_vent_mat.vertex_color_use_as_albedo = true
		_vent_paint = ClearViewProps.material(_vent_mat)
		var housing_paint := ClearViewProps.material(housing_mat)
		var housing_mesh := _cached(mesh_cache, "bowl_crucible_housing", func(st: SurfaceTool):
			_box(st, Vector3.ZERO, Vector3(3.2, 1.8, 1.4), 0.12))
		housing_mesh.surface_set_material(0, housing_mat)
		var core_mesh := _cached(mesh_cache, "bowl_crucible_core", func(st: SurfaceTool):
			_box(st, Vector3.ZERO, Vector3(2.4, 1.1, 0.45), 0.06))
		core_mesh.surface_set_material(0, _vent_mat)
		_core_mesh = core_mesh
		var shutter_mesh := _cached(mesh_cache, "bowl_crucible_shutter", func(st: SurfaceTool):
			_box(st, Vector3.ZERO, Vector3(2.5, 0.56, 0.18), 0.04))
		shutter_mesh.surface_set_material(0, housing_mat)
		var housings := _vent_batch("OutletHousings", housing_mesh, housing_paint)
		var cores := _vent_batch("OutletGlow", core_mesh, _vent_paint)
		var places := outlets()
		_shutters.clear()
		for i in VENT_COUNT:
			var pivot := Node3D.new()
			pivot.name = "BowlRimVent%d" % i
			pivot.transform = places[i]
			add_child(pivot)
			housings.set_instance_transform(i, pivot.transform)
			cores.set_instance_transform(i, pivot.transform.translated_local(Vector3(0.0, 0.0, 0.55)))
			for sgn in [-1.0, 1.0]:
				var leaf := MeshInstance3D.new()
				leaf.name = "ShutterTop" if sgn > 0.0 else "ShutterBottom"
				leaf.mesh = shutter_mesh
				leaf.material_override = housing_paint
				leaf.position = Vector3(0.0, sgn * 0.48, 0.80)
				leaf.set_meta("sign", sgn)
				leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pivot.add_child(leaf)
				_shutters.append(leaf)
		_apply(0.0)

	# Where the outlets stand, from the middle of the bowl.
	static func outlets() -> Array[Transform3D]:
		var out: Array[Transform3D] = []
		for i in VENT_COUNT:
			var angle := TAU * float(i) / float(VENT_COUNT) + PI / 8.0
			out.append(Transform3D(Basis(Vector3.UP, atan2(-cos(angle), -sin(angle))), Vector3(cos(angle) * RIM_R, RIM_Y, sin(angle) * RIM_R)))
		return out

	func _vent_batch(label: String, mesh: Mesh, material: Material) -> MultiMesh:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = VENT_COUNT
		var view := MultiMeshInstance3D.new()
		view.name = label
		view.multimesh = batch
		view.material_override = material
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)
		return batch

	func bind(events) -> void:
		if events == null:
			return
		if events.has_signal("fight_phase_changed"):
			events.fight_phase_changed.connect(_on_phase)
		if events.has_signal("posture_changed"):
			events.posture_changed.connect(_on_posture)
		if events.has_signal("boss_defeated"):
			events.boss_defeated.connect(func(): set_phase_state(1, false))

	func _on_phase(fight_id: String, next: int, _phases: int) -> void:
		if fight_id != Yard.FIGHT_ID:
			return
		set_phase_state(clampi(next, 1, 3), _staggered)

	func _on_posture(_target, _posture, staggered: bool) -> void:
		set_phase_state(_phase, staggered)

	func set_phase_state(phase_val: int, staggered_val: bool) -> void:
		_phase = clampi(phase_val, 1, 3)
		_staggered = staggered_val
		_apply(0.0)

	func phase_visual_state() -> Dictionary:
		return {
			"phase": _phase,
			"staggered": _staggered,
			"shutter_deg": _shutter_deg,
			"vent_energy": _vent_mat.emission_energy_multiplier if _vent_mat != null else 0.0,
			"vent_count": VENT_COUNT,
		}

	func _process(delta: float) -> void:
		if _phase == 1 and not _staggered:
			return
		_apply(delta)

	func _apply(delta: float) -> void:
		var calm := MotionPrefs.reduced_motion
		if not calm:
			_clock += delta * (0.6 if _staggered else (1.0 + 0.45 * float(_phase - 1)))
		var wave := 0.0 if calm else sin(_clock * TAU * 1.3)
		var amp := 0.10 if FlashGuard.on else 0.26
		_shutter_deg = STAGGER_SHUTTER_DEG if _staggered else float(PHASE_SHUTTER_DEG[_phase - 1])
		var rad := deg_to_rad(_shutter_deg + (0.0 if calm else 3.0 * wave))
		for leaf in _shutters:
			var sgn: float = float(leaf.get_meta("sign"))
			leaf.rotation.x = -sgn * rad
		var col := Palette.ANCIENT if _staggered else Palette.AMBER
		var lit := _phase > 1 or _staggered
		var energy := FlashGuard.spike(1.4, 3.4) if _staggered else (0.0 if _phase == 1 else (1.85 if _phase == 2 else FlashGuard.spike(1.8, 3.6)))
		if _vent_mat != null:
			_vent_mat.emission_enabled = lit
			_vent_mat.albedo_color = col
			_vent_mat.emission = col
			_vent_mat.emission_energy_multiplier = FlashGuard.spike(energy, energy * (1.0 + amp * wave))
			_vent_paint.set_shader_parameter("paint", col)
			_vent_paint.set_shader_parameter("glow", col)
			_vent_paint.set_shader_parameter("energy", _vent_mat.emission_energy_multiplier if lit else 0.0)

	static func _cached(cache: Dictionary, key: String, builder: Callable) -> ArrayMesh:
		if cache.has(key):
			return cache[key]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.call(st)
		st.generate_normals()
		st.generate_tangents()
		var mesh := st.commit()
		cache[key] = mesh
		return mesh

	static func _box(st: SurfaceTool, center: Vector3, size: Vector3, bevel: float) -> void:
		var h := size * 0.5
		var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.3)
		var xi := h.x - b
		var yi := h.y - b
		var zi := h.z - b
		_q(st, center + Vector3(-xi, -yi, h.z), center + Vector3(xi, -yi, h.z), center + Vector3(xi, yi, h.z), center + Vector3(-xi, yi, h.z))
		_q(st, center + Vector3(xi, -yi, -h.z), center + Vector3(-xi, -yi, -h.z), center + Vector3(-xi, yi, -h.z), center + Vector3(xi, yi, -h.z))
		_q(st, center + Vector3(h.x, -yi, zi), center + Vector3(h.x, -yi, -zi), center + Vector3(h.x, yi, -zi), center + Vector3(h.x, yi, zi))
		_q(st, center + Vector3(-h.x, -yi, -zi), center + Vector3(-h.x, -yi, zi), center + Vector3(-h.x, yi, zi), center + Vector3(-h.x, yi, -zi))
		_q(st, center + Vector3(-xi, h.y, zi), center + Vector3(xi, h.y, zi), center + Vector3(xi, h.y, -zi), center + Vector3(-xi, h.y, -zi))
		_q(st, center + Vector3(-xi, -h.y, -zi), center + Vector3(xi, -h.y, -zi), center + Vector3(xi, -h.y, zi), center + Vector3(-xi, -h.y, zi))

	static func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		for v in [a, b, c, a, c, d]:
			st.set_color(Color("5c5852"))
			st.set_uv(Vector2(v.x, v.y))
			st.add_vertex(v)
