# smoke: solo timeout=360s
extends SceneTree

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
const GROUPS := [
	"bullwheel_east_2,bullwheel_east_3",
	"bullwheel_east_4,bullwheel_west_2",
	"bullwheel_west_3,bullwheel_west_4",
	"bullwheel_west_5",
]
const BALLS := 36
const WALL_S := 240.0
const CHILDREN := 4
const CHILD_FPS := 15

var _t := T.new("raised_wheels_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var results: Array = ChildRuns.run(GROUPS.map(func(group: String) -> Dictionary:
		return {"script": "res://tools/cable_count.gd", "fps": CHILD_FPS,
			"args": ["--stage=5", "--hz=90", "--parts=wants", "--only=" + group]}), WALL_S, CHILDREN)
	var by_wheel: Dictionary[String, Array] = {}
	for id: String in ACCEPTED:
		by_wheel[id] = []
	for res: Dictionary in results:
		if bool(res.get("timed_out", false)) or int(res.get("code", -1)) != 0:
			continue
		for line: String in String(res["log"]).split("\n"):
			if not line.begins_with("WANTS "):
				continue
			var parsed: Variant = JSON.parse_string(line.trim_prefix("WANTS "))
			if parsed is Array:
				var row: Array = parsed
				if row.size() > 5:
					var wheel_id: String = String(row[0])
					if by_wheel.has(wheel_id):
						var bucket: Array = by_wheel[wheel_id]
						bucket.append(row)
	for id: String in ACCEPTED:
		var rows: Array = by_wheel[id]
		var taken: int = rows.filter(func(row: Array) -> bool: return row[5] == "taken").size()
		_t.eq("%s: every ball was flown" % id, rows.size(), BALLS)
		_t.check("%s takes no fewer balls than was accepted" % id, taken >= ACCEPTED[id], "%d of %d, accepted %d" % [taken, BALLS, ACCEPTED[id]])
	quit(_t.verdict())
