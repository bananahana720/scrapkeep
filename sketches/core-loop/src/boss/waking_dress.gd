extends Node3D

const HordeCover := preload("res://src/combat/horde_cover.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Warden := preload("res://src/combat/warden.gd")
const WakingBurrow := preload("res://src/boss/waking_burrow.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const WakingMantle := preload("res://src/boss/waking_mantle.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Palette := preload("res://src/core/palette.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const BASE := "res://assets/models/bosses/boss_waking_base.glb"
const KIT := "res://assets/models/bosses/boss_waking_kit.glb"
const CROWN := "res://assets/models/bosses/waking_drill_crown.glb"
const COLLARS := ["CollarSpoil", "CollarSeam", "CollarBedrock"]
const FLOOR_CLIPS := [["floor_warn", "floor_drop"], ["floor_warn_seam", "floor_drop_seam"], ["floor_warn_bedrock", "floor_drop_bedrock"]]
const PULSE_KIT := ["PressureLip0", "PressureLip1", "PressureLip2"]
const PULSE_BASE := ["IntakeVane0", "IntakeVane1", "IntakeVane2"]
const PULSE_CLIPS := ["pulse_warn", "pulse"]
const VANE_CLIPS := PULSE_CLIPS + ["sleeping", "wake", "pit_defeat"]
const CORE := ["CoreShutter0", "CoreShutter1", "CoreShutter2", "CoreLive", "CoreUnready", "ReactorCore"]
static var base_path := BASE
static var kit_path := KIT
static var crown_path := CROWN
static var _mesh_cache := {}

const PHASE_SHUTTER_DEG := [8.0, 28.0, 48.0, 58.0]
const STAGGER_SHUTTER_DEG := 66.0
const PHASE_CROWN_SPIN := [0.35, 0.95, 1.75, 2.1]
const PHASE_CROWN_LIFT := [0.0, 0.35, 0.75, 0.85]
const PHASE_CADENCE := [1.0, 1.35, 1.75, 1.9]


static func reset_for_tests() -> void:
	base_path = BASE
	kit_path = KIT
	crown_path = CROWN
	_mesh_cache.clear()
const BASE_PARTS := ["CombatSeat", "SpineInner", "IntakeVane0", "IntakeVane1", "IntakeVane2"]
const KIT_PARTS := ["CombatSeatAnchor", "CoreShutter0", "CoreLive", "CoreUnready", "PressureLip0", "CollarSpoil"]

var module
var base: Node3D
var kit: Node3D
var _base_anim: AnimationPlayer
var _kit_anim: AnimationPlayer
var _core_anim: AnimationPlayer
var _pulse_kit_anim: AnimationPlayer
var _pulse_base_anim: AnimationPlayer
var _seat: Node3D
var _shaft: Array[Node3D] = []
var _housing: Node3D
var _housing_y := 0.0
var _anchor: Node3D
var _anchor_y := 0.0
var _shroud: Node3D
var _crown: Node3D
var _intro_layer: CanvasLayer
var _intro_root: Control
var _intro_left := 0.0
var _open := false
var _charging := false
var _dropping := 0
var _mantle: WakingMantle
var _defeated := false
var _phase := 1
var _clock := 0.0
var _shutter_deg := 8.0
var _crown_spin_rate := 0.35
var _shroud_shutters: Array[Node3D] = []
var _shroud_core_mat: StandardMaterial3D
var _crown_base_y := 0.0
var _retreat := 0.0
var _framed: Camera3D
var _original := Transform3D.IDENTITY
var _original_fov := 0.0


static func attach(owner_module):
	var base_scene := BossModel.load_scene(base_path)
	var kit_scene := BossModel.load_scene(kit_path)
	if base_scene == null or kit_scene == null or not _has_parts(base_scene, BASE_PARTS) or not _has_parts(kit_scene, KIT_PARTS):
		if base_scene != null:
			base_scene.free()
		if kit_scene != null:
			kit_scene.free()
		return null
	var dress = new()
	dress.name = "WakingDress"
	dress.module = owner_module
	owner_module.add_child(dress)
	dress.global_position = owner_module.arena_center()
	dress.setup(base_scene, kit_scene)
	return dress


static func _has_parts(scene: Node, parts: Array) -> bool:
	for part in parts:
		if scene.find_child(part, true, false) == null:
			return false
	return true


func setup(base_scene: Node3D, kit_scene: Node3D) -> void:
	process_priority = 10
	get_tree().process_frame.connect(_restore_frame)
	WakingBurrow.prepare(self)
	module.ctx.events.boss_attack_telegraphed.connect(_dress_lane)
	base = base_scene
	kit = kit_scene
	base.name = "WakingBase"
	kit.name = "WakingKit"
	add_child(base)
	module.warden.add_child(kit)
	kit.position = Vector3.DOWN * Warden.HALF_HEIGHT
	for part in ["BellHousing", "BellSocket", "CeilingCollar", "SeatTether"] + PULSE_BASE:
		var fixed := base.find_child(part, true, false) as Node3D
		if fixed != null:
			_shaft.append(fixed)
	_housing = base.find_child("BellHousing", true, false)
	if _housing != null:
		_housing_y = _housing.position.y
	_anchor = kit.find_child("CombatSeatAnchor", true, false)
	_anchor_y = _anchor.position.y
	_seat = base.find_child("CombatSeat", true, false)
	_enforce_guard1_materials(base)
	_enforce_guard1_materials(kit)
	# When a fast pass takes the chase camera over the shaft, keep the deck in view.
	for view: MeshInstance3D in base.find_children("*", "MeshInstance3D", true, false):
		if view.name in [&"BellHousing", &"CeilingCollar", &"SpineOuter"] or view.name.begins_with("VaneCasting"):
			view.visibility_range_begin = 6.0
			view.visibility_range_begin_margin = 2.0
			view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_attach_drill_crown()
	_build_phase_shroud()
	HordeCover.register_hull(base)
	HordeCover.register_hull(kit)
	_mantle = WakingMantle.new(kit.to_local(module.warden.family_point_at()).y)
	kit.add_child(_mantle)
	_mantle.pose(0.0, module.phase, module.attack_motion(), false, module.ctx.player.shown_position())
	_base_anim = BossModel.player_of(base)
	_kit_anim = BossModel.player_of(kit)
	BossModel.own_clips(_base_anim)
	BossModel.own_clips(_kit_anim)
	for i in COLLARS.size():
		BossModel.strip_except(_kit_anim, COLLARS[i], FLOOR_CLIPS[i])
	BossModel.strip_except(_base_anim, "SpineInner", FLOOR_CLIPS[0] + FLOOR_CLIPS[1] + FLOOR_CLIPS[2] + ["pit_defeat"])
	_core_anim = BossModel.split_player(_kit_anim, ["core_open"], CORE)
	_pulse_kit_anim = BossModel.split_player(_kit_anim, PULSE_CLIPS, PULSE_KIT)
	_pulse_base_anim = BossModel.split_player(_base_anim, VANE_CLIPS, PULSE_BASE)
	BossModel.hide_warden_body(module.warden)
	_both("wake")
	_show_intro_card()


static func _enforce_guard1_materials(root: Node) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		var count := view.mesh.get_surface_count()
		for s in count:
			var src := view.get_active_material(s)
			if not (src is StandardMaterial3D):
				continue
			var mat := src as StandardMaterial3D
			var mat_name := String(mat.resource_name).to_lower()
			var blue_emit := mat.emission_enabled and mat.emission.b > mat.emission.g * 1.15 and mat.emission.b > mat.emission.r * 1.15
			var blue_albedo := mat.albedo_color.b > mat.albedo_color.g * 1.2 and mat.albedo_color.b > mat.albedo_color.r * 1.2
			var brass_like := mat_name.contains("brass") or (mat.metallic > 0.35 and mat.albedo_color.r > 0.72 and mat.albedo_color.g > 0.55 and mat.albedo_color.b < 0.42)
			if blue_emit or blue_albedo or mat_name == "ancient_light":
				var updated := mat.duplicate() as StandardMaterial3D
				updated.albedo_color = Palette.ANCIENT
				updated.emission_enabled = true
				updated.emission = Palette.ANCIENT
				updated.emission_energy_multiplier = FlashGuard.emit(maxf(mat.emission_energy_multiplier, 2.4))
				view.set_surface_override_material(s, updated)
			elif brass_like or mat_name == "ancient_enamel" or String(view.name).begins_with("BellHousing"):
				var updated := EnemyBossCraft.waking_enamel_material(mat, brass_like)
				if not brass_like:
					updated.albedo_color = updated.albedo_color.darkened(0.34)
				Palette.override_surface(view, s, updated)
			elif not mat.emission_enabled:
				var polished := EnemyBossCraft.waking_enamel_material(mat, false)
				polished.albedo_color = polished.albedo_color.darkened(0.18)
				Palette.override_surface(view, s, polished)


func _attach_drill_crown() -> void:
	if _seat == null or not ResourceLoader.exists(crown_path):
		return
	var scene := BossModel.load_scene(crown_path)
	if scene == null:
		return
	scene.name = "WakingDrillCrown"
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in view.mesh.get_surface_count():
			var src := view.mesh.surface_get_material(s)
			var slot := String(src.resource_name) if src != null else ""
			if slot == "ancient_light":
				var glow := Palette.solid(Palette.ANCIENT, 2.8, false)
				Palette.surface_grain(glow)
				view.set_surface_override_material(s, glow)
			else:
				var enamel := EnemyBossCraft.waking_enamel_material(null, false)
				enamel.vertex_color_use_as_albedo = true
				enamel.roughness = 0.54
				enamel.metallic = 0.18
				view.set_surface_override_material(s, enamel)
	_seat.add_child(scene)
	scene.position = Vector3(0.0, -Warden.HALF_HEIGHT, 0.0)
	_crown = scene
	_crown_base_y = scene.position.y


func _build_phase_shroud() -> void:
	if kit == null:
		return
	_shroud = Node3D.new()
	_shroud.name = "WakingPhaseShroud"
	_shroud.position = Vector3(0.0, Warden.HALF_HEIGHT + 1.8, 0.0)
	kit.add_child(_shroud)
	_shroud_core_mat = Palette.solid(Palette.ANCIENT, 1.8, false)
	var collar_mesh := _cached_mesh("waking_phase_collar", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, 1.75, 2.25, 0.42, 18))
	var collar := MeshInstance3D.new()
	collar.name = "PhaseReactorCollar"
	collar.mesh = collar_mesh
	collar.material_override = _shroud_core_mat
	collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shroud.add_child(collar)
	var fin_mesh := _cached_mesh("waking_shroud_fin", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(0.28, 1.65, 1.10)))
	var fin_mat := Palette.solid(Color("cf985c"), 0.38)
	var cage := MeshInstance3D.new()
	cage.name = "DrillGuides"
	cage.mesh = _cached_mesh("waking_drill_guides", func(st: SurfaceTool):
		for i in 6:
			var angle := i * TAU / 6.0
			var ray := Vector3(cos(angle), 0.0, sin(angle))
			_append_box(st, ray * 1.34 + Vector3.UP * 4.3, Vector3(0.24, 8.9, 0.24))
		_append_ring(st, Vector3.ZERO, 1.14, 2.32, 0.25, 24)
		_append_ring(st, Vector3.DOWN * 0.8, 1.88, 2.42, 0.3, 24)
		for i in 3:
			var angle := i * TAU / 3.0
			_append_box(st, Vector3(sin(angle) * 2.2, -0.4, -cos(angle) * 2.2), Vector3(0.3, 1.0, 0.3)))
	cage.material_override = fin_mat
	_shroud.add_child(cage)
	_shroud_shutters.clear()
	for i in 6:
		var angle := TAU * float(i) / 6.0
		var pivot := Node3D.new()
		pivot.name = "ShroudPivot%d" % i
		pivot.rotation.y = -angle
		pivot.position = Vector3(cos(angle) * 2.28, 0.1, sin(angle) * 2.28)
		_shroud.add_child(pivot)
		var fin := MeshInstance3D.new()
		fin.name = "ShroudFin%d" % i
		fin.mesh = fin_mesh
		fin.material_override = fin_mat
		fin.position = Vector3(0.14, 0.35, 0.0)
		fin.rotation.z = -deg_to_rad(PHASE_SHUTTER_DEG[0])
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(fin)
		_shroud_shutters.append(fin)


func phase_visual_state() -> Dictionary:
	return {
		"phase": _phase,
		"staggered": _open,
		"shutter_deg": _shutter_deg,
		"crown_spin_rate": _crown_spin_rate,
		"collar_energy": _shroud_core_mat.emission_energy_multiplier if _shroud_core_mat != null else 0.0,
		"shutter_count": _shroud_shutters.size(),
	}


static func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	_q(st, center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z))
	_q(st, center + Vector3(h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, h.y, -h.z), center + Vector3(h.x, h.y, -h.z))
	_q(st, center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(h.x, h.y, h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, h.z), center + Vector3(-h.x, h.y, h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(-h.x, -h.y, h.z))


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
		_q(st, ti0, to0, to1, ti1)
		_q(st, bo0, bi0, bi1, bo1)
		_q(st, to0, bo0, bo1, to1)
		_q(st, bi0, ti0, ti1, bi1)


static func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)


func _show_intro_card() -> void:
	var card := LoreRows.WAKING_INTRO_CARD
	var pilot_id := ""
	if module != null and module.ctx != null and module.ctx.get("pilot_id") != null:
		pilot_id = String(module.ctx.pilot_id)
	var threat := LoreRows.waking_intro_line(pilot_id)
	_intro_layer = CanvasLayer.new()
	_intro_layer.name = "WakingIntroCard"
	_intro_layer.layer = 40
	add_child(_intro_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_layer.add_child(root)
	_intro_root = root

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 48.0
	panel.offset_right = -48.0
	panel.offset_top = -268.0
	panel.offset_bottom = -172.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Palette.CHARCOAL, 0.88)
	style.border_color = Palette.ANCIENT
	style.border_width_left = 6
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	var title := Label.new()
	title.text = "%s  —  %s" % [String(card["title"]), String(card["subtitle"])]
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Palette.ANCIENT)
	box.add_child(title)

	var line := Label.new()
	line.text = threat
	line.add_theme_font_size_override("font_size", 17)
	line.add_theme_color_override("font_color", Palette.SAND)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)

	_intro_left = float(card["duration_s"])


func dismiss_intro_card() -> void:
	_intro_left = 0.0
	if is_instance_valid(_intro_layer):
		_intro_layer.queue_free()
	_intro_layer = null
	_intro_root = null


func _exit_tree() -> void:
	_restore_frame()
	if get_tree().process_frame.is_connected(_restore_frame):
		get_tree().process_frame.disconnect(_restore_frame)
	dismiss_intro_card()


func _dress_lane(id: String, _warn: float) -> void:
	# A combo can repeat the same attack id while the previous seam is cooling.
	for i in range(module.attacks.size() - 1, -1, -1):
		var hazards: Array = module.attacks[i].hazards
		if hazards.is_empty():
			continue
		var h := hazards.back() as Hazard
		if is_instance_valid(h) and h.attack_id == id and h.shape == Hazard.Shape.LANE:
			WakingBurrow.new().attach(h, module.floor_bodies().get(module.top_floor(), module.pad))
			return


func _restore_frame() -> void:
	if is_instance_valid(_framed):
		_framed.transform = _original
		_framed.fov = _original_fov
	_framed = null


# Dolly along the existing sightline. The arm keeps its own collision and aim targets.
func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.projection != Camera3D.PROJECTION_PERSPECTIVE or not is_instance_valid(kit):
		return
	var ball: Vector3 = module.ctx.player.shown_position()
	var local_ball := cam.to_local(ball)
	if local_ball.z > -6.0 or local_ball.z < -32.0 or MotionPrefs.reduced_motion:
		return
	var lift := _mantle.position.y if _mantle != null else 0.0
	var hub := cam.to_local(kit.global_position + Vector3.UP * (8.0 + lift * 0.35))
	var view := get_viewport().get_visible_rect().size
	var aspect := view.x / maxf(view.y, 1.0)
	var fov := maxf(cam.fov, 64.0)
	var half := tan(deg_to_rad(fov) * 0.5)
	# Reserve the lower HUD band for the feet and extra headroom so raised cutters never clip the top/left edge.
	var vertical := maxf(hub.y + 11.8 + lift * 0.65, (10.5 - hub.y) / 0.74)
	var depth := maxf((absf(hub.x) + 15.0) / aspect, vertical) / half
	var wanted := clampf(depth + hub.z, 0.0, 44.0)
	_retreat = lerpf(_retreat, wanted, 1.0 - exp(-delta * 6.0))
	var back := cam.global_basis.z
	var offset := cam.global_position - kit.global_position
	# Stay inside the hanging hoists even when the ball rolls up the bank.
	var flat := Vector2(offset.x, offset.z)
	var travel := Vector2(back.x, back.z)
	var along := flat.dot(travel.normalized())
	var inside: float = module.BANK_IN - 0.5
	var chord := sqrt(maxf(0.0, inside * inside - flat.length_squared() + along * along))
	var room := maxf(0.0, chord - along) / maxf(travel.length(), 0.001)
	# The dressing runs after the spring arm. Never dolly back through a
	# bank or down through a floor the arm has just cleared.
	if flat.length() >= inside:
		return
	_framed = cam
	_original = cam.transform
	_original_fov = cam.fov
	cam.fov = fov
	# The arena can have 40 m of spare room. Keep the ball at least
	# as large as it is at full extension of the normal boss arm.
	var distance := minf(minf(room, _retreat), maxf(0.0, 12.0 + local_ball.z))
	# Spend spare headroom lowering the eye toward the horizon for monumental boss scale. Preserve the aim basis.
	var headroom := (distance - hub.z) * half * 0.90 - hub.y - 10.5
	var descent := minf(maxf(0.0, headroom), maxf(0.0, offset.y + distance * back.y - 9.0))
	var motion := back * distance - Vector3.UP * (0.78 * descent)
	if motion.is_zero_approx():
		return
	var space := cam.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + motion,
		ChaseCamera.WORLD_BIT | ChaseCamera.CAMERA_BODY_BIT)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		motion = motion.limit_length(maxf(0.0, cam.global_position.distance_to(hit.position) - 0.45))
	cam.global_position += motion


func _input(event: InputEvent) -> void:
	if _intro_left <= 0.0:
		return
	var accept := InputMap.has_action("ui_accept") and event.is_action_pressed("ui_accept")
	var cancel := InputMap.has_action("ui_cancel") and event.is_action_pressed("ui_cancel")
	var jump := InputMap.has_action("cl_jump") and event.is_action_pressed("cl_jump")
	if accept or cancel or jump:
		dismiss_intro_card()


func _physics_process(delta: float) -> void:
	if module == null or not is_instance_valid(module):
		queue_free()
		return
	if _intro_left > 0.0:
		_intro_left -= delta
		if _intro_left <= 0.0:
			dismiss_intro_card()
		elif is_instance_valid(_intro_root) and _intro_left < 0.45:
			_intro_root.modulate.a = clampf(_intro_left / 0.45, 0.0, 1.0)
	var warden = module.warden
	if is_instance_valid(warden):
		BossModel.hide_warden_body(warden)
		var open: bool = warden.staggered()
		if open != _open:
			_open = open
			BossModel.play(_core_anim, "core_open", not open)
		var charging: bool = warden.is_charging()
		if charging != _charging:
			_charging = charging
			var pulse := "pulse_warn" if charging else "pulse"
			BossModel.play(_pulse_base_anim, pulse)
			BossModel.play(_pulse_kit_anim, pulse)
		_step_phase_visuals(warden, delta)
		_mantle.pose(delta, module.phase, module.attack_motion(), _open, module.ctx.player.shown_position())
		var lift := _mantle.position.y
		_seat.global_position = warden.global_position + Vector3.UP * lift
		_anchor.position.y = _anchor_y + lift
		_shroud.position.y = Warden.HALF_HEIGHT + 1.8 + lift
		if _housing != null:
			_housing.position.y = _housing_y + lift
	var dropping: int = module.dropping_floor()
	if dropping != _dropping:
		if dropping != 0:
			_both(FLOOR_CLIPS[dropping - 1][0])
		else:
			_both(FLOOR_CLIPS[_dropping - 1][1])
		_dropping = dropping
	if module.state == module.DEFEATED and not _defeated:
		_defeated = true
		BossModel.play(_base_anim, "pit_defeat")
		BossModel.play(_pulse_base_anim, "pit_defeat")


func _step_phase_visuals(warden, delta: float) -> void:
	var chunks := int(warden.chunks_left()) if warden.has_method("chunks_left") else BossPosture.CHUNKS
	var derived_phase := clampi(1 + BossPosture.CHUNKS - chunks, 1, 3)
	var mod_phase := int(module.phase) if module.get("phase") != null else 1
	var next := clampi(maxi(derived_phase, mod_phase), 1, 4)
	if next != _phase:
		_phase = next
		for part in _shaft:
			part.visible = _phase != 4
	var calm := MotionPrefs.reduced_motion
	var cadence: float = 0.35 if _open else float(PHASE_CADENCE[_phase - 1])
	if _pulse_base_anim != null:
		_pulse_base_anim.speed_scale = 1.0 if calm else cadence
	if _pulse_kit_anim != null:
		_pulse_kit_anim.speed_scale = 1.0 if calm else cadence
	_crown_spin_rate = 0.12 if _open else float(PHASE_CROWN_SPIN[_phase - 1])
	if not calm:
		_clock += delta * cadence
	var wave := 0.0 if calm else sin(_clock * TAU * (0.65 if _phase == 4 else 1.4))
	var amp := 0.10 if EnemyBossCraft.FlashGuard.on else 0.25
	_shutter_deg = STAGGER_SHUTTER_DEG if _open else float(PHASE_SHUTTER_DEG[_phase - 1])
	var rad := deg_to_rad(_shutter_deg + (0.0 if calm else 3.5 * wave))
	for fin in _shroud_shutters:
		if is_instance_valid(fin):
			fin.rotation.z = -rad
	if _shroud_core_mat != null:
		var col := Palette.ANCIENT if _open else Palette.ANCIENT.lerp(Palette.AMBER, 0.22 * float(_phase - 1))
		var base_e := EnemyBossCraft.FlashGuard.spike(2.0, 4.8) if _open else (1.8 if _phase == 1 else (3.0 if _phase == 2 else EnemyBossCraft.FlashGuard.spike(2.2, 4.2)))
		if _phase == 4 and not _open:
			col = Color("ff5421")
			base_e = FlashGuard.emit(3.2)
		_shroud_core_mat.albedo_color = col
		_shroud_core_mat.emission = col
		_shroud_core_mat.emission_energy_multiplier = EnemyBossCraft.FlashGuard.spike(base_e, base_e * (1.0 + amp * wave))
	if is_instance_valid(_crown):
		if not calm:
			_crown.rotation.y += _crown_spin_rate * delta
		var lift := -0.45 if _open else float(PHASE_CROWN_LIFT[_phase - 1])
		_crown.position.y = _crown_base_y + lift


func _both(clip: String) -> void:
	BossModel.play(_base_anim, clip)
	BossModel.play(_kit_anim, clip)
	if clip in VANE_CLIPS:
		BossModel.play(_pulse_base_anim, clip)
