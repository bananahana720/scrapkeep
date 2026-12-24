extends SceneTree

# The set dressing keeps tall pieces off a park's ride lines with a lane mask read from the park's graph. The next
# park is prepared in the middle of a Warden's fight, so that reading (about 100 ms) belongs to the worker's plan and
# not to map_rows(), which runs on the main thread. For every park, over a made-up ground with ridges:
#   - map_rows() says where the lanes are and does not hold them;
#   - a plan drawn on a worker equals one drawn on the main thread;
#   - without the lanes the plan is another one, so the plan does read them and the comparison above covers them.

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const SetDressing := preload("res://src/presentation/set_dressing.gd")

const FLAGS := {"props": true, "dust": false, "streaks": false}


## `base` lifts the ground over the open sky of a park that has one: nothing is laid below that.
static func _ground(x: float, z: float, lift: float, base: float) -> Vector3:
	var ridge := 9.0 / (1.0 + pow((fposmod(x, 60.0) - 30.0) / 2.0, 2.0))
	return Vector3(x, base + ridge + lift, z)


static func _plan_into(out: Dictionary, rows: Dictionary, keep: Array, wid: int) -> void:
	var base := maxf(0.0, float(rows["sky_below"]) + 1.0)
	out.merge(SetDressing.plan(rows, keep, _ground.bind(base), 20261224, FLAGS, [], wid))


func _initialize() -> void:
	var t := T.new("set_dressing_lanes_test")
	for i in ParkDefs.DEFS.size():
		var id := String(ParkDefs.DEFS[i]["map"])
		var wid := int(ParkDefs.DEFS[i].get("world", 1))
		var map := ParkMap.new("res://src/world/park/%s.json" % id)
		var rows: Dictionary = SetDressing.map_rows(map)
		var held := rows.values().any(func(value: Variant) -> bool: return value is Dictionary and value.has("cells"))
		t.check("%s: map_rows() leaves the lanes to the plan" % id, not held and rows.get("lanes", {}).get("path") == map.path)
		var keep: Array = SetDressing.keepouts(map, i + 1)
		var here := {}
		_plan_into(here, rows, keep, wid)
		var there := {}
		WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(_plan_into.bind(there, rows, keep, wid)))
		t.check("%s: the worker's plan equals the main thread's" % id, not here["world_litter"].is_empty() and there == here,
			"%d and %d batches" % [here["world_litter"].size(), there.get("world_litter", {}).size()])
		var laneless := rows.duplicate()
		laneless["lanes"] = {}
		var open := {}
		_plan_into(open, laneless, keep, wid)
		t.check("%s: the lanes change the plan" % id, open != here)
	quit(t.verdict())
