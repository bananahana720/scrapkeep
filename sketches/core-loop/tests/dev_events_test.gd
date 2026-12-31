extends SceneTree
# guards: src/dev/dev_events.gd answer

# The console's "event" lists a park's events, starts one by the first letters of its name, and says why one does not start.

const DevCommands := preload("res://src/dev/dev_commands.gd")
const DevEvents := preload("res://src/dev/dev_events.gd")
const Director := preload("res://src/world/event_director.gd")
const T := preload("res://tests/support/t.gd")

class Map:
	extends RefCounted
	var park := {}

var _t := T.new("dev_events_test")


func _initialize() -> void:
	var commands := DevCommands.new()
	var held: Array[Director] = [null]
	DevEvents.register(commands, func() -> Director: return held[0])
	_same("without a park it says so", commands.run_one("event"), "!no park yet")
	var shut := _row("tower_falls")
	shut.off = true
	var map := Map.new()
	map.park = {"map": "fixture", "event_rows": [_row("gate_opens"), shut], "weather_rows": [],
		"park_rows": [{"id": "site", "at": [0, 0], "y": 0.0, "size": [20, 2, 20], "yaw_deg": 0}]}
	held[0] = Director.new(1, {}, map, 30.0, func(_x: float, _z: float) -> float: return 0.0)
	_same("it lists every event with its phase", commands.run_one("event"), "gate_opens waiting\ntower_falls off")
	_same("a name the park does not have", commands.run_one("event flood"), "!this park has: gate_opens, tower_falls")
	_same("one that is off stays off", commands.run_one("event tower"), "!tower_falls does not start: it is off")
	_same("one that waits is called", commands.run_one("event gate"), "gate_opens is called")
	var first: Dictionary = held[0].park_states()[0]
	_same("and the director has it in its queue", first.pending, 1)
	quit(_t.verdict())


func _row(id: String) -> Dictionary:
	return {"id": id, "kind": "boiler_burst", "family": "industrial", "site": "site", "trigger": {"on": "clock_tier", "value": 1},
		"weight": 1.0, "telegraph": {"lead_s": 1.0, "form": "boiler_pressure", "on_bar": false}, "live_s": 2.0,
		"effect": {}, "route_change": {"closes": [], "opens": []}, "hold_clear_m": 0.0,
		"cooldown_s": 500.0, "once": true, "music_cue": {"telegraph": "riser", "land": "drop"}}


func _same(what: String, got: Variant, want: Variant) -> void:
	var _ok := _t.eq(what, got, want)
