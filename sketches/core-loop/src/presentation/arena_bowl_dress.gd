extends RefCounted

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


static var _ahead := {}
static var _reading := {}
static var _requested := {}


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
	return true


static func drop_ahead() -> void:
	_ahead.clear()
	for path in _requested:
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_get(path)
	_requested.clear()
	_drop_reading()


static func _drop_reading() -> void:
	if not _reading.is_empty() and is_instance_valid(_reading.scene):
		_reading.scene.free()
	_reading = {}


static func _read(path: String):
	if not ResourceLoader.exists(path):
		return null
	if AppShell.headless():
		return load(path) as PackedScene
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(path)
		_requested[path] = true
		return false
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	_requested.erase(path)
	return ResourceLoader.load_threaded_get(path) as PackedScene if status == ResourceLoader.THREAD_LOAD_LOADED else null


static func _kits() -> Array:
	return [[asset_dir.path_join("arena_bowl_foundry.glb"), FOUNDRY_PARTS], [spillway_dir.path_join("clutter_kit.glb"), SPILLWAY_PARTS],
		[asset_dir.path_join("arena_bowl_yard.glb"), YARD_PARTS + GLOW_PARTS + CREW_PARTS]]


static func build(arena: Node3D) -> Node3D:
	var builder := new()
	var kits := _kits()
	var foundry: Dictionary = _ahead[kits[0][0]] if _ahead.has(kits[0][0]) else builder._parts(kits[0][0], kits[0][1])
	var stone: Dictionary = _ahead[kits[1][0]] if _ahead.has(kits[1][0]) else builder._parts(kits[1][0], kits[1][1])
	var yard: Dictionary = _ahead[kits[2][0]] if _ahead.has(kits[2][0]) else builder._parts(kits[2][0], kits[2][1])
	_ahead.clear()
	_drop_reading()
	if foundry.is_empty() or stone.is_empty():
		push_warning("arena_bowl_dress: missing or malformed foundry/Spillway kit; Slag Bowl keeps its greybox")
		return null
	var dressing := Node3D.new()
	dressing.name = "ArenaBowlDress"
	var inward: float = 1.0 - SURFACE_STANDOFF_M / float((load("res://src/boss/arena.gd") as GDScript).BANK_R)
	var standoff := Transform3D(Basis.from_scale(Vector3(inward, 1.0, inward)), Vector3(0.0, SURFACE_STANDOFF_M, 0.0))
	for part in FOUNDRY_PARTS:
		var local: Transform3D = foundry[part].local
		builder._view(dressing, part, foundry[part].mesh, standoff * local if ON_BOWL_PARTS.has(part) else local, not FLAT_FOUNDRY_PARTS.has(part))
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
		stone_xfs[part].append(placement * stone[part].local)
	for part in SPILLWAY_PARTS:
		var xfs: Array = stone_xfs[part]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = stone[part].mesh
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "RimStone_%s" % part
		mmi.multimesh = mm
		mmi.set_meta("rim_xfs", xfs)
		rubble.add_child(mmi)
	if yard.is_empty():
		push_warning("arena_bowl_dress: missing or malformed arena_bowl_yard.glb; Slag Bowl dresses without its Fleet yard")
	else:
		builder._yard(dressing, yard)
	var phase_rim := SlagBowlPhaseRim.new()
	phase_rim.name = "SlagBowlPhaseRim"
	dressing.add_child(phase_rim)
	phase_rim.build(_rim_mesh_cache)
	arena.add_child(dressing)
	builder._surfaces(arena)
	River.new().build(arena)
	return dressing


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


func _yard(dressing: Node3D, parts: Dictionary) -> void:
	var yard: Node3D = Yard.new()
	yard.name = "FleetYard"
	dressing.add_child(yard)
	for part in YARD_PARTS:
		_view(yard, part, parts[part].mesh, parts[part].local)
		if part != "CupolaFurnaces":
			(yard.get_node(part) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	yard.melt_material = _slot_material("slag_glow")
	for part in GLOW_PARTS:
		_view(yard, part, parts[part].mesh, parts[part].local)
		var view := yard.get_node(part) as MeshInstance3D
		view.material_override = yard.melt_material
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		multi.mesh = parts[kind].mesh
		multi.instance_count = rests[kind].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, rests[kind][i])
			multi.set_instance_color(i, tints[kind][i])
		var crowd := MultiMeshInstance3D.new()
		crowd.name = kind + "s"
		crowd.multimesh = multi
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		yard.add_child(crowd)
		yard.seat(crowd, rests[kind])
	var font := load(SIGN_FONT) as Font
	yard.ledger_line = _sign(yard, font, {"name": "LedgerLine", "angle": LEDGER_ANGLE, "r": LEDGER_R - 0.5, "y": DECK_Y + 10.5,
		"size": 230, "text": "", "lit": true})
	yard.ledger_caption = _sign(yard, font, {"name": "LedgerCaption", "angle": LEDGER_ANGLE, "r": LEDGER_R - 0.5,
		"y": DECK_Y + 7.35, "size": 96, "text": "", "lit": true})
	for row in SIGNS:
		_sign(yard, font, row)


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


func _surfaces(arena: Node3D) -> void:
	var floor_mat := _slot_material("foundry_steel")
	floor_mat.resource_name = "bowl_cast_floor"
	floor_mat.albedo_color = Color("56594f")
	floor_mat.albedo_texture = Palette.look_texture("riveted-gyro-metal", true)
	floor_mat.roughness = 0.93
	floor_mat.uv1_scale = Vector3.ONE / 9.0
	var bank_mat := Palette.ground_material().duplicate() as ShaderMaterial
	bank_mat.resource_name = "bowl_sandstone_bank"
	bank_mat.set_shader_parameter("cliff_only", true)
	bank_mat.set_shader_parameter("local_pattern", true)
	var wall_mat := _slot_material("foundry_steel")
	wall_mat.resource_name = "bowl_rusted_rim"
	wall_mat.albedo_color = Color("84604b")
	var ramp_mat := _slot_material("foundry_copper")
	ramp_mat.resource_name = "bowl_cast_ramps"
	ramp_mat.albedo_color = Palette.COPPER
	var mast_mat := _slot_material("foundry_steel")
	mast_mat.resource_name = "bowl_crane_masts"
	mast_mat.albedo_color = Palette.MAST_STEEL
	var ramps: Array[Transform3D] = []
	var rules := load("res://src/boss/arena.gd") as GDScript
	for view: MeshInstance3D in arena.get_children().filter(func(n): return n is MeshInstance3D):
		match view.get_meta("bowl_surface", ""):
			"Floor": view.material_override = floor_mat
			"Bank":
				view.material_override = bank_mat
				River.line_bank(view)
			"RimWall":
				view.material_override = wall_mat
				var ribs := IndustrialKit.new()
				var radius := view.mesh.get_aabb().size.x * 0.5
				for i in 32:
					var radial := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 32.0)
					ribs.pier(radial * radius + Vector3.UP * 10.0, -0.4, 1.45)
				ribs.mount(view, "RimButtresses", "sluice")
			"Ramp":
				view.material_override = ramp_mat
				ramps.append(view.transform * (view.get_meta(rules.WEDGE_FRAME) as Transform3D))
			"Kicker":
				view.material_override = ramp_mat
				_kicker(arena, view)
			"Mast", "Crossbar":
				view.material_override = mast_mat
				if view.get_meta("bowl_surface") == "Crossbar":
					var crane := IndustrialKit.new()
					crane.pier(Vector3.ZERO, -view.position.y - 0.4, 0.88)
					for side: float in [-1, 1]:
						IndustrialKit.beam(crane.steel, Vector3.DOWN * 3, Vector3.RIGHT * side * 3.1, 0.32)
					crane.mount(view, "BoomBraces", "sluice")
	if not ramps.is_empty():
		_ramp_cheeks(arena, ramps, rules)


func _ramp_cheeks(arena: Node3D, ramps: Array[Transform3D], rules: GDScript) -> void:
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
			Props.bevel_box(kit.paint, at + Vector3.RIGHT * side * 0.28, Vector3.ONE * 0.24)
			if i % 2 == 0:
				IndustrialKit.beam(kit.steel, at, at - Vector3.UP * at.y, 0.35)
		for step: float in [0.3, 0.53, 0.76]:
			var tip := Vector3(0, rise, run) * step + Vector3.UP * 0.04
			var tail := tip + Vector3(side * 2.35, -rise * 0.1, -run * 0.1)
			IndustrialKit.beam(kit.paint, tail, tip, 0.32)
	kit.steel.set_material(Props.weathered_material(Palette.STEEL, 0.45, 0.7))
	kit.paint.set_material(Props.weathered_material(Palette.SAND, 0.7, 0.12))
	var mesh := kit.steel.commit()
	kit.paint.commit(mesh)
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, ClearViewProps.material(mesh.surface_get_material(i)))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = ramps.size()
	for i in ramps.size():
		batch.set_instance_transform(i, ramps[i])
	var view := MultiMeshInstance3D.new()
	view.name = "RivetedRampChevrons"
	view.multimesh = batch
	arena.add_child(view)


func _kicker(arena: Node3D, view: MeshInstance3D) -> void:
	var holder := Node3D.new()
	holder.name = "KickerWedge"
	holder.transform = view.transform * (view.get_meta((load("res://src/boss/arena.gd") as GDScript).WEDGE_FRAME) as Transform3D)
	arena.add_child(holder, true)
	RecipeProps.base("kicker_wedge", holder, Transform3D.IDENTITY)
	RecipeProps.shells("kicker_wedge", holder, Transform3D.IDENTITY)
	view.visible = false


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
	var _shutters: Array[Node3D] = []
	var _core_mesh: ArrayMesh

	func _ready() -> void:
		if AppShell.headless() or _vent_mat == null or _core_mesh == null:
			return
		var warm_mat := _vent_mat.duplicate() as StandardMaterial3D
		warm_mat.emission_enabled = true
		warm_mat.emission = Palette.AMBER
		warm_mat.emission_energy_multiplier = 1.0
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
		var housings := _vent_batch(housing_mesh, housing_mat)
		var cores := _vent_batch(core_mesh, _vent_mat)
		_shutters.clear()
		for i in VENT_COUNT:
			var angle := TAU * float(i) / float(VENT_COUNT) + PI / 8.0
			var pivot := Node3D.new()
			pivot.name = "BowlRimVent%d" % i
			pivot.position = Vector3(cos(angle) * RIM_R, RIM_Y, sin(angle) * RIM_R)
			pivot.basis = Basis(Vector3.UP, atan2(-cos(angle), -sin(angle)))
			add_child(pivot)
			housings.set_instance_transform(i, pivot.transform)
			cores.set_instance_transform(i, pivot.transform.translated_local(Vector3(0.0, 0.0, 0.55)))
			for sgn in [-1.0, 1.0]:
				var leaf := MeshInstance3D.new()
				leaf.name = "ShutterTop" if sgn > 0.0 else "ShutterBottom"
				leaf.mesh = shutter_mesh
				leaf.material_override = housing_mat
				leaf.position = Vector3(0.0, sgn * 0.48, 0.80)
				leaf.set_meta("sign", sgn)
				leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pivot.add_child(leaf)
				_shutters.append(leaf)
		_apply(0.0)

	func _vent_batch(mesh: Mesh, material: Material) -> MultiMesh:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = VENT_COUNT
		var view := MultiMeshInstance3D.new()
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
		var col := Palette.ANCIENT if _staggered else Palette.AMBER.lerp(Palette.HAZARD, 0.35 * float(_phase - 1))
		var lit := _phase > 1 or _staggered
		var energy := FlashGuard.spike(1.4, 3.4) if _staggered else (0.0 if _phase == 1 else (1.85 if _phase == 2 else FlashGuard.spike(1.8, 3.6)))
		if _vent_mat != null:
			_vent_mat.emission_enabled = lit
			_vent_mat.albedo_color = col
			_vent_mat.emission = col
			_vent_mat.emission_energy_multiplier = FlashGuard.spike(energy, energy * (1.0 + amp * wave))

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
