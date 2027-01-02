extends SceneTree

# guards: src/ui/work_orders_page.gd _build_orders_body _add_order _add_fold _job_button _list_button _mark _reads press_order open_fold
# guards: src/ui/work_orders_page.gd _build_overrides_body _show_contracts _press_contract _rebuild
#
# The work orders page built alone with a fresh profile. The Orders tab lists only what can be taken or is chosen,
# each row with its mark clear of its words, and the plate reads the deed and the pay of the row in hand; a taken
# order keeps its deed in its row meanwhile; a long list folds; a pilot's order names the pilot;
# pressing a row changes the mark and what a reader is told; locked rows on the other tabs say what opens them; and
# the save-failure line shows only after signing fails. The plate reads the row with the focus, which a moving mouse
# takes and a resting one does not.

const Page := preload("res://src/ui/work_orders_page.gd")
const Profile := preload("res://src/core/profile.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const ShiftBoard := preload("res://src/core/shift_board.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const Icons := preload("res://src/ui/icons.gd")
const T := preload("res://tests/support/t.gd")
const Push := preload("res://tests/workshop/push.gd")

const DIR := "user://work_orders_parts_test/"
const FULL := Vector2i(1600, 900)
const SMALL := Vector2i(1231, 692)
const BANNED := ["Pinned", "Stamped", "Downside", "Repeatable", "toggle"]

var _t := T.new("work_orders_parts_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	@warning_ignore("return_value_discarded")
	DirAccess.make_dir_recursive_absolute(DIR)
	await _listed_and_laid_out()
	await _pressing()
	await _fits()
	await _folds()
	await _chosen_stay_listed()
	await _plate_follows_focus("orders")
	await _plate_follows_focus("overrides")
	await _taken_task_stays()
	_pilots_named()
	_license_cards()
	_locked_rows()
	_head_starts()
	_no_old_words()
	_trouble()
	quit(_t.verdict())


func _fresh(path: String) -> Profile:
	if FileAccess.file_exists(path):
		@warning_ignore("return_value_discarded")
		DirAccess.remove_absolute(path)
	var profile := Profile.new(path)
	var _loaded := profile.load_profile()
	return profile


func _page(profile: Profile) -> Page:
	var page := Page.new()
	root.add_child(page)
	page.size = Vector2(FULL)
	page.refresh(profile)
	return page


func _settle_layout() -> void:
	for _frame in 3:
		await process_frame


func _takeable_or_chosen(profile: Profile) -> Array:
	var out: Array = WorkOrders.shift_offers(profile) + WorkOrders.available_crew(profile)
	for id: String in WorkOrders.active_ids(profile):
		if not id in out:
			out.append(id)
	out.sort()
	return out


# The number of finished crew orders the heading gives, or -1 when it gives none.
func _counted(page: Page) -> int:
	var count := RegEx.create_from_string("^Crew\\D*(\\d+)\\s*/\\s*\\d+")
	for node in page.find_children("*", "Label", true, false):
		var found := count.search((node as Label).text)
		if found:
			return int(found.get_string(1))
	return -1


func _listed_and_laid_out() -> void:
	var profile := _fresh(DIR + "listed.json")
	var page := _page(profile)
	var startup := root.content_scale_size
	for picture: Vector2i in [FULL, SMALL]:
		root.content_scale_size = picture
		page.size = Vector2(picture)
		await _settle_layout()
		var at := " at %dx%d" % [picture.x, picture.y]
		var listed: Array = page.order_rows.keys()
		listed.sort()
		@warning_ignore("return_value_discarded")
		_t.eq("only orders that can be taken or are chosen are listed" + at, listed, _takeable_or_chosen(profile))
		var faults: Array[String] = []
		for id: String in page.order_rows:
			var fault := _row_fault(page, profile, id)
			if fault != "":
				faults.append("%s %s" % [id, fault])
		@warning_ignore("return_value_discarded")
		_t.check("every order shows its deed and pay clear of each other and the mark" + at,
			not page.order_rows.is_empty() and faults.is_empty(), ", ".join(faults))
	root.content_scale_size = startup
	page.size = Vector2(FULL)
	var before := _counted(page)
	var _settled := profile.settle("order:wo_moss_1")
	page.refresh(profile)
	@warning_ignore("return_value_discarded")
	_t.check("a finished crew order leaves the list", not page.order_rows.has("wo_moss_1"))
	@warning_ignore("return_value_discarded")
	_t.check("and the heading counts it", before >= 0 and _counted(page) == before + 1, "%d then %d" % [before, _counted(page)])
	page.free()


# What is wrong with one order row as drawn and read, or nothing.
func _row_fault(page: Page, profile: Profile, id: String) -> String:
	var btn: Button = page.order_rows[id]
	var deed: String = WorkOrders.order(id).text
	if btn.disabled:
		return "is disabled"
	var mark := btn.get_node_or_null("Mark") as Control
	if not btn.is_visible_in_tree() or mark == null or not mark.is_visible_in_tree():
		return "has no mark"
	var box := btn.get_theme_stylebox("normal")
	if btn.get_global_rect().end.x - box.get_margin(SIDE_RIGHT) > mark.get_global_rect().position.x:
		return "may write over its mark"
	if id in WorkOrders.active_ids(profile):
		var other: Button = page.order_rows.values().filter(func(row: Button) -> bool: return row != btn)[0]
		other.grab_focus()
		if not btn.text.contains(deed):
			return "is taken and hides its deed"
		var high := btn.get_combined_minimum_size().y
		btn.grab_focus()
		if btn.get_combined_minimum_size().y != high:
			return "changes its height in hand"
	btn.grab_focus()
	if not page.detail.is_visible_in_tree() or page.detail.text != deed or page.title.text != String(WorkOrders.order(id).name):
		return "does not read its deed"
	if not page.pay.is_visible_in_tree() or page.pay.text == "" or not btn.accessibility_description.contains(page.pay.text):
		return "does not read its pay"
	return ""


func _shown_mark(btn: Button) -> Texture2D:
	var mark := btn.get_node_or_null("Mark") as TextureRect
	return null if mark == null else mark.texture


func _pressing() -> void:
	var profile := _fresh(DIR + "pressing.json")
	var page := _page(profile)
	await _settle_layout()
	var untold := {}
	var unchanged: Array[String] = []
	var most := {"crew": 0, "shift": 0}
	var ids: Array = page.order_rows.keys()
	for id: String in ids:
		var btn: Button = page.order_rows[id]
		var mark := _shown_mark(btn)
		var said := btn.accessibility_description
		btn.pressed.emit()
		btn = page.order_rows[id]
		if mark == null or _shown_mark(btn) == mark or btn.accessibility_description == said:
			unchanged.append(id)
		var chosen := {"crew": 0, "shift": 0}
		for other: String in page.order_rows:
			var other_row: Button = page.order_rows[other]
			var told := other_row.accessibility_description
			other_row.grab_focus()
			if page.pay.text == "" or not told.contains(page.pay.text):
				untold[other] = "pay"
			if told.begins_with("chosen") != (other in WorkOrders.active_ids(profile)):
				untold[other] = "chosen"
			if told.begins_with("chosen"):
				chosen[WorkOrders.order(other).track] += 1
		for track: String in most:
			most[track] = maxi(most[track], chosen[track])
	@warning_ignore("return_value_discarded")
	_t.check("pressing an order changes its mark and what it says", not ids.is_empty() and unchanged.is_empty(), ", ".join(unchanged))
	@warning_ignore("return_value_discarded")
	_t.eq("at most one crew and one shift order read chosen", most, {"crew": 1, "shift": 1})
	@warning_ignore("return_value_discarded")
	_t.check("each order tells its pay, after chosen when it is taken", not ids.is_empty() and untold.is_empty(), str(untold))
	page.free()


func _fits() -> void:
	var page := _page(_fresh(DIR + "fits.json"))
	for tab: String in ["orders", "licenses", "overrides"]:
		page.show_tab(tab)
		await _settle_layout()
		var scroll: ScrollContainer = page.find_children("*", "ScrollContainer", true, false)[0]
		var body: Control = scroll.get_child(0)
		var need := body.get_combined_minimum_size().y
		@warning_ignore("return_value_discarded")
		_t.check("%s fits at 1600x900 without scrolling" % tab,
			need <= scroll.size.y + 0.5 and page.get_combined_minimum_size().y <= FULL.y,
			"rows need %.0f of %.0f, page %.0f" % [need, scroll.size.y, page.get_combined_minimum_size().y])
	page.free()


# With every crew order open the list folds, never a taken one; the fold opens the rest and keeps the focus.
func _folds() -> void:
	var profile := _fresh(DIR + "folds.json")
	var page := _page(profile)
	page.refresh(profile, true)
	var all := WorkOrders.available_crew(profile, true)
	var last: String = all[-1]
	@warning_ignore("return_value_discarded")
	_t.check("a long list folds", page.folds.has("more") and not page.order_rows.has(last), "%s of %s" % [page.order_rows.keys(), all])
	var took := page.press_order(last)
	var ring: Button = page.order_rows.get(last)
	@warning_ignore("return_value_discarded")
	_t.check("an order taken from the fold stands in the list", took and ring != null and ring.has_focus())
	page.show_tab("licenses")
	page.show_tab("orders")
	var crew := page.order_rows.keys().filter(func(id: String) -> bool: return WorkOrders.CREW_ORDERS.has(id))
	@warning_ignore("return_value_discarded")
	_t.eq("and first among its kind when the tab opens again", crew[0], last)
	var fold: Button = page.folds["more"]
	fold.grab_focus()
	Push.key(root, KEY_ENTER)
	await _settle_layout()
	var focus := root.gui_get_focus_owner()
	var list: ScrollContainer = page.find_children("*", "ScrollContainer", true, false)[0]
	@warning_ignore("return_value_discarded")
	_t.check("Enter on the fold lists every order that can be taken", page.folds.is_empty()
		and all.all(func(id: String) -> bool: return page.order_rows.has(id)))
	@warning_ignore("return_value_discarded")
	_t.check("with the focus on the first that came out", focus in page.order_rows.values() and list.get_global_rect().grow(1.0).encloses(focus.get_global_rect()))
	page.free()


# Whether an order is listed and reads chosen, and Enter on its row takes it off the page and out of the pins, with
# the focus still on something in the page.
func _check_chosen(page: Page, profile: Profile, id: String, what: String) -> void:
	var listed := page.order_rows.has(id)
	var reads := false
	if listed:
		var btn: Button = page.order_rows[id]
		var ring := btn.get_node_or_null("Mark") as TextureRect
		reads = btn.accessibility_description.begins_with("chosen") and ring != null and ring.texture == Icons.shape("ring_dot")
	@warning_ignore("return_value_discarded")
	_t.check("%s stays listed as chosen" % what, listed and reads, "%s listed %s" % [id, listed])
	if listed:
		await _settle_layout()
		var row: Button = page.order_rows[id]
		row.grab_focus()
		Push.key(root, KEY_ENTER)
		await _settle_layout()
	@warning_ignore("return_value_discarded")
	_t.check("and Enter drops %s" % what, listed and not id in WorkOrders.active_ids(profile))
	var focus := root.gui_get_focus_owner()
	@warning_ignore("return_value_discarded")
	_t.check("with the focus kept in the page after %s" % what, listed and focus != null and page.is_ancestor_of(focus))


func _chosen_stay_listed() -> void:
	var profile := _fresh(DIR + "rotated.json")
	var page := _page(profile)
	var offered: String = WorkOrders.shift_offers(profile)[0]
	var taken := WorkOrders.pin(profile, offered)
	# Closing a run rotates the offers by the run's seed; turn them until the taken one is gone.
	var run_seed := 0
	while offered in WorkOrders.shift_offers(profile) and run_seed < 200:
		run_seed += 1
		var _offers := WorkOrders.rotate_shift_offers(profile, run_seed)
	page.refresh(profile)
	@warning_ignore("return_value_discarded")
	_t.check("the offers rotated past a taken shift order", taken and not offered in WorkOrders.shift_offers(profile))
	await _check_chosen(page, profile, offered, "a shift order the offers left")
	@warning_ignore("return_value_discarded")
	_t.check("which is then gone from the page", not page.order_rows.has(offered))
	page.free()
	profile = _fresh(DIR + "sitting.json")
	var crew := "wo_kest_1"
	taken = WorkOrders.pin(profile, crew, true)
	page = _page(profile)
	page.refresh(profile, false)
	@warning_ignore("return_value_discarded")
	_t.check("a crew order was taken that only a sitting opens", taken and not WorkOrders.unlocked(crew, profile))
	await _check_chosen(page, profile, crew, "a crew order from a sitting")
	page.free()


# A zero `relative` is the mouse resting: what the engine sends when rows are rebuilt under it.
func _mouse_to(control: Control, relative := Vector2(8.0, 8.0)) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().get_center()
	motion.global_position = motion.position
	motion.relative = relative
	root.push_input(motion, true)


func _tab_rows(page: Page, tab: String) -> Dictionary:
	return page.order_rows if tab == "orders" else page.override_rows


func _row_name(tab: String, id: String) -> String:
	return String((WorkOrders.order(id) if tab == "orders" else MetaOptions.override_row(id)).name)


func _taken_ids(profile: Profile, tab: String) -> Array:
	var ids: Array = WorkOrders.active_ids(profile) if tab == "orders" else MetaOptions.active_overrides(profile, false, true)
	return ids.duplicate()


# The plate names the row with the focus, and Enter acts on that row, wherever the mouse has gone or rests.
func _plate_follows_focus(tab: String) -> void:
	var profile := _fresh("%shand-%s.json" % [DIR, tab])
	var page := _page(profile)
	page.refresh(profile, true)
	page.show_tab(tab)
	await _settle_layout()
	var ids: Array = _tab_rows(page, tab).keys()
	var first: String = ids[0]
	var far: String = ids[mini(4, ids.size() - 1)]
	var near: String = ids[ids.find(far) - 1]
	var start: Button = _tab_rows(page, tab)[first]
	start.grab_focus()
	_mouse_to(_tab_rows(page, tab)[far])
	_mouse_to(page.find_child("BodyPlate", true, false) as Control)
	await _settle_layout()
	var focus := root.gui_get_focus_owner()
	var said := page.title.text
	@warning_ignore("return_value_discarded")
	_t.check("%s: a moving mouse takes the focus" % tab, focus == _tab_rows(page, tab)[far], str(focus))
	var held: Variant = _tab_rows(page, tab).find_key(focus)
	@warning_ignore("return_value_discarded")
	_t.check("%s: the plate names the row with the focus" % tab, held != null and said == _row_name(tab, str(held)),
		"plate %s, focus %s" % [said, held])
	var named := ""
	for id: String in ids:
		if _row_name(tab, id) == said:
			named = id
	var before := _taken_ids(profile, tab)
	Push.key(root, KEY_ENTER)
	await _settle_layout()
	var after := _taken_ids(profile, tab)
	@warning_ignore("return_value_discarded")
	_t.check("%s: Enter changes the row the plate named" % tab, named != "" and (named in before) != (named in after),
		"plate %s, %s then %s" % [said, before, after])
	_mouse_to(_tab_rows(page, tab)[far])
	Push.key(root, KEY_UP)
	before = _taken_ids(profile, tab)
	Push.key(root, KEY_ENTER)
	await _settle_layout()
	_mouse_to(_tab_rows(page, tab)[far], Vector2.ZERO)
	await _settle_layout()
	after = _taken_ids(profile, tab)
	focus = root.gui_get_focus_owner()
	@warning_ignore("return_value_discarded")
	_t.check("%s: Enter takes the keyboard's row under a parked mouse" % tab, (near in before) != (near in after),
		"%s: %s then %s" % [near, before, after])
	@warning_ignore("return_value_discarded")
	_t.check("%s: focus and plate stay with it after the rebuild" % tab,
		focus == _tab_rows(page, tab).get(near) and page.title.text == _row_name(tab, near),
		"plate %s, focus %s, wants %s" % [page.title.text, _tab_rows(page, tab).find_key(focus), near])
	if tab == "orders":
		var last: Button = _tab_rows(page, tab).values()[-1]
		last.grab_focus()
		Push.key(root, KEY_DOWN)
		@warning_ignore("return_value_discarded")
		_t.check("the plate is empty on the fold", page.folds.has("more") and root.gui_get_focus_owner() == page.folds["more"]
			and page.title.text == "" and page.detail.text == "", "plate %s" % page.title.text)
	page.free()


# Down from a taken last row onto the fold empties the plate, so the row says its task again.
func _taken_task_stays() -> void:
	var profile := _fresh(DIR + "above-fold.json")
	var page := _page(profile)
	page.refresh(profile, true)
	await _settle_layout()
	var id: String = page.order_rows.keys()[-1]
	var start: Button = page.order_rows[id]
	start.grab_focus()
	Push.key(root, KEY_ENTER)
	await _settle_layout()
	Push.key(root, KEY_DOWN)
	await _settle_layout()
	var row: Button = page.order_rows[id]
	var deed: String = WorkOrders.order(id).text
	@warning_ignore("return_value_discarded")
	_t.check("a taken row above the fold says its task when the fold has the focus", id in WorkOrders.active_ids(profile)
		and page.folds.has("more") and root.gui_get_focus_owner() == page.folds["more"]
		and page.detail.text == "" and row.text.contains(deed), "%s reads %s" % [id, row.text.c_escape()])
	page.free()


# A pilot's name, or its last word, stands in the deed of every order only that pilot can do.
func _pilots_named() -> void:
	var unnamed: Array[String] = []
	var flown := 0
	for id: String in WorkOrders.order_ids():
		var row := WorkOrders.order(id)
		if not row.has("pilot"):
			continue
		flown += 1
		var pilot := String(ClassDef.by_id(String(row.pilot)).get("display_name"))
		var words := pilot.split(" ")
		if not String(row.text).contains(words[words.size() - 1]):
			unnamed.append(id)
	@warning_ignore("return_value_discarded")
	_t.check("every pilot's order names the pilot", flown > 0 and unnamed.is_empty(), ", ".join(unnamed))


func _license_cards() -> void:
	var profile := _fresh(DIR + "licenses.json")
	var _settled := profile.settle("order:wo_moss_1")
	var page := _page(profile)
	page.show_tab("licenses")
	page.open_fold()
	var faults: Array[String] = []
	for maker: String in WorkOrders.LICENSES:
		var card: Control = page.license_cards[maker]
		var want := "%d of 3 stamps" % mini(WorkOrders.license_stamps(maker, profile), 3)
		if not card.accessibility_description.contains(want):
			faults.append("%s wants %s" % [maker, want])
	@warning_ignore("return_value_discarded")
	_t.check("every license card tells its stamps",
		WorkOrders.license_stamps("moss", profile) == 1 and faults.is_empty(), ", ".join(faults))
	page.free()


# The head starts are one row; the plate marks an earned one full and a closed one empty.
func _head_starts() -> void:
	var profile := _fresh(DIR + "starts.json")
	var _opened := profile.open_option("pocket_key")
	var page := _page(profile)
	page.show_tab("overrides")
	(page.find_child("HeadStarts", true, false) as Button).grab_focus()
	var faults: Array[String] = []
	var closed := 0
	for id: String in MetaOptions.ids():
		var open := profile.has_option(id)
		closed += int(not open)
		if not page.detail.text.contains("%s %s\n" % ["●" if open else "○", MetaOptions.row(id).name]):
			faults.append(id)
	@warning_ignore("return_value_discarded")
	_t.check("closed head starts show an empty ring", closed > 0 and faults.is_empty(), ", ".join(faults))
	page.free()


# What is wrong with a row that should or should not be locked, or nothing. `opens` is the sentence its plate owes.
func _lock_fault(page: Page, btn: Button, locked: bool, opens: String) -> String:
	if btn == null:
		return "is missing"
	var mark := btn.get_node_or_null("Mark") as Control
	if mark == null:
		return "has no mark"
	btn.grab_focus()
	if btn.disabled != locked:
		return "is disabled" if btn.disabled else "is not disabled"
	# A ring is a TextureRect; the padlock is drawn by the page itself.
	if (mark is TextureRect) == locked:
		return "has no padlock" if locked else "has a padlock"
	if locked and (opens.length() < 12 or not opens.ends_with(".") or opens == "Locked." or page.detail.text != opens):
		return "does not say what opens it: %s" % page.detail.text
	return ""


func _locked_rows() -> void:
	var profile := _fresh(DIR + "locked.json")
	var page := _page(profile)
	page.show_tab("overrides")
	var faults: Array[String] = []
	var locked_codes := 0
	for id: String in page.override_rows:
		var btn: Button = page.override_rows[id]
		var locked := not MetaOptions.override_open(id, profile)
		locked_codes += int(locked)
		btn.grab_focus()
		var words := page.detail.text
		var fault := _lock_fault(page, btn, locked, "" if words == String(MetaOptions.override_row(id).text) else words)
		if fault != "":
			faults.append("%s %s" % [id, fault])
	@warning_ignore("return_value_discarded")
	_t.check("every run rule has its mark, and a locked one says what opens it", locked_codes > 0 and faults.is_empty(), ", ".join(faults))
	page.show_tab("contracts")
	faults = []
	var locked_jobs := 0
	for row: Dictionary in ShiftBoard.CONTRACT_OFFERS:
		var locked := not ShiftBoard.contract_open(row, profile)
		locked_jobs += int(locked)
		var opens: String = ShiftBoard.WORLD_RUNGS[ShiftBoard.VARIANT_GATES[row.variant]].text if locked else ""
		var fault := _lock_fault(page, page.find_child(row.id, true, false) as Button, locked, opens)
		if fault != "":
			faults.append("%s %s" % [row.id, fault])
	@warning_ignore("return_value_discarded")
	_t.check("every next run job has its mark, and a locked one says what opens it", locked_jobs > 0 and faults.is_empty(), ", ".join(faults))
	page.free()


func _no_old_words() -> void:
	var page := _page(_fresh(DIR + "words.json"))
	var found: Array[String] = []
	for tab: String in Page.TABS:
		page.show_tab(tab)
		for node in page.find_children("*", "", true, false):
			var said := ""
			if node is Label:
				said = (node as Label).text
			elif node is Button:
				said = (node as Button).text
			elif node is CreditsHint:
				said = (node as CreditsHint).text()
			for word: String in BANNED:
				if said.containsn(word):
					found.append("%s: %s in %s" % [tab, word, said.replace("\n", " ")])
	@warning_ignore("return_value_discarded")
	_t.check("no tab says the old words", found.is_empty(), "; ".join(found.slice(0, 4)))
	page.free()


# A folder where the save file belongs, made after the load, lets the profile try to save and fail.
func _trouble() -> void:
	var path := "%strouble-%d.json" % [DIR, OS.get_process_id()]
	var profile := _fresh(path)
	var page := _page(profile)
	page.show_tab("contracts")
	var line := page.get_node_or_null("Trouble") as Label
	@warning_ignore("return_value_discarded")
	_t.check("the save-failure line starts hidden", line != null and not line.visible)
	@warning_ignore("return_value_discarded")
	DirAccess.make_dir_recursive_absolute(path + "/taken")
	var job := page.find_child("overtime_rush", true, false) as Button
	job.pressed.emit()
	@warning_ignore("return_value_discarded")
	_t.check("and shows when signing cannot be saved",
		profile.can_save and ShiftBoard.next_contract(profile).is_empty() and line != null and line.visible and line.text != "")
	@warning_ignore("return_value_discarded")
	DirAccess.remove_absolute(path + "/taken")
	@warning_ignore("return_value_discarded")
	DirAccess.remove_absolute(path)
	page.free()
