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

# The menu's window into Camp: the player's ball on its cradle, the crew's balls left by the fire.
# title_view.gd is the yard, this file its guests, the lens and what the menu does with them.
const TitleView := preload("res://src/presentation/title_view.gd")

const INTRO_IDLE_S := 20.0
const PILOTS := [
	{"id": "pylon_engineer", "name": "SableShell", "color": ClassDef.SABLE_COLOR},
	{"id": "runner_gunner", "name": "RivetShell", "color": ClassDef.RIVET_COLOR},
	{"id": "demolitions_caster", "name": "KestShell", "color": ClassDef.KEST_COLOR},
]
# From the ball's middle: left of it for the lens, over the end of the table.
const COMPANION_FROM_BALL := Vector3(-3.2, 1.55, -2.3)
# The ball comes home: how long it rolls, from how far out, and how it rocks in the saddle.
const ARRIVE_S := 2.3
const ARRIVE_M := 15.0
const SEAT_UP := 0.98
const HERO_TURN := 0.32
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
var camp: TitleView
var _layer: CanvasLayer
var _picture: TextureRect
var _show: Node3D
var _show_environment: Environment
var _clock := 0.0
var _arrive := ARRIVE_S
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
var _look := {"yaw": 0.0, "dist": LOOK_DIST}
var _look_dragging := false
var _look_idle := LOOK_HOLD
var _stick := Vector2.ZERO
var push := 0.0
var _push_tween: Tween
var hero_id := ""
var _hero: Node3D
var _disc: Sprite3D
var _disc_ink: ShaderMaterial
# The launch narrows the lens on the ball, down to this share of the view.
const PUSH_ZOOM := 0.22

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
	stage.name = "TitleYard"
	viewport.add_child(stage)
	camp = TitleView.new()
	stage.add_child(camp)
	camp.setup()
	camera = Camera3D.new()
	camera.name = "TitleCamera"
	camera.fov = camp.fov
	camera.far = 6000.0
	camera.environment = camp.environment
	stage.add_child(camera)
	camera.current = true
	var draws: Node = ctx.root.get("first_draws") if staged else null
	if staged:
		# Draw each addition behind the menu. A disabled viewport would
		# defer every surface until the frame that reveals the full deck.
		_resize()
		if draws == null:
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for row in PILOTS:
		if staged:
			await get_tree().process_frame
		deck_antics.append(_build_shell(row))
	if staged:
		await get_tree().process_frame
	_build_companion()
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
	# The menu stood before the live view did. Its picture has an empty cradle too.
	if staged and not intro_hold and not _reduced_motion():
		_arrive = 0.0
	show_flow(ctx.flow.state_name())


func show_flow(state: String) -> void:
	if state != "title":
		_arrive = ARRIVE_S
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


# The boot card shows this very view with nobody in the cradle. The ball rolls in once it is gone.
func deck_opening() -> bool:
	return _flow_state == "title" and intro_hold and not _deck_skipped and not _reduced_motion() and not looking()


func unseal_deck(_progress: float) -> void:
	if deck_opening():
		_arrive = 0.0


func skip_deck() -> void:
	_deck_skipped = intro_hold
	_arrive = ARRIVE_S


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
			return def != null and root != null and root.has_method("pilot_choosable") and root.pilot_choosable(def)
		id = TitleIntros.pick(TitleIntros.facts_from(profile, flyable))
	intro.reduced_motion = HighdraftFx.preferred
	_seat_deck()
	look_weight = 0.0
	_look_idle = LOOK_HOLD
	_set_show(true)
	if not intro.play(id, viewport.get_texture()):
		_set_show(false)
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
	_set_show(false)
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
	_resize()
	var low := GraphicsPreset.current == "low"
	if intro_playing():
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active and _layer.visible else SubViewport.UPDATE_DISABLED
		return
	if not active or low:
		_seat_deck()
		_reset_liveliness()
	if low:
		_arrive = ARRIVE_S
	set_process(active and not low)
	if not active or not _layer.visible:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if low else SubViewport.UPDATE_ALWAYS


func _resize() -> void:
	var pixels := Vector2i(get_viewport().get_visible_rect().size)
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
		_arrive = minf(ARRIVE_S, _arrive + minf(delta, 1.0 / 30.0))
	var live := not _reduced_motion()
	_clock += delta
	camp.advance(delta, live)
	_step_antics()
	_step_liveliness(delta)
	_step_look(delta)
	_seat_ball()
	_turn_crew()
	frame()
	if companion != null:
		var hover := Vector3(sin(_clock * 0.65) * 0.32, sin(_clock * 1.3) * 0.12, cos(_clock * 0.65) * 0.2) if live else Vector3.ZERO
		companion.position = _ball_rest() + COMPANION_FROM_BALL + hover
		companion.rotation.y = _yaw_to_lens(companion.position) - 0.5 + (sin(_clock * 0.65) * 0.22 if live else 0.0)


# The set the pilots' openings are played on, with a light of its own.
func stage_environment() -> Environment:
	return _show_environment


func _set_show(on: bool) -> void:
	if on and _show == null:
		_build_show()
	if _show != null:
		_show.visible = on
		_disc.visible = false
		_disc.flip_h = false
	camp.visible = not on
	camera.environment = _show_environment if on else camp.environment


# The ball on the cradle, with whoever sits in it.
func cradled() -> Node3D:
	return _hero


func arriving() -> bool:
	return _arrive < ARRIVE_S


func _ball_rest() -> Vector3:
	return camp.cradle().origin + Vector3.UP * SEAT_UP


# Turns a guest at `at` so that whoever sits in it looks at the lens.
func _yaw_to_lens(at: Vector3) -> float:
	var way := camp.lens.origin - at
	return atan2(-way.x, -way.z)


# Rolls the ball home along the cradle's rails, lets it rock in the saddle and stand.
func _seat_ball() -> void:
	if _hero == null:
		return
	var t := 1.0 if _reduced_motion() else _arrive / ARRIVE_S
	var out := 0.0
	if t < 0.62:
		var left := 1.0 - t / 0.62
		out = ARRIVE_M * left * (0.45 + 0.55 * left)
	elif t < 1.0:
		var k := (t - 0.62) / 0.38
		out = -0.17 * sin(k * TAU * 1.5) * pow(1.0 - k, 1.6)
	var way := camp.cradle().basis.z
	_hero.position = camp.way_home(maxf(out, 0.0)) + way * minf(out, 0.0) + Vector3.UP * SEAT_UP
	_hero.rotation.y = _yaw_to_lens(_hero.position) + HERO_TURN + _turn_of(_hero)
	var core := _hero.get_node_or_null("Core") as Node3D
	if core != null:
		core.basis = _hero.basis.inverse() * Basis(Vector3.UP.cross(way).normalized(), out / SEAT_UP) * _hero.basis


# The lens stays where the picture was taken. It may lean a little, turn and zoom, and no more.
func frame() -> void:
	# An opening ends on the menu's own view.
	if intro_playing():
		_set_show(false)
	var drift := Vector3(sin(_clock * 0.21) * 0.06, sin(_clock * 0.28) * 0.02, 0.0)
	if _reduced_motion() or GraphicsPreset.current == "low":
		drift = Vector3.ZERO
	camera.transform = camp.lens.translated_local(drift)
	# On a screen wider than the picture the lens takes in less height, never more width.
	var wide := minf(1.0, camp.aspect / Vector2(viewport.size).aspect())
	var spots := _look_spots()
	var look := smoothstep(0.0, 1.0, look_weight) if push <= 0.0 else 0.0
	var at: Vector3 = spots[clampi(look_target, 0, spots.size() - 1)]
	var close := lerpf(1.0, minf(1.0, float(_look.dist) / at.distance_to(camp.lens.origin)), look)
	var onto := look
	if push > 0.0:
		at = _ball_rest()
		onto = smoothstep(0.0, 1.0, push)
		close = lerpf(1.0, PUSH_ZOOM, push * push)
	if onto > 0.0:
		var facing := camera.basis.slerp(Basis.looking_at(at - camera.position), onto)
		camera.basis = facing.orthonormalized()
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(camp.fov) * 0.5) * close * wide))
	_shade()


# How far the player has turned the ball they look at.
func _turn_of(holder: Node3D) -> float:
	var looked: bool = holder != null and look_weight > 0.0 and _look_holder() == holder
	return float(_look.yaw) * smoothstep(0.0, 1.0, look_weight) if looked else 0.0


func _shade() -> void:
	var middles: Array[Vector3] = []
	for holder in _balls():
		middles.append(holder.position)
	camp.shade(middles)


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
	_arrive = ARRIVE_S
	_seat_ball()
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
		if rm or not active:
			if PilotReactions.driver_of(pilot) != null:
				PilotReactions.reset_driver(pilot)
			rec["morph_driver"] = null
			continue
		var drv = PilotReactions.driver_for(pilot, String(rec.get("class_id", "")))
		rec["morph_driver"] = drv
		if drv != null:
			drv.set_reduced_motion(false)
			if antic_out and not was_antic:
				PilotReactions.drive_reaction(pilot, "big_cheer", String(rec.get("class_id", "")))
			PilotReactions.step_driver(pilot, delta)


func looking() -> bool:
	return _look_dragging or _look_idle < LOOK_HOLD


# The balls in the yard, the cradle's among them.
func _balls() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for row in PILOTS:
		var holder: Node3D = stage.get_node_or_null(String(row.name))
		if holder != null and holder.visible:
			out.append(holder)
	var spare: Node3D = stage.get_node_or_null("HeroShell")
	if spare != null:
		out.append(spare)
	return out


func _look_spots() -> Array:
	return _balls().map(func(holder): return holder.position)


func _look_holder() -> Node3D:
	var balls := _balls()
	return balls[clampi(look_target, 0, balls.size() - 1)] if not balls.is_empty() else null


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
			var gap := camera.unproject_position(stage.to_global(spots[i])).distance_to(at_screen * scale)
			if gap < best:
				best = gap
				look_target = i
	if not looking():
		_look = {"yaw": 0.0, "dist": LOOK_DIST}
	_look_idle = 0.0


func look_drag(rel: Vector2) -> void:
	if not looking():
		look_begin()
	_look.yaw = float(_look.yaw) + rel.x * LOOK_DRAG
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


func _build_show() -> void:
	_show = Node3D.new()
	_show.name = "OpeningLight"
	stage.add_child(_show)
	_show_environment = Environment.new()
	var dawn := WorldLook.grade(WorldLook.TIME_ROWS.dawn)
	var sky := Sky.new()
	sky.sky_material = Palette.time_sky_material(load(Palette.HDRI_SKY))
	for key in dawn:
		sky.sky_material.set(key, dawn[key])
	_show_environment.background_mode = Environment.BG_SKY
	_show_environment.sky = sky
	_show_environment.sky_rotation.y = -1.44
	_show_environment.fog_enabled = true
	_show_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_show_environment.fog_depth_begin = 13.0
	_show_environment.fog_depth_end = 295.0
	_show_environment.fog_density = 0.67
	_show_environment.fog_depth_curve = 0.94
	_show_environment.fog_light_color = Color("bd6754")
	_show_environment.fog_sky_affect = 0.07
	_show_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_show_environment.ambient_light_color = WorldLook.TITLE.ambient
	_show_environment.ambient_light_energy = WorldLook.TITLE.energy
	_show_environment.tonemap_mode = WorldGrade.BASE.tonemap_mode
	_show_environment.tonemap_agx_white = WorldGrade.BASE.tonemap_agx_white
	_show_environment.tonemap_exposure = WorldLook.TITLE.exposure
	_show_environment.tonemap_agx_contrast = WorldLook.TITLE.contrast
	_show_environment.adjustment_enabled = true
	_show_environment.adjustment_saturation = WorldLook.TITLE.saturation
	_show_environment.glow_enabled = GraphicsPreset.PRESETS[GraphicsPreset.current].glow
	_show_environment.glow_intensity = WorldGrade.BASE.glow_intensity
	_show_environment.glow_hdr_threshold = WorldGrade.BASE.glow_hdr_threshold
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = WorldLook.TITLE.sun_rotation
	sun.light_color = WorldLook.TITLE.sun_color
	sun.light_energy = WorldLook.TITLE.sun_energy
	sun.shadow_enabled = GraphicsPreset.current != "low"
	sun.directional_shadow_max_distance = 30.0
	_show.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = WorldLook.TITLE.fill_rotation
	fill.light_color = WorldLook.TITLE.fill_color
	fill.light_energy = WorldLook.TITLE.fill
	_show.add_child(fill)
	_build_sun()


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
			holder.show()
			continue
		holder.visible = _is_home(String(row_pilot.id))
		holder.position = camp.parked(crew) + Vector3.UP * SEAT_UP
		holder.set_meta(&"turn", 0.6 if crew != 1 else -0.7)
		crew += 1
	var hero_key: String = String(PILOT_ALIASES.get(id, id))
	if _hero == null and HeroAssets.SHELLS.has(hero_key):
		if spare == null:
			var def = ClassDef.by_id(hero_key)
			var fallback_color: Color = Color(EXTRA_PILOT_COLORS.get(hero_key, Palette.SAND))
			var antic := _build_shell({"id": hero_key, "name": "HeroShell", "color": def.color if def != null else fallback_color})
			spare = stage.get_node_or_null("HeroShell")
			spare.set_meta(&"pilot", id)
			if antic != null:
				deck_antics.append(antic)
		_hero = spare
	_seat_deck()
	_seat_ball()
	_turn_crew()
	_shade()


# Whoever is not freed yet is not in the yard either.
func _is_home(id: String) -> bool:
	var root = _ctx.root if _ctx != null else null
	return root == null or not root.has_method("pilot_unlocked") or root.pilot_unlocked(ClassDef.by_id(id))


func _turn_crew() -> void:
	for holder in _balls():
		if holder != _hero:
			holder.rotation.y = _yaw_to_lens(holder.position) + float(holder.get_meta(&"turn", 0.0)) + _turn_of(holder)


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
	companion.position = _ball_rest() + COMPANION_FROM_BALL
	companion.rotation.y = _yaw_to_lens(companion.position) - 0.5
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
