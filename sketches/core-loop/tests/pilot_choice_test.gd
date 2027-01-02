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
const Codex := preload("res://src/core/codex.gd")
const CombatCodex := preload("res://src/combat/codex_entries.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const LogbookPage := preload("res://src/ui/logbook_page.gd")
const Parts := preload("res://src/build/parts.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Secrets := preload("res://src/core/secrets.gd")
const MorningCard := preload("res://src/ui/morning_card.gd")
const T := preload("res://tests/support/t.gd")

# Which pilots a player can choose. A pilot whose row does not say body_ready can be freed and met, and is
# offered nowhere: no card, no number key, no line in Camp, no portrait, no job, no mark. With every pilot
# freed the choice is exactly the ones below. Tests, bots and the dev start still begin a run with anybody,
# and a run that waits in a save goes on with whoever it belongs to.

const CHOICE := ["pylon_engineer", "runner_gunner", "demolitions_caster", "tarn", "remembered_cannon"]
const KEST := "demolitions_caster"
# One who still waits, for what an older save may hold.
const TALLY := "tally"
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
	_t.eq("two pilots wait for a body", _waiting.size(), 2)
	for def in ClassDef.all():
		profile.unlock_pilot(def.id)
	for def in _waiting:
		_t.check("%s is freed and not choosable" % def.id, _game.pilot_unlocked(def) and not _game.pilot_choosable(def))
	await _cards_and_keys()
	_pages(profile)
	_words()
	_parts()
	_codes()
	_logbook()
	_cards()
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
	_t.eq("everything freed offers exactly five", cards.map(func(c): return c.def.id), CHOICE)
	_t.check("and none of them is locked", cards.all(func(c): return not c.locked))
	_t.eq("the cards count one to five", cards.map(func(c): return c.key), ["key_1", "key_2", "key_3", "key_4", "key_5"])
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
	_t.eq("Camp counts the five", read["lines"][0], "5 / 5 pilots ready")
	_names_nobody("Camp", "\n".join(read["lines"]))
	var paint := CustomizePage.new()
	root.add_child(paint)
	paint.open(profile, _game.progress)
	_t.eq("the paint page paints the five", ClassDef.all().map(func(def): return def.id).filter(paint.pick_pilot), CHOICE)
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
	earned.earn("brindle_mark_tally", 1.0)
	wall.refresh(earned, _game.progress)
	_t.check("an earned one stays on the wall", wall.rows.has("brindle_mark_tally"))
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


# Everything the five can earn is earned. What only the others can open stays out of every offer.
func _parts() -> void:
	var rich := Profile.new(DIR + "rich.json")
	rich.load_profile()
	for id in Achievements.all_rows():
		if not ClassDef.waits_for_body(Achievements.rider_of(id)):
			rich.earn(id, 1.0)
	for id in WorkOrders.CREW_ORDERS:
		if not WorkOrders.waits_for_body(id):
			rich.settle(WorkOrders.SETTLE_ORDER_PREFIX + id)
	for maker in WorkOrders.LICENSES:
		rich.set_stat(WorkOrders.LICENSE_SHIFT_STAT_PREFIX + maker, 99.0)
	rich.set_stat(ShiftBoard.PUNCH_STAT, 999.0)
	var was: Dictionary = Parts.opened_items
	Parts.opened_items = {}
	for id in ShiftBoard.opened_items(rich):
		Parts.opened_items[id] = true
	_t.check("the shift board opens its other parts", Parts.opened_items.has("strike_pocket") and Parts.opened_items.has("reserve_tank"))
	var of_jobs: Array[String] = ["ring_wave", "flywheel", "long_lane", "warhead_slug", "heavy_breech"]
	var _told: bool = _t.check("and the parts of Kest's and Tarn's jobs", Parts.opened_items.has_all(of_jobs), str(Parts.opened_items.keys()))
	for pilot in CHOICE:
		var pool: Array = Parts.offer_pool(pilot, ItemGen.RARITIES)
		_t.check("%s is offered an opened part" % pilot, pool.has("strike_pocket"))
		for id in ["salvage_drone"]:
			_t.check("%s is never offered %s" % [pilot, id], not pool.has(id))
	Parts.opened_items = was


func _codes() -> void:
	var fresh := Profile.new(DIR + "codes.json")
	fresh.load_profile()
	var page := WorkOrdersPage.new()
	root.add_child(page)
	page.refresh(fresh)
	page.show_tab("overrides")
	_t.eq("every code is listed, as each opens with a deed anybody can do", page.override_rows.keys(), MetaOptions.OVERRIDE_CODES.keys())
	_t.check("and counted", _text_under(page).contains("0 of 6 override codes armed"), _text_under(page).left(300))
	_t.check("none of them says no more than Locked", not _text_under(page).contains("Locked."))
	fresh.settle("order:wo_kest_3")
	page.refresh(fresh)
	page.show_tab("overrides")
	_t.check("an order still opens its code", MetaOptions.override_open("code_cut_governor", fresh) and page.override_rows.has("code_cut_governor")
		and _text_under(page).contains("of 6 override codes"))
	page.free()


func _logbook() -> void:
	var fresh := Profile.new(DIR + "logbook.json")
	fresh.load_profile()
	for id in ["dig_rescued", "brindle_routed", "ledger_balanced", "patch_spliced"]:
		fresh.earn(id, 1.0)
	var codex := Codex.new()
	codex.storage_dir = DIR
	for entry in CombatCodex.all():
		codex.declare(entry)
	var kits: Array = CombatCodex.ENTRIES.filter(func(row: Dictionary) -> bool: return ClassDef.waits_for_body(str(row.get("kit", "")))).map(func(row): return row["id"])
	_t.eq("four rows are about the moves of those who wait", kits.size(), 4)
	var page := LogbookPage.new()
	root.add_child(page)
	page.refresh(codex, fresh)
	var listed: int = page.rows.size()
	_t.check("the Logbook lists none of them", listed > 0 and not kits.any(func(id): return page.rows.has(id)))
	_t.check("and counts none", _text_under(page).contains("0 of %d field entries" % listed))
	codex.mark_known("tally_eyeshade")
	page.refresh(codex, fresh)
	_t.check("one that was found is listed", page.rows.has("tally_eyeshade") and _text_under(page).contains("1 of %d field entries" % (listed + 1)))
	page.show_tab("arcs")
	for def in _waiting:
		var cast := "patch" if def.id == "line_splicer" else String(def.id)
		page.open_arc(cast)
		_t.check("no chapter asks to fly %s" % def.display_name, not page.detail.text.contains("flying %s" % def.display_name) and not page.detail.text.contains("Fly %s" % def.display_name), page.detail.text)
	_t.eq("Tally's card has the one chapter that is told", PilotStory.card_for(TALLY, fresh)["total"], 1)
	for id: String in ["pylon_engineer", KEST, "tarn"]:
		_t.eq("%s's has all five" % id, PilotStory.card_for(id, fresh)["total"], 5)
	fresh.earn("dig_mark_tally", 1.0)
	_t.eq("a chapter that was told stays", PilotStory.card_for(TALLY, fresh)["punched"], 2)
	page.show_tab("pairs")
	_t.check("a pairing has somebody who can ride", page.pair_rows.size() == 20 and not page.pair_rows.has("patch_tally") and page.pair_rows.has("kest_sable"), str(page.pair_rows.keys()))
	_t.check("and only those are counted", _text_under(page).contains("0 of 20 pilot pairings"))
	codex.mark_known("pair.patch_tally.3")
	page.show_tab("pairs")
	_t.check("a finished one is listed and counted", page.pair_rows.has("patch_tally") and _text_under(page).contains("1 of 21 pilot pairings"))
	page.free()
	codex.free()


# A paint nobody can wear is given and not announced.
func _cards() -> void:
	var _named: bool = _t.check("the Waking's card names its paint once Tarn can wear it", Achievements.toast_text("waking_stilled").contains("New look"), Achievements.toast_text("waking_stilled"))
	_t.check("another card still does", Achievements.toast_text("kills_1000").contains("New look"))
	for pilot in Secrets.PAINT_ROWS:
		var id: String = Secrets.PAINT_ROWS[pilot]
		_game.events.achievement_earned.emit(id)
		_t.eq("the card of %s" % id, Achievements.toast_text(id) in _game.hud.ach_waiting() + _game.hud.ach_toasts(), CHOICE.has(pilot))
	_game.events.world_entered.emit(2)
	_game.events.boss_defeated.emit()
	_t.check("the Waking still pays its paint into the save", _game.ctx.profile.has_cosmetic("paint_tarn_dig"))


# An older save has the job of one who waits pinned, and named as the last pilot.
func _orders_kept() -> void:
	var path := DIR + "old.json"
	var old := Profile.new(path)
	old.load_profile()
	for def in ClassDef.all():
		old.unlock_pilot(def.id)
	old.set_last_pilot(TALLY)
	old.camp_set(WorkOrders.CAMP_KEY, {"pinned": ["wo_tally_1"]})
	_t.check("an older save is written", old.save(), old.last_error)
	var profile := Profile.new(path)
	profile.load_profile()
	_t.eq("Tally's job is not shown", WorkOrders.active_ids(profile), [])
	var pinned: Array = WorkOrders.ensure_default_pin(profile)
	_t.check("another job takes the clip", pinned.size() == 1 and not WorkOrders.waits_for_body(pinned[0]), str(pinned))
	WorkOrders.unpin(profile, pinned[0])
	profile.save()
	var again := Profile.new(path)
	again.load_profile()
	_t.check("the save still holds Tally's job", (again.camp_get(WorkOrders.CAMP_KEY)["pinned"] as Array).has("wo_tally_1"), str(again.camp_get(WorkOrders.CAMP_KEY)))
	_t.check("and every freed pilot", ClassDef.all().all(func(def): return def.starter or again.has_pilot(def.id)))
	_t.eq("and the last pilot", again.last_pilot(), TALLY)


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
	_game.flow.launch_from_title(ClassDef.by_id(TALLY))
	await _frames(2)
	_game.run.add_cogs(7)
	_game.flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	var id: String = _game.run.run_id
	_game.flow.show_title()
	await _frames(3)
	_t.eq("Tally was the last pilot", profile.last_pilot(), TALLY)
	_t.eq("the next run goes to the first of the five", _game.gate_pilot().id, CHOICE[0])
	_t.eq("Tally's own run is still offered", _game.gate_label(), "Continue as Tally")
	_t.check("and goes on", _game.flow.resume_run() and _game.run.run_id == id and _game.run.class_id() == TALLY and _game.run.stage == 2,
		"%s as %s in stage %d" % [_game.run.run_id, _game.run.class_id(), _game.run.stage])
	_t.eq("Tally stays the last pilot in the save", profile.last_pilot(), TALLY)
