extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Palette := preload("res://src/core/palette.gd")
# What burns on him burns warm orange. Red belongs to the warning alone.
const FIRE := Color("ff8a2a")
const Target := preload("res://src/boss/boss_target.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const BrindleBreach := preload("res://src/boss/brindle_breach.gd")
const CraneBoom := preload("res://src/boss/crane_boom.gd")
const CraneDrive := preload("res://src/boss/crane_drive.gd")
const CraneField := preload("res://src/boss/crane_field.gd")
const CraneScorch := preload("res://src/boss/crane_scorch.gd")
const FurnacePressure := preload("res://src/boss/furnace_pressure.gd")
const PaintAhead := preload("res://src/core/paint_ahead.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const PropMotionRig := preload("res://src/presentation/prop_motion_rig.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const HULL := Vector3(9.0, 5.0, 14.0)
const DECK := 5.0
const CAP_SPOTS := [Vector3(0.0, 5.4, -4.5), Vector3(-2.6, 5.4, 0.8), Vector3(2.6, 5.4, 0.8)]
const CRANE_PIVOTS := [Vector3(-4.5, 7.5, -2.0), Vector3(4.5, 7.5, 2.0)]
const MAGNET_REST := 6.0
const MAGNET_HANG := 4.5
const SWING_SPEED := 60.0
const WINCH_SPEED := 48.0
const REWIND_SECONDS := 0.62
const CAP_SIZE := Vector3(2.2, 0.8, 2.2)
const PLATE_REACH := 160.0
const PLATE_LIFT := DECK + 4.0
const CUTAWAY_TRANSPARENCY := 0.88
const CUTAWAY_COLUMN := 12.0
const CUTAWAY_MARGIN := 1.0
const MODEL := "res://assets/models/bosses/boss_brindle.glb"
const SCOOTER_MODEL := "res://assets/models/bosses/boss_brindle_scooter.glb"
static var model_path := MODEL
static var scooter_path := SCOOTER_MODEL
static var _phase_mesh_cache := {}
static var _cutaway_mat: StandardMaterial3D


static func reset_for_tests() -> void:
	drop_ahead()
	model_path = MODEL
	scooter_path = SCOOTER_MODEL
	_phase_mesh_cache.clear()
	_cutaway_mat = null
	_claims.clear()


static func _cutaway_material() -> StandardMaterial3D:
	if _cutaway_mat == null:
		_cutaway_mat = StandardMaterial3D.new()
		_cutaway_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cutaway_mat.albedo_color = Color(Palette.CHARCOAL, 1.0 - CUTAWAY_TRANSPARENCY)
		_cutaway_mat.roughness = 0.7
		Palette.fade_scenery(_cutaway_mat)
		_cutaway_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _cutaway_mat
const BODY_PARTS := ["Hull", "BowRam", "CockpitShield", "CraneMasts", "CraneElbowPort", "CraneElbowStarboard", "DeckDressing", "HatchL", "HatchR",
	"Armour0", "Armour1", "Armour2", "Armour3"]
const DRUMS := ["DrumL0", "DrumL1", "DrumL2", "DrumL3", "DrumR0", "DrumR1", "DrumR2", "DrumR3"]
const MODEL_PARTS := ["Hull", "CockpitShield", "CraneMasts", "CranePort", "CraneStarboard", "CableSpans", "MagnetSocketPort",
	"MagnetSocketStarboard", "MagnetPort", "MagnetStarboard", "Cap0", "Cap1", "Cap2", "Armour0", "Armour1", "Armour2", "Armour3"]

var hull
var magnets: Array = []
var caps: Array = []
var heading := Vector3.FORWARD
var plate: WorldPrompt

var _cables: Array = []
var _deck: Node3D
var _guide_frame := Transform3D.IDENTITY
var _counterweight := Vector3.ZERO
var _buckle := 0.0
var _jolt := INF
var _carriage: MeshInstance3D
var _rollers := []
var _struts: Array[MeshInstance3D] = []
var _booms: Array[CraneBoom] = []
var _drive: CraneDrive
var _breach: BrindleBreach
var _fields: Array[CraneField] = []
var _scorches: Array[CraneScorch] = []
var _magnet_mats: Array = []
var _cap_meshes: Array = []
var _plates: Array = []
var _cockpit: MeshInstance3D
var _hull_prim_mat: StandardMaterial3D
var model: Node3D
var _prims: Array = []
var _anim: AnimationPlayer
var _cue_key := ""
var _plate_mats: Array = []
var _cap_mats: Array = []
var _model_cranes: Array = []
var _model_armour: Array = []
var _model_magnets: Array = []
var _model_magnet_meshes: Array = []
var _model_bow_ram: MeshInstance3D
var _model_hull: MeshInstance3D
var _model_shield: Node3D
var _bracing := false
var _revving := false
var _strike_flash_left := 0.0
var _strike_flash_duration := 0.22
var _strike_flash_color := FIRE
var _pending_hides := {}
var _drawn_parts: Array = []
var _camera_bodies: Array = []
var _cutaway_saved := {}
var _shoved_rider: Node3D
var _magnet_visuals: Array = []
var _magnet_rigs: Array[PropMotionRig] = []
var _magnet_prev_pos: Array[Vector3] = []
var _magnet_pos_ready: Array[bool] = []
var _boss
var _phase := 1
var _staggered := false
var _caps_open := false
var _phase_clock := 0.0
var _cap_vent_shutters: Array = []
var _cap_core_mats: Array[StandardMaterial3D] = []
var _furnace_louvers: Array[Node3D] = []
var _furnace_mat: StandardMaterial3D
var _radiators: Array[Node3D] = []
var _stacks: Array[MeshInstance3D] = []
var _radiator_travel := 0.0
var _radiator_lift := 0.0
var _pressure := FurnacePressure.new()
var _stack_pitch := 0.0
var _exposed_core: Node3D
var _exposed_petals: Array[Node3D] = []
var _exhaust: MeshInstance3D
var _exposed_core_mat: StandardMaterial3D
var _shutter_deg := 8.0
var _cadence_scale := 1.0
const IGNITION_LIFE := 1.45
const RADIATOR_SECONDS := 0.54
const TURN_CLIPS := ["idle_roll", "enter_furnace", "enter_scuttle"]

var _ignition_root: Node3D
var _ignition_col: MeshInstance3D
var _ignition_col_mat: ShaderMaterial
var _ignition_ring: MeshInstance3D
var _ignition_ring_mat: ShaderMaterial
var _ignition_sparks: MeshInstance3D
var _ignition_sparks_mat: ShaderMaterial
var _ignition_t := -1.0
# What is left of his change into the next phase: the clip, in its own seconds, and the fire or the chimneys.
var _turn_clip := 0.0
var _turn_fire := 0.0
var _cutaway_warmed := false
var _geometry_step := 0


func build(boss) -> void:
	while not prepare_geometry_step(boss):
		pass
	_build_camera_bodies()
	_trim_small_shadows()
	HordeCover.register_hull(self)


func prepare_geometry_step(boss) -> bool:
	match _geometry_step:
		0: _build_hull(boss)
		1: _build_cranes(boss)
		2: _dress()
		3: _build_phase_assemblies()
		4: _build_ignition_fx()
		5: _finish_rigging()
		_: return true
	_geometry_step += 1
	return false


func _build_hull(boss) -> void:
	name = "Requisition"
	_boss = boss
	_deck = Node3D.new()
	_deck.name = "Suspension"
	add_child(_deck)
	hull = Target.new()
	# The sign at the edge of the picture leads to the machine. With the face of the admiral, who hangs in plain sight and
	# cannot be hurt, it seemed to mean him.
	hull.set_meta("head", "rogue_crane")
	hull.setup(boss, "hull", "hull", HULL, Vector2(6.0, 3.0))
	hull.position = Vector3.UP * HULL.y * 0.5
	add_child(hull)
	hull.body_boxes = drawn_boxes
	_hull_prim_mat = Palette.solid(Palette.RUST)
	_hull_prim_mat.emission_enabled = true
	_hull_prim_mat.emission = FIRE
	_hull_prim_mat.emission_energy_multiplier = 0.0
	_craft_part(hull, EnemyBossCraft.brindle_hull_mesh(HULL), _hull_prim_mat, Vector3.ZERO, "BrindleHullCraft")
	for side in [-1.0, 1.0]:
		for z in [-3.5, 3.5]:
			var plate_mat := EnemyBossCraft.brindle_armour_material(Target.SLATE)
			hull.tint_with(plate_mat)
			_plate_mats.append(plate_mat)
			var plate_size := Vector3(0.4, 3.2, 6.0)
			var plate_at := Vector3(side * (HULL.x * 0.5 + 0.2), 0.3, z)
			_plates.append(_craft_part(hull, EnemyBossCraft.brindle_armour_plate(plate_size), plate_mat, plate_at, "BrindleArmourCraft"))
	_cockpit = _craft_part(self, EnemyBossCraft.brindle_cockpit_canopy(Vector3(3.0, 2.2, 3.0)), Palette.water(Palette.ARC), Vector3(0.0, DECK + 1.1, 4.8), "BrindleCockpitCraft")
	_craft_part(self, EnemyBossCraft.brindle_cockpit_console(Vector3(1.2, 1.0, 1.0)), EnemyBossCraft.craft_shader_material("brindle_console", "plasma_conduit_core", Palette.CHARCOAL, Palette.COPPER, 0.62, 0.35, Palette.AMBER, 0.9), Vector3(0.0, DECK + 1.0, 4.8), "BrindleConsoleCraft")
	for i in CAP_SPOTS.size():
		var cap = Target.new()
		cap.setup(boss, "cap", "cap_%d" % (i + 1), CAP_SIZE, Vector2(1.2, 1.2))
		cap.position = CAP_SPOTS[i]
		add_child(cap)
		var mat := Palette.solid(Palette.CHARCOAL)
		cap.tint_with(mat)
		_cap_mats.append(mat)
		_cap_meshes.append(_craft_part(cap, EnemyBossCraft.brindle_vent_cap(1.1, CAP_SIZE.y), mat, Vector3.ZERO, "BrindleCapCraft%d" % i))
		caps.append(cap)


func _build_cranes(boss) -> void:
	for i in CRANE_PIVOTS.size():
		_craft_part(self, EnemyBossCraft.brindle_crane_post(Vector3(0.8, 3.0, 0.8)), EnemyBossCraft.craft_shader_material("brindle_crane_post", "oxidized_hull_plating", Palette.COPPER, Palette.RUST, 0.64, 0.40), CRANE_PIVOTS[i] - Vector3.UP * 1.5, "BrindleCranePost%d" % i)
		var magnet = Target.new()
		magnet.setup(boss, "magnet", "magnet_%s" % ["port", "starboard"][i], Vector3.ZERO, Vector2(1.5, 1.5))
		add_child(magnet)
		var mat := Palette.solid(Palette.VERDIGRIS)
		mat.emission_enabled = true
		mat.emission = FIRE
		mat.emission_energy_multiplier = 0.0
		_magnet_mats.append(mat)
		var mag_visual: MeshInstance3D
		mag_visual = _craft_part(magnet, EnemyBossCraft.brindle_magnet_housing(1.4, 0.9), mat, Vector3.ZERO, "BrindleMagnetCraft%d" % i)
		_magnet_visuals.append(mag_visual)
		magnets.append(magnet)
		var field := CraneField.new()
		magnet.add_child(field)
		_fields.append(field)
		var scorch := CraneScorch.new()
		scorch.name = "Scorch%d" % i
		scorch.mesh = _cached_phase_mesh("crane_scorch", CraneScorch.build)
		add_child(scorch)
		_scorches.append(scorch)
		var boom := CraneBoom.new()
		boom.name = "Boom%d" % i
		boom.mesh = _cached_phase_mesh("crane_boom", CraneBoom.build)
		add_child(boom)
		_booms.append(boom)
		var cable := MeshInstance3D.new()
		cable.name = "CableSpan%d" % i
		cable.mesh = _cable_mesh()
		var cable_mat := Palette.solid(Palette.CHARCOAL)
		cable_mat.vertex_color_use_as_albedo = true
		Palette.surface_grain(cable_mat)
		cable.material_override = cable_mat
		add_child(cable)
		_cables.append(cable)


func _finish_rigging() -> void:
	if _model_hull != null:
		_build_suspension()
	_bind_magnet_rigs()
	plate = WorldPrompt.new()
	plate.name = "BrindlePlate"
	plate.owner_placed = true
	plate.visible = false
	plate.attach(self, Vector3.UP * PLATE_LIFT, PLATE_REACH)
	add_child(plate)


func _trim_small_shadows() -> void:
	var keep := {"Admiral": true, "Hull": true, "DeckDressing": true, "WindingHouse": true, "Winch0": true, "Winch1": true, "BowRam": true, "CockpitShield": true, "CraneMasts": true}
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and not keep.has(String(n.name)):
			var mi := n as MeshInstance3D
			if mi.mesh != null and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				var sz := mi.get_aabb().size
				if maxf(sz.x, maxf(sz.y, sz.z)) < 1.8:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for c in n.get_children():
			stack.append(c)
	_apply_phase_visuals(0.0)
	_warm_cutaway_views()


func _ready() -> void:
	_warm_cutaway_views()


func _warm_cutaway_views() -> void:
	if _cutaway_warmed or AppShell.headless() or not is_inside_tree() or _camera_bodies.is_empty():
		return
	_cutaway_warmed = true
	var holder := Node3D.new()
	holder.name = "BrindleCutawayWarm"
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.position = Vector3(0.0, -10000.0, 0.0)
	var seen := {}
	var pairs := []
	for row in _camera_bodies:
		for mesh in row[4]:
			if not (mesh is MeshInstance3D):
				continue
			var mi := mesh as MeshInstance3D
			var id := mi.get_instance_id()
			if seen.has(id) or mi.mesh == null:
				continue
			seen[id] = true
			var copy := MeshInstance3D.new()
			copy.mesh = mi.mesh
			copy.skin = mi.skin
			copy.material_override = _cutaway_material()
			copy.material_overlay = mi.material_overlay
			copy.cast_shadow = mi.cast_shadow
			copy.extra_cull_margin = 16384.0
			var skel: Node = mi.get_node_or_null(mi.skeleton) if mi.skeleton != NodePath() else null
			holder.add_child(copy)
			if skel is Skeleton3D:
				pairs.append([copy, skel])
	if holder.get_child_count() == 0:
		holder.free()
		return
	add_child(holder)
	for pair in pairs:
		(pair[0] as MeshInstance3D).skeleton = (pair[0] as MeshInstance3D).get_path_to(pair[1] as Node)
	_drop_cutaway_warm_later(holder)


func _drop_cutaway_warm_later(holder: Node3D) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for _i in 3:
		await tree.process_frame
	if is_instance_valid(holder):
		holder.queue_free()


func _build_camera_bodies() -> void:
	drawn_boxes()
	for part in _drawn_parts:
		if part[0] in _cables or part[0] is CraneBoom:
			continue
		var body := ChaseCamera.camera_body()
		body.name = "CameraBox"
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		body.add_child(shape)
		add_child(body)
		_camera_bodies.append([body, part[0], part[1], Vector3.ZERO, part[2] if part.size() > 2 else [part[0]]])
	_follow_drawn_parts()


func follow_shoved_rider(rider: Node3D) -> void:
	_shoved_rider = rider
	_follow_drawn_parts()


func _physics_process(delta: float) -> void:
	_follow_drawn_parts()
	step_magnet_motion(delta)
	_step_strike_flash(delta)
	if is_instance_valid(_boss):
		if _boss.get("phase") != null:
			var bp := clampi(int(_boss.phase), 1, 3)
			if bp != _phase:
				if bp == 2 and _phase == 1:
					_ignition_t = 0.0
				elif bp == 1:
					_ignition_t = -1.0
				_phase = bp
		if _boss.has_method("staggered"):
			_staggered = bool(_boss.staggered())
	_apply_phase_visuals(delta)


func _bind_magnet_rigs() -> void:
	_magnet_rigs.clear()
	_magnet_prev_pos.clear()
	_magnet_pos_ready.clear()
	for i in magnets.size():
		var visual: Node3D = null
		if model != null and i < _model_magnet_meshes.size() and is_instance_valid(_model_magnet_meshes[i]):
			visual = _model_magnet_meshes[i] as Node3D
		elif i < _magnet_visuals.size() and is_instance_valid(_magnet_visuals[i]):
			visual = _magnet_visuals[i] as Node3D
		var rig := PropMotionRig.new()
		if visual != null and PropMotionRig.is_visual_pivot(visual):
			rig.add_part("magnet_%d" % i, visual, {
				"sway": true,
				"sway_stiffness": 22.0,
				"sway_damping": 4.4,
				"sway_gain": 0.036,
				"sway_max_rad": 0.38,
				"sway_ambient_amp": 0.028,
				"sway_ambient_hz": 0.42,
				"sway_phase": float(i) * PI * 0.5,
				"jolt_stiffness": 135.0,
				"jolt_damping": 11.5,
				"jolt_max_offset": 0.28,
				"jolt_rot_gain": 0.48,
			})
			var target_node = magnets[i]
			if target_node != null and target_node.has_signal("struck_impulse"):
				target_node.struck_impulse.connect(func(dir: Vector3, strength: float):
					rig.apply_impulse(dir, strength))
		_magnet_rigs.append(rig)
		_magnet_prev_pos.append(Vector3.ZERO)
		_magnet_pos_ready.append(false)


func _reduced_motion() -> bool:
	return MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0


func step_magnet_motion(delta: float) -> void:
	var dt := maxf(delta, 0.0001)
	var calm := _reduced_motion()
	for i in mini(magnets.size(), _magnet_rigs.size()):
		var rig: PropMotionRig = _magnet_rigs[i]
		rig.reduced_motion = calm
		var cur_pos: Vector3 = (magnets[i] as Node3D).global_position
		var vel := Vector3.ZERO
		if _magnet_pos_ready[i]:
			vel = (cur_pos - _magnet_prev_pos[i]) / dt
		_magnet_prev_pos[i] = cur_pos
		_magnet_pos_ready[i] = true
		rig.step(delta, vel)


func magnet_motion_rig(i: int) -> PropMotionRig:
	return _magnet_rigs[i] if i >= 0 and i < _magnet_rigs.size() else null


func is_cutaway(mesh: MeshInstance3D) -> bool:
	return is_instance_valid(mesh) and _cutaway_saved.has(mesh.get_instance_id())


func _set_mesh_cutaway(mesh: MeshInstance3D, covering: bool) -> void:
	if not is_instance_valid(mesh):
		return
	var id := mesh.get_instance_id()
	if covering:
		if not _cutaway_saved.has(id):
			_cutaway_saved[id] = mesh.material_override
		mesh.material_override = _cutaway_material()
	elif _cutaway_saved.has(id):
		mesh.material_override = _cutaway_saved[id]
		_cutaway_saved.erase(id)


func _follow_drawn_parts() -> void:
	for row in _camera_bodies:
		var node: Node3D = row[1]
		var body: AnimatableBody3D = row[0]
		var shape: CollisionShape3D = body.get_child(0)
		var live: bool = is_instance_valid(node) and node.is_visible_in_tree()
		shape.disabled = not live
		if not live:
			continue
		var at: Transform3D = node.global_transform
		var box: AABB = row[2]
		var scale := at.basis.get_scale().abs()
		body.global_transform = Transform3D(at.basis.orthonormalized(), at * box.get_center())
		var size := (box.size * scale).max(Vector3.ONE * 0.05)
		if not size.is_equal_approx(row[3]):
			(shape.shape as BoxShape3D).size = size
			row[3] = size
		var covering := false
		if is_instance_valid(_shoved_rider):
			var ball := body.to_local(_shoved_rider.global_position)
			var above := body.to_local(_shoved_rider.global_position + Vector3.UP * CUTAWAY_COLUMN)
			covering = AABB(-size * 0.5, size).grow(CUTAWAY_MARGIN).intersects_segment(ball, above) != null
		var layer := 0 if covering else ChaseCamera.CAMERA_BODY_BIT
		if body.collision_layer != layer:
			body.collision_layer = layer
			for mesh in row[4]:
				if mesh is MeshInstance3D:
					_set_mesh_cutaway(mesh as MeshInstance3D, covering)


static func _cable_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	for band in 6:
		var z0 := -0.5 + band / 6.0
		var z1 := -0.5 + (band + 1) / 6.0
		var r0 := 0.10 if band % 2 == 0 else 0.125
		var r1 := 0.125 if band % 2 == 0 else 0.10
		var v0 := float(band) * 0.75
		var v1 := float(band + 1) * 0.75
		var col := Color.WHITE if band % 2 == 0 else Color(1.4, 1.4, 1.4)
		for side in sides:
			var a := TAU * side / float(sides)
			var b := TAU * (side + 1) / float(sides)
			var u0 := float(side) / float(sides)
			var u1 := float(side + 1) / float(sides)
			var points := [
				Vector3(cos(a) * r0, sin(a) * r0, z0),
				Vector3(cos(b) * r0, sin(b) * r0, z0),
				Vector3(cos(b) * r1, sin(b) * r1, z1),
				Vector3(cos(a) * r1, sin(a) * r1, z1),
			]
			var uvs := [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]
			for index in [0, 2, 1, 0, 3, 2]:
				surface.set_uv(uvs[index])
				surface.set_color(col)
				surface.add_vertex(points[index])
	var r_cap := 0.10
	var c_front := Vector3(0.0, 0.0, -0.5)
	var c_back := Vector3(0.0, 0.0, 0.5)
	for side in sides:
		var a := TAU * side / float(sides)
		var b := TAU * (side + 1) / float(sides)
		var pa0 := Vector3(cos(a) * r_cap, sin(a) * r_cap, -0.5)
		var pb0 := Vector3(cos(b) * r_cap, sin(b) * r_cap, -0.5)
		for row in [[c_front, Vector2(0.5, 0.5)], [pa0, Vector2(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5)], [pb0, Vector2(0.5 + cos(b) * 0.5, 0.5 + sin(b) * 0.5)]]:
			surface.set_uv(row[1])
			surface.set_color(Color.WHITE)
			surface.add_vertex(row[0])
		var pa1 := Vector3(cos(a) * r_cap, sin(a) * r_cap, 0.5)
		var pb1 := Vector3(cos(b) * r_cap, sin(b) * r_cap, 0.5)
		for row in [[c_back, Vector2(0.5, 0.5)], [pb1, Vector2(0.5 + cos(b) * 0.5, 0.5 + sin(b) * 0.5)], [pa1, Vector2(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5)]]:
			surface.set_uv(row[1])
			surface.set_color(Color.WHITE)
			surface.add_vertex(row[0])
	surface.generate_normals()
	surface.generate_tangents()
	return surface.commit()


func drawn_boxes() -> Array:
	if _drawn_parts.is_empty():
		_find_drawn_parts()
	var out: Array = []
	for part in _drawn_parts:
		var node: Node3D = part[0]
		if is_instance_valid(node) and node.is_visible_in_tree():
			out.append([node.global_transform, part[1]])
	return out


func _find_drawn_parts() -> void:
	var nodes: Array = []
	if model != null:
		for part in BODY_PARTS:
			var found := model.find_child(part, true, false)
			if found != null:
				nodes.append(found)
		var fittings := AABB()
		var fitting_meshes := []
		for roller in _rollers:
			var f: VisualInstance3D = roller[0]
			var local: AABB = hull.global_transform.affine_inverse() * f.global_transform * f.get_aabb()
			fittings = local if fitting_meshes.is_empty() else fittings.merge(local)
			fitting_meshes.append(f)
		if not fitting_meshes.is_empty():
			if _carriage != null:
				fitting_meshes.append(_carriage)
				fitting_meshes.append_array(_struts)
			_drawn_parts.append([hull, fittings.grow(0.6), fitting_meshes])
		if _drive != null:
			_drawn_parts.append_array(_drive.casings())
		if _breach != null:
			_drawn_parts.append(_breach.casing())
	else:
		for prim in _prims:
			var owner_piece = prim.get_parent()
			if not (owner_piece is Target) or owner_piece == hull:
				nodes.append(prim)
	nodes.append_array(_cables)
	nodes.append_array(_booms)
	for node in nodes:
		if node is VisualInstance3D and (node as VisualInstance3D).layers != 0:
			var box: AABB = (node as VisualInstance3D).get_aabb()
			if box.size != Vector3.ZERO:
				_drawn_parts.append([node, box])


func move_to(at: Vector3, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() > 0.01:
		heading = flat.normalized()
	global_transform = Transform3D(Basis.looking_at(heading, Vector3.UP), at)
	if is_instance_valid(hull):
		hull.force_update_transform()
	for cap in caps:
		cap.force_update_transform()
	for magnet in magnets:
		magnet.force_update_transform()


# The pressure on the suspension cannot move a committed attack or the solid hull.
func sweep_origin(i: int) -> Vector3:
	return to_global(CRANE_PIVOTS[i])


func pivot(i: int) -> Vector3:
	return _drive.axle(i) if _drive != null else _deck.to_global(CRANE_PIVOTS[i])


# A load has gone home in his furnace: one hard knock through hull and cranes.
func jolt() -> void:
	_jolt = 0.0


func knocked() -> bool:
	return _jolt < JOLT_S


func _knock() -> float:
	if _jolt >= JOLT_S or _reduced_motion():
		return 0.0
	return sin(TAU * _jolt / JOLT_BEAT) * pow(1.0 - _jolt / JOLT_S, 2.0)


func brace_cranes(port, starboard, delta: float) -> void:
	_jolt += delta
	var knock := _knock()
	var reduced := _reduced_motion()
	_scorches[0].trace(port, delta, reduced)
	_scorches[1].trace(starboard, delta, reduced)
	var calm := reduced or _staggered
	var bowed := _breach.spread if _breach != null and not reduced and _phase == 1 and delta > 0.0 else 0.0
	_buckle = _breach.recoil() if _breach != null and not reduced and delta > 0.0 else 0.0
	# The starboard throw spreads the unloaded port jib to balance the cantilever.
	_counterweight = Vector3.ZERO if calm else global_basis * Vector3(-1.2, 1.42, -13.6) * CraneBoom.counterweight(port, starboard)
	if _drive != null:
		_drive.wind(0, port, reduced, bowed, _buckle)
		_drive.wind(1, starboard, reduced, bowed, _buckle)
	var tilt := 0.0
	var compression := 0.0
	if _model_hull != null and not calm:
		tilt = clampf(CraneBoom.torque(port) - CraneBoom.torque(starboard), -1.0, 1.0)
		compression = clampf(CraneBoom.compression(port) + CraneBoom.compression(starboard), -0.28, 1.0)
		tilt *= 1.0 - 0.45 * maxf(compression, 0.0)
	var port_load := 0.0 if reduced else CraneBoom.touchdown(port)
	var landing := 0.0 if reduced else CraneBoom.touchdown(starboard) - port_load
	if tilt == 0.0 and compression == 0.0 and landing == 0.0 and bowed == 0.0 and _buckle == 0.0 and knock == 0.0 and _deck.transform == Transform3D.IDENTITY:
		return
	var lean := Basis.from_euler(Vector3(0.28, -0.165, -0.145) * tilt)
	# Pivot at the drums on the compressed end of the carriage.
	var support := Vector3(3.8 * signf(tilt), 0.8, 4.8 * signf(tilt))
	_guide_frame = Transform3D(lean, support - lean * support - Vector3.UP * 0.48 * compression)
	# Pivot the striking corner down around the opposite axle. Keep the cable guide and
	# damage targets on their uninterrupted path as the sprung chassis bottoms out.
	var sprung := _guide_frame
	# Take the weight on both banks at the end stop, then lift into the next throw.
	if compression > 0.0:
		sprung = sprung.interpolate_with(Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.64), smoothstep(0.0, 1.0, compression))
	if bowed > 0.0:
		var kneel := Transform3D(Basis(Vector3.RIGHT, -0.135), Vector3.DOWN * 0.48)
		sprung = sprung.interpolate_with(kneel, bowed)
	if landing != 0.0:
		var side := -1.0 if port_load != 0.0 else 1.0
		var axle := Vector3(-3.8 * side, 0.8, -4.8 * side)
		landing *= 1.0 - 0.55 * bowed
		var dip := Basis(Vector3(4.8, 0.0, -3.8).normalized(), landing * 0.061)
		sprung *= Transform3D(dip, axle - dip * axle)
		sprung.origin.y += 0.54 * maxf(0.0, -side * landing)
	if _buckle > 0.0:
		var heel := Vector3(3.65, 0.8, 4.7)
		var kick := Basis.from_euler(Vector3(0.42, 0.11, -0.17))
		sprung = sprung.interpolate_with(Transform3D(kick, heel - kick * heel - Vector3.UP * 0.28), _buckle)
	if knock != 0.0:
		var stern := Vector3(0.0, 0.8, 4.7)
		var nod := Basis(Vector3.RIGHT, -JOLT_NOD * knock)
		sprung *= Transform3D(nod, stern - nod * stern + Vector3.DOWN * JOLT_DROP * knock)
	_deck.transform = sprung
	_follow_suspension()


func _follow_suspension() -> void:
	# The imported clips spin each drum. Cancel only the deck displacement at its axle.
	var counter := _model_hull.transform.affine_inverse() * _deck.transform.affine_inverse() * _model_hull.transform
	for roller in _rollers:
		roller[0].position = counter * roller[1]
	for strut in _struts:
		var top := strut.position + Vector3(0.0, 0.72, signf(strut.position.z) * 0.85)
		var span := _deck.transform * top - strut.position
		strut.basis = Basis(Quaternion(Vector3.UP, span.normalized())).scaled_local(Vector3(1.0, span.length(), 1.0))


func magnet_rest(i: int) -> Vector3:
	var p: Vector3 = CRANE_PIVOTS[i]
	var out := Vector3(signf(p.x) * MAGNET_REST, p.y - MAGNET_HANG + 2.0, p.z)
	return global_transform * _guide_frame * out


func hoist_offset(i: int, local_strike: Vector3) -> Vector3:
	var side := signf(CRANE_PIVOTS[i].x)
	# A throw across the deck has to clear the bow or stern before it can swing in.
	var across := smoothstep(-0.5, 2.0, -side * local_strike.x)
	var end := side if absf(local_strike.z) < 1.0 else signf(local_strike.z)
	return Vector3(side * (4.5 - 4.0 * across), 9.65, end * (10.5 + 3.9 * across))


func slack_magnet(i: int, at: Vector3, wind: float, handover: float) -> Vector3:
	# Pay out beside the hull while the other magnet is cutting. Both drums hang
	# low at the handover, then the cable goes taut before the overhead hold.
	var slack := smoothstep(0.0, 0.21, wind) * (1.0 - smoothstep(handover + 0.02, 0.60, wind))
	var loose := to_local(at)
	var alongside := 1.0 - smoothstep(7.0, 10.0, absf(loose.z))
	loose.x = lerpf(loose.x, signf(CRANE_PIVOTS[i].x) * 7.65, alongside)
	loose.y = 2.85
	return at.lerp(to_global(loose), slack)


func guide_magnet(i: int, at: Vector3, delta: float) -> Vector3:
	# The ship can drive straight through the middle of a committed sweep. Limit the
	# winch's turn to one revolution per second so the head travels around the hull.
	var guide := global_transform * _guide_frame
	var inverse := guide.affine_inverse()
	var p := inverse * at
	var prev: Vector3 = inverse * magnets[i].global_position
	var from := Vector2(prev.x, prev.z)
	var target := Vector2(p.x, p.z)
	var turn := minf(TAU, SWING_SPEED / maxf(from.length(), 1.0))
	var angle := rotate_toward(from.angle(), target.angle(), turn * delta)
	var ray := Vector2.from_angle(angle)
	# A fourth-power profile leaves room for the drum even at the cut corners.
	var half := Vector2(HULL.x, HULL.z) * 0.5 + Vector2.ONE * 3.1
	var q := ray / half
	var clearance := 1.0 / sqrt(sqrt((q * q).length_squared()))
	# Pay out only along the boom's current heading, even if the far end is across the deck.
	var reach := move_toward(from.length(), target.dot(ray), WINCH_SPEED * delta)
	var offset := ray * maxf(clearance, reach)
	return guide * Vector3(offset.x, p.y, offset.y)


func rewind_magnet(released: Vector3, rest: Vector3, hazard, elapsed: float) -> Vector3:
	var t := elapsed / REWIND_SECONDS
	var draw := smoothstep(0.21, 0.81, t)
	var at := released.lerp(rest, draw)
	if _reduced_motion():
		return at
	# Carry the last sweep velocity past the edge, then lift over the deck and rebound at the stop.
	if is_instance_valid(hazard) and t < 0.57:
		var omega: float = (hazard.a_to - hazard.a_from) / hazard.live_seconds
		var velocity: Vector3 = (released - hazard.centre).cross(Vector3.UP) * omega
		at += velocity * elapsed * (1.0 - smoothstep(0.11, 0.57, t))
	at.y += 4.5 * sin(PI * draw)
	at += (rest - released).limit_length(12.0) * 0.055 * draw * (1.0 - smoothstep(0.78, 1.0, t))
	return at


func set_magnet(i: int, at: Vector3, glow: float, hazard = null) -> void:
	magnets[i].move_to(at)
	var mat: StandardMaterial3D = _magnet_mats[i]
	mat.emission_enabled = true
	mat.emission = FIRE
	mat.emission_energy_multiplier = FlashGuard.emit(maxf(0.0, 2.5 * glow))
	if model != null:
		(_model_magnets[i] as Node3D).global_position = at
		BossModel.signal_glow(_model_magnet_meshes[i], FIRE, 2.5 * glow)
	var from := pivot(i)
	_fields[i].place(hazard, from, at, _reduced_motion())
	from = _booms[i].deploy(from, at, hazard, _reduced_motion(), _counterweight if i == 0 else Vector3.ZERO, _buckle)
	var cable: MeshInstance3D = _cables[i]
	var span := at - from
	if span.length() < 0.1:
		cable.visible = false
		return
	cable.visible = true
	cable.global_transform = Transform3D(Basis.looking_at(span.normalized(), Vector3.UP if absf(span.normalized().y) < 0.99 else Vector3.RIGHT)
		.scaled_local(Vector3(1.0, 1.0, span.length())), from + span * 0.5)


func quench_cranes() -> void:
	for scorch in _scorches:
		scorch.quench()


func show_cranes(on: bool) -> void:
	brace_cranes(null, null, 0.0)
	for i in magnets.size():
		magnets[i].visible = on
		_booms[i].visible = false
		_fields[i].visible = false
		_scorches[i].visible = false
		_cables[i].visible = on
		if on:
			set_magnet(i, magnet_rest(i), 0.0)
	_show_model_parts("cranes", _model_cranes, on, "enter_furnace")


func open_caps(open: bool) -> void:
	_caps_open = open
	for mesh in _cap_meshes:
		(mesh as MeshInstance3D).position.y = 0.25 if open else 0.0
	for cap in caps:
		cap.set_rest_glow(FIRE, 1.2 if open else 0.0)
	_apply_phase_visuals(0.0)


func shed_armour() -> void:
	for plate in _plates:
		(plate as MeshInstance3D).visible = false
	_show_model_parts("armour", _model_armour, false, "enter_scuttle")


func _show_model_parts(group: String, parts: Array, on: bool, clip: String) -> void:
	_pending_hides.erase(group)
	var waits := not on and clip != "" and _anim != null and _anim.has_animation(clip)
	if on or not waits or parts.is_empty() or not (parts[0] as Node3D).visible:
		for part in parts:
			(part as Node3D).visible = on
		return
	_pending_hides[group] = {"parts": parts, "clip": clip}


func _flush_hides(clip: StringName, ended: bool) -> void:
	for group in _pending_hides.keys():
		var row: Dictionary = _pending_hides[group]
		if (String(clip) == row["clip"]) != ended:
			continue
		_pending_hides.erase(group)
		for part in row["parts"]:
			if is_instance_valid(part):
				(part as Node3D).visible = false


func cockpit_point() -> Vector3:
	if _breach != null and _breach.visible:
		return _breach.aim_point()
	return _cockpit.global_position


func step_cockpit(open: bool, cracked: bool, seconds: float, delta: float) -> void:
	if _breach != null and (open or _breach.visible):
		_breach.step(open, cracked, seconds, _reduced_motion(), delta)


func shatter_cockpit() -> void:
	if _breach != null:
		_breach.shatter()


func cockpit_open(open: bool, clip := "") -> void:
	_cockpit.visible = not open
	if _model_shield != null:
		_show_model_parts("shield", [_model_shield], not open, clip)


func set_readout(text: String, color: Color, anchor: Node3D = null, lift := PLATE_LIFT) -> void:
	plate.text = text
	plate.add_theme_color_override("font_color", color)
	var to: Node3D = anchor if anchor != null else self
	if plate.anchor != to:
		plate.attach(to, Vector3.UP * lift, PLATE_REACH)


static func model_fits(loaded: Node, plates: int, caps: int) -> bool:
	for part in MODEL_PARTS:
		if loaded.find_child(part, true, false) == null:
			return false
	if not (loaded.find_child("CableSpans", true, false) is Node3D):
		return false
	for pair in [["Armour", plates], ["Cap", caps]]:
		for i in int(pair[1]):
			if not (loaded.find_child("%s%d" % [pair[0], i], true, false) is MeshInstance3D):
				return false
	return true


func _dress() -> void:
	var loaded := _take_ahead(model_path)
	if loaded == null:
		return
	if not model_fits(loaded, _plate_mats.size(), _cap_mats.size()):
		loaded.free()
		return
	model = loaded
	model.name = "BrindleModel"
	_deck.add_child(model)
	for mesh in _prims:
		BossModel.hide_primitive(mesh)
	_anim = BossModel.player_of(model)
	if _anim != null:
		BossModel.loop_clip(_anim, "idle_roll")
		_anim.animation_finished.connect(_flush_hides.bind(true))
		_anim.animation_started.connect(_flush_hides.bind(false))
		_anim.animation_finished.connect(_resume_idle)
		BossModel.strip_tracks(_anim, "Cap0", ["drone_deploy"])
		BossModel.strip_tracks(_anim, "Cap1", ["drone_deploy"])
		BossModel.strip_tracks(_anim, "Cap2", ["drone_deploy"])
	_model_shield = model.find_child("CockpitShield", true, false)
	_model_hull = model.find_child("Hull", true, false) as MeshInstance3D
	_model_bow_ram = model.find_child("BowRam", true, false) as MeshInstance3D
	_model_cranes = [model.find_child("CraneMasts", true, false), model.find_child("CranePort", true, false),
		model.find_child("CraneStarboard", true, false), model.find_child("MagnetSocketPort", true, false),
		model.find_child("MagnetSocketStarboard", true, false)]
	(model.find_child("CableSpans", true, false) as Node3D).visible = false
	_model_magnets = [model.find_child("MagnetSocketPort", true, false), model.find_child("MagnetSocketStarboard", true, false)]
	_model_magnet_meshes = [model.find_child("MagnetPort", true, false), model.find_child("MagnetStarboard", true, false)]
	if _model_hull != null:
		BossModel.signal_glow(_model_hull, FIRE, 0.0)
	if _model_bow_ram != null:
		BossModel.signal_glow(_model_bow_ram, FIRE, 0.0)
	for mag_mesh in _model_magnet_meshes:
		if mag_mesh is MeshInstance3D:
			BossModel.signal_glow(mag_mesh as MeshInstance3D, FIRE, 0.0)
	for i in _plate_mats.size():
		var panel := model.find_child("Armour%d" % i, true, false) as MeshInstance3D
		panel.set_surface_override_material(0, _plate_mats[i])
		_model_armour.append(panel)
		PaintAhead.glow(panel, _plate_mats[i])
	for i in _cap_mats.size():
		var cap := model.find_child("Cap%d" % i, true, false) as MeshInstance3D
		cap.set_surface_override_material(0, _cap_mats[i])
		PaintAhead.glow(cap, _cap_mats[i])
	_cue("idle_roll", 0)


func cue(clip: String, token := 0) -> void:
	_cue(clip, token)


const BRACE_DROP := 0.35
const BRACE_PITCH := -0.075
const JOLT_S := 0.5
const JOLT_BEAT := 0.24
const JOLT_NOD := 0.11
const JOLT_DROP := 0.4


func set_hook_brace(on: bool, token := 0) -> void:
	var changed := on != _bracing
	_bracing = on
	if model != null:
		model.position.y = -BRACE_DROP if on else 0.0
		model.rotation.x = BRACE_PITCH if on else 0.0
	if on and changed:
		_cue("charge_warn", token, "hook")


func bracing() -> bool:
	return _bracing


# He rocks on his keel with the furnace up while a charge is held back.
func rev(on: bool) -> void:
	_revving = on


func revving() -> bool:
	return _revving


func trigger_strike_flash(color := FIRE, duration := 0.22) -> void:
	_strike_flash_color = color
	_strike_flash_duration = maxf(0.05, duration * (0.75 if FlashGuard.on else 1.0))
	_strike_flash_left = _strike_flash_duration
	_apply_strike_flash(1.0)


# Its blow cost the ball something: the red light stays, so the eye finds who it was.
func hold_strike_light(seconds: float) -> void:
	trigger_strike_flash(Palette.HAZARD, seconds)


func strike_flashing() -> bool:
	return _strike_flash_left > 0.0


func _step_strike_flash(delta: float) -> void:
	if _strike_flash_left <= 0.0:
		return
	_strike_flash_left = maxf(0.0, _strike_flash_left - delta)
	var frac := _strike_flash_left / maxf(_strike_flash_duration, 0.001)
	_apply_strike_flash(frac)


func _apply_strike_flash(frac: float) -> void:
	var scale := 0.45 if FlashGuard.on else 1.0
	var hull_energy := 1.45 * frac * scale
	var ram_energy := 2.2 * frac * scale
	if model != null:
		if _model_hull != null:
			BossModel.signal_glow(_model_hull, _strike_flash_color, hull_energy)
		if _model_bow_ram != null:
			BossModel.signal_glow(_model_bow_ram, _strike_flash_color, ram_energy)
	if _hull_prim_mat != null:
		var prim_energy := 1.5 * frac * scale
		_hull_prim_mat.emission_enabled = true
		_hull_prim_mat.emission = _strike_flash_color
		_hull_prim_mat.emission_energy_multiplier = FlashGuard.emit(maxf(0.0, prim_energy))


func _cue(clip: String, token: int, tag := "") -> void:
	if model == null or _anim == null:
		return
	var key := "%s:%d:%s" % [clip, token, tag] if tag != "" else "%s:%d" % [clip, token]
	if key == _cue_key:
		return
	_cue_key = key
	BossModel.play(_anim, clip)


func _resume_idle(clip: StringName) -> void:
	if EnemyMotion.motion_scale <= 0.0 or clip in [&"idle_roll", &"eject"] or _anim.assigned_animation != clip:
		return
	BossModel.play(_anim, "idle_roll")


func cue_phase(phase: int) -> void:
	var prev := _phase
	_phase = clampi(phase, 1, 3)
	if _phase == 2 and prev == 1:
		_ignition_t = 0.0
	elif _phase == 1:
		_ignition_t = -1.0
	_pressure.follow(null, false)
	var clip: String = TURN_CLIPS[_phase - 1]
	_turn_clip = _anim.get_animation(clip).length / BossModel.pace_for(clip) if _phase > 1 and _anim != null and _anim.has_animation(clip) else 0.0
	_turn_fire = 0.0
	if not _reduced_motion():
		if _phase == 2 and prev == 1 and _ignition_root != null:
			_turn_fire = IGNITION_LIFE
		elif _phase == 3:
			_turn_fire = _radiator_travel * RADIATOR_SECONDS
	_cue(clip, phase)
	_apply_phase_visuals(0.0)


# On the fight's clock, so the change ends on the same tick at every frame rate.
func step_turn(delta: float) -> void:
	_turn_clip = maxf(_turn_clip - delta * _cadence_scale, 0.0)
	_turn_fire = maxf(_turn_fire - delta, 0.0)


# His body is still changing, or the fire of it still burns on him.
func turning() -> bool:
	return maxf(_turn_clip, _turn_fire) > 0.0


func flash_warm_materials() -> Array:
	var out: Array = []
	if not _plate_mats.is_empty():
		out.append(_plate_mats[0])
	if not _cap_mats.is_empty():
		out.append(_cap_mats[0])
	return out


func phase_visual_state() -> Dictionary:
	return {
		"phase": _phase,
		"staggered": _staggered,
		"caps_open": _caps_open,
		"shutter_deg": _shutter_deg,
		"cadence_scale": _cadence_scale,
		"furnace_energy": _furnace_mat.emission_energy_multiplier if _furnace_mat != null else 0.0,
		"core_energy": _exposed_core_mat.emission_energy_multiplier if _exposed_core_mat != null else 0.0,
		"cap_shutter_count": _cap_vent_shutters.size(),
	}


func _build_suspension() -> void:
	_drive = CraneDrive.new()
	_drive.position.y = DECK
	_drive.build(_cached_phase_mesh, CRANE_PIVOTS, model)
	model.add_child(_drive)
	_model_cranes.append(_drive)
	for part in DRUMS:
		var wheel := model.find_child(part, true, false) as VisualInstance3D
		if wheel != null:
			_rollers.append([wheel, wheel.position])
	_carriage = MeshInstance3D.new()
	_carriage.name = "Carriage"
	_carriage.mesh = _cached_phase_mesh("axle_rails", func(st: SurfaceTool):
		for x in [-3.62, 3.62]:
			_append_box(st, Vector3(x, 0.83, 0.0), Vector3(0.66, 0.72, 10.1))
			_append_box(st, Vector3(x, 1.22, 0.0), Vector3(0.84, 0.15, 10.35)))
	_carriage.material_override = Palette.solid(Palette.CHARCOAL)
	add_child(_carriage)
	var piston := _cached_phase_mesh("deck_piston", func(st: SurfaceTool):
		st.set_color(Palette.STEEL)
		_append_cyl(st, Vector3.UP * 0.72, 0.16, 0.16, 0.64, 8)
		st.set_color(Palette.VERDIGRIS)
		_append_cyl(st, Vector3.UP * 0.27, 0.30, 0.30, 0.58, 8)
		st.set_color(Palette.AMBER)
		_append_cyl(st, Vector3.UP * 0.54, 0.33, 0.33, 0.12, 8))
	var metal := Palette.solid(Color.WHITE)
	metal.vertex_color_use_as_albedo = true
	metal.metallic = 0.45
	for x in [-3.85, 3.85]:
		for z in [-3.2, 3.2]:
			var strut := MeshInstance3D.new()
			strut.position = Vector3(x, 0.82, z)
			strut.mesh = piston
			strut.material_override = metal
			add_child(strut)
			_struts.append(strut)
	_follow_suspension()


func _build_phase_assemblies() -> void:
	_breach = BrindleBreach.new()
	_breach.build(_cockpit.position, _cached_phase_mesh)
	_deck.add_child(_breach)
	var shutter_mat := Palette.solid(Palette.CHARCOAL.lightened(0.08))
	shutter_mat.roughness = 0.54
	shutter_mat.metallic = 0.45
	var blade_mesh := _cached_phase_mesh("cap_shutter_blade", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(0.18, 0.56, 0.72)))
	var cap_core_mesh := _cached_phase_mesh("cap_core_emitter", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 0.58, 0.48, 0.46, 10))
	var collar_mesh := _cached_phase_mesh("cap_forged_collar", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, 1.04, 1.32, 0.28, 14))
	var throat_mesh := _cached_phase_mesh("cap_hot_throat", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, 0.56, 0.76, 0.14, 12))
	var collar_mat := Palette.solid(Palette.CHARCOAL)
	collar_mat.metallic = 0.68
	collar_mat.roughness = 0.42
	_cap_vent_shutters.clear()
	_cap_core_mats.clear()
	for i in caps.size():
		var holder := Node3D.new()
		holder.name = "CapVentAssembly%d" % i
		holder.position = CAP_SPOTS[i] + Vector3.UP * 0.46
		_deck.add_child(holder)
		var collar := MeshInstance3D.new()
		collar.name = "CapCollar%d" % i
		collar.mesh = collar_mesh
		collar.material_override = collar_mat
		collar.position = Vector3.DOWN * 0.26
		holder.add_child(collar)
		var cmat := Palette.solid(Palette.AMBER, 0.35)
		_cap_core_mats.append(cmat)
		var throat := MeshInstance3D.new()
		throat.name = "CapThroat%d" % i
		throat.mesh = throat_mesh
		throat.material_override = cmat
		throat.position = Vector3.UP * 0.18
		holder.add_child(throat)
		var core_mi := MeshInstance3D.new()
		core_mi.name = "CapVentCore%d" % i
		core_mi.mesh = cap_core_mesh
		core_mi.material_override = cmat
		holder.add_child(core_mi)
		var leaves: Array[Node3D] = []
		for k in 4:
			var angle := TAU * float(k) / 4.0
			var pivot := Node3D.new()
			pivot.name = "CapShutterPivot%d_%d" % [i, k]
			# A turn of -angle points the leaf's +X at (cos, 0, sin), away from the core.
			pivot.rotation.y = -angle
			pivot.position = Vector3(cos(angle) * 0.78, 0.04, sin(angle) * 0.78)
			holder.add_child(pivot)
			var leaf := MeshInstance3D.new()
			leaf.name = "CapShutterLeaf%d_%d" % [i, k]
			leaf.mesh = blade_mesh
			leaf.material_override = shutter_mat
			leaf.position = Vector3(0.10, 0.08, 0.0)
			pivot.add_child(leaf)
			leaves.append(leaf)
		_cap_vent_shutters.append(leaves)
	_furnace_mat = Palette.solid(Palette.AMBER, 0.25)
	_build_radiators(shutter_mat)
	_furnace_louvers.clear()
	var louver_mesh := _cached_phase_mesh("furnace_louver", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(0.24, 0.85, 2.2)))
	var glow_strip_mesh := _cached_phase_mesh("furnace_glow_strip", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(0.16, 1.35, 7.6)))
	for side in [-1.0, 1.0]:
		var bank := Node3D.new()
		bank.name = "FurnaceBankPort" if side < 0.0 else "FurnaceBankStarboard"
		bank.position = Vector3(side * (HULL.x * 0.5 + 0.06), HULL.y * 0.5 - 0.35, 0.0)
		_deck.add_child(bank)
		var strip := MeshInstance3D.new()
		strip.name = "FurnaceGlowStrip"
		strip.mesh = glow_strip_mesh
		strip.material_override = _furnace_mat
		bank.add_child(strip)
		for k in 3:
			var slat := MeshInstance3D.new()
			slat.name = "FurnaceLouver%d" % k
			slat.mesh = louver_mesh
			slat.material_override = shutter_mat
			slat.position = Vector3(side * 0.14, 0.0, -2.5 + float(k) * 2.5)
			slat.set_meta("side", side)
			bank.add_child(slat)
			_furnace_louvers.append(slat)
	_exposed_core = Node3D.new()
	_exposed_core.name = "ExposedCoreManifold"
	_exposed_core.position = Vector3(0.0, DECK + 0.55, -1.2)
	_deck.add_child(_exposed_core)
	_exposed_core_mat = Palette.solid(Palette.AMBER, 0.3)
	var core_mesh := _cached_phase_mesh("brindle_dorsal_core", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 1.35, 1.08, 1.25, 12)
		_append_ring(st, Vector3(0.0, 0.35, 0.0), 0.88, 1.48, 0.24, 12))
	var dorsal_mi := MeshInstance3D.new()
	dorsal_mi.name = "DorsalReactorCore"
	dorsal_mi.mesh = core_mesh
	dorsal_mi.material_override = _exposed_core_mat
	_exposed_core.add_child(dorsal_mi)
	_exhaust = MeshInstance3D.new()
	_exhaust.name = "ScuttleExhaust"
	_exhaust.mesh = _cached_phase_mesh("scuttle_exhaust", func(st: SurfaceTool):
		for k in 3:
			var angle := TAU * k / 3.0
			var height := 4.8 if k == 0 else 3.3
			_append_cyl(st, Vector3(0.63 * cos(angle), height * 0.5, 0.63 * sin(angle)), 0.56, 0.07, height, 8))
	_exhaust.material_override = Palette.solid(Palette.AMBER, FlashGuard.emit(1.8))
	_exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exposed_core.add_child(_exhaust)
	var core_collar := MeshInstance3D.new()
	core_collar.name = "DorsalCoreCollar"
	core_collar.mesh = _cached_phase_mesh("brindle_core_collar", func(st: SurfaceTool):
		_append_ring(st, Vector3(0.0, -0.52, 0.0), 1.30, 1.62, 0.28, 14))
	core_collar.material_override = collar_mat
	_exposed_core.add_child(core_collar)
	var petal_mesh := _cached_phase_mesh("brindle_core_petal", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(0.24, 1.25, 1.15)))
	_exposed_petals.clear()
	for k in 4:
		var angle := TAU * float(k) / 4.0 + PI * 0.25
		var pivot := Node3D.new()
		pivot.name = "DorsalPetalPivot%d" % k
		# Negate angle to match Godot's right-handed +Y rotation with (cos(angle), 0, sin(angle)) so petals never clip the core.
		pivot.rotation.y = -angle
		pivot.position = Vector3(cos(angle) * 1.48, 0.12, sin(angle) * 1.48)
		_exposed_core.add_child(pivot)
		var petal := MeshInstance3D.new()
		petal.name = "DorsalPetal%d" % k
		petal.mesh = petal_mesh
		petal.material_override = shutter_mat
		petal.position = Vector3(0.12, 0.28, 0.0)
		pivot.add_child(petal)
		_exposed_petals.append(petal)


func _build_ignition_fx() -> void:
	# Pure shader+mesh Phase-2 ignition column, radial shock ring, and ember burst (no runtime Light3D).
	_ignition_root = Node3D.new()
	_ignition_root.name = "FurnaceIgnitionFx"
	_ignition_root.visible = false
	add_child(_ignition_root)

	_ignition_col_mat = ShaderMaterial.new()
	var col_shader := Shader.new()
	col_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float clock = 0.0;
uniform float gain = 0.0;
void fragment() {
	float h = UV.y;
	float ang = UV.x * 6.2831853;
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.25);
	float streak = 0.58 + 0.42 * sin(ang * 14.0 + clock * 11.0 - h * 9.0) * cos(ang * 5.0 - clock * 4.5 + h * 3.0);
	float band = 0.72 + 0.28 * sin(h * 18.0 - clock * 16.0);
	float base = 1.0 - smoothstep(0.0, 0.22, h);
	float top_fade = 1.0 - smoothstep(0.45, 1.0, h);
	float core_fade = smoothstep(0.0, 0.04, h) * top_fade;
	vec3 hot_white = vec3(3.8, 3.0, 1.75) * base;
	vec3 furnace = mix(vec3(3.2, 1.15, 0.22), vec3(2.1, 0.42, 0.06), h) * streak * band;
	ALBEDO = (hot_white + furnace * 0.92) * rim * core_fade * gain;
}
"""
	_ignition_col_mat.shader = col_shader
	_ignition_col = MeshInstance3D.new()
	_ignition_col.name = "IgnitionColumn"
	_ignition_col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ignition_col.position = Vector3(0.0, DECK - 0.6, -1.2)
	_ignition_col.mesh = _build_ignition_column_mesh()
	_ignition_col.material_override = _ignition_col_mat
	_ignition_root.add_child(_ignition_col)

	_ignition_ring_mat = ShaderMaterial.new()
	var ring_shader := Shader.new()
	ring_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float clock = 0.0;
uniform float gain = 0.0;
void fragment() {
	float r = UV.y;
	float ang = UV.x * 6.2831853;
	float crest = smoothstep(0.55, 0.94, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float trail = smoothstep(0.0, 0.85, r) * (1.0 - smoothstep(0.88, 1.0, r)) * 0.45;
	float ripple = 0.72 + 0.28 * sin(ang * 22.0 + clock * 9.0);
	vec3 hot = vec3(3.8, 2.8, 1.35) * crest;
	vec3 ember = vec3(2.8, 0.82, 0.14) * trail * ripple;
	ALBEDO = (hot + ember) * gain;
}
"""
	_ignition_ring_mat.shader = ring_shader
	_ignition_ring = MeshInstance3D.new()
	_ignition_ring.name = "IgnitionShockRing"
	_ignition_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ignition_ring.position = Vector3(0.0, 0.24, -0.6)
	_ignition_ring.mesh = _build_ignition_ring_mesh()
	_ignition_ring.material_override = _ignition_ring_mat
	_ignition_root.add_child(_ignition_ring)

	_ignition_sparks_mat = ShaderMaterial.new()
	var spark_shader := Shader.new()
	spark_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float gain = 0.0;
void fragment() {
	float along = UV.y;
	float across = abs(UV.x * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 0.85, across);
	float tip = 1.0 - smoothstep(0.15, 1.0, along);
	vec3 col = mix(vec3(4.0, 3.2, 1.9), vec3(2.8, 0.72, 0.10), along);
	ALBEDO = col * core * tip * gain;
}
"""
	_ignition_sparks_mat.shader = spark_shader
	_ignition_sparks = MeshInstance3D.new()
	_ignition_sparks.name = "IgnitionEmberBurst"
	_ignition_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ignition_sparks.position = Vector3(0.0, DECK + 0.4, -1.2)
	_ignition_sparks.mesh = _build_ignition_sparks_mesh()
	_ignition_sparks.material_override = _ignition_sparks_mat
	_ignition_root.add_child(_ignition_sparks)


static func _build_ignition_column_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 36
	var height := 28.0
	var r_bot := 3.1
	var r_top := 1.45
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := TAU * u0
		var a1 := TAU * u1
		var p00 := Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var p10 := Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var p11 := Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
		var p01 := Vector3(cos(a0) * r_top, height, sin(a0) * r_top)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(p00)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(p10)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(p11)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(p00)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(p11)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


static func _build_ignition_ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 64
	var r_in := 0.62
	var r_out := 1.0
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := TAU * u0
		var a1 := TAU * u1
		var p00 := Vector3(cos(a0) * r_in, 0.02, sin(a0) * r_in)
		var p10 := Vector3(cos(a1) * r_in, 0.02, sin(a1) * r_in)
		var p11 := Vector3(cos(a1) * r_out, 0.62, sin(a1) * r_out)
		var p01 := Vector3(cos(a0) * r_out, 0.62, sin(a0) * r_out)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(p00)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(p10)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(p11)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(p00)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(p11)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(p01)
	return st.commit()


static func _build_ignition_sparks_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 24
	for i in count:
		var a := TAU * float(i) / float(count) + float(i % 3) * 0.09
		var elev := deg_to_rad(28.0 + float((i * 17) % 42))
		var dir := Vector3(cos(a) * cos(elev), sin(elev), sin(a) * cos(elev))
		var side := Vector3(-sin(a), 0.0, cos(a)) * (0.20 + float(i % 2) * 0.10)
		var length := 4.4 + float((i * 13) % 5) * 1.15
		var base := Vector3(cos(a), 0.0, sin(a)) * 1.4
		var tip := base + dir * length
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(base - side)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(base + side)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(tip)
	return st.commit()


func _step_ignition(delta: float, calm: bool) -> void:
	if _ignition_root == null:
		return
	if calm or _ignition_t < 0.0 or _ignition_t >= IGNITION_LIFE:
		_ignition_root.visible = false
		return
	_ignition_root.visible = true
	var t := _ignition_t / IGNITION_LIFE
	var appear := clampf(0.45 + smoothstep(0.0, 0.10, t) * 0.55, 0.0, 1.0)
	var col_fade := appear * (1.0 - smoothstep(0.46, 1.0, t))
	var ring_t := clampf(_ignition_t / 1.08, 0.0, 1.0)
	var ring_eased := 1.0 - pow(1.0 - ring_t, 2.3)
	var ring_r := lerpf(4.4, 21.0, ring_eased)
	var ring_fade := appear * (1.0 - smoothstep(0.52, 1.0, ring_t))
	var spark_t := clampf(_ignition_t / 1.15, 0.0, 1.0)
	var spark_scale := lerpf(0.65, 2.65, 1.0 - pow(1.0 - spark_t, 2.0))
	var spark_fade := appear * (1.0 - smoothstep(0.35, 1.0, spark_t))
	var peak := FlashGuard.spike(0.34, 1.0)
	_ignition_col.scale = Vector3(lerpf(0.85, 1.38, t), lerpf(0.55, 1.12, smoothstep(0.0, 0.25, t)), lerpf(0.85, 1.38, t))
	_ignition_col_mat.set_shader_parameter("clock", _ignition_t)
	_ignition_col_mat.set_shader_parameter("gain", col_fade * peak)
	_ignition_ring.scale = Vector3(ring_r, lerpf(1.9, 0.75, ring_eased), ring_r)
	_ignition_ring_mat.set_shader_parameter("clock", _ignition_t)
	_ignition_ring_mat.set_shader_parameter("gain", ring_fade * peak)
	_ignition_sparks.scale = Vector3(spark_scale, spark_scale * 0.85, spark_scale)
	_ignition_sparks.rotation.y = _ignition_t * 0.35
	_ignition_sparks_mat.set_shader_parameter("gain", spark_fade * peak)
	_ignition_t += delta


static func _chimneys(st: SurfaceTool) -> void:
	for k in 3:
		BossModel.turn_profile(st, FurnacePressure.mouth(k), Vector2.ONE, 8, [
			[-4.45, 0.32, Palette.CABLE], [-3.68, 0.32, Palette.STEEL], [-3.48, 0.41, Palette.COPPER],
			[-2.84, 0.30, Palette.CABLE], [-2.30, 0.30, Palette.STEEL], [-2.18, 0.41, Palette.BRASS],
			[-2.02, 0.41, Palette.COPPER], [-1.91, 0.33, Palette.CABLE], [-0.81, 0.33, Palette.VERDIGRIS],
			[-0.69, 0.45, Palette.BRASS], [-0.39, 0.45, Palette.CHARCOAL], [-0.28, 0.47, Palette.LEDGER_CREAM],
			[-0.10, 0.48, Palette.COPPER], [0.04, 0.51, Palette.BRASS], [0.04, 0.34, Palette.STEEL],
			[-0.41, 0.32, Palette.CHARCOAL], [-0.41, 0.0, Palette.CABLE]])


func _build_radiators(steel: StandardMaterial3D) -> void:
	# The short end faces the vent caps. Gaps between the ribs keep the cockpit visible.
	var frame := _cached_phase_mesh("radiator_frame", func(st: SurfaceTool):
		_append_box(st, Vector3(0.0, 0.18, 0.0), Vector3(0.74, 0.42, 3.85))
		for k in 3:
			var height := 2.6 + 0.72 * k
			var z := (k - 1) * 1.3
			for side in [-1.0, 1.0]:
				_append_box(st, Vector3(0.0, height * 0.5, z + side * 0.4), Vector3(0.52, height, 0.18))
			_append_box(st, Vector3(0.0, height, z), Vector3(0.64, 0.28, 1.09))
			_append_box(st, Vector3(0.0, height * 0.64, z), Vector3(0.56, 0.16, 0.98)))
	var tubes := _cached_phase_mesh("radiator_tubes", func(st: SurfaceTool):
		for k in 3:
			var height := 2.6 + 0.72 * k
			_append_box(st, Vector3(0.0, height * 0.5, (k - 1) * 1.3), Vector3(0.32, height - 0.12, 0.38)))
	var stacks := _cached_phase_mesh("radiator_stacks", _chimneys)
	var copper := Palette.solid(Color.WHITE, 0.26, false)
	copper.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	copper.vertex_color_use_as_albedo = true
	copper.vertex_color_is_srgb = true
	copper.metallic = 0.48
	copper.roughness = 0.52
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "PortRadiator" if side < 0.0 else "StarboardRadiator"
		hinge.position = Vector3(side * 4.15, DECK - 0.38, 4.1)
		hinge.visible = false
		_deck.add_child(hinge)
		for part in [["HeatShield", frame, steel], ["HotTubes", tubes, _furnace_mat], ["Stacks", stacks, copper]]:
			var panel := MeshInstance3D.new()
			panel.name = part[0]
			panel.mesh = part[1]
			panel.material_override = part[2]
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hinge.add_child(panel)
		var stack := hinge.get_node("Stacks") as MeshInstance3D
		_stacks.append(stack)
		_pressure.fit(stack, _cached_phase_mesh)
		_radiators.append(hinge)


func stoke(ring, preview: bool) -> void:
	_pressure.follow(ring, preview)


func step_radiators(delta: float) -> void:
	var target := 1.0 if _phase == 2 and not magnets[0].visible else 0.0
	var lift := _breach.spread if _breach != null else 0.0
	var pitch := _pressure.step(_reduced_motion()) if _phase == 2 or _radiator_travel > 0.0 else 0.0
	if _radiator_travel == target and lift == _radiator_lift and pitch == _stack_pitch:
		return
	_stack_pitch = pitch
	_radiator_lift = lift
	_radiator_travel = target if _reduced_motion() else move_toward(_radiator_travel, target, delta / RADIATOR_SECONDS)
	var spread := smoothstep(0.0, 1.0, _radiator_travel)
	if _drive != null:
		_drive.stow(spread)
	# Slide the chimneys out only once the banks have swung clear of the hatch.
	var angle := lerpf(lerpf(PI * 0.5, -0.74 + 0.30 * pitch, spread), -1.04, lift)
	var extension := smoothstep(-0.22, 0.40, -angle) * (3.42 + 0.86 * pitch)
	for i in _radiators.size():
		var hinge := _radiators[i]
		hinge.visible = spread > 0.0 or lift > 0.0
		hinge.rotation.z = signf(hinge.position.x) * angle
		_stacks[i].visible = extension > 0.0
		_stacks[i].position.y = extension


func _apply_phase_visuals(delta: float) -> void:
	var calm := _reduced_motion()
	var base_cadence: float = [1.0, 1.25, 1.55][clampi(_phase, 1, 3) - 1]
	_cadence_scale = 0.35 if _staggered else (1.0 if calm else base_cadence)
	if _anim != null:
		_anim.speed_scale = _cadence_scale
	if not calm:
		_phase_clock += delta * _cadence_scale
	var pulse := 0.0 if calm else sin(_phase_clock * TAU * 1.45)
	var amp := 0.10 if FlashGuard.on else 0.26
	var base_shutter: float = float([8.0, 28.0, 54.0][clampi(_phase, 1, 3) - 1])
	var want_shutter: float = 68.0 if _staggered else minf(base_shutter + (8.0 if _caps_open else 0.0), 60.0)
	_shutter_deg = want_shutter
	var shutter_rad := deg_to_rad(_shutter_deg + (0.0 if calm else 3.0 * pulse))
	for i in _cap_vent_shutters.size():
		var leaves: Array = _cap_vent_shutters[i]
		for leaf in leaves:
			(leaf as Node3D).rotation.z = -shutter_rad
	var venting := _breach != null and _breach.visible
	var cap_col := Palette.VERDIGRIS if venting else (FIRE if _caps_open else Palette.AMBER.lerp(FIRE, 0.35 * float(_phase - 1)))
	var cap_energy := 0.24 if venting else (FlashGuard.spike(0.8, 2.2) if _caps_open else (0.30 + 0.75 * float(_phase - 1)))
	for cmat in _cap_core_mats:
		cmat.albedo_color = cap_col
		cmat.emission = cap_col
		cmat.emission_energy_multiplier = FlashGuard.spike(cap_energy, cap_energy * (1.0 + amp * pulse))
	if _furnace_mat != null:
		var f_col := Palette.ARC if venting else Palette.AMBER.lerp(FIRE, 0.4 * float(_phase - 1))
		var f_energy := 0.62 if venting else (0.20 if _phase == 1 else (1.65 if _phase == 2 else FlashGuard.spike(1.4, 3.0)))
		_furnace_mat.albedo_color = f_col
		_furnace_mat.emission = f_col
		_furnace_mat.emission_energy_multiplier = FlashGuard.spike(f_energy, f_energy * (1.0 + amp * pulse))
	step_radiators(delta)
	if _drive != null:
		_drive.expose_core(_staggered and _phase == 1, calm, delta)
		_exposed_core.visible = _phase != 1 or not _drive.covers_core()
	var louver_rad := deg_to_rad(60.0 if _staggered else float([6.0, 38.0, 58.0][clampi(_phase, 1, 3) - 1]))
	for slat in _furnace_louvers:
		var sgn: float = float(slat.get_meta("side"))
		slat.rotation.z = sgn * louver_rad
	if _exposed_core != null and _exposed_core.visible:
		_exhaust.visible = _phase == 3 and not _staggered
		_exhaust.scale.y = 1.0 + 0.16 * pulse
		var lift := 0.95 if (_phase >= 3 or _staggered) else (0.35 if _phase == 2 else 0.0)
		_exposed_core.position.y = DECK + 0.25 + lift
		for petal in _exposed_petals:
			petal.rotation.z = -shutter_rad
	if _exposed_core_mat != null:
		var c_col := Palette.VERDIGRIS if venting else (FIRE.lerp(Palette.AMBER, 0.45) if _phase >= 3 else Palette.AMBER.lerp(FIRE, 0.25))
		var c_energy := 0.42 if venting else (0.25 if _phase == 1 else (1.05 if _phase == 2 else FlashGuard.spike(1.4, 2.8)))
		_exposed_core_mat.albedo_color = c_col
		_exposed_core_mat.emission = c_col
		_exposed_core_mat.emission_energy_multiplier = FlashGuard.spike(c_energy, c_energy * (1.0 + amp * pulse))
	_step_ignition(delta, calm)
	if model != null and not _bracing:
		if _staggered and _phase != 1:
			model.position.y = -0.52
			model.rotation.x = -0.11
		elif _revving:
			model.position.y = -BRACE_DROP
			model.rotation.x = BRACE_PITCH * (1.0 if calm else 0.5 + 0.5 * sin(_phase_clock * 34.0))
		elif _phase >= 3 and not calm:
			model.position.y = sin(_phase_clock * 22.0) * 0.04
			model.rotation.x = 0.0
		else:
			model.position.y = 0.0
			model.rotation.x = 0.0


static func _cached_phase_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _phase_mesh_cache.has(key):
		return _phase_mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	_phase_mesh_cache[key] = mesh
	return mesh


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	_pq(st, center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z))
	_pq(st, center + Vector3(h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, h.y, -h.z), center + Vector3(h.x, h.y, -h.z))
	_pq(st, center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(h.x, h.y, h.z))
	_pq(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, h.z), center + Vector3(-h.x, h.y, h.z), center + Vector3(-h.x, h.y, -h.z))
	_pq(st, center + Vector3(-h.x, h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z))
	_pq(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(-h.x, -h.y, h.z))


static func _append_cyl(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + Vector3(cos(a0) * r_bot, -hh, sin(a0) * r_bot)
		var b1 := center + Vector3(cos(a1) * r_bot, -hh, sin(a1) * r_bot)
		var t1 := center + Vector3(cos(a1) * r_top, hh, sin(a1) * r_top)
		var t0 := center + Vector3(cos(a0) * r_top, hh, sin(a0) * r_top)
		_pq(st, b0, b1, t1, t0)
		_pt(st, center + Vector3(0.0, hh, 0.0), t0, t1)
		_pt(st, center + Vector3(0.0, -hh, 0.0), b1, b0)


static func _append_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var ti0 := center + Vector3(c0 * r_in, hh, s0 * r_in)
		var to0 := center + Vector3(c0 * r_out, hh, s0 * r_out)
		var ti1 := center + Vector3(c1 * r_in, hh, s1 * r_in)
		var to1 := center + Vector3(c1 * r_out, hh, s1 * r_out)
		var bi0 := center + Vector3(c0 * r_in, -hh, s0 * r_in)
		var bo0 := center + Vector3(c0 * r_out, -hh, s0 * r_out)
		var bi1 := center + Vector3(c1 * r_in, -hh, s1 * r_in)
		var bo1 := center + Vector3(c1 * r_out, -hh, s1 * r_out)
		_pq(st, ti0, to0, to1, ti1)
		_pq(st, bo0, bi0, bi1, bo1)
		_pq(st, to0, bo0, bo1, to1)
		_pq(st, bi0, ti0, ti1, bi1)


static func _pq(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_pt(st, a, b, c)
	_pt(st, a, c, d)


static func _pt(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v in [a, b, c]:
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)


static func dress_scooter(parent: Node3D) -> AnimationPlayer:
	var loaded := _take_ahead(scooter_path)
	if loaded == null:
		return null
	loaded.name = "ScooterModel"
	parent.add_child(loaded)
	var player := BossModel.player_of(loaded)
	if player != null:
		BossModel.loop_clip(player, "chase")
	return player


static var _ahead := {}
static var _ahead_reads := {}
static var _claims := {}
static var _dressing := {}


# Godot's headless dummy rasterizer mesh RIDs are not thread-safe; keep loads on the main thread.
static func warm(views_only := false) -> bool:
	for path in [model_path, scooter_path]:
		if _ahead.has(path):
			continue
		if not _ahead_reads.has(path):
			if not ResourceLoader.exists(path):
				_ahead_reads[path] = null
			elif AppShell.headless():
				_ahead_reads[path] = load(path)
			else:
				if not _claims.has(path):
					BackgroundLoads.claim(_claims, path)
					return false
				if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					return false
				_ahead_reads[path] = BackgroundLoads.take_claimed(_claims, path)
			return false
		if not _dressing.has(path):
			var scene := BossModel.load_scene(path, false)
			var meshes := scene.find_children("*", "MeshInstance3D", true, false) if scene != null else []
			_dressing[path] = {"scene": scene, "views": meshes, "step": 0}
			return false
		var pending: Dictionary = _dressing[path]
		var views: Array = pending.views
		if not views.is_empty():
			var view: MeshInstance3D = views.back()
			match pending.step:
				0: BossModel.colour_view(view)
				1: BakeLook.warm_view(view)
				2:
					if view.mesh != null:
						InkOutline.hull(BakeLook.tangent_safe(view.mesh))
					views.pop_back()
			pending.step = (pending.step + 1) % 3
			return false
		if views_only:
			continue
		_ahead[path] = _finish(pending.scene)
		_dressing.erase(path)
		return false
	return true


static func scooter_geometry() -> Array[Node]:
	var scene: Node3D = _ahead.get(scooter_path)
	return scene.find_children("*", "GeometryInstance3D", true, false) if scene != null else []


static func drop_ahead() -> void:
	for scene in _ahead.values():
		if is_instance_valid(scene):
			scene.free()
	_ahead.clear()
	_ahead_reads.clear()
	BackgroundLoads.drop_claims(_claims)
	for entry in _dressing.values():
		if is_instance_valid(entry.scene):
			entry.scene.free()
	_dressing.clear()


static func _take_ahead(path: String) -> Node3D:
	if not _ahead.has(path):
		return _instance(path)
	var scene: Node3D = _ahead[path]
	_ahead.erase(path)
	_ahead_reads.erase(path)
	return scene


static func _instance(path: String) -> Node3D:
	var scene := BossModel.load_scene(path, false)
	if scene != null:
		for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			BossModel.colour_view(view)
	return _finish(scene)


static func _finish(scene: Node3D) -> Node3D:
	if scene != null:
		BakeLook.dress(scene)
		InkOutline.apply(scene, "boss")
		var player := BossModel.player_of(scene)
		if player != null:
			BossModel.own_clips(player)
	return scene


func _craft_part(parent: Node3D, array_mesh: ArrayMesh, mat: Material, at: Vector3, node_name: String) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	mesh.mesh = array_mesh
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	_prims.append(mesh)
	return mesh
