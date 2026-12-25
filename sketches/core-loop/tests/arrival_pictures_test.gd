extends SceneTree

# The pictures behind the launch swipe and the first-start wait (assets/arrival) show today's parks and arenas.
# Red after a bake or a change of light: the line names the picture and the command that draws it again.

const Record := preload("res://tools/arrival_record.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	var t := T.new("arrival_pictures_test")
	var today := Record.today()
	for name: String in today:
		t.check("%s has a picture" % name, FileAccess.file_exists(Record.FOLDER + name + ".jpg"))
	var record := Record.read()
	var stale := Record.stale(record, today)
	t.check("every picture shows the game of today", stale.is_empty(), "\n".join(stale))
	t.check("the record names no picture that is gone", record.keys().all(func(name): return today.has(name)))

	# The guard itself, against a record that is right.
	t.check("a right record is not stale", Record.stale(today, today).is_empty())
	for name: String in today:
		for part: String in today[name]:
			var planted := today.duplicate(true)
			planted[name][part] = "changed"
			var lines := Record.stale(today, planted)
			t.check("%s: a changed %s names this picture and no other" % [name, part],
				lines.size() == 1 and lines[0].begins_with(name + ".jpg: " + part) and lines[0].ends_with(name), str(lines))
	var look: Dictionary = WorldLook.arena_look("mind").duplicate()
	var before := Record.light_sha(look)
	look["sun_energy"] = float(look["sun_energy"]) + 0.01
	t.check("a slightly stronger sun is another light", Record.light_sha(look) != before)
	quit(t.verdict())
