extends SceneTree

const Bake := preload("res://tools/bake_pilot_portraits.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	var t := T.new("pilot_portraits_test")
	confirm_portraits(t)
	quit(t.verdict())


static func confirm_portraits(t: T) -> void:
	var records = JSON.parse_string(FileAccess.get_file_as_string(Bake.DIR + "sources.json"))
	if t.check("the pilot portrait manifest is present", records is Dictionary):
		for pilot in ClassDef.all():
			var paths := Bake.sources(pilot.id)
			var expected: Dictionary = records.get(pilot.id, {})
			var image: String = Bake.DIR + pilot.id + ".png"
			t.check("%s models match its seated portrait" % pilot.id,
				not paths.values().has("") and paths == expected.get("models", {}),
				"Rebuild with a drawing Godot and --script res://tools/bake_pilot_portraits.gd")
			t.check("%s has its baked picture" % pilot.id,
				ResourceLoader.exists(image) and FileAccess.get_sha256(image) == expected.get("image", "missing"))
