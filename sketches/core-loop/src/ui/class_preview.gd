extends SubViewportContainer

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const CosmeticWear := preload("res://src/core/cosmetic_wear.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const PilotAntics := preload("res://src/presentation/pilot_antics.gd")
const PilotCrests := preload("res://src/presentation/pilot_crests.gd")
const PilotGlance := preload("res://src/presentation/pilot_glance.gd")
const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const PilotOutriggers := preload("res://src/presentation/pilot_signature_outriggers.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const YARD_KIT := "res://assets/models/world_one/bay_kit.glb"
const WorldGrade := preload("res://src/presentation/world_grade.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const PreviewStage := preload("res://src/ui/preview_stage.gd")


const LOOP := 3.6
const MENU_EXPOSURE := 1.75
const REST := {"pylon_engineer": 0.54, "runner_gunner": 0.3, "demolitions_caster": 0.64, "tarn": 0.48,
	"remembered_cannon": 0.22, "tally": 0.3, "line_splicer": 0.44, "patch": 0.44}
const BOB := 0.08
const REST_SPIN := 2.5
const SHOW_FACE := 1.6
const PULL_BACK := 0.65
const NEAR_OFFSET := Vector3(0.46, 0.39, 1.83)
const SHELL_PORTRAITS := {"remembered_cannon": Vector3(-1.65, 0.76, 3.45)}
const PORTRAIT_WINDOW := 0.93
const NEAR_LOOK := Vector3(0.0, 0.19, 0.0)
const NEAR_FOV := 33.0
# A card showing less width over height than this steps the close view back, so the pilot's face and paws stay in it.
const NEAR_SHAPE := 0.95
const FOLLOW_OFFSET := Vector3(-0.4, 0.95, 7.3)
const FOLLOW_LOOK := Vector3(0.0, 0.25, 0.0)
# How far ahead of the ball each move lands, so the camera holds both.
const LEAD := {"pylon_engineer": -0.4, "runner_gunner": 0.7, "demolitions_caster": 0.8, "tarn": 0.8, "tally": 0.4,
	"remembered_cannon": 0.8}
# How much of the ball's climb the camera takes, so the ground it acts on stays in frame. A swing on a cable is the
# move itself, so the camera goes further up with it.
const FOLLOW_CLIMB := 0.6
const CLIMB := {"pylon_engineer": 0.85}
const FOLLOW_FOV := 41.0
const FOLLOW_RATE := 5.0
const WALL_X := -2.8
const ANCHOR := Vector3(-2.45, 3.4, 0.0)
const TETHER := 2.7

static var reduced_motion := false
static var freeze_idle_for_capture := false

var def: Resource
var open := 0.0
var clock := 0.0
var ball: Node3D
# Whose shell this shows. Whoever makes the preview hands it in; without one it is the plain shell.
var profile = null
var paint_id := "":
	set(value):
		var changed := paint_id != value
		paint_id = value
		if _core != null:
			var previous := variant
			_sync_variant()
			# A variant change already repaints the replacement shell.
			if changed and previous == variant:
				_paint_shell()
var variant := "":
	set(value):
		if value == variant:
			return
		variant = value
		if _core != null and _shell_rec.size() > 0:
			_refit_shell()
var heft_class := 1:
	set(value):
		heft_class = clampi(value, 1, 5)
		if _painter != null and not _shell_rec.is_empty():
			_painter.set_heft_class(_shell_rec, heft_class, is_inside_tree())

var _shell_rec := {}
var _viewport: SubViewport
var _camera: Camera3D
var _core: Node3D
var _pod: Node3D
var _pilot: Node3D
var _props := {}
var _locked := false
var _sun: DirectionalLight3D
var _stage: PreviewStage
var _last := Vector3.ZERO
var _heading := 0.0
var _follow := Vector3.ZERO
var _time := 0.0
var _painter
var _animator: AnimationPlayer
var _hold_at := 0.0
# How much of the picture's width the card is showing.
var _window_w := 0.0
var _focused := false
var _watch := 0.0
var last_focus_clip := ""
var ui_profile = null
var antic
var _glance: SkeletonModifier3D
var _liveliness: SkeletonModifier3D
var _crests: Array[Node3D] = []
var _outriggers: PilotOutriggers
var look_weight := 0.0
var _look := {"yaw": 0.0, "pitch": 0.2, "dist": LOOK_DIST}
var _look_idle := LOOK_HOLD
var look_dragging := false
var sitting := false
const UNLOCK_CLIP := "unlock"
const UNLOCK_SEEN := "unlock_clip_"
const BASE_BLEND: float = PilotReactions.BASE_BLEND
const ANTIC_PERIOD := 9.0
const LOOK_DIST := 3.2
const LOOK_NEAR := 1.4
const LOOK_FAR := 6.0
const LOOK_HOLD := 1.4
const LOOK_RATE := 6.0
const LOOK_DRAG := 0.009
static var _sitting_unlocks := {}


static func reset_for_tests() -> void:
	_sitting_unlocks.clear()
	reduced_motion = false
	freeze_idle_for_capture = false


const PILOT_ALIASES := {"patch": "line_splicer"}
const EXTRA_PROP_BUILDERS := {
	"tarn": &"_build_tarn_props",
	"line_splicer": &"_build_patch_props",
}
const EXTRA_POSE_HANDLERS := {
	"tarn": &"_tarn",
	"line_splicer": &"_patch",
}


static func _shell_id(id: String) -> String:
	return String(PILOT_ALIASES.get(id, id))


static func _has_shell(id: String) -> bool:
	var key := _shell_id(id)
	return HeroAssets.SHELLS.has(key)


var _preparing := 0
var _asked := false
var _finish_shell: Array[Callable] = []


func _init(class_def: Resource = null, size_hint := Vector2(380.0, 260.0), portrait := false, staged := false) -> void:
	def = class_def
	stretch = true
	custom_minimum_size = size_hint
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.size = Vector2i(size_hint)
	add_child(_viewport)
	if staged:
		set_process(false)
		_preparing = 1
		return
	_build_stage(portrait)
	if portrait and def != null and not SHELL_PORTRAITS.has(def.id):
		_painter = HeroAssets.previewing()
		_pod = Node3D.new()
		_viewport.add_child(_pod)
		_fit_pilot()
		# A card narrower than it is tall keeps the pilot's whole width.
		if size_hint.x < size_hint.y:
			_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_camera.fov = 39.0 if size_hint.x < size_hint.y else 33.0
		_camera.transform = Transform3D(Basis(), Vector3(-0.58, 0.39, -1.50)).looking_at(Vector3(0.0, 0.15, 0.0))
		return
	if def != null and _has_shell(def.id):
		if portrait:
			# The view steps back until the whole ball is in it. No lane or target stands beside it.
			_window_w = size_hint.x * PORTRAIT_WINDOW
			_locked = true
		_build_shell()
		_finish_preview()


func prepared() -> bool:
	return _preparing == 0


# On a first start the driver has yet to compile the cockpit, and a view drawn before that waits.
# So with first_draws the view stays dark, and the card keeps its portrait, until that is done.
func prepare_next(first_draws: Node = null) -> void:
	if first_draws != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# A quick pick hides the roster before the cockpit has drawn. Keep the
	# selected viewport rendering beneath its portrait until boarding.
	elif _preparing and (not is_visible_in_tree() or _viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED):
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	match _preparing:
		1:
			_build_stage(false)
			_preparing = 2
		2:
			_sync_variant()
			_build_shell(false)
			_frame(0.0)
			_preparing = 3
		3:
			if not _finish_shell.is_empty():
				_finish_shell.pop_front().call()
				return
			if not _shell_rec.is_empty():
				_fit_pilot()
			_preparing = 4
		4:
			_finish_preview()
			_preparing = 5
			if first_draws == null:
				_show_prepared()
		5:
			if first_draws != null:
				if not first_draws.title_open:
					return
				if not _asked:
					_asked = true
					first_draws.mark()
				if not first_draws.settled():
					return
				_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_show_prepared()


func _show_prepared() -> void:
	_preparing = 0
	set_process(true)


func _finish_preview() -> void:
	_build_props()
	clock = _rest_phase() * LOOP
	_pose(_rest_phase() - 0.01)
	_pose(_rest_phase())
	_follow = ball.position
	_frame(0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _painter != null:
		_painter.free()


# The card may show only the middle of the picture. The close view steps back until the whole ball is in it.
func set_window(width: float) -> void:
	_window_w = width


func set_locked(value: bool) -> void:
	_locked = value
	if _locked:
		for prop in _props.values():
			prop.hide()


func playing() -> bool:
	return open > 0.5


func reset() -> void:
	open = 0.0
	clock = 0.0
	_time = 0.0
	_focused = false
	_watch = 0.0
	look_dragging = false
	look_weight = 0.0
	_look_idle = LOOK_HOLD
	_look = {"yaw": 0.0, "pitch": 0.2, "dist": LOOK_DIST}
	if antic != null:
		antic.apply(-1.0)
	_reset_liveliness()
	seat_pilot()
	if ball != null:
		if def != null and _has_shell(def.id):
			_pose(_rest_phase() - 0.01)
			_pose(_rest_phase())
		_follow = ball.position
		_frame(0.0)


func _rest_phase() -> float:
	return REST.get(def.id, 0.5) if def != null else 0.5


func _build_stage(portrait: bool) -> void:
	var tint: Color = def.color if def != null else Palette.SAND
	_camera = Camera3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Palette.SAND
	env.ambient_light_energy = WorldLook.PREVIEW.energy
	WorldGrade.menu(env, MENU_EXPOSURE)
	_camera.environment = env
	_viewport.add_child(_camera)
	var lights := preview_lights(_viewport, tint, true)
	if portrait:
		return
	_sun = lights[0]
	_stage = PreviewStage.new()
	_viewport.add_child(_stage)
	_viewport.transparent_bg = false
	_stage.dress(env)
	_stage.light(_sun)


static func preview_lights(viewport: Node, tint: Color, rim_light: bool) -> Array:
	var made: Array = []
	var sun := DirectionalLight3D.new()
	sun.name = "PreviewSun"
	sun.rotation_degrees = WorldLook.PREVIEW.sun_rotation
	sun.light_energy = WorldLook.PREVIEW.sun_energy
	viewport.add_child(sun)
	made.append(sun)
	if rim_light:
		var rim := DirectionalLight3D.new()
		rim.name = "PreviewRim"
		rim.rotation_degrees = WorldLook.PREVIEW.rim_rotation
		rim.light_color = tint
		rim.light_energy = WorldLook.PREVIEW.rim_energy
		rim.shadow_enabled = false
		viewport.add_child(rim)
		made.append(rim)
	return made


func _build_shell(seat := true) -> void:
	if _painter == null:
		_painter = HeroAssets.previewing()
	ball = Node3D.new()
	ball.name = "Shell"
	_viewport.add_child(ball)
	if seat:
		_shell_rec = _painter.fit_shell_into(ball, _shell_id(def.id), variant, heft_class, _tints())
	else:
		_shell_rec = _painter.start_shell(ball, _shell_id(def.id), variant, heft_class, _tints(), _finish_shell)
	if _shell_rec.is_empty():
		_build_primitive_shell()
		return
	_core = _shell_rec.core
	_pod = _shell_rec.pod
	if seat:
		_fit_pilot()


func _refit_shell() -> void:
	if antic != null:
		antic.seat()
	if _pilot != null and is_instance_valid(_pilot):
		PilotReactions.reset_driver(_pilot)
	var at := _core.transform
	var facing := _pod.rotation.y
	for node in [_core, _pod]:
		ball.remove_child(node)
		node.free()
	_glance = null
	_liveliness = null
	_pilot = null
	_crests.clear()
	_outriggers = null
	_shell_rec = _painter.fit_shell_into(ball, _shell_id(def.id), variant, heft_class, _tints())
	if _shell_rec.is_empty():
		_build_primitive_shell()
		return
	_core = _shell_rec.core
	_pod = _shell_rec.pod
	_core.transform = at
	_pod.rotation.y = facing
	_fit_pilot()
	_paint_shell()


func _sync_variant() -> void:
	if profile == null:
		return
	var worn := CosmeticWear.worn(profile, _shell_id(def.id), "shell")
	variant = String(Cosmetics.row(worn).get("asset", "")) if worn != "" else ""


# Shows the shell and the paint this player has on this pilot.
func wear(player_profile) -> void:
	profile = player_profile
	paint_id = CosmeticWear.worn(profile, def.id, "paint")


func _tints() -> Dictionary:
	var tints := {"class": def.color}
	if paint_id != "" and _painter != null:
		var tint = _painter.paint_tint(_shell_id(def.id), paint_id)
		if tint != null:
			tints["paint"] = tint
	return tints


func _is_reduced_motion() -> bool:
	return reduced_motion or HighdraftFx.preferred or PilotAntics.reduced_motion


func _reset_liveliness() -> void:
	if _liveliness != null and is_instance_valid(_liveliness):
		_liveliness.set("reduced_motion_override", 1 if _is_reduced_motion() else 0)
		_liveliness.set("liveliness_weight", 0.0 if _is_reduced_motion() else 1.0)
		_liveliness.reset_state()
	if _glance != null and is_instance_valid(_glance):
		_glance.turn = 0.0
		if _pilot != null and is_instance_valid(_pilot) and _pilot.is_inside_tree():
			_glance.observe(false, Vector3.ZERO, 1.0)
	if _pilot != null and is_instance_valid(_pilot):
		PilotReactions.reset_driver(_pilot)


func _fit_pilot() -> void:
	var fitted: Dictionary = _painter.fit_pilot_into(_pod, _shell_id(def.id), def.color)
	if fitted.is_empty():
		return
	_pilot = fitted.pilot
	_animator = fitted.get("animator")
	_glance = PilotGlance.seat(_pilot, _shell_id(def.id))
	_liveliness = _glance.liveliness() if _glance != null else PilotLiveliness.attach(_pilot, _shell_id(def.id))
	if _liveliness != null:
		_liveliness.set("reduced_motion_override", 1 if _is_reduced_motion() else 0)
	var morph_drv = PilotReactions.driver_for(_pilot, _shell_id(def.id))
	if morph_drv != null:
		morph_drv.set_reduced_motion(_is_reduced_motion())
	var shell_id := _shell_id(def.id)
	if PilotCrests.FITTINGS.has(shell_id):
		_crests = PilotCrests.mount(_pilot, shell_id)
	if ball == null:
		seat_pilot()
		return
	if PilotCrests.FITTINGS.has(shell_id) and PilotCrests.FITTINGS[shell_id].has("kit") and not PilotCrests.hand_built(_pilot):
		_outriggers = PilotOutriggers.new(_pod, PilotCrests.FITTINGS[shell_id].kit, null, null, true)
		_outriggers.step(0.0, Vector2.ZERO, 0.0, 0.0, false, _is_reduced_motion(), null)
	HeroAssets.bind_cockpit(_liveliness, _pod)
	var craft := _pod.get_node_or_null(CraftBall.NODE_NAME)
	if craft != null:
		craft.hush_wall()
	antic = PilotAntics.new({"holder": ball, "core": _core, "pod": _pod, "pilot": _pilot, "animator": _animator}, shell_id)
	seat_pilot()


func seat_pilot() -> String:
	return PilotReactions.seat_idle(_animator, _pilot)


# Plays one of the pilot's reactions up to its fullest beat, halfway, and stays there. A finished clip would fall back
# to the rest pose, so the card steps it by hand.
func react(clip: String) -> void:
	if _pilot == null:
		return
	if _animator != null and _animator.has_animation(clip):
		_animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_animator.play(clip)
		_hold_at = _animator.get_animation(clip).length * 0.5
		_animator.advance(_hold_at if _is_reduced_motion() else 0.0)
	PilotReactions.drive_reaction(_pilot, clip, _shell_id(def.id))


func focus_clip() -> String:
	if _animator == null or _pilot == null or def == null or not _animator.has_animation(UNLOCK_CLIP) or not _unlock_due():
		return ""
	_animator.play(UNLOCK_CLIP, BASE_BLEND if _animator.is_playing() else 0.0)
	_animator.advance(0.0)
	if not _animator.animation_finished.is_connected(_on_clip_finished):
		_animator.animation_finished.connect(_on_clip_finished)
	PilotReactions.drive_reaction(_pilot, UNLOCK_CLIP, _shell_id(def.id))
	return UNLOCK_CLIP


func track_focus() -> void:
	if playing() and not _focused:
		_focused = true
		last_focus_clip = focus_clip()
	elif not playing():
		_focused = false


func _on_clip_finished(_clip: StringName) -> void:
	seat_pilot()


func _unlock_due() -> bool:
	_resolve_launch()
	var node := get_parent()
	while node != null:
		if node.get("locked") == true:
			return false
		node = node.get_parent()
	if sitting:
		if _sitting_unlocks.has(def.id):
			return false
		_sitting_unlocks[def.id] = true
		return true
	if ui_profile == null:
		return false
	var seen_id: String = UNLOCK_SEEN + String(def.id)
	if ui_profile.seen(seen_id):
		return false
	ui_profile.mark_seen(seen_id)
	return true


func _resolve_launch() -> void:
	var node := get_parent()
	while node != null:
		var tuning = node.get("tuning")
		if tuning != null and tuning.has_method("sitting"):
			sitting = sitting or tuning.sitting()
			var hud = node.get("hud")
			if ui_profile == null and hud != null and hud.get("profile") != null:
				ui_profile = hud.profile
			return
		node = node.get_parent()


func _build_primitive_shell() -> void:
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = _shell_silhouette()
	var mat := _mat(def.color, 0.0, 1.0, false)
	mat.resource_name = "class_accent"
	core.mesh.surface_set_material(0, mat)
	ball.add_child(core)
	_core = core
	_pod = Node3D.new()
	_pod.name = "Pod"
	ball.add_child(_pod)


func _paint_shell() -> void:
	var tints := _tints()
	if not _shell_rec.is_empty():
		_painter.repaint_shell(_shell_rec, tints)
	else:
		_painter.paint(_core, tints)
		_painter.paint(_pod, tints)


func _build_props() -> void:
	match def.id:
		"pylon_engineer":
			_build_sable_props()
		"runner_gunner":
			_build_rivet_props()
		"demolitions_caster":
			_build_kest_props()
		"remembered_cannon":
			_build_cannon_props()
		"tally":
			_build_tally_props()
		_:
			var builder: StringName = EXTRA_PROP_BUILDERS.get(_shell_id(def.id), &"")
			if builder != &"":
				call(builder)


func _target(id: String, height: float) -> void:
	var node := PreviewStage.target(_viewport, height)
	node.visible = false
	_props[id] = node


func _build_sable_props() -> void:
	for i in 2:
		_target("foe%d" % i, 1.15)
	if _stage != null:
		_stage.outcrop(Vector3(WALL_X - 0.9, 0.0, -0.4), Vector3(1.9, 4.6, 2.2))
	_props["post"] = _yard_piece("BayPost", Vector3(0.48, 0.9, 0.48), CraftPropMeshes.bevel_prop_post(Vector3(0.48, 0.9, 0.48)), Palette.VERDIGRIS)
	_prop("cap", _torus(0.26, 0.4), def.color, 1.8)
	_prop("tether", _stick(0.05), Palette.SAND.darkened(0.3), 0.0, false)
	_prop("discharge", _torus(0.9, 1.0), def.color, 1.8)
	for i in 3:
		_prop("trail%d" % i, _torus(0.5, 0.62), def.color, 1.4)
		_prop("dust%d" % i, _puff(0.5), Palette.SAND, 0.0)


func _build_rivet_props() -> void:
	for i in 3:
		_target("dummy%d" % i, 1.2)
		_prop("bolt%d" % i, _stick(0.085), def.color.lightened(0.55), 2.6)
		_prop("dust%d" % i, _puff(0.5), Palette.SANDSTONE, 0.0)
	for i in 4:
		_prop("chevron%d" % i, _chevron(), def.color, 1.6)
	_prop("blast", _torus(0.9, 1.05), def.color, 1.8)


func _build_tarn_props() -> void:
	_target("brawl_target", 1.35)
	for i in 2:
		_target("scrap%d" % i, 1.05)
		_prop("slash%d" % i, _slash_arc(), def.color, 2.2)
	_prop("claw_line", _stick(0.09), Palette.STEEL, 0.0, false)
	_prop("claw_head", _claw_head(), def.color, 1.4)
	_prop("clamp_ring", _torus(0.72, 0.92), Palette.AMBER, 1.8)
	_prop("rend_slam", _torus(0.95, 1.15), def.color, 2.0)
	for i in 3:
		_prop("dust%d" % i, _puff(0.55), Palette.SANDSTONE, 0.0)


func _build_kest_props() -> void:
	for i in 3:
		_target("foe%d" % i, 1.1)
		_prop("charge%d" % i, _orb(0.24), def.color, 2.0)
		_prop("boom%d" % i, _burst(), def.color.lightened(0.6), 2.6)
	for i in 5:
		_prop("smoke%d" % i, _puff(0.6), Palette.SAND.darkened(0.25), 0.0)
	_prop("lane", _bevel_lane(Vector3(1.0, 0.06, 0.9)), def.color, 1.2)


func _build_cannon_props() -> void:
	for i in 2:
		_target("foe%d" % i, 1.2)
	_prop("lane", _bevel_lane(Vector3(1.0, 0.06, 1.1)), def.color, 1.2)
	for i in 2:
		_prop("split%d" % i, _bevel_lane(Vector3(1.0, 0.06, 0.5)), def.color, 1.0)
	_prop("plate", _tri_plate(1.6, 0.08), def.color, 1.2)
	_prop("ring", _torus(0.9, 1.05), def.color, 1.8)
	_prop("bolt", _stick(0.09), def.color, 2.6)


func _build_tally_props() -> void:
	for i in 2:
		_target("foe%d" % i, 1.15)
	for i in 3:
		_prop("plate%d" % i, _tally_card(Vector3(1.3, 0.14, 1.1)), Palette.COPPER, 0.0)
		# A pale lip over a dark underside, and its own shadow on the sand, so the step stands off the ground.
		var plate: MeshInstance3D = _props["plate%d" % i]
		_rim(plate, Vector3(1.46, 0.09, 1.24), Vector3(0.0, -0.1, 0.0), Palette.CHARCOAL)
		_rim(plate, Vector3(1.34, 0.045, 0.06), Vector3(0.0, 0.06, 0.57), Palette.LEDGER_CREAM)
		_prop("shade%d" % i, _puff(0.62), Palette.CHARCOAL, 0.0)
	_prop("surge", _torus(1.1, 1.25), Palette.AMBER, 1.8)
	_prop("stamp", _torus(0.75, 0.92), Palette.COPPER, 1.2)
	_prop("slam", _torus(0.9, 1.05), Palette.AMBER, 1.8)


func _build_patch_props() -> void:
	_target("foe0", 1.15)
	for i in 2:
		_props["splice_post%d" % i] = _yard_piece("BayPost", Vector3(0.5, 1.15, 0.5), CraftPropMeshes.bevel_prop_post(Vector3(0.5, 1.15, 0.5)), Palette.VERDIGRIS)
		_prop("cable%d" % i, _stick(0.055), Palette.TURQUOISE, 1.6)
		_prop("node_cap%d" % i, _torus(0.24, 0.38), Palette.TURQUOISE, 1.8)
	_prop("junction", _junction_box(), Palette.BRASS, 0.0, false)
	_prop("cut_ring", _torus(0.78, 0.96), Palette.AMBER, 2.0)
	for i in 3:
		_prop("spark%d" % i, _burst(), Palette.TURQUOISE, 2.2)


func _process(delta: float) -> void:
	if not prepared():
		return
	if ball == null or _hold_at > 0.0:
		if _hold_at > 0.0:
			_animator.advance(clampf(_hold_at - _animator.current_animation_position, 0.0, delta))
		if _pilot != null and is_instance_valid(_pilot):
			PilotReactions.step_driver(_pilot, delta)
		return
	if freeze_idle_for_capture:
		if _liveliness != null and is_instance_valid(_liveliness):
			_liveliness.set("liveliness_weight", 0.0)
			_liveliness.reset_state()
		if _pilot != null and is_instance_valid(_pilot):
			PilotReactions.reset_driver(_pilot)
		_frame(0.0)
		return
	_time += delta
	if _sun != null:
		_sun.shadow_enabled = playing()
	_step_antic()
	_step_liveliness(delta)
	track_focus()
	_step_look(delta)
	var still := _is_reduced_motion()
	if playing() and not still:
		_watch = minf(SHOW_FACE + PULL_BACK, _watch + delta)
		if _watch > SHOW_FACE:
			clock += delta
	else:
		_watch = 0.0 if still else move_toward(_watch, 0.0, 4.0 * delta)
	if _watch <= SHOW_FACE:
		clock = _rest_phase() * LOOP
	_pose(fmod(clock, LOOP) / LOOP)
	if not playing() and not still:
		ball.position.y += BOB * sin(_time * 2.2)
		_core.rotate(Vector3.UP.cross(Vector3(sin(_heading), 0.0, cos(_heading))).normalized(), -REST_SPIN * delta)
	if _outriggers != null:
		var pulse := 0.0 if still else (0.55 * maxf(0.0, sin((clock / LOOP) * TAU)) if playing() else 0.0)
		var sway := Vector2.ZERO if still else Vector2(sin(_time * 1.9), -sin(_time * 1.9)) * (0.06 if not playing() else 0.14)
		_outriggers.step(delta, sway, 0.0 if still else _time * 1.8, pulse, playing() and not still, still, null)
		for crest in _crests:
			if is_instance_valid(crest):
				crest.rotation.z = -signf(crest.position.x) * pulse * 0.18
	_follow = _follow.lerp(ball.position, 1.0 - exp(-FOLLOW_RATE * delta))
	_follow = ball.position + (_follow - ball.position).limit_length(0.72)
	_frame(smoothstep(SHOW_FACE, SHOW_FACE + PULL_BACK, _watch))


func _frame(k: float) -> void:
	var near: Vector3 = SHELL_PORTRAITS.get(def.id, NEAR_OFFSET)
	var ahead := Vector3(_follow.x + float(LEAD.get(def.id, 0.0)), 1.0 + (_follow.y - 1.0) * float(CLIMB.get(def.id, FOLLOW_CLIMB)), _follow.z)
	# A card wider than it is tall holds the move from closer in, so the pilot reads larger.
	var reach := clampf(float(_viewport.size.y) / maxf(1.0, _viewport.size.x), 0.8, 1.0)
	var shown := _window_w if _window_w > 0.0 else float(_viewport.size.x)
	var back := 1.0 if shown >= _viewport.size.x else clampf(NEAR_SHAPE * _viewport.size.y / maxf(1.0, shown), 1.0, 1.45)
	var at := (ball.position + near * back).lerp(ahead + FOLLOW_OFFSET * reach, k)
	_camera.fov = lerpf(NEAR_FOV, FOLLOW_FOV, k)
	_camera.transform = Transform3D(Basis.looking_at((ball.position + NEAR_LOOK).lerp(ahead + FOLLOW_LOOK, k) - at), at)
	if look_weight > 0.001:
		var centre := ball.position + Vector3(0.0, 0.3, 0.0)
		var dir := Vector3(sin(_look.yaw) * cos(_look.pitch), sin(_look.pitch), cos(_look.yaw) * cos(_look.pitch))
		var eye: Vector3 = centre + dir * float(_look.dist)
		_camera.transform = _camera.transform.interpolate_with(Transform3D(Basis.looking_at(centre - eye), eye),
			smoothstep(0.0, 1.0, look_weight))


func _step_antic() -> void:
	if antic == null:
		return
	var was_out: bool = antic.out
	var t := -1.0
	if not playing() and _time >= ANTIC_PERIOD and not HighdraftFx.preferred:
		var phase := fmod(_time + float(hash(String(def.id)) % 1000) / 1000.0 * ANTIC_PERIOD, ANTIC_PERIOD)
		t = (phase - (ANTIC_PERIOD - PilotAntics.LENGTH)) / PilotAntics.LENGTH
	antic.apply(t)
	if not was_out and antic.out and _pilot != null and is_instance_valid(_pilot) and def != null:
		PilotReactions.drive_reaction(_pilot, "big_cheer", _shell_id(def.id))
	if was_out and not antic.out:
		seat_pilot()


func _step_liveliness(delta: float) -> void:
	var rm := _is_reduced_motion()
	var out: bool = antic != null and bool(antic.out)
	if _liveliness != null and is_instance_valid(_liveliness):
		_liveliness.set("reduced_motion_override", 1 if rm else 0)
		_liveliness.set("liveliness_weight", 0.0 if (out or rm) else 1.0)
	if _glance != null and is_instance_valid(_glance) and _pilot != null and is_instance_valid(_pilot) and _pilot.is_inside_tree():
		_glance.observe(not playing() and not out and not rm, _camera.global_position if _camera != null and _camera.is_inside_tree() else Vector3.ZERO, delta)
	if _pilot != null and is_instance_valid(_pilot):
		var drv = PilotReactions.driver_for(_pilot, _shell_id(def.id) if def != null else "")
		if drv != null:
			drv.set_reduced_motion(rm)
			PilotReactions.step_driver(_pilot, delta)


func look_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			look_dragging = event.pressed
			look_drag(Vector2.ZERO)
			return true
		if look_dragging and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			look_zoom(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			return true
	elif event is InputEventMouseMotion and look_dragging:
		look_drag(event.relative)
		return true
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y] and absf(event.axis_value) > 0.2:
		var push := Vector2(event.axis_value, 0.0) if event.axis == JOY_AXIS_RIGHT_X else Vector2(0.0, event.axis_value)
		look_drag(push * 18.0)
		return true
	return false


func looking() -> bool:
	return look_dragging or _look_idle < LOOK_HOLD


func _step_look(delta: float) -> void:
	if not look_dragging:
		_look_idle += delta
	var goal := 1.0 if looking() else 0.0
	look_weight = move_toward(look_weight, goal, LOOK_RATE * delta * (1.0 if goal > look_weight else 0.35))


func look_drag(rel: Vector2) -> void:
	if not looking():
		_look = {"yaw": -0.3, "pitch": 0.2, "dist": LOOK_DIST}
	_look.yaw = float(_look.yaw) - rel.x * LOOK_DRAG
	_look.pitch = clampf(float(_look.pitch) + rel.y * LOOK_DRAG, -0.2, 1.2)
	_look_idle = 0.0


func look_zoom(step: float) -> void:
	if not looking():
		look_drag(Vector2.ZERO)
	_look.dist = clampf(float(_look.dist) * pow(0.88, step), LOOK_NEAR, LOOK_FAR)
	_look_idle = 0.0


func _pose(t: float) -> void:
	for prop in _props.values():
		prop.visible = false
	ball.visible = true
	_pod.rotation.y = PI
	match def.id:
		"pylon_engineer":
			_sable(t)
		"runner_gunner":
			_rivet(t)
		"demolitions_caster":
			_kest(t)
		"remembered_cannon":
			_cannon(t)
		"tally":
			_tally(t)
		_:
			var handler: StringName = EXTRA_POSE_HANDLERS.get(_shell_id(def.id), &"")
			if handler != &"":
				call(handler, t)
	_roll()


# A target standing at home until the beat hit_at, then thrown along fling, back again before the loop ends.
func _knock(id: String, home: Vector3, t: float, hit_at: float, fling: Vector3) -> void:
	var since := t - hit_at
	if since < 0.0:
		_show(id, home, Vector3.ONE, 1.0, Vector3(0.0, -PI * 0.5, 0.0))
	elif since < 0.3:
		var f := since / 0.3
		_show(id, home + Vector3(fling.x * f, fling.y * 4.0 * f * (1.0 - f), fling.z * f), Vector3.ONE, 1.0,
			Vector3(f * 7.0, f * 5.0 - PI * 0.5, f * 3.0 * signf(fling.z)))
	elif t > 0.88:
		_show(id, home, Vector3.ONE * maxf(_span(t, 0.88, 0.97), 0.01), 1.0, Vector3(0.0, -PI * 0.5, 0.0))


func _sable(t: float) -> void:
	_knock("foe0", Vector3(-0.6, 0.58, -1.3), t, 0.45, Vector3(2.6, 2.4, -1.4))
	_knock("foe1", Vector3(0.5, 0.58, 1.3), t, 0.5, Vector3(2.8, 2.8, 1.2))
	var start := Vector3(3.6, 1.0, 0.6)
	var land := Vector3(4.2, 1.0, 0.9)
	var plant := _span(t, 0.18, 0.24)
	if plant > 0.0:
		_show("post", ANCHOR - Vector3(0.1, 0.0, 0.0), Vector3(1.0, maxf(plant, 0.01), 1.0), 1.0, Vector3(0.0, 0.0, PI * 0.5))
		_show("cap", ANCHOR + Vector3(0.35 * plant, 0.0, 0.0), Vector3.ONE * (1.0 + (0.0 if reduced_motion else 0.25 * sin(t * 40.0))), 1.0, Vector3(0.0, 0.0, PI * 0.5))
	var burst := _span(t, 0.2, 0.34)
	if burst > 0.0 and burst < 1.0:
		_show("discharge", ANCHOR + Vector3(0.1, 0.0, 0.0), Vector3.ONE * lerpf(0.5, 2.6, burst), 1.0 - burst, Vector3(PI * 0.5, 0.0, 0.0))
		for i in 3:
			var drift := Vector3(0.5 + 0.4 * i, (float(i) - 1.0) * 0.8, (float(i) - 1.0) * 0.6) * burst * 1.6
			_show("dust%d" % i, ANCHOR + drift, Vector3.ONE * lerpf(0.4, 1.3, burst), 0.7 * (1.0 - burst))
	if t < 0.22:
		var f := _ease_out(_span(t, 0.0, 0.22))
		ball.position = start.lerp(_swing(0.45), f) + Vector3(0.0, 1.6 * sin(f * PI), 0.0)
	elif t < 0.56:
		ball.position = _swing(lerpf(0.45, 1.9, _ease_in(_span(t, 0.22, 0.56))))
		_line("tether", ball.position, ANCHOR + Vector3(0.35, 0.0, 0.0))
	elif t < 0.88:
		var f := _span(t, 0.56, 0.88)
		ball.position = _arc(_swing(1.9), land, 3.2, f)
		for i in 3:
			var at := _span(t, 0.6 + 0.06 * i, 0.88)
			if at > 0.0 and at < 1.0:
				var spot := _arc(_swing(1.9), land, 3.2, _span(0.6 + 0.06 * i, 0.56, 0.88))
				_show("trail%d" % i, spot, Vector3.ONE * lerpf(0.6, 1.4, at), 1.0 - at, Vector3(PI * 0.5, 0.0, 0.0))
	else:
		ball.position = land.lerp(start, _span(t, 0.88, 1.0))


static func _swing(theta: float) -> Vector3:
	return ANCHOR + Vector3(sin(theta), -cos(theta), 0.25 * sin(theta)) * TETHER


func _rivet(t: float) -> void:
	var start := Vector3(-5.0, 1.0, 0.3)
	var stop := Vector3(4.2, 1.0, 0.3)
	var dummies := [Vector3(-1.2, 0.6, 0.3), Vector3(0.6, 0.6, -0.2), Vector3(2.2, 0.6, 0.6)]
	ball.position = start.lerp(stop, _ease_in(_span(t, 0.1, 0.5)))
	if t < 0.5:
		for i in 3:
			var f := fmod(t * 9.0 + i / 3.0, 1.0)
			var muzzle := ball.position + Vector3(1.1, 0.25, 0.0)
			_line("bolt%d" % i, muzzle + Vector3(6.0 * f, 0.0, 0.0), muzzle + Vector3(6.0 * f + 1.3, 0.0, 0.0))
	for i in 3:
		var home: Vector3 = dummies[i]
		_knock("dummy%d" % i, home, t, lerpf(0.1, 0.5, sqrt(_span(home.x, start.x, stop.x))),
			Vector3(2.4, 3.2, 2.0 if i % 2 == 0 else -2.0))
	if t >= 0.1 and t < 0.55:
		for i in 4:
			_show("chevron%d" % i, ball.position - Vector3(1.1 + 0.8 * i, 0.9, 0.0), Vector3.ONE * (1.0 - 0.15 * i), 1.0 - 0.22 * i)
		for i in 3:
			var kick := fmod(t * 6.0 + i / 3.0, 1.0)
			_show("dust%d" % i, ball.position + Vector3(-1.0 - 1.6 * kick, -0.6 + 0.9 * kick, (float(i) - 1.0) * 0.7),
				Vector3.ONE * lerpf(0.4, 1.2, kick), 0.6 * (1.0 - kick))
	var blast := _span(t, 0.52, 0.72)
	if blast > 0.0 and blast < 1.0:
		_show("blast", stop + Vector3(0.0, -0.8, 0.0), Vector3.ONE * lerpf(0.8, 4.5, blast), 1.0 - blast)
	if t > 0.9:
		ball.position = stop.lerp(start, _span(t, 0.9, 1.0))


func _kest(t: float) -> void:
	var start := Vector3(-3.4, 1.0, 1.0)
	var blinked := Vector3(0.1, 1.0, 1.0)
	var apex := Vector3(1.2, 5.6, 0.6)
	var land := Vector3(-2.6, 1.0, 1.2)
	var spots := [Vector3(-1.5, 0.24, -0.2), Vector3(-0.3, 0.24, -0.2), Vector3(0.9, 0.24, -0.2)]
	for i in 3:
		_knock("foe%d" % i, Vector3(spots[i].x, 0.55, -1.1), t, 0.57 + 0.05 * i, Vector3(0.6 + 0.5 * i, 2.6, -1.6))
		var thrown := _span(t, 0.03 + 0.07 * i, 0.1 + 0.07 * i)
		var fired := _span(t, 0.56 + 0.05 * i, 0.68 + 0.05 * i)
		if thrown > 0.0 and fired <= 0.0:
			var ready := 0.25 * sin(t * 50.0) if thrown >= 1.0 and not reduced_motion else 0.0
			_show("charge%d" % i, _arc(start, spots[i], 2.2, thrown), Vector3.ONE * (1.0 + ready))
		if fired > 0.0 and fired < 1.0:
			_show("boom%d" % i, spots[i] + Vector3(0.0, 0.5, 0.0), Vector3.ONE * lerpf(0.4, 2.6, fired), 1.0 - fired,
				Vector3(0.0, fired * 2.0, 0.0))
	var puff := _span(t, 0.28, 0.46)
	if puff > 0.0 and puff < 1.0:
		for i in 5:
			var drift := Vector3(cos(i * 1.3), 0.3 + 0.2 * i, sin(i * 1.3)) * 0.8 * puff
			_show("smoke%d" % i, start + drift, Vector3.ONE * lerpf(0.5, 1.6, puff), 0.8 * (1.0 - puff))
	var lane := _span(t, 0.42, 0.54)
	if lane > 0.0 and t < 0.74:
		var from: Vector3 = spots[0] - Vector3(0.8, 0.2, 0.0)
		var length: float = (spots[2].x - spots[0].x + 1.6) * lane
		_show("lane", from + Vector3(length * 0.5, 0.0, 0.0), Vector3(maxf(length, 0.01), 1.0, 1.0), 0.55)
	var glide := 0.0
	if t < 0.3:
		ball.position = start
	elif t < 0.38:
		ball.position = start
		ball.visible = t < 0.31
	elif t < 0.57:
		ball.position = blinked
	elif t < 0.7:
		ball.position = blinked.lerp(apex, _ease_out(_span(t, 0.57, 0.7)))
	elif t < 0.93:
		glide = 1.0
		var f := _span(t, 0.7, 0.93)
		ball.position = apex.lerp(land, f) + Vector3(0.0, 0.5 * sin(f * PI * 3.0) * (1.0 - f), 0.0)
	else:
		ball.position = land.lerp(start, _span(t, 0.93, 1.0))
	for vane in ["VaneL", "VaneR"]:
		var node := _pod.find_child(vane, true, false) as Node3D
		if node != null:
			node.rotation.z = (1.0 if vane == "VaneL" else -1.0) * glide * PI * 0.5


func _cannon(t: float) -> void:
	var start := Vector3(-3.0, 1.0, 0.4)
	var kicked := start - Vector3(2.4, 0.0, 0.0)
	var landing := start + Vector3(1.5, 0.0, 0.0)
	if t < 0.3:
		ball.position = start
	elif t < 0.42:
		ball.position = start.lerp(kicked, _ease_out(_span(t, 0.3, 0.42)))
	elif t < 0.7:
		ball.position = kicked
	elif t < 0.84:
		ball.position = _arc(kicked, landing, 2.0, _span(t, 0.7, 0.84))
	elif t < 0.96:
		ball.position = landing
	else:
		ball.position = landing.lerp(start, _span(t, 0.96, 1.0))
	for i in 2:
		_knock("foe%d" % i, Vector3(-1.2 + 1.1 * i, 0.6, 0.4), t, 0.23 + 0.03 * i, Vector3(3.0, 2.2, 1.6 if i == 0 else -1.6))
	if t > 0.05 and t < 0.5:
		var length := 7.0 * _span(t, 0.05, 0.2)
		_show("lane", start + Vector3(length * 0.5, -0.95, 0.0), Vector3(maxf(length, 0.01), 1.0, 1.0), 0.6)
	if t >= 0.2 and t < 0.3:
		var at := start + Vector3(7.0 * _span(t, 0.2, 0.3), 0.0, 0.0)
		_line("bolt", at, at + Vector3(1.4, 0.0, 0.0))
	if t >= 0.3 and t < 0.55:
		var alpha := 1.0 - _span(t, 0.42, 0.55)
		for i in 2:
			var side := 1.0 if i == 0 else -1.0
			_show("split%d" % i, ball.position + Vector3(-1.4, -0.95, side * 0.6), Vector3(2.8, 1.0, 1.0), alpha,
				Vector3(0.0, side * 0.35, 0.0))
	if t >= 0.5 and t < 0.7:
		var scale_by := lerpf(0.3, 1.0, _span(t, 0.5, 0.6))
		_show("plate", ball.position + Vector3(1.4, -0.95, 0.0), Vector3.ONE * scale_by, 0.6 * (1.0 - _span(t, 0.6, 0.7)))
	if t >= 0.84 and t < 0.96:
		var f := _span(t, 0.84, 0.96)
		_show("ring", landing + Vector3(0.0, -0.8, 0.0), Vector3.ONE * lerpf(0.8, 4.0, f), 1.0 - f)


func _tally(t: float) -> void:
	var start := Vector3(-3.0, 1.0, 0.4)
	var tops := [Vector3(-1.6, 0.45, 0.4), Vector3(-0.3, 0.95, 0.4), Vector3(1.0, 1.45, 0.4)]
	var slam := Vector3(2.6, 1.0, 0.4)
	for i in 3:
		var stroke := _span(t, 0.04 + 0.1 * i, 0.08 + 0.1 * i)
		if stroke > 0.0 and t < 0.8:
			var top: Vector3 = tops[i]
			var fade := 1.0 - _span(t, 0.7, 0.8)
			_show("plate%d" % i, top - Vector3(0.0, 0.07, 0.0), Vector3(1.0, maxf(_ease_out(stroke), 0.01), 1.0), fade)
			_show("shade%d" % i, Vector3(top.x, 0.02, top.z), Vector3(1.2, 0.04, 1.0) * _ease_out(stroke), 0.45 * fade)
	var standing := start
	for i in 3:
		var hop := _span(t, 0.08 + 0.1 * i, 0.14 + 0.1 * i)
		if hop > 0.0:
			var top: Vector3 = tops[i]
			standing = _arc(standing, top + Vector3(0.0, 1.0, 0.0), 0.8, hop)
	if t < 0.62:
		ball.position = standing
	elif t < 0.72:
		ball.position = _arc(tops[2] + Vector3(0.0, 1.0, 0.0), slam, 1.6, _ease_in(_span(t, 0.62, 0.72)))
	elif t < 0.82:
		ball.position = slam + Vector3(0.0, 0.5 * sin(_span(t, 0.72, 0.82) * PI), 0.0)
	else:
		ball.position = slam.lerp(start, _span(t, 0.82, 1.0))
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		_knock("foe%d" % i, slam + Vector3(0.9, -0.42, side * 1.2), t, 0.73, Vector3(1.8, 2.6, side * 1.6))
	var surge := _span(t, 0.4, 0.6)
	if surge > 0.0 and surge < 1.0:
		_pod.rotation.y += TAU * 2.0 * _ease_in(surge)
		_show("surge", ball.position + Vector3(0.0, -0.2, 0.0), Vector3.ONE * lerpf(0.7, 1.4, surge), 1.0 - surge * surge)
	var struck := _span(t, 0.72, 0.84)
	if struck > 0.0 and struck < 1.0:
		_show("stamp", slam + Vector3(0.0, -0.95, 0.0), Vector3.ONE * lerpf(1.3, 1.0, struck), 0.8 * (1.0 - struck))
		_show("slam", slam + Vector3(0.0, -0.8, 0.0), Vector3.ONE * lerpf(0.8, 3.6, struck), 1.0 - struck)


func _tarn(t: float) -> void:
	var start := Vector3(-3.0, 1.0, 0.4)
	var engage := Vector3(-0.3, 1.0, 0.3)
	var target_home := Vector3(1.0, 0.68, 0.3)
	var scraps := [Vector3(0.4, 0.52, -0.85), Vector3(0.6, 0.52, 1.35)]
	if t < 0.22:
		ball.position = start
		var cast := _ease_out(_span(t, 0.04, 0.22))
		var tip := start.lerp(target_home + Vector3(-0.35, 0.25, 0.0), cast)
		_line("claw_line", start + Vector3(0.6, 0.15, 0.0), tip)
		_show("claw_head", tip, Vector3.ONE * lerpf(0.7, 1.15, cast), 1.0, Vector3(0.0, 0.0, 0.0))
	elif t < 0.44:
		var pull := _ease_in(_span(t, 0.22, 0.44))
		ball.position = start.lerp(engage, pull)
		var grip := target_home + Vector3(-0.35, 0.25, 0.0)
		_line("claw_line", ball.position + Vector3(0.6, 0.15, 0.0), grip)
		_show("claw_head", grip, Vector3.ONE * 1.1)
	elif t < 0.68:
		ball.position = engage
		var sweep := _span(t, 0.44, 0.68)
		if not reduced_motion:
			_pod.rotation.y += sin(sweep * TAU * 1.5) * 0.65
		for i in 2:
			var s_phase := _span(t, 0.45 + 0.10 * i, 0.57 + 0.10 * i)
			if s_phase > 0.0 and s_phase < 1.0:
				var side := 1.0 if i == 0 else -1.0
				_show("slash%d" % i, engage + Vector3(0.95, 0.15, side * 0.15), Vector3.ONE * lerpf(0.8, 1.55, s_phase),
					1.0 - s_phase, Vector3(side * 0.25, lerpf(-0.9, 0.9, s_phase) * side, side * 0.35))
	elif t < 0.84:
		var hop := _span(t, 0.68, 0.78)
		if hop < 1.0:
			ball.position = _arc(engage, engage + Vector3(0.55, 0.0, 0.0), 1.65, hop)
		else:
			ball.position = engage + Vector3(0.55, 0.0, 0.0)
	else:
		ball.position = (engage + Vector3(0.55, 0.0, 0.0)).lerp(start, _span(t, 0.84, 1.0))

	var clamp_k := _span(t, 0.36, 0.68)
	if clamp_k > 0.0 and clamp_k < 1.0:
		var pulse := 0.0 if reduced_motion else 0.08 * sin(t * 36.0)
		_show("clamp_ring", target_home + Vector3(0.0, -0.58, 0.0), Vector3.ONE * (1.0 + pulse), 0.9)

	if t < 0.78:
		_show("brawl_target", target_home)
	elif t < 0.94:
		var fly := _span(t, 0.78, 0.94)
		_show("brawl_target", target_home + Vector3(2.8 * fly, 2.6 * 4.0 * fly * (1.0 - fly), 0.7 * fly),
			Vector3.ONE, 1.0, Vector3(fly * 6.0, fly * 4.5, -fly * 5.0))
	else:
		_show("brawl_target", target_home, Vector3.ONE * maxf(_span(t, 0.94, 1.0), 0.01))

	for i in 2:
		var s_hit := _span(t, 0.50 + 0.10 * i, 0.72 + 0.10 * i)
		if t < 0.50 + 0.10 * i:
			_show("scrap%d" % i, scraps[i])
		elif s_hit < 1.0:
			var side := -1.0 if i == 0 else 1.0
			_show("scrap%d" % i, scraps[i] + Vector3(2.0 * s_hit, 2.2 * 4.0 * s_hit * (1.0 - s_hit), side * 1.8 * s_hit),
				Vector3.ONE, 1.0, Vector3(s_hit * 5.5, s_hit * 4.0, side * s_hit * 5.0))
		elif t > 0.90:
			_show("scrap%d" % i, scraps[i], Vector3.ONE * maxf(_span(t, 0.90, 0.98), 0.01))

	var slam := _span(t, 0.77, 0.93)
	if slam > 0.0 and slam < 1.0:
		var at := engage + Vector3(0.55, -0.82, 0.0)
		_show("rend_slam", at, Vector3.ONE * lerpf(0.85, 4.1, slam), 1.0 - slam)
		for i in 3:
			var a := TAU * float(i) / 3.0 + 0.4
			var drift := Vector3(cos(a) * 1.8, 0.75 + 0.2 * i, sin(a) * 1.8) * slam
			_show("dust%d" % i, at + Vector3(0.0, 0.35, 0.0) + drift, Vector3.ONE * lerpf(0.45, 1.3, slam), 0.7 * (1.0 - slam))


func _patch(t: float) -> void:
	var post_a := Vector3(-2.6, 0.58, -0.35)
	var junction_at := Vector3(0.0, 0.34, 0.15)
	var post_b := Vector3(2.7, 0.58, -0.25)
	_knock("foe0", junction_at + Vector3(0.75, 0.24, -0.55), t, 0.30, Vector3(2.3, 2.1, -1.2))
	var start := Vector3(-3.3, 1.0, 0.65)
	var mid := Vector3(-0.35, 1.0, 0.65)
	var far := Vector3(2.4, 1.0, 0.65)

	_show("splice_post0", post_a)
	_show("splice_post1", post_b)
	_show("junction", junction_at)
	var pulse := 0.0 if reduced_motion else 0.14 * sin(t * 28.0)
	_show("node_cap0", post_a + Vector3(0.0, 0.62, 0.0), Vector3.ONE * (1.0 + pulse), 0.95)
	if t >= 0.44 and t < 0.94:
		_show("node_cap1", post_b + Vector3(0.0, 0.62, 0.0), Vector3.ONE * (1.0 + pulse), 0.95)

	if t < 0.28:
		var f := _ease_out(_span(t, 0.0, 0.28))
		ball.position = start.lerp(mid, f) + Vector3(0.0, 0.55 * sin(f * PI), 0.0)
		_line("cable0", post_a + Vector3(0.0, 0.60, 0.0), ball.position + Vector3(0.0, 0.1, 0.0))
	elif t < 0.44:
		ball.position = mid
		_line("cable0", post_a + Vector3(0.0, 0.60, 0.0), junction_at + Vector3(0.0, 0.24, 0.0))
	elif t < 0.72:
		var f := _span(t, 0.44, 0.72)
		ball.position = _arc(mid, far, 1.45, f)
		_line("cable0", post_a + Vector3(0.0, 0.60, 0.0), junction_at + Vector3(0.0, 0.24, 0.0))
		_line("cable1", junction_at + Vector3(0.0, 0.24, 0.0), ball.position + Vector3(0.0, 0.1, 0.0))
	elif t < 0.88:
		var hop := _span(t, 0.72, 0.88)
		ball.position = far + Vector3(0.0, 0.75 * sin(hop * PI), 0.0)
		_line("cable0", post_a + Vector3(0.0, 0.60, 0.0), junction_at + Vector3(0.0, 0.24, 0.0))
		_line("cable1", junction_at + Vector3(0.0, 0.24, 0.0), post_b + Vector3(0.0, 0.60, 0.0))
	else:
		ball.position = far.lerp(start, _span(t, 0.88, 1.0))
		_line("cable0", post_a + Vector3(0.0, 0.60, 0.0), junction_at + Vector3(0.0, 0.24, 0.0))

	var splice_fx := _span(t, 0.28, 0.46)
	if splice_fx > 0.0 and splice_fx < 1.0:
		_show("cut_ring", junction_at + Vector3(0.0, 0.12, 0.0), Vector3.ONE * lerpf(0.55, 2.8, splice_fx), 1.0 - splice_fx)
		for i in 3:
			var a := TAU * float(i) / 3.0 + 0.5
			var off := Vector3(cos(a) * 0.9, 0.45 + 0.35 * i, sin(a) * 0.9) * splice_fx
			_show("spark%d" % i, junction_at + Vector3(0.0, 0.35, 0.0) + off, Vector3.ONE * lerpf(0.35, 1.05, splice_fx),
				1.0 - splice_fx, Vector3(0.0, splice_fx * 2.2, 0.0))
	var close_fx := _span(t, 0.72, 0.88)
	if close_fx > 0.0 and close_fx < 1.0:
		_show("cut_ring", post_b + Vector3(0.0, 0.55, 0.0), Vector3.ONE * lerpf(0.5, 2.6, close_fx), 1.0 - close_fx)


func _roll() -> void:
	var step := ball.position - _last
	_last = ball.position
	step.y = 0.0
	var dist := step.length()
	if dist < 0.0001 or dist > 3.0:
		return
	var axis := Vector3.UP.cross(step / dist)
	_core.transform.basis = Basis(axis, dist) * _core.transform.basis
	_heading = atan2(-step.x, -step.z)


func _show(id: String, at: Vector3, scale_by := Vector3.ONE, alpha := 1.0, spin := Vector3.ZERO) -> void:
	var prop: Node3D = _props[id]
	prop.visible = not _locked
	prop.position = at
	prop.rotation = spin
	prop.scale = scale_by
	if prop is MeshInstance3D:
		(prop.material_override as StandardMaterial3D).albedo_color.a = alpha
		for part in prop.get_children():
			(part.material_override as StandardMaterial3D).albedo_color.a = alpha


func _line(id: String, a: Vector3, b: Vector3) -> void:
	var prop: MeshInstance3D = _props[id]
	var span := b - a
	if span.length() < 0.01:
		return
	prop.visible = not _locked
	prop.position = (a + b) * 0.5
	var up := span.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	prop.basis = Basis(side, up * span.length(), side.cross(up))
	(prop.material_override as StandardMaterial3D).albedo_color.a = 1.0


func _yard_piece(part: String, size: Vector3, fallback: Mesh, color: Color) -> Node3D:
	var holder := Node3D.new()
	holder.name = part
	_viewport.add_child(holder, true)
	var view := ModelKit.part(YARD_KIT, [part], part, holder)
	if view == null:
		view = MeshInstance3D.new()
		view.name = "MissingYardPiece"
		view.mesh = fallback
		view.material_override = _mat(color, 0.0, 1.0, false)
		holder.add_child(view)
	var raw_size := view.mesh.get_aabb().size
	if raw_size.x > 0.0001 and raw_size.y > 0.0001 and raw_size.z > 0.0001:
		view.scale = size / raw_size
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder


func _prop(id: String, mesh: Mesh, color: Color, emit: float, fade := true) -> void:
	var prop := _mesh(mesh, _mat(color, emit, 1.0, fade), Vector3.ZERO)
	prop.name = id
	prop.visible = false
	_props[id] = prop


# A slab fixed to a prop: it moves, grows and fades with it.
func _rim(prop: MeshInstance3D, size: Vector3, at: Vector3, color: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_box(st, Vector3.ZERO, size, 0.015, 0.8)
	st.generate_tangents()
	var part := _mesh(st.commit(), _mat(color, 0.0), at)
	_viewport.remove_child(part)
	prop.add_child(part)


func _mesh(mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(node)
	return node


func _mat(color: Color, emit: float, alpha := 1.0, fade := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color, alpha)
	mat.roughness = 0.7
	if fade:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = FlashGuard.emit(emit)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


static func _arc(from: Vector3, to: Vector3, height: float, f: float) -> Vector3:
	return from.lerp(to, f) + Vector3(0.0, height * 4.0 * f * (1.0 - f), 0.0)


static func _torus(inner: float, outer: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := clampf((outer - inner) * 0.75, 0.04, 0.16)
	var mid := (inner + outer) * 0.5
	var thickness := maxf(0.02, outer - inner)
	var segs := 24
	var seg_len := TAU * mid / float(segs) * 1.08
	for i in segs:
		var a := TAU * float(i) / float(segs)
		var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * mid, 0.0, sin(a) * mid))
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(thickness, h, seg_len), minf(0.018, h * 0.3), 0.8, xf)
	st.generate_tangents()
	return st.commit()


static func _shell_silhouette() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.94, 0.94, 1.72, 16, 0.34, 0.6)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 1.02, 1.02, 0.26, 16, 0.055, 0.8)
	CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.84, 0.0), 0.48, 0.36, 0.22, 12, 0.04, 0.9)
	st.generate_tangents()
	return st.commit()


static func _orb(radius: float) -> ArrayMesh:
	return CraftPropMeshes.bay_marble_orb(radius)


static func _puff(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, radius * 0.88, radius * 0.82, radius * 1.48, 10, radius * 0.30, 0.8)
	CraftPropMeshes.bevel_cyl(st, Vector3(radius * 0.24, radius * 0.12, radius * 0.14), radius * 0.54, radius * 0.48, radius * 0.92, 8, radius * 0.18, 0.9)
	st.generate_tangents()
	return st.commit()


static func _stick(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius, 1.0, 8, minf(0.015, radius * 0.3), 1.2)
	st.generate_tangents()
	return st.commit()


static func _bevel_lane(size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_box(st, Vector3.ZERO, size, minf(0.02, size.y * 0.35), 0.6)
	for sz in [-1.0, 1.0]:
		CraftPropMeshes.bevel_box(st, Vector3(0.0, size.y * 0.45, sz * (size.z * 0.5 - 0.06)), Vector3(size.x, size.y * 0.7, 0.08), 0.012, 0.8)
	st.generate_tangents()
	return st.commit()


static func _tri_plate(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius * 0.95, height, 3, minf(0.025, height * 0.35), 0.5)
	CraftPropMeshes.bevel_cyl(st, Vector3(0.0, height * 0.45, 0.0), radius * 0.72, radius * 0.68, height * 0.65, 3, 0.015, 0.6)
	st.generate_tangents()
	return st.commit()


static func _tally_card(size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_box(st, Vector3.ZERO, size, 0.028, 0.6)
	for sx in [-1.0, 1.0]:
		CraftPropMeshes.bevel_box(st, Vector3(sx * (size.x * 0.5 - 0.08), size.y * 0.42, 0.0), Vector3(0.10, 0.05, size.z * 0.88), 0.012, 0.8)
	CraftPropMeshes.bevel_cyl(st, Vector3(0.0, size.y * 0.5, 0.0), 0.16, 0.14, 0.04, 8, 0.01, 1.0)
	st.generate_tangents()
	return st.commit()


static func _claw_head() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.32, 0.24, 0.38), 0.04, 1.0)
	for sz in [-1.0, 1.0]:
		var jaw_xf := Transform3D(Basis(Vector3.UP, sz * 0.36), Vector3(0.24, 0.0, sz * 0.16))
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.42, 0.14, 0.11), 0.022, 1.2, jaw_xf)
	st.generate_tangents()
	return st.commit()


static func _slash_arc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var u := (float(i) / 4.0) * 2.0 - 1.0
		var a := u * 0.85
		var r := 0.92
		var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * r - 0.55, 0.0, sin(a) * r))
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.20, 0.05, 0.44), 0.012, 1.0, xf)
	st.generate_tangents()
	return st.commit()


static func _junction_box() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.76, 0.56, 0.64), 0.05, 0.7)
	CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.30, 0.0), Vector3(0.84, 0.08, 0.72), 0.02, 0.8)
	for sx in [-0.24, 0.24]:
		CraftPropMeshes.bevel_cyl(st, Vector3(sx, 0.38, 0.0), 0.08, 0.07, 0.14, 8, 0.015, 1.2)
	st.generate_tangents()
	return st.commit()


static func _chevron() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(-0.35, 0.0, -0.6), Vector3(0.15, 0.0, 0.0), Vector3(-0.35, 0.0, 0.6),
		Vector3(0.0, 0.0, 0.6), Vector3(0.5, 0.0, 0.0), Vector3(0.0, 0.0, -0.6)]
	for tri in [[0, 1, 5], [5, 1, 4], [1, 2, 3], [1, 3, 4]]:
		for i in tri:
			st.set_normal(Vector3.UP)
			st.add_vertex(pts[i])
	return st.commit()


static func _burst() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var angle := PI * i / 3.0
		var along := Vector3(cos(angle), sin(angle), 0.0)
		var across := Vector3(-sin(angle), cos(angle), 0.0) * 0.12
		var quad := [-along - across, along - across, along + across, -along + across]
		for tri in [[0, 1, 2], [0, 2, 3], [2, 1, 0], [3, 2, 0]]:
			for j in tri:
				st.set_normal(Vector3.BACK)
				st.add_vertex(quad[j])
	return st.commit()


static func _span(t: float, a: float, b: float) -> float:
	return clampf((t - a) / (b - a), 0.0, 1.0)


static func _ease_out(f: float) -> float:
	return 1.0 - (1.0 - f) * (1.0 - f)


static func _ease_in(f: float) -> float:
	return f * f


# A fixed seated pose for the build-time portrait. No idle joke or move can take the pilot out of frame.
func pose_for_portrait() -> bool:
	if _pilot == null or _shell_rec.is_empty():
		return false
	process_mode = Node.PROCESS_MODE_DISABLED
	for prop in _props.values():
		prop.hide()
	seat_pilot()
	if _animator != null:
		_animator.advance(0.0)
	_pod.rotation.y = PI
	var hand_built := _pod.get_node_or_null(CraftBall.NODE_NAME)
	if hand_built != null:
		(hand_built as CraftBall).settle()
	var centre := ball.position + Vector3.UP * 0.12
	var eye := ball.position + Vector3(0.12, 0.35, 2.84)
	_camera.transform = Transform3D(Basis.looking_at(centre - eye), eye)
	_camera.fov = NEAR_FOV
	return true


func portrait_image() -> Image:
	return _viewport.get_texture().get_image()
