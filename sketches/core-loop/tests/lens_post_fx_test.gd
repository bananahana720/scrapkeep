extends SceneTree

const Game := preload("res://src/game.gd")
const LensPostFX := preload("res://src/presentation/lens_post_fx.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const SettingRow := preload("res://src/ui/setting_row.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const T := preload("res://tests/support/t.gd")

# Camera & lens post-processing contract:
#   - LensPostFX renders strictly below HUD / PauseMenu / Screens (layer < 0) with full-rect
#     Control.MOUSE_FILTER_IGNORE so input and P3 HUD legibility are untouched.
#   - All 5 modes load and apply cleanly; unknown mode is rejected; "clean" hides/bypasses overlay.
#   - Low preset hides default "standard" polish while honoring explicit stylized modes.
#   - MotionPrefs.reduced_motion freezes grain/drift clock and zeroes speed/impact impulses;
#     FlashGuard.on caps impact pulse spike (<= 30%) and cadence (<= 3 Hz).
#   - Clock stepping is deterministic across 60 / 90 / 120 Hz.
#   - SettingsStore legacy JSON without "camera_look" defaults to "standard" and round-trips all 5 modes;
#     SettingsPages Display row cycles cleanly without colons and drives the live LensPostFX.
#   - Planted-fault checks prove wrong layer ordering or uncapped flash pulse is caught.

const EXPECTED_MODES := ["standard", "clean", "dreamscape", "field_tape", "film_16mm"]
const EXPECTED_LABELS := ["Standard", "Clean", "Dreamscape", "Field tape", "16mm film"]
const GRADE_KEYS := [
	"tonemap_mode", "tonemap_exposure", "tonemap_agx_white", "tonemap_agx_contrast",
	"adjustment_enabled", "adjustment_brightness", "adjustment_contrast", "adjustment_saturation",
	"glow_enabled", "glow_intensity", "glow_hdr_threshold",
]

var _t := T.new("lens_post_fx_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _is_layer_below_hud(lens_layer: int, hud_layer: int) -> bool:
	return lens_layer < 0 and lens_layer < hud_layer


func _is_flash_pulse_capped(impulse: float) -> bool:
	return impulse <= FlashGuard.SPIKE_SHARE + 0.0001


func _texts(node: Node, found: Array = []) -> Array:
	if node is CanvasItem and not node.visible:
		return found
	if node is Label:
		found.append(node.text)
	elif node is BaseButton and "text" in node:
		found.append(node.text)
	if node.has_method("drawn_words"):
		found.append_array(Array(node.drawn_words()))
	for child in node.get_children():
		_texts(child, found)
	return found


func _colons(texts: Array) -> Array:
	return texts.filter(func(text): return String(text).contains(": "))


func _run() -> void:
	_unit_checks()
	await _game_checks()
	quit(_t.verdict())


func _unit_checks() -> void:
	MotionPrefs.reset_for_tests()
	FlashGuard.reset_for_tests()

	var lens := LensPostFX.new()
	root.add_child(lens)

	# 1. Layer ordering & full-rect mouse passthrough.
	var rect := lens.overlay_rect()
	var mat := lens.shader_material()
	_t.check("LensPostFX layer is strictly negative (< 0)", lens.layer < 0, "layer=%d" % lens.layer)
	_t.check("LensPostFX overlay is full-rect ColorRect with MOUSE_FILTER_IGNORE",
		rect != null and rect.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and is_equal_approx(rect.anchor_left, 0.0) and is_equal_approx(rect.anchor_top, 0.0)
		and is_equal_approx(rect.anchor_right, 1.0) and is_equal_approx(rect.anchor_bottom, 1.0),
		"anchors=(%s,%s,%s,%s) filter=%s" % [rect.anchor_left, rect.anchor_top, rect.anchor_right, rect.anchor_bottom, rect.mouse_filter])
	_t.check("LensPostFX compiles and binds unified lens_post shader",
		mat != null and mat.shader != null and mat.shader.resource_path.ends_with("lens_post.gdshader"),
		"shader=%s" % [mat.shader.resource_path if mat != null and mat.shader != null else "null"])
	_t.check("LensPostFX joins MotionPrefs.FOLLOWERS group", lens.is_in_group(MotionPrefs.FOLLOWERS))
	_t.eq("LensPostFX process_mode pauses with menus", lens.process_mode, Node.PROCESS_MODE_PAUSABLE)

	# 2. All 5 modes load/apply cleanly, unknown mode rejected, "clean" hides/bypasses overlay.
	_t.eq("modes() returns all 5 canonical modes in order", lens.modes(), EXPECTED_MODES)
	_t.eq("default mode is standard", lens.mode(), "standard")
	_t.check("standard mode is visible on high preset", lens.visible)
	for i in EXPECTED_MODES.size():
		var id: String = EXPECTED_MODES[i]
		var ok := lens.set_mode(id)
		_t.check("mode '%s' applies cleanly" % id, ok and lens.mode() == id and int(mat.get_shader_parameter("mode")) == i,
			"ok=%s mode=%s uniform=%s" % [ok, lens.mode(), mat.get_shader_parameter("mode")])
		if id == "clean":
			_t.check("clean mode hides/bypasses overlay with zero strength",
				not lens.visible and is_zero_approx(float(mat.get_shader_parameter("strength"))))
		else:
			_t.check("non-clean mode '%s' shows overlay on high preset" % id,
				lens.visible and float(mat.get_shader_parameter("strength")) > 0.0)

	var before_unknown := lens.mode()
	_t.check("unknown mode is rejected without altering active mode",
		not lens.set_mode("crt_bogus_99") and lens.mode() == before_unknown)

	# 3. Low preset disables default "standard" polish, keeps stylized modes active.
	lens.set_mode("standard")
	lens.set_preset("low")
	_t.check("low preset disables standard default polish", not lens.visible)
	for stylized in ["dreamscape", "field_tape", "film_16mm"]:
		lens.set_mode(stylized)
		_t.check("low preset honors explicit stylized mode '%s'" % stylized, lens.visible)
	lens.set_mode("clean")
	_t.check("low preset keeps clean mode hidden", not lens.visible)
	lens.set_mode("standard")
	lens.set_preset("high")
	_t.check("high preset restores standard polish", lens.visible)

	# 4. World look tint updates safely across worlds without touching Environment.
	lens.apply_world_look(WorldLook.ROWS[1])
	var spillway_tint := lens.vignette_tint()
	lens.apply_world_look(WorldLook.ROWS[2])
	var dig_tint := lens.vignette_tint()
	lens.apply_world_look(WorldLook.ARENAS["mind"])
	var mind_tint := lens.vignette_tint()
	_t.check("world looks shift shadow vignette tint cleanly",
		spillway_tint != dig_tint and dig_tint != mind_tint,
		"%s / %s / %s" % [spillway_tint, dig_tint, mind_tint])

	# 5. MotionPrefs.reduced_motion freezes grain/drift clock & zeroes speed/impact motion.
	lens.reset_for_tests()
	lens.step_clock(0.25)
	var frozen_at := lens.clock()
	_t.check("clock advances normally when reduced_motion is off", frozen_at > 0.2)
	lens.set_speed_fraction(1.0)
	lens.pulse_impact(0.8)
	_t.check("speed & impact impulses activate when reduced_motion is off",
		lens.speed_impulse() > 0.5 and lens.impact_impulse() > 0.5)
	MotionPrefs.reduced_motion = true
	lens.comfort_changed()
	lens.set_speed_fraction(1.0)
	lens.pulse_impact(0.9)
	lens.step_clock(0.5)
	_t.near("reduced_motion freezes clock completely", lens.clock(), frozen_at, 0.0001)
	_t.near("reduced_motion zeroes motion_scale uniform", float(mat.get_shader_parameter("motion_scale")), 0.0, 0.0001)
	_t.near("reduced_motion zeroes speed_impulse", float(mat.get_shader_parameter("speed_impulse")), 0.0, 0.0001)
	_t.near("reduced_motion zeroes impact_impulse", float(mat.get_shader_parameter("impact_impulse")), 0.0, 0.0001)
	MotionPrefs.reduced_motion = false
	lens.comfort_changed()

	# 6. FlashGuard.on caps impact pulse spike (<= 30%) and cadence (<= 3 Hz).
	lens.reset_for_tests()
	FlashGuard.on = true
	lens.comfort_changed()
	_t.near("FlashGuard.on sets flash_guard uniform to 1.0", float(mat.get_shader_parameter("flash_guard")), 1.0, 0.0001)
	lens.pulse_impact(1.0)
	var guarded_peak := lens.impact_impulse()
	_t.check("FlashGuard.on caps impact pulse to <= 30% spike share",
		guarded_peak > 0.0 and _is_flash_pulse_capped(guarded_peak),
		"guarded_peak=%.4f cap=%.4f" % [guarded_peak, FlashGuard.SPIKE_SHARE])
	# Rapid re-trigger within MIN_PERIOD (1/3 s) must be ignored to stay <= 3 Hz.
	lens.step_clock(0.1)
	var after_decay := lens.impact_impulse()
	lens.pulse_impact(1.0)
	_t.near("FlashGuard.on enforces <= 3 Hz impact pulse cadence", lens.impact_impulse(), after_decay, 0.0001)
	# Once MIN_PERIOD elapses, next capped pulse is accepted.
	lens.step_clock(FlashGuard.MIN_PERIOD)
	lens.pulse_impact(1.0)
	_t.check("FlashGuard.on allows next capped pulse after 1/3 s",
		lens.impact_impulse() > 0.0 and _is_flash_pulse_capped(lens.impact_impulse()))
	FlashGuard.on = false
	lens.comfort_changed()

	# 7. Clock determinism across 60 / 90 / 120 Hz.
	var clocks := {}
	for hz in [60, 90, 120]:
		lens.reset_for_tests()
		var dt := 1.0 / float(hz)
		for _step in hz:
			lens.step_clock(dt)
		clocks[hz] = lens.clock()
	_t.near("60 Hz clock after 1.0 s matches 1.0", float(clocks[60]), 1.0, 0.0005)
	_t.near("90 Hz clock after 1.0 s matches 60 Hz", float(clocks[90]), float(clocks[60]), 0.0005)
	_t.near("120 Hz clock after 1.0 s matches 60 Hz", float(clocks[120]), float(clocks[60]), 0.0005)

	# 8. Planted-fault checks proving wrong layer ordering or uncapped flash pulse is caught.
	_t.check("planted fault: layer >= 0 fails layer-below-HUD guard", not _is_layer_below_hud(0, 1))
	_t.check("planted fault: layer above HUD fails layer-below-HUD guard", not _is_layer_below_hud(2, 1))
	_t.check("planted fault: layer -1 passes layer-below-HUD guard", _is_layer_below_hud(lens.layer, 1))
	_t.check("planted fault: uncapped flash pulse 0.85 fails FlashGuard cap check", not _is_flash_pulse_capped(0.85))
	_t.check("planted fault: capped flash pulse passes FlashGuard cap check", _is_flash_pulse_capped(guarded_peak))

	lens.free()


func _game_checks() -> void:
	MotionPrefs.reset_for_tests()
	FlashGuard.reset_for_tests()
	GraphicsPreset.apply("high")

	root.size = Vector2i(1600, 900)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null or _game.presentation == null or _game.hud == null:
		await process_frame
	await _frames(3)

	var lens: LensPostFX = _game.presentation.lens_post
	_t.check("Game mounts Presentation.lens_post", lens != null and is_instance_valid(lens))
	_t.check("Live LensPostFX sits strictly below HUD and Screens",
		_is_layer_below_hud(lens.layer, _game.hud.layer) and lens.layer < _game.screens.layer,
		"lens=%d hud=%d screens=%d" % [lens.layer, _game.hud.layer, _game.screens.layer])

	# Legacy settings.json without "camera_look" defaults cleanly to "standard".
	var dir: String = _game.storage_dir
	var file := dir.path_join(SettingsStore.FILE)
	var legacy := {
		"volumes": {"Music": 0.5},
		"comfort": {"fullscreen": 1.0, "quality": 0.0, "reduced_motion": 0.0, "reduce_flashes": 0.0},
	}
	var fh := FileAccess.open(file, FileAccess.WRITE)
	fh.store_string(JSON.stringify(legacy, "  "))
	fh.close()
	var store := SettingsStore.new(dir)
	_t.eq("legacy settings.json without camera_look loads as standard", store.camera_look(), "standard")
	_t.check("SettingsStore.HELPERS has concise plain-language camera_look helper",
		SettingsStore.HELPERS.has(SettingsStore.CAMERA_LOOK)
		and not String(SettingsStore.HELPERS[SettingsStore.CAMERA_LOOK]).contains(": ")
		and String(SettingsStore.HELPERS[SettingsStore.CAMERA_LOOK]).split(" ").size() <= 8,
		String(SettingsStore.HELPERS.get(SettingsStore.CAMERA_LOOK, "")))

	# SettingsStore round-trips all 5 modes via normalized comfort float [0.0, 1.0].
	for id in EXPECTED_MODES:
		store.set_camera_look(id)
		var raw_val := float(store.comfort.get(SettingsStore.CAMERA_LOOK, -1.0))
		var reloaded := SettingsStore.new(dir)
		_t.check("SettingsStore round-trips '%s' in [0, 1]" % id,
			raw_val >= 0.0 and raw_val <= 1.0 and reloaded.camera_look() == id,
			"raw=%.3f reloaded=%s" % [raw_val, reloaded.camera_look()])
	store.set_camera_look("standard")

	# SettingsPages Display row cycles all 5 modes cleanly without colons and drives live LensPostFX.
	_game.settings_store(true)
	_game.apply_saved_display(["--preset=high"])
	var menu = _game.get_node("PauseMenu")
	var page = menu.settings_page()
	page.refresh()
	page.show_page(0)
	await _frames(1)
	_t.check("SettingsPages exposes Display camera_look row", page.row("camera_look") != null)
	_t.eq("camera_look row starts at Standard with no pip",
		page.read("camera_look"), {"label": "Camera look", "value": "Standard", "pip": SettingRow.NONE})
	_t.eq("camera_look row has zero colons", _colons(_texts(page.row("camera_look"))), [])

	for step_idx in range(1, EXPECTED_MODES.size() + 1):
		page.press("camera_look")
		var want_idx := step_idx % EXPECTED_MODES.size()
		var want_mode: String = EXPECTED_MODES[want_idx]
		var want_label: String = EXPECTED_LABELS[want_idx]
		_t.eq("press %d sets row to %s" % [step_idx, want_label],
			page.read("camera_look"), {"label": "Camera look", "value": want_label, "pip": SettingRow.NONE})
		_t.eq("press %d drives live LensPostFX to %s" % [step_idx, want_mode], lens.mode(), want_mode)
		_t.eq("press %d persists %s in SettingsStore" % [step_idx, want_mode], SettingsStore.new(dir).camera_look(), want_mode)
		_t.eq("press %d keeps zero colons" % step_idx, _colons(_texts(page.row("camera_look"))), [])

	# Mid-run comfort toggles propagate via MotionPrefs.FOLLOWERS without altering Environment GRADE_KEYS.
	var env: Environment = _game.ctx.terrain.environment
	var grade_before := {}
	for key in GRADE_KEYS:
		grade_before[key] = env.get(key)
	_game.set_camera_look("film_16mm")
	_game.set_reduced_motion(true)
	_game.set_reduce_flashes(true)
	_t.near("live game set_reduced_motion updates LensPostFX motion_scale",
		float(lens.shader_material().get_shader_parameter("motion_scale")), 0.0, 0.0001)
	_t.near("live game set_reduce_flashes updates LensPostFX flash_guard",
		float(lens.shader_material().get_shader_parameter("flash_guard")), 1.0, 0.0001)
	for key in GRADE_KEYS:
		_t.eq("LensPostFX mode/comfort changes leave Environment.%s untouched" % key, env.get(key), grade_before[key])

	# Clean up test settings & restore defaults.
	_game.set_reduced_motion(false)
	_game.set_reduce_flashes(false)
	_game.set_camera_look("standard")
	GraphicsPreset.apply("high")
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	_game.queue_free()
	await _frames(2)
