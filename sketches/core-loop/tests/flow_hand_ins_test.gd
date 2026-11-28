extends SceneTree

const T := preload("res://tests/support/t.gd")
const CHILD := "res://tests/support/flow_hand_ins_child.gd"
const HAND_INS := ["victory lap", "boss arena", "event director", "scene boss script", "start card"]
const WANT := [
	"FLOW_HAND_INS missing nothing",
	"FLOW_HAND_INS missing victory lap; launched false, resumed false, save reads 0, then class_select",
	"FLOW_HAND_INS missing boss arena; launched false, resumed false, save reads 0, then class_select",
	"FLOW_HAND_INS missing event director; launched false, resumed false, save reads 0, then class_select",
	"FLOW_HAND_INS missing scene boss script; launched false, resumed false, save reads 0, then class_select",
	"FLOW_HAND_INS missing start card; launched false, resumed false, save reads 0, then class_select",
]
const REFUSED_STARTS := 3


func _initialize() -> void:
	var t := T.new("flow_hand_ins_test")
	var out := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", CHILD], out, true)
	var text := "\n".join(out)
	var lines := Array(text.split("\n")).map(func(line: String) -> String: return line.strip_edges()).filter(
		func(line: String) -> bool: return line.begins_with("FLOW_HAND_INS "))
	t.eq("the child flow runs to its end", code, 0)
	t.eq("a flow given every hand-in misses none, and one missing any refuses every start", lines, WANT)
	for hand_in in HAND_INS:
		t.eq("setup logs the missing %s as an error" % hand_in,
			text.count("ERROR: flow: setup is missing the %s; no run will start" % hand_in), 1)
		t.eq("each refused start without the %s logs an error" % hand_in,
			text.count("ERROR: flow: no run starts without the %s from setup" % hand_in), REFUSED_STARTS)
	quit(t.verdict())
