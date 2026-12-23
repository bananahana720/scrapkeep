extends SceneTree

# Verifies that the exit river HUD objective comes from each park's own exit.river.objective data row
# (no map_id switch in flow.gd): Dam keeps "Ride the river up", Flume says "Ride the river out".

const DamRide := preload("res://src/world/park/dam_ride.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("river_objective_test")


func _initialize() -> void:
	var cases := {
		"park_dam": "Ride the river up",
		"park_flume": "Ride the river out",
	}
	for map_id: String in cases:
		var path := "res://src/world/park/%s.json" % map_id
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var exit: Dictionary = park.get("exit", {})
		var ride := DamRide.new(exit, 14.0, null, Vector3.RIGHT)
		_t.eq("%s exit.river objective" % map_id, ride.objective, cases[map_id])
	var outs := {"park_dam": Vector3(0.0, 147.0, 703.0), "park_flume": Vector3(450.0, -14.0, 480.0)}
	for map_id: String in outs:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		_t.eq("%s: the goal lamp of the ride hangs where the water leaves" % map_id,
			DamRide.new(park["exit"], 14.0, null, Vector3.RIGHT).way_out(), outs[map_id])
	# Planted: a custom objective string in data flows straight through without code changes.
	var custom := DamRide.new({"speed_cruise": 1.0, "river": {"foot": [0, 0, 0], "width_m": 10, "run_m": 20, "spill_mps": 10, "pickup_s": 5, "objective": "Ride the spillway test"}}, 14.0, null, Vector3.RIGHT)
	_t.eq("planted custom objective passes through", custom.objective, "Ride the spillway test")
	# Ensure flow.gd contains no hard-coded river sentence.
	var flow_src := FileAccess.get_file_as_string("res://src/core/flow.gd")
	_t.check("flow.gd has no hard-coded Ride the river string", not flow_src.contains("Ride the river"))
	quit(_t.verdict())
