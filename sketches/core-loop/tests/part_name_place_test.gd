# smoke: fixed-fps=60
# PLANT --plant-before-camera -> [in a hard turn it stands over the ball as this picture shows it]
# PLANT --plant-now-and-then -> [in a hard turn it stands over the ball as this picture shows it]
extends SceneTree

# The name at the ball: the camera swings hard, a crowd is there, and in every drawn frame the name stands over the
# ball as that same frame shows it and wholly inside the picture. It never touches the aim ring and never hops over it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PartName := preload("res://src/ui/part_name.gd")
const RackWords := preload("res://src/ui/rack_words.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const PART := "re_rack"
const SWING := 1.1
const OFF_PX := 2.0
const STEP_PX := 2.0
# After the camera has settled, before anything that hangs on it.
const LENS_DONE := 110
const LAST := 2000

var _t := T.new("part_name_place_test")
var _game: Game


class Swing:
	extends Node
	var cam: Camera3D
	var phase := 0.0

	func _init() -> void:
		process_priority = LENS_DONE

	func _process(_delta: float) -> void:
		phase += 0.35
		cam.global_rotate(Vector3.UP, sin(phase) * SWING)


class Judge:
	extends Node
	var label: PartName
	var cam: Camera3D
	var ball: Callable
	var frames := 0
	var worst := 0.0
	var outside := 0
	var on_ring := 0
	var held := 0

	func _init() -> void:
		process_priority = LAST

	func _process(_delta: float) -> void:
		var top: Vector3 = ball.call()
		if not label.visible or not label.speaks() or cam.is_position_behind(top):
			return
		frames += 1
		var box := label.rect()
		var room := Rect2(Vector2.ZERO, label.size)
		outside += int(not room.encloses(box))
		on_ring += int(box.intersects(label.avoid))
		var want := cam.unproject_position(top).x
		var most := label.size.x - PartName.EDGE - box.size.x * 0.5
		var least := PartName.EDGE + box.size.x * 0.5
		held += int(want < least or want > most)
		worst = maxf(worst, absf(box.get_center().x - clampf(want, least, most)))


func _initialize() -> void:
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded")
func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 60:
		await process_frame
	var label: PartName = _game.hud.part_name
	await _turned(label)
	_swept(label)
	quit(_t.verdict())


func _turned(label: PartName) -> void:
	var swing := Swing.new()
	swing.cam = _game.camera.cam
	var judge := Judge.new()
	judge.label = label
	judge.cam = _game.camera.cam
	judge.ball = func() -> Vector3: return _game.player.shown_position() + _game.camera.cam.global_basis.y * Tuning.RADIUS
	if T.plant_active("--plant-before-camera"):
		label.process_priority = -1
	if T.plant_active("--plant-now-and-then"):
		var seat := label.place
		label.place = func() -> void:
			if Engine.get_process_frames() % 6 == 0:
				seat.call()
	root.add_child(swing)
	root.add_child(judge)
	label.show_bought(RackWords.of({"id": PART}), PartName.UNREAD_SECONDS)
	while label.left > 0.0:
		await process_frame
	_t.check("it was up long enough to judge, also with the ball at the rim", judge.frames > 60 and judge.held > 5, "%d frames, %d at the rim" % [judge.frames, judge.held])
	_t.check("in a hard turn it stands over the ball as this picture shows it", judge.worst <= OFF_PX, "%.0f px off at worst" % judge.worst)
	_t.eq("in a hard turn it never leaves the picture", judge.outside, 0)
	_t.eq("in a hard turn it never lies on the aim ring", judge.on_ring, 0)
	swing.queue_free()
	judge.queue_free()


# The ball crosses the whole picture, downwards and then low and sideways, two pixels at a time: the name may not jump.
func _swept(label: PartName) -> void:
	label.show_bought(RackWords.of({"id": PART}), PartName.UNREAD_SECONDS)
	label.left = 1.0
	var down := _most(label, Vector2(label.size.x * 0.5, 0.0), Vector2(label.size.x * 0.5, label.size.y))
	_t.check("the name never hops over the aim ring", down <= STEP_PX + 1.0, "%.0f px in one step" % down)
	var low := label.size.y * 0.8
	var across := _most(label, Vector2(0.0, low), Vector2(label.size.x, low))
	_t.check("nor when the ball rolls in under it from the side", across <= STEP_PX * 3.0 + 1.0, "%.0f px in one step" % across)
	label.clear()


func _most(label: PartName, from: Vector2, to: Vector2) -> float:
	var most := 0.0
	var before := NAN
	for i in roundi(from.distance_to(to) / STEP_PX) + 1:
		label.follow(from.move_toward(to, i * STEP_PX))
		var now := label.rect().position.y
		if not is_nan(before):
			most = maxf(most, absf(now - before))
		before = now
	return most
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "return_value_discarded")
