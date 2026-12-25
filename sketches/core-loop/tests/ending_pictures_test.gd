# smoke: solo (builds the ending pictures several times)
extends SceneTree

# Rule (src/ui/ending_sequence.gd, src/presentation/ending_stage.gd, RunState.freed): each picture
# holds what its two lines say, and the people in it are the ones this run got out of a cage, taken
# from the run's own record. A run that freed nobody still gets all three pictures and its supper.
# The pilot the player drove is never also standing in a picture.

const Game := preload("res://src/game.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Sequence := preload("res://src/ui/ending_sequence.gd")
const EndingStage := preload("res://src/presentation/ending_stage.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const T := preload("res://tests/support/t.gd")

# What each world's lines put on screen.
const PROPS := {1: ["Drum", "FloodMarks"], 2: ["LampRack"], 3: ["Washer"]}
const EVERYONE := ["rivet", "dig", "isles"]

var _t := T.new("ending_pictures_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _case("a run that freed nobody", "pylon_engineer", [], [[], [], []], ["pylon_engineer"])
	await _case("a run that freed two", "pylon_engineer", ["rivet", "isles"],
		[["runner_gunner"], [], ["tally"]], ["pylon_engineer", "runner_gunner", "tally"])
	await _case("a run that freed everyone", "pylon_engineer", EVERYONE,
		[["runner_gunner"], ["demolitions_caster"], ["tally"]],
		["pylon_engineer", "runner_gunner", "demolitions_caster", "tally"])
	await _case("a run driven by someone it also freed", "runner_gunner", ["rivet", "dig"],
		[[], ["demolitions_caster"], []], ["runner_gunner", "demolitions_caster"])
	_gift_on_the_table()
	await _record_survives_saving()
	_last_arena_fetches_what_exists()
	quit(_t.verdict())


# The table keeps a place for what the last boss gives away, empty while there is nothing.
func _gift_on_the_table() -> void:
	for gift in [{}, {"model": "res://assets/models/camp/story/story_cup.glb", "size": 1.0}]:
		var table := EndingStage.new()
		root.add_child(table)
		table.row = EndingStage.ROWS["supper"]
		table.lay(gift)
		var place = table.find_child("GiftPlace", true, false)
		_t.check("the gift's place is on the table, %s" % ("empty" if gift.is_empty() else "with the thing in it"),
			place != null and place.position.y == EndingStage.TABLE_TOP and place.get_child_count() == int(not gift.is_empty()))
		table.free()
	for world: Dictionary in Worlds.ROWS:
		var gift: Dictionary = Worlds.boss_of(int(world.id)).get("gift", {})
		_t.check("world %d: what its boss gives has a deed behind it" % int(world.id), Achievements.ROWS.has(String(gift.get("earned", ""))), str(gift))
		_t.check("world %d: only a model puts something in the place" % int(world.id), Worlds.gift_of(int(world.id)).is_empty() == (String(gift.get("model", "")) == ""))


# The last arena loads the ending ahead of time. A file that has moved would be skipped without a
# word, and the ride would stop to load or compile it.
func _last_arena_fetches_what_exists() -> void:
	for owner: String in BakeWarm.ENDING_OWNERS:
		var script: Script = load(owner)
		var gone: Array = (script.call("files") + script.call("shaders")).filter(
			func(path: String) -> bool: return not ResourceLoader.exists(path))
		_t.check("%s: every file it fetches early exists" % owner.get_file(), gone.is_empty(), "missing %s" % [gone])


func _boot(pilot: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	for i in 3:
		await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	for i in _game.flow.classes.size():
		if _game.flow.classes[i].id == pilot:
			_game.flow.choose_class(i)
	for i in 3:
		await process_frame
	_t.eq("fixture pilot", _game.run.class_def.id, pilot)


func _case(label: String, pilot: String, quests: Array, pictures: Array, table: Array) -> void:
	await _boot(pilot)
	for quest in quests:
		_game.events.rescue_completed.emit(quest)
	var seq := Sequence.new()
	_game.screens.add_child(seq)
	seq.start(_game)
	seq.set_process(false)
	for i in 3:
		var picture = seq.worlds[i]
		var world := i + 1
		_t.eq("%s: who stands in world %d" % [label, world], picture.people, _ids(pictures[i]))
		_t.eq("%s: world %d has that many figures" % [label, world],
			picture.find_children("Person_*", "Node3D", true, false).size(), pictures[i].size())
		_faces_the_camera("%s: world %d" % [label, world], picture)
		for prop in PROPS[world]:
			_t.check("%s: world %d shows its %s" % [label, world, prop], picture.find_child(prop, true, false) != null)
	_t.eq("%s: who sits down to supper" % label, seq.supper.people, _ids(table))
	_faces_the_camera("%s: supper" % label, seq.supper)
	_t.check("%s: the Mind came to supper" % label, seq.supper.find_child("MindAtTable", true, false) != null)
	_sits_and_heeds(label, seq)
	# The ball crosses every picture.
	for i in 3:
		seq.advance(i * Sequence.WORLD_SECONDS + 1.0 - seq.elapsed)
		var from: Vector3 = seq.shell.position
		seq.advance(Sequence.WORLD_SECONDS - 2.0)
		_t.check("%s: the ball moves in picture %d" % [label, i + 1], from.distance_to(seq.shell.position) > 4.0,
			"%.1f m" % from.distance_to(seq.shell.position))
	seq.free()
	_game.free()


# A pilot model's face is down its own -Z, so a back turned to the lens points the other way.
func _faces_the_camera(label: String, picture) -> void:
	var turned: Array[String] = []
	for person: Node3D in picture.find_children("Person_*", "Node3D", true, false):
		var toward: Vector3 = picture.camera_to - person.position
		if (-person.basis.z).dot(Vector3(toward.x, 0.0, toward.z).normalized()) < 0.9:
			turned.append(String(person.name))
	_t.check("%s: everyone faces the camera" % label, turned.is_empty(), "turned away %s" % [turned])


# Nobody is left in the cockpit's pose, and each line turns heads to something that is there.
func _sits_and_heeds(label: String, seq) -> void:
	for picture in seq.worlds + [seq.supper]:
		for person: Node3D in picture.find_children("Person_*", "Node3D", true, false):
			_t.check("%s: %s is sitting down" % [label, person.name],
				not person.find_children("SeatedPose", "SkeletonModifier3D", true, false).is_empty())
	for i in 3:
		for subject: String in Worlds.ENDING.log_to[int(Worlds.ROWS[i].id)]:
			_t.check("%s: world %d has the %s its line names" % [label, i + 1, subject],
				subject == "" or seq.worlds[i].find_child(subject, true, false) != null)
	var home = seq.home_pilots(_game)
	for slot in Worlds.ending_close(home).size() + 1:
		var subject := Worlds.ending_close_to(home, slot)
		_t.check("%s: supper has the %s its line names" % [label, subject],
			subject == "" or seq.supper.find_child(subject, true, false) != null)


func _ids(list: Array) -> Array[String]:
	var out: Array[String] = []
	out.assign(list)
	return out


func _record_survives_saving() -> void:
	await _boot("pylon_engineer")
	_game.events.rescue_completed.emit("dig")
	_game.events.rescue_completed.emit("dig")
	_t.eq("a rescue is recorded once", _game.run.freed(), ["dig"])
	_game.run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var doc: Dictionary = JSON.parse_string(JSON.stringify(_game.run.to_entrance_doc()))
	_t.check("the record loads back from a save", _game.run.from_entrance_doc(doc))
	_t.eq("and names the same people", _game.run.freed(), ["dig"])
	doc.erase("freed")
	_t.check("a save from before the record still loads", _game.run.from_entrance_doc(doc))
	_t.eq("and has freed nobody", _game.run.freed(), [])
	_game.free()
