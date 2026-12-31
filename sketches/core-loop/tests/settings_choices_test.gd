extends SceneTree

const Game := preload("res://src/game.gd")
const Bindings := preload("res://src/core/bindings.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const PauseMenu := preload("res://src/ui/pause_menu.gd")
const SettingsPages := preload("res://src/ui/settings_pages.gd")
const VolumeRow := preload("res://src/ui/volume_row.gd")
const Juice := preload("res://src/presentation/juice.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const T := preload("res://tests/support/t.gd")

# What a player chooses in the settings works at once and is still there after a restart: rumble apart from
# screen shake, each invert alone, the width of the picture, the frame limit, the keys that move the ball. A file from
# before these rows keeps the pad as strong as the screen shake was, and a page goes back to how the game came.

var _t := T.new("settings_choices_test")
var _game: Game

@warning_ignore_start("return_value_discarded")


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _boot(file: String) -> void:
	var dir := "user://test-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var out := FileAccess.open(dir.path_join(SettingsStore.FILE), FileAccess.WRITE)
	out.store_string(file)
	out.close()
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	await _frames(5)


func _keys(action: String) -> Array:
	return InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool: return e is InputEventKey).map(func(e: InputEventKey) -> Key: return e.physical_keycode)


func _page() -> SettingsPages:
	var menu: PauseMenu = _game.get_node("PauseMenu")
	return menu.settings_page()


func _bind(page: SettingsPages, id: String, code: Key) -> void:
	page.press(id)
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	page.handle(event)


func _run() -> void:
	await _boot('{"volumes": {}, "comfort": {"shake": 0.2}, "look": {"invert_y": 1.0}}')
	var page := _page()
	var juice: Juice = _game.presentation.juice
	var camera: ChaseCamera = _game.camera
	_t.near("an old file rumbles as much as it shook", juice.comfort("rumble"), 0.2)
	_t.check("an old file turns the stick over and leaves the mouse", camera.invert_y and not camera.mouse_invert_y)

	(page.row("shake") as VolumeRow).set_level(0.0)
	_t.near("no shake leaves the rumble", juice.comfort("rumble"), 0.2)
	(page.row("rumble") as VolumeRow).set_level(0.9)
	_t.check("rumble has its own row", is_equal_approx(juice.comfort("rumble"), 0.9) and juice.comfort("shake") == 0.0)

	var pitch: float = camera.pitch
	camera.look(Vector2(0.0, 10.0))
	var down: float = camera.pitch - pitch
	page.press("mouse_invert_y")
	pitch = camera.pitch
	camera.look(Vector2(0.0, 10.0))
	_t.near("the mouse turned over looks the other way as far", camera.pitch - pitch, -down)

	var aim: Vector3 = camera.aim_forward()
	page.press("view_add")
	_t.near("a wider picture is on at once", camera.view_add, 5.0)
	_t.check("and the aim stays", camera.aim_forward().is_equal_approx(aim))
	page.press("frame_limit")
	page.press("frame_limit")
	_t.eq("the second limit after none is 60", Engine.max_fps, 60)

	page.press("text_size")
	page.press("text_size")
	page.press("colour_help")
	_t.check("larger words and colour help are on at once", is_equal_approx(root.content_scale_factor, 1.2) and _game.has_node("ColourHelp"), "words %s" % root.content_scale_factor)

	_bind(page, "move_left", KEY_J)
	_t.eq("left moves to J and keeps its arrow", _keys("cl_left"), [KEY_J, KEY_LEFT])
	_bind(page, "jump", KEY_LEFT)
	_t.check("a spare arrow goes to whoever asks", _keys("cl_left") == [KEY_J] and _keys("cl_jump") == [KEY_LEFT], "%s %s" % [_keys("cl_left"), _keys("cl_jump")])
	_bind(page, "move_back", KEY_J)
	_t.check("a direction's own key is not taken from it", _keys("cl_back") == [KEY_S, KEY_DOWN] and page.notice_text().begins_with("Left uses"), page.notice_text())

	# The next start, with the file this one left.
	var file := FileAccess.get_file_as_string(_game.storage_dir.path_join(SettingsStore.FILE))
	_game.queue_free()
	await _frames(3)
	Engine.max_fps = 0
	root.content_scale_factor = 1.0
	Bindings.register_actions()
	await _boot(file)
	page = _page()
	juice = _game.presentation.juice
	camera = _game.camera
	_t.check("after a restart all of it holds", is_equal_approx(juice.comfort("rumble"), 0.9) and juice.comfort("shake") == 0.0 and camera.mouse_invert_y
		and camera.view_add == 5.0 and Engine.max_fps == 60 and _keys("cl_left") == [KEY_J]
		and is_equal_approx(root.content_scale_factor, 1.2) and _game.has_node("ColourHelp"), file)

	for name: String in ["display", "look", "feel", "comfort"]:
		page.reset_page(name)
	_t.check("the pages go back to how the game came", juice.comfort("rumble") == 1.0 and juice.comfort("shake") == 1.0 and not camera.mouse_invert_y and not camera.invert_y
		and camera.view_add == 0.0 and Engine.max_fps == 0 and root.content_scale_factor == 1.0 and not _game.has_node("ColourHelp"))
	_t.eq("the keys have a reset of their own", _keys("cl_left"), [KEY_J])
	page.press("reset")
	_t.eq("which gives A back", _keys("cl_left"), [KEY_A, KEY_LEFT])
	_game.queue_free()
	await _frames(2)
	quit(_t.verdict())
