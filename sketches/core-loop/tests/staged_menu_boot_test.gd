# smoke: solo (checks fresh-process staged menu boot cache and lazy loading)
extends SceneTree

# PLANT --plant-no-portrait -> [every seat has its portrait]
# PLANT --plant-stranger -> [in every seat stands its own pilot]

# Verifies Question C: main.tscn loads only the minimal title+menu script graph before
# SCRAPKEEP_MENU_READY, Settings/Help/Quit work immediately while gameplay scripts compile in
# the background, early Play opens portraits and a pending pilot pick can be cancelled,
# and full pilot select -> Stage 1 entry completes with zero errors.

const T := preload("res://tests/support/t.gd")

const DEFERRED_PATHS := [
	"res://src/world/world.gd",
	"res://src/combat/combat.gd",
	"res://src/build/build.gd",
	"res://src/presentation/presentation.gd",
	"res://src/ui/hud.gd",
	"res://src/core/run_state.gd",
	"res://src/movement/player_ball.gd",
	"res://src/ui/class_card.gd",
	"res://src/ui/camp_menu.gd",
	"res://src/ui/help_page.gd",
	"res://src/ui/settings_pages.gd",
	"res://src/ui/ending_sequence.gd",
	"res://src/world/victory_lap.gd",
]
const FRAMES_MAX := 6000
const PORTRAIT := "res://assets/ui/pilots/%s.png"

var _t := T.new("staged_menu_boot_test")


func _initialize() -> void:
	_run.call_deferred()


# A seat is empty if its portrait has left before the live cockpit under it is ready to be seen.
func _seats_filled(screens) -> bool:
	for card in screens.class_cards():
		if card.portrait_texture() == null or (card.preview_visible() and not card.preview.prepared()):
			return false
	return true


func _run() -> void:
	# 1. Fresh-process static closure guard on main.tscn.
	var scene := load("res://main.tscn") as PackedScene
	_t.check("main.tscn loads cleanly", scene != null)
	for path in DEFERRED_PATHS:
		_t.check("main.tscn does not statically preload %s" % path.get_file(),
			not ResourceLoader.has_cached(path), path)

	# 2. Staged menu-first boot: menu becomes ready BEFORE gameplay graph loads.
	var game := scene.instantiate()
	game.staged_boot_override = true
	game.ground_behind_menu = false
	var tmp_dir := "user://staged-boot-test-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	game.storage_dir = tmp_dir
	game.set_meta(&"intro_hold", true)
	root.add_child(game)
	await game.prepare()
	await process_frame

	_t.check("menu reports ready after staged prepare", game.menu_ready())
	_t.eq("staged boot lands on title", game.flow.state_name(), "title")
	_t.check("gameplay is not ready yet at MENU_READY", not game.gameplay_ready())
	_t.check("world.gd is still uncached at MENU_READY", not ResourceLoader.has_cached("res://src/world/world.gd"))
	_t.check("combat.gd is still uncached at MENU_READY", not ResourceLoader.has_cached("res://src/combat/combat.gd"))
	_t.check("presentation.gd is still uncached at MENU_READY", not ResourceLoader.has_cached("res://src/presentation/presentation.gd"))
	_t.check("hud.gd is still uncached at MENU_READY", not ResourceLoader.has_cached("res://src/ui/hud.gd"))

	var start_btn: Button = game.screens.button_for("start")
	_t.eq("the button says Play while the game still loads", start_btn.text, "Play")
	var settings_btn: Button = game.screens.button_for("settings")
	var help_btn: Button = game.screens.button_for("help")
	_t.check("title Play, Settings, Help buttons are visible at MENU_READY",
		start_btn != null and start_btn.visible and not start_btn.disabled
		and settings_btn != null and settings_btn.visible
		and help_btn != null and help_btn.visible)

	# 3. Settings and Help work immediately while gameplay is still loading.
	game.screen_key(KEY_G)
	_t.check("Settings opens immediately before gameplay is ready", game.screens.settings_open())
	game.screens.toggle_settings()
	_t.check("Settings closes cleanly", not game.screens.settings_open())

	game.screen_key(KEY_H)
	_t.check("Help opens immediately before gameplay is ready", game.screens.help_open())
	game.screens.toggle_help()
	_t.check("Help closes cleanly", not game.screens.help_open())

	# 4. Pressing Play before gameplay is ready holds Play cleanly and shows player-facing status.
	var pressed_early: bool = not game.gameplay_ready()
	_t.check("gameplay still loading when early Play is pressed", pressed_early)
	var resting: Rect2 = game.screens.button_for("start").get_global_rect()
	game.screen_key(KEY_SPACE)
	await process_frame
	_t.check("early Play stays on title and queues play_pending",
		game.flow.state_name() == "title" and game.play_pending(),
		"state=%s pending=%s" % [game.flow.state_name(), str(game.play_pending())])
	start_btn = game.screens.button_for("start")
	_t.check("early Play answers the press and cannot be pressed twice",
		start_btn != null and start_btn.disabled and start_btn.text == "Starting",
		start_btn.text if start_btn != null else "null")
	_t.eq("the pressed button keeps its width", start_btn.get_global_rect().size.x, resting.size.x)

	# 5. The pilot page opens a real roster while the world is absent. Back must drop a pending pick.
	game.request_play("pilot")
	var frames := 0
	while game.flow.state_name() != "class_select" and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	_t.check("pilots appear before the run is wired", not game.gameplay_ready() and game.world == null)
	var cards: Array = game.screens.class_cards()
	if T.plant_active("--plant-no-portrait"):
		cards[-1].preview.texture = null
	if T.plant_active("--plant-stranger"):
		cards[-1].preview.texture = cards[-2].preview.texture
	_t.check("every seat has its portrait", game.screens.roster_ready() and cards.all(
		func(card): return card.portrait_texture() != null))
	# The live view takes the portrait's place as soon as its script has loaded.
	_t.check("in every seat stands its own pilot", not cards.is_empty() and cards.all(_own_pilot),
		str(cards.filter(func(card): return not _own_pilot(card)).map(func(card): return card.def.id)))
	game.pick_pilot(0)
	_t.check("confirm waits for the world", game.play_pending() and game.flow.state_name() == "class_select")
	game.flow.show_title()
	_t.check("Back cancels confirmation", not game.play_pending())
	game.request_play("pilot")
	_t.eq("the pilot page reopens the roster", game.flow.state_name(), "class_select")
	game.screen_key(KEY_1)
	game.screen_key(KEY_2)
	var got_shot := false
	var looked := false
	var seats_stayed := true
	frames = 0
	while not game.gameplay_ready() and frames < FRAMES_MAX:
		await process_frame
		frames += 1
		seats_stayed = seats_stayed and _seats_filled(game.screens)
		var shot = game.screens.find_child("Boarding", true, false)
		if shot != null and shot.is_visible_in_tree() and shot.get_child_count() == 1:
			got_shot = shot.get_child(0).prepared() and shot.get_child(0).def.id == game.flow.classes[0].id
			if got_shot and not looked:
				var stick := InputEventJoypadMotion.new()
				stick.axis = JOY_AXIS_RIGHT_X
				stick.axis_value = 0.85
				root.push_input(stick)
				looked = shot.get_child(0).looking()
	await process_frame
	_t.check("right stick turns the cockpit before control", looked)
	_t.check("one live cockpit takes over the waiting shot", got_shot)
	_t.check("no seat goes empty while the park loads", seats_stayed)

	_t.check("background gameplay loader finishes within frame limit", game.gameplay_ready(), "%d frames" % frames)
	_t.check("every core gameplay module is wired after background load",
		game.world != null and game.combat != null and game.build != null
		and game.presentation != null and game.hud != null
		and game.player != null and game.camera != null
		and game.ctx != null and game.ctx.terrain != null and game.ctx.spawner != null)
	var flow_obj: Object = game.get(&"flow")
	var combat_obj: Object = game.get(&"combat")
	var build_obj: Object = game.get(&"build")
	var racks_obj: Object = build_obj.get(&"racks")
	var _wired: bool = _t.check("staged boot wires flow.piece_in_reach and combat.stall_near to build racks",
		racks_obj != null
		and flow_obj.get(&"piece_in_reach") == Callable(racks_obj, &"in_reach")
		and combat_obj.get(&"stall_near") == Callable(racks_obj, &"open_near"))
	_t.check("one confirmed pilot starts when the world is ready",
		game.flow.in_stage() and not game.play_pending() and game.run.class_id() == game.flow.classes[0].id,
		"state=%s pending=%s" % [game.flow.state_name(), str(game.play_pending())])

	# 6. Picking a pilot during staged boot enters Stage 1 cleanly.
	game.ctx.calm = true
	for _i in 4:
		await physics_frame
	_t.eq("pilot pick after staged boot enters stage", game.flow.state_name(), "stage")
	_t.eq("stage 1 is active", int(game.run.stage), 1)
	_t.check("player ball is unfrozen in stage 1", not game.player.frozen())
	_t.check("quick launch skips the unused deck", game.presentation.title_stage == null)
	game.flow.show_title()
	await process_frame
	_t.check("return builds the live title", game.presentation.title_stage != null and game.presentation.title_stage.active)

	# 7. Constant-sync guard for copied lightweight menu strings.
	var screens_script: Script = load("res://src/ui/screens.gd") as Script
	var player_fx_script: Script = load("res://src/presentation/player_fx.gd") as Script
	var camp_scrapbook_script: Script = load("res://src/ui/camp_scrapbook.gd") as Script
	_t.eq("Screens.KEEP_CLEAR_GROUP matches PlayerFx.KEEP_GROUP",
		String(screens_script.get("KEEP_CLEAR_GROUP")), String(player_fx_script.get("KEEP_GROUP")))
	_t.eq("Screens.CAMP_LINE_GROUP matches CampScrapbook.LINE_GROUP",
		String(screens_script.get("CAMP_LINE_GROUP")), String(camp_scrapbook_script.get("LINE_GROUP")))

	game.free()
	await process_frame
	_cleanup_dir(tmp_dir)
	quit(_t.verdict())


func _own_pilot(card: Control) -> bool:
	if card.preview is TextureRect:
		return card.preview.texture != null and card.preview.texture.resource_path == PORTRAIT % card.def.id
	return card.preview is SubViewportContainer and card.preview.def == card.def


func _cleanup_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	for sub in dir.get_directories():
		_cleanup_dir(path.path_join(sub))
	DirAccess.remove_absolute(path)
