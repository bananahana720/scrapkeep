extends SceneTree
# guards: src/ui/jukebox_page.gd _lay_out
# guards: src/ui/radio_page.gd _fill_crate

# The jukebox and the radio page fit the screen at 1280x720, 1920x1080 and 1231x692 (text at 130 %) with every song heard, six tapes and a record
# playing: each button outside a scroll list, and each list, lies wholly on screen, no two buttons overlap, and Back is
# on the left half (notices come up on the right).
# The jukebox opens one shelf at a time, names no shelf without a heard song, never folds away the song that plays and
# keeps the focus through every press. The radio's long crate opens one station at a time and keeps the focus too.

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")

const JukeboxPage := preload("res://src/ui/jukebox_page.gd")
const RadioPage := preload("res://src/ui/radio_page.gd")
const Profile := preload("res://src/core/profile.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const T := preload("res://tests/support/t.gd")
const Push := preload("res://tests/workshop/push.gd")
const Bindings := preload("res://src/core/bindings.gd")

const SIZES: Array[Vector2i] = [Vector2i(1231, 692), Vector2i(1280, 720), Vector2i(1920, 1080)]
const STORE := "user://music_pages_fit_test/"
# The rows of 40 px that a 720 px screen holds.
const SCREENFUL := 18

var _t := T.new("music_pages_fit_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(STORE)
	var profile := Profile.new(STORE.path_join("profile.json"))
	var songs: Array = TuneRows.ids()
	for id: String in songs + RadioTakes.all_ids():
		profile.hear_tune(id)
	var radio := Radio.new()
	while radio.mixtapes.size() < Radio.MAX_MIXTAPES:
		radio.new_mixtape()
	var playing: String = songs[0]
	radio.add_to(radio.mixtape, playing)
	radio.station = Radio.MIXTAPE
	radio.track = playing
	_t.eq("six tapes are on the radio", radio.mixtapes.size(), 6)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for size: Vector2i in SIZES:
		root.content_scale_size = size
		var jukebox := JukeboxPage.new()
		root.add_child(jukebox)
		jukebox.refresh(profile, playing)
		await _fits("jukebox %dx%d" % [size.x, size.y], jukebox, Vector2(size))
		var page := RadioPage.new()
		root.add_child(page)
		page.refresh(profile, radio)
		await _fits("radio %dx%d" % [size.x, size.y], page, Vector2(size))
	await _sleeve_names()
	await _shelves(profile)
	await _stations(profile)
	await _radio_again(profile, radio)
	await _pushed(profile)
	for file: String in DirAccess.get_files_at(STORE):
		DirAccess.remove_absolute(STORE.path_join(file))
	DirAccess.remove_absolute(STORE)
	quit(_t.verdict())


func _sleeve_names() -> void:
	var fresh := Profile.new(STORE.path_join("fresh.json"))
	var jukebox := JukeboxPage.new()
	root.add_child(jukebox)
	jukebox.refresh(fresh)
	var told := PackedStringArray()
	for id: String in TuneRows.ids():
		var sleeve: Button = jukebox.sleeve(id)
		var real: String = TuneRows.row(id)["name"]
		if sleeve.accessibility_name.contains(real):
			told.append(real)
	_t.check("no unheard sleeve gives its name to a screen reader", told.is_empty(),
		"%d told, %s" % [told.size(), ", ".join(told.slice(0, 4))])
	var heard: String = TuneRows.ids()[0]
	fresh.hear_tune(heard)
	jukebox.refresh(fresh)
	var named: Button = jukebox.sleeve(heard)
	_t.eq("a heard sleeve gives its name", named.accessibility_name, String(TuneRows.row(heard)["name"]))
	jukebox.free()
	await process_frame


func _shelves(everything: Profile) -> void:
	var some := Profile.new(STORE.path_join("some.json"))
	var jukebox := JukeboxPage.new()
	root.add_child(jukebox)
	jukebox.refresh(some)
	var wide := PackedStringArray()
	for id: String in TuneRows.ids():
		if _words_wide(jukebox.sleeve(id)) > JukeboxPage.ROW.x:
			wide.append(jukebox.sleeve(id).text)
	_t.check("every line on where to hear a song fits its row", wide.is_empty(), ", ".join(wide))
	some.hear_tune("title")
	jukebox.refresh(some)
	jukebox.focus_first()
	_t.eq("with songs of one shelf no shelf is named", _seen(jukebox.heads), [])
	some.hear_tune("roam-1-1")
	jukebox.refresh(some)
	_t.eq("a shelf without a heard song is not named", _seen(jukebox.heads), ["Every Run", "Spillway Works"])
	jukebox.folds["unheard"].grab_focus()
	jukebox.folds["unheard"].pressed.emit()
	_t.eq("the fold of unheard songs hands the focus to the first of them", jukebox.focused_id(), "summary-win")
	jukebox.refresh(everything)
	jukebox.focus_first()
	var sizes: Array[int] = []
	for shelf in jukebox.heads.size():
		jukebox.heads[shelf].grab_focus()
		jukebox.heads[shelf].pressed.emit()
		await process_frame
		sizes.append(_seen(TuneRows.ids().map(jukebox.sleeve)).size())
		_t.check("shelf %d opens and keeps the focus" % shelf, jukebox.heads[shelf].has_focus())
	_t.check("an open shelf shows a handful", sizes.min() >= 1 and sizes.max() <= JukeboxPage.HANDFUL + 1, str(sizes))
	var last: String = TuneRows.on_shelf(0)[-1]["id"]
	jukebox.refresh(everything, last)
	_t.check("the song that plays shows on a shelf that is shut", jukebox.sleeve(last).visible)
	jukebox.sleeve(last).grab_focus()
	jukebox.refresh(everything, "")
	_t.eq("and keeps the focus when it stops", jukebox.focused_id(), last)
	jukebox.refresh(everything, last)
	jukebox.focus_first()
	_t.check("the shelf of the playing song opens first, with the song in it", jukebox.focused_id() == last and jukebox.sleeve("title").visible)
	jukebox.free()
	await process_frame


func _stations(everything: Profile) -> void:
	var radio := Radio.new()
	var page := RadioPage.new()
	root.add_child(page)
	page.refresh(everything, radio)
	page.focus_first()
	_t.eq("a long crate opens as its stations", page.heads.size(), 7)
	var station: String = page.heads.keys()[2]
	page.heads[station].grab_focus()
	page.heads[station].pressed.emit()
	await _three_frames()
	_t.check("a station opens and keeps the focus", page.heads[station].has_focus())
	var songs := RadioTakes.on_station(station)
	_t.check("with every song of it and none of another", songs.all(func(id: String) -> bool: return page.crate_row(id) != null)
		and page.crate_row(RadioTakes.on_station(page.heads.keys()[0])[0]) == null)
	page.refresh(everything, radio)
	await _three_frames()
	_t.check("a refresh leaves the focus on the station", page.heads[station].has_focus())
	page.crate_row(songs[0]).grab_focus()
	radio.add_to(0, songs[0])
	page.refresh(everything, radio)
	await _three_frames()
	_t.eq("a song that goes on the tape keeps the focus", page.focused_id(), "c:" + String(songs[0]))
	page.heads[station].pressed.emit()
	await _three_frames()
	_t.check("a second press shuts the station", page.crate_row(songs[0]) == null and page.heads[station].has_focus())
	page.free()
	await process_frame


func _three_frames() -> void:
	for i in 3:
		await process_frame


func _words_wide(row: Button) -> float:
	var box := row.get_theme_stylebox("normal")
	return box.content_margin_left + box.content_margin_right + row.get_theme_font("font").get_string_size(row.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size")).x


func _seen(rows: Array) -> Array:
	return rows.filter(func(row: Button) -> bool: return row.visible).map(func(row: Button) -> String: return row.text)


func _radio_again(profile: Profile, radio: Radio) -> void:
	var page := RadioPage.new()
	root.add_child(page)
	page.refresh(profile, radio)
	for i in 3:
		await process_frame
	var before: float = page.get_combined_minimum_size().x
	page.refresh(profile, radio)
	var after: float = page.get_combined_minimum_size().x
	_t.check("refreshing the radio again does not widen it", after <= before, "%.0f then %.0f" % [before, after])
	page.free()


func _fits(label: String, page: Control, size: Vector2) -> void:
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 3:
		await process_frame
	var screen := Rect2(Vector2.ZERO, size)
	_t.eq("%s: the screen is that size" % label, root.get_visible_rect().size, size)
	var buttons: Array[BaseButton] = []
	var lists: Array[ScrollContainer] = []
	_gather(page, buttons, lists)
	var off := PackedStringArray()
	var met := PackedStringArray()
	for control: Control in buttons + lists:
		var rect := control.get_global_rect()
		if not screen.grow(0.5).encloses(rect):
			off.append("%s %s" % [_named(control), rect])
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			if buttons[i].get_global_rect().grow(-0.5).intersects(buttons[j].get_global_rect().grow(-0.5)):
				met.append("%s+%s" % [_named(buttons[i]), _named(buttons[j])])
	_t.check("%s: buttons and lists lie on screen" % label, not lists.is_empty() and off.is_empty(),
		"%d off of %d, %s" % [off.size(), buttons.size() + lists.size(), ", ".join(off.slice(0, 4))])
	_t.check("%s: no two buttons overlap" % label, buttons.size() > 1 and met.is_empty(), ", ".join(met.slice(0, 4)))
	var back: Rect2 = page.back.get_global_rect()
	_t.check("%s: Back is on the left half" % label, back.end.x <= size.x * 0.5, str(back))
	page.free()


# Shown buttons outside a scroll list, and the lists themselves.
func _gather(node: Node, buttons: Array[BaseButton], lists: Array[ScrollContainer]) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is ScrollContainer:
		lists.append(node)
		return
	if node is BaseButton:
		buttons.append(node)
	for child: Node in node.get_children():
		_gather(child, buttons, lists)


func _named(control: Control) -> String:
	if control is ScrollContainer:
		return "list"
	var words: String = (control as Button).text if control is Button else ""
	return words if words != "" else String(control.get_class())


# Every song heard, one playing: the page opens with a screenful of songs at most, the playing one among them, and the
# focus stays on the page through real presses of the first rows by key, pad and mouse.
func _pushed(everything: Profile) -> void:
	# The pad's A reaches a button through the game's own bindings.
	Bindings.register_actions()
	root.content_scale_size = Vector2i(1280, 720)
	var playing: String = TuneRows.ids()[0]
	var radio := Radio.new()
	radio.add_to(0, playing)
	radio.station = Radio.MIXTAPE
	radio.track = playing
	var jukebox: Control = JukeboxPage.new()
	root.add_child(jukebox)
	jukebox.call("refresh", everything, playing)
	jukebox.connect("sleeve_chosen", func(_id: String) -> void: jukebox.call("refresh", everything, playing))
	await _press_rows("jukebox", jukebox, "sleeve", TuneRows.ids(), playing)
	var page: Control = RadioPage.new()
	root.add_child(page)
	page.call("refresh", everything, radio)
	page.connect("track_chosen", func(id: String, on_tape: bool) -> void:
		if on_tape or not radio.add_to(0, id):
			radio.remove_from(0, id)
		page.call("refresh", everything, radio)
		page.call("focus", on_tape, id))
	await _press_rows("radio", page, "crate_row", RadioTakes.all_ids(), playing)


func _press_rows(label: String, page: Control, row_of: String, songs: Array, playing: String) -> void:
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.call("focus_first")
	await _three_frames()
	var lost := PackedStringArray()
	var opened := _listed(page, row_of, songs)
	var presses := 0
	for way: String in ["key", "pad", "mouse"]:
		for at in 3:
			# The buttons of the page's lists, however deep the list keeps them.
			var list: Node = page.find_children("*", "ScrollContainer", true, false)[0]
			var rows := list.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
				return b.is_visible_in_tree() and b.focus_mode == Control.FOCUS_ALL)
			var target: Button = rows[mini(at, rows.size() - 1)]
			target.grab_focus()
			await _three_frames()
			var heard: Array[bool] = [false]
			var note := func() -> void: heard[0] = true
			target.pressed.connect(note)
			if way == "key":
				Push.key(root, KEY_ENTER)
			elif way == "pad":
				Push.pad(root, JOY_BUTTON_A)
			else:
				Push.click(root, target)
			await _three_frames()
			presses += int(heard[0])
			var held := root.gui_get_focus_owner()
			if held == null or not held.is_visible_in_tree() or not page.is_ancestor_of(held):
				lost.append("%s row %d" % [way, at])
				page.call("focus_first")
	var on_air: Array = [page.call(row_of, playing)]
	if page.has_method("tape_row"):
		on_air.append(page.call("tape_row", playing))
	_t.check("%s: opens with at most a screenful of songs" % label, opened <= SCREENFUL, "%d listed" % opened)
	_t.check("%s: the playing song is listed" % label, on_air.any(func(row: Button) -> bool: return row != null and row.is_visible_in_tree()))
	_t.eq("%s: all nine pushed presses reach their row" % label, presses, 9)
	_t.check("%s: no pushed press loses the focus" % label, lost.is_empty(), ", ".join(lost))
	page.free()


func _listed(page: Control, row_of: String, songs: Array) -> int:
	return songs.filter(func(id: String) -> bool:
		var row: Button = page.call(row_of, id)
		return row != null and row.is_visible_in_tree()).size()
