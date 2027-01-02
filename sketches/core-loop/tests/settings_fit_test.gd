extends SceneTree

const Bindings := preload("res://src/core/bindings.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const SettingsPages := preload("res://src/ui/settings_pages.gd")
const SettingRow := preload("res://src/ui/setting_row.gd")
const VolumeRow := preload("res://src/ui/volume_row.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const T := preload("res://tests/support/t.gd")

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "unsafe_cast")

# The settings page on a 1280 by 720 picture: every tab but Controls fits without scrolling, each row
# keeps its name clear of its value or switch, and Back and the shown Reset stand apart below the rows.

# What the page asks of the game. The whole game takes most of a minute to boot.
class Host extends RefCounted:
	var dev := false
	var tuning: RefCounted
	var presentation: Node
	var store: SettingsStore

	func settings_store() -> SettingsStore:
		return store

	func audio() -> Node:
		return null

	func set_fullscreen(_on: bool) -> void:
		pass

	func set_quality(_level: int) -> void:
		pass

	func set_reduced_motion(_on: bool) -> void:
		pass

	func set_reduce_flashes(_on: bool, _soft: bool) -> void:
		pass

	func set_frame_smoothing(_on: bool) -> void:
		pass

	func set_wide_picture(_on: bool) -> void:
		pass

	func apply_look() -> void:
		pass


# Longer than any row's round of steps.
const MOST_STEPS := 60

var _t := T.new("settings_fit_test")
var _host := Host.new()
var _page: SettingsPages


func _initialize() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(1280, 720)
	var dir := "user://settings-fit-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	_host.store = SettingsStore.new(dir)
	Bindings.register_actions()
	_run.call_deferred()


func _run() -> void:
	await _frames(2)
	_page = SettingsPages.new()
	root.add_child(_page)
	_page.setup(_host)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var screen := _page.get_viewport_rect().size
	_t.check("the picture is 1280 by 720", screen == Vector2(1280, 720), str(screen))
	for i in SettingsPages.PAGES.size():
		_page.show_page(i)
		await _frames(3)
		var tab: String = SettingsPages.PAGES[i]
		var scroll := _shown_scroll()
		if tab != "controls":
			var inside := (scroll.get_child(0) as Control).size.y
			_t.check("%s shows every row without scrolling" % tab, inside <= scroll.size.y + 0.5, "%.0f in %.0f" % [inside, scroll.size.y])
		_check_foot(tab, scroll.get_global_rect(), screen.x * 0.5)
		_check_rows(tab)
	quit(_t.verdict())


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shown_scroll() -> ScrollContainer:
	for node in _page.find_children("*", "ScrollContainer", true, false):
		if (node as ScrollContainer).is_visible_in_tree():
			return node
	return null


static func _reset_id(tab: String) -> String:
	return "reset" if tab == "controls" else SettingsPages.RESET + tab


func _check_foot(tab: String, window: Rect2, middle: float) -> void:
	var shown: Array[String] = []
	for other: String in SettingsPages.PAGES:
		if _page.row(_reset_id(other)).is_visible_in_tree():
			shown.append(_reset_id(other))
	_t.eq("%s shows its one Reset" % tab, shown, [_reset_id(tab)] as Array[String])
	var back := _page.row("back").get_global_rect()
	var reset := _page.row(_reset_id(tab)).get_global_rect()
	_t.check("%s has Back at the left" % tab, back.get_center().x < middle, str(back))
	_t.check("%s has Reset at the right" % tab, reset.get_center().x > middle, str(reset))
	var under: Array[String] = []
	for id: String in _page.page_ids():
		if id == "back" or id == _reset_id(tab):
			continue
		var seen := _page.row(id).get_global_rect().intersection(window)
		if seen.has_area() and (seen.intersects(back) or seen.intersects(reset)):
			under.append(id)
	_t.check("%s keeps Back and Reset off the rows" % tab, under.is_empty(), str(under))


# Presses a row round all its steps, and looks at each.
func _check_rows(tab: String) -> void:
	for id: String in _page.page_ids():
		if id == "back" or id == _reset_id(tab):
			continue
		var volume := _page.row(id) as VolumeRow
		if volume != null:
			var end := VolumeRow.PAD + UiFonts.width(volume.words, UiTokens.LABEL)
			_t.check("%s %s name ends before its arrows" % [tab, id], end <= volume.down_rect().position.x, "%.0f past %.0f" % [end, volume.down_rect().position.x])
		var row := _page.row(id) as SettingRow
		if row == null or (row.value == "" and row.pip == SettingRow.NONE):
			continue
		var first := str(row.data())
		var over: Array[String] = []
		for step in MOST_STEPS:
			var inset := row.get_theme_stylebox("normal").content_margin_left
			var end := inset + UiFonts.width(row.words, UiTokens.LABEL)
			var limit := row.size.x - inset - SettingRow.SWITCH.x
			if row.pip == SettingRow.NONE:
				limit = row.chevron_rect(-1).position.x - UiFonts.width(row.value, UiTokens.LABEL)
			if end > limit:
				over.append("%s %s: %.0f past %.0f" % [row.words, row.value, end, limit])
			_page.press(id)
			if str(row.data()) == first:
				break
		_t.check("%s %s keeps name and value apart" % [tab, id], over.is_empty(), ", ".join(over))
		_t.eq("%s %s comes round to where it was" % [tab, id], str(row.data()), first)
