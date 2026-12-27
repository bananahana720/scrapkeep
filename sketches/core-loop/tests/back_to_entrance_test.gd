extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const PauseMenu := preload("res://src/ui/pause_menu.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

# The pause menu's way back to the park's entrance. Each moment is left twice: by the row, and by quitting and
# Continue in a new game. What the save says afterwards has to be the same, field by field.

var _t := T.new("back_to_entrance_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "back_to_entrance_test")
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_row_order()
	await _c.start(1)
	await _in_a_hole()
	await _with_cards_open()
	await _in_a_warden_fight()
	await _way_out_open()
	await _save_unreadable()
	await _not_offered()
	_c.close()
	quit(_t.verdict())


func _menu():
	return _c.game.get_node("PauseMenu")


func _open():
	paused = false
	_menu().open()
	return _menu()


# A key asks, the same key again goes.
func _by_key(menu) -> void:
	Push.key(root, KEY_E)
	menu.step_arm(menu.ARM_GUARD)
	Push.key(root, KEY_E)


func _by_mouse(menu) -> void:
	Push.click(root, menu.row("entrance"))
	menu.step_arm(menu.ARM_GUARD)
	Push.click(root, menu.row("entrance"))


func _by_pad(menu) -> void:
	for i in 2:
		Push.pad(root, JOY_BUTTON_DPAD_UP)
	_t.eq("two steps up from Resume is the way back", menu.focused_id(), "entrance")
	Push.pad(root, JOY_BUTTON_A)
	menu.step_arm(menu.ARM_GUARD)
	Push.pad(root, JOY_BUTTON_A)


func _both_ways(moment: String, press: Callable) -> void:
	var quit_leaves: Dictionary = _c.files_after_quit()
	var run_id: String = _c.game.run.run_id
	var menu = _open()
	await _c.frames(2)
	press.call(menu)
	_t.check("%s: the menu is gone and the run goes on" % moment, not menu.is_open() and _c.game.flow.in_play() and _c.game.run.run_id == run_id, _c.game.flow.state_name())
	var by_row: Dictionary = _c.saved_now()
	paused = false
	await _c.built()
	paused = false
	_t.check("%s: Continue after a quit" % moment, await _c.again_from(quit_leaves))
	var by_quit: Dictionary = _c.saved_now()
	_t.check("%s: both saves are there" % moment, by_row.has("run.json") and by_row.has("run.json.park") and by_row.has("profile.json"), str(by_row.keys()))
	_t.eq("%s: the row leaves what a quit and Continue leave" % moment, "; ".join(_c.fields_apart(by_row, by_quit)).left(1500), "")
	paused = false
	await _c.built()


# Known by heart: counted from the top nothing before the new row moved, and Quit is still the last.
func _row_order() -> void:
	_t.eq("the rows stand in the known order", PauseMenu.ROWS.map(func(row): return row["id"]),
		["resume", "head_home", "restart", "notes", "radio", "breath", "settings", "entrance", "quit"])


func _in_a_hole() -> void:
	var game = _c.game
	var entrance: Vector3 = game.run.snapshot_value("entry_position")
	game.run.add_cogs(1756)
	game.run.add_part("boost_coil", "test")
	game.run.hp = 3.0
	game.player.reset_to(entrance + Vector3(0.0, 40.0, -60.0))
	var menu = _open()
	await _c.frames(20)
	_t.eq("the row says where it leads", menu.row("entrance").text, "Back to the park's entrance")
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for row in PauseMenu.ROWS:
		if menu.row(row["id"]).visible:
			_t.check("%s is on a small screen" % row["id"], screen.encloses(menu.row(row["id"]).get_global_rect()), str(menu.row(row["id"]).get_global_rect()))
	var there: Vector3 = game.player.shown_position()
	Push.key(root, KEY_E)
	_t.check("one press only asks", menu.is_open() and menu.armed() == "entrance" and menu.row("entrance").text == PauseMenu.ARM_WORDS["entrance"])
	Push.key(root, KEY_E)
	_t.check("a bounced key does not go", menu.is_open() and game.player.shown_position() == there)
	menu.step_arm(PauseMenu.ARM_SECONDS)
	_t.check("the question ends by itself", menu.armed() == "" and menu.row("entrance").text == "Back to the park's entrance")
	menu.close()
	await _both_ways("in a hole", _by_key)
	_t.check("the ball is at the entrance", _c.game.player.shown_position().distance_to(entrance) < 3.0, str(_c.game.player.shown_position()))
	_t.eq("with its cogs", _c.game.run.cogs, 1756)


func _with_cards_open() -> void:
	if not _c.game.player.tree.pending():
		_c.game.player.tree.open_checkpoint()
	await _c.frames(2)
	_t.check("cards are open", _c.game.player.tree.pending())
	await _both_ways("with cards open", _by_mouse)
	_t.check("the cards are still owed", _c.game.player.tree.pending())


func _in_a_warden_fight() -> void:
	var game = _c.game
	var rack: Vector3 = game.run.snapshot_value("entry_position") + Vector3(0.0, 1.0, -25.0)
	rack = game.ctx.terrain.drop_point(rack.x, rack.z, 1.0)
	game.player.reset_to(rack)
	game.events.world_fact.emit("forge_sold", rack)
	_t.eq("after a sale the row names the rack", _open().row("entrance").text, PauseMenu.BACK_WORDS.rack)
	_menu().close()
	await _both_ways("after a sale", _by_mouse)
	game = _c.game
	_t.check("the ball stands at the rack", game.player.shown_position().distance_to(rack) < 3.0)
	game.events.enemy_struck.emit(game.flow.warden, "ram", 10.0)
	game.flow.warden.hp *= 0.5
	_t.check("the Warden is awake", game.flow.engaged())
	_t.eq("once the Warden's fight has begun the row names its ground", _open().row("entrance").text, PauseMenu.BACK_WORDS.warden)
	_menu().close()
	await _both_ways("in a Warden fight", _by_pad)
	game = _c.game
	_t.check("the Warden is whole and asleep", not game.flow.engaged() and is_equal_approx(game.flow.warden_integrity(), 1.0))
	var before: Vector2 = game.flow.gate.before_warden()
	var ball: Vector3 = game.player.shown_position()
	_t.check("the ball stands before the Warden's ground", Vector2(ball.x, ball.z).distance_to(before) < 3.0, "%s, not at %s" % [ball, before])


func _way_out_open() -> void:
	_c.game.flow.unseal()
	await _c.ticks(4)
	_t.eq("the way out is open", _c.game.flow.state_name(), "gates")
	await _both_ways("with the way out open", _by_key)
	_t.eq("it still is", _c.game.flow.state_name(), "gates")


# The run on the disk is damaged, and the copy beside it as well. A quit would lose it, the row does not.
func _save_unreadable() -> void:
	var good: PackedByteArray = FileAccess.get_file_as_bytes(_c.path)
	var menu = _open()
	_c.put_file(_c.path, "{".to_utf8_buffer())
	_c.put_file(_c.path + ".bak", "{".to_utf8_buffer())
	var cogs: int = _c.game.run.cogs
	_by_key(menu)
	_t.check("without a readable save the run stays, and the menu says why", menu.is_open() and menu.note_text() != "" and _c.game.flow.in_play() and _c.game.run.cogs == cogs, menu.note_text())
	menu.close()
	paused = false
	_c.put_file(_c.path, good)


func _not_offered() -> void:
	var game = _c.game
	game.flow.enter_stage(game.ctx.stages.last_of(1), Vector3.FORWARD, false)
	game.flow.enter_boss(Vector3.FORWARD)
	_t.eq("the boss hall", game.flow.state_name(), "boss")
	var menu = _open()
	_t.check("a boss hall has no way back to a park", menu.is_open() and not menu.row("entrance").visible)
	_by_key(menu)
	_t.check("and its key does nothing", menu.is_open() and menu.armed() == "" and game.flow.state_name() == "boss")
	menu.close()
	paused = false
	game.run.damage(99999.0, "test")
	_t.check("a dying run cannot be paused", game.run.over and not menu.can_open() and not game.flow.can_go_back())
	menu.open()
	_t.check("nor taken back", not menu.is_open() and not game.flow.go_back())
