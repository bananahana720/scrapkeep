extends SceneTree

const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const Arena := preload("res://src/boss/arena.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const StartPickCard := preload("res://src/ui/start_pick_card.gd")
const BOSS_PATH := "res://src/boss/boss.gd"


class ReadStore:
	extends RefCounted
	var reads := 0
	var refusal := ""
	var last_error := ""

	func load() -> Dictionary:
		reads += 1
		return {}


func _initialize() -> void:
	var given := [VictoryLap, Arena, EventDirector, BOSS_PATH, StartPickCard.mount]
	var blanks := [null, null, null, "", Callable()]
	print("FLOW_HAND_INS " + _try(given, false))
	for skip in given.size():
		var hand_ins := given.duplicate()
		hand_ins[skip] = blanks[skip]
		print("FLOW_HAND_INS " + _try(hand_ins, true))
	quit(0)


func _try(hand_ins: Array, start: bool) -> String:
	var events := GameEvents.new()
	var flow := Flow.new()
	flow.callv("setup", [{"events": events, "run": RunState.new(events)}, null, Callable()] + hand_ins)
	var line := "missing %s" % (", ".join(flow._missing_hand_ins) if not flow._missing_hand_ins.is_empty() else "nothing")
	if start:
		var store := ReadStore.new()
		flow.store = store
		var launched: bool = flow.launch_from_title(ClassDef.all()[0])
		var resumed: bool = flow.resume_run()
		flow.state = flow.CLASS_SELECT
		flow.choose_class(0)
		line += "; launched %s, resumed %s, save reads %d, then %s" % [launched, resumed, store.reads, flow.state_name()]
	flow.free()
	events.free()
	return line
