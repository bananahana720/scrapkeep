extends "res://tools/self_play.gd"

# The bot plays while everything that tells the player something is timed: what is on the
# screen, whose code draws it, how long it stays and how many talk at once. One JSON file.
#   --self-play-script=res://tools/sign_census.gd --sign-census=<file>

const WordBudget := preload("res://src/core/word_budget.gd")

const EVERY_S := 0.25
const SAVE_EVERY := 40
const THREAT := "threat"
const MIN_AREA := 16.0
const MAX_TEXTS := 14
const READ_PX := 9.0

var _out := ""
var _played := 0.0
var _since := 0.0
var _samples := 0
var _rows := {}
var _last := {}
var _at_once: Array = []
var _words_at_once: Array = []


func _ready() -> void:
	super()
	process_priority = 1000
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sign-census="):
			_out = arg.trim_prefix("--sign-census=")


func _process(delta: float) -> void:
	if _out == "" or game.flow == null or not game.flow.in_play():
		return
	_played += delta
	_since += delta
	if _since < EVERY_S:
		return
	_measure(_since)
	_since = 0.0
	# Written as it goes, so a run that is stopped early still counts.
	if _samples % SAVE_EVERY == 0:
		_write()


func _measure(span: float) -> void:
	_samples += 1
	var seen := {}
	var cam: Camera3D = game.get_viewport().get_camera_3d()
	_walk(game, cam, seen)
	for node in get_tree().get_nodes_in_group(THREAT):
		if node is Node3D and node.is_visible_in_tree() and cam != null and _in_view(cam, node.global_position):
			_add(seen, "ground mark | " + _script_of(node), "", 0.0)
	var words := 0
	for key in seen:
		words += int(seen[key].words)
		var row: Dictionary = _rows.get(key, {"seconds": 0.0, "times": 0, "run": 0.0, "longest": 0.0, "texts": {}, "area": 0.0, "most": 0})
		row.seconds += span
		row.run = row.run + span if _last.has(key) else span
		row.times += 0 if _last.has(key) else 1
		row.longest = maxf(row.longest, row.run)
		row.area = maxf(row.area, seen[key].area)
		row.most = maxi(row.most, seen[key].count)
		for text in seen[key].texts:
			if row.texts.size() < MAX_TEXTS or row.texts.has(text):
				row.texts[text] = float(row.texts.get(text, 0.0)) + span
		_rows[key] = row
	_last = seen
	_at_once.append(seen.size())
	_words_at_once.append(words)


func _walk(node: Node, cam: Camera3D, seen: Dictionary) -> void:
	if (node is CanvasLayer or node is CanvasItem or node is Node3D) and not node.visible:
		return
	if node is Label3D:
		if cam != null and _in_view(cam, node.global_position) and node.modulate.a > 0.05 and node.text.strip_edges() != "" and _legible(cam, node):
			_add(seen, "word in the world | " + _script_of(node), node.text, 0.0)
	elif node is Control and _speaks(node):
		_add(seen, _label(node), _words(node), node.get_global_rect().get_area())
	for child in node.get_children():
		_walk(child, cam, seen)


# Something with a picture of its own: a control that draws, a label with words, a panel, an icon.
func _speaks(node: Control) -> bool:
	if not _seen(node) or node.get_global_rect().get_area() < MIN_AREA:
		return false
	if node.has_method("drawn_rects"):
		return not node.drawn_rects().is_empty()
	if node.has_method("shown_prompts"):
		return not node.shown_prompts().is_empty()
	if node.has_method("shown"):
		var said = node.shown()
		if said is String or said is Array or said is Dictionary:
			return not said.is_empty()
		return said if said is bool else said != null
	if node is Label:
		return node.text.strip_edges() != ""
	if node is TextureRect:
		return node.texture != null
	if node.has_method("drawn_words") and node.drawn_words().is_empty() and not (node.has_method("drawn_marks") and node.drawn_marks()):
		return false
	return node is PanelContainer or node.get_script() != null and node.has_method("_draw")


func _seen(item: CanvasItem) -> bool:
	if not item.is_visible_in_tree():
		return false
	var alpha := item.self_modulate.a
	var node: Node = item
	while node != null:
		if node is CanvasItem:
			alpha *= node.modulate.a
		node = node.get_parent()
	return alpha > 0.05


func _words(node: Control) -> String:
	if node.has_method("drawn_words"):
		return " ".join(node.drawn_words())
	return node.text if node is Label else ""


func _add(seen: Dictionary, key: String, text: String, area: float) -> void:
	var row: Dictionary = seen.get(key, {"texts": [], "words": 0, "area": 0.0, "count": 0})
	row.count += 1
	row.area += area
	if text != "":
		row.texts.append(text.replace("\n", " / ").left(90))
		row.words += WordBudget.words_in(text)
	seen[key] = row


func _label(node: Node) -> String:
	var names := PackedStringArray()
	var at := node
	while at != null and at.get_script() == null:
		names.append(at.get_class() if String(at.name).begins_with("@") else _plain(at.name))
		at = at.get_parent()
	names.reverse()
	return "%s | %s" % [_script_of(node), "/".join(names)]


func _script_of(node: Node) -> String:
	var at := node
	while at != null:
		var held: Script = at.get_script()
		if held != null:
			if held.resource_path != "" and not held.resource_path.contains("::"):
				return held.resource_path.trim_prefix("res://src/")
			var up := at.get_parent()
			return (_script_of(up) if up != null else "?") + " > " + _plain(at.name)
		at = at.get_parent()
	return "?"


func _plain(text: String) -> String:
	return text.get_slice("@", 1) if text.begins_with("@") else text.rstrip("0123456789")


func _in_view(cam: Camera3D, at: Vector3) -> bool:
	return not cam.is_position_behind(at) and game.get_viewport().get_visible_rect().has_point(cam.unproject_position(at))


# Big enough on the screen to be read, and not past the distance it is drawn to.
func _legible(cam: Camera3D, label: Label3D) -> bool:
	var far := cam.global_position.distance_to(label.global_position)
	if label.visibility_range_end > 0.0 and far > label.visibility_range_end:
		return false
	var tall := label.font_size * label.pixel_size * label.global_basis.get_scale().y
	var on_screen := tall if label.fixed_size else tall / maxf(far, 0.1)
	return on_screen / (2.0 * tan(deg_to_rad(cam.fov) * 0.5)) * game.get_viewport().get_visible_rect().size.y >= READ_PX


func _write() -> void:
	var file := FileAccess.open(_out, FileAccess.WRITE)
	file.store_string(JSON.stringify({"seconds": _played, "samples": _samples, "at_once": _at_once,
		"words_at_once": _words_at_once, "rows": _rows}, "\t"))
	file.close()
