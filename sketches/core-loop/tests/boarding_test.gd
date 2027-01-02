# smoke: solo (three staged starts, each still loading its park when the player presses)
extends SceneTree

# PLANT --plant-no-page -> [the picked pilot's portrait stands]

# What stands on the screen between a pick and the park. A pilot who is picked is sent off with portrait, loading
# bar and a way back, also when that card was not dealt yet. An older save whose last pilot nobody can choose now
# is carried on, and its next run goes to a pilot who can be chosen. None of them leaves an empty page.

const ClassDef := preload("res://src/core/class_def.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://boarding_test/"
const PATCH := "line_splicer"
const THIRD := "demolitions_caster"
const PORTRAIT := "res://assets/ui/pilots/%s.png"
const FRAMES_MAX := 6000

var _t := T.new("boarding_test")
var _game


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_sweep()
	_run.call_deferred()


func _run() -> void:
	await _boot()
	await _each_pilot()
	await _card_not_dealt()
	var old := await _older_save()
	await _continue_as_patch(old)
	await _launch_from_camp(old)
	_sweep()
	quit(_t.verdict())


func _sweep() -> void:
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# The menu stands and the park is still to come.
func _boot() -> void:
	_game = load("res://main.tscn").instantiate()
	_game.staged_boot_override = true
	_game.ground_behind_menu = false
	_game.storage_dir = DIR
	root.add_child(_game)
	await _game.prepare()
	await process_frame


func _close() -> void:
	_game.free()
	_game = null
	await process_frame


func _page() -> TextureRect:
	return _game.screens.find_child("Boarding", true, false)


# Waits for the park. False when a page without a picture stood on the screen at any time.
func _loaded(ended: Callable) -> bool:
	var filled := true
	for i in FRAMES_MAX:
		if ended.call():
			break
		await process_frame
		var page := _page()
		filled = filled and (page == null or not page.is_visible_in_tree() or page.texture != null or page.get_child_count() > 0)
	return filled


func _bar() -> Control:
	return _game.screens.find_child("PlayStatus", true, false)


func _open_choice() -> void:
	_game.request_play("pilot")
	await _loaded(func(): return _game.flow.state_name() == "class_select")


# Whoever is picked stands on the page, however often it is asked for.
func _each_pilot() -> void:
	for def in ClassDef.all():
		_game.ctx.profile.unlock_pilot(def.id)
	var choice := ClassDef.all().filter(func(def): return def.body_ready)
	for i in choice.size():
		await _open_choice()
		_game.screen_key(KEY_1 + i)
		var page := _page()
		var things: int = page.get_parent().get_child_count() if page != null else 0
		for again in 2:
			_t.eq("key %d shows its pilot, call %d" % [i + 1, again + 1], page.texture.resource_path if page != null and _page() == page and page.texture != null else "none", PORTRAIT % choice[i].id)
			_game.screens.wait_for_park(_index(choice[i].id))
		_t.check("and one page only", page != null and page.get_parent().get_child_count() == things)
		_game.flow.show_title()
		await _frames(1)
	_t.check("the park still loads", not _game.gameplay_ready())


# ClassDef makes new rows at every call, so a pilot is looked up in the game's own list by id.
func _index(id: String) -> int:
	var at: int = _game.flow.classes.find_custom(func(def): return def.id == id)
	_t.check("%s is in the game's list" % id, at >= 0)
	return at


func _card_not_dealt() -> void:
	await _open_choice()
	# The choice deals every card as it opens. A window of another width asks for new ones, here only two.
	root.size = Vector2i(900, 600)
	root.content_scale_size = root.size
	await _frames(2)
	_game.screens.prepare_card()
	_game.screens.prepare_card()
	_t.check("the third card is not dealt and the park still loads", not _game.screens.roster_ready() and not _game.gameplay_ready())
	_game.screen_key(KEY_3)
	if T.plant_active("--plant-no-page"):
		_page().texture = null
	var page := _page()
	_t.check("the picked pilot's portrait stands", page != null and page.is_visible_in_tree() and page.texture != null and page.texture.resource_path == PORTRAIT % THIRD,
		"none" if page == null else str(page.texture))
	_t.check("with the loading bar", _bar().is_visible_in_tree() and _game.play_pending())
	var things: int = page.get_parent().get_child_count() if page != null else 0
	_game.screens.wait_for_park(_index(THIRD))
	_t.check("asked again, the same page stands alone", page != null and _page() == page and page.get_parent().get_child_count() == things)
	await _frames(3)
	_t.check("and stays filled", page != null and _page() == page and (page.texture != null or page.get_child_count() > 0))
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("Esc leads back to the title", not _game.gameplay_ready() and _game.flow.state_name() == "title" and _page() == null and not _bar().is_visible_in_tree() and not _game.play_pending(),
		"state %s, pending %s" % [_game.flow.state_name(), _game.play_pending()])


# Patch waits in a run in the second park, and is the last pilot. The files are handed back as they lie there.
func _older_save() -> Dictionary:
	await _loaded(func(): return _game.gameplay_ready())
	await _frames(3)
	_game.ctx.calm = true
	_game.flow.launch_from_title(ClassDef.by_id(PATCH))
	await _frames(3)
	_game.flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	await _frames(3)
	_game.flow.show_title()
	await _frames(3)
	await _close()
	var out := {}
	for file in DirAccess.get_files_at(DIR):
		out[file] = FileAccess.get_file_as_bytes(DIR + file)
	_t.check("an older save is written", out.has("run.json") and out.has("profile.json"), str(out.keys()))
	return out


func _put(files: Dictionary) -> void:
	_sweep()
	for file in files:
		FileAccess.open(DIR + file, FileAccess.WRITE).store_buffer(files[file])


func _continue_as_patch(old: Dictionary) -> void:
	_put(old)
	await _boot()
	_t.eq("Patch was the last pilot", _game.ctx.profile.last_pilot(), PATCH)
	_t.check("the run waits", _game.flow.continue_ready and not _game.gameplay_ready())
	_game.screen_key(KEY_SPACE)
	_t.check("Continue shows the loading bar", _bar().is_visible_in_tree() and _game.play_pending())
	var filled := await _loaded(func(): return _game.flow.in_play())
	_t.check("the waiting run goes on as Patch", _game.flow.in_play() and _game.run.class_id() == PATCH and _game.run.stage == 2, "%s in stage %d" % [_game.run.class_id(), _game.run.stage])
	_t.check("Continue leaves no empty page", filled and _page() == null)
	_game.ctx.calm = true
	_game.run.damage(99999.0, "test")
	await _frames(12)
	_t.check("Patch's run ends", _game.run.over and not _game.flow.in_play(), _game.flow.state_name())
	_game.screen_key(KEY_N)
	filled = await _loaded(func(): return _game.flow.in_play())
	_t.eq("New run goes to the first who can be chosen", _game.run.class_id() if _game.flow.in_play() else _game.flow.state_name(), _first())
	_t.check("New run leaves no empty page", filled and _page() == null)
	await _close()


func _launch_from_camp(old: Dictionary) -> void:
	_put(old)
	DirAccess.remove_absolute(DIR + "run.json")
	DirAccess.remove_absolute(DIR + "run.json.park")
	await _boot()
	_t.check("no run waits, and Patch was the last pilot", not _game.flow.continue_ready and _game.ctx.profile.last_pilot() == PATCH)
	_game.screen_key(KEY_K)
	_t.check("Camp waits for the park", _game.play_pending() and not _game.gameplay_ready())
	var filled := await _loaded(func(): return _game.gameplay_ready() and not _game.play_pending())
	await _frames(5)
	_t.check("Camp opens", _game.screens.camp_open())
	await _roll_to_gate()
	_game.screen_key(KEY_SPACE)
	filled = await _loaded(func(): return _game.flow.in_play()) and filled
	_t.eq("Launch goes to the first who can be chosen", _game.run.class_id() if _game.flow.in_play() else _game.flow.state_name(), _first())
	_t.check("Launch leaves no empty page", filled and _page() == null)
	await _close()


func _roll_to_gate() -> void:
	var hub = _game.camp_hub
	var toward: Vector3 = hub.root.global_position - hub.zone_position("gate")
	toward.y = 0.0
	var at: Vector3 = hub.zone_position("gate") + toward.normalized() * 1.5
	at.y = 1.3
	_game.player.reset_to(at)
	_game.player.body().global_position = at
	for i in 4:
		await physics_frame


func _first() -> String:
	return ClassDef.all().filter(func(def): return def.body_ready)[0].id
