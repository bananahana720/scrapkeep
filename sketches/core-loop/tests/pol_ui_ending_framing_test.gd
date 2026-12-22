extends SceneTree

# Rule (src/presentation/ending_stage.gd rows): in every picture, from first frame to last, the ball,
# its companion and the thing the picture is of stay between the title and the words on a lens of 48
# degrees or less, the camera stays off the ground, the ball and whoever is freed stand about a
# quarter of the picture high, and at supper nobody sits under the credits.

const Game := preload("res://src/game.gd")
const Sequence := preload("res://src/ui/ending_sequence.gd")
const T := preload("res://tests/support/t.gd")

const SIZE := Vector2i(1600, 900)
# The title ends above TOP; the words begin below BOTTOM.
const TOP := 95.0
const BOTTOM := 725.0
# What a seated pilot and the ball measure at least, of 900 lines.
const PERSON_PIXELS := 180.0
const BALL_PIXELS := 180.0
const FIGURE_HIGH := 2.6

var _t := T.new("pol_ui_ending_framing_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = SIZE
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	for quest in ["rivet", "dig", "isles"]:
		game.events.rescue_completed.emit(quest)
	var seq := Sequence.new()
	game.screens.add_child(seq)
	seq.start(game)
	seq.set_process(false)
	_check_pictures(seq)
	_check_supper(seq, 4)
	seq.free()
	game.run.extra[game.run.FREED_KEY] = []
	var alone := Sequence.new()
	game.screens.add_child(alone)
	alone.start(game)
	alone.set_process(false)
	_check_supper(alone, 1)
	alone.free()
	game.free()
	quit(_t.verdict())


func _inside(cam: Camera3D, at: Vector3, left: float) -> bool:
	var pixel := cam.unproject_position(at)
	return not cam.is_position_behind(at) and pixel.x > left and pixel.x < SIZE.x - 60.0 \
		and pixel.y > TOP and pixel.y < BOTTOM


func _check_pictures(seq: Control) -> void:
	for slot in 3:
		for local in [1.0, 2.5, 6.0, 11.0]:
			seq.advance(slot * Sequence.WORLD_SECONDS + local - seq.elapsed)
			var cam: Camera3D = seq.camera
			var picture = seq.worlds[seq.world_index]
			var label := "world %d at %.1f s" % [seq.world_index + 1, local]
			_t.check(label + ": lens of 48 degrees or less", cam.fov <= 48.0, str(cam.fov))
			_t.check(label + ": camera off the ground", cam.position.y > 1.5, str(cam.position))
			var at: Vector3 = seq.shell.global_position
			var diameter := cam.unproject_position(at + Vector3.UP).distance_to(cam.unproject_position(at - Vector3.UP))
			_t.check(label + ": the ball is about a quarter of the picture", diameter >= BALL_PIXELS, str(diameter))
			for person: Node3D in picture.find_children("Person_*", "Node3D", true, false):
				var foot := cam.unproject_position(person.global_position)
				var tall := foot.y - cam.unproject_position(person.global_position + Vector3.UP * FIGURE_HIGH).y
				_t.check(label + ": %s is about a quarter of the picture" % person.name, tall >= PERSON_PIXELS, str(tall))
				_t.check(label + ": %s stands clear of the words" % person.name, _inside(cam, person.global_position + Vector3.UP, 60.0) and foot.y < BOTTOM, str(foot))
			for target in [at, seq.companion.global_position, picture.row["subject"]]:
				_t.check(label + ": ball, companion and subject are clear of the bars", _inside(cam, target, 60.0),
					"%s at %s" % [target, cam.unproject_position(target)])


func _check_supper(seq: Control, seated: int) -> void:
	var credits_right := SIZE.x * Sequence.CREDITS_WIDTH
	for local in [1.0, 4.0, 12.0, 23.0]:
		seq.advance(Sequence.WORLD_SECONDS * 3.0 + local - seq.elapsed)
		var label := "supper at %.1f s" % local
		var left := credits_right if seq.phase == "credits" else 60.0
		var people: Array = seq.supper.find_children("Person_*", "Node3D", true, false)
		_t.eq(label + ": everyone who got home is there", people.size(), seated)
		var mind: Node3D = seq.supper.find_child("MindAtTable", true, false)
		# The arm comes in from off the frame; its far end, over the empty place, must not.
		var ladle: Vector3 = (mind.get_child(0) as Node3D).global_position
		for part: Node3D in mind.get_children():
			if part.global_position.x > ladle.x:
				ladle = part.global_position
		_t.check(label + ": the Mind's ladle is in the picture", _inside(seq.camera, ladle, left), str(seq.camera.unproject_position(ladle)))
		for person in people:
			var head: Vector3 = person.global_position + Vector3.UP * 1.6
			_t.check(label + ": %s is beside the credits, not under them" % person.name, _inside(seq.camera, head, left),
				str(seq.camera.unproject_position(head)))
		if local >= 4.0:
			_t.check(label + ": the ball has rolled up in view", _inside(seq.camera, seq.shell.global_position, left),
				str(seq.camera.unproject_position(seq.shell.global_position)))
