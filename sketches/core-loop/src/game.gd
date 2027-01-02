extends Node3D

const InPieces := preload("res://src/core/in_pieces.gd")
const WorkerLine := preload("res://src/core/worker_line.gd")
const NoProgress := preload("res://src/core/no_progress.gd")
const ParkLooks := preload("res://src/presentation/park_looks.gd")
const ColourHelp := preload("res://src/presentation/colour_help.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const FX_LIBRARY_PATH := "res://src/presentation/fx_library.gd"
const RUN_STATE_PATH := "res://src/core/run_state.gd"
const CONTEXT_PATH := "res://src/core/context.gd"
const SCREEN_BUSY_PATH := "res://src/ui/screen_busy.gd"
const Flow := preload("res://src/core/flow.gd")
const SITTING_NOTES_PATH := "res://src/core/sitting_notes.gd"
const FRAME_LOG_PATH := "res://src/core/frame_log.gd"
const SITTING_NOTES_FLAG := "--sitting-notes"
const FRAME_LOG_FLAG := "--frame-log="
const BEACON_PATH := "res://src/core/beacon.gd"
const SECRETS_PATH := "res://src/core/secrets.gd"
const CODEX_PATH := "res://src/core/codex.gd"
const RUN_LOG_PATH := "res://src/core/run_log.gd"
const HIT_LOG_PATH := "res://src/core/hit_log.gd"
const RUN_TELEMETRY_PATH := "res://src/dev/run_telemetry.gd"
const RUN_MOMENTS_PATH := "res://src/core/run_moments.gd"
const Profile := preload("res://src/core/profile.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Thunder := preload("res://src/core/thunder.gd")
const TornTools := preload("res://src/build/torn_tools.gd")
const SaveFolder := preload("res://src/core/save_folder.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const PROGRESS_PATH := "res://src/core/progress.gd"
const SHIFT_BOARD_PATH := "res://src/core/shift_board.gd"
const PILOT_STORY_PATH := "res://src/core/pilot_story.gd"
const META_OPTIONS_PATH := "res://src/core/meta_options.gd"
const PARTS_PATH := "res://src/build/parts.gd"
const RELICS_PATH := "res://src/build/relics.gd"
const Tuning := preload("res://src/movement/tuning.gd")
const HeldFrame := preload("res://src/movement/held_frame.gd")
const PLAYER_BALL_PATH := "res://src/movement/player_ball.gd"
const CHASE_CAMERA_PATH := "res://src/movement/chase_camera.gd"
const INTENT_PATH := "res://src/movement/intent.gd"
const HARPOON_PATH := "res://src/movement/harpoon.gd"
const GRIP_PATH := "res://src/movement/grip.gd"
const AUGMENTS_PATH := "res://src/movement/augments.gd"
const HUD_PATH := "res://src/ui/hud.gd"
const NEXT_MORNING_PATH := "res://src/ui/next_morning.gd"
const DriverCache := preload("res://src/core/driver_cache.gd")
const KeyGate := preload("res://src/ui/key_gate.gd")
const Screens := preload("res://src/ui/screens.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const FIELD_NOTES_PATH := "res://src/ui/field_notes.gd"
const TUNING_PANEL_PATH := "res://src/ui/tuning_panel.gd"
const WORLD_PATH := "res://src/world/world.gd"
const COMBAT_PATH := "res://src/combat/combat.gd"
const BOSS_PATH := "res://src/boss/boss.gd"
const BUILD_PATH := "res://src/build/build.gd"
const MusicFiles := preload("res://src/presentation/music_files.gd")
const PRESENTATION_PATH := "res://src/presentation/presentation.gd"
const Bindings := preload("res://src/core/bindings.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const GRAPHICS_PRESET_PATH := "res://src/presentation/graphics_preset.gd"
const SettingsStore := preload("res://src/ui/settings_store.gd")
const ENEMY_MOTION_PATH := "res://src/presentation/enemy_motion.gd"
const HIGHDRAFT_FX_PATH := "res://src/presentation/highdraft_fx.gd"
const ABILITY_BAR_PATH := "res://src/ui/ability_bar.gd"
const AIM_RETICLE_PATH := "res://src/ui/aim_reticle.gd"
const BOSS_PLATE_PATH := "res://src/ui/boss_plate.gd"
const FlashGuard := preload("res://src/core/flash_guard.gd")
const REWARD_VIEW_PATH := "res://src/ui/reward_view.gd"
const MOSS_BUBBLE_PATH := "res://src/ui/moss_bubble.gd"
const CLASS_CARD_PATH := "res://src/ui/class_card.gd"
const PILOT_ANTICS_PATH := "res://src/presentation/pilot_antics.gd"
const CLASS_PREVIEW_PATH := "res://src/ui/class_preview.gd"
const WORLD_FX_PATH := "res://src/presentation/world_fx/world_fx.gd"
const RunStore := preload("res://src/core/run_store.gd")
const TUNE_ROWS_PATH := "res://src/core/tune_rows.gd"
const MUSIC_CREDIT_PATH := "res://src/presentation/music_credit.gd"
const RADIO_DECK_PATH := "res://src/presentation/radio_deck.gd"
const CAMP_MORNING_PATH := "res://src/presentation/camp_morning.gd"
const LAUNCH_TAKE_PATH := "res://src/presentation/launch_take.gd"
const OPENING_PATH := "res://src/presentation/opening.gd"
const Worlds := preload("res://src/core/worlds.gd")
const SCENERY_PATHS := {
	"spillway_scenery": "res://src/presentation/spillway_scenery.gd",
	"dig_scenery": "res://src/presentation/dig_scenery.gd",
	"highdraft_scenery": "res://src/presentation/highdraft_scenery.gd",
}
const FAR_LAND_PATH := "res://src/presentation/far_land.gd"
const PARK_AHEAD_PATH := "res://src/presentation/park_ahead.gd"
const WORLD_LOOK_PATH := "res://src/presentation/world_look.gd"
const BAKE_WARM_PATH := "res://src/presentation/bake_warm.gd"
const FIRST_DRAWS_PATH := "res://src/presentation/first_draws.gd"
const BOSS_CODEX_PATH := "res://src/boss/codex_entries.gd"
const CALLER_TILE_PATH := "res://src/ui/caller_tile.gd"
const FLOURISH_PLAYER_PATH := "res://src/presentation/flourish_player.gd"
const MINE_WATER_PATH := "res://src/presentation/mine_water.gd"
const PANEL_DRAWER_PATH := "res://src/ui/panel_drawer.gd"
const AUTO_PAUSE_PATH := "res://src/ui/auto_pause.gd"
const QUALITY_PRESETS := ["high", "low", "target"]
const MOTION_STATIC_SPECS := [
	[ENEMY_MOTION_PATH, "motion_scale"],
	[HIGHDRAFT_FX_PATH, "preferred"],
	[ABILITY_BAR_PATH, "reduced_motion"],
	[AIM_RETICLE_PATH, "reduced_motion"],
	[REWARD_VIEW_PATH, "reduced_motion"],
	[MOSS_BUBBLE_PATH, "reduced_motion"],
	[CALLER_TILE_PATH, "reduced_motion"],
	[CLASS_CARD_PATH, "reduced_motion"],
	[PILOT_ANTICS_PATH, "reduced_motion"],
	[CLASS_PREVIEW_PATH, "reduced_motion"],
	[BOSS_PLATE_PATH, "reduced_motion"],
	[WORLD_FX_PATH, "preferred"],
	[FLOURISH_PLAYER_PATH, "reduced_motion"],
	[MINE_WATER_PATH, "calm"],
]
# A layered scan stands ahead of the first script that preloads it: see WorldSurface.ask for why.
const PARK_BG_PATHS := [
	CLASS_CARD_PATH,
	"res://assets/textures/surfaces/works_ah.webp",
	"res://assets/textures/surfaces/works_nr.webp",
	CLASS_PREVIEW_PATH,
	PLAYER_BALL_PATH,
	CHASE_CAMERA_PATH,
	WORLD_PATH,
	CONTEXT_PATH,
	RUN_STATE_PATH,
	BEACON_PATH,
	CODEX_PATH,
	RUN_LOG_PATH,
	RUN_MOMENTS_PATH,
	PROGRESS_PATH,
	PILOT_STORY_PATH,
	OPENING_PATH,
	WORLD_LOOK_PATH,
	WORLD_FX_PATH,
]
const GAMEPLAY_BG_PATHS := [
	COMBAT_PATH,
	BUILD_PATH,
	"res://assets/textures/surfaces/trough_staves_ah.webp",
	"res://assets/textures/surfaces/trough_staves_nr.webp",
	PRESENTATION_PATH,
	BAKE_WARM_PATH,
	HUD_PATH,
	BOSS_PATH,
	SCREEN_BUSY_PATH,
	GRAPHICS_PRESET_PATH,
	RADIO_DECK_PATH,
	LAUNCH_TAKE_PATH,
	FIELD_NOTES_PATH,
	TUNING_PANEL_PATH,
	PANEL_DRAWER_PATH,
	AUTO_PAUSE_PATH,
	INTENT_PATH,
	HARPOON_PATH,
	GRIP_PATH,
	AUGMENTS_PATH,
]
const GAMEPLAY_SETUP_STEPS := 6
# Of a first start's wait, the part that is over when everything is loaded: 39 of 53 seconds.
const LOADED_SHARE := 0.7
const GAMEPLAY_STAGE_LABELS := [
	"Waking the crew",
	"Building the park",
	"Stocking the workshop",
	"Fitting the cockpit",
	"Tuning the deck",
	"Checking controls",
]
const MENU_PATHS := [
	"res://src/ui/workshop.gd",
	"res://src/ui/pause_menu.gd",
	"res://src/world/camp_hub.gd",
	"res://src/ui/camp_enemy_picker.gd",
]
const CAMP_ANSWERS := "res://src/presentation/camp_answers.gd"
const RUN_MENU_STEPS := 2
const MENU_STEPS := 4
const MENU_MODULES_FRAMES_APART := 2


const GATE_OUT := 34.0
const GATE_UP := 12.0
const HIT_STOP_MIN := 0.035
const HIT_STOP_MAX := 0.08
const HIT_STOP_SCALE := 1.0
const SLOW_MOTION_FLOOR := 0.1
const SEED := 20260926
const SimClock := preload("res://src/core/sim_clock.gd")
const Patience := preload("res://src/core/patience.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const SliceDefs := preload("res://src/core/slice_defs.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const TABLES := {"default": StageDefs, "slice": SliceDefs, "alpha": AlphaDefs, "park": ParkDefs}
const LAUNCH_TABLE := "park"
# Whether a run goes on into the stages behind the first six.
const LAUNCH_BEYOND := false
# The boss of the stages behind the first six.
const GREAT_BOSS_PATH := "res://src/presentation/great_boss.gd"
const YARD_PATH := "res://src/dev/yard.gd"
const SANDBOX_PATH := "res://src/dev/sandbox_page.gd"
const SANDBOX_FLAG := "--sandbox"
const SANDBOX_DIR := "user://sandbox"
const YARD_TABLE_PATH := "res://src/dev/yard_table.gd"

var test_mode := false:
	set(value):
		test_mode = value
		bot_driven = value
# A computer player under test hears the music as a player does.
var music_leads := false
var bot_driven := false:
	set(value):
		bot_driven = value
		if run != null:
			run.bot_driven = value
var table := ""
var ground_behind_menu := false
var _park_covered := false
var _first_start := false
var _cache_marker := ""
var dev := false:
	set(value):
		dev = value
		if ctx != null:
			ctx.dev = value

# Set by --sandbox: the dev console with its Sandbox page, and a save folder of its own.
var sandbox := false

var events
var run
var tuning
var player
var _held_frame := HeldFrame.new()
var camera
var flow
var beacon
var ctx
var world
var combat
var build
var _boss
var boss:
	get:
		_ensure_boss()
		return _boss
	set(value):
		_boss = value
var presentation
var _session_seed := randi() # lint: session seed
var hud
var screens
var radio_deck
var launch_take
var _park_ahead: Node
var _ahead_script: Script
var _ahead_stage := 0
# Prepared for the park that is being entered in pieces: the last of them needs it still.
var _park_ahead_used: Node
var _cover_shut := false
var _ahead_since_ms := 0
var camp_morning
# Only on a first start, until the covered park has compiled.
var first_draws
# While a saved run is taken up behind the cover.
var _going_on := false
var _worker_line := WorkerLine.new()
# No cover waits for ever. When nothing has moved for its time, the way into the park goes on and builds the rest itself.
var no_progress := NoProgress.new()
var _looks: ParkLooks
var _park_asked := false
var _arrivals: RefCounted
var opening
var next_morning
var key_gate: KeyGate
var _hands_on := false
var _aim_old := false
var _first_control_said := false
var camp_hub:
	get:
		menu_modules()
		return camp_hub
var _menu_step := 0
var _menu_wait := -1
var _bg_queue: Array[String] = []
var _bg_inflight := ""
var _bg_loaded := {}
var _hooked_scenery := {}
var _scenery_asked := {}
var _bake_warm_hooked := false
var _boss_ready := false
var notes
var panel
var keyboard
var _dev_held := false
var _dev_frozen := false
var codex
var run_log
var run_moments
var progress
var _progress_ready := false
var storage_dir := "user://"
var run_store_path := ""
var _settings_store: SettingsStore

var _pause_toggled := false
var _notes_held := false
var summary_latched := false
var _dead_c_latched := false
var _hit_stopped := false
var _stop_ticks_left := -1
var _frozen_targets: Dictionary = {}
var _slow := 1.0
var last_device := "kbm"
var frame_smoothing := true
var wide_picture := true
var text_size := 1.0
var _menu_held := false
const SELF_PLAY := "res://tools/self_play.gd"
const HELD_UNNAMED := Bindings.HELD_UNNAMED
const EXPERIMENTAL_BRIDGE := "res://src/build/live_run_bridge.gd"
const EXPERIMENTAL_FLAG := "--experimental-depth"
const EXPERIMENTAL_ENV := "SCRAPKEEP_EXPERIMENTAL"
var experimental_bridge: Node = null
var experimental_override := false
var staged_boot_override := false
var _menu_music: AudioStreamPlayer
var _menu_ready := false
var _gameplay_ready := false
var _park_share := 0.0
var _park_loaded := -1.0
var _park_patience := Patience.new()
var _park_asked_ms := 0
var _pending_play_action := ""
var _camp_wanted := false
# Set for as long as the game runs. The card takes its own mark away once it has faded.
var _booted_in_steps := false
const CAMP_WAIT := "Lighting the lamps"
var _pending_pilot := -1
var _pending_since_ms := 0
var _gameplay_bg_queue: Array[String] = []
var _park_scripts_total := 0
var _gameplay_bg_total := 0
var _gameplay_bg_done := 0
var _gameplay_setup_step := -1
var _building_module := false
var _reduced_motion_cached := false
var _quality_level_cached := 0
var _quality_level_pending := false
var _harpoon_script: Script
var _grip_script: Script
var _augments_script: Script


class _MenuCtx extends RefCounted:
	var events
	var tuning
	var flow: Node
	var profile: RefCounted
	var stages
	var root: Node3D
	var screen_busy: Node
	var dev := false
	var on_beat := true
	var codex: Node
	var run_log: Node
	var progress: Node
	var terrain: RefCounted
	var spawner: Node
	var build: Node
	var boss: Node
	var run
	var player
	var camera


func menu_ready() -> bool:
	return _menu_ready


func gameplay_ready() -> bool:
	return _gameplay_ready


func play_pending() -> bool:
	return _pending_pilot >= 0 or _camp_wanted or not _pending_play_action.is_empty()


func reduced_motion_on() -> bool:
	return camera.reduced_motion if camera != null else _reduced_motion_cached


func gameplay_load_progress() -> float:
	if _gameplay_ready:
		return 1.0
	var total := maxi(1, _gameplay_bg_total + GAMEPLAY_SETUP_STEPS)
	var step_done := maxi(0, _gameplay_setup_step - int(_building_module))
	return clampf(float(_gameplay_bg_done + step_done) / float(total), 0.0, 0.99)


# The one question whoever waits for the first park asks. `share` goes from 0 to 1 and never back before the title comes up
# again. `state` is
#   coming         wait on
#   ready          a launch that starts now ends with a ball that can be steered at once. Only here share is 1.
#   launch_anyway  waiting longer does not help: launch, and the cover of the launch takes the rest
# On a first start the shaders are still compiled behind the launch, so there it ends with launch_anyway.
func first_park() -> Dictionary:
	var stands: bool = _gameplay_ready and ctx.terrain.is_ready(1) and _first_ground_ready()
	var now := SimClock.display_msec()
	var loaded := gameplay_load_progress()
	if loaded != _park_loaded or _driver_busy():
		_park_patience.start()
	else:
		_park_patience.pass_time((now - _park_asked_ms) / 1000.0, false)
	_park_loaded = loaded
	_park_asked_ms = now
	var answer := park_answer(loaded, stands, _first_start, _park_patience.is_over())
	_park_share = maxf(_park_share, answer.share)
	answer.share = _park_share
	return answer


# Compiles still out. Launching now would leave them all to one standing frame.
func _driver_busy() -> bool:
	return first_draws != null and first_draws.holds_workers()


static func park_answer(loaded: float, stands: bool, compiles: bool, gives_up: bool) -> Dictionary:
	if stands and not compiles:
		return {"state": &"ready", "share": 1.0}
	var share := minf(loaded, 0.99) * (LOADED_SHARE if compiles else 1.0)
	return {"state": &"launch_anyway" if stands or gives_up else &"coming", "share": share}


func _gameplay_stage_label() -> String:
	var step := _gameplay_setup_step - int(_building_module)
	if step >= 0 and step < GAMEPLAY_STAGE_LABELS.size():
		return GAMEPLAY_STAGE_LABELS[step]
	return "Gathering gear  %d / %d" % [_gameplay_bg_done, _gameplay_bg_total]


func request_play(action := "start") -> void:
	# A supper still owed comes first: the title serves it as soon as the yard is ready, and nothing starts
	# under it once it is up.
	if flow.supper_waits() or (screens != null and screens.ending_open()):
		# Asked while the park still loads, it shows the wait a Play does; the supper follows by itself.
		if not _gameplay_ready:
			_pending_play_action = "supper"
			if screens != null:
				screens.sync_play_waiting(true, gameplay_load_progress(), _gameplay_stage_label())
		return
	if _gameplay_ready or (action == "pilot" and screens != null and screens.roster_ready()):
		_run_play_action(action)
		return
	_pending_play_action = action
	if screens != null:
		screens.sync_play_waiting(true, gameplay_load_progress(), _gameplay_stage_label())


# Prepare the roster independently of the park. A player can read or turn a pilot
# as soon as the pictures arrive, even while the run context is still absent.
func _step_roster() -> void:
	if screens == null or not _bg_loaded.has(CLASS_CARD_PATH):
		return
	if flow.state_name() == "title" and not screens.roster_ready():
		screens.prepare_card()
	if _pending_play_action == "pilot" and screens.roster_ready():
		_pending_play_action = ""
		screens.sync_play_waiting(false, 1.0)
		flow.press_start()
	if _bg_loaded.has(CLASS_PREVIEW_PATH):
		screens.prepare_preview(_bg_loaded[CLASS_PREVIEW_PATH])


# Camp goes up in short pieces on the title. Whoever wants in before it stands waits for the rest of them.
func wait_for_camp() -> bool:
	if not (_booted_in_steps or staged_boot_override) or _menu_step >= MENU_STEPS and camp_hub.built:
		return false
	_camp_wanted = true
	return true


func _step_camp() -> void:
	const FRAME_USEC := 9000
	if flow.state_name() != "title":
		_camp_wanted = false
		return
	if _menu_step < MENU_STEPS:
		if _bg_loaded.has(MENU_PATHS[_menu_step]) or _bg_queue.is_empty() and _bg_inflight.is_empty():
			_menu_step_once()
		screens.sync_play_waiting(true, 0.0, CAMP_WAIT)
		return
	var from := Time.get_ticks_usec()
	var up: bool = camp_hub.build_a_little()
	while not up and not camp_hub.only_waits() and Time.get_ticks_usec() - from < FRAME_USEC:
		up = camp_hub.build_a_little()
	screens.sync_play_waiting(not up, camp_hub.how_built(), CAMP_WAIT)
	if up:
		_camp_wanted = false
		screens.toggle_camp()


func _run_play_action(action: String) -> void:
	# A play pressed while the park loads runs before the first physics tick.
	_listen_for_progress()
	match action:
		"supper":
			# Nothing starts: the title serves the supper, and its button comes back.
			if screens != null:
				screens.sync_play_waiting(false, 1.0)
		"resume":
			if flow != null:
				continue_run()
		"camp":
			if screens != null:
				screens.toggle_camp()
		"logbook":
			if screens != null:
				screens.toggle_logbook()
		"pilot":
			if flow != null:
				flow.press_start()
		_:
			if flow != null and flow.state_name() == "title":
				launch_straight()


func use_staged_boot() -> bool:
	if staged_boot_override:
		return true
	if test_mode or AppShell.headless() or _launch_flag("--boot-sync") or _launch_flag("--dev-replay"):
		return false
	return has_meta(&"intro_hold")


func _ready() -> void:
	LayeredTextures.watch()
	# Read before the workers read scripts: a script loaded beside another waits for it.
	if _launch_flag("--boot-profile"):
		_arrivals = load("res://src/dev/frame_arrivals.gd").new()
	var timeline := AppShell.flag_value("--film-timeline=", "", true)
	if timeline != "" and OS.has_feature("editor"):
		var film = load("res://src/dev/film_timeline.gd").new()
		film.play_frames = int(timeline)
		add_child(film)
	# With the card up, Boot drives the same setup over several frames.
	if has_meta(&"intro_hold"):
		cover_park(true)
		if not AppShell.headless() and use_staged_boot() and RenderingServer.get_rendering_device() != null:
			var path := DriverCache.path()
			# The driver can rewrite a warm cache before the menu is ready.
			# Use its timestamp only for installations predating our marker.
			_cache_marker = path + ".ready"
			var launched := floori(Time.get_unix_time_from_system() - Time.get_ticks_msec() * 0.001)
			_first_start = not FileAccess.file_exists(_cache_marker) and (not FileAccess.file_exists(path) or FileAccess.get_modified_time(path) > launched)
			_boot("first_start=%s" % _first_start)
			if _first_start:
				first_draws = load(FIRST_DRAWS_PATH).new()
				add_child(first_draws)
				first_draws.ask_meshes(load(first_draws.MESHES_PATH))
		var inbox := AppShell.flag_value("--agent-play=", "", true)
		if inbox != "" and OS.has_feature("editor") and OS.has_feature("movie"):
			var controls = load("res://src/dev/agent_play.gd").new()
			controls.inbox = inbox
			add_child(controls)
			if not yard_row().is_empty():
				set_meta(&"yard_wait", true)
	else:
		prepare()


func _end_first_start() -> void:
	_first_start = false
	_show_first_draws()


func _show_first_draws() -> void:
	if first_draws == null:
		return
	first_draws.finish()
	first_draws = null
	var assets := get_node_or_null("ParkAssets")
	if assets != null:
		assets.end_covered()
	cover_park(false)


# The card and title deck cover the chase camera. Only undo our own change.
func cover_park(covered: bool) -> void:
	# Nothing covers the scene in Camp. It comes before the first park and draws itself warm behind its own black.
	covered = (covered or (first_draws != null or _going_on) and not (_looks != null and _looks.shows)) and not morning_playing()
	if covered == _park_covered:
		return
	var view := get_viewport()
	if covered and view.disable_3d:
		return
	_park_covered = covered
	view.disable_3d = covered


func prepare(report := Callable()) -> void:
	if use_staged_boot():
		_booted_in_steps = true
		var menu_tasks: Dictionary[String, Callable] = {
			"Waking the yard": _prepare_menu_core,
			"Drawing the ledger": _prepare_menu_ui,
			"Opening the yard": _prepare_menu_title,
		}
		var done := 0
		for label in menu_tasks:
			if report.is_valid():
				await report.call(label, done, menu_tasks.size())
			menu_tasks[label].call()
			done += 1
		return
	var tasks: Dictionary[String, Callable] = {
		"Waking the crew": _prepare_run,
		"Building the park": _prepare_world,
		"Stocking the workshop": _prepare_combat,
		"Fitting the cockpit": _prepare_presentation,
		"Checking controls": _prepare_controls,
		"Opening the yard": _prepare_title,
	}
	var completed := 0
	for label in tasks:
		if report.is_valid():
			await report.call(label, completed, tasks.size())
		tasks[label].call()
		completed += 1
	_menu_ready = true
	_gameplay_ready = true


func choose_save_folder() -> void:
	if test_mode:
		storage_dir = "user://test-%d" % OS.get_process_id()
		DirAccess.make_dir_recursive_absolute(storage_dir)
	elif _launch_flag("--self-play"):
		storage_dir = "user://self-play-%s" % _self_play_save()
		DirAccess.make_dir_recursive_absolute(storage_dir)
	elif sandbox:
		_save_beside(SANDBOX_DIR)
	elif tuning != null and tuning.sitting_earned():
		_save_beside("user://sitting-earned")
	elif storage_dir == "user://":
		# Whoever starts the game may have set a folder already: that one stays.
		var odd := SaveFolder.odd_flag(AppShell.cli_args())
		if odd != "":
			print("SCRAPKEEP_SAVE %s because of %s. %s plays on the real save." % [SaveFolder.DIR, odd, SaveFolder.REAL])
			_save_beside(SaveFolder.DIR)


# A save folder of its own that starts with the player's settings.
func _save_beside(dir: String) -> void:
	storage_dir = dir
	DirAccess.make_dir_recursive_absolute(storage_dir)
	var settings := storage_dir.path_join(SettingsStore.FILE)
	if not FileAccess.file_exists(settings) and FileAccess.file_exists("user://".path_join(SettingsStore.FILE)):
		DirAccess.copy_absolute("user://".path_join(SettingsStore.FILE), settings)


func _read_dev_flags() -> void:
	sandbox = sandbox or (_launch_flag(SANDBOX_FLAG) and ResourceLoader.exists(SANDBOX_PATH))
	dev = dev or sandbox or _launch_flag("--dev")
	Thunder.on = not _launch_flag(Thunder.FLAG)
	TornTools.on = not _launch_flag(TornTools.FLAG)


func _prepare_menu_core() -> void:
	_boot("ready")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not test_mode:
		AppShell.apply()
	_read_dev_flags()
	ground_behind_menu = ground_behind_menu or not test_mode
	_register_actions()
	events = GameEvents.new()
	events.name = "GameEvents"
	add_child(events)
	events.flow_changed.connect(func(state: String):
		if state == "summary":
			arm_summary_latch()
		elif state == "dead":
			_dead_c_latched = Input.is_physical_key_pressed(KEY_C)
		else:
			_dead_c_latched = false)
	tuning = Tuning.new()
	tuning.apply_cmdline("launch")
	choose_save_folder()
	if launches_fullscreen(settings_store(true).fullscreen(), Array(AppShell.cli_args())):
		set_fullscreen(true)
	apply_saved_bindings()
	ctx = _MenuCtx.new()
	ctx.dev = dev
	ctx.on_beat = not test_mode or music_leads
	ctx.stages = _chosen_table()
	ctx.events = events
	ctx.tuning = tuning
	ctx.root = self
	ctx.profile = Profile.new(storage_dir.path_join("profile.json"))
	if not ctx.profile.load_profile():
		push_warning("profile: %s" % ctx.profile.last_error)
	sitting_save_guard()
	flow = Flow.new()
	flow.name = "Flow"
	add_child(flow)
	flow.boss_row_override[Worlds.HELD_ROWS[0].id] = Worlds.HELD_BOSSES.great.merged({"script": GREAT_BOSS_PATH, "built": true}, true)
	ctx.flow = flow
	flow.setup_title(ctx)
	if not test_mode or run_store_path != "":
		flow.store = RunStore.new(run_store_path if run_store_path != "" else storage_dir.path_join("run.json"))
	events.flow_changed.connect(_on_flow_changed)
	apply_saved_display()
	_boot("menu_core")


func _prepare_menu_ui() -> void:
	screens = Screens.new()
	screens.name = "Screens"
	add_child(screens)
	screens.setup(self)
	_boot("menu_ui")


func _prepare_menu_title() -> void:
	_menu_ready = true
	flow.show_title()
	_boot("title")
	if not AppShell.flag_values(FRAME_LOG_FLAG, true).is_empty() and not test_mode:
		add_child(load(FRAME_LOG_PATH).new())
	if _launch_flag("--boot-profile"):
		_profile_first_frames()
	_begin_gameplay_bg_load()
	_start_menu_music()
	if not test_mode and _launch_flag("--self-play") and _launch_flag("--live-early-play"):
		_start_self_play()


# Let the audio driver loop the calm stem while the main thread builds the full band.
func _start_menu_music() -> void:
	if test_mode or AppShell.headless() or AudioServer.get_driver_name() == "Dummy":
		return
	var path := MusicFiles.resolve("res://assets/music_ace/title_a/calm.other.ogg")
	if path.is_empty():
		return
	var stem := AudioStreamOggVorbis.load_from_file(path)
	if stem == null:
		return
	stem.loop = true
	_menu_music = AudioStreamPlayer.new()
	_menu_music.stream = stem
	add_child(_menu_music)
	_step_menu_music(0.0)
	_menu_music.play()


func _step_menu_music(delta: float) -> void:
	var band = audio()
	var level := float(settings_store().volumes.get("Music", 0.8)) * 0.65
	if band != null and (band.sound_ready or band.muted):
		level = 0.0 if band.muted else move_toward(_menu_music.volume_linear, 0.0, delta * 1.6)
		if level <= 0.0:
			_menu_music.queue_free()
			_menu_music = null
			return
	_menu_music.volume_linear = level


func _begin_gameplay_bg_load() -> void:
	var waiting: int = flow.waiting_stage()
	if not test_mode and not AppShell.headless():
		var assets := preload("res://src/presentation/park_assets.gd").new()
		assets.name = "ParkAssets"
		add_child(assets)
		assets.start(ctx.stages, events, waiting)
		_boot("park_assets=%d" % assets.assigned_count())
	_gameplay_bg_queue.clear()
	for path in PARK_BG_PATHS:
		_gameplay_bg_queue.append(path)
	var worlds: Array = ctx.stages.worlds()
	if not worlds.is_empty():
		var key := Worlds.scenery_of(int(worlds[0]))
		if SCENERY_PATHS.has(key):
			_gameplay_bg_queue.append(SCENERY_PATHS[key])
	const MaterialSlots := preload("res://src/presentation/material_slots.gd")
	_gameplay_bg_queue.append_array(MaterialSlots.row("ground").park_surface.files(String(ctx.stages.of(1).get("map", ""))))
	if waiting > 1:
		var scenery: String = SCENERY_PATHS.get(Worlds.scenery_of(ctx.stages.world_of(waiting)), "")
		for path in [scenery] + Array(MaterialSlots.row("ground").park_surface.files(String(ctx.stages.of(waiting).get("map", "")))):
			if path != "" and path not in _gameplay_bg_queue:
				_gameplay_bg_queue.append(path)
	_park_scripts_total = _gameplay_bg_queue.size()
	for path in GAMEPLAY_BG_PATHS:
		_gameplay_bg_queue.append(path)
	# The lantern is the first thing to use these shader and texture sets.
	for role in ["steel", "enamel", "glass"]:
		_gameplay_bg_queue.append(MaterialSlots.row(role).path)
	_gameplay_bg_total = _gameplay_bg_queue.size()
	_gameplay_bg_done = 0
	_gameplay_setup_step = -1
	# Asked all at once: the player waits for these, and asked one by one each would queue behind
	# every load the world starts meanwhile.
	for path in _gameplay_bg_queue:
		if not _bg_loaded.has(path) and ResourceLoader.exists(path):
			BackgroundLoads.request(path)


func _step_gameplay_bg_load() -> void:
	if _gameplay_ready or not _menu_ready:
		return
	# The player and park can be assembled while the same loader continues
	# through combat and presentation.
	var loaded := _gameplay_bg_done == _gameplay_bg_total
	if _gameplay_setup_step < 0 and _gameplay_bg_done >= _park_scripts_total:
		_gameplay_setup_step = 0
	if _gameplay_setup_step >= 0 and (_gameplay_setup_step < 2 or loaded):
		_run_gameplay_setup_step()
	if loaded:
		if play_pending() and not _gameplay_ready and screens != null:
			screens.sync_play_waiting(true, gameplay_load_progress(), _gameplay_stage_label())
		return
	while not _gameplay_bg_queue.is_empty():
		var path := _gameplay_bg_queue[0]
		if _bg_loaded.has(path):
			BackgroundLoads.drop(path)
		elif ResourceLoader.exists(path):
			match BackgroundLoads.status(path):
				ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					break
				ResourceLoader.THREAD_LOAD_LOADED:
					_bg_loaded[path] = BackgroundLoads.take(path)
					_boot("loaded " + path.get_file())
				_:
					BackgroundLoads.drop(path)
					var fallback: Resource = BackgroundLoads.scan(path) if BackgroundLoads.is_scan(path) else load(path)
					if fallback != null:
						_bg_loaded[path] = fallback
		_gameplay_bg_queue.pop_front()
		_gameplay_bg_done += 1
	if play_pending() and screens != null:
		screens.sync_play_waiting(true, gameplay_load_progress(), _gameplay_stage_label())
	if _gameplay_bg_queue.is_empty():
		_boot("bg_scripts_loaded")
		# Read the workshop and pause menu while we build the world.
		for step in RUN_MENU_STEPS:
			_bg_queue.append(MENU_PATHS[step])


func _run_gameplay_setup_step() -> void:
	if _building_module:
		return
	var step := _gameplay_setup_step
	_gameplay_setup_step += 1
	match step:
		0:
			_setup_gameplay_run()
		1:
			_building_module = true
			await _setup_gameplay_world()
			_building_module = false
		2:
			_setup_gameplay_combat()
		3:
			_setup_gameplay_build()
		4:
			_building_module = true
			await _setup_gameplay_presentation()
			if not test_mode and not AppShell.headless():
				await get_tree().process_frame
			_building_module = false
		5:
			_setup_gameplay_controls()
			_finish_gameplay_ready()


func _setup_gameplay_run() -> void:
	var profile_obj = ctx.profile
	var stages_obj = ctx.stages
	run = _take_script(RUN_STATE_PATH).new(events, _session_seed)
	run.bot_driven = bot_driven
	player = _take_script(PLAYER_BALL_PATH).new()
	player.name = "Player"
	add_child(player)
	player.setup(tuning, events, Vector3(0.0, 60.0, 0.0))
	player.look_for_aim = _look_for_aim
	# A ball put somewhere else starts with the view's own keys.
	player.body().teleporting.connect(_held_frame.clear)
	player.shockwave.connect(_on_shockwave)
	player.set_frozen(true)
	camera = _take_script(CHASE_CAMERA_PATH).new()
	camera.name = "ChaseCamera"
	add_child(camera)
	camera.setup(player, tuning)
	camera.apply_look_settings(settings_store())
	# The opaque menu covers the chase view. Draw each addition as it arrives
	# so the first park does not submit every surface on the reveal frame.
	cover_park(false)
	beacon = _take_script(BEACON_PATH).new()
	beacon.name = "Beacon"
	add_child(beacon)
	beacon.setup()
	ctx = _take_script(CONTEXT_PATH).new(hit_stop)
	ctx.dev = dev
	ctx.on_beat = not test_mode or music_leads
	ctx.stages = stages_obj
	ctx.events = events
	ctx.run = run
	ctx.tuning = tuning
	ctx.player = player
	ctx.camera = camera
	ctx.root = self
	ctx.rng.seed = SEED
	ctx.flow = flow
	ctx.profile = profile_obj
	flow.ctx = ctx
	opening = _take_script(OPENING_PATH).new()
	add_child(opening)
	opening.setup(self)
	var pilot_story := _take_script(PILOT_STORY_PATH)
	codex = _take_script(CODEX_PATH).new()
	add_child(codex)
	codex.setup(events, run, flow, storage_dir)
	codex.declare_story_entries(pilot_story.call("codex_declarations"))
	codex.set_story_hooks(pilot_story.get("entry_visible"), pilot_story.get("synthesis_margin"))
	ctx.codex = codex
	run_log = _take_script(RUN_LOG_PATH).new()
	add_child(run_log)
	run_log.setup(events, run, player, codex, storage_dir)
	ctx.run_log = run_log
	_start_hit_log()
	_start_run_telemetry()
	run_moments = _take_script(RUN_MOMENTS_PATH).new()
	add_child(run_moments)
	run_moments.setup(events, run, player, flow, ctx.stages, storage_dir)
	progress = _take_script(PROGRESS_PATH).new()
	progress.name = "Progress"
	add_child(progress)
	progress.set_story_chapter_hook(func(trigger_id: String, profile): return pilot_story.call("chapters_matching_trigger", trigger_id, profile, codex))
	ctx.progress = progress
	events.run_started.connect(func(_class_id: String): open_board_items())
	_boot("bg_run")


func _setup_gameplay_world() -> void:
	world = _take_script(WORLD_PATH).new()
	add_child(world)
	var spread := not test_mode and not AppShell.headless()
	await world.setup(ctx, spread)
	var start_worlds: Array = ctx.stages.worlds()
	var initial_world: int = int(start_worlds[0]) if not start_worlds.is_empty() else 1
	if spread:
		await get_tree().process_frame
	_ensure_world_scenery(initial_world)
	world.lead_stood.connect(_on_lead_stood)
	_prepare_waiting_park()
	ctx.events.stage_entered.connect(_dispatch_scenery_stage_entered)
	ctx.events.world_entered.connect(_ensure_world_scenery)
	ctx.events.warden_engaged.connect(_ensure_next_world_scenery)
	ctx.events.flow_changed.connect(_on_flow_changed_world_hooks)
	if spread:
		await get_tree().process_frame
	_take_script(WORLD_LOOK_PATH).call("hook", ctx)
	_take_script(WORLD_FX_PATH).call("hook", ctx)
	ctx.events.run_started.connect(_ensure_bake_warm.unbind(1))
	ctx.events.world_entered.connect(_ensure_bake_warm.unbind(1))
	_boot("bg_world")


# The park a saved run goes on in is built behind the title, before the first one. Whoever looks at the pilots is about
# to start a new run, and then the first one leads.
func _prepare_waiting_park() -> void:
	if test_mode or world == null or world.terrain == null or ctx.get("terrain") == null:
		return
	var stage := 0
	match flow.state_name():
		"title":
			stage = flow.waiting_stage()
		"class_select" when flow.continue_ready:
			stage = 1
		_:
			return
	if stage > 0:
		_ensure_world_scenery(ctx.stages.world_of(stage))
	world.lead_behind_title(stage)


# Then the machines in it. The park can stand before anyone is there to make them.
func _on_lead_stood(stage: int) -> void:
	if flow.state_name() != "title" or stage <= 0 or stage != flow.waiting_stage():
		return
	if not is_instance_valid(_park_ahead):
		work_ahead(stage)
	var warm := get_node_or_null("BakeWarm")
	if warm != null:
		warm.prepare_park(stage)


func _setup_gameplay_combat() -> void:
	combat = _module(_take_script(COMBAT_PATH))
	_boot("bg_combat")


func _setup_gameplay_build() -> void:
	build = _module(_take_script(BUILD_PATH))
	if not test_mode and not AppShell.headless():
		_ensure_bake_warm()
		if world.park_stands(flow.waiting_stage()):
			_on_lead_stood(flow.waiting_stage())
	events.run_started.connect(_apply_player_run_options)
	events.stage_entered.connect(func(_stage: int, _retry: bool): sync_wave3_hooks())
	if test_mode:
		_ensure_boss()
	else:
		_declare_boss_codex()
		events.stage_entered.connect(func(_stage: int, _retry: bool): _ensure_boss())
	_boot("bg_build")


func _setup_gameplay_presentation() -> void:
	ctx.screen_busy = _take_script(SCREEN_BUSY_PATH).new()
	add_child(ctx.screen_busy)
	ctx.screen_busy.setup(ctx)
	if screens != null:
		screens.bind_screen_busy()
	var module: Node = _take_script(PRESENTATION_PATH).new()
	add_child(module)
	await module.setup(ctx, not test_mode and not AppShell.headless())
	presentation = module
	if presentation != null and presentation.juice != null:
		presentation.juice.localized_stop_sink = localized_hit_stop
	if screens != null:
		screens.on_title_stage_ready()
	if _quality_level_pending:
		set_quality(_quality_level_cached)
	assert(ctx.terrain != null, "world.setup(ctx) must set ctx.terrain")
	assert(ctx.spawner != null, "combat.setup(ctx) must set ctx.spawner")
	player.struck.connect(func(enemy: Node3D, kind: String, force: float): ctx.spawner.strike(enemy, kind, force))
	player.crush_check = func(enemy: Node3D, kind: String, force: float) -> bool:
		if ctx.spawner == null or not ctx.spawner.has_method("would_crush"):
			flow.warn_once("would_crush", "game: spawner has no would_crush(); crush pass-through is off")
			return false
		return ctx.spawner.would_crush(enemy, kind, force)
	_boot("bg_presentation")


func _setup_gameplay_controls() -> void:
	flow.bind_gameplay(ctx, beacon)
	hud = _take_script(HUD_PATH).new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(self, screens.ui_profile)
	if screens != null:
		screens.bind_hud()
		screens.bind_run_moments()
	_listen_for_tunes()
	radio_deck = _take_script(RADIO_DECK_PATH).new()
	radio_deck.name = "RadioDeck"
	add_child(radio_deck)
	radio_deck.setup(self)
	launch_take = _take_script(LAUNCH_TAKE_PATH).new()
	add_child(launch_take)
	if not test_mode and not AppShell.headless():
		launch_take.prepare_swipe()
		launch_take.first_start = _first_start
	launch_take.finished.connect(_on_take_finished)
	launch_take.settling_changed.connect(_on_settling_changed)
	launch_take.driver_busy = _driver_busy
	_add_next_morning(_take_script(NEXT_MORNING_PATH))
	notes = _take_script(FIELD_NOTES_PATH).new()
	notes.name = "FieldNotes"
	add_child(notes)
	notes.setup(self)
	panel = _take_script(TUNING_PANEL_PATH).new()
	panel.name = "TuningPanel"
	add_child(panel)
	panel.setup(tuning)
	var drawer: CanvasLayer = _take_script(PANEL_DRAWER_PATH).new()
	add_child(drawer)
	drawer.setup(self, panel)
	var auto_pause: Node = _take_script(AUTO_PAUSE_PATH).new()
	add_child(auto_pause)
	auto_pause.setup(self)
	if test_mode:
		run_menu_modules()
	else:
		events.flow_changed.connect(func(state: String):
			if state != "title":
				run_menu_modules())
		events.run_started.connect(func(_class_id: String): run_menu_modules())
	if not test_mode:
		keyboard = _take_script(INTENT_PATH).get("Keyboard").new()
		keyboard.tuning = tuning
		keyboard.enabled = false
		player.source = keyboard
	if ctx.terrain.is_ready(1):
		_park_on_title_ground(1)
	else:
		camera.snap(ctx.terrain.entry_heading(1))
		ctx.terrain.stage_built.connect(_park_on_title_ground)
	_attach_experimental()
	_boot("bg_controls")


func _finish_gameplay_ready() -> void:
	_gameplay_ready = true
	_gameplay_setup_step = -1
	set_reduced_motion(_reduced_motion_cached)
	set_reduce_flashes(FlashGuard.on, FlashGuard.soft)
	_boot("gameplay_ready")
	if not test_mode:
		_menu_wait = MENU_MODULES_FRAMES_APART
		for step in range(RUN_MENU_STEPS, MENU_STEPS):
			_bg_queue.append(MENU_PATHS[step])
		if presentation.title_stage != null:
			_prepare_chase_view()
		elif flow.state_name() == "title":
			_restore_title()
	if screens != null:
		screens.sync_play_waiting(false, 1.0)
	if _launch_flag("--self-play") and not test_mode and not _launch_flag("--live-early-play"):
		_start_self_play()
	if _launch_flag(SITTING_NOTES_FLAG) and not test_mode:
		var sitting_notes: Node = load(SITTING_NOTES_PATH).new()
		sitting_notes.game = self
		add_child(sitting_notes)
	if dev and not test_mode:
		load("res://src/dev/dev_console.gd").hook(self)
	if not yard_row().is_empty():
		load(YARD_PATH).hook(self, yard_row(), int(AppShell.flag_value("--yard-seed=", "1", true)))
		return
	if _pending_pilot >= 0:
		var index := _pending_pilot
		_pending_pilot = -1
		if flow.state_name() == "class_select":
			pick_pilot(index)
	elif not _pending_play_action.is_empty():
		var action := _pending_play_action
		_pending_play_action = ""
		_run_play_action(action)


func _restore_title() -> void:
	var staged := not test_mode and not AppShell.headless()
	if staged:
		# Show the dawn menu before asking the renderer for a new 3D viewport.
		await RenderingServer.frame_post_draw
		if flow.state_name() != "title":
			return
	await presentation.prepare_title(staged)
	if presentation.title_stage != null:
		presentation.title_stage.set_reduced_motion(reduced_motion_on())
		screens.on_title_stage_ready()


func _prepare_chase_view() -> void:
	# Pay for the first chase-camera render while the finished title deck
	# covers it. Leave the viewport alone if the player has moved on.
	await RenderingServer.frame_post_draw
	if not _park_covered or launch_take.busy() or not presentation.title_stage.active:
		return
	cover_park(false)
	await RenderingServer.frame_post_draw
	if not launch_take.busy() and presentation.title_stage.active:
		cover_park(true)


func _prepare_run() -> void:
	_boot("ready")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not test_mode:
		AppShell.apply()
	_read_dev_flags()
	# Replays need the tick clock before the title park chooses how to build.
	if dev and _launch_flag("--dev-replay"):
		SimClock.ticks = true
	ground_behind_menu = ground_behind_menu or not test_mode
	_register_actions()
	events = GameEvents.new()
	events.name = "GameEvents"
	add_child(events)
	events.flow_changed.connect(func(state: String):
		if state == "summary":
			arm_summary_latch()
		elif state == "dead":
			_dead_c_latched = Input.is_physical_key_pressed(KEY_C)
		else:
			_dead_c_latched = false)
	run = (load(RUN_STATE_PATH) as Script).new(events, _session_seed)
	run.bot_driven = bot_driven
	tuning = Tuning.new()
	tuning.apply_cmdline("launch")

	player = (load(PLAYER_BALL_PATH) as Script).new()
	player.name = "Player"
	add_child(player)
	player.setup(tuning, events, Vector3(0.0, 60.0, 0.0))
	player.look_for_aim = _look_for_aim
	# A ball put somewhere else starts with the view's own keys.
	player.body().teleporting.connect(_held_frame.clear)
	player.shockwave.connect(_on_shockwave)

	camera = (load(CHASE_CAMERA_PATH) as Script).new()
	camera.name = "ChaseCamera"
	add_child(camera)
	camera.setup(player, tuning)

	beacon = (load(BEACON_PATH) as Script).new()
	beacon.name = "Beacon"
	add_child(beacon)
	beacon.setup()

	ctx = (load(CONTEXT_PATH) as Script).new(hit_stop)
	ctx.dev = dev
	ctx.on_beat = not test_mode or music_leads
	ctx.stages = _chosen_table()
	ctx.events = events
	ctx.run = run
	ctx.tuning = tuning
	ctx.player = player
	ctx.camera = camera
	ctx.root = self
	ctx.rng.seed = SEED
	flow = Flow.new()
	flow.name = "Flow"
	add_child(flow)
	flow.boss_row_override[Worlds.HELD_ROWS[0].id] = Worlds.HELD_BOSSES.great.merged({"script": GREAT_BOSS_PATH, "built": true}, true)
	ctx.flow = flow
	opening = (load(OPENING_PATH) as Script).new()
	add_child(opening)
	opening.setup(self)
	choose_save_folder()
	if launches_fullscreen(settings_store(true).fullscreen(), Array(AppShell.cli_args())):
		set_fullscreen(true)
	apply_saved_bindings()
	camera.apply_look_settings(settings_store())
	var pilot_story := load(PILOT_STORY_PATH) as Script
	codex = (load(CODEX_PATH) as Script).new()
	add_child(codex)
	codex.setup(events, run, flow, storage_dir)
	codex.declare_story_entries(pilot_story.call("codex_declarations"))
	codex.set_story_hooks(pilot_story.get("entry_visible"), pilot_story.get("synthesis_margin"))
	ctx.codex = codex
	run_log = (load(RUN_LOG_PATH) as Script).new()
	add_child(run_log)
	run_log.setup(events, run, player, codex, storage_dir)
	ctx.run_log = run_log
	_start_hit_log()
	_start_run_telemetry()
	run_moments = (load(RUN_MOMENTS_PATH) as Script).new()
	add_child(run_moments)
	run_moments.setup(events, run, player, flow, ctx.stages, storage_dir)
	ctx.profile = Profile.new(storage_dir.path_join("profile.json"))
	if not ctx.profile.load_profile():
		push_warning("profile: %s" % ctx.profile.last_error)
	sitting_save_guard()
	progress = (load(PROGRESS_PATH) as Script).new()
	progress.name = "Progress"
	add_child(progress)
	progress.set_story_chapter_hook(func(trigger_id: String, profile): return pilot_story.call("chapters_matching_trigger", trigger_id, profile, codex))
	ctx.progress = progress
	events.run_started.connect(func(_class_id: String): open_board_items())

	_boot("modules")


func _prepare_world() -> void:
	world = _module(load(WORLD_PATH) as Script)
	_boot("world")

	var start_worlds: Array = ctx.stages.worlds()
	var initial_world: int = int(start_worlds[0]) if not start_worlds.is_empty() else 1
	_ensure_world_scenery(initial_world)
	ctx.events.stage_entered.connect(_dispatch_scenery_stage_entered)
	ctx.events.world_entered.connect(_ensure_world_scenery)
	ctx.events.warden_engaged.connect(_ensure_next_world_scenery)
	ctx.events.flow_changed.connect(_on_flow_changed_world_hooks)
	(load(WORLD_LOOK_PATH) as Script).call("hook", ctx)
	(load(WORLD_FX_PATH) as Script).call("hook", ctx)
	ctx.events.run_started.connect(_ensure_bake_warm.unbind(1))
	ctx.events.world_entered.connect(_ensure_bake_warm.unbind(1))
	_boot("world_hooks")
	combat = _module(load(COMBAT_PATH) as Script)
	_boot("combat")


func _prepare_combat() -> void:
	build = _module(load(BUILD_PATH) as Script)
	events.run_started.connect(_apply_player_run_options)
	events.stage_entered.connect(func(_stage: int, _retry: bool): sync_wave3_hooks())
	if test_mode:
		_ensure_boss()
	else:
		_declare_boss_codex()
		events.stage_entered.connect(func(_stage: int, _retry: bool): _ensure_boss())
	_boot("build_boss")


func _prepare_presentation() -> void:
	ctx.screen_busy = (load(SCREEN_BUSY_PATH) as Script).new()
	add_child(ctx.screen_busy)
	ctx.screen_busy.setup(ctx)
	presentation = _module(load(PRESENTATION_PATH) as Script)
	if presentation != null and presentation.juice != null:
		presentation.juice.localized_stop_sink = localized_hit_stop
	_boot("presentation")
	apply_saved_display()
	assert(ctx.terrain != null, "world.setup(ctx) must set ctx.terrain")
	assert(ctx.spawner != null, "combat.setup(ctx) must set ctx.spawner")
	player.struck.connect(func(enemy: Node3D, kind: String, force: float): ctx.spawner.strike(enemy, kind, force))
	player.crush_check = func(enemy: Node3D, kind: String, force: float) -> bool:
		if ctx.spawner == null or not ctx.spawner.has_method("would_crush"):
			flow.warn_once("would_crush", "game: spawner has no would_crush(); crush pass-through is off")
			return false
		return ctx.spawner.would_crush(enemy, kind, force)

	flow.setup(ctx, beacon)
	flow.piece_in_reach = build.racks.in_reach
	combat.stall_near = build.racks.open_near
	if not test_mode or run_store_path != "":
		flow.store = RunStore.new(run_store_path if run_store_path != "" else storage_dir.path_join("run.json"))
	events.flow_changed.connect(_on_flow_changed)

	_boot("flow")


func _prepare_controls() -> void:
	hud = (load(HUD_PATH) as Script).new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(self)
	screens = Screens.new()
	screens.name = "Screens"
	add_child(screens)
	screens.setup(self)
	_listen_for_tunes()
	radio_deck = (load(RADIO_DECK_PATH) as Script).new()
	radio_deck.name = "RadioDeck"
	add_child(radio_deck)
	radio_deck.setup(self)
	launch_take = (load(LAUNCH_TAKE_PATH) as Script).new()
	add_child(launch_take)
	launch_take.finished.connect(_on_take_finished)
	launch_take.settling_changed.connect(_on_settling_changed)
	launch_take.driver_busy = _driver_busy
	_add_next_morning(load(NEXT_MORNING_PATH))
	notes = (load(FIELD_NOTES_PATH) as Script).new()
	notes.name = "FieldNotes"
	add_child(notes)
	notes.setup(self)
	panel = (load(TUNING_PANEL_PATH) as Script).new()
	panel.name = "TuningPanel"
	add_child(panel)
	panel.setup(tuning)
	var drawer: CanvasLayer = load(PANEL_DRAWER_PATH).new()
	add_child(drawer)
	drawer.setup(self, panel)
	var auto_pause: Node = load(AUTO_PAUSE_PATH).new()
	add_child(auto_pause)
	auto_pause.setup(self)
	if test_mode:
		run_menu_modules()
	else:
		events.flow_changed.connect(func(state: String):
			if state != "title":
				run_menu_modules())
		events.run_started.connect(func(_class_id: String): run_menu_modules())

	if not test_mode:
		keyboard = (load(INTENT_PATH) as Script).get("Keyboard").new()
		keyboard.tuning = tuning
		keyboard.enabled = false
		player.source = keyboard
	if ctx.terrain.is_ready(1):
		_park_on_title_ground(1)
	else:
		camera.snap(ctx.terrain.entry_heading(1))
		ctx.terrain.stage_built.connect(_park_on_title_ground)
	_boot("ui")


func _prepare_title() -> void:
	_attach_experimental()
	flow.show_title()
	_boot("title")
	if not test_mode:
		_menu_wait = MENU_MODULES_FRAMES_APART
		_bg_queue = [MENU_PATHS[0], MENU_PATHS[1], BAKE_WARM_PATH, BOSS_PATH, MENU_PATHS[2], MENU_PATHS[3]]
	if _launch_flag("--self-play") and not test_mode:
		_start_self_play()
	if _launch_flag(SITTING_NOTES_FLAG) and not test_mode:
		var sitting_notes: Node = load(SITTING_NOTES_PATH).new()
		sitting_notes.game = self
		add_child(sitting_notes)
	if not AppShell.flag_values(FRAME_LOG_FLAG, true).is_empty() and not test_mode:
		add_child(load(FRAME_LOG_PATH).new())
	if dev and not test_mode:
		load("res://src/dev/dev_console.gd").hook(self)
	if _launch_flag("--boot-profile"):
		_profile_first_frames()


func _profile_first_frames() -> void:
	for frame in 5:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		_boot("frame %d" % (frame + 1))
	var last := Time.get_ticks_usec()
	var compiled := int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))
	_arrivals.watch(get_tree())
	while not _gameplay_ready and is_inside_tree():
		await RenderingServer.frame_pre_draw
		var start := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var count := int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))
		if now - last > 50000:
			_boot("menu frame gap=%d draw=%d surface=%d" % [now - last, now - start, count - compiled])
		if now - last > 1000000:
			_boot("long frame " + _arrivals.told())
		_arrivals.begin()
		last = now
		compiled = count


func run_menu_modules() -> void:
	while _menu_step < RUN_MENU_STEPS:
		_menu_step_once()


func menu_modules() -> void:
	while _menu_step < MENU_STEPS:
		_menu_step_once()


func _menu_step_once() -> void:
	if _menu_step >= MENU_STEPS:
		return
	var started := Time.get_ticks_msec()
	var step := _menu_step
	_menu_step += 1
	var script: Script = _menu_script(step)
	var loaded := Time.get_ticks_msec()
	match step:
		0:
			add_child(script.new())
		1:
			add_child(script.new())
		2:
			var hub = script.new()
			camp_hub = hub
			add_child(hub)
			hub.setup(self)
			hub.camp_store = ctx.profile
			camp_morning = _take_script(CAMP_MORNING_PATH).new()
			add_child(camp_morning)
			camp_morning.setup(hub, self)
			camp_morning.darkened.connect(_raise_first_park)
			hub.guests.append(CAMP_ANSWERS)
		3:
			script.watch(self)
	_boot("menu_modules step %d: script %d ms, main-thread build %d ms" % [step, loaded - started, Time.get_ticks_msec() - loaded])


func _menu_script(step: int) -> Script:
	return _take_script(MENU_PATHS[step])


func _start_hit_log() -> void:
	var path := AppShell.flag_value("--hit-log=", "", true)
	if path == "" or not OS.has_feature("editor"):
		return
	var hit_log: Node = (load(HIT_LOG_PATH) as Script).new()
	add_child(hit_log)
	hit_log.setup(events, run, player, path)


# Release builds leave the recorder out, so there it is never found.
func _start_run_telemetry() -> void:
	var wanted := _launch_flag("--telemetry") or _launch_flag("--dev") or _launch_flag("--sandbox")
	if not wanted or _launch_flag("--no-telemetry") or not ResourceLoader.exists(RUN_TELEMETRY_PATH):
		return
	var recorder: Node = (load(RUN_TELEMETRY_PATH) as Script).new()
	add_child(recorder)
	recorder.setup(self)


func _take_script(path: String) -> Script:
	if _bg_loaded.has(path):
		return _bg_loaded[path] as Script
	if _bg_inflight == path:
		_bg_inflight = ""
		var threaded: Script = BackgroundLoads.take(path) as Script
		if threaded != null:
			_bg_loaded[path] = threaded
			return threaded
	var script: Script = load(path) as Script
	if script != null:
		_bg_loaded[path] = script
	return script


func _settle_bg_loads() -> void:
	for path in _gameplay_bg_queue:
		BackgroundLoads.drop(path)
	_gameplay_bg_queue.clear()
	BackgroundLoads.drop(_bg_inflight)
	_bg_inflight = ""
	_bg_queue.clear()
	BackgroundLoads.drop_claims(_scenery_asked)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_settle_bg_loads()


func workshop() -> Node:
	run_menu_modules()
	return get_node("Workshop")


func _step_menu_modules_later() -> void:
	if not _gameplay_ready and _gameplay_bg_done < _gameplay_bg_total:
		return
	if not _bg_inflight.is_empty():
		match BackgroundLoads.status(_bg_inflight):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				pass
			ResourceLoader.THREAD_LOAD_LOADED:
				_bg_loaded[_bg_inflight] = BackgroundLoads.take(_bg_inflight)
				_bg_inflight = ""
			_:
				BackgroundLoads.drop(_bg_inflight)
				_bg_inflight = ""
	if _bg_inflight.is_empty():
		while not _bg_queue.is_empty():
			var next_path: String = _bg_queue.pop_front()
			if _bg_loaded.has(next_path) or not ResourceLoader.exists(next_path):
				continue
			if ResourceLoader.has_cached(next_path):
				_bg_loaded[next_path] = load(next_path)
				continue
			BackgroundLoads.request(next_path)
			_bg_inflight = next_path
			break
	if _gameplay_ready and _menu_step >= MENU_STEPS and flow != null and flow.state_name() in ["title", "class_select"] and camp_hub != null and _bg_inflight.is_empty():
		camp_hub.build_a_little()
	if not _gameplay_ready or _menu_wait < 0 or _menu_step >= MENU_STEPS:
		return
	if get_tree().root.get_node_or_null("Boot") != null:
		return
	var path: String = MENU_PATHS[_menu_step]
	if _bg_inflight == path:
		return
	if _bg_loaded.has(path) or _bg_inflight.is_empty():
		_menu_wait -= 1
		if _menu_wait > 0:
			return
		_menu_step_once()
		_menu_wait = MENU_MODULES_FRAMES_APART


func _ensure_world_scenery(world_id: int) -> void:
	var key := Worlds.scenery_of(world_id)
	if key == "" or not SCENERY_PATHS.has(key) or _hooked_scenery.has(key):
		return
	var path: String = SCENERY_PATHS[key]
	var script := BackgroundLoads.take_claimed(_scenery_asked, path) as Script
	if script == null:
		script = load(path) as Script
	if script == null:
		return
	_hooked_scenery[key] = script
	script.call("hook", ctx, false)
	if key == "spillway_scenery" and camera != null and camera.reduced_motion:
		script.call("set_water_calm", true)


# Asked for as the park before it begins: read as the Warden's fight starts, one picture waits for it.
func _read_next_world_scenery(stage: int) -> void:
	@warning_ignore("unsafe_method_access")
	if ctx.terrain == null or stage < 1 or stage >= ctx.terrain.maps.size():
		return
	@warning_ignore("unsafe_method_access")
	var key := Worlds.scenery_of(int(ctx.stages.world_of(stage + 1)))
	if SCENERY_PATHS.has(key) and not _hooked_scenery.has(key):
		BackgroundLoads.claim(_scenery_asked, SCENERY_PATHS[key])


func hooked_scenery() -> Array:
	return _hooked_scenery.keys()


func _dispatch_scenery_stage_entered(stage: int, retry: bool) -> void:
	if ctx == null or ctx.stages == null:
		return
	_ensure_world_scenery(ctx.stages.world_of(stage))
	_read_next_world_scenery(stage)
	for key in _hooked_scenery:
		var script: Script = _hooked_scenery[key]
		if script != null:
			script.call("on_stage_entered", stage, retry, ctx)
	# A lost fight brings the same park back, and the next one is still ahead. A saved run comes back that way too, into
	# the very park that was prepared.
	if not retry or stage == _ahead_stage:
		if _going_on:
			_park_ahead_used = _park_ahead
			_park_ahead = null
		_drop_work_ahead()
	# Read here, under the cover, and held: the work itself begins as the Warden wakes.
	if _ahead_script == null:
		_ahead_script = load(PARK_AHEAD_PATH)
	if ctx.terrain != null:
		load(FAR_LAND_PATH).stand(ctx.terrain.geometry_root(stage), String(ctx.stages.of(stage).get("map", "")), ctx.terrain.environment)
		if ctx.terrain.has_signal("stage_built") and not ctx.terrain.stage_built.is_connected(_stand_land_ahead):
			ctx.terrain.stage_built.connect(_stand_land_ahead)


# The next park is up behind the fight here. Its far land follows now, so that it is there when the ball comes.
func _stand_land_ahead(stage: int) -> void:
	if run != null and stage == run.stage + 1 and flow != null and flow.in_play():
		load(FAR_LAND_PATH).stand_ahead(ctx.terrain.geometry_root(stage), String(ctx.stages.of(stage).get("map", "")))
		work_ahead(stage)


func work_ahead(stage: int) -> void:
	_drop_work_ahead()
	_ahead_stage = stage
	var map = ctx.terrain.map_for(stage) if ctx.terrain.has_method("map_for") else null
	var assets = presentation.get("hero_assets") if presentation != null else null
	if map != null and map.has_method("warden_spec") and is_instance_valid(assets):
		var row: Dictionary = ctx.stages.of(stage)
		var spec: Dictionary = map.warden_spec()
		spec["variant"] = String(row.get("warden_variant", ""))
		_park_ahead = load(PARK_AHEAD_PATH).begin(self, assets, String(row.get("map", "")), String(row.get("warden_family", "")), spec, _covers_park)


# Whether a picture lies over the park, or over the title while a park is waited for.
func _covers_park() -> bool:
	return _cover_shut or (launch_take != null and launch_take.covering())


# Whether a picture that stands would be felt: in a park and through the whole of a win, unless a cover lies over it.
# A pause stops this node, so it leaves the answer as it was.
func _ball_rolls() -> bool:
	return flow != null and (flow.in_play() or flow.state == flow.VICTORY) and not _covers_park()


func _drop_work_ahead() -> void:
	if is_instance_valid(_park_ahead):
		_park_ahead.queue_free()
	_park_ahead = null


# Whether the land beyond this park stands to the horizon.
func far_land_stands() -> bool:
	var land: Node = ctx.terrain.geometry_root(run.stage).get_node_or_null("FarLand")
	return land == null or not land.is_pending()


func _ensure_next_world_scenery(stage: int) -> void:
	if ctx == null or ctx.stages == null or ctx.terrain == null:
		return
	if stage >= 1 and stage < ctx.terrain.maps.size():
		_ensure_world_scenery(ctx.stages.world_of(stage + 1))


func _on_flow_changed_world_hooks(state: String) -> void:
	if _first_start and state not in ["title", "class_select"] and launch_take != null and not launch_take.busy():
		_end_first_start()
	if state == "gates" and ctx != null and ctx.run != null:
		_ensure_next_world_scenery(ctx.run.stage)


# quirk: unused: only tools/gpu_baseline.gd calls it. A computer without a card can't hold every material at once.
func skip_bake_warm() -> void:
	_bake_warm_hooked = true


func _ensure_bake_warm() -> void:
	if _bake_warm_hooked or ctx == null:
		return
	_bake_warm_hooked = true
	var script: Script = _take_script(BAKE_WARM_PATH)
	if script == null:
		return
	script.call("hook", ctx)


func _declare_boss_codex() -> void:
	if ctx == null or ctx.codex == null or not ctx.codex.has_method("declare") or not ResourceLoader.exists(BOSS_CODEX_PATH):
		return
	var entries_script: Script = load(BOSS_CODEX_PATH) as Script
	if entries_script == null:
		return
	for entry in entries_script.call("all"):
		var declared: Dictionary = entry.duplicate()
		declared["category"] = entries_script.get("CATEGORY")
		ctx.codex.declare(declared)


func _ensure_boss() -> void:
	if _boss_ready or ctx == null:
		return
	_boss_ready = true
	if ResourceLoader.exists(BOSS_PATH):
		var script := _take_script(BOSS_PATH)
		if script != null:
			_boss = _module(script)


func _park_on_title_ground(stage: int) -> void:
	if stage != 1:
		return
	if ctx.terrain.stage_built.is_connected(_park_on_title_ground):
		ctx.terrain.stage_built.disconnect(_park_on_title_ground)
	if flow.in_play():
		return
	if _menu_step >= MENU_STEPS and camp_hub != null and camp_hub.get("walking") == true:
		return
	player.reset_to(ctx.terrain.spawn_point(1))
	camera.snap(ctx.terrain.entry_heading(1))


func _attach_experimental() -> void:
	if not experimental_override and (test_mode or not _experimental_asked() or not load(EXPERIMENTAL_BRIDGE).is_enabled()):
		return
	experimental_bridge = load(EXPERIMENTAL_BRIDGE).new()
	experimental_bridge.name = "ExperimentalLiveRunBridge"
	add_child(experimental_bridge)
	experimental_bridge.register_services(_experimental_services())
	experimental_bridge.bridge_fact_emitted.connect(_on_experimental_fact)
	experimental_bridge.attach_live(ctx)


static func _experimental_services() -> Dictionary:
	var eco_script: Script = load("res://src/experimental/ecology_actors.gd")
	var dir_script: Script = load("res://src/experimental/adversity_director.gd")
	var enc_script: Script = load("res://src/experimental/encounter_engine.gd")
	var sp_script: Script = load("res://src/experimental/dynamic_setpieces.gd")
	var actors_script: Script = load("res://src/experimental/live_world_actors.gd")
	var audio_bank: Script = load("res://src/presentation/experimental_audio_bank.gd")
	return {
		"world_profiles": [
			{"director_path": dir_script.DEFAULT_CONFIG_PATH, "encounter_path": enc_script.DEFAULT_CATALOG_PATH},
			{"director_path": dir_script.DIG_CONFIG_PATH, "encounter_path": enc_script.DIG_CATALOG_PATH},
			{"director_path": dir_script.HIGHDRAFT_CONFIG_PATH, "encounter_path": enc_script.HIGHDRAFT_CATALOG_PATH},
		],
		"chunk_scenes": [
			"res://src/experimental/smelter_crane_chunk.tscn",
			"res://src/experimental/compactor_canyon_chunk.tscn",
			"res://src/experimental/orbital_graveyard_chunk.tscn",
		],
		"audio_bank": audio_bank,
		"ecology_factory": func(tags): return eco_script.new(tags),
		"director_factory": func(seed_val, biome, threat, cfg): return dir_script.new(seed_val, biome, threat, cfg),
		"encounter_factory": func(seed_val, cat): return enc_script.new(seed_val, cat),
		"setpiece_factory": func(): return sp_script.new(),
		"live_actors_factory": func(): return actors_script.new(),
		"foundation_builder": _build_experimental_chunk_foundation,
	}


static func _build_experimental_chunk_foundation(holder: Node3D, site: Dictionary) -> void:
	var bridge_script: Script = load(EXPERIMENTAL_BRIDGE)
	var craft_meshes: Script = load("res://src/presentation/craft/camp_craft_meshes.gd")
	var lookdev: Script = load("res://src/presentation/craft/craft_lookdev.gd")
	var half_m := float(bridge_script.CHUNK_FOOTPRINT_HALF_M)
	var margin_m := float(bridge_script.CHUNK_APPROACH_MARGIN_M)
	var origin: Vector3 = site["origin"]
	var low: float = float(site.get("low", origin.y))
	var approach_pt: Vector3 = site.get("approach", origin + Vector3.FORWARD * (half_m + margin_m))
	var approach_y: float = float(site.get("approach_floor", origin.y))
	var skirt_h := maxf(4.0, (origin.y - low) + 4.0)
	var skirt_size := Vector3(half_m * 1.96, skirt_h, half_m * 1.96)
	var mat: Material = lookdev.preset_material("scorched_concrete")
	var body := StaticBody3D.new()
	body.name = "ChunkFoundationBody"
	body.collision_layer = 1
	body.collision_mask = 0
	holder.add_child(body)
	var st_skirt := SurfaceTool.new()
	st_skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_flat: Color = craft_meshes.vc(0.18, 0.34)
	var c_edge: Color = craft_meshes.vc(0.62, 0.16)
	var c_bot: Color = craft_meshes.vc(0.08, 0.78)
	var skirt_center := Vector3(0.0, -0.35 - skirt_h * 0.5, 0.0)
	craft_meshes.add_bevel_box(st_skirt, skirt_center, skirt_size, 0.45, 0.12, Transform3D.IDENTITY, c_flat, c_edge, c_bot)
	st_skirt.generate_tangents()
	var skirt_view := MeshInstance3D.new()
	skirt_view.name = "ChunkFoundationSkirt"
	skirt_view.mesh = st_skirt.commit()
	skirt_view.material_override = mat
	holder.add_child(skirt_view)
	var skirt_col := CollisionShape3D.new()
	var skirt_shape := BoxShape3D.new()
	skirt_shape.size = skirt_size
	skirt_col.shape = skirt_shape
	skirt_col.position = skirt_center
	body.add_child(skirt_col)
	var drop := origin.y - approach_y
	if drop > 0.35:
		var to_spawn := Vector3(approach_pt.x - origin.x, 0.0, approach_pt.z - origin.z)
		var out_dir := to_spawn.normalized() if to_spawn.length() > 0.01 else Vector3.FORWARD
		var horiz := maxf(drop * 2.6, 8.0)
		var ramp_len := sqrt(horiz * horiz + (drop + 0.6) * (drop + 0.6))
		var pitch := atan2(drop + 0.6, horiz)
		var rim_edge := out_dir * (half_m * 0.94)
		var mid := rim_edge + out_dir * (horiz * 0.5) + Vector3(0.0, -(drop + 0.6) * 0.5 - 0.35, 0.0)
		var yaw := atan2(out_dir.x, out_dir.z)
		var ramp_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		var ramp_xf := Transform3D(ramp_basis, mid)
		var ramp_size := Vector3(9.5, 0.9, ramp_len)
		var st_ramp := SurfaceTool.new()
		st_ramp.begin(Mesh.PRIMITIVE_TRIANGLES)
		craft_meshes.add_bevel_box(st_ramp, Vector3.ZERO, ramp_size, 0.18, 0.16, Transform3D.IDENTITY, c_flat, c_edge, c_bot)
		st_ramp.generate_tangents()
		var ramp_view := MeshInstance3D.new()
		ramp_view.name = "ChunkApproachRamp"
		ramp_view.mesh = st_ramp.commit()
		ramp_view.material_override = mat
		ramp_view.transform = ramp_xf
		holder.add_child(ramp_view)
		var ramp_col := CollisionShape3D.new()
		var ramp_shape := BoxShape3D.new()
		ramp_shape.size = ramp_size
		ramp_col.shape = ramp_shape
		ramp_col.transform = ramp_xf
		body.add_child(ramp_col)


# Only while the game is made: what these works do to the ball has no warning of its own, so no exported game takes the flag.
static func _experimental_asked() -> bool:
	if not OS.has_feature("editor"):
		return false
	if OS.get_environment(EXPERIMENTAL_ENV) != "":
		return true
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with(EXPERIMENTAL_FLAG):
			return true
	return false


func _on_experimental_fact(fact: Dictionary) -> void:
	hud.toast(experimental_bridge.callout_for(fact))


func _start_self_play() -> void:
	var script_path := AppShell.flag_value("--self-play-script=", SELF_PLAY, true)
	if not ResourceLoader.exists(script_path):
		push_error("game: --self-play needs a pack with tools/ (npm run sketch:export -- --self-play)")
		get_tree().quit(2)
		return
	var bot: Node = load(script_path).new()
	bot.set("game", self)
	add_child(bot)


func _listen_for_tunes() -> void:
	var sound = audio()
	if sound == null or not sound.has_signal("tune_heard"):
		return
	for id in ctx.profile.tune_ids():
		sound.knows_tune(id)
	sound.tune_heard.connect(_on_tune_heard)


func _on_tune_heard(id: String) -> void:
	if not ctx.profile.hear_tune(id):
		return
	if ctx.profile.can_save and not ctx.profile.save():
		push_warning("game: tune %s heard but not saved: %s" % [id, ctx.profile.last_error])
	var credit: Script = load(MUSIC_CREDIT_PATH)
	hud.tune_found(String((load(TUNE_ROWS_PATH) as Script).call("row", id).get("name", id)), String(credit.call("line", credit.call("of_track", id))))


# A flat test ground with one pack on it, for people who build enemies (src/dev/yard.gd).
static func yard_row() -> String:
	return AppShell.flag_value("--yard=", "", true) if OS.has_feature("editor") else ""


func _chosen_table() -> Variant:
	if not yard_row().is_empty():
		return load(YARD_TABLE_PATH)
	var id := table
	if id.is_empty():
		id = AppShell.flag_value("--table=")
	if id.is_empty():
		if test_mode:
			return StageDefs
		id = "beyond" if LAUNCH_BEYOND else LAUNCH_TABLE
	if id == "beyond":
		TABLES[LAUNCH_TABLE].reset(TABLES[LAUNCH_TABLE].PARKS, true)
		return TABLES[LAUNCH_TABLE]
	if not TABLES.has(id):
		push_warning("game: unknown stage table '%s'; using the default" % id)
		return StageDefs
	return TABLES[id]


func audio() -> Variant:
	return presentation.get("audio") if presentation != null else null


func _module(script: GDScript) -> Node:
	var module: Node = script.new()
	add_child(module)
	module.setup(ctx)
	return module


func continue_refusal() -> String:
	return flow.continue_refusal()


func sitting_save_guard() -> void:
	if tuning != null and tuning.sitting() and ctx.profile != null:
		ctx.profile.refuse_saving("sitting profile: this session does not save")
		(load(SECRETS_PATH) as Script).call("open_for_sitting", ctx.profile)


func open_board_items() -> void:
	var parts_script := load(PARTS_PATH) as Script
	var opened := {}
	if not bot_driven and ctx.profile != null:
		for id in (load(SHIFT_BOARD_PATH) as Script).call("opened_items", ctx.profile):
			opened[id] = true
	parts_script.set("opened_items", opened)


func sign_shift_contract(contract_id: String) -> Dictionary:
	return (load(SHIFT_BOARD_PATH) as Script).call("sign_contract", contract_id, ctx.profile if ctx != null else null)


func _apply_player_run_options(class_id: String) -> void:
	if bot_driven or ctx == null or ctx.profile == null or run == null:
		return
	var meta_options := load(META_OPTIONS_PATH) as Script
	var relics := load(RELICS_PATH) as Script
	var sitting: bool = tuning != null and tuning.sitting()
	var overrides: Array = meta_options.call("active_overrides", ctx.profile, bot_driven, sitting)
	if not overrides.is_empty():
		run.extra["overrides"] = overrides
		if run.override_on("hull_half"):
			run.set_max_hp(run.base_max_hp())
			run.hp = run.max_hp
	var equipped: Dictionary = meta_options.call("equipped_alt_loadouts", ctx.profile, class_id, bot_driven, sitting)
	if not equipped.is_empty():
		for slot in equipped:
			var alt_id := String(equipped[slot])
			var relic_id := String((meta_options.call("alt_loadout", alt_id) as Dictionary).get("relic", ""))
			if relic_id == "" and alt_id in relics.call("alt_loadouts", class_id):
				relic_id = alt_id
			var part_id := String(relics.call("part_of", relic_id))
			if part_id != "" and not part_id in run.parts:
				run.add_part(part_id, "alt_loadout")
		if build != null and build.has_method("sync_relics"):
			build.sync_relics()
	sync_wave3_hooks()


func is_cursed() -> bool:
	return run != null and run.has_method("cursed") and bool(run.cursed())


func active_curses() -> Array:
	if run != null and run.has_method("active_curses"):
		var list = run.active_curses()
		if list is Array:
			return list
	return ["curse"] if is_cursed() else []


func overtime_active() -> bool:
	if world == null:
		return false
	if world.has_method("overtime_active"):
		return bool(world.overtime_active())
	var locks = world.get("locks")
	if locks == null:
		return false
	var ot = locks.get("overtime")
	if ot == null or not ot.has_method("is_active"):
		return false
	return bool(ot.is_active())


func camp_sandbox() -> Node:
	var hub = camp_hub
	if hub == null:
		return null
	var camp: Object = hub
	var root_node: Node = camp.get("root")
	if root_node != null:
		var node := root_node.get_node_or_null("CampSandbox")
		if node != null:
			return node
	return hub.get("sandbox") as Node


func sync_wave3_hooks() -> void:
	if run != null and run.has_method("sync_curses"):
		run.sync_curses()
	if build != null and build.has_method("sync_curses"):
		build.sync_curses()


func pilot_unlocked(def) -> bool:
	return def.starter or (tuning != null and tuning.sitting()) or ctx.profile.has_pilot(def.id)


# Freed, and with a body to roll in. Every page that offers a pilot asks this one.
func pilot_choosable(def) -> bool:
	return def.choosable_by(ctx.profile, tuning != null and tuning.sitting())


# The world and Camp do not read the profile. These are their questions about earlier runs.
func seen_before(key: String) -> bool:
	return ctx.profile == null or ctx.profile.is_seen(key)


func keep_seen(key: String) -> void:
	if ctx.profile == null or not ctx.profile.mark_seen(key):
		return
	if ctx.profile.can_save and not ctx.profile.save():
		push_warning("game: %s seen but not saved: %s" % [key, ctx.profile.last_error])


func cage_opened_before(quest: String) -> bool:
	return progress.cage_opened(ctx.profile, quest)


func worlds_beaten() -> Array[int]:
	return progress.worlds_beaten(ctx.profile)


func deeds_share() -> float:
	return progress.deeds_share(ctx.profile)


func _exit_tree() -> void:
	DriverCache.hold_writing(false)
	var frame_log := get_node_or_null("FrameLog")
	if frame_log != null and not bool(frame_log.get("written")):
		frame_log.call("write")
	_settle_bg_loads()
	# Closed in the middle of a Continue: what is left would outlive the engine and end it with an error.
	InPieces.drop()
	_going_on = false
	_looks = null
	cover_park(false)
	slow_motion(1.0)
	_unfreeze_frozen_targets()
	_end_hit_stop()
	if not test_mode:
		return
	var dir := DirAccess.open(storage_dir)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	if ResourceLoader.has_cached(RUN_MOMENTS_PATH):
		var book := storage_dir.path_join(String((load(RUN_MOMENTS_PATH) as Script).get("DIR")))
		if DirAccess.dir_exists_absolute(book):
			for file in DirAccess.get_files_at(book):
				DirAccess.remove_absolute(book.path_join(file))
			DirAccess.remove_absolute(book)
	DirAccess.remove_absolute(storage_dir)


func _listen_for_progress() -> void:
	if _progress_ready or not _gameplay_ready:
		return
	_progress_ready = true
	progress.setup(events, run, ctx.profile, Callable(), codex)


func _physics_process(delta: float) -> void:
	if not _gameplay_ready:
		return
	_listen_for_progress()
	if _stop_ticks_left > 0:
		_stop_ticks_left -= 1
		if _stop_ticks_left == 0:
			_end_hit_stop()
	_step_frozen_targets(delta)
	player.seen_basis = camera.yaw_basis()
	player.drive_basis = keys_frame(flow.warden, delta)
	flow.physics_step(delta)
	if _hands_on != flow.hands_on():
		_on_flow_changed(flow.state_name())
	if flow.hands_on():
		if keyboard != null:
			keyboard.sandbox_firing = false
		if not _first_control_said and keyboard != null and not bot_driven:
			_say_first_control()
		_aim_old = true
	else:
		var sb: Node = camp_sandbox()
		var sb_live: bool = sb != null and sb.has_method("fighting") and bool(sb.call("fighting"))
		if keyboard != null:
			keyboard.sandbox_firing = sb_live
		if sb_live:
			_aim_old = true
	if experimental_bridge != null and not get_tree().paused:
		experimental_bridge.live_step(delta)


# The frame the held keys are read in: the camera's, unless a Warden's fight has turned it, which can
# outlast the Warden. A stick inside its dead zone reads as nothing held.
func keys_frame(boss: Variant, delta: float) -> Basis:
	var carried: Variant = null
	if is_instance_valid(boss) and boss.has_method("keys_turn"):
		carried = boss.keys_turn(player.shown_position())
	return _held_frame.step(camera.yaw_basis(), carried, player.intent.move.length_squared() >= 0.02, delta)


func _process(delta: float) -> void:
	step_summary_latch()
	DriverCache.hold_writing(_ball_rolls())
	if _dead_c_latched and not Input.is_physical_key_pressed(KEY_C):
		_dead_c_latched = false
	_step_gameplay_bg_load()
	if not _gameplay_ready:
		_step_roster()
	if _menu_music != null:
		_step_menu_music(delta)
	if _camp_wanted:
		_step_camp()
	if _gameplay_ready and _pending_pilot >= 0:
		_step_morning()
	if _gameplay_ready:
		_look_for_aim()
	if test_mode:
		return
	_step_menu_modules_later()
	if not _gameplay_ready:
		return
	step_stick_look(delta)


func step_stick_look(delta: float) -> void:
	if camera == null:
		return
	var stick := Input.get_vector("cl_look_left", "cl_look_right", "cl_look_up", "cl_look_down")
	if stick != Vector2.ZERO:
		camera.look_stick(stick, delta, stick_on_target())


func stick_on_target() -> bool:
	if player == null:
		return false
	if _augments_script == null:
		_augments_script = load(AUGMENTS_PATH) as Script
	var aim_none = _augments_script.get("AIM_NONE")
	return player.kit.aim.get("state", aim_none) != aim_none


func apply_look() -> void:
	if camera != null:
		camera.apply_look_settings(settings_store())


# What the hook would take is looked for once for each picture, after its last step. Whoever acts on it in a step
# asks first, and gets the look of that step.
func _look_for_aim() -> void:
	if not _aim_old:
		return
	_aim_old = false
	aim_along(camera.aim_origin(), camera.aim_forward())


func aim_along(from: Vector3, forward: Vector3) -> Dictionary:
	if _harpoon_script == null:
		_harpoon_script = load(HARPOON_PATH) as Script
	if _grip_script == null:
		_grip_script = load(GRIP_PATH) as Script
	player.kit.aim = _harpoon_script.call("target", player.kit, tuning, get_world_3d().direct_space_state,
		get_tree().get_nodes_in_group("enemy"), from, forward, player.ball_position())
	_grip_script.call("mark", player.kit.aim, player.heft(), tuning.pole_flail())
	player.kit.view_aim = player.kit.aim
	return player.kit.aim


# Momentum-safe localized hitstop (B4 / EXP-02): never stall Engine.time_scale or player velocity.
func hit_stop(seconds: float) -> void:
	if seconds <= 0.0 or not flow.in_play():
		return
	_hit_stopped = true
	var held := clampf(seconds, HIT_STOP_MIN, HIT_STOP_MAX)
	_stop_ticks_left = maxi(1, roundi(held * Engine.physics_ticks_per_second))


func localized_hit_stop(seconds: float, targets: Array = [], impact_dir := Vector3.ZERO, impact_at := Vector3.ZERO, shear := false) -> void:
	if seconds <= 0.0 or not flow.in_play():
		return
	var held := clampf(seconds * 1.45, 0.054, HIT_STOP_MAX)
	for target in targets:
		if target is Node and is_instance_valid(target) and target != player:
			_freeze_target(target, held)
	if camera != null and impact_dir.length_squared() > 0.0001:
		camera.kick(impact_dir.normalized(), 0.22 if shear else 0.14)
	if shear and presentation != null and presentation.vfx != null and impact_at != Vector3.ZERO:
		presentation.vfx.burst("sparks", impact_at, Color(0.95, 0.78, 0.34), 10)


func _freeze_target(target: Node, seconds: float) -> void:
	if not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
		return
	var id := target.get_instance_id()
	if not _frozen_targets.has(id):
		_frozen_targets[id] = {
			"node": target,
			"left": seconds,
			"was_physics": target.is_physics_processing(),
		}
		if target.has_method("set_hitstop_frozen"):
			target.set_hitstop_frozen(true)
		target.set_physics_process(false)
	else:
		_frozen_targets[id]["left"] = maxf(float(_frozen_targets[id]["left"]), seconds)
	if target.has_method("flash"):
		target.flash()


func _step_frozen_targets(delta: float) -> void:
	if _frozen_targets.is_empty():
		return
	for id in _frozen_targets.keys():
		var entry: Dictionary = _frozen_targets[id]
		var target = entry.node
		if is_instance_valid(target) and entry.was_physics and target.has_method("advance_frozen_time"):
			target.advance_frozen_time(delta)
		entry.left -= delta
		if entry.left <= 0.0 or not is_instance_valid(target):
			_release_target(id)


func _unfreeze_frozen_targets() -> void:
	for id in _frozen_targets.keys():
		_release_target(id)


func _release_target(id: int) -> void:
	var entry: Dictionary = _frozen_targets[id]
	_frozen_targets.erase(id)
	var node = entry.node
	if not is_instance_valid(node):
		return
	if node.has_method("set_hitstop_frozen"):
		node.set_hitstop_frozen(false, entry.was_physics)
	elif entry.was_physics:
		node.set_physics_process(true)


func is_hit_stopped() -> bool:
	return _hit_stopped


func _end_hit_stop() -> void:
	_stop_ticks_left = -1
	_hit_stopped = false


func slow_motion(scale: float) -> void:
	scale = clampf(scale, SLOW_MOTION_FLOOR, 1.0)
	if is_equal_approx(scale, _slow):
		return
	var base := Engine.time_scale / _slow
	_slow = scale
	Engine.time_scale = base * scale
	if audio() != null:
		audio().slowed(scale < 1.0)


func toggle_interpolation() -> bool:
	_smooth(not interpolating())
	return interpolating()


func interpolating() -> bool:
	return get_tree().physics_interpolation


func dump_tuning() -> String:
	var values := {}
	var mods := {}
	for spec in Tuning.SPECS:
		values[spec["key"]] = tuning.base(spec["key"])
		mods[spec["key"]] = tuning.mod(spec["key"])
	var record := {
		"sketch": "core-loop",
		"saved_unix": Time.get_unix_time_from_system(),
		"class": run.class_id(),
		"stage": run.stage,
		"parts": run.parts,
		"physics_interpolation": interpolating(),
		"tuning": values,
		"part_mods": mods,
		"boost_cooldown_scale": tuning.boost_cooldown_scale,
	}
	var path := "user://tuning-%d.json" % int(Time.get_unix_time_from_system())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("tuning dump failed: %s" % error_string(FileAccess.get_open_error()))
		return ""
	file.store_string(JSON.stringify(record, "  "))
	file.close()
	var shown := ProjectSettings.globalize_path(path)
	print("tuning saved to ", shown)
	return shown


func toggle_pause() -> void:
	_pause_toggled = not _pause_toggled
	sync_holds()


func hold_notes(held: bool) -> void:
	_notes_held = held
	sync_holds()


func pause_toggled() -> bool:
	return _pause_toggled


func cycle_breath() -> String:
	var options: Array = tuning.options_of(Tuning.BREATH_KEY)
	var style: String = options[(options.find(tuning.option(Tuning.BREATH_KEY)) + 1) % options.size()]
	tuning.set_option(Tuning.BREATH_KEY, style)
	var sound = audio()
	if sound != null and sound.has_method("set_breath"):
		sound.set_breath(style)
	return style


func notes_held() -> bool:
	return _notes_held


# The trophy takes the next key, so the notes never open on top of it. After a run their key is the page's.
func notes_blocked() -> bool:
	return flow.state_name() == "summary" or cards_blocked()


# What holds back a card that takes no key. Such a card may stand on the page at the end of a run.
func cards_blocked() -> bool:
	if (next_morning != null and next_morning.busy()) or (key_gate != null and key_gate.holding()):
		return true
	var ceremony = presentation.get("ceremony") if is_instance_valid(presentation) else null
	return _shop_pausing() or (is_instance_valid(ceremony) and ceremony.active())


func _shop_pausing() -> bool:
	var shop := get_node_or_null("Workshop")
	return shop != null and shop.pausing()


func pause_wanted() -> bool:
	return _pause_toggled or _notes_held or _shop_pausing() or _going_on and not (_looks != null and _looks.moves) or (launch_take != null and launch_take.settling) \
			or (next_morning != null and next_morning.holding())


# Anything that changes the state while the loading screen has time stopped frees the mouse,
# so when the screen lets time go, the mouse goes back to whoever should have it.
func _on_settling_changed() -> void:
	sync_holds()
	if not launch_take.settling:
		recapture_mouse()


# A counter takes controls without stopping time. A start card can take just the pointer.
func sync_holds() -> void:
	if is_inside_tree():
		get_tree().paused = _dev_frozen or pause_wanted()
	var shop := get_node_or_null("Workshop")
	var controls: bool = shop != null and shop.held()
	set_meta("menu_held", _menu_held or controls or (shop != null and shop.pointer_held()))
	if keyboard != null and not keyboard.walk:
		keyboard.enabled = flow != null and flow.hands_on() and not controls


func freeze_for_dev(on: bool) -> void:
	_dev_frozen = on
	sync_holds()


func hold_for_dev(on: bool) -> void:
	_dev_held = on
	if keyboard != null:
		keyboard.held = on
	if on:
		capture_mouse(false)
	else:
		recapture_mouse()


func _on_flow_changed(_state: String) -> void:
	if _state == "title":
		_park_share = 0.0
	_prepare_waiting_park()
	if _state == "title" and _gameplay_ready and presentation != null and presentation.title_stage == null:
		_restore_title()
	if _state != "class_select":
		_pending_pilot = -1
	var playing: bool = flow.hands_on()
	_hands_on = playing
	if keyboard != null:
		keyboard.walk = false
		keyboard.sandbox_firing = false
	sync_holds()
	capture_mouse(playing and not menu_held() and not pause_wanted())
	if playing:
		var holder := get_viewport().gui_get_focus_owner()
		if holder != null:
			holder.release_focus()


func walk_input(live: bool) -> void:
	if live:
		_end_first_start()
	if keyboard != null:
		keyboard.enabled = live
		keyboard.walk = live
		if not live:
			keyboard.sandbox_firing = false
	capture_mouse(live)


func _take_live() -> bool:
	return launch_take.force_live or (not test_mode and not bot_driven and not AppShell.headless())


func can_play_launch_take() -> bool:
	return not launch_take.busy() and _take_live()


func play_launch_take(on_cover: Callable, flight_over: Callable, ready_check: Callable, flight_s: float, taken_part := "") -> bool:
	if not can_play_launch_take():
		return false
	launch_take.live = true
	var next: Dictionary = {} if ctx.stages.is_run_last(run.stage) else ctx.stages.of(run.stage + 1)
	if flow.state != flow.VICTORY and ctx.stages.is_world_last(run.stage) and ctx.stages.BOSS != "":
		var boss: Dictionary = flow.boss_row(ctx.stages.world_of(run.stage))
		if boss.get("built", false):
			next = boss
	launch_take.destination(next)
	return launch_take.play_over_flight(on_cover, flight_over, ready_check, flight_s, taken_part)


func stamp_launch_take(part_id: String) -> void:
	launch_take.stamp_taken(part_id)


func pick_pilot(index: int) -> void:
	if not _gameplay_ready:
		if _pending_pilot < 0 and flow.state_name() == "class_select":
			_pending_pilot = index
			screens.wait_for_park(index)
			screens.sync_play_waiting(true, gameplay_load_progress(), _gameplay_stage_label())
		return
	if launch_take.busy() or _pending_pilot >= 0 or morning_playing():
		return
	if launch_take.force_live or not _take_live():
		_take_off(index)
		return
	_pending_pilot = index
	_pending_since_ms = Time.get_ticks_msec()
	_step_morning()


func morning_playing() -> bool:
	return camp_morning != null and camp_morning.playing()


# The day starts in Camp and goes on to the run. Whoever picks a pilot before Camp stands waits for the rest of
# it, but not for long: then the run starts by itself.
func _step_morning() -> void:
	const FRAME_USEC := 9000
	const PATIENCE_MS := 6000
	# On a computer's first start the shaders compile during this wait, and nobody sees this scene a first time again.
	const FIRST_PATIENCE_MS := 12000
	var index := _pending_pilot
	var late := Time.get_ticks_msec() - _pending_since_ms > (FIRST_PATIENCE_MS if first_draws != null else PATIENCE_MS)
	var up := false
	if _menu_step < MENU_STEPS:
		if _bg_loaded.has(MENU_PATHS[_menu_step]) or _bg_queue.is_empty() and _bg_inflight.is_empty():
			_menu_step_once()
	else:
		var from := Time.get_ticks_usec()
		up = camp_hub.build_a_little()
		while not up and not camp_hub.only_waits() and Time.get_ticks_usec() - from < FRAME_USEC:
			up = camp_hub.build_a_little()
	if not up and not late:
		screens.wait_for_park(index)
		screens.sync_play_waiting(true, camp_hub.how_built() if _menu_step >= MENU_STEPS else 0.0, CAMP_WAIT)
		return
	_pending_pilot = -1
	screens.sync_play_waiting(false, 1.0)
	if not up or not camp_morning.play(camp_morning.days() + 1, flow.classes[index], _take_off.bind(index)):
		_take_off(index)


# The scene leaves the threads idle, and the first park's pipe works are the slowest thing behind the cover.
func _raise_first_park() -> void:
	var first = ctx.terrain.map_for(1)
	if presentation != null and "park" in first:
		presentation.raise_pipe_works(first.park.get("pipe_rows", []), ctx.terrain.still_height(1))


func _take_off(index: int) -> void:
	cover_park(false)
	launch_take.live = _take_live()
	launch_take.destination(ctx.stages.of(1))
	no_progress.start()
	launch_take.play(func():
		if morning_playing():
			camp_morning.leave()
		if flow.state_name() == "class_select":
			_begin_opening()
		flow.choose_class(index), _leave_menu.bind(flow.classes[index].id if index >= 0 and index < flow.classes.size() else ""), _dam_drawn, _first_ground_ready)


func _leave_menu(pilot: String) -> void:
	launch_take.carry_cockpit(screens.release_cockpit())
	screens.fade_for_launch()
	_launch_whoosh()
	var title_stage = presentation.get("title_stage") if presentation != null else null
	if title_stage != null and pilot != "":
		title_stage.launch_push(float(launch_take.get("WIND_S")) + float(launch_take.get("COVER_S")), pilot)


func gate_pilot() -> Resource:
	var last: String = ctx.profile.last_pilot() if ctx.profile != null else ""
	var first: Resource = null
	for def in flow.classes:
		if not pilot_choosable(def):
			continue
		if def.id == last:
			return def
		if first == null:
			first = def
	return first


func gate_label() -> String:
	var waits: Resource = flow.waiting_pilot()
	if waits != null:
		return "Continue as %s" % waits.display_name
	var def := gate_pilot()
	return "Launch as %s" % def.display_name if def != null and def.display_name != "" else "Launch"


# The way out of Camp: back into the run that waits, or into a new one. The gate throws whoever is `thrown`,
# everybody else rolls on as they are.
func launch_from_gate(thrown: bool) -> void:
	var wind := _fire_gate if thrown else _roll_out
	var waiting: Dictionary = flow.saved_run()
	if not waiting.is_empty():
		continue_run(wind)
		return
	_launch_known(wind)


# The saved run goes on, from the title or out of Camp. The cover stays over the title until that park stands, and then
# over the entry, which is done a piece a picture behind it.
func continue_run(wind := Callable()) -> void:
	if launch_take.busy():
		return
	if not _take_live():
		_enter_saved_run()
		return
	var waiting: Dictionary = flow.saved_run()
	if waiting.is_empty():
		return
	# Behind the title nobody sees the park, and whatever is new in it would hold the picture that answers the press.
	cover_park(presentation.title_stage != null and presentation.title_stage.active)
	launch_take.live = true
	var stage: int = flow.waiting_stage()
	launch_take.destination(ctx.stages.of(stage if stage > 0 else int(waiting["stage"])))
	if stage == 1:
		_raise_first_park()
	if stage > 0 and not is_instance_valid(_park_ahead):
		work_ahead(stage)
	_ahead_since_ms = Time.get_ticks_msec()
	no_progress.start()
	launch_take.play(func(): pass, wind if wind.is_valid() else _leave_menu.bind(String(waiting["class_id"])), _dam_drawn, _step_continue.bind(stage))


func _enter_saved_run() -> void:
	# A cleared entrance can resume directly in the arena without stage_entered.
	_ensure_boss()
	flow.resume_run()


# Asked once a picture while the cover is closed: true when the ball stands in its park.
func _step_continue(stage: int) -> bool:
	const WORDS := "Getting your park ready."
	const FRAME_USEC := 40000
	const AHEAD_MS := 1500
	if _going_on:
		launch_take.show_wait(WORDS, 1.0)
		return _step_going_on(FRAME_USEC)
	_cover_shut = flow.state_name() == "title"
	if not _cover_shut:
		return true
	# Nobody builds a map that is no park, nor a third park beside two others. The entry builds those itself.
	if stage > 0 and not world.park_stands(stage) and not _gives_up(stage) and world.lead_behind_title(stage):
		launch_take.show_wait(WORDS, float(world.parts_standing(stage)) / (world.PARK_PARTS + 1.0))
		_ahead_since_ms = Time.get_ticks_msec()
		return false
	# What is prepared for the park gets a moment to be ready. Without it the entry does the rest, in one long picture.
	if is_instance_valid(_park_ahead) and not _park_ahead.is_done() and Time.get_ticks_msec() - _ahead_since_ms < AHEAD_MS:
		launch_take.show_wait(WORDS, 1.0)
		return false
	screens.stop_walk_for_launch()
	_go_on_covered(_enter_saved_run)
	return false


# Something lies over the picture. Behind it `enter` stands the ball in its park, a piece a picture.
func _go_on_covered(enter: Callable) -> void:
	_going_on = true
	_looks = null
	_rest_warm_up(not _first_start)
	if first_draws == null and not AppShell.headless():
		first_draws = (load(FIRST_DRAWS_PATH) as Script).new()
		add_child(first_draws)
	# Half a park under the cover would be drawn for nobody, at the price of a whole one.
	cover_park(true)
	InPieces.begin()
	InPieces.then(enter)
	sync_holds()


# True when the park stands and the driver has nothing left to make for it.
func _step_going_on(frame_usec: int, quick_ms := 0) -> bool:
	if InPieces.is_open():
		# A piece that needs the driver would stand behind everything the last ones gave it to do.
		if AppShell.headless() or _worker_line.answers() or no_progress.is_over([InPieces.done], _driver_busy()):
			InPieces.step(frame_usec)
		return false
	if first_draws != null and not _first_start:
		if _looks == null:
			_looks = ParkLooks.new()
			_looks.quick_ms = quick_ms
		var enough := _looks.enough(first_draws)
		cover_park(false)
		sync_holds()
		if not enough and not no_progress.is_over([_looks.how_far()], _driver_busy()):
			return false
	_end_going_on()
	return true


# The spray of a crest has closed over the ball. The next park is entered behind it while the water moves on, and only
# then the spray opens. False where nobody sees a picture: then the entry is a plain call.
func cross_under_spray(enter: Callable) -> bool:
	if AppShell.headless() or SimClock.ticks or test_mode or _going_on or InPieces.is_open() or first_draws != null:
		return false
	var course: Flow = flow
	course.hold_spray(true)
	no_progress.start()
	_go_on_covered(enter)
	var _hooked := get_tree().process_frame.connect(_step_crossing)
	return true


# A park is being entered or drawn for the first time behind the cover of a Continue or the spray of a crest.
func enters_covered() -> bool:
	return _going_on


func _step_crossing() -> void:
	const FRAME_USEC := 12000
	const QUICK_MS := 400
	if _going_on and not _step_going_on(FRAME_USEC, QUICK_MS):
		return
	get_tree().process_frame.disconnect(_step_crossing)
	_rest_warm_up(false)
	var course: Flow = flow
	course.hold_spray(false)


# Nothing gets done on this park any more. The entry builds the rest, and the other parks need not wait for it.
func _gives_up(stage: int) -> bool:
	if not no_progress.is_over(world.how_far(stage), _driver_busy()):
		return false
	world.lead_behind_title(0)
	return true


# The machines that come later are made in play, a few at a time. Under the cover they would only make it longer.
func _rest_warm_up(rest: bool) -> void:
	var warm := get_node_or_null("BakeWarm")
	if warm != null:
		warm.process_mode = PROCESS_MODE_DISABLED if rest else PROCESS_MODE_ALWAYS


func _end_going_on() -> void:
	_going_on = false
	_cover_shut = false
	if is_instance_valid(_park_ahead_used):
		_park_ahead_used.queue_free()
	_park_ahead_used = null
	_looks = null
	# On a first start the rest of the cover goes on with them.
	if not _first_start:
		_show_first_draws()
	cover_park(false)
	sync_holds()
	# The run came into play while time stood still, and that left the mouse free.
	recapture_mouse()


# From the title into the first park, with the pilot and the kit of last time.
func launch_straight() -> void:
	var def := gate_pilot()
	_launch_known(_leave_menu.bind(def.id if def != null else ""))


func _launch_known(wind: Callable) -> void:
	var def := gate_pilot()
	if def == null:
		flow.press_start()
		return
	cover_park(false)
	launch_take.live = _take_live()
	launch_take.destination(ctx.stages.of(1))
	no_progress.start()
	launch_take.play(func():
		if flow.state_name() != "title":
			return
		screens.stop_walk_for_launch()
		_begin_opening()
		flow.launch_from_title(def, true), wind, _dam_drawn, _first_ground_ready)


func _fire_gate() -> void:
	walk_input(false)
	camp_hub.set_prompts_visible(false)
	var out: Vector3 = camp_hub.zone_position("gate") - camp_hub.root.global_position
	out.y = 0.0
	out = out.normalized() if out.length() > 0.01 else Vector3.FORWARD
	camp_hub.gate.fire()
	player.set_frozen(false)
	player.set_velocity_now(out * maxf(GATE_OUT, player.planar_velocity().length()) + Vector3.UP * GATE_UP)
	_launch_whoosh()


# The player keeps the ball in hand until the picture covers it.
func _roll_out() -> void:
	camp_hub.set_prompts_visible(false)
	_launch_whoosh()


func _launch_whoosh() -> void:
	var sound = audio()
	if sound != null:
		sound.play("launched")


func _first_ground_ready() -> bool:
	var ground = ctx.terrain.park_ground(1)
	if ground == null:
		# The title stood over another park. Entered now, the first one would be built in one picture.
		ctx.terrain.prepare_new_run()
		ground = ctx.terrain.park_ground(1)
	if ground != null and not ctx.terrain.is_ready(1):
		launch_take.show_wait("Getting the yard ready.", 0.0)
	if ground == null or not ground.can_process():
		return true
	if ctx.terrain.is_ready(1) and not world.preparing_machines(1):
		return true
	# Behind the title nobody asks for the end of the wait, only behind the cover.
	return launch_take.busy() and _gives_up(1)


func first_start() -> bool:
	return _first_start


func _dam_drawn() -> bool:
	if not flow.in_play():
		return true
	var save: Profile = ctx.profile
	if not save.has_pilot("line_splicer"):
		# By name: this script does not load the figures' file before the game needs it.
		var figures: Node = presentation.hero_assets
		figures.call("ready_figure", "line_splicer")
	if launch_take.settling:
		# The ground can be ready well before the scenery. Run the normal
		# build slices without animating machinery or ticking physics.
		var warm := get_node_or_null("BakeWarm")
		var batches: Vector2i = warm.first_batches() if warm != null else Vector2i.ZERO
		var builders := [presentation.work_machines, world.neutral_works, ctx.destructibles, presentation.park_props]
		var root: Node3D = ctx.terrain.geometry_root(run.stage)
		var dressing := [ctx.terrain.park_rows(run.stage), root.get_node_or_null("GroundScatter")]
		var total := batches.y + builders.size() + dressing.size() + 3
		var built := batches.x
		for builder in builders:
			if _first_start:
				launch_take.show_preparation(built, total)
			built += 1
			if is_instance_valid(builder) and not builder.is_built():
				if not builder.can_process():
					builder.prepare_frame()
				return false
		for rows in dressing:
			if _first_start:
				launch_take.show_preparation(built, total)
			built += 1
			if rows != null and not rows.is_ready() and rows.is_visible_in_tree():
				if not rows.can_process():
					rows.prepare_frame()
				return false
		if _first_start:
			launch_take.show_preparation(built, total)
		var scenery: Script = _hooked_scenery.get(Worlds.scenery_of(ctx.stages.world_of(run.stage)))
		if scenery != null and scenery.has_method("prepare_park_frame") and not scenery.call("prepare_park_frame", root):
			return false
		var natural: Node = world.event_families.get("natural")
		if natural != null and not natural.prepare_water_views():
			return false
		if _first_start:
			launch_take.show_preparation(built + 2, total)
		var effects := get_node_or_null("WorldFx")
		if first_draws != null:
			var assets := get_node_or_null("ParkAssets")
			if assets != null:
				assets.ask_covered()
				if not assets.is_asked():
					return false
			var far := root.get_node_or_null("FarLand")
			if far != null and far.is_coming():
				if not far.can_process():
					far.prepare_frame()
				return false
			if warm != null and not warm.is_asked():
				return false
			if not _park_asked:
				_park_asked = true
				if effects != null:
					effects.prepare_view()
				if ctx.run.start_pick_pending():
					first_draws.stand(ctx.build.racks.gift_view())
				first_draws.mark()
			if first_draws.settled():
				_boot("first_draws_settled")
				_show_first_draws()
			return false
		if warm != null and not warm.is_warmed():
			return false
		if effects != null:
			effects.prepare_view()
	return ctx.terrain.is_ready(run.stage)


func _say_first_control() -> void:
	if get_tree().paused or player.frozen() or launch_take.busy() or not keyboard.enabled or keyboard.held:
		return
	_first_control_said = true
	if not _cache_marker.is_empty() and not FileAccess.file_exists(_cache_marker):
		DirAccess.make_dir_recursive_absolute(_cache_marker.get_base_dir())
		var marker := FileAccess.open(_cache_marker, FileAccess.WRITE)
		if marker != null:
			marker.close()
		else:
			push_warning("Cannot remember first start: " + error_string(FileAccess.get_open_error()))
	print("SCRAPKEEP_FIRST_CONTROL ms=%d" % Time.get_ticks_msec())


func first_park_drawn() -> bool:
	return _dam_drawn()


func _add_next_morning(script: Script) -> void:
	next_morning = script.new()
	next_morning.enabled = not test_mode and not AppShell.headless()
	add_child(next_morning)
	next_morning.setup(self)
	key_gate = KeyGate.new()
	add_child(key_gate)


# What a press on the last page of a run leads to.
func _next_screen_stands() -> bool:
	if flow.state_name() == "title":
		return screens.camp_open()
	return first_park_drawn() and not (launch_take != null and launch_take.busy())


func _begin_opening() -> void:
	if launch_take.live:
		opening.begin()


func _on_take_finished() -> void:
	_end_first_start()
	_rest_warm_up(false)
	if flow.in_stage():
		flow.show_start_card()


func arm_summary_latch() -> void:
	summary_latched = input_held()


func summary_shut() -> bool:
	return summary_latched or (screens != null and screens.ending_open())


func step_summary_latch() -> void:
	if summary_latched and not (screens != null and screens.ending_open()) and not input_held():
		summary_latched = false


func input_held() -> bool:
	return held_glyph() != ""


func held_glyph() -> String:
	return Bindings.held_glyph(Glyphs.PAD_BUTTONS, Glyphs.PAD_TRIGGERS)


func _register_actions() -> void:
	Bindings.register_actions(_launch_flag(SITTING_NOTES_FLAG))


func apply_saved_bindings() -> void:
	Bindings.apply_saved_bindings(settings_store(true))


func apply_binding(action: String, events: Array) -> void:
	Bindings.apply_binding(action, events)


func reset_bindings() -> void:
	var store = settings_store()
	for action in store.bindings.keys():
		store.clear_binding(action)
	_register_actions()
	if camera != null:
		camera.apply_look_settings(store)


func settings_store(reload := false) -> SettingsStore:
	if _settings_store == null:
		_settings_store = SettingsStore.new(storage_dir)
		var _heard := _settings_store.changed.connect(_show_setting)
	elif reload:
		_settings_store.load_saved()
	return _settings_store


func apply_saved_display(args: Array = []) -> void:
	var launch: Array = args if not args.is_empty() else Array(AppShell.cli_args(true))
	var saved := settings_store(true)
	if not launch.any(func(arg): return String(arg).begins_with("--preset=") and String(arg).trim_prefix("--preset=") in QUALITY_PRESETS):
		set_quality(saved.quality())
	if launches_fullscreen(saved.fullscreen(), Array(AppShell.cli_args())):
		set_fullscreen(true)
	for id: String in [SettingsStore.REDUCED_MOTION, SettingsStore.REDUCE_FLASHES, SettingsStore.FRAME_SMOOTHING, SettingsStore.WIDE_PICTURE,
			SettingsStore.TEXT_SIZE, SettingsStore.COLOUR_HELP]:
		_show_setting(id)
	# Only what the player chose: a start that asks the engine for its own pace keeps it.
	for id: String in [SettingsStore.VSYNC, SettingsStore.FRAME_LIMIT]:
		if saved.display.has(id):
			_show_setting(id)


# What the store holds under this name, put to work.
func _show_setting(id: String) -> void:
	var saved := settings_store()
	match id:
		SettingsStore.FULLSCREEN:
			set_fullscreen(saved.fullscreen())
		SettingsStore.QUALITY:
			set_quality(saved.quality())
		SettingsStore.REDUCED_MOTION:
			set_reduced_motion(saved.reduced_motion())
		SettingsStore.REDUCE_FLASHES:
			set_reduce_flashes(saved.reduce_flashes(), saved.flash_step() == 1)
		SettingsStore.FRAME_SMOOTHING:
			set_frame_smoothing(saved.frame_smoothing())
		SettingsStore.WIDE_PICTURE:
			set_wide_picture(saved.wide_picture())
		SettingsStore.TEXT_SIZE:
			set_text_size(saved.shown(id))
		SettingsStore.COLOUR_HELP:
			set_colour_help(saved.shown(id) >= 0.5)
		SettingsStore.VSYNC:
			set_vsync(saved.shown(id) >= 0.5)
		SettingsStore.FRAME_LIMIT:
			set_frame_limit(int(saved.shown(id)))
		_:
			if id == SettingsStore.VIEW_ADD or SettingsStore.LOOK_DEFAULTS.has(id):
				apply_look()


func set_quality(level: int) -> void:
	_quality_level_cached = level
	if not ResourceLoader.has_cached(GRAPHICS_PRESET_PATH):
		_quality_level_pending = true
		return
	_quality_level_pending = false
	var gp := load(GRAPHICS_PRESET_PATH) as Script
	var preset := "low" if level == 1 else "high"
	if String(gp.get("current")) != preset:
		gp.call("apply", preset)


static func set_motion_statics(on: bool) -> void:
	UiTokens.reduced_motion = on
	MotionPrefs.reduced_motion = on
	if ResourceLoader.has_cached(ABILITY_BAR_PATH):
		var AbilityBar: Variant = load(ABILITY_BAR_PATH)
		AbilityBar.reduced_motion = on
	if ResourceLoader.has_cached(AIM_RETICLE_PATH):
		var AimReticle: Variant = load(AIM_RETICLE_PATH)
		AimReticle.reduced_motion = on
	if ResourceLoader.has_cached(REWARD_VIEW_PATH):
		var RewardView: Variant = load(REWARD_VIEW_PATH)
		RewardView.reduced_motion = on
	if ResourceLoader.has_cached(MOSS_BUBBLE_PATH):
		var MossBubble: Variant = load(MOSS_BUBBLE_PATH)
		MossBubble.reduced_motion = on
	if ResourceLoader.has_cached(CLASS_CARD_PATH):
		var ClassCard: Variant = load(CLASS_CARD_PATH)
		ClassCard.reduced_motion = on
	if ResourceLoader.has_cached(PILOT_ANTICS_PATH):
		var PilotAntics: Variant = load(PILOT_ANTICS_PATH)
		PilotAntics.reduced_motion = on
	if ResourceLoader.has_cached(CLASS_PREVIEW_PATH):
		var ClassPreview: Variant = load(CLASS_PREVIEW_PATH)
		ClassPreview.reduced_motion = on
	for spec in MOTION_STATIC_SPECS:
		var path := String(spec[0])
		if not ResourceLoader.has_cached(path):
			continue
		var script := load(path) as Script
		var prop := String(spec[1])
		if prop == "motion_scale":
			script.set(prop, 0.0 if on else 1.0)
		else:
			script.set(prop, on)
	RenderingServer.global_shader_parameter_set("cloth_sway", 0.0 if on else 1.0)
	if ResourceLoader.has_cached(SCENERY_PATHS["spillway_scenery"]):
		(load(SCENERY_PATHS["spillway_scenery"]) as GDScript).set_water_calm(on)
	else:
		RenderingServer.global_shader_parameter_set("water_flow_scale", 0.35 if on else 1.0)


func set_reduced_motion(on: bool) -> void:
	_reduced_motion_cached = on
	set_motion_statics(on)
	_tell_comfort_followers()
	if ResourceLoader.has_cached(WORLD_FX_PATH):
		var wfx_cur = (load(WORLD_FX_PATH) as Script).get("current")
		if is_instance_valid(wfx_cur):
			wfx_cur.set_quality(wfx_cur.low, on)
	if presentation != null and presentation.get("juice") != null:
		presentation.juice.set_reduced_motion(on)
		presentation.player_fx.reduced_motion = on
	elif camera != null:
		camera.reduced_motion = on
	if presentation != null and presentation.get("title_stage") != null and presentation.title_stage.has_method("set_reduced_motion"):
		presentation.title_stage.set_reduced_motion(on)
	if presentation != null and presentation.get("hero_assets") != null and player != null:
		var rec: Dictionary = presentation.hero_assets.shell_of(player)
		var live = rec.get("liveliness")
		if live != null and is_instance_valid(live):
			live.set("reduced_motion_override", 1 if on else 0)
	var camp = screens.camp_page() if screens != null and screens.has_method("camp_page") and screens.camp_open() else null
	if camp != null and camp.get("customize") != null:
		camp.customize.set("reduced_motion", on)
	if ResourceLoader.has_cached(HIGHDRAFT_FX_PATH):
		var highdraft_fx := load(HIGHDRAFT_FX_PATH) as Script
		for node in find_children("*", "Node3D", true, false):
			if node.get_script() == highdraft_fx:
				node.reduced_motion = on


func _tell_comfort_followers() -> void:
	if is_inside_tree():
		get_tree().call_group(MotionPrefs.FOLLOWERS, "comfort_changed")


func set_reduce_flashes(on: bool, soft := false) -> void:
	FlashGuard.on = on
	FlashGuard.soft = on and soft
	_tell_comfort_followers()
	if is_inside_tree() and ResourceLoader.has_cached(FX_LIBRARY_PATH):
		var fx_lib := load(FX_LIBRARY_PATH) as Script
		for p in get_tree().get_nodes_in_group(String(fx_lib.get("HEAT_GROUP"))):
			fx_lib.call("set_heat", p)


func set_frame_smoothing(on: bool) -> void:
	frame_smoothing = on
	var smooth := on and not test_mode and _windowed()
	for arg in AppShell.cli_args():
		if arg == "--smoothing=0" or arg == "--smoothing=1":
			smooth = arg == "--smoothing=1"
	_smooth(smooth)


func set_vsync(on: bool) -> void:
	if test_mode or not _windowed():
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)


# 0 is no limit.
func set_frame_limit(frames: int) -> void:
	Engine.max_fps = frames


func set_colour_help(on: bool) -> void:
	var help := get_node_or_null("ColourHelp")
	if on and help == null:
		add_child(ColourHelp.new())
	elif not on and help != null:
		help.free()


func set_text_size(size: float) -> void:
	text_size = size
	if is_inside_tree():
		SettingsStore.hold_text_size(get_tree().root, size, size)


func set_wide_picture(on: bool) -> void:
	wide_picture = on
	if not is_inside_tree():
		return
	var window := get_tree().root
	if not window.size_changed.is_connected(_fit_picture):
		window.size_changed.connect(_fit_picture)
	_fit_picture()


func _fit_picture() -> void:
	var window := get_tree().root
	var fill := wide_fills(wide_picture, not test_mode and _windowed(), Array(AppShell.cli_args()), window.size)
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if fill else Window.CONTENT_SCALE_ASPECT_KEEP


static func wide_fills(wish: bool, played_window: bool, args: Array, size: Vector2i) -> bool:
	var fill := wish and played_window
	for arg in args:
		if arg == "--wide=0" or arg == "--wide=1":
			fill = arg == "--wide=1"
	return fill and size.y > 0 and size.x * 9 > size.y * 16


func _smooth(on: bool) -> void:
	if not is_inside_tree() or get_tree().physics_interpolation == on:
		return
	get_tree().physics_interpolation = on
	Engine.physics_jitter_fix = 0.0 if on else float(ProjectSettings.get_setting("physics/common/physics_jitter_fix", 0.5))
	reset_physics_interpolation()


func set_fullscreen(on: bool) -> void:
	if not _windowed():
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


# Godot consumes --windowed before user args reach GDScript, so --fullscreen=0 overrides the saved setting.
func launches_fullscreen(wanted: bool, args: Array) -> bool:
	if "--fullscreen=0" in args or "--fullscreen=1" in args:
		return args.rfind("--fullscreen=1") > args.rfind("--fullscreen=0")
	if test_mode or _launch_flag("--self-play"):
		return false
	return wanted


func pad_screen_key(event: InputEvent) -> int:
	if not (event is InputEventJoypadButton) or not event.pressed:
		return KEY_NONE
	var state: String = flow.state_name()
	if state == "title" and screens != null and screens.walk_live() and event.is_action("cl_interact"):
		return camp_hub.confirm_key()
	if event.button_index == JOY_BUTTON_A:
		if state == "title":
			if screens != null and screens.walk_live():
				return camp_hub.confirm_key()
			if screens != null and screens.walking():
				return KEY_NONE
			if screens != null and screens.overlay_open():
				return KEY_NONE
			if get_viewport().gui_get_focus_owner() != null:
				return KEY_NONE
			return KEY_SPACE
		if state == "summary" or state == "dead":
			if get_viewport().gui_get_focus_owner() != null:
				return KEY_NONE
			# Supper is the only way on from a won ride, so accept takes it.
			return KEY_SPACE if state == "summary" and flow.supper_due else KEY_N
	elif event.button_index == JOY_BUTTON_B:
		if state == "summary":
			return KEY_C
		if state == "dead":
			return KEY_N
	elif event.button_index == JOY_BUTTON_Y and state == "dead":
		return KEY_C
	elif event.button_index == JOY_BUTTON_Y and state == "summary":
		return KEY_K
	elif event.button_index == JOY_BUTTON_X and state == "dead":
		return KEY_T
	return KEY_NONE


func note_device(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		last_device = "kbm"
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.2):
		last_device = "pad"
	if Glyphs.device != last_device:
		Glyphs.device = last_device
		get_tree().call_group(Glyphs.GROUP, "sync_glyphs")


func _windowed() -> bool:
	return not AppShell.headless()


func capture_mouse(capture: bool) -> void:
	if test_mode or not _windowed():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture and not _dev_held else Input.MOUSE_MODE_VISIBLE


func mouse_captured() -> bool:
	return _windowed() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func menu_held() -> bool:
	return _dev_held or bool(get_meta("menu_held", false))


func set_menu_held(held: bool) -> void:
	_menu_held = held
	sync_holds()


func recapture_mouse() -> void:
	capture_mouse(flow.hands_on() and not menu_held() and not pause_wanted())


func _input(event: InputEvent) -> void:
	note_device(event)
	if test_mode:
		return
	if event is InputEventMouseMotion and mouse_captured():
		if camera != null:
			camera.look(event.relative)
		return
	if event is InputEventMouseButton:
		var panel_up: bool = panel != null and panel.visible
		if not mouse_captured() and event.pressed and (flow.hands_on() or screens.walk_live()) and not panel_up and not menu_held() and not pause_wanted():
			capture_mouse(true)
		return
	if event is InputEventJoypadButton:
		var pad_key := pad_screen_key(event)
		if pad_key != KEY_NONE and screen_key(pad_key):
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if flow.state_name() == "title" and event.is_action("ui_accept") and get_viewport().gui_get_focus_owner() is BaseButton:
		return
	var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if screen_key(key):
		get_viewport().set_input_as_handled()
		return
	if _dev_key(key):
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE:
		if mouse_captured():
			capture_mouse(false)
		elif not flow.hands_on():
			_quit()
		get_viewport().set_input_as_handled()


func _quit() -> void:
	get_tree().quit()


func _dev_key(key: int) -> bool:
	if not dev:
		return false
	match key:
		KEY_F2:
			Thunder.on = not Thunder.on
			@warning_ignore("unsafe_method_access")
			hud.toast("the ball owns the thunder: %s" % ("on" if Thunder.on else "off"))
			return true
		KEY_F3:
			toggle_interpolation()
			return true
		KEY_F4:
			if not _gameplay_ready:
				return true
			var saved := dump_tuning()
			hud.toast("tuning saved: %s" % saved if saved != "" else "tuning dump failed (see console)")
			return true
		KEY_F1:
			if panel == null:
				return true
			panel.visible = not panel.visible
			capture_mouse(not panel.visible and flow.in_play())
			return true
	return false


func _boot(step: String) -> void:
	if _launch_flag("--boot-profile"):
		print("SCRAPKEEP_BOOT %s ms=%d" % [step, Time.get_ticks_msec()])


static func _self_play_save() -> String:
	for folder in AppShell.flag_values("--self-play-save=", true):
		if folder.is_valid_filename() and not folder.contains("."):
			return folder
	return str(OS.get_process_id())


static func _launch_flag(flag: String) -> bool:
	return AppShell.has_flag(flag)


func screen_key(key: int) -> bool:
	if (launch_take != null and launch_take.busy()) or (key_gate != null and key_gate.holding()) or morning_playing():
		return true
	match flow.state_name():
		"title":
			if screens.jukebox_open():
				return screens.jukebox_key(key)
			if screens.radio_open():
				return screens.radio_key(key)
			if screens.walk_live():
				return screens.walk_key(key)
			if screens.walking():
				return false
			var accept := key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
			if flow.continue_ready and (accept or key == KEY_C):
				request_play("resume")
				return true
			# A new run gives up a saved one, so it goes by the pilot page, which has a way back.
			if key == KEY_P or (key == KEY_N and flow.continue_ready):
				request_play("pilot")
				return true
			if accept:
				request_play("start")
				return true
			if key == KEY_H:
				screens.toggle_help()
				return true
			if key == KEY_A:
				screens.toggle_achievements()
				return true
			if key == KEY_G:
				screens.toggle_settings()
				return true
			if key == KEY_K:
				if _gameplay_ready:
					screens.toggle_camp()
				else:
					request_play("camp")
				return true
			if dev and key == KEY_B and tuning.option(Tuning.MUSIC_KEY) == "ace":
				cycle_breath()
				screens.refresh_lab_row()
				return true
		"class_select":
			var cards: Array = flow.roster()
			if key >= KEY_1 and key < KEY_1 + mini(cards.size(), 9):
				var def: Resource = cards[key - KEY_1]
				if pilot_choosable(def):
					pick_pilot(flow.classes.find(def))
				return true
		"dead":
			if key == KEY_N:
				flow.new_run()
				return true
			if key == KEY_C:
				if _dead_c_latched:
					return true
				flow.open_class_select()
				return true
			if key == KEY_T and flow.can_replay_final_stage():
				flow.replay_stage(flow.final_stage())
				return true
		"summary":
			if summary_shut():
				if summary_latched:
					screens.latch_pressed()
				return true
			if flow.supper_due:
				if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and screens.accepts_yet():
					flow.go_to_supper()
				return true
			# These press the button that has the focus, and nothing else.
			if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				return get_viewport().gui_get_focus_owner() == null
			match key:
				# The page does not show Esc, but a press must not come to nothing.
				KEY_K, KEY_ESCAPE:
					screens.open_camp_from_summary()
				KEY_C:
					flow.press_start()
				KEY_N:
					flow.new_run()
				_:
					return not (dev or key in screens.FOCUS_KEYS)
			key_gate.hold_until(_next_screen_stands)
			return true
	return false


func _on_shockwave(_at: Vector3, strength: float) -> void:
	if camera != null:
		camera.shake(strength)
