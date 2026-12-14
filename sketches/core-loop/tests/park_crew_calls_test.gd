extends SceneTree

const T := preload("res://tests/support/t.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Bubble := preload("res://src/ui/moss_bubble.gd")

const CREWS := ["pump_crew", "flume_crew", "dig_crew", "caisson_crew", "roost_crew", "crown_watch"]
const EVENTS := ["plunge_pool_flood", "hollow_trestle_collapse", "tailings_slump", "cenote_drain", "fin_rim_collapse", "needle_strikes"]

var t := T.new("park_crew_calls_test")


# Use the game's bus and the actual bubble, without an opening, raid or other speech on screen.
class Workshop extends Node:
	var game = self
	var events := GameEvents.new()
	var flow := Flow.new()
	var run := RunState.new()
	var ctx := {"stages": ParkDefs, "profile": null}
	var codex = null

	func _ready() -> void:
		add_child(events)
		add_child(flow)
		flow.state = Flow.STAGE


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var host := Workshop.new()
	root.add_child(host)
	var bubble := Bubble.new()
	host.add_child(bubble)
	for i in CREWS.size():
		var stage := i + 1
		host.run.stage = stage
		host.run.run_seed = 7
		host.events.run_started.emit("")
		host.events.beacon_unsealed.emit(0)
		t.check("no crew claims a missing gate on stage %d" % stage, not bubble.visible)
		host.events.beacon_unsealed.emit(stage)
		_heard(bubble, CREWS[i], "gate %d" % stage)
		host.events.run_started.emit("")
		host.events.event_announced.emit(EVENTS[i], 5.0, Vector3.ZERO)
		t.check("crew waits for %s to land" % EVENTS[i], not bubble.visible)
		host.events.event_started.emit(EVENTS[i])
		_heard(bubble, CREWS[i], EVENTS[i])
	host.events.run_started.emit("")
	host.run.stage = 3
	host.events.world_fact.emit("wall_crumbled", Vector3.ZERO)
	_heard(bubble, "bench_crew", "a Dig wall gives way")
	for job in [[2, "ambush_altar", "flume_crew"], [3, "ambush_altar", "bench_crew"],
			[4, "hauler_bounty", "moss"], [5, "surge_run", "roost_crew"], [6, "hauler_bounty", "mind"]]:
		host.run.stage = job[0]
		host.events.run_started.emit("")
		host.events.activity_done.emit(job[1], Vector3.ZERO)
		_heard(bubble, job[2], "%s on stage %d" % [job[1], job[0]])
	host.free()
	quit(t.verdict())


func _heard(bubble: Bubble, who: String, cause: String) -> void:
	t.check("radio answers %s" % cause, bubble.visible and bubble.mood == "call" \
		and bubble.text.begins_with(String(LoreRows.SPEAKERS[who]) + ": "), bubble.text)
