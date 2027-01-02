extends SceneTree

# The jukebox and the radio page fit the screen at 1280x720 and 1920x1080 with every song heard, six tapes and a record
# playing: each button outside a scroll list, and each list, lies wholly on screen, no two buttons overlap, and Back is
# on the left half (notices come up on the right).

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")

const JukeboxPage := preload("res://src/ui/jukebox_page.gd")
const RadioPage := preload("res://src/ui/radio_page.gd")
const Profile := preload("res://src/core/profile.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const T := preload("res://tests/support/t.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const STORE := "user://music_pages_fit_test/"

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
	await _radio_again(profile, radio)
	for file: String in DirAccess.get_files_at(STORE):
		DirAccess.remove_absolute(STORE.path_join(file))
	DirAccess.remove_absolute(STORE)
	quit(_t.verdict())


func _sleeve_names() -> void:
	var fresh := Profile.new(STORE.path_join("fresh.json"))
	var jukebox := JukeboxPage.new()
	root.add_child(jukebox)
	jukebox.refresh(fresh)
	var sleeves: Dictionary = jukebox.get("_sleeves")
	var told := PackedStringArray()
	for id: String in TuneRows.ids():
		var sleeve: Button = sleeves[id]
		var real: String = TuneRows.row(id)["name"]
		if sleeve.accessibility_name.contains(real):
			told.append(real)
	_t.check("no unheard sleeve gives its name to a screen reader", told.is_empty(),
		"%d told, %s" % [told.size(), ", ".join(told.slice(0, 4))])
	var heard: String = TuneRows.ids()[0]
	fresh.hear_tune(heard)
	jukebox.refresh(fresh)
	var named: Button = sleeves[heard]
	_t.eq("a heard sleeve gives its name", named.accessibility_name, String(TuneRows.row(heard)["name"]))
	jukebox.free()
	await process_frame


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
