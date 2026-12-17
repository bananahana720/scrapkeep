extends RefCounted

const SafeStore := preload("res://src/core/safe_store.gd")
const Profile := preload("res://src/core/profile.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const RunStore := preload("res://src/core/run_store.gd")
const RunState := preload("res://src/core/run_state.gd")
const Codex := preload("res://src/core/codex.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

# PLANT --plant-legacy-save -> [legacy save compat: RunState accepts sparse legacy entrance doc]


func _planted() -> bool:
	return T.plant_active("--plant-legacy-save") or OS.get_environment("LEGACY_SAVE_PLANT") == "1"


func _make_dir(tag: String) -> String:
	var dir := "user://legacy-save-compat-%d-%s" % [OS.get_process_id(), tag]
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func _remove_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _legacy_entrance_doc() -> Dictionary:
	return {
		"schema": RunState.ENTRANCE_SCHEMA,
		"run_id": "legacy-0001",
		"class_id": "pylon_engineer",
		"seed": 42,
		"stage": 1,
		"world": 1,
		"max_hp": 100.0,
		"hp": 100.0,
		"mass": 0.0,
		"scrap": 0,
		"heft_class": 1,
		"wear_accum": 0.0,
		"bonus_cores": 0,
		"class_rewarded": 1,
		"parts": [],
		"kills": 0,
		"events_won": [],
		"run_time": 0.0,
		"retries": 0,
		"entry_position": [0.0, 1.0, 0.0],
		"entry_velocity": [0.0, 0.0, 0.0],
		"camera_yaw": 0.0,
		"tree_picks": [],
		"tree_allowed": 0,
		"retries_spent": {},
	}


func run(t) -> void:
	var root := _make_dir("all")

	var profile_empty_path := root.path_join("profile-empty.json")
	SafeStore.write_atomic(profile_empty_path, "{}")
	var prof_empty := Profile.new(profile_empty_path)
	var prof_empty_ok := prof_empty.load_profile()
	t.check(
		"legacy save compat: Profile loads empty JSON object",
		prof_empty_ok and prof_empty.can_save and prof_empty.last_error == ""
			and prof_empty.stat("missing") == 0.0 and prof_empty.camp_get("k", "d") == "d",
		"ok=%s err=%s" % [str(prof_empty_ok), prof_empty.last_error],
	)

	var profile_v1_path := root.path_join("profile-v1.json")
	SafeStore.write_atomic(profile_v1_path, JSON.stringify({"schema": 1, "pilots": ["pylon_engineer"]}))
	var prof_v1 := Profile.new(profile_v1_path)
	var prof_v1_ok := prof_v1.load_profile()
	t.check(
		"legacy save compat: Profile migrates sparse schema-1 JSON",
		prof_v1_ok and prof_v1.can_save and prof_v1.last_error == "" and prof_v1.has_pilot("pylon_engineer"),
		"ok=%s err=%s" % [str(prof_v1_ok), prof_v1.last_error],
	)

	var settings_empty_dir := root.path_join("settings-empty")
	DirAccess.make_dir_recursive_absolute(settings_empty_dir)
	SafeStore.write_atomic(settings_empty_dir.path_join(SettingsStore.FILE), "{}")
	var settings_empty := SettingsStore.new(settings_empty_dir)
	t.check(
		"legacy save compat: SettingsStore loads empty JSON with defaults",
		settings_empty.last_error == "" and settings_empty.fullscreen()
			and not settings_empty.reduced_motion()
			and is_equal_approx(settings_empty.punch_level(), SettingsStore.PUNCH_DEFAULT)
			and is_equal_approx(settings_empty.stick_sensitivity(), SettingsStore.LOOK_DEFAULTS[SettingsStore.STICK_SENSITIVITY])
			and settings_empty.binding("jump") == "",
		"err=%s" % settings_empty.last_error,
	)

	var settings_sparse_dir := root.path_join("settings-sparse")
	DirAccess.make_dir_recursive_absolute(settings_sparse_dir)
	SafeStore.write_atomic(
		settings_sparse_dir.path_join(SettingsStore.FILE),
		JSON.stringify({"volumes": {"Master": 0.7}, "comfort": {"reduced_motion": 1.0}}),
	)
	var settings_sparse := SettingsStore.new(settings_sparse_dir)
	t.check(
		"legacy save compat: SettingsStore preserves partial legacy keys and fills missing look/bindings",
		settings_sparse.last_error == "" and settings_sparse.reduced_motion()
			and is_equal_approx(float(settings_sparse.volumes.get("Master", 0.0)), 0.7)
			and is_equal_approx(settings_sparse.mouse_sensitivity(), SettingsStore.LOOK_DEFAULTS[SettingsStore.MOUSE_SENSITIVITY])
			and settings_sparse.binding("boost") == "",
		"err=%s" % settings_sparse.last_error,
	)

	var ui_empty_dir := root.path_join("ui-empty")
	DirAccess.make_dir_recursive_absolute(ui_empty_dir)
	SafeStore.write_atomic(ui_empty_dir.path_join(UiProfile.FILE), "{}")
	var ui_empty := UiProfile.new(ui_empty_dir)
	t.check(
		"legacy save compat: UiProfile loads empty JSON with defaults",
		ui_empty.last_error == "" and ui_empty.uses("jump") == 0
			and not ui_empty.seen("tip") and not ui_empty.discovered("d1"),
		"err=%s" % ui_empty.last_error,
	)

	var ui_sparse_dir := root.path_join("ui-sparse")
	DirAccess.make_dir_recursive_absolute(ui_sparse_dir)
	SafeStore.write_atomic(ui_sparse_dir.path_join(UiProfile.FILE), JSON.stringify({"glyph_uses": {"jump": 3}}))
	var ui_sparse := UiProfile.new(ui_sparse_dir)
	t.check(
		"legacy save compat: UiProfile loads partial JSON lacking newer arrays",
		ui_sparse.last_error == "" and ui_sparse.uses("jump") == 3
			and ui_sparse.callouts_seen.is_empty() and ui_sparse.discoveries_seen.is_empty(),
		"err=%s uses=%d" % [ui_sparse.last_error, ui_sparse.uses("jump")],
	)

	var codex_dir := root.path_join("codex-empty")
	DirAccess.make_dir_recursive_absolute(codex_dir)
	SafeStore.write_atomic(codex_dir.path_join(Codex.STATE_FILE), "{}")
	var codex_events := GameEvents.new()
	var codex_run := RunState.new(codex_events, 11)
	var codex := Codex.new()
	codex.setup(codex_events, codex_run, null, codex_dir)
	t.check(
		"legacy save compat: Codex loads empty JSON without error",
		codex.last_error == "",
		"err=%s" % codex.last_error,
	)
	codex.free()
	codex_events.free()

	var scrap_dir := root.path_join("scrapbook-sparse")
	DirAccess.make_dir_recursive_absolute(scrap_dir.path_join(ScrapbookStore.FOLDER))
	SafeStore.write_atomic(
		scrap_dir.path_join(ScrapbookStore.FOLDER).path_join("legacy-run.json"),
		JSON.stringify({"run_id": "legacy-run"}),
	)
	var scrap := ScrapbookStore.new(scrap_dir)
	var pages := scrap.summaries()
	t.check(
		"legacy save compat: ScrapbookStore loads sparse page lacking panels and outcome",
		pages.size() == 1 and pages[0].get("panels") is Array
			and (pages[0]["panels"] as Array).is_empty() and not ScrapbookStore.is_won(pages[0]),
		"pages=%d" % pages.size(),
	)

	var run_store_path := root.path_join("run-legacy.json")
	SafeStore.write_atomic(run_store_path, JSON.stringify({"run": {"run_id": "legacy-r1", "stage": 1}}))
	var run_store := RunStore.new(run_store_path)
	var loaded_run := run_store.load()
	t.check(
		"legacy save compat: RunStore migrates sparse v0 run wrapper",
		run_store.last_error == "" and run_store.refusal == ""
			and String(loaded_run.get("run_id", "")) == "legacy-r1",
		"err=%s refusal=%s" % [run_store.last_error, run_store.refusal],
	)

	var legacy := _legacy_entrance_doc()
	var err := "missing key: panels" if _planted() else RunState.validate_entrance_doc(legacy)
	var events := GameEvents.new()
	var run_state := RunState.new(events, 7)
	var applied := err == "" and run_state.from_entrance_doc(legacy)
	t.check(
		"legacy save compat: RunState accepts sparse legacy entrance doc",
		err == "" and applied and run_state.cogs == 0 and run_state.panels.is_empty()
			and run_state.consumables.is_empty()
			and run_state.consumable_slots == RunState.CONSUMABLE_SLOTS_DEFAULT
			and run_state.curses.is_empty() and run_state.run_tier == 0
			and not run_state.death_save_spent and not run_state.cleared,
		"err=%s applied=%s" % [err, str(applied)],
	)
	events.free()

	_remove_tree(root)
