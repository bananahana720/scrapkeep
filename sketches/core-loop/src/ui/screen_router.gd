extends RefCounted

enum FlowState { NONE, TITLE, CLASS_SELECT, DEAD, LAP, VICTORY, SUMMARY, OTHER }

const MENU_STATES: Array[String] = ["title", "class_select", "dead", "victory", "summary"]
const END_STATES: Array[String] = ["dead", "summary"]
const EXCLUSIVE_PAGES: Array[StringName] = [&"help", &"achievements", &"work_orders", &"logbook", &"settings"]
const WALK_OVERLAY_PAGES: Array[StringName] = [&"help", &"achievements", &"work_orders", &"logbook", &"settings", &"jukebox", &"radio"]
const ALL_OVERLAY_PAGES: Array[StringName] = [&"help", &"settings", &"achievements", &"work_orders", &"logbook", &"camp", &"jukebox", &"radio"]
const BACK_PRIORITY: Array[StringName] = [&"settings", &"work_orders", &"logbook", &"camp", &"jukebox", &"radio", &"achievements"]

signal flow_entered(prev_state: String, next_state: String)

var current_flow: String = ""
var current_kind: FlowState = FlowState.NONE

var _builders: Dictionary[StringName, Callable] = {}
var _nodes: Dictionary[StringName, Control] = {}
var _order: Array[StringName] = []


static func parse_flow(state: String) -> FlowState:
	match state:
		"":
			return FlowState.NONE
		"title":
			return FlowState.TITLE
		"class_select":
			return FlowState.CLASS_SELECT
		"dead":
			return FlowState.DEAD
		"lap":
			return FlowState.LAP
		"victory":
			return FlowState.VICTORY
		"summary":
			return FlowState.SUMMARY
		_:
			return FlowState.OTHER


static func is_menu_state(state: String) -> bool:
	return state in MENU_STATES


static func is_end_state(state: String) -> bool:
	return state in END_STATES


func register_page(id: StringName, builder: Callable) -> void:
	if not _builders.has(id):
		_order.append(id)
	_builders[id] = builder


func prepare_page(id: StringName) -> void:
	var _built := ensure_page(id)


func ensure_page(id: StringName) -> Control:
	if _nodes.has(id):
		var existing: Control = _nodes[id]
		if existing != null and is_instance_valid(existing):
			return existing
	if _builders.has(id):
		var builder: Callable = _builders[id]
		if builder.is_valid():
			var built: Variant = builder.call()
			if built is Control:
				var page: Control = built
				_nodes[id] = page
				return page
	return null


func page_node(id: StringName) -> Control:
	if _nodes.has(id):
		var existing: Control = _nodes[id]
		if existing != null and is_instance_valid(existing):
			return existing
	return null


func is_page_open(id: StringName) -> bool:
	var node := page_node(id)
	return node != null and node.visible


func hide_page(id: StringName) -> void:
	var node := page_node(id)
	if node != null:
		node.visible = false


func hide_all_pages() -> void:
	for id: StringName in _order:
		hide_page(id)


func any_open(ids: Array[StringName]) -> bool:
	for id: StringName in ids:
		if is_page_open(id):
			return true
	return false


func other_exclusive_open(except_id: StringName) -> bool:
	for id: StringName in EXCLUSIVE_PAGES:
		if id != except_id and is_page_open(id):
			return true
	return false


func enter_flow(state: String) -> void:
	var prev := current_flow
	hide_all_pages()
	current_flow = state
	current_kind = parse_flow(state)
	flow_entered.emit(prev, state)


func active_back_button(priority_ids: Array[StringName], fallback_id: StringName) -> Button:
	for id: StringName in priority_ids:
		if is_page_open(id):
			var node := page_node(id)
			if node != null and "back" in node:
				var raw: Variant = node.get("back")
				if raw is Button:
					return raw
	var fallback := ensure_page(fallback_id)
	if fallback != null and "back" in fallback:
		var raw_fb: Variant = fallback.get("back")
		if raw_fb is Button:
			return raw_fb
	return null


func resolve_back_action(walk_page_open: bool, state: String, has_quit: bool) -> StringName:
	if walk_page_open:
		return &"walk_page"
	if is_page_open(&"work_orders"):
		return &"work_orders"
	if is_page_open(&"logbook"):
		return &"logbook"
	if is_page_open(&"radio"):
		return &"radio"
	if is_page_open(&"jukebox"):
		return &"jukebox"
	if is_page_open(&"camp"):
		return &"camp"
	if is_page_open(&"help"):
		return &"help"
	if is_page_open(&"achievements"):
		return &"achievements"
	if state == "title" and has_quit:
		return &"title_quit"
	if state == "class_select":
		return &"class_select_title"
	if state == "dead":
		return &"dead_camp"
	return &""
