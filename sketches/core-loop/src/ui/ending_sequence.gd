extends Control

signal finished

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Palette := preload("res://src/core/palette.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const CompanionBody := preload("res://src/presentation/companion_body.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const QUIET_GUN_PATH := "res://src/presentation/quiet_gun.gd"
const EndingStage := preload("res://src/presentation/ending_stage.gd")
const RescueSite := preload("res://src/world/rescue_site.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")

const WORLD_SECONDS := 12.0
const ESTABLISH_SECONDS := 2.0
const LINE_SECONDS := 5.0
const CREDITS_SECONDS := 18.0
const CREDITS_LINE_SECONDS := 4.5
# Supper stays up by itself after the last credit, with the sign-off under it.
const HOLD_SECONDS := 6.0
const HINT_BAND := 72.0
const CREDITS_WIDTH := 0.4
const SKIP_HINT := [{"say": "Any key skips to the summary"}]
const PRELUDE_HINT := [{"say": "Any key skips to the victory lap"}]
const SUPPER_HINT := [{"say": "Any key goes to the title"}]
const SKIP_GUARD := 0.75
const TOTAL_SECONDS := WORLD_SECONDS * 3.0 + CREDITS_SECONDS + HOLD_SECONDS
const MUSIC_HEAD := "\n\nMusic\n"
const CREDITS := "SCRAPKEEP\n\nCreator and director\nAndrew\n\nMade with\nGodot and Blender\n\nMusic\nACE-Step\n\nAI collaborators\nClaude and Codex\n\nThank you for bringing the crew home."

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
var supper: Node3D
var shell: Node3D
var companion: Node3D
var _scene: Node3D
var _environment: Environment
var _sun: DirectionalLight3D
var _sky: ProceduralSkyMaterial
var _world_label: Label
var _copy: Label
var _credits: Label
var _credits_clip: Control
var _hint_band: ColorRect
var skip_hint
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _credits_back: ColorRect
var _credits_band: ColorRect
var _cut: ColorRect
var quiet_gun: Node3D
var cannon_answered := false
var cannon_answer_at := -1.0
var lap := {}
var prelude := false
var _opened_at := 0.0
var _credits_source := CREDITS
var _credits_pages: PackedStringArray = PackedStringArray()


func start(game_ref, lap_stats := {}, prelude_only := false) -> void:
	game = game_ref
	lap = lap_stats
	prelude = prelude_only
	name = "EndingSequence"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var began := Time.get_ticks_usec()
	_order = _world_order()
	_build_view()
	_build_crew()
	if lap.is_empty():
		_build_worlds()
	if not prelude:
		supper = _build_picture("supper")
	if prelude:
		skip_hint.setup(PRELUDE_HINT)
	elif not lap.is_empty():
		skip_hint.setup(SUPPER_HINT)
	prepare_usec = Time.get_ticks_usec() - began
	active = true
	_credits_source = credits_text(lap)
	_credits_pages = _build_credits_pages(_credits_source)
	_credits.text = _credits_source
	if not lap.is_empty():
		elapsed = WORLD_SECONDS * 3.0
		_opened_at = elapsed
	advance(0.0)
	var audio = game.audio()
	if audio != null:
		audio._flush_flow()
		audio.engine.menu_theme("summary", true)


func _build_view() -> void:
	viewport = SubViewport.new()
	viewport.name = "EndingView"
	viewport.own_world_3d = true
	viewport.size = Vector2i(get_viewport_rect().size)
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if visible else SubViewport.UPDATE_DISABLED
	viewport.gui_disable_input = true
	add_child(viewport)
	var view := TextureRect.new()
	view.texture = viewport.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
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
	_environment.fog_enabled = true
	_environment.fog_density = 0.0016
	_environment.fog_sky_affect = 0.0
	env.environment = _environment
	_scene.add_child(env)
	_sun = DirectionalLight3D.new()
	_sun.name = "EndingSun"
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 90.0
	_scene.add_child(_sun)
	var works: Dictionary = UiTokens.HANDS[UiTokens.Hand.OLD_WORKS]
	_bar_top = _backing(0.0, 0.14, works.fill)
	_dress_ceramic_rail(_bar_top, false)
	_bar_bottom = _backing(0.73, 1.0, works.fill)
	_dress_ceramic_rail(_bar_bottom, true)
	_world_label = _label(UiTokens.LABEL, works.ink)
	_world_label.add_theme_font_override("font", UiFonts.face(UiTokens.Hand.OLD_WORKS, true))
	_world_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_world_label.anchor_bottom = 0.135
	_world_label.offset_top = 0.0
	_world_label.offset_bottom = 0.0
	_world_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_world_label.text = String(Worlds.ENDING.title)
	var top_plaque := PanelContainer.new()
	top_plaque.name = "OldWorksTopPlaque"
	top_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_plaque.anchor_left = 0.5
	top_plaque.anchor_right = 0.5
	top_plaque.anchor_top = 0.1
	top_plaque.anchor_bottom = 0.88
	top_plaque.offset_left = -280.0
	top_plaque.offset_right = 280.0
	top_plaque.offset_top = 0.0
	top_plaque.offset_bottom = 0.0
	PageShell.dress_hand_panel(top_plaque, UiTokens.Hand.OLD_WORKS, UiTokens.GAP_XL, UiTokens.GAP_XS)
	_bar_top.add_child(top_plaque)
	_world_label.visibility_changed.connect(func(): top_plaque.visible = _world_label.visible)
	_copy = _label(UiTokens.LABEL, works.ink)
	_copy.add_theme_font_override("font", UiFonts.face(UiTokens.Hand.OLD_WORKS))
	_copy.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_copy.offset_left = 60.0
	_copy.offset_right = -60.0
	_copy.offset_top = -205.0
	_copy.offset_bottom = -65.0
	_copy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credits_back = _backing(0.0, 1.0, Color(works.fill, 0.55))
	_credits_back.anchor_right = CREDITS_WIDTH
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
	_credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credits_band = _backing(0.73, 1.0, works.fill)
	_dress_ceramic_rail(_credits_band, true)
	_credits_band.visible = false
	_hint_band = ColorRect.new()
	_hint_band.name = "HintBand"
	_hint_band.color = works.fill
	_hint_band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_band.offset_top = -HINT_BAND
	_hint_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint_band)
	skip_hint = CreditsHint.new()
	skip_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	skip_hint.offset_top = -HINT_BAND
	skip_hint.offset_bottom = 0.0
	skip_hint.setup(SKIP_HINT)
	add_child(skip_hint)
	move_child(_credits_band, -1)
	move_child(_copy, -1)
	move_child(_hint_band, -1)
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
	var block := "Victory lap\nTop speed %d m/s · Best air %.1f s · Rim laps %d" % [int(stats.get("top_speed", 0.0)),
		float(stats.get("best_air", 0.0)), int(stats.get("rim_laps", 0))]
	var thanks := text.rfind("\n\n")
	return text.substr(0, thanks) + "\n\n" + block + text.substr(thanks)


func letterbox_bars() -> Array:
	return [_bar_top, _bar_bottom, _credits_band]


func hint_band_rect() -> Rect2:
	return _hint_band.get_global_rect()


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


func _dress_ceramic_rail(bar: ColorRect, top_edge: bool) -> void:
	var works: Dictionary = UiTokens.HANDS[UiTokens.Hand.OLD_WORKS]
	bar.draw.connect(func():
		var w := bar.size.x
		var h := bar.size.y
		if w < 16.0 or h < 8.0:
			return
		var y := 2.0 if top_edge else h - 3.0
		var seam_y := 6.0 if top_edge else h - 7.0
		var dir := 1.0 if top_edge else -1.0
		bar.draw_line(Vector2(0.0, y), Vector2(w, y), works.edge, 3.0)
		var span := minf(w * 0.42, 640.0)
		var x0 := (w - span) * 0.5
		var x1 := (w + span) * 0.5
		var notch := 14.0
		var pts := PackedVector2Array([
			Vector2(x0, seam_y),
			Vector2(w * 0.5 - notch, seam_y),
			Vector2(w * 0.5 - notch + 5.0, seam_y + 5.0 * dir),
			Vector2(w * 0.5 + notch - 5.0, seam_y + 5.0 * dir),
			Vector2(w * 0.5 + notch, seam_y),
			Vector2(x1, seam_y),
		])
		bar.draw_polyline(pts, Color(works.seam, 0.88), 2.0, true))


func _runner() -> String:
	return String(game.run.class_def.id) if game.run.class_def != null else "pylon_engineer"


# The pilots this run got out of a cage, from the run's own record.
func _freed_pilots() -> Array[String]:
	var freed: Array[String] = []
	for quest in game.run.freed():
		var pilot := String(RescueSite.PILOT_QUESTS.get(quest, ""))
		if pilot != "":
			freed.append(pilot)
	return freed


func _build_picture(key) -> Node3D:
	var picture := EndingStage.new()
	_scene.add_child(picture)
	picture.build(key, _freed_pilots(), _runner(), shell, Tuning.RADIUS)
	picture.visible = false
	return picture


func _build_worlds() -> void:
	for row in Worlds.ROWS:
		worlds.append(_build_picture(int(row.id)))


func _snapshot(source: Node, parent: Node3D, root := false) -> void:
	if source is Node3D and not root and not source.visible:
		return
	var view: Node3D
	if source is MeshInstance3D:
		var mesh := MeshInstance3D.new()
		mesh.mesh = source.mesh
		mesh.skin = source.skin
		mesh.skeleton = source.skeleton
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
	companion.position = shell.position + Vector3(-2.6, -0.2, 1.4)


func _advance_supper(at: float) -> void:
	if supper == null:
		return
	if not supper.visible:
		_enter_supper()
	phase = "credits" if at < CREDITS_SECONDS else "supper"
	var rolling := phase == "credits"
	_credits_back.visible = rolling
	_credits_clip.visible = rolling
	_credits_band.visible = true
	_world_label.visible = false
	_set_credits_copy(at)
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


func _set_credits_copy(credits_at: float) -> void:
	var close: Array = Worlds.ENDING.close
	var slot := int(credits_at / CREDITS_LINE_SECONDS)
	_copy.visible = true
	_copy.text = String(close[slot]) if slot < close.size() else String(Worlds.ENDING.sign)
	if UiTokens.reduced_motion:
		_copy.modulate.a = 1.0
	else:
		_copy.modulate.a = clampf(fmod(credits_at, CREDITS_LINE_SECONDS) / 0.4, 0.0, 1.0) if slot < close.size() else 1.0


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
	_light(supper.row["light"])
	if quiet_gun != null:
		quiet_gun.visible = false
	# The runner is at the table, so the ball waiting behind them is empty.
	var pod := shell.get_node_or_null("Pod") as Node3D
	if pod != null:
		pod.visible = false


func _light(light: Dictionary) -> void:
	_sky.sky_top_color = light.top
	_sky.sky_horizon_color = light.horizon
	_sky.ground_horizon_color = light.horizon
	_sky.ground_bottom_color = (light.horizon as Color).darkened(0.45)
	_environment.ambient_light_color = light.ambient
	_environment.ambient_light_energy = light.ambient_energy
	_environment.fog_light_color = light.fog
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


func cancel() -> void:
	active = false
	visible = false
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
