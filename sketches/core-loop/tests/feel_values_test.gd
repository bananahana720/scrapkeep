extends SceneTree

# The feel values stand in one file for each part of the game. Every value is filled in and inside its slider, the game
# reads one copy that can change while it runs, and restore() brings back what ships.
# PLANT --plant-touches-shipped -> [a change stays out of what ships]

const T := preload("res://tests/support/t.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const CameraTuning := preload("res://src/movement/camera_tuning.gd")

var t := T.new("feel_values_test")


func _initialize() -> void:
	_sheet("camera", CameraTuning)
	_sheet("movement", FeelTuning)
	var camera := ChaseCamera.new()
	t.check("the camera reads the copy that a slider changes", camera.values == CameraTuning.live(), "")
	camera.free()
	quit(t.verdict())


func _sheet(what: String, script: GDScript) -> void:
	var shipped: Resource = load(script.SHIPPED)
	var live: Resource = script.live()
	var written := FileAccess.get_file_as_string(script.SHIPPED)
	t.check("%s: it has values" % what, live.keys().size() > 10, str(live.keys().size()))
	for row in live.get_property_list():
		if not row["name"] in live.keys():
			continue
		var key: String = row["name"]
		var slider: PackedStringArray = row["hint_string"].split(",")
		var value: float = shipped.get(key)
		t.check("the file names every value", written.contains("\n%s = " % key), "%s %s" % [what, key])
		t.check("a value lies inside its slider", value >= float(slider[0]) and value <= float(slider[1]), "%s %s %s in %s" % [what, key, value, slider])
		t.check("the game starts with what ships", live.get(key) == value, "%s %s" % [what, key])
	var first: String = live.keys()[0]
	var was: float = shipped.get(first)
	(shipped if T.plant_active("--plant-touches-shipped") else live).set(first, was + 1.0)
	t.check("a change stays out of what ships", load(script.SHIPPED).get(first) == was, "%s %s" % [what, first])
	shipped.set(first, was)
	live.restore()
	t.check("restore brings back what ships", live.get(first) == was, "%s %s" % [what, first])
