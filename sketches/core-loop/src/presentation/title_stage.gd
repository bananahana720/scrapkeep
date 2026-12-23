extends Node

const FlashGuard := preload("res://src/core/flash_guard.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const CompanionBody := preload("res://src/presentation/companion_body.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldGrade := preload("res://src/presentation/world_grade.gd")
const Palette := preload("res://src/core/palette.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const TitleIntroPlayer := preload("res://src/presentation/title_intro_player.gd")
const TitlePortrait := preload("res://src/presentation/title_portrait.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const Worlds := preload("res://src/core/worlds.gd")
const PilotAntics := preload("res://src/presentation/pilot_antics.gd")
const PilotGlance := preload("res://src/presentation/pilot_glance.gd")
const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")

const INTRO_IDLE_S := 20.0
const MATCH_FOV := 11.4
const MATCH_LOOK := Vector3(0.013, 1.492, 3.5)
const PULLBACK_S := 1.92
const COCKPIT_FOV := 31.0
const COCKPIT_LOOK := Vector3(-0.92, 1.60, 3.5)
const PILOTS := [
	{"id": "pylon_engineer", "name": "SableShell", "color": ClassDef.SABLE_COLOR, "at": Vector3(-3.5, 1.04, 0.0)},
	{"id": "runner_gunner", "name": "RivetShell", "color": ClassDef.RIVET_COLOR, "at": Vector3(0.0, 1.04, -0.7)},
	{"id": "demolitions_caster", "name": "KestShell", "color": ClassDef.KEST_COLOR, "at": Vector3(3.5, 1.04, 0.0)},
]
const LOOK := Vector3(-0.82, 1.86, 3.5)
const CAMERA_AT := Vector3(0.1, 2.46, 10.03)
const COMPANION_AT := Vector3(-2.23, 3.04, 1.25)
const ANTIC_PERIOD := 11.0
const ANTIC_DELAY := 4.0
const LOOK_DIST := 3.4
const LOOK_NEAR := 1.6
const LOOK_FAR := 6.5
const LOOK_HOLD := 1.4
const LOOK_RATE := 6.0
const LOOK_DRAG := 0.008
const LOOK_STICK := 2.4
const LOOK_DEADZONE := 0.2

var viewport: SubViewport
var stage: Node3D
var camera: Camera3D
var companion: Node3D
var active := false
var camp_walk := false
var _layer: CanvasLayer
var _picture: TextureRect
var _backlight := TitlePortrait.backlight()
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _lamp: OmniLight3D
var _crane: Node3D
var _crane_yaw := 0.0
var _motes: MultiMeshInstance3D
var _mote_data: Array[Dictionary] = []
var _steam: MultiMeshInstance3D
var _steam_data: Array[Dictionary] = []
var _beacons: MultiMeshInstance3D
var _beacon_data: Array[Dictionary] = []
var _environment: Environment
var _clock := 0.0
var _portrait: Node3D
var _lean: TitlePortrait
var _pullback := PULLBACK_S
var _deck_skipped := false
var _warned := {}
var _flow_state := "title"
var intro: Node
var intro_autoplay := true
var _intro_tried := false
var intro_hold := false
var _intro_idle := 0.0
var _ctx
var deck_antics: Array = []
var _deck_pilots: Array = []
var look_target := 1
var look_weight := 0.0
var _look := {"yaw": 0.0, "pitch": 0.25, "dist": LOOK_DIST}
var _look_dragging := false
var _look_idle := LOOK_HOLD
var _stick := Vector2.ZERO
var push := 0.0
var _push_tween: Tween
var hero_id := ""
var _hero: Node3D
var _disc: Sprite3D
var _disc_ink: ShaderMaterial
const PUSH_RISE := Vector3(0.3, -0.82, -4.6)
const PUSH_LOOK := Vector3(1.22, -0.5, -0.15)
const PUSH_FOV := 24.0

const HERO_AT := Vector3(0.4, 1.26, 3.35)
const CREW_AT := [Vector3(-3.02, 0.97, -2.4), Vector3(4.83, 0.97, -4.3), Vector3(-5.35, 0.97, -3.6)]
const HERO_SCALE := 1.30
const PORTRAIT_EXPRESSION := {PilotReactions.MORPH_WINCE: 0.62, PilotReactions.MORPH_CHEER: 1.0, PilotReactions.MORPH_QUIRK: 0.88}
const SUN_DEPTH := 34.0
const SUN_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D yard : source_color, filter_linear, repeat_disable;
uniform float swell = 0.0;
uniform float orbit = 0.0;
void fragment() {
	vec2 centre = vec2(0.65, 0.44);
	vec2 uv = centre + (UV - centre) * (1.0 - swell * 0.008);
	vec3 sky = texture(yard, uv).rgb;
	float light = smoothstep(0.55, 0.92, sky.g);
	ALBEDO = sky * (vec3(0.51, 0.55, 0.61) + light * vec3(0.51 + swell * 0.09, 0.08, 0.01));
	ALPHA = 1.0 - orbit;
}
"""
const THUMP_DECAY := 0.11


func setup(ctx, staged := false) -> void:
	set_process(false)
	name = "TitleStage"
	_ctx = ctx
	intro_hold = ctx.root != null and ctx.root.has_meta(&"intro_hold")
	intro_autoplay = ctx.root != null and not bool(ctx.root.get("bot_driven")) and not bool(ctx.root.get("test_mode")) \
		and not AppShell.headless() and not "--no-intro" in OS.get_cmdline_user_args()
	process_mode = Node.PROCESS_MODE_ALWAYS
	viewport = SubViewport.new()
	viewport.name = "TitleViewport"
	viewport.own_world_3d = true
	viewport.physics_object_picking = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	stage = Node3D.new()
	stage.name = "SpillwayServiceDeck"
	viewport.add_child(stage)
	_build_lights()
	camera = Camera3D.new()
	camera.name = "TitleCamera"
	camera.fov = 48.0
	camera.environment = _environment
	stage.add_child(camera)
	camera.current = true
	var draws: Node = ctx.root.get("first_draws") if staged else null
	if staged:
		# Draw each addition behind the menu. A disabled viewport would
		# defer every surface until the frame that reveals the full deck.
		_configure_view()
		camera.position = CAMERA_AT
		camera.look_at(LOOK)
		if draws == null:
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _build_deck(staged)
	if staged:
		await get_tree().process_frame
	_build_motes()
	for row in PILOTS:
		if staged:
			await get_tree().process_frame
		deck_antics.append(_build_shell(row))
	if staged:
		await get_tree().process_frame
	_build_companion()
	if staged:
		await get_tree().process_frame
	_build_sun()
	if staged:
		await get_tree().process_frame
	cast_hero()
	if draws != null:
		# Everything the first park shows stands before the driver is asked. A piece that came
		# later with a shader of its own would wait behind all the others, and the picture with it.
		var warm := ctx.root.get_node_or_null("BakeWarm") as Node
		if warm != null:
			warm.prepare_first_park()
			while warm.is_processing() and not warm.is_asked():
				await get_tree().process_frame
		var assets := ctx.root.get_node_or_null("ParkAssets") as Node
		if assets != null:
			assets.ask_covered()
			while assets.is_processing() and not assets.is_asked():
				await get_tree().process_frame
		draws.mark()
		await RenderingServer.frame_post_draw
		while is_instance_valid(draws) and not draws.settled():
			await get_tree().process_frame
		if is_instance_valid(draws):
			draws.title_open = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await RenderingServer.frame_post_draw
	_layer = CanvasLayer.new()
	_layer.name = "TitleBackdrop"
	_layer.layer = 4
	add_child(_layer)
	_picture = TextureRect.new()
	_picture.name = "StagePicture"
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.texture = viewport.get_texture()
	_layer.add_child(_picture)
	frame()
	get_viewport().size_changed.connect(_resize)
	intro = TitleIntroPlayer.new()
	add_child(intro)
	intro.setup(self)
	intro.finished.connect(_intro_finished)
	ctx.events.flow_changed.connect(show_flow)
	ctx.events.boss_arena_entered.connect(_boss_met)
	GraphicsPreset.register_dressing_host(self)
	show_flow(ctx.flow.state_name())


func show_flow(state: String) -> void:
	if state != "title" and _lean != null and _lean.active:
		_pose_portrait(false)
	if state != "title":
		_pullback = PULLBACK_S
	_flow_state = state
	if state != "class_select":
		_set_push(0.0)
	if state == "title":
		cast_hero()
	active = state in ["title", "class_select"] and not camp_walk
	_layer.visible = active
	stage.visible = active
	_ctx.root.cover_park(active)
	if state != "title" and intro_playing():
		intro.skip()
	if active and not intro_playing():
		frame()
	_sync_dressing()
	_intro_idle = 0.0


func deck_opening() -> bool:
	return _flow_state == "title" and intro_hold and _lean != null and _lean.printed \
		and not _deck_skipped and not _reduced_motion() and not looking()


func unseal_deck(progress: float) -> void:
	if deck_opening():
		# The iris exposes the face first. Start moving only once it clears the ears.
		_pullback = 0.12 * smoothstep(0.64, 1.0, progress)


func skip_deck() -> void:
	_deck_skipped = intro_hold
	_pullback = PULLBACK_S


func release_intro() -> void:
	intro_hold = false
	_deck_skipped = false
	_intro_idle = 0.0


func reset_intro_idle() -> void:
	_intro_idle = 0.0


func step_intro_idle(delta: float) -> void:
	if not intro_autoplay or _intro_tried or intro_hold or not active or _flow_state != "title":
		return
	if looking():
		_intro_idle = 0.0
		return
	_intro_idle += delta
	if _intro_idle >= INTRO_IDLE_S:
		_intro_tried = true
		play_intro()


func intro_playing() -> bool:
	return intro != null and intro.playing


func play_intro(id := "") -> bool:
	if not active or intro_playing() or (_ctx != null and _ctx.flow.state_name() != "title"):
		return false
	var profile = _ctx.profile if _ctx != null else null
	if id == "":
		var root = _ctx.root if _ctx != null else null
		var flyable := func(pilot: String) -> bool:
			var def = ClassDef.by_id(pilot)
			return def != null and root != null and root.has_method("pilot_unlocked") and root.pilot_unlocked(def)
		id = TitleIntros.pick(TitleIntros.facts_from(profile, flyable))
	intro.reduced_motion = HighdraftFx.preferred
	_seat_deck()
	look_weight = 0.0
	_look_idle = LOOK_HOLD
	if not intro.play(id, viewport.get_texture()):
		return false
	_picture.material = null
	_disc.hide()
	if profile != null:
		TitleIntros.mark_shown(profile, id)
		if profile.can_save:
			profile.save()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active and _layer.visible else SubViewport.UPDATE_DISABLED
	var audio = get_parent().get("audio") if get_parent() != null else null
	if audio != null and audio.has_method("title_theme"):
		audio.title_theme(intro.theme)
	return true


func _intro_finished(_id: String, _skipped: bool) -> void:
	_disc.flip_h = false
	_disc.show()
	frame()
	_sync_dressing()


func _boss_met() -> void:
	var run = _ctx.run if _ctx != null else null
	var boss: Dictionary = Worlds.boss_of(int(run.world)) if run != null else {}
	if _ctx.profile != null:
		TitleIntros.mark_met(_ctx.profile, String(boss.get("kind", "")))


func set_camp_walk(on: bool) -> void:
	camp_walk = on
	if on and intro_playing():
		intro.skip()
	show_flow(_flow_state)


func _configure_view() -> void:
	var spec: Dictionary = GraphicsPreset.PRESETS[GraphicsPreset.current]
	var low := GraphicsPreset.current == "low"
	viewport.msaa_3d = spec.msaa
	viewport.mesh_lod_threshold = spec.lod_threshold
	_environment.ssao_enabled = spec.ssao
	_environment.glow_enabled = spec.glow
	_environment.ambient_light_energy = WorldLook.TITLE.energy
	_sun.rotation_degrees = WorldLook.TITLE.sun_rotation
	_sun.light_energy = WorldLook.TITLE.sun_energy
	_sun.shadow_enabled = not low
	_fill.light_energy = WorldLook.TITLE.fill
	_resize()


func _sync_dressing() -> void:
	_configure_view()
	var low := GraphicsPreset.current == "low"
	if intro_playing():
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active and _layer.visible else SubViewport.UPDATE_DISABLED
		return
	if not active or low:
		_seat_deck()
		_reset_liveliness()
	if active and _flow_state == "title" and low:
		_pose_portrait(true)
	set_process(active and not low)
	if not active or not _layer.visible:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if low else SubViewport.UPDATE_ALWAYS


func _resize() -> void:
	var pixels := Vector2i(get_viewport().get_visible_rect().size)
	if GraphicsPreset.current == "low":
		pixels /= 2
	viewport.size = Vector2i(maxi(1, pixels.x), maxi(1, pixels.y))
	if active and GraphicsPreset.current == "low":
		frame()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if intro_playing():
		return
	if not intro_hold:
		_pullback = minf(PULLBACK_S, _pullback + delta)
	_clock += delta
	_step_antics()
	_step_liveliness(delta)
	_step_look(delta)
	if _lean != null and _lean.active:
		_lean.advance(delta * (3.0 if push > 0.0 else 1.0), not intro_hold and not _reduced_motion(), look_weight)
	frame()
	if _disc_ink != null:
		_disc_ink.set_shader_parameter("swell", thump())
	var live_ambience := not _reduced_motion()
	if _lamp != null:
		var glow: float = WorldLook.TITLE.lamp_energy
		_lamp.light_energy = FlashGuard.spike(glow, glow * (1.0 + (0.24 * sin(_clock * 1.45) if live_ambience else 0.0)))
	if _crane != null:
		_crane.rotation.y = _crane_yaw + (sin(_clock * 0.48) * 0.14 if live_ambience else 0.0)
	_step_motes(live_ambience)
	_step_steam(live_ambience)
	_step_beacons(live_ambience)
	companion.position = COMPANION_AT + (Vector3(sin(_clock * 0.65) * 0.85, sin(_clock * 1.3) * 0.22, cos(_clock * 0.65) * 0.28) if live_ambience else Vector3.ZERO)
	companion.rotation.y = -0.3 + (sin(_clock * 0.65) * 0.22 if live_ambience else 0.0)


func stage_environment() -> Environment:
	return _environment


func frame() -> void:
	var drift := Vector3(sin(_clock * 0.42) * 0.16, sin(_clock * 0.56) * 0.06, cos(_clock * 0.42) * 0.12)
	var rush := push * push
	var centre := smoothstep(0.0, 0.41, push)
	var hero := 1.0 - smoothstep(0.0, 1.0, look_weight) if _lean != null and _lean.active else 0.0
	if _reduced_motion() or looking() or GraphicsPreset.current == "low" or push > 0.0:
		_pullback = PULLBACK_S
	# Ease projected size, since linear FOV changes shrink the near portrait fastest.
	var wide := smoothstep(0.0, PULLBACK_S, _pullback)
	var close_up := 1.0 - wide * MATCH_FOV / lerpf(COCKPIT_FOV, MATCH_FOV, wide)
	if _lean != null and _lean.active and _lean.printed:
		_lean.match_poster(1.0 - smoothstep(0.0, 0.48, _pullback))
	var shade := _backlight if hero > 0.0 and not intro_playing() else null
	if _picture.material != shade:
		_picture.material = shade
	if shade != null:
		shade.set_shader_parameter("strength", hero * (1.0 - close_up))
		shade.set_shader_parameter("focus", Vector2(0.36 * (1.0 - centre), -0.063))
	drift *= 0.0 if _reduced_motion() else lerpf(1.0, 0.85, hero)
	camera.position = CAMERA_AT + drift + PUSH_RISE * rush
	camera.look_at(LOOK.lerp(COCKPIT_LOOK.lerp(MATCH_LOOK, close_up), hero) + PUSH_LOOK * Vector3(centre, rush, rush))
	camera.fov = lerpf(39.0, lerpf(COCKPIT_FOV, MATCH_FOV, close_up), hero) + PUSH_FOV * rush
	if look_weight > 0.001 and push <= 0.0:
		camera.transform = camera.transform.interpolate_with(_orbit(), smoothstep(0.0, 1.0, look_weight))
	_hang_sun()


func portrait_sky(on: bool) -> void:
	_disc.visible = on
	_disc.flip_h = on
	if on:
		_hang_sun(6.0)


func _hang_sun(depth := SUN_DEPTH) -> void:
	if _disc == null or not camera.is_inside_tree():
		return
	var tall := 2.0 * depth * tan(deg_to_rad(camera.fov) * 0.5)
	var aspect := float(viewport.size.x) / maxf(1.0, float(viewport.size.y))
	_disc.global_transform = camera.global_transform.translated_local(Vector3.FORWARD * depth)
	_disc.scale.x = aspect / _disc.texture.get_size().aspect()
	_disc.pixel_size = tall / float(_disc.texture.get_height())
	_disc_ink.set_shader_parameter("orbit", look_weight)


func thump() -> float:
	if HighdraftFx.preferred or not active or _flow_state != "title" or intro_playing():
		return 0.0
	var audio = get_parent().get("audio") if get_parent() != null else null
	if audio == null or not audio.has_method("bar_since_s"):
		return 0.0
	var since: float = audio.bar_since_s()
	return exp(-since / THUMP_DECAY) if since >= 0.0 and since < THUMP_DECAY * 4.0 else 0.0


func launch_push(seconds: float, pilot_id := "") -> void:
	if not active or HighdraftFx.preferred:
		return
	if _push_tween != null:
		_push_tween.kill()
	if pilot_id != "" and pilot_id != hero_id:
		cast_hero(pilot_id)
	_pose_portrait(true)
	look_weight = 0.0
	_push_tween = create_tween()
	_push_tween.tween_method(_set_push, 0.0, 1.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _set_push(value: float) -> void:
	if value <= 0.0 and _push_tween != null:
		_push_tween.kill()
		_push_tween = null
	push = value
	if camera != null:
		frame()


func _step_antics() -> void:
	if HighdraftFx.preferred:
		_seat_deck()
		return
	var slot := int(_clock / ANTIC_PERIOD)
	var t := (_clock - slot * ANTIC_PERIOD - ANTIC_DELAY) / PilotAntics.LENGTH
	for i in deck_antics.size():
		if deck_antics[i] != null:
			var turn: bool = i == slot % deck_antics.size() and deck_antics[i].holder != _hero
			deck_antics[i].apply(t if turn else -1.0)


func _seat_deck() -> void:
	for antic in deck_antics:
		if antic != null:
			antic.seat()


func _reduced_motion() -> bool:
	return HighdraftFx.preferred or PilotAntics.reduced_motion


func set_reduced_motion(on: bool) -> void:
	for rec in _deck_pilots:
		var live = rec.get("liveliness")
		if live != null and is_instance_valid(live):
			live.set("reduced_motion_override", 1 if on else 0)
			if on:
				live.set("liveliness_weight", 0.0)
				live.reset_state()
		var glance = rec.get("glance")
		if on and glance != null and is_instance_valid(glance):
			glance.observe(false, Vector3.ZERO, 1.0)
			glance.turn = 0.0
		var pilot = rec.get("pilot")
		if pilot != null and is_instance_valid(pilot):
			if on:
				PilotReactions.reset_driver(pilot)
			else:
				var drv = PilotReactions.driver_for(pilot, String(rec.get("class_id", "")))
				if drv != null:
					drv.set_reduced_motion(false)
	if active and _flow_state == "title":
		_pose_portrait(true)


func _reset_liveliness() -> void:
	for rec in _deck_pilots:
		var live = rec.get("liveliness")
		if live != null and is_instance_valid(live):
			live.set("liveliness_weight", 0.0)
			live.reset_state()
		var glance = rec.get("glance")
		if glance != null and is_instance_valid(glance):
			glance.turn = 0.0
			var pilot = rec.get("pilot")
			if pilot != null and is_instance_valid(pilot) and (pilot as Node).is_inside_tree():
				glance.observe(false, Vector3.ZERO, 1.0)
		var pilot_node = rec.get("pilot")
		if pilot_node != null and is_instance_valid(pilot_node):
			PilotReactions.reset_driver(pilot_node)


func _step_liveliness(delta: float) -> void:
	var rm := _reduced_motion()
	var eye := camera.global_position if camera != null and camera.is_inside_tree() else Vector3.ZERO
	for rec in _deck_pilots:
		var holder = rec.get("holder")
		var pilot = rec.get("pilot")
		if holder == null or not is_instance_valid(holder) or pilot == null or not is_instance_valid(pilot):
			continue
		var antic_out := false
		for antic in deck_antics:
			if antic != null and antic.holder == holder:
				antic_out = antic.out
				break
		var live = rec.get("liveliness")
		if live != null and is_instance_valid(live):
			live.set("reduced_motion_override", 1 if rm else 0)
			live.set("liveliness_weight", 0.0 if (antic_out or rm or not active) else 1.0)
		var glance = rec.get("glance")
		if glance != null and is_instance_valid(glance) and (pilot as Node).is_inside_tree():
			glance.observe(active and not antic_out and not rm, eye, delta)
		var was_antic: bool = bool(rec.get("was_antic", false))
		rec["was_antic"] = antic_out
		var drv = PilotReactions.driver_for(pilot, String(rec.get("class_id", "")))
		if drv != null:
			drv.set_reduced_motion(rm or not active)
			if antic_out and not was_antic and active and not rm:
				PilotReactions.drive_reaction(pilot, "big_cheer", String(rec.get("class_id", "")))
			PilotReactions.step_driver(pilot, delta)


func looking() -> bool:
	return _look_dragging or _look_idle < LOOK_HOLD


func _look_spots() -> Array:
	var spots := []
	for row in PILOTS:
		var holder: Node3D = stage.get_node_or_null(String(row.name))
		spots.append(holder.position if holder != null else Vector3(row.at))
	var spare: Node3D = stage.get_node_or_null("HeroShell")
	if spare != null:
		spots.append(spare.position)
	return spots


func _orbit() -> Transform3D:
	var spots := _look_spots()
	var centre: Vector3 = spots[clampi(look_target, 0, spots.size() - 1)] + Vector3(0.0, 0.5, 0.0)
	var dir := Vector3(sin(_look.yaw) * cos(_look.pitch), sin(_look.pitch), cos(_look.yaw) * cos(_look.pitch))
	var at: Vector3 = centre + dir * float(_look.dist)
	return Transform3D(Basis.looking_at(centre - at), at)


func _step_look(delta: float) -> void:
	if _stick.length() > LOOK_DEADZONE:
		look_drag(_stick * LOOK_STICK * delta / LOOK_DRAG)
	if not _look_dragging:
		_look_idle += delta
	var goal := 1.0 if looking() else 0.0
	look_weight = move_toward(look_weight, goal, LOOK_RATE * delta * (1.0 if goal > look_weight else 0.35))


func look_begin(at_screen := Vector2(-1.0, -1.0)) -> void:
	if at_screen.x >= 0.0 and camera.is_inside_tree():
		var best := INF
		var scale := Vector2(viewport.size) / get_viewport().get_visible_rect().size
		var spots := _look_spots()
		for i in spots.size():
			var gap := camera.unproject_position(spots[i]).distance_to(at_screen * scale)
			if gap < best:
				best = gap
				look_target = i
	if not looking():
		_look = {"yaw": -0.22, "pitch": 0.25, "dist": LOOK_DIST}
	_look_idle = 0.0


func look_drag(rel: Vector2) -> void:
	if not looking():
		look_begin()
	_look.yaw = float(_look.yaw) - rel.x * LOOK_DRAG
	_look.pitch = clampf(float(_look.pitch) + rel.y * LOOK_DRAG, -0.15, 1.2)
	_look_idle = 0.0


func look_zoom(step: float) -> void:
	if not looking():
		look_begin()
	_look.dist = clampf(float(_look.dist) * pow(0.88, step), LOOK_NEAR, LOOK_FAR)
	_look_idle = 0.0


func look_cycle() -> void:
	look_begin()
	look_target = (look_target + 1) % _look_spots().size()


func _unhandled_input(event: InputEvent) -> void:
	if not active or intro_playing() or _ctx == null or _ctx.flow.state_name() != "title":
		_look_dragging = false
		_stick = Vector2.ZERO
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				_look_dragging = event.pressed
				if event.pressed:
					look_begin(event.position)
				else:
					_look_idle = 0.0
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					if not looking():
						look_begin(event.position)
					look_zoom(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _look_dragging:
		look_drag(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		if event.axis == JOY_AXIS_RIGHT_X:
			_stick.x = event.axis_value
		else:
			_stick.y = event.axis_value
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_RIGHT_STICK:
		look_cycle()
		get_viewport().set_input_as_handled()


func _build_lights() -> void:
	_environment = Environment.new()
	var dawn := WorldLook.grade(WorldLook.TIME_ROWS.dawn)
	var sky := Sky.new()
	sky.sky_material = Palette.time_sky_material(load(Palette.HDRI_SKY))
	for key in dawn:
		sky.sky_material.set(key, dawn[key])
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.sky_rotation.y = -1.44
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_depth_begin = 13.0
	_environment.fog_depth_end = 295.0
	_environment.fog_density = 0.67
	_environment.fog_depth_curve = 0.94
	_environment.fog_light_color = Color("bd6754")
	_environment.fog_sky_affect = 0.07
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = WorldLook.TITLE.ambient
	_environment.tonemap_mode = WorldGrade.BASE.tonemap_mode
	_environment.tonemap_agx_white = WorldGrade.BASE.tonemap_agx_white
	_environment.tonemap_exposure = WorldLook.TITLE.exposure
	_environment.tonemap_agx_contrast = WorldLook.TITLE.contrast
	_environment.adjustment_enabled = true
	_environment.adjustment_saturation = WorldLook.TITLE.saturation
	_environment.glow_intensity = WorldGrade.BASE.glow_intensity
	_environment.glow_hdr_threshold = WorldGrade.BASE.glow_hdr_threshold
	_environment.ssao_radius = 0.45
	_environment.ssao_intensity = 1.15
	_sun = DirectionalLight3D.new()
	_sun.name = "SpillwaySun"
	_sun.light_color = WorldLook.TITLE.sun_color
	_sun.directional_shadow_max_distance = 30.0
	stage.add_child(_sun)
	_fill = DirectionalLight3D.new()
	_fill.name = "SkyFill"
	_fill.rotation_degrees = WorldLook.TITLE.fill_rotation
	_fill.light_color = WorldLook.TITLE.fill_color
	_fill.shadow_enabled = false
	stage.add_child(_fill)
	_lamp = OmniLight3D.new()
	_lamp.name = "CockpitLamp"
	_lamp.position = HERO_AT + Vector3(-0.72, 0.8, 1.55)
	_lamp.light_color = WorldLook.TITLE.lamp_color
	_lamp.light_energy = WorldLook.TITLE.lamp_energy
	_lamp.omni_range = 2.65
	stage.add_child(_lamp)


const DECK := [
	# The rail is 1.95 m high in the mesh. The floor under the crew is at 1 m.
	["Barge", "res://assets/models/barge.glb", Vector3(0.0, -1.0, 0.3), 0.0, Vector3(1.0, 1.0, 1.23)],
	["Brindle", "res://assets/models/bosses/boss_brindle.glb", Vector3(-24.5, -7.0, -59.0), 2.5, Vector3.ONE * 1.25],
	["ToolRack", "res://assets/models/camp/camp_tool_rack.glb", Vector3(-6.2, 0.0, 0.6), 0.5, Vector3.ONE],
	["Gauge", "res://assets/models/gauge_dial_stand.glb", Vector3(-5.51, 0.0, -5.3), -0.4, Vector3.ONE],
	["SpillwayDam", "res://assets/models/world_one/dam.glb", Vector3(-21.0, -127.0, -186.0), PI, Vector3.ONE * 1.37],
	["Crane", "res://assets/models/park/dam_crest_crane.glb", Vector3(17.1, -11.0, -48.0), -0.86, Vector3.ONE * 0.86],
	["Stacks", "res://assets/models/world_one/poi_furnace_stacks.glb", Vector3(-52.0, -13.0, -105.0), -0.25, Vector3.ONE * 0.77],
	["Gantry", "res://assets/models/world_one/poi_weighbridge_gantry.glb", Vector3(-14.0, -1.0, -8.0), 1.32, Vector3.ONE * 1.74],
]


func _build_deck(staged: bool) -> void:
	for row in DECK:
		if staged:
			await get_tree().process_frame
		var model := visual_scene(row[1])
		if model == null:
			warn_missing(row[1])
			continue
		model.name = row[0]
		model.position = row[2]
		model.rotation.y = row[3]
		model.scale = row[4]
		TitleIntroPlayer.dress(model, row[1])
		if model.name == "Barge":
			var hull := model.find_child("Hull", true, false) as MeshInstance3D
			var paint := hull.get_active_material(0).duplicate() as StandardMaterial3D
			Palette.apply_look_pbr(paint, "rusted-salvaged-plate-worn", 3.8, 0.65)
			hull.set_surface_override_material(0, paint)
		if model.name == "Crane":
			_crane = model
			_crane_yaw = model.rotation.y
		stage.add_child(model)
		freeze_visual(model)


func _soft_disc_mesh(segs := 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		st.set_normal(Vector3.BACK)
		st.set_color(Color.WHITE)
		st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.BACK)
		st.set_color(Color(1.0, 1.0, 1.0, 0.0))
		st.add_vertex(Vector3(cos(a0) * 0.5, sin(a0) * 0.5, 0.0))
		st.set_normal(Vector3.BACK)
		st.set_color(Color(1.0, 1.0, 1.0, 0.0))
		st.add_vertex(Vector3(cos(a1) * 0.5, sin(a1) * 0.5, 0.0))
	return st.commit()


func _build_motes() -> void:
	var disc := _soft_disc_mesh(12)
	var count := 42
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.instance_count = count
	multi.mesh = disc
	_motes = MultiMeshInstance3D.new()
	_motes.name = "WorkshopMotes"
	_motes.multimesh = multi
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.no_depth_test = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_motes.material_override = mat
	stage.add_child(_motes)
	_mote_data.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4073
	for i in count:
		var base := HERO_AT + Vector3(rng.randf_range(-3.6, 2.4), rng.randf_range(-0.6, 2.6), rng.randf_range(-4.5, 1.8))
		_mote_data.append({
			"base": base,
			"speed": rng.randf_range(0.24, 0.54),
			"sway": rng.randf_range(0.20, 0.52),
			"phase": rng.randf_range(0.0, TAU),
			"scale": rng.randf_range(0.036, 0.078),
			"span": rng.randf_range(1.6, 3.2),
		})
	_step_motes(false)
	_build_steam(disc, rng)
	_build_beacons(disc, rng)


func _build_steam(disc: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var count := 28
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.instance_count = count
	multi.mesh = disc
	_steam = MultiMeshInstance3D.new()
	_steam.name = "WorkshopSteam"
	_steam.multimesh = multi
	_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_steam.material_override = mat
	stage.add_child(_steam)
	_steam_data.clear()
	for i in count:
		var vent := 0 if i < 10 else (1 if i < 20 else 2)
		var origin := Vector3(-1.8, -0.3, -2.5) if vent == 0 else (Vector3(2.9, -0.2, -3.2) if vent == 1 else Vector3(-5.8, -0.5, -14.0))
		origin += Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.4, 1.4))
		_steam_data.append({
			"origin": origin,
			"speed": rng.randf_range(0.85, 1.65),
			"drift_x": rng.randf_range(-0.35, 0.55),
			"phase": rng.randf_range(0.0, 1.0),
			"span": rng.randf_range(3.6, 6.2) if vent < 2 else rng.randf_range(6.5, 10.5),
			"scale0": rng.randf_range(1.1, 1.7) if vent < 2 else rng.randf_range(2.6, 4.2),
			"warm": vent != 1,
		})
	_step_steam(false)


func _build_beacons(disc: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var count := 7
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.instance_count = count
	multi.mesh = disc
	_beacons = MultiMeshInstance3D.new()
	_beacons.name = "WorkshopBeacons"
	_beacons.multimesh = multi
	_beacons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beacons.material_override = mat
	stage.add_child(_beacons)
	_beacon_data.clear()
	for i in count:
		var dir := 1.0 if i % 2 == 0 else -1.0
		_beacon_data.append({
			"y": rng.randf_range(1.8, 8.8),
			"z": rng.randf_range(-34.0, -16.0),
			"dir": dir,
			"speed": rng.randf_range(2.8, 5.8),
			"phase": rng.randf_range(0.0, 26.0),
			"scale": rng.randf_range(0.55, 1.05),
			"amber": i % 3 != 0,
		})
	_step_beacons(false)


func _step_motes(live: bool) -> void:
	if _motes == null or _motes.multimesh == null:
		return
	var multi := _motes.multimesh
	var t := _clock if live else 0.0
	var open_w := smoothstep(0.35, 0.95, _pullback / PULLBACK_S)
	for i in _mote_data.size():
		var d: Dictionary = _mote_data[i]
		var span: float = d.span
		var lift := fmod(float(d.phase) * 0.4 + t * float(d.speed), span)
		var life := sin((lift / span) * PI)
		var sway_x := sin(t * 0.85 + float(d.phase)) * float(d.sway)
		var sway_z := cos(t * 0.62 + float(d.phase) * 1.3) * float(d.sway) * 0.6
		var pos := Vector3(d.base) + Vector3(sway_x, lift - span * 0.4, sway_z)
		var s := float(d.scale) * (0.45 + 0.55 * life)
		multi.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), pos))
		multi.set_instance_color(i, Color(1.0, 0.82, 0.46, 0.78 * life * open_w))


func _step_steam(live: bool) -> void:
	if _steam == null or _steam.multimesh == null:
		return
	var multi := _steam.multimesh
	var t := _clock if live else 0.0
	var open_w := smoothstep(0.45, 0.98, _pullback / PULLBACK_S)
	for i in _steam_data.size():
		var d: Dictionary = _steam_data[i]
		var age := fmod(float(d.phase) + t * float(d.speed) / float(d.span), 1.0)
		var env := sin(age * PI)
		var lift := age * float(d.span)
		var pos := Vector3(d.origin) + Vector3(float(d.drift_x) * lift + sin(t * 0.7 + float(d.phase) * TAU) * 0.35, lift, 0.0)
		var s := float(d.scale0) * (0.7 + 0.95 * age)
		multi.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), pos))
		var tint := Color(0.98, 0.84, 0.66) if bool(d.warm) else Color(0.72, 0.88, 0.89)
		multi.set_instance_color(i, Color(tint, 0.30 * env * open_w))


func _step_beacons(live: bool) -> void:
	if _beacons == null or _beacons.multimesh == null:
		return
	var multi := _beacons.multimesh
	var t := _clock if live else 0.0
	var open_w := smoothstep(0.45, 0.98, _pullback / PULLBACK_S)
	for i in _beacon_data.size():
		var d: Dictionary = _beacon_data[i]
		var span := 26.0
		var x := fmod(float(d.phase) + t * float(d.speed), span) - span * 0.5
		x *= float(d.dir)
		var pos := Vector3(x, float(d.y) + sin(t * 1.1 + float(d.phase)) * 0.35, float(d.z))
		var edge := 1.0 - smoothstep(9.0, 13.0, absf(x))
		var tint := Color(1.0, 0.72, 0.32) if bool(d.amber) else Color(0.54, 0.94, 0.86)
		multi.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * float(d.scale)), pos))
		multi.set_instance_color(i, Color(tint, 0.55 * edge * open_w))


const PILOT_ALIASES := {"patch": "line_splicer"}
const EXTRA_PILOT_COLORS := {"line_splicer": Palette.TURQUOISE}


func seat_shell(holder: Node3D, pilot: String, color: Color) -> Dictionary:
	var painter := HeroAssets.previewing()
	var shell: Dictionary = painter.fit_shell_into(holder, pilot, "", 1, {"class": color})
	if shell.is_empty():
		painter.free()
		return {}
	shell.core.name = "Core"
	shell.pod.name = "Pod"
	var fitted: Dictionary = painter.fit_pilot_into(shell.pod, pilot, color)
	painter.free()
	freeze_visual(shell.core)
	freeze_visual(shell.pod)
	if fitted.is_empty() or not _visual_only(holder):
		shell.core.free()
		shell.pod.free()
		return {}
	if fitted.animator != null:
		for skeleton in fitted.pilot.find_children("*", "Skeleton3D", true, false):
			skeleton.reset_bone_poses()
	return {"holder": holder, "core": shell.core, "pod": shell.pod, "pilot": fitted.pilot, "animator": fitted.animator}


func fit_portrait(pilot: Node3D, pilot_id: String) -> TitlePortrait:
	var rigs := pilot.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		return null
	var lean := TitlePortrait.new()
	rigs[0].add_child(lean)
	lean.fit(pilot, pilot_id)
	return lean


func _build_shell(row: Dictionary) -> PilotAntics:
	var holder := Node3D.new()
	holder.name = row.name
	holder.position = row.at
	holder.rotation.y = -0.22
	stage.add_child(holder)
	var shell_key: String = String(PILOT_ALIASES.get(String(row.id), String(row.id)))
	var fitted := seat_shell(holder, shell_key, row.color)
	if fitted.is_empty():
		warn_missing(String(HeroAssets.SHELLS.get(shell_key, "")))
		_fallback_shell(holder, row.color)
		return null
	if fitted.pilot != null and is_instance_valid(fitted.pilot):
		fitted.pilot.process_mode = Node.PROCESS_MODE_ALWAYS
	var glance := PilotGlance.seat(fitted.pilot, shell_key)
	var live: SkeletonModifier3D = glance.liveliness() if glance != null else PilotLiveliness.attach(fitted.pilot, shell_key)
	if live != null:
		HeroAssets.bind_cockpit(live, fitted.pod)
		live.set("reduced_motion_override", 1 if _reduced_motion() else 0)
	var morph_drv = PilotReactions.driver_for(fitted.pilot, shell_key)
	if morph_drv != null:
		morph_drv.set_reduced_motion(_reduced_motion())
	_deck_pilots.append({"holder": holder, "pilot": fitted.pilot, "glance": glance, "liveliness": live, "morph_driver": morph_drv, "was_antic": false, "class_id": shell_key})
	return PilotAntics.new(fitted, shell_key)


func cast_hero(id := "") -> void:
	if id == "":
		var root = _ctx.root if _ctx != null else null
		var def = root.gate_pilot() if root != null and root.has_method("gate_pilot") else null
		id = String(def.id) if def != null else HeroAssets.DEFAULT_CLASS
	if id != hero_id:
		_pose_portrait(false)
	hero_id = id
	_hero = null
	_portrait = null
	_lean = null
	var spare: Node3D = stage.get_node_or_null("HeroShell")
	if spare != null and spare.get_meta(&"pilot", "") != id:
		var antic := deck_antics.find_custom(func(a): return a != null and a.holder == spare)
		if antic >= 0:
			deck_antics.remove_at(antic)
		for i in range(_deck_pilots.size() - 1, -1, -1):
			if _deck_pilots[i].get("holder") == spare:
				var old_pilot = _deck_pilots[i].get("pilot")
				if old_pilot != null and is_instance_valid(old_pilot):
					PilotReactions.reset_driver(old_pilot)
				_deck_pilots.remove_at(i)
		spare.free()
		spare = null
	var crew := 0
	for row_pilot in PILOTS:
		var holder: Node3D = stage.get_node_or_null(String(row_pilot.name))
		if holder == null:
			continue
		if row_pilot.id == id:
			_hero = holder
			continue
		holder.position = CREW_AT[crew]
		holder.rotation.y = PI + (0.51 if crew != 1 else -0.54)
		holder.scale = Vector3.ONE
		crew += 1
	var hero_key: String = String(PILOT_ALIASES.get(id, id))
	if _hero == null and HeroAssets.SHELLS.has(hero_key):
		if spare == null:
			var def = ClassDef.by_id(hero_key)
			var fallback_color: Color = Color(EXTRA_PILOT_COLORS.get(hero_key, Palette.SAND))
			var antic := _build_shell({"id": hero_key, "name": "HeroShell", "color": def.color if def != null else fallback_color, "at": HERO_AT})
			spare = stage.get_node_or_null("HeroShell")
			spare.set_meta(&"pilot", id)
			if antic != null:
				deck_antics.append(antic)
		_hero = spare
	if _hero != null:
		_hero.position = HERO_AT
		_hero.rotation.y = PI - 0.41
		_hero.scale = Vector3.ONE * HERO_SCALE
	_seat_deck()
	if _hero != null:
		_portrait = _hero.find_child("AnimatedPilot", true, false) as Node3D
		if _portrait != null:
			_lean = _portrait.find_child("TitlePortrait", true, false) as TitlePortrait
			if _lean == null:
				_lean = fit_portrait(_portrait, hero_key)
	_pose_portrait(_flow_state == "title")


func _pose_portrait(on: bool) -> void:
	if _lean == null:
		return
	_hero.rotation.y = _lean.facing if on else PI - 0.41
	_lean.pose(on)
	if not _lean.printed:
		return
	if not on:
		PilotReactions.reset_driver(_portrait)
		return
	var driver = PilotReactions.driver_for(_portrait, hero_id)
	for shape in PORTRAIT_EXPRESSION:
		driver.set_manual_weight(shape, PORTRAIT_EXPRESSION[shape])
	PilotReactions.apply_morph_weights(_portrait, PORTRAIT_EXPRESSION)


func _build_sun() -> void:
	_disc = Sprite3D.new()
	_disc.name = "PosterSun"
	_disc.texture = load("res://assets/ui/yard_dawn.svg")
	_disc.shaded = false
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc_ink = ShaderMaterial.new()
	_disc_ink.shader = Shader.new()
	_disc_ink.shader.code = SUN_SHADER
	_disc_ink.set_shader_parameter("yard", _disc.texture)
	_disc.material_override = _disc_ink
	stage.add_child(_disc)


func _fallback_shell(holder: Node3D, color: Color) -> void:
	_mesh("ShellFallback", _craft_shell_fallback(), Vector3.ZERO, color, holder)


static func _craft_shell_fallback() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.94, 0.94, 1.72, 16, 0.34, 0.6)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 1.02, 1.02, 0.26, 16, 0.055, 0.8)
	CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.84, 0.0), 0.48, 0.36, 0.22, 12, 0.04, 0.9)
	st.generate_tangents()
	return st.commit()


func _build_companion() -> void:
	companion = Node3D.new()
	companion.name = "SPIL9"
	companion.position = COMPANION_AT
	companion.rotation.y = -0.3
	stage.add_child(companion)
	var path := CompanionBody.model_path(["primer_coil", "ram_prow"])
	var model := visual_scene(path)
	if model == null:
		warn_missing(path)
		_mesh("CompanionHullFallback", CraftPropMeshes.barge_hull(Vector3(1.1, 0.42, 0.72)), Vector3.ZERO, Palette.VERDIGRIS, companion)
		for x in [-0.29, 0.29]:
			_box("ModuleFallback", Vector3(0.2, 0.3, 0.2), Vector3(x, 0.38, 0.0), Palette.COPPER, companion)
		return
	CompanionBody.dress_model(model)
	companion.add_child(model)
	freeze_visual(model)


func visual_scene(path: String, strip_collision := false) -> Node3D:
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		return null
	if not strip_collision:
		var state := packed.get_state()
		for i in state.get_node_count():
			var type := state.get_node_type(i)
			if ClassDB.class_exists(type) and ClassDB.is_parent_class(type, "CollisionObject3D"):
				return null
	var model := packed.instantiate()
	if not model is Node3D:
		model.free()
		return null
	if strip_collision:
		var doomed := model.find_children("*", "CollisionObject3D", true, false)
		doomed.append_array(model.find_children("*-col", "", true, false))
		for node in doomed:
			if is_instance_valid(node) and node != model:
				node.free()
	if not _visual_only(model):
		model.free()
		return null
	return model as Node3D


func _visual_only(model: Node) -> bool:
	var pending: Array[Node] = [model]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is CollisionObject3D:
			return false
		pending.append_array(node.get_children())
	return true


func freeze_visual(model: Node) -> void:
	model.process_mode = Node.PROCESS_MODE_DISABLED
	for animator in model.find_children("*", "AnimationPlayer", true, false):
		animator.stop()


func warn_missing(path: String) -> void:
	if not _warned.has(path):
		_warned[path] = true
		push_warning("title_stage: '%s' unavailable or malformed; left out or kept as a simple display body" % path)


func _box(label: String, dimensions: Vector3, at: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	return _mesh(label, CraftPropMeshes.bevel_prop_box(dimensions), at, color, parent)


func _mesh(label: String, mesh: Mesh, at: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.78
	view.material_override = mat
	(stage if parent == null else parent).add_child(view)
	return view
