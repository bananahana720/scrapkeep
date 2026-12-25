extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Profile := preload("res://src/core/profile.gd")
const Achievements := preload("res://src/core/achievements.gd")
const ShiftBoard := preload("res://src/core/shift_board.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const FlourishRows := preload("res://src/presentation/flourish_rows.gd")
const CampMenu := preload("res://src/ui/camp_menu.gd")
const CustomizePage := preload("res://src/ui/customize_page.gd")
const WorkOrdersPage := preload("res://src/ui/work_orders_page.gd")
const AchievementsPage := preload("res://src/ui/achievements_page.gd")
const MorningCard := preload("res://src/ui/morning_card.gd")
const T := preload("res://tests/support/t.gd")

# Which pilots a player can choose. A pilot whose row does not say body_ready can be freed and met, and is
# offered nowhere: no card, no number key, no line in Camp, no portrait, no job, no mark. With every pilot
# freed the choice is exactly the ones below. Tests, bots and the dev start still begin a run with anybody,
# and a run that waits in a save goes on with whoever it belongs to.

const CHOICE := ["pylon_engineer", "runner_gunner", "remembered_cannon"]
const KEST := "demolitions_caster"
const DIR := "user://pilot_choice_test/"

var _t := T.new("pilot_choice_test")
var _game
var _waiting: Array = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	_game = Game.new()
	_game.test_mode = true
	_game.run_store_path = DIR + "run.json"
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_waiting = ClassDef.all().filter(func(def): return not def.body_ready)
	var profile = _game.ctx.profile
	_t.eq("four pilots wait for a body", _waiting.size(), 4)
	for def in ClassDef.all():
		profile.unlock_pilot(def.id)
	for def in _waiting:
		_t.check("%s is freed and not choosable" % def.id, _game.pilot_unlocked(def) and not _game.pilot_choosable(def))
	await _cards_and_keys()
	_pages(profile)
	_words()
	_orders_kept()
	await _starts()
	await _saved_run(profile)
	_game.free()
	quit(_t.verdict())


func _open_select() -> void:
	_game.flow.show_title()
	_game.flow.open_class_select()
	await _frames(20)


func _cards_and_keys() -> void:
	await _open_select()
	var cards: Array = _game.screens.class_cards()
	_t.eq("everything freed offers exactly three", cards.map(func(c): return c.def.id), CHOICE)
	_t.check("and none of them is locked", cards.all(func(c): return not c.locked))
	_t.eq("the cards count one, two, three", cards.map(func(c): return c.key), ["key_1", "key_2", "key_3"])
	for i in range(CHOICE.size(), 9):
		_game.screen_key(KEY_1 + i)
	_t.eq("no further number starts anybody", _game.flow.state_name(), "class_select")
	for i in CHOICE.size():
		await _open_select()
		_game.screen_key(KEY_1 + i)
		await _frames(3)
		_t.eq("key %d starts its card's pilot" % (i + 1), _game.run.class_id() if _game.flow.in_play() else "", CHOICE[i])
	_game.flow.show_title()
	await _frames(3)


func _names_nobody(where: String, text: String) -> void:
	for def in _waiting:
		_t.check("%s does not name %s" % [where, def.display_name], not text.contains(def.display_name), text.left(400))


func _pages(profile) -> void:
	var read: Dictionary = CampMenu.reading(_game)
	_t.eq("Camp counts the three", read["lines"][0], "3 / 3 pilots ready")
	_names_nobody("Camp", "\n".join(read["lines"]))
	var paint := CustomizePage.new()
	root.add_child(paint)
	paint.open(profile, _game.progress)
	_t.eq("the paint page paints the three", ClassDef.all().map(func(def): return def.id).filter(paint.pick_pilot), CHOICE)
	_t.eq("and has a portrait for each", paint.find_children("Portrait_*", "Button", true, false).map(func(b): return String(b.name).trim_prefix("Portrait_")), CHOICE)
	paint.free()
	var orders := WorkOrdersPage.new()
	root.add_child(orders)
	for sitting in [false, true]:
		orders.refresh(profile, sitting)
		for tab in ["orders", "overrides"]:
			orders.show_tab(tab)
			_names_nobody("work orders, %s" % tab, _text_under(orders))
		for id in ShiftBoard.all_rungs():
			var pilot := String(ShiftBoard.all_rungs()[id].get("pilot", ""))
			if ClassDef.waits_for_body(pilot):
				_t.check("the shift board does not ask for %s" % id, not ShiftBoard.world_rung_shown(id, profile, sitting))
	orders.free()
	var wall := AchievementsPage.new()
	root.add_child(wall)
	wall.refresh(profile, _game.progress)
	for id in Achievements.ids():
		if ClassDef.waits_for_body(Achievements.rider_of(id)):
			_t.check("the trophy wall does not ask for %s" % id, not wall.rows.has(id))
	var earned := Profile.new(DIR + "earned.json")
	earned.load_profile()
	earned.earn("brindle_mark_kest", 1.0)
	wall.refresh(earned, _game.progress)
	_t.check("an earned one stays on the wall", wall.rows.has("brindle_mark_kest"))
	wall.free()


func _text_under(node: Node) -> String:
	var out := PackedStringArray()
	for child in node.find_children("*", "Control", true, false):
		if child is Label or child is Button:
			out.append(child.text)
	return "\n".join(out)


# What a freeing puts on the screen: its card or stamp, the toast, and what the board says it pays.
func _words() -> void:
	for id in FlourishRows.ROWS:
		_t.check("%s calls nobody a new pilot" % id, not str(FlourishRows.ROWS[id]).to_lower().contains("new pilot"))
	for def in _waiting:
		_t.check("%s's freeing pays no pilot" % def.id, not ShiftBoard.pays_words({"pilot": def.id}).to_lower().contains("pilot"))
	_t.eq("Rivet's does", ShiftBoard.pays_words({"pilot": "runner_gunner"}), "Signs on a pilot")
	_t.eq("the end of a shift shows an open lock beside these alone", ClassDef.all().map(func(def): return def.id).filter(MorningCard.shows_lock), CHOICE)


# An older save has one of the four pinned, and named as the last pilot.
func _orders_kept() -> void:
	var path := DIR + "old.json"
	var old := Profile.new(path)
	old.load_profile()
	for def in ClassDef.all():
		old.unlock_pilot(def.id)
	old.set_last_pilot(KEST)
	old.camp_set(WorkOrders.CAMP_KEY, {"pinned": ["wo_kest_1"]})
	_t.check("an older save is written", old.save(), old.last_error)
	var profile := Profile.new(path)
	profile.load_profile()
	_t.eq("Kest's job is not shown", WorkOrders.active_ids(profile), [])
	var pinned: Array = WorkOrders.ensure_default_pin(profile)
	_t.check("another job takes the clip", pinned.size() == 1 and not WorkOrders.waits_for_body(pinned[0]), str(pinned))
	WorkOrders.unpin(profile, pinned[0])
	profile.save()
	var again := Profile.new(path)
	again.load_profile()
	_t.check("the save still holds Kest's job", (again.camp_get(WorkOrders.CAMP_KEY)["pinned"] as Array).has("wo_kest_1"), str(again.camp_get(WorkOrders.CAMP_KEY)))
	_t.check("and every freed pilot", ClassDef.all().all(func(def): return def.starter or again.has_pilot(def.id)))
	_t.eq("and the last pilot", again.last_pilot(), KEST)


func _starts() -> void:
	for i in _game.flow.classes.size():
		var def: Resource = _game.flow.classes[i]
		await _open_select()
		_game.flow.choose_class(i)
		await _frames(2)
		_t.eq("%s starts by index" % def.id, _game.run.class_id() if _game.flow.in_play() else "", def.id)
		_game.flow.show_title()
		await _frames(2)
		_t.check("%s starts from the title" % def.id, _game.flow.launch_from_title(def) and _game.run.class_id() == def.id)
		_game.run.damage(99999.0, "test")
		await _frames(12)
		_game.flow.new_run()
		await _frames(2)
		_t.eq("a bot goes on with %s" % def.id, _game.run.class_id(), def.id)
		_game.run.damage(99999.0, "test")
		await _frames(12)
		_game.bot_driven = false
		_game.flow.new_run()
		_game.bot_driven = true
		await _frames(2)
		var next: String = def.id if def.body_ready else CHOICE[0]
		_t.eq("the run after %s's is ridden by %s" % [def.id, next], _game.run.class_id(), next)
		_game.flow.show_title()
		await _frames(2)


func _saved_run(profile) -> void:
	_game.flow.launch_from_title(ClassDef.by_id(KEST))
	await _frames(2)
	_game.run.add_cogs(7)
	_game.flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	var id: String = _game.run.run_id
	_game.flow.show_title()
	await _frames(3)
	_t.eq("Kest was the last pilot", profile.last_pilot(), KEST)
	_t.eq("the next run goes to the first of the three", _game.gate_pilot().id, CHOICE[0])
	_t.eq("Kest's own run is still offered", _game.gate_label(), "Continue as Kest")
	_t.check("and goes on", _game.flow.resume_run() and _game.run.run_id == id and _game.run.class_id() == KEST and _game.run.stage == 2,
		"%s as %s in stage %d" % [_game.run.run_id, _game.run.class_id(), _game.run.stage])
	_t.eq("Kest stays the last pilot in the save", profile.last_pilot(), KEST)
