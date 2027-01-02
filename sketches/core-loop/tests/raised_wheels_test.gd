extends SceneTree

# smoke: timeout=600s
# The Islands' raised wheels take fewer balls than the rule before took, and that was accepted for these seven by name: a ball
# that comes slowly out of open air falls past 10 m below the hoop's middle, outside its rim, and must not be taken. Every row
# holds the number of balls out of 36 that its wheel takes now, so that a further loss shows. There is no such number for wheels at large.
# tools/cable_count.gd rides the real ball at them: from 12 m before the hoop, slow to fast, in the middle and to both sides,
# straight and at 45 degrees.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")

const ACCEPTED := {
	"bullwheel_east_2": 18,
	"bullwheel_east_3": 18,
	"bullwheel_east_4": 18,
	"bullwheel_west_2": 18,
	"bullwheel_west_3": 19,
	"bullwheel_west_4": 18,
	"bullwheel_west_5": 19,
}
const BALLS := 36
const WALL_S := 240.0
const CHILDREN := 4

var _t := T.new("raised_wheels_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wheels := ACCEPTED.keys()
	var results: Array = ChildRuns.run(wheels.map(func(id: String) -> Dictionary:
		return {"script": "res://tools/cable_count.gd", "fps": 15, "args": ["--stage=5", "--hz=90", "--parts=wants", "--only=" + id]}), WALL_S, CHILDREN)
	for i in wheels.size():
		var rows := []
		for line in String(results[i]["log"]).split("\n"):
			if line.begins_with("WANTS "):
				rows.append(JSON.parse_string(line.trim_prefix("WANTS ")))
		var taken := rows.filter(func(row: Array) -> bool: return row[5] == "taken").size()
		_t.eq("%s: every ball was flown" % wheels[i], rows.size(), BALLS)
		_t.check("%s takes no fewer balls than was accepted" % wheels[i], taken >= ACCEPTED[wheels[i]], "%d of %d, accepted %d" % [taken, BALLS, ACCEPTED[wheels[i]]])
	quit(_t.verdict())
