extends SceneTree

const ScreenRouter := preload("res://src/ui/screen_router.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("screen_router_test")


class FakePage extends Control:
	var back: Button

	func _init(page_name: String) -> void:
		name = page_name
		visible = false
		back = Button.new()
		back.name = page_name + "_back"
		add_child(back)


func _eq(label: String, got: Variant, want: Variant) -> void:
	var _ok := _t.eq(label, got, want)


func _chk(label: String, ok: bool, detail: String = "") -> void:
	var _ok := _t.check(label, ok, detail)


func _initialize() -> void:
	_check_flow_enum_and_predicates()
	_check_lazy_instantiation_and_exclusivity()
	_check_return_stack_and_flow_reset()
	_check_back_priority_and_cancel_routing()
	quit(_t.verdict())


func _check_flow_enum_and_predicates() -> void:
	_eq("parse_flow empty is NONE", ScreenRouter.parse_flow(""), ScreenRouter.FlowState.NONE)
	_eq("parse_flow title", ScreenRouter.parse_flow("title"), ScreenRouter.FlowState.TITLE)
	_eq("parse_flow class_select", ScreenRouter.parse_flow("class_select"), ScreenRouter.FlowState.CLASS_SELECT)
	_eq("parse_flow dead", ScreenRouter.parse_flow("dead"), ScreenRouter.FlowState.DEAD)
	_eq("parse_flow lap", ScreenRouter.parse_flow("lap"), ScreenRouter.FlowState.LAP)
	_eq("parse_flow victory", ScreenRouter.parse_flow("victory"), ScreenRouter.FlowState.VICTORY)
	_eq("parse_flow summary", ScreenRouter.parse_flow("summary"), ScreenRouter.FlowState.SUMMARY)
	_eq("parse_flow playing is OTHER", ScreenRouter.parse_flow("playing"), ScreenRouter.FlowState.OTHER)
	_chk("menu states match contract",
		ScreenRouter.is_menu_state("title") and ScreenRouter.is_menu_state("summary") and not ScreenRouter.is_menu_state("playing"))
	_chk("end states match contract",
		ScreenRouter.is_end_state("dead") and ScreenRouter.is_end_state("summary") and not ScreenRouter.is_end_state("victory"))


func _check_lazy_instantiation_and_exclusivity() -> void:
	var router := ScreenRouter.new()
	var built: Array[StringName] = []
	var owned: Array[Control] = []
	for id: StringName in ScreenRouter.ALL_OVERLAY_PAGES:
		router.register_page(id, func() -> Control:
			built.append(id)
			var page := FakePage.new(String(id))
			owned.append(page)
			return page)

	_eq("registering pages builds zero nodes eagerly", built.size(), 0)
	_chk("page_node stays null before ensure_page", router.page_node(&"help") == null and not router.is_page_open(&"help"))
	_chk("any_open false while nothing instantiated", not router.any_open(ScreenRouter.ALL_OVERLAY_PAGES))

	var help_page := router.ensure_page(&"help")
	_eq("ensure_page lazily builds only the requested page", built, [&"help"])
	_chk("second ensure_page reuses same instance", router.ensure_page(&"help") == help_page and built.size() == 1)

	help_page.visible = true
	_chk("is_page_open reflects visibility", router.is_page_open(&"help"))
	_chk("other_exclusive_open blocks sibling overlays", router.other_exclusive_open(&"settings"))
	_chk("other_exclusive_open allows toggling self", not router.other_exclusive_open(&"help"))
	_chk("any_open detects open overlay", router.any_open(ScreenRouter.WALK_OVERLAY_PAGES))

	router.hide_page(&"help")
	_chk("hide_page closes overlay without destroying instance", not router.is_page_open(&"help") and router.page_node(&"help") == help_page)

	for page: Control in owned:
		page.free()


func _check_return_stack_and_flow_reset() -> void:
	var router := ScreenRouter.new()
	var owned: Array[Control] = []
	for id: StringName in [&"achievements", &"work_orders", &"logbook"]:
		router.register_page(id, func() -> Control:
			var page := FakePage.new(String(id))
			owned.append(page)
			return page)

	var transitions: Array[String] = []
	var _conn := router.flow_entered.connect(func(prev: String, next: String) -> void:
		transitions.append("%s->%s" % [prev, next]))

	var ach := router.ensure_page(&"achievements")
	var wo := router.ensure_page(&"work_orders")
	ach.visible = true
	wo.visible = true
	router.enter_flow("title")
	_eq("enter_flow records flow name", router.current_flow, "title")
	_eq("enter_flow records flow kind", router.current_kind, ScreenRouter.FlowState.TITLE)
	_chk("enter_flow hides all open pages",
		not router.is_page_open(&"work_orders") and not router.is_page_open(&"achievements"))
	_eq("flow_entered emitted once", transitions, ["->title"])

	for page: Control in owned:
		page.free()


func _check_back_priority_and_cancel_routing() -> void:
	var router := ScreenRouter.new()
	var owned: Array[Control] = []
	for id: StringName in ScreenRouter.ALL_OVERLAY_PAGES:
		router.register_page(id, func() -> Control:
			var page := FakePage.new(String(id))
			owned.append(page)
			return page)

	var logbook := router.ensure_page(&"logbook") as FakePage
	var settings := router.ensure_page(&"settings") as FakePage
	logbook.visible = true
	_eq("active_back_button picks open logbook", router.active_back_button(ScreenRouter.BACK_PRIORITY, &"help"), logbook.back)
	settings.visible = true
	_eq("active_back_button prioritizes settings over logbook", router.active_back_button(ScreenRouter.BACK_PRIORITY, &"help"), settings.back)
	router.hide_all_pages()
	var fallback_btn := router.active_back_button(ScreenRouter.BACK_PRIORITY, &"help")
	_chk("active_back_button falls back to help.back when none open", fallback_btn != null and fallback_btn.name == "help_back")

	_eq("walk_page has highest back priority", router.resolve_back_action(true, "title", true), &"walk_page")
	router.ensure_page(&"work_orders").visible = true
	_eq("open work_orders resolves back to work_orders", router.resolve_back_action(false, "title", true), &"work_orders")
	router.hide_all_pages()
	router.ensure_page(&"radio").visible = true
	_eq("open radio resolves back to radio", router.resolve_back_action(false, "title", true), &"radio")
	router.hide_all_pages()
	router.ensure_page(&"achievements").visible = true
	_eq("open achievements resolves back to achievements", router.resolve_back_action(false, "title", true), &"achievements")
	router.hide_all_pages()
	_eq("title with quit resolves to title_quit", router.resolve_back_action(false, "title", true), &"title_quit")
	_eq("class_select resolves to class_select_title", router.resolve_back_action(false, "class_select", false), &"class_select_title")
	_eq("dead resolves to dead_camp", router.resolve_back_action(false, "dead", false), &"dead_camp")
	_eq("victory resolves to no back action", router.resolve_back_action(false, "victory", false), &"")

	for page: Control in owned:
		page.free()
