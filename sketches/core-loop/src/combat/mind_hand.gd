extends "res://src/combat/counter.gd"

const HordeSkin := preload("res://src/combat/horde_skin.gd")
const Habits := preload("res://src/combat/habits.gd")
const Icons := preload("res://src/ui/icons.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const LANE_LENGTH := 18.0
const LANE_WIDTH := 2.6
const STRIKE_DAMAGE := 10.0
const STRIKE_SHOVE := 6.0
const WARN := 1.4
const BRACE := 5.0
const BRACE_MULT := 1.6
const PLATING_SCALE := 0.5
const HP := 90.0
const ARM_HEIGHT := 4.2
const LENS_RADIUS := 0.7
const TAKEOVER_RANGE := 24.0
const TAKEOVER_COOLDOWN := 8.0
const HIT_FLASH_SECONDS := 0.08
const HIT_FLASH_SPEEDUP := DEFAULT_HIT_FLASH_SECONDS / HIT_FLASH_SECONDS
const MODEL := "res://assets/models/bosses/mind_hand.glb"

static var model_path := MODEL
static var _warned_models := {}
static var _rim_masks := {}


static func reset_for_tests() -> void:
	model_path = MODEL
	_warned_models.clear()
	_rim_masks.clear()


static func _build_lens_mesh(r: float) -> ArrayMesh:
	return _build_lathe_mesh([
		[-r, 0.0], [-r * 0.72, r * 0.78], [0.0, r * 1.04],
		[r * 0.72, r * 0.78], [r, 0.0],
	], 12)


static func _build_finger_mesh() -> ArrayMesh:
	return CraftGeo.bevel_box(Vector3(0.18, 0.92, 0.14), 0.025)

var habit := ""
var braced_kinds: Array = []
var adaptations := 0
var strikes_landed := 0
var takeovers_started := 0
var takeovers_interrupted := 0
var takeovers_completed := 0
var boss_phase := 1
var _deck_center := Vector3.ZERO
var _deck_radius := INF
var button_bound := false
var _takeover_husk: AllyHusk.HuskUnit = null
var _takeover_cd := 2.0
var _lens: Node3D
var _lens_glass: MeshInstance3D
var _icon: Sprite3D
var _joints: Array = []
var _fingers: Array[Node3D] = []
var _finger_tension := 0.0
var _palm_clock := 0.0
var _model: Node3D
var _anim: AnimationPlayer
var _seen_phase := -1
var _skin_rim: StandardMaterial3D
var _skin_rim_albedo := Color.WHITE


func _configure(threat: float) -> void:
	_deck_radius = INF
	_set_health(HP * threat)
	plating = float(spec.get("plating", 20.0))
	scrap_value = 10
	weight = 2.5
	walk_speed = 2.2
	keep_near = 11.0
	keep_far = 24.0
	attack_range = 17.0
	warn_seconds = WARN
	live_seconds = BRACE
	rest_seconds = 3.0
	interruptible = false


func _update_flash(delta: float) -> void:
	super._update_flash(delta * HIT_FLASH_SPEEDUP)


func crushable() -> bool:
	return not button_bound


func takes_no_damage() -> bool:
	return button_bound


func take_damage(amount: float) -> float:
	if button_bound:
		if not _dead:
			flash()
		return 0.0
	return super(amount)


func braced() -> bool:
	return phase == Phase.LIVE and habit != ""


func lens_point() -> Vector3:
	return _lens.global_position if _lens != null else global_position + Vector3.UP * ARM_HEIGHT


func plating_for(hit_kind: String, part: String) -> float:
	if part == "takeover_node" and is_instance_valid(_takeover_husk) and _takeover_husk.takeover_active:
		return 0.0
	if part == "lens" and braced():
		return 0.0
	if braced() and hit_kind in braced_kinds:
		return plating * BRACE_MULT
	return plating


func weak_points() -> Array:
	var out: Array = []
	if is_instance_valid(_takeover_husk) and _takeover_husk.takeover_active:
		out.append({"id": "takeover_node", "at": _takeover_husk.takeover_node_pos, "radius": AllyHusk.TAKEOVER_NODE_RADIUS})
	if braced():
		out.append({"id": "lens", "at": lens_point(), "radius": LENS_RADIUS})
	return out


func patrol_deck(center: Vector3, extent: float) -> void:
	_deck_center = center
	_deck_radius = extent


# Keep the orbit on the deck. Following the ball over the rim otherwise
# drops the hand into a repeated fall and floor rescue. Hits still dislodge it.
func _roam(to_ball: Vector3) -> Vector3:
	var desired := super(to_ball)
	if is_inf(_deck_radius):
		return desired
	var offset := global_position - _deck_center
	offset.y = 0.0
	return ((offset + desired).limit_length(_deck_radius) - offset).limit_length(walk_speed)


func _step_counter(delta: float, tick_dt: float) -> void:
	super(delta, tick_dt)
	if _dead or not _in_play():
		return
	_takeover_cd = maxf(0.0, _takeover_cd - delta)
	if is_instance_valid(_takeover_husk):
		if not _takeover_husk.takeover_active:
			_takeover_husk = null
		return
	if phase == Phase.ROAM and not stunned() and _takeover_cd <= 0.0:
		_try_husk_takeover()


func _ally_husks():
	if world_root == null:
		return null
	var combat = world_root.get_node_or_null("Combat")
	return combat.get("ally_husks") if combat != null else null


func _try_husk_takeover() -> bool:
	var mgr = _ally_husks()
	if mgr == null or not mgr.has_method("first_takeover_target"):
		return false
	var husk: AllyHusk.HuskUnit = mgr.first_takeover_target(global_position, TAKEOVER_RANGE)
	if husk == null:
		return false
	return attempt_husk_takeover(husk)


func attempt_husk_takeover(husk: AllyHusk.HuskUnit) -> bool:
	var mgr = _ally_husks()
	if mgr == null or husk == null or not is_instance_valid(husk):
		return false
	if not mgr.begin_takeover(husk, self, AllyHusk.TAKEOVER_WARN_SECONDS):
		return false
	_takeover_husk = husk
	takeovers_started += 1
	_facing(husk.global_position - global_position)
	return true


func on_struck(hit_kind: String, part: String, _result: Dictionary) -> void:
	if is_instance_valid(_takeover_husk) and _takeover_husk.takeover_active:
		var mgr = _ally_husks()
		if mgr != null and (part == "takeover_node" or hit_kind != ""):
			mgr.interrupt_takeover(_takeover_husk, "shot" if part == "takeover_node" else hit_kind)


func on_takeover_interrupted(_husk) -> void:
	_takeover_husk = null
	_takeover_cd = TAKEOVER_COOLDOWN
	takeovers_interrupted += 1
	_end()
	staggers += 1
	stun_left = maxf(stun_left, AllyHusk.TAKEOVER_STUN_SECONDS)


func on_takeover_completed(_husk) -> void:
	_takeover_husk = null
	_takeover_cd = TAKEOVER_COOLDOWN
	takeovers_completed += 1


func _wants_attack(to_ball: Vector3) -> bool:
	return to_ball.length() <= attack_range and fleet != null and fleet.habits.top() != ""


func _commit(to_ball: Vector3) -> Node3D:
	habit = fleet.habits.top()
	if habit == "":
		return null
	var brace: Dictionary = Habits.BRACES[habit]
	braced_kinds = brace["kinds"]
	_facing(to_ball)
	var lane := _commit_lane(Threat.Type.LANE, global_position, to_ball, LANE_LENGTH, LANE_WIDTH)
	adaptations += 1
	fleet.mind_adapt(habit, String(brace["icon"]), lens_point())
	_show_icon(String(brace["icon"]))
	return lane


func _go_live() -> void:
	var lane := telegraph()
	if lane != null and lane.contains(_real_ball()):
		strikes_landed += 1
		hit_player.emit(ChallengeDials.damage("mind", STRIKE_DAMAGE, boss_phase), lane.dir * STRIKE_SHOVE)
	if fleet != null:
		fleet.events().weak_point_opened.emit("lens", lens_point(), BRACE)


func _live(_delta: float) -> bool:
	return true


func _on_end() -> void:
	habit = ""
	braced_kinds = []
	if _icon != null:
		_icon.visible = false


func _show_icon(id: String) -> void:
	if _icon == null:
		return
	_icon.texture = Icons.texture(id)
	_icon.modulate = Palette.HAZARD
	_icon.visible = true


func _ceramic_mat(mat: StandardMaterial3D) -> StandardMaterial3D:
	if mat != null and mat.albedo_texture == null:
		Palette.apply_look_pbr(mat, "ancient-enamel-ceramic", 1.8, 0.72, true)
	return mat


func _build_crew() -> void:
	radius = 0.7
	half_height = 1.8
	_crew = _add_capsule(0.7, 3.6, Roster.ANCIENT_ENAMEL)
	_ceramic_mat(_material)
	var ceramic_enamel := _ceramic_mat(_enamel())
	var base := MeshInstance3D.new()
	base.mesh = CraftGeo.bevel_cyl(1.1, 0.55, 0.5, 12)
	base.material_override = ceramic_enamel
	base.position = Vector3(0.0, -1.55, 0.0)
	_visual_parent().add_child(base)
	var at := Vector3(0.0, -1.3, 0.0)
	for i in 3:
		var joint := Node3D.new()
		joint.position = at
		_visual_parent().add_child(joint)
		_joints.append(joint)
		var bone := MeshInstance3D.new()
		bone.mesh = CraftGeo.bevel_cyl(0.18, 0.14, 1.6, 10)
		bone.material_override = _ceramic_mat(_plate_material()) if i == 1 else ceramic_enamel
		bone.position = Vector3(0.0, 0.8, 0.0)
		joint.add_child(bone)
		if i == 1:
			_add_crack(bone, Vector3(0.0, 0.0, 0.2), 0.7)
		var seam := _seam(Vector3(0.4, 0.06, 0.4), Vector3.ZERO, joint)
		if seam != null and seam.material_override is StandardMaterial3D:
			_ceramic_mat(seam.material_override as StandardMaterial3D)
		at += Vector3.UP * 1.6
	_lens = Node3D.new()
	_lens.position = Vector3(0.0, ARM_HEIGHT - 0.8, 0.0)
	add_child(_lens)
	_lens_glass = MeshInstance3D.new()
	_lens_glass.mesh = _build_lens_mesh(LENS_RADIUS)
	_lens_glass.material_override = _ceramic_mat(Palette.solid(Roster.ANCIENT_LIGHT, 1.2))
	_lens.add_child(_lens_glass)
	var side_eye_mesh := _build_lens_mesh(0.25)
	var side_eye_mat := _ceramic_mat(Palette.solid(Roster.ANCIENT_LIGHT, 0.8))
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = side_eye_mesh
		eye.material_override = side_eye_mat
		eye.position = Vector3(side * 0.75, -0.2, 0.2)
		_lens.add_child(eye)
	_build_palm_fingers()
	_icon = Sprite3D.new()
	_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_icon.no_depth_test = true
	_icon.pixel_size = 0.02
	_icon.position = Vector3(0.0, 1.3, 0.0)
	_icon.visible = false
	_lens.add_child(_icon)
	_dress_model()


func _build_palm_fingers() -> void:
	_fingers.clear()
	var finger_mat := _ceramic_mat(_enamel())
	var count := 5
	for i in count:
		var angle := lerpf(-1.05, 1.05, float(i) / float(count - 1))
		var pivot := Node3D.new()
		pivot.name = "PalmFinger%d" % i
		pivot.position = Vector3(sin(angle) * (LENS_RADIUS + 0.12), cos(angle) * (LENS_RADIUS + 0.10) * 0.65, 0.12)
		pivot.rotation.z = -angle * 0.85
		var blade := MeshInstance3D.new()
		blade.mesh = _build_finger_mesh()
		blade.material_override = finger_mat
		blade.position = Vector3(0.0, 0.44, 0.0)
		pivot.add_child(blade)
		_lens.add_child(pivot)
		_fingers.append(pivot)


func finger_tension() -> float:
	return _finger_tension


func _dress_model() -> void:
	var loaded := BossModel.load_scene(model_path)
	if loaded == null:
		_warn_model("model unavailable")
		return
	var player := BossModel.player_of(loaded)
	var skin := loaded.find_child("MindHandSkin", true, false) as MeshInstance3D
	if skin == null or skin.mesh == null or player == null or not player.has_animation("still_track"):
		loaded.free()
		_warn_model("malformed skin")
		return
	var body_surface := -1
	var rim_surface := -1
	for i in skin.mesh.get_surface_count():
		var mat := skin.mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null:
			continue
		if mat.resource_name.begins_with("M1"):
			body_surface = i
		elif mat.resource_name.begins_with("M4") and mat.albedo_texture != null:
			rim_surface = i
	if body_surface < 0 or rim_surface < 0:
		loaded.free()
		_warn_model("skin lacks body or signal material")
		return
	var rim_source := skin.mesh.surface_get_material(rim_surface) as StandardMaterial3D
	var rim_mask := _skin_rim_mask(rim_source.albedo_texture)
	if rim_mask == null:
		loaded.free()
		_warn_model("signal texture unavailable")
		return
	_material = skin.mesh.surface_get_material(body_surface).duplicate() as StandardMaterial3D
	_base_color = _material.albedo_color
	skin.set_surface_override_material(body_surface, _material)
	_skin_rim = rim_source.duplicate() as StandardMaterial3D
	_skin_rim_albedo = _skin_rim.albedo_color
	# The static proxy shows resting glass and closed plating. Only the rig opens the lens and warning ring.
	HordeSkin.set_atlas_quadrants(_material, Palette.CHARCOAL, Palette.CHARCOAL, Palette.SAND, Palette.VERDIGRIS)
	HordeSkin.set_atlas_quadrants(_skin_rim, Palette.TURQUOISE, Palette.SLATE, PLATE_CLOSED, Palette.CHARCOAL)
	_skin_rim.emission_texture = rim_mask
	_skin_rim.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_tint_materials.append(_skin_rim)
	skin.set_surface_override_material(rim_surface, _skin_rim)
	_paint_plate(_skin_rim, tint_state)
	_skin_rim.albedo_color = _skin_rim_albedo
	for mesh in _visual_parent().find_children("*", "MeshInstance3D", true, false):
		BossModel.hide_primitive(mesh)
		mesh.visible = false
	for mesh in _lens.find_children("*", "MeshInstance3D", true, false):
		BossModel.hide_primitive(mesh)
		mesh.visible = false
	loaded.name = "MindHandModel"
	_visual_parent().add_child(loaded)
	_model = loaded
	_anim = player
	BossModel.own_clips(_anim)
	BossModel.loop_clip(_anim, "still_track")
	_anim.set_blend_time("exact_strike", "brace", BossModel.blend_for("brace"))
	_anim.set_blend_time("recover", "still_track", BossModel.blend_for("still_track"))
	BossModel.play(_anim, "still_track")


func _skin_rim_mask(texture: Texture2D) -> ImageTexture:
	if _rim_masks.has(texture):
		return _rim_masks[texture]
	var image := texture.get_image()
	if image == null or image.is_empty():
		return null
	if image.is_compressed():
		image.decompress()
	var mask := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGB8)
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			var seam := color.b > 0.75 and color.r < 0.35 and color.g < 0.65
			mask.set_pixel(x, y, Color.WHITE if seam else Color.BLACK)
	var result := ImageTexture.create_from_image(mask)
	_rim_masks[texture] = result
	return result


func _warn_model(reason: String) -> void:
	if not _warned_models.has(model_path):
		_warned_models[model_path] = true
		push_warning("mind_hand: %s '%s'; keeping the primitive hand" % [reason, model_path])


func set_tint(state: String) -> void:
	super.set_tint(state)
	if _skin_rim != null:
		_skin_rim.albedo_color = _skin_rim_albedo


func _cue_model() -> void:
	if _anim == null or phase == _seen_phase:
		return
	var from := _seen_phase
	_seen_phase = phase
	match phase:
		Phase.WARN:
			BossModel.play(_anim, "quote_warn")
		Phase.LIVE:
			BossModel.play(_anim, "exact_strike")
			_anim.queue("brace")
		Phase.ROAM:
			if from != -1:
				BossModel.play(_anim, "recover")
				_anim.queue("still_track")


func _pose() -> void:
	_cue_model()
	if _lens == null or target == null:
		return
	var to := _ball() - _lens.global_position
	if to.length() > 0.5:
		_lens.global_basis = Basis.looking_at(to.normalized(), Vector3.UP if absf(to.normalized().y) < 0.95 else Vector3.FORWARD)
	var open := 1.5 if braced() else (1.0 + 0.3 * clampf(_t / warn_seconds, 0.0, 1.0) if phase == Phase.WARN else 1.0)
	_lens_glass.scale = Vector3.ONE * open
	(_lens_glass.material_override as StandardMaterial3D).emission_energy_multiplier = FlashGuard.spike(1.2, 3.0) if braced() else 1.2
	var calm := MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
	_palm_clock += get_physics_process_delta_time()
	var warn_u := clampf(_t / warn_seconds, 0.0, 1.0) if phase == Phase.WARN else 0.0
	_finger_tension = warn_u if phase == Phase.WARN else (-0.45 if braced() else 0.0)
	for i in _fingers.size():
		var finger := _fingers[i]
		if not is_instance_valid(finger):
			continue
		var curl := 0.0
		if phase == Phase.WARN:
			var tremor := 0.0 if calm else sin(_palm_clock * 24.0 + float(i) * 1.3) * 0.07 * warn_u
			curl = lerpf(0.12, 0.82, warn_u) + tremor
		elif braced():
			curl = -0.58
		elif not calm:
			curl = 0.06 * sin(_palm_clock * 2.2 + float(i) * 0.9)
		finger.rotation.x = curl
	if phase == Phase.WARN and not _joints.is_empty():
		(_joints[1] as Node3D).rotation.x = -0.5 * warn_u
	elif not _joints.is_empty():
		(_joints[1] as Node3D).rotation.x = 0.0
