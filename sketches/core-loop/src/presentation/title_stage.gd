extends Node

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
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const Worlds := preload("res://src/core/worlds.gd")
const PilotAntics := preload("res://src/presentation/pilot_antics.gd")
const PilotGlance := preload("res://src/presentation/pilot_glance.gd")
const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")

const INTRO_IDLE_S := 20.0
const PILOTS := [
	{"id": "pylon_engineer", "name": "SableShell", "color": ClassDef.SABLE_COLOR, "at": Vector3(-3.5, 1.04, 0.0)},
	{"id": "runner_gunner", "name": "RivetShell", "color": ClassDef.RIVET_COLOR, "at": Vector3(0.0, 1.04, -0.7)},
	{"id": "demolitions_caster", "name": "KestShell", "color": ClassDef.KEST_COLOR, "at": Vector3(3.5, 1.04, 0.0)},
]
const LOOK := Vector3(0.0, 2.6, 0.0)
const CAMERA_AT := Vector3(0.6, 5.1, 12.8)
const COMPANION_AT := Vector3(5.1, 1.7, 1.0)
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
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _environment: Environment
var _clock := 0.0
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
var poster := POSTER
var hero_id := ""
var _hero: Node3D
var _disc: Sprite3D
var _disc_ink: ShaderMaterial
const PUSH_RISE := Vector3(-0.6, -1.5, -7.6)
const PUSH_LOOK := Vector3(0.0, -1.4, 0.0)
const PUSH_FOV := 24.0

const POSTERS := {
	"bow": {"at": Vector3(2.4, 1.7, 10.6), "look": Vector3(0.1, 3.0, -2.0), "fov": 42.0,
		"hero": Vector3(0.4, 1.35, 3.6), "hero_yaw": -0.5, "hero_scale": 1.3,
		"crew": [Vector3(-3.6, 1.04, -1.6), Vector3(3.4, 1.04, -2.2), Vector3(-0.6, 1.04, -3.2)],
		"deck": {}, "sun": Vector2(0.5, 0.15), "sun_size": 0.62, "sky": Color("c9552c")},
	"crest": {"at": Vector3(-6.4, 2.2, 8.6), "look": Vector3(1.8, 3.4, -3.0), "fov": 44.0,
		"hero": Vector3(-2.2, 1.3, 2.2), "hero_yaw": 0.6, "hero_scale": 1.25,
		"crew": [Vector3(1.6, 1.04, -1.0), Vector3(4.2, 1.04, 0.6), Vector3(3.0, 1.04, -3.0)],
		"deck": {"Brindle": [Vector3(26.0, 14.0, -70.0), 2.9, Vector3(2.2, 2.2, 2.2)]},
		"sun": Vector2(0.62, 0.16), "sun_size": 0.7, "sky": Color("b2402f")},
	"profile": {"at": Vector3(12.4, 2.0, 1.6), "look": Vector3(-2.0, 3.0, 1.2), "fov": 40.0,
		"hero": Vector3(3.6, 1.3, 1.8), "hero_yaw": 1.2, "hero_scale": 1.3,
		"crew": [Vector3(-1.4, 1.04, -1.8), Vector3(-3.6, 1.04, 0.8), Vector3(-0.6, 1.04, 2.6)],
		"deck": {"Brindle": [Vector3(-60.0, 18.0, -30.0), 1.2, Vector3(2.0, 2.0, 2.0)]},
		"sun": Vector2(0.36, 0.14), "sun_size": 0.58, "sky": Color("d89048")},
}
const POSTER := "bow"
const SKYLINE := [
	["SpillwayDam", "res://assets/models/world_one/dam.glb", Vector3(0.0, -262.0, -420.0), 0.0, Vector3(2.4, 2.4, 2.4)],
]
const SKYLINE_INK := Color("8e3a2c")
const SUN_DEPTH := 420.0
const SUN_INK := Color("ffe2a8")
const SUN_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, shadows_disabled;
uniform vec4 ink : source_color;
uniform float dots = 30.0;
uniform float swell = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 cell = fract(UV * dots) - 0.5;
	float fill = clamp(1.0 - smoothstep(0.38, 1.0, r) + swell * 0.22, 0.0, 1.0);
	float radius = 0.71 * sqrt(fill);
	float aa = 0.06;
	float d = 1.0 - smoothstep(radius - aa, radius + aa, length(cell));
	ALBEDO = ink.rgb;
	ALPHA = d * step(r, 1.0);
}
"""
const THUMP_DECAY := 0.11


func setup(ctx) -> void:
	name = "TitleStage"
	_ctx = ctx
	intro_hold = ctx.root != null and ctx.root.has_meta(&"intro_hold")
	intro_autoplay = ctx.root != null and not bool(ctx.root.get("bot_driven")) and not bool(ctx.root.get("test_mode")) \
		and not AppShell.headless() and not "--no-intro" in OS.get_cmdline_user_args()
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--title-poster=") and POSTERS.has(arg.get_slice("=", 1)):
			poster = arg.get_slice("=", 1)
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
	_build_deck()
	_build_heroes()
	_build_companion()
	_build_skyline()
	camera = Camera3D.new()
	camera.name = "TitleCamera"
	camera.fov = 48.0
	camera.environment = _environment
	stage.add_child(camera)
	camera.current = true
	_build_sun()
	cast_hero()
	frame()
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
	_flow_state = state
	if state != "class_select":
		_set_push(0.0)
	if state == "title":
		cast_hero()
	active = state in ["title", "class_select"] and not camp_walk
	_layer.visible = active
	stage.visible = active
	if state != "title" and intro_playing():
		intro.skip()
	_sync_dressing()
	_intro_idle = 0.0


func release_intro() -> void:
	intro_hold = false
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


func _sync_dressing() -> void:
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
	var row: Dictionary = POSTERS[poster]
	_environment.background_color = row.sky
	_resize()
	if intro_playing():
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active and _layer.visible else SubViewport.UPDATE_DISABLED
		return
	if not active or low:
		_seat_deck()
		_reset_liveliness()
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
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	if intro_playing():
		return
	_clock += delta
	_step_antics()
	_step_liveliness(delta)
	_step_look(delta)
	frame()
	if _disc_ink != null:
		_disc_ink.set_shader_parameter("swell", thump())
	companion.position = COMPANION_AT + Vector3(0.0, sin(_clock * 1.25) * 0.09, 0.0)
	companion.rotation.y = -0.3 + sin(_clock * 0.35) * 0.08


func stage_environment() -> Environment:
	return _environment


func frame() -> void:
	var row: Dictionary = POSTERS[poster]
	var drift := Vector3(sin(_clock * 0.12) * 0.35, sin(_clock * 0.17) * 0.08, cos(_clock * 0.12) * 0.12)
	var rush := push * push
	camera.position = row.at + drift + PUSH_RISE * rush
	camera.look_at(row.look + PUSH_LOOK * rush)
	camera.fov = row.fov + PUSH_FOV * rush
	_hang_sun(row)
	if look_weight > 0.001 and push <= 0.0:
		camera.transform = camera.transform.interpolate_with(_orbit(), smoothstep(0.0, 1.0, look_weight))


func _hang_sun(row: Dictionary) -> void:
	if _disc == null or not camera.is_inside_tree():
		return
	var at: Vector2 = row.sun
	var tall := 2.0 * SUN_DEPTH * tan(deg_to_rad(camera.fov) * 0.5)
	var aspect := float(viewport.size.x) / maxf(1.0, float(viewport.size.y))
	var local := Vector3((at.x * 2.0 - 1.0) * tall * 0.5 * aspect, (1.0 - at.y * 2.0) * tall * 0.5, -SUN_DEPTH)
	_disc.global_transform = Transform3D(camera.global_basis, camera.global_transform * local)
	_disc.pixel_size = tall * float(row.sun_size) / float(_disc.texture.get_height())


func thump() -> float:
	if HighdraftFx.preferred or not active or _flow_state != "title" or intro_playing():
		return 0.0
	var audio = get_parent().get("audio") if get_parent() != null else null
	if audio == null or not audio.has_method("bar_since_s"):
		return 0.0
	var since: float = audio.bar_since_s()
	return exp(-since / THUMP_DECAY) if since >= 0.0 and since < THUMP_DECAY * 4.0 else 0.0


func launch_push(seconds: float) -> void:
	if not active or HighdraftFx.preferred:
		return
	if _push_tween != null:
		_push_tween.kill()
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
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = WorldLook.TITLE.background
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = WorldLook.TITLE.ambient
	_environment.tonemap_mode = WorldGrade.BASE.tonemap_mode
	_environment.tonemap_agx_white = WorldGrade.BASE.tonemap_agx_white
	_environment.tonemap_exposure = WorldLook.TITLE.exposure
	_environment.tonemap_agx_contrast = WorldLook.TITLE.contrast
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
	var lamp := OmniLight3D.new()
	lamp.name = "WorkLamp"
	lamp.position = Vector3(-5.1, 2.5, 1.6)
	lamp.light_color = WorldLook.TITLE.lamp_color
	lamp.light_energy = WorldLook.TITLE.lamp_energy
	lamp.omni_range = 5.0
	stage.add_child(lamp)


const DECK := [
	["Barge", "res://assets/models/barge.glb", Vector3(0.0, -1.95, 0.3), 0.0, Vector3(1.0, 1.0, 0.62)],
	["Brindle", "res://assets/models/bosses/boss_brindle.glb", Vector3(9.0, 6.5, -38.0), 2.5, Vector3(1.6, 1.6, 1.6)],
	["ToolRack", "res://assets/models/camp/camp_tool_rack.glb", Vector3(-6.2, 0.0, 0.6), 0.5, Vector3.ONE],
	["Gauge", "res://assets/models/gauge_dial_stand.glb", Vector3(6.4, 0.0, 0.4), -0.4, Vector3.ONE],
]


func _build_deck() -> void:
	for row in DECK:
		var model := visual_scene(row[1])
		if model == null:
			warn_missing(row[1])
			continue
		model.name = row[0]
		model.position = row[2]
		model.rotation.y = row[3]
		model.scale = row[4]
		TitleIntroPlayer.dress(model, row[1])
		stage.add_child(model)
		freeze_visual(model)


func _build_heroes() -> void:
	deck_antics.resize(PILOTS.size())
	for row in PILOTS:
		deck_antics[PILOTS.find(row)] = _build_shell(row)


const PILOT_ALIASES := {"patch": "line_splicer"}
const EXTRA_PILOT_COLORS := {"line_splicer": Palette.TURQUOISE}


func _build_shell(row: Dictionary) -> PilotAntics:
	var holder := Node3D.new()
	holder.name = row.name
	holder.position = row.at
	holder.rotation.y = -0.22
	stage.add_child(holder)
	var shell_key: String = String(PILOT_ALIASES.get(String(row.id), String(row.id)))
	var path: String = String(HeroAssets.SHELLS.get(shell_key, HeroAssets.HIDDEN_SHELLS.get(shell_key, "")))
	var shell := visual_scene(path) if path != "" else null
	var pod := shell.find_child("Pod", true, false) as Node3D if shell != null else null
	var core := shell.find_child("Core", true, false) as Node3D if shell != null else null
	if pod == null or core == null:
		if shell != null:
			shell.free()
		warn_missing(path)
		_fallback_shell(holder, row.color)
		return null
	var painter := HeroAssets.new()
	painter.paint(shell, {"class": row.color})
	var fitted := painter.fit_pilot_into(pod, shell_key, row.color)
	painter.free()
	if not fitted.is_empty() and fitted.animator != null:
		fitted.animator.stop()
		for skeleton in fitted.pilot.find_children("*", "Skeleton3D", true, false):
			skeleton.reset_bone_poses()
	if not _visual_only(shell):
		shell.free()
		warn_missing(String(HeroAssets.PILOTS.get(shell_key, HeroAssets.HIDDEN_PILOTS.get(shell_key, ""))))
		_fallback_shell(holder, row.color)
		return null
	holder.add_child(shell)
	freeze_visual(shell)
	if fitted.is_empty():
		return null
	if fitted.pilot != null and is_instance_valid(fitted.pilot):
		fitted.pilot.process_mode = Node.PROCESS_MODE_ALWAYS
	var glance := PilotGlance.seat(fitted.pilot, shell_key)
	var live: SkeletonModifier3D = glance.liveliness() if glance != null else PilotLiveliness.attach(fitted.pilot, shell_key)
	if live != null:
		live.set("reduced_motion_override", 1 if _reduced_motion() else 0)
	var morph_drv = PilotReactions.driver_for(fitted.pilot, shell_key)
	if morph_drv != null:
		morph_drv.set_reduced_motion(_reduced_motion())
	_deck_pilots.append({"holder": holder, "pilot": fitted.pilot, "glance": glance, "liveliness": live, "morph_driver": morph_drv, "was_antic": false, "class_id": shell_key})
	return PilotAntics.new({"holder": holder, "core": core, "pod": pod, "pilot": fitted.pilot, "animator": fitted.animator}, shell_key)


func cast_hero(id := "") -> void:
	if id == "":
		var root = _ctx.root if _ctx != null else null
		var def = root.gate_pilot() if root != null and root.has_method("gate_pilot") else null
		id = String(def.id) if def != null else HeroAssets.DEFAULT_CLASS
	var row: Dictionary = POSTERS[poster]
	for line in DECK + SKYLINE:
		_place(stage.get_node_or_null(String(line[0])), line[2], line[3], line[4])
	for name in row.deck:
		_place(stage.get_node_or_null(String(name)), row.deck[name][0], row.deck[name][1], row.deck[name][2])
	hero_id = id
	_hero = null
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
		holder.position = row.crew[crew % row.crew.size()]
		holder.rotation.y = -0.22
		holder.scale = Vector3.ONE
		crew += 1
	var hero_key: String = String(PILOT_ALIASES.get(id, id))
	if _hero == null and (HeroAssets.SHELLS.has(hero_key) or HeroAssets.HIDDEN_SHELLS.has(hero_key)):
		if spare == null:
			var def = ClassDef.by_id(hero_key)
			var fallback_color: Color = Color(EXTRA_PILOT_COLORS.get(hero_key, Palette.SAND))
			var antic := _build_shell({"id": hero_key, "name": "HeroShell", "color": def.color if def != null else fallback_color, "at": row.hero})
			spare = stage.get_node_or_null("HeroShell")
			spare.set_meta(&"pilot", id)
			if antic != null:
				deck_antics.append(antic)
		_hero = spare
	if _hero != null:
		_hero.position = row.hero
		_hero.rotation.y = row.hero_yaw
		_hero.scale = Vector3.ONE * float(row.hero_scale)
	_seat_deck()


func _place(model: Node3D, at: Vector3, yaw: float, size: Vector3) -> void:
	if model == null:
		return
	model.position = at
	model.rotation.y = yaw
	model.scale = size


func use_poster(id: String) -> void:
	if not POSTERS.has(id):
		return
	poster = id
	cast_hero(hero_id)
	_sync_dressing()
	frame()


func _build_skyline() -> void:
	for row in SKYLINE:
		var model := visual_scene(row[1])
		if model == null:
			warn_missing(row[1])
			continue
		model.name = row[0]
		stage.add_child(model)
		freeze_visual(model)
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.albedo_color = SKYLINE_INK
		for view: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.material_override = ink


func _build_sun() -> void:
	var face := Image.create(64, 64, false, Image.FORMAT_L8)
	face.fill(Color.WHITE)
	_disc = Sprite3D.new()
	_disc.name = "PosterSun"
	_disc.texture = ImageTexture.create_from_image(face)
	_disc.shaded = false
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc_ink = ShaderMaterial.new()
	_disc_ink.shader = Shader.new()
	_disc_ink.shader.code = SUN_SHADER
	_disc_ink.set_shader_parameter("ink", SUN_INK)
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
