extends SceneTree

@warning_ignore_start("return_value_discarded", "unsafe_method_access")

# Rule: rock that opens before the ball lets the player see what is behind it, so what stands behind rock is left out
# (Viewport.use_occlusion_culling) only while the rock is whole. It ends in the same picture in which the ground, a rib or a
# wall opens or the lens loses the ball, comes back after COVER_RESTS_S of whole rock and not before, at 60, 90 and 120 Hz, and is off outside
# a stage, under another camera and once the presentation is gone.
# The presentation and the camera's look for the ball are the game's own. What the camera finds in the rock is given.
# guards: src/presentation/presentation.gd _process _leave_out_behind_rock _exit_tree
# guards: src/movement/chase_camera.gd sees_ball

const T := preload("res://tests/support/t.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const RATES := [60, 90, 120]
const ASIDE := Vector3(50.0, 0.0, 0.0)


class Lens extends Chase:
	var ground := 0.0
	var rib := 0.0
	var wall := -INF

	func passes_ground() -> float:
		return ground

	func passes_rib() -> float:
		return rib

	func stay_in_channel() -> void:
		pass

	func frame_pod(_floor_at := Callable(), cut_rock := Callable(), _previous := Vector3.INF) -> void:
		cut_rock.call(cam.global_position, target.shown_position(), wall)


class Ball:
	func shown_position() -> Vector3:
		return Vector3.ZERO


class Flow:
	var play := true
	var stage := true

	func in_play() -> bool:
		return play

	func roams() -> bool:
		return false

	func in_stage() -> bool:
		return stage


class Land:
	func floor_height(_x: float, _z: float) -> float:
		return -1.0


var t := T.new("rock_cover_switch_test")
var lens := Lens.new()
var flow := Flow.new()
var rock := StaticBody3D.new()
var shown := Presentation.new()
# Seconds a picture lasts, one of RATES.
var step := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ball := Ball.new()
	root.add_child(lens)
	lens.setup(ball, Tuning.new())
	lens.set_process(false)
	lens.set_physics_process(false)
	lens.cam.global_position = Vector3(0.0, 2.0, 8.0)
	lens.cam.make_current()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	rock.add_child(shape)
	root.add_child(rock)
	await _put_rock(ASIDE)
	shown.ctx = {"camera": lens, "flow": flow, "player": ball, "terrain": Land.new()}
	root.add_child(shown)
	shown.set_process(false)
	shown.set_physics_process(false)
	# _process is called by hand, so each call is one picture.
	for rate: int in RATES:
		step = 1.0 / rate
		_opens("the ground at %d Hz" % rate, func(on: bool) -> void: lens.ground = 0.01 if on else 0.0)
		_opens("a rib at %d Hz" % rate, func(on: bool) -> void: lens.rib = 0.01 if on else 0.0)
		_opens("a wall at %d Hz" % rate, func(on: bool) -> void: lens.wall = -0.25 if on else -INF)
	_opens("play outside a stage", func(on: bool) -> void: flow.stage = not on)
	_opens("the end of play", func(on: bool) -> void: flow.play = not on)
	var other := Camera3D.new()
	root.add_child(other)
	_opens("another camera", func(on: bool) -> void: (other if on else lens.cam).make_current())
	_rest()
	await _put_rock(Vector3(0.0, 1.0, 4.0))
	_picture()
	t.check("rock between the lens and the ball ends the hiding in the same picture", not root.use_occlusion_culling)
	await _put_rock(ASIDE)
	_rest()
	t.check("the hiding is on before the presentation goes", root.use_occlusion_culling)
	root.remove_child(shown)
	t.check("without the presentation nothing is hidden", not root.use_occlusion_culling)
	for node: Node in [shown, lens, rock, other]:
		node.free()
	quit(t.verdict())


func _opens(what: String, turn: Callable) -> void:
	_rest()
	var before := root.use_occlusion_culling
	turn.call(true)
	_picture()
	t.check("%s ends the hiding in the same picture" % what, before and not root.use_occlusion_culling, "on before: %s" % before)
	# It stays open for longer than the rest, then closes.
	_rest()
	var during := root.use_occlusion_culling
	turn.call(false)
	var pictures := 0
	while not root.use_occlusion_culling and pictures < 1000:
		_picture()
		pictures += 1
	t.check("%s: it comes back once the rock was whole for %.1f s" % [what, Presentation.COVER_RESTS_S],
		not during and absf(pictures * step - Presentation.COVER_RESTS_S) < step * 1.5, "%.3f s" % (pictures * step))


func _picture() -> void:
	shown._process(step)


# Longer than the hiding needs to come back.
func _rest() -> void:
	for i in ceili(Presentation.COVER_RESTS_S / step) + 3:
		_picture()


func _put_rock(at: Vector3) -> void:
	rock.position = at
	await physics_frame
	await physics_frame
