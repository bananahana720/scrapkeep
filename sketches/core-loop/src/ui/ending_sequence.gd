extends Control

signal finished

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Palette := preload("res://src/core/palette.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const CompanionBody := preload("res://src/presentation/companion_body.gd")
const Spring := preload("res://src/core/spring.gd")
# It hangs back by a fifth of a second and never by more than this many metres.
const FOLLOW_SPRING := 100.0
const FOLLOW_DAMP := 20.0
const FOLLOW_MAX := 1.2
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const QUIET_GUN_PATH := "res://src/presentation/quiet_gun.gd"
const EndingStage := preload("res://src/presentation/ending_stage.gd")
const RescueSite := preload("res://src/world/rescue_site.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const StepList := preload("res://src/core/step_list.gd")

const WORLD_SECONDS := 12.0
const ESTABLISH_SECONDS := 2.0
const LINE_SECONDS := 5.0
const CREDITS_SECONDS := 18.0
const CREDITS_LINE_SECONDS := 4.5
# Supper stays up by itself after the last credit, with the sign-off under it.
const HOLD_SECONDS := 6.0
const HINT_BAND := 56.0
# Two lines of the picture's words, above the hint. The credits roll stops short of it.
const COPY_HEIGHT := 110.0
const SHADE_FROM := 0.68
const CREDITS_WIDTH := 0.34
const CREDITS_MARGIN := 24.0
const SKIP_HINT := [{"say": "Any key skips to the summary"}]
const PRELUDE_HINT := [{"say": "Any key skips to the victory lap"}]
const SUPPER_HINT := [{"say": "Any key goes to the title"}]
const SKIP_GUARD := 0.75
const TOTAL_SECONDS := WORLD_SECONDS * 3.0 + CREDITS_SECONDS + HOLD_SECONDS
const MUSIC_HEAD := "\n\nMusic\n"
const CREDITS := "SCRAPKEEP\n\nCreator and director\nAndrew\n\nMade with\nGodot and Blender\n\nMusic\nACE-Step\n\nAI collaborators\nClaude and Codex\n\nThank you for bringing\nthe crew home."

var active := false
var elapsed := 0.0
var phase := "flyover"
var world_index := -1
# Which world each of the three pictures shows, in turn.
var _order: Array[int] = [0, 1, 2]
var prepare_usec := 0
var game
var viewport: SubViewport
var camera: Camera3D
var worlds: Array[Node3D] = []
# What is still to be built of the three pictures, null before anyone asked for them.
var _setting: StepList
# Pieces that start() still had to build, for tests.
var built_late := 0
var supper: Node3D
var shell: Node3D
var companion: Node3D
var _follow_goal := Vector3.ZERO
var _follow_speed := Vector3.ZERO
var _followed_at := 0.0
var _new_picture := true
var _scene: Node3D
var _environment: Environment
var _sun: DirectionalLight3D
var _sky: ProceduralSkyMaterial
var _world_label: Label
var _copy: Label
var _credits: Label
var _credits_clip: Control
var skip_hint
var _picture: TextureRect
var _shade: TextureRect
var _credits_back: TextureRect
var _cut: ColorRect
var quiet_gun: Node3D
var cannon_answered := false
var cannon_answer_at := -1.0
var lap := {}
var prelude := false
# Who ran and who is home, for the pictures.
var runner_id := ""
var pilots_home: Array[String] = []
var _opened_at := 0.0
var _credits_source := CREDITS
var _credits_pages: PackedStringArray = PackedStringArray()


# The three pictures ahead of the win, out of sight and asleep until start(). Call set_out_step() until it is true.
func set_out(game_ref) -> void:
	game = game_ref
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	var told := company(game)
	runner_id = String(told.runner)
	pilots_home.assign(told.home)
	_build_stage()
	_set_worlds([(load(QUIET_GUN_PATH) as Script).shapes])


func set_out_step() -> bool:
	_setting.step()
	return _setting.is_done()


# How much of it is still to do.
func pieces_left() -> int:
	return _setting.left() if _setting != null else 0


func pieces_done() -> int:
	return _setting.done if _setting != null else 0


# `owed` is what a run that was left kept for its supper (company()); it replaces the run in hand.
func start(game_ref, lap_stats := {}, prelude_only := false, owed := {}) -> void:
	game = game_ref
	lap = lap_stats
	prelude = prelude_only
	name = "EndingSequence"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var began := Time.get_ticks_usec()
	_order = _world_order()
	var told: Dictionary = owed if owed.has("runner") else company(game)
	# After the ride only the supper is left, whether or not the ride's numbers were kept. So it is where a world's
	# end has nothing to tell.
	var after_ride := not lap.is_empty() or not owed.is_empty() or Worlds.ends_untold(game.ctx.stages.world_of(game.run.stage))
	if _setting != null:
		visible = true
		if after_ride or runner_id != String(told.runner) or pilots_home != told.home:
			_drop_worlds()
	runner_id = String(told.runner)
	pilots_home.assign(told.home)
	if viewport == null:
		_build_stage()
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if visible else SubViewport.UPDATE_DISABLED
	_build_view()
	_build_crew()
	if not after_ride:
		_build_worlds()
	if not prelude:
		supper = _build_picture("supper")
	if prelude:
		skip_hint.setup(PRELUDE_HINT)
	elif after_ride:
		skip_hint.setup(SUPPER_HINT)
	prepare_usec = Time.get_ticks_usec() - began
	active = true
	EnemyModelKit.hold_silhouette(true)
	_credits_source = credits_text(lap)
	_credits_pages = _build_credits_pages(_credits_source)
	_credits.text = _credits_source
	if after_ride:
		elapsed = WORLD_SECONDS * 3.0
		_opened_at = elapsed
	advance(0.0)
	var audio = game.audio()
	if audio != null:
		audio._flush_flow()
		audio.engine.menu_theme("summary", true)


# Where the pictures stand: a world of their own with its camera, sky and sun.
func _build_stage() -> void:
	viewport = SubViewport.new()
	viewport.name = "EndingView"
	viewport.own_world_3d = true
	viewport.size = Vector2i(get_viewport_rect().size)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.gui_disable_input = true
	# The engine makes pipelines ahead of their first draw for the project's smoothing only. With any other, each is made
	# while the picture waits for it: 7 s at a player's first win.
	viewport.msaa_3d = ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")
	add_child(viewport)
	_scene = Node3D.new()
	# The camera and everything in the picture move by the drawn frame, not by the physics tick.
	_scene.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(_scene)
	camera = Camera3D.new()
	camera.fov = 48.0
	camera.far = 1500.0
	_scene.add_child(camera)
	camera.make_current()
	var env := WorldEnvironment.new()
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = Sky.new()
	_sky = ProceduralSkyMaterial.new()
	_sky.sun_angle_max = 0.0
	_environment.sky.sky_material = _sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.5
	_environment.ssao_enabled = true
	_environment.ssao_radius = 1.2
	_environment.ssao_intensity = 2.2
	_environment.fog_enabled = true
	_environment.fog_sky_affect = 0.0
	env.environment = _environment
	_scene.add_child(env)
	_sun = DirectionalLight3D.new()
	_sun.name = "EndingSun"
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 90.0
	_scene.add_child(_sun)


func _build_view() -> void:
	_picture = TextureRect.new()
	_picture.texture = viewport.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	var works: Dictionary = UiTokens.HANDS[UiTokens.Hand.OLD_WORKS]
	# The picture has the whole screen; only a soft fade lies under the words.
	_shade = _fade_to_dark(SHADE_FROM, works.fill)
	_world_label = _caption_label(UiTokens.LABEL, works.ink)
	_world_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_world_label.offset_top = UiTokens.GAP_XL
	_world_label.offset_bottom = UiTokens.GAP_XL + UiTokens.LABEL * 3
	_world_label.text = String(Worlds.ENDING.title)
	_copy = _caption_label(UiTokens.HEADING, works.ink)
	_copy.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_copy.offset_left = 120.0
	_copy.offset_right = -120.0
	_copy.offset_top = -HINT_BAND - COPY_HEIGHT
	_copy.offset_bottom = -HINT_BAND
	_copy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credits_back = _side_fade(Color(works.fill, 0.55))
	_credits_back.visible = false
	_credits_clip = Control.new()
	_credits_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_credits_clip.offset_bottom = -HINT_BAND
	# The roll keeps to the left so it never covers the people at the table.
	_credits_clip.anchor_right = CREDITS_WIDTH
	_credits_clip.clip_contents = true
	_credits_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_credits_clip.visible = false
	add_child(_credits_clip)
	_credits = _label(UiTokens.HEADING, works.ink)
	_credits.add_theme_font_override("font", UiFonts.face(UiTokens.Hand.OLD_WORKS, true))
	remove_child(_credits)
	_credits_clip.add_child(_credits)
	_credits.text = CREDITS
	_credits.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_credits.offset_left = CREDITS_MARGIN
	_credits.offset_right = -CREDITS_MARGIN
	_credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skip_hint = CreditsHint.new()
	skip_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	skip_hint.offset_top = -HINT_BAND
	skip_hint.offset_bottom = 0.0
	skip_hint.setup(SKIP_HINT)
	add_child(skip_hint)
	move_child(_copy, -1)
	move_child(skip_hint, -1)
	_cut = _backing(0.0, 1.0, Color(Palette.CHARCOAL, 0.0))


static func credits_text(stats := {}) -> String:
	return compose_credits(stats, MusicCredit.roll_lines())


# The credits with one line per music tool whose credit a shipped pack asks for, set under the
# Music heading, and the victory-lap block when the lap ran.
static func compose_credits(stats: Dictionary, music: PackedStringArray) -> String:
	var text := CREDITS
	if not music.is_empty():
		var at := text.find("\n\n", text.find(MUSIC_HEAD) + MUSIC_HEAD.length())
		text = text.substr(0, at) + "\n" + "\n".join(music) + text.substr(at)
	if stats.is_empty():
		return text
	var block := "Victory lap\nTop speed %d m/s\nBest air %.1f s\nRim laps %d" % [int(stats.get("top_speed", 0.0)),
		float(stats.get("best_air", 0.0)), int(stats.get("rim_laps", 0))]
	var thanks := text.rfind("\n\n")
	return text.substr(0, thanks) + "\n\n" + block + text.substr(thanks)


# The strip the skip hint sits in; nothing else is written there.
func hint_band_rect() -> Rect2:
	return skip_hint.get_global_rect()


# Where the words go: the lower part, on the fade.
func picture_rect() -> Rect2:
	return _picture.get_global_rect()


func shade_rect() -> Rect2:
	return _shade.get_global_rect()


func words_font_size() -> int:
	return _copy.get_theme_font_size("font_size")


# The line under the picture as the player sees it, empty when none stands there.
func words_shown() -> String:
	return _copy.text if _copy.visible else ""


func words_rect() -> Rect2:
	return _copy.get_global_rect()


func credits_rect() -> Rect2:
	return _credits.get_global_rect().intersection(_credits_clip.get_global_rect())


func _label(size_px: int, color: Color) -> Label:
	var label := UiDraw.label(size_px, color)
	add_child(label)
	return label


func _backing(top: float, bottom: float, color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.anchor_top = top
	rect.anchor_bottom = bottom
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


# Clear at the top of its span, dark enough at the foot for pale words to read on any picture.
func _fade_to_dark(from: float, colour: Color) -> TextureRect:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray([Color(colour, 0.0), Color(colour, 0.62), Color(colour, 0.9)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	texture.width = 4
	texture.height = 256
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.anchor_top = from
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	return shade


# Behind the roll, with no edge through the picture: full strength under the words, then gone over a
# third of their width.
func _side_fade(colour: Color) -> TextureRect:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.75, 1.0])
	ramp.colors = PackedColorArray([colour, colour, Color(colour, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 0.0)
	texture.width = 256
	texture.height = 4
	var back := TextureRect.new()
	back.texture = texture
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_SCALE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.anchor_right = CREDITS_WIDTH * 4.0 / 3.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	return back


# Words laid straight on a picture carry their own outline.
func _caption_label(size_px: int, color: Color) -> Label:
	var label := _label(size_px, color)
	label.add_theme_font_override("font", UiFonts.face(UiTokens.Hand.OLD_WORKS, true))
	label.add_theme_color_override("font_outline_color", Palette.CHARCOAL)
	label.add_theme_constant_override("outline_size", 6)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


static func _runner(of_game) -> String:
	return String(of_game.run.class_def.id) if of_game.run.class_def != null else "pylon_engineer"


# The pilots this run got out of a cage. A save from before runs recorded that shows who the Camp has.
static func home_pilots(of_game) -> Array[String]:
	var home: Array[String] = []
	if not of_game.run.records_freed():
		for pilot in RescueSite.PILOT_QUESTS.values():
			if String(pilot) != _runner(of_game) and of_game.ctx.profile.has_pilot(String(pilot)):
				home.append(String(pilot))
		return home
	for quest in of_game.run.freed():
		var pilot := String(RescueSite.PILOT_QUESTS.get(quest, ""))
		if pilot != "":
			home.append(pilot)
	return home


static func company(of_game) -> Dictionary:
	return {"runner": _runner(of_game), "home": home_pilots(of_game)}


func _build_picture(key) -> Node3D:
	var picture := EndingStage.new()
	_scene.add_child(picture)
	var prof: Object = game.ctx.profile if game != null and game.ctx != null else null
	var all_home: bool = prof != null and bool(prof.call("is_seen", "all_home"))
	picture.build(key, pilots_home, runner_id, shell, Tuning.RADIUS, all_home)
	picture.visible = false
	return picture


func _build_worlds() -> void:
	if _setting == null:
		_set_worlds()
	built_late = _setting.left()
	_setting.finish()
	for picture in worlds:
		# Behind the crew, where a picture built after them stands.
		_scene.move_child(picture, -1)
		picture.board(shell, Tuning.RADIUS)


# Hidden from the start: a picture that is seen takes the card's scans, and the park may still be using them.
func _set_worlds(first: Array[Callable] = []) -> void:
	var pieces: Array[Callable] = first
	for row in Worlds.ROWS:
		var picture := EndingStage.new()
		picture.visible = false
		_scene.add_child(picture)
		worlds.append(picture)
		pieces.append(picture.setting.bind(int(row.id), pilots_home.duplicate(), runner_id))
	_setting = StepList.new(pieces)


func _drop_worlds() -> void:
	for picture in worlds:
		picture.free()
	worlds.clear()
	_setting = null


func _snapshot(source: Node, parent: Node3D, root := false) -> void:
	if source is Node3D and not root and not source.visible:
		return
	var view: Node3D
	if source is MeshInstance3D:
		var mesh := MeshInstance3D.new()
		mesh.mesh = source.mesh
		mesh.skin = source.skin
		mesh.skeleton = source.skeleton
		mesh.lod_bias = (source as MeshInstance3D).lod_bias
		if mesh.mesh != null:
			for i in mini(mesh.mesh.get_surface_count(), source.get_surface_override_material_count()):
				var material: Material = source.get_surface_override_material(i)
				if material != null:
					mesh.set_surface_override_material(i, material)
		view = mesh
	elif source is MultiMeshInstance3D:
		var multi := MultiMeshInstance3D.new()
		multi.multimesh = source.multimesh
		view = multi
	elif source is Skeleton3D:
		var skeleton := Skeleton3D.new()
		for i in source.get_bone_count():
			skeleton.add_bone(source.get_bone_name(i))
			skeleton.set_bone_parent(i, source.get_bone_parent(i))
			skeleton.set_bone_rest(i, source.get_bone_rest(i))
			skeleton.set_bone_pose_position(i, source.get_bone_pose_position(i))
			skeleton.set_bone_pose_rotation(i, source.get_bone_pose_rotation(i))
			skeleton.set_bone_pose_scale(i, source.get_bone_pose_scale(i))
		view = skeleton
	else:
		view = Node3D.new()
	view.name = source.name
	if source is Node3D and not root:
		view.transform = source.transform
	if view is GeometryInstance3D:
		view.layers = source.layers
		view.material_override = source.material_override
		view.material_overlay = source.material_overlay
		view.cast_shadow = source.cast_shadow
	parent.add_child(view)
	for child in source.get_children():
		_snapshot(child, view)


func _build_crew() -> void:
	if game.run.class_def == null or game.run.class_def.id != "remembered_cannon":
		var quiet_gun_script := load(QUIET_GUN_PATH) as Script
		if quiet_gun_script != null:
			quiet_gun = quiet_gun_script.call("make", "")
			_scene.add_child(quiet_gun)
			quiet_gun.ending_ready()
			quiet_gun.visible = false
	shell = Node3D.new()
	shell.name = "PilotShell"
	_scene.add_child(shell)
	# The ball turns as it rolls; whoever rides it stays upright.
	var roll := Node3D.new()
	roll.name = "Roll"
	shell.add_child(roll)
	_snapshot(game.player.juice_node(), roll, true)
	if game.player.has_method("pod_mount"):
		var pod := Node3D.new()
		pod.name = "Pod"
		shell.add_child(pod)
		_snapshot(game.player.pod_mount(), pod, true)
	companion = Node3D.new()
	companion.name = "SPIL9"
	_scene.add_child(companion)
	var body = game.presentation.get_node_or_null("CompanionBody")
	if body != null and body.visible:
		_snapshot(body, companion, true)
	else:
		var path := CompanionBody.model_path(["ram_prow", "escape_rail"])
		var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
		if packed != null:
			var model := packed.instantiate()
			CompanionBody.dress_model(model)
			_snapshot(model, companion, true)
			model.free()
		else:
			push_warning("ending_sequence: SPIL-9 model missing; keeping the plain hull")
			var builder := CompanionBody.new()
			var fallback := builder._fallback()
			companion.add_child(fallback)
			builder.free()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if not active:
		return
	elapsed = minf(TOTAL_SECONDS, elapsed + maxf(0.0, delta))
	if elapsed >= TOTAL_SECONDS or (prelude and elapsed >= WORLD_SECONDS * 3.0):
		skip()
		return
	viewport.size = Vector2i(get_viewport_rect().size)
	if elapsed >= WORLD_SECONDS * 3.0:
		_advance_supper(elapsed - WORLD_SECONDS * 3.0)
		return
	var index: int = _order[mini(2, int(elapsed / WORLD_SECONDS))]
	if index != world_index:
		_enter_world(index)
	var local := fmod(elapsed, WORLD_SECONDS)
	if world_index == 2 and local >= 8.0 and not cannon_answered:
		cannon_answered = true
		cannon_answer_at = local
		var audio = game.audio()
		if audio != null:
			audio.cannon_motif("ending_cannon", true)
	phase = "flyover" if local < ESTABLISH_SECONDS else "copy"
	var lines: Array = Worlds.ENDING.log[int(Worlds.ROWS[world_index].id)]
	var line := mini(int(maxf(0.0, local - ESTABLISH_SECONDS) / LINE_SECONDS), lines.size() - 1)
	_copy.text = "" if phase == "flyover" else String(lines[line])
	_copy.modulate.a = 1.0 if UiTokens.reduced_motion else clampf(fmod(maxf(0.0, local - ESTABLISH_SECONDS), LINE_SECONDS) / 0.4, 0.0, 1.0)
	var about: Array = Worlds.ENDING.log_to[int(Worlds.ROWS[world_index].id)]
	worlds[world_index].heed("" if phase == "flyover" else String(about[line]))
	_frame(worlds[world_index], local, local / WORLD_SECONDS)
	if UiTokens.reduced_motion:
		_cut.color.a = 0.0
	else:
		_cut.color.a = clampf(maxf(1.0 - local / 0.5, (local - WORLD_SECONDS + 0.5) / 0.5), 0.0, 1.0)


# The camera eases in on its picture while the ball rolls through it. Reduced motion holds the
# camera still; the ball and the machines still move.
func _frame(picture: Node3D, t: float, p: float) -> void:
	var move := 0.0 if UiTokens.reduced_motion else smoothstep(0.0, 1.0, clampf(p, 0.0, 1.0))
	camera.position = picture.camera_from.lerp(picture.camera_to, move)
	camera.look_at(picture.camera_look)
	camera.fov = picture.fov
	picture.advance(t, clampf(p, 0.0, 1.0))
	follow(shell.position + Vector3(-2.6, -0.2, 1.4))


# It comes after the ball and swings in beside it. A new picture, a jump in time or reduced motion puts it there.
func follow(goal: Vector3) -> void:
	var late := elapsed - _followed_at
	_followed_at = elapsed
	if _new_picture or late < 0.0 or late > 0.25 or UiTokens.reduced_motion:
		companion.position = goal
		_follow_speed = Vector3.ZERO
		_follow_goal = goal
		_new_picture = false
		return
	if late == 0.0:
		return
	var goes := (goal - _follow_goal) / late
	var swing := Spring.over(FOLLOW_SPRING, FOLLOW_DAMP, late)
	var behind := companion.position - _follow_goal
	# The goal runs on at an even speed through the tick, so the spring hangs behind it by the same at every frame rate.
	var hang := -goes * FOLLOW_DAMP / FOLLOW_SPRING
	var off := behind - hang
	var speed := _follow_speed - goes
	companion.position = goal + (hang + off * swing.x + speed * swing.y).limit_length(FOLLOW_MAX)
	_follow_speed = off * swing.z + speed * swing.w + goes
	_follow_goal = goal


func _advance_supper(at: float) -> void:
	if supper == null:
		return
	if not supper.visible:
		_enter_supper()
	phase = "credits" if at < CREDITS_SECONDS else "supper"
	var rolling := phase == "credits"
	_credits_back.visible = rolling
	_credits_clip.visible = rolling
	_world_label.visible = false
	supper.heed(Worlds.ending_close_to(pilots_home, int(at / CREDITS_LINE_SECONDS)))
	if rolling:
		_roll_credits(clampf(at / CREDITS_SECONDS, 0.0, 1.0))
	_cut.color.a = 0.0 if UiTokens.reduced_motion else clampf(1.0 - at / 0.8, 0.0, 1.0)
	_frame(supper, at, at / (CREDITS_SECONDS + HOLD_SECONDS))


func _roll_credits(p: float) -> void:
	var view_h := get_viewport_rect().size.y
	var height := view_h - HINT_BAND
	if UiTokens.reduced_motion:
		var page_count := maxi(1, _credits_pages.size())
		var page_idx := mini(page_count - 1, int(p * float(page_count)))
		var page_text := _credits_pages[page_idx] if not _credits_pages.is_empty() else _credits_source
		if _credits.text != page_text:
			_credits.text = page_text
		var safe_h := minf(height, view_h * 0.73)
		_credits.position.y = maxf(28.0, (safe_h - _credits.get_minimum_size().y) * 0.5)
	else:
		if _credits.text != _credits_source:
			_credits.text = _credits_source
		_credits.position.y = lerpf(height, -_credits.get_minimum_size().y, p)


static func _build_credits_pages(source: String) -> PackedStringArray:
	var blocks := source.split("\n\n", false)
	var pages := PackedStringArray()
	var i := 0
	while i < blocks.size():
		if i + 1 < blocks.size():
			pages.append("%s\n\n%s" % [blocks[i], blocks[i + 1]])
		else:
			pages.append(blocks[i])
		i += 2
	return pages


# A run through the parks that ended in the Highdraft tells it from there down.
func _world_order() -> Array[int]:
	if game == null or game.ctx == null or game.ctx.stages == null or game.run == null:
		return [0, 1, 2]
	var first_map := String(game.ctx.stages.of(1).get("map", ""))
	if first_map.begins_with("park_") and game.ctx.stages.world_of(int(game.run.stage)) == 3:
		return [2, 1, 0]
	return [0, 1, 2]


func _enter_world(index: int) -> void:
	world_index = index
	_new_picture = true
	for i in worlds.size():
		worlds[i].visible = i == index
	_light(worlds[index].row["light"])
	if quiet_gun != null:
		quiet_gun.visible = index == 2
		quiet_gun.position = Vector3(-5.4, 1.4, 14.0)
	_world_label.text = "%s\n%s" % [Worlds.ENDING.title, Worlds.ROWS[index].name]


func _enter_supper() -> void:
	for picture in worlds:
		picture.visible = false
	supper.visible = true
	# Nothing is said under the supper.
	_copy.visible = false
	_light(supper.row["light"])
	if quiet_gun != null:
		quiet_gun.visible = false
	# The runner is at the table, so neither the ball nor SPIL-9 is in this picture.
	shell.visible = false
	companion.visible = false


func _light(light: Dictionary) -> void:
	_sky.sky_top_color = light.top
	_sky.sky_horizon_color = light.horizon
	_sky.ground_horizon_color = light.horizon
	_sky.ground_bottom_color = (light.horizon as Color).darkened(0.45)
	_environment.ambient_light_color = light.ambient
	_environment.ambient_light_energy = light.ambient_energy
	_environment.fog_light_color = light.fog
	_environment.fog_density = light.haze
	_sun.light_color = light.sun
	_sun.light_energy = light.sun_energy
	_sun.rotation_degrees = light.sun_rotation


func handle(event: InputEvent) -> void:
	if elapsed - _opened_at < SKIP_GUARD:
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or ((event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventAction) and event.pressed)
	if pressed:
		skip()


func skip() -> void:
	if not active:
		return
	cancel()
	finished.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active and visible else SubViewport.UPDATE_DISABLED


func _exit_tree() -> void:
	if active:
		EnemyModelKit.hold_silhouette(false)


func cancel() -> void:
	_exit_tree()
	active = false
	visible = false
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
