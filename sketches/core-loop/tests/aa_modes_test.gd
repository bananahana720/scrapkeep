extends SceneTree

const Game := preload("res://src/game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const SettingRow := preload("res://src/ui/setting_row.gd")
const CutOut := preload("res://src/ui/cut_out.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

const FORBIDDEN_JARGON := ["MSAA", "FXAA", "TAA", "TAAU", "FSR"]

var _t := T.new("aa_modes_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _expected_aa(chosen: String, preset: String) -> Dictionary:
	var low := preset == "low"
	match chosen:
		"crisp":
			return {
				"msaa_3d": Viewport.MSAA_2X if low else Viewport.MSAA_4X,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
				"use_taa": false,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				"scaling_3d_scale": 1.0,
				"fsr_sharpness": 0.2,
				"use_debanding": not low,
			}
		"fxaa":
			return {
				"msaa_3d": Viewport.MSAA_DISABLED,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
				"use_taa": false,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				"scaling_3d_scale": 1.0,
				"fsr_sharpness": 0.2,
				"use_debanding": not low,
			}
		"taa":
			return {
				"msaa_3d": Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
				"use_taa": true,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				"scaling_3d_scale": 1.0,
				"fsr_sharpness": 0.2,
				"use_debanding": true,
			}
		"taau":
			return {
				"msaa_3d": Viewport.MSAA_DISABLED,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
				"use_taa": false,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_FSR2,
				"scaling_3d_scale": 0.77,
				"fsr_sharpness": 0.2,
				"use_debanding": true,
			}
	return {}


func _matches_aa(vp: Viewport, chosen: String, preset: String) -> bool:
	var want := _expected_aa(chosen, preset)
	if want.is_empty() or vp == null:
		return false
	return vp.msaa_3d == int(want["msaa_3d"]) \
		and vp.screen_space_aa == int(want["screen_space_aa"]) \
		and vp.use_taa == bool(want["use_taa"]) \
		and vp.scaling_3d_mode == int(want["scaling_3d_mode"]) \
		and is_equal_approx(vp.scaling_3d_scale, float(want["scaling_3d_scale"])) \
		and is_equal_approx(vp.fsr_sharpness, float(want["fsr_sharpness"])) \
		and vp.use_debanding == bool(want["use_debanding"])


func _aa_summary(vp: Viewport) -> String:
	return "msaa=%d ssaa=%d taa=%s mode=%d scale=%.3f sharp=%.3f deband=%s" % [
		vp.msaa_3d, vp.screen_space_aa, str(vp.use_taa),
		vp.scaling_3d_mode, vp.scaling_3d_scale, vp.fsr_sharpness, str(vp.use_debanding),
	]


func _has_jargon(text: String) -> bool:
	var upper := text.to_upper()
	for term in FORBIDDEN_JARGON:
		if upper.contains(term):
			return true
	return false


func _row_copy_clean(data: Dictionary, expected_value: String) -> bool:
	var label := String(data.get("label", ""))
	var val := String(data.get("value", ""))
	var pip := int(data.get("pip", -99))
	if label != "Edge smoothing" or val != expected_value or pip != SettingRow.NONE:
		return false
	if label.contains(": ") or val.contains(": "):
		return false
	return not _has_jargon(label) and not _has_jargon(val)


func _save_vp_aa(vp: Viewport) -> Dictionary:
	return {
		"msaa_3d": vp.msaa_3d,
		"screen_space_aa": vp.screen_space_aa,
		"use_taa": vp.use_taa,
		"scaling_3d_mode": vp.scaling_3d_mode,
		"scaling_3d_scale": vp.scaling_3d_scale,
		"fsr_sharpness": vp.fsr_sharpness,
		"use_debanding": vp.use_debanding,
	}


func _restore_vp_aa(vp: Viewport, saved: Dictionary) -> void:
	vp.msaa_3d = int(saved["msaa_3d"]) as Viewport.MSAA
	vp.screen_space_aa = int(saved["screen_space_aa"]) as Viewport.ScreenSpaceAA
	vp.use_taa = bool(saved["use_taa"])
	vp.scaling_3d_mode = int(saved["scaling_3d_mode"]) as Viewport.Scaling3DMode
	vp.scaling_3d_scale = float(saved["scaling_3d_scale"])
	vp.fsr_sharpness = float(saved["fsr_sharpness"])
	vp.use_debanding = bool(saved["use_debanding"])


func _remove_dir(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for file_name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(file_name))
	DirAccess.remove_absolute(dir_path)


func _check_graphics_preset_modes() -> void:
	GraphicsPreset.reset_for_tests()
	_t.eq("default AA mode is crisp", GraphicsPreset.aa_mode(), "crisp")
	_t.eq("aa_modes returns the four modes in order", GraphicsPreset.aa_modes(), ["crisp", "fxaa", "taa", "taau"])

	var vp := SubViewport.new()
	root.add_child(vp)
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	vp.add_child(sun)
	GraphicsPreset.bind(env, sun, vp)
	_t.check("bind applies default crisp AA on high", _matches_aa(vp, "crisp", "high"), _aa_summary(vp))

	for chosen in ["crisp", "fxaa", "taa", "taau"]:
		_t.check("set_aa_mode(%s) returns true" % chosen, GraphicsPreset.set_aa_mode(chosen))
		_t.eq("aa_mode() reports %s" % chosen, GraphicsPreset.aa_mode(), chosen)
		_t.check("%s on high sets exact viewport AA state" % chosen, _matches_aa(vp, chosen, "high"), _aa_summary(vp))
		_t.check("apply(low) preserves %s" % chosen, GraphicsPreset.apply("low") and GraphicsPreset.aa_mode() == chosen)
		_t.check("%s on low sets exact viewport AA state" % chosen, _matches_aa(vp, chosen, "low"), _aa_summary(vp))
		_t.check("apply(target) preserves %s" % chosen, GraphicsPreset.apply("target") and GraphicsPreset.aa_mode() == chosen)
		_t.check("%s on target sets exact viewport AA state" % chosen, _matches_aa(vp, chosen, "target"), _aa_summary(vp))
		_t.check("apply(high) preserves %s" % chosen, GraphicsPreset.apply("high") and GraphicsPreset.aa_mode() == chosen)
		_t.check("%s restored on high" % chosen, _matches_aa(vp, chosen, "high"), _aa_summary(vp))

	# Unknown AA mode rejected without mutating state or bound viewport.
	GraphicsPreset.set_aa_mode("taau")
	_t.check("unknown AA mode is rejected", not GraphicsPreset.set_aa_mode("bogus_mode"))
	_t.eq("unknown AA mode preserves current mode", GraphicsPreset.aa_mode(), "taau")
	_t.check("unknown AA mode leaves bound viewport untouched", _matches_aa(vp, "taau", "high"), _aa_summary(vp))

	# CutOut syncs non-temporal AA and debanding without enabling multi-frame TAA/FSR2.
	var cut := CutOut.new()
	root.add_child(cut)
	var probe_mesh := MeshInstance3D.new()
	probe_mesh.mesh = BoxMesh.new()
	vp.add_child(probe_mesh)
	var probe_cam := Camera3D.new()
	vp.add_child(probe_cam)
	cut.take([probe_mesh])
	GraphicsPreset.set_aa_mode("crisp")
	cut.draw_through(probe_cam, Vector2i(64, 64))
	_t.check("CutOut mirrors crisp MSAA and debanding",
		cut.msaa_3d == Viewport.MSAA_4X and cut.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED
		and cut.use_debanding and not cut.use_taa and cut.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR,
		_aa_summary(cut))
	GraphicsPreset.set_aa_mode("fxaa")
	cut.draw_through(probe_cam, Vector2i(64, 64))
	_t.check("CutOut mirrors FXAA and debanding",
		cut.msaa_3d == Viewport.MSAA_DISABLED and cut.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA
		and cut.use_debanding and not cut.use_taa,
		_aa_summary(cut))
	GraphicsPreset.set_aa_mode("taau")
	cut.draw_through(probe_cam, Vector2i(64, 64))
	_t.check("CutOut uses single-frame FXAA fallback under TAAU without FSR2 jitter",
		cut.msaa_3d == Viewport.MSAA_DISABLED and cut.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA
		and cut.use_debanding and not cut.use_taa
		and cut.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and is_equal_approx(cut.scaling_3d_scale, 1.0),
		_aa_summary(cut))
	cut.let_go()
	cut.free()
	probe_cam.free()
	probe_mesh.free()

	# Planted-fault checks on viewport AA verification.
	GraphicsPreset.set_aa_mode("taau")
	_t.check("planted baseline: healthy taau viewport passes _matches_aa", _matches_aa(vp, "taau", "high"))
	vp.scaling_3d_scale = 1.0
	_t.check("planted: corrupted scaling_3d_scale under taau is caught", not _matches_aa(vp, "taau", "high"))
	vp.scaling_3d_scale = 0.77
	vp.use_taa = true
	_t.check("planted: unexpected use_taa=true under taau is caught", not _matches_aa(vp, "taau", "high"))
	vp.use_taa = false
	vp.use_debanding = false
	_t.check("planted: disabled debanding under taau is caught", not _matches_aa(vp, "taau", "high"))

	# Planted-fault checks on row copy / colon / jargon guard.
	_t.check("planted: colon in row label is caught", not _row_copy_clean({"label": "Edge smoothing: Crisp", "value": "Crisp", "pip": SettingRow.NONE}, "Crisp"))
	_t.check("planted: technical acronym in step label is caught", not _row_copy_clean({"label": "Edge smoothing", "value": "FSR2", "pip": SettingRow.NONE}, "FSR2"))
	_t.check("planted: toggle pip on stepped AA row is caught", not _row_copy_clean({"label": "Edge smoothing", "value": "Crisp", "pip": SettingRow.ON}, "Crisp"))

	# reset_for_tests restores crisp and high.
	GraphicsPreset.apply("low")
	GraphicsPreset.set_aa_mode("taa")
	GraphicsPreset.reset_for_tests()
	_t.check("reset_for_tests restores crisp AA and high preset",
		GraphicsPreset.aa_mode() == "crisp" and GraphicsPreset.current == "high")

	sun.free()
	vp.free()


func _check_settings_store() -> void:
	var dir := "user://aa-modes-store-%d" % OS.get_process_id()
	_remove_dir(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var file_path := dir.path_join(SettingsStore.FILE)
	var handle := FileAccess.open(file_path, FileAccess.WRITE)
	handle.store_string(JSON.stringify({"volumes": {"Music": 0.5}, "comfort": {"fullscreen": 1.0, "quality": 0.0}}, "  "))
	handle.close()

	var legacy := SettingsStore.new(dir)
	_t.check("legacy settings.json without aa_mode loads cleanly as crisp",
		legacy.last_error == "" and legacy.aa_mode() == "crisp" and not legacy.comfort.has(SettingsStore.AA_MODE),
		"err=%s mode=%s" % [legacy.last_error, legacy.aa_mode()])

	for chosen in ["crisp", "fxaa", "taa", "taau"]:
		legacy.set_aa_mode(chosen)
		var stored_level: float = float(legacy.comfort.get(SettingsStore.AA_MODE, -1.0))
		var reloaded := SettingsStore.new(dir)
		_t.check("SettingsStore round-trips %s as normalized float" % chosen,
			stored_level >= 0.0 and stored_level <= 1.0 and reloaded.last_error == "" and reloaded.aa_mode() == chosen,
			"level=%.4f reloaded=%s err=%s" % [stored_level, reloaded.aa_mode(), reloaded.last_error])

	legacy.set_aa_mode("taau")
	legacy.set_aa_mode("not_a_mode")
	_t.eq("SettingsStore rejects unknown aa_mode without mutating", SettingsStore.new(dir).aa_mode(), "taau")
	_remove_dir(dir)


func _check_settings_pages_and_game() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	await _frames(3)

	var file_path: String = game.storage_dir.path_join(SettingsStore.FILE)
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
	game.settings_store().load_saved()
	game.apply_saved_display(["--preset=high"])

	var screens = game.screens
	screens.toggle_settings()
	await _frames(2)
	var page = screens.settings_page()
	page.show_page(0)
	await _frames(1)

	_t.check("Display tab includes aa_mode row", page.row("aa_mode") != null)
	_t.check("aa_mode row starts on Crisp with plain label and no colon",
		_row_copy_clean(page.read("aa_mode"), "Crisp"), str(page.read("aa_mode")))

	page.row("fullscreen").grab_focus()
	await _frames(1)
	_t.eq("helper is empty while fullscreen is focused", page.helper_text(), "")
	page.row("aa_mode").grab_focus()
	await _frames(1)
	var tip: String = page.helper_text()
	_t.check("aa_mode shows concise plain-language helper without colons or acronyms",
		tip != "" and tip.split(" ").size() <= 8 and not tip.contains(": ") and not _has_jargon(tip), tip)
	page.row("fullscreen").grab_focus()
	await _frames(1)
	_t.eq("helper clears when focus leaves aa_mode", page.helper_text(), "")

	var title_stage: Node = game.presentation.get_node_or_null("TitleStage") if game.presentation != null else null
	var steps := [
		["fxaa", "Fast"],
		["taa", "Smooth"],
		["taau", "Scaled"],
		["crisp", "Crisp"],
	]
	for pair in steps:
		var want_mode: String = String(pair[0])
		var want_label: String = String(pair[1])
		page.press("aa_mode")
		var data: Dictionary = page.read("aa_mode")
		var persisted: String = SettingsStore.new(game.storage_dir).aa_mode()
		_t.check("pressing aa_mode advances to %s (%s)" % [want_mode, want_label],
			_row_copy_clean(data, want_label) and GraphicsPreset.aa_mode() == want_mode
			and _matches_aa(root, want_mode, GraphicsPreset.current) and persisted == want_mode,
			"row=%s preset=%s vp=(%s) saved=%s" % [str(data), GraphicsPreset.aa_mode(), _aa_summary(root), persisted])
		if title_stage != null and title_stage.get("viewport") != null:
			var title_vp: Viewport = title_stage.get("viewport")
			_t.check("TitleStage viewport syncs to %s" % want_mode,
				_matches_aa(title_vp, want_mode, GraphicsPreset.current), _aa_summary(title_vp))

	# Left/right stepping stops at ends without wrapping.
	page.row("aa_mode").grab_focus()
	await _frames(1)
	Push.key(root, KEY_LEFT)
	_t.eq("left at crisp stays on crisp", GraphicsPreset.aa_mode(), "crisp")
	Push.key(root, KEY_RIGHT)
	_t.eq("right steps crisp to fxaa", GraphicsPreset.aa_mode(), "fxaa")
	Push.key(root, KEY_RIGHT)
	_t.eq("right steps fxaa to taa", GraphicsPreset.aa_mode(), "taa")
	Push.key(root, KEY_RIGHT)
	_t.eq("right steps taa to taau", GraphicsPreset.aa_mode(), "taau")
	Push.key(root, KEY_RIGHT)
	_t.eq("right at taau stays on taau", GraphicsPreset.aa_mode(), "taau")
	Push.key(root, KEY_LEFT)
	_t.eq("left steps taau back to taa", GraphicsPreset.aa_mode(), "taa")

	# Pause menu settings page reflects saved mode cleanly.
	var pause_page = game.get_node("PauseMenu").settings_page()
	pause_page.refresh()
	_t.check("Pause settings page shows saved Smooth label",
		_row_copy_clean(pause_page.read("aa_mode"), "Smooth"), str(pause_page.read("aa_mode")))

	# Saved AA mode reapplies via apply_saved_display.
	GraphicsPreset.set_aa_mode("crisp")
	game.apply_saved_display(["--preset=high"])
	_t.check("apply_saved_display restores saved taa mode",
		GraphicsPreset.aa_mode() == "taa" and _matches_aa(root, "taa", "high"), _aa_summary(root))

	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
	game.free()
	await _frames(1)


func _run() -> void:
	var saved_root := _save_vp_aa(root)
	_check_graphics_preset_modes()
	_check_settings_store()
	await _check_settings_pages_and_game()
	GraphicsPreset.reset_for_tests()
	_restore_vp_aa(root, saved_root)
	quit(_t.verdict())
