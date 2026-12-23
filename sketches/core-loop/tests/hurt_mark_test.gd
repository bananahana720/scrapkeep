extends SceneTree

const HurtMark := preload("res://src/ui/hurt_mark.gd")
const T := preload("res://tests/support/t.gd")

# What hurt you, from where: the red arc round the ball (ui/hurt_mark.gd). The camera looks
# along -Z, so +Z is behind the ball.
# PLANT --plant-turned -> [a blow from behind stands under the ball]

const VIEW := Vector2i(1600, 900)
const BEHIND := Vector3(0.0, 1.0, 9.0)
const RIGHT := Vector3(9.0, 1.0, 0.0)
const AHEAD := Vector3(0.0, 1.0, -9.0)
const STEP := 0.05


class Bus extends RefCounted:
	signal player_blow(blow: Dictionary)


class Flow extends RefCounted:
	var playing := true

	func in_play() -> bool:
		return playing


class Ball extends RefCounted:
	func shown_position() -> Vector3:
		return Vector3(0.0, 1.0, 0.0)


class Eye extends RefCounted:
	var cam: Camera3D


class World extends RefCounted:
	var events := Bus.new()
	var flow := Flow.new()
	var player := Ball.new()
	var camera := Eye.new()


var _t := T.new("hurt_mark_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = VIEW
	root.add_child(view)
	var world := World.new()
	world.camera.cam = Camera3D.new()
	# Read in the frame it is placed, so it may not be smoothed between ticks.
	world.camera.cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.add_child(world.camera.cam)
	world.camera.cam.look_at_from_position(Vector3(0.0, 5.0, 9.5), Vector3(0.0, 1.5, -2.0))
	var mark = HurtMark.new()
	view.add_child(mark)
	mark.setup(world)
	mark.size = Vector2(VIEW)
	_sides(world, mark)
	_one_at_a_time(world, mark)
	view.free()
	quit(_t.verdict())


func _sides(world: World, mark) -> void:
	_t.check("a ball nobody hit wears nothing", not mark.shown() and mark.shape().is_empty())
	_hit(world, "chaser", BEHIND)
	var at: Dictionary = mark.shape()
	_t.check("a blow from behind stands under the ball", mark.shown() and at.way.y > 0.95, str(at))
	_t.check("the picture is whole on the screen", mark.rect().has_area() and Rect2(Vector2.ZERO, Vector2(VIEW)).encloses(mark.rect()), str(mark.rect()))
	mark.clear()
	_hit(world, "chaser", RIGHT)
	_t.check("a blow from the right stands on the right", mark.shape().way.x > 0.95, str(mark.shape()))
	mark.clear()
	_hit(world, "chaser", AHEAD)
	_t.check("what hits from ahead in plain sight needs no mark", not mark.shown())
	mark.in_sight = func(_cam, _place) -> bool: return false
	_hit(world, "chaser", AHEAD)
	_t.check("from ahead but behind a wall it does", mark.shown() and mark.shape().way.y < -0.95)
	mark.clear()
	mark.in_sight = Callable()
	_hit(world, "flood", Vector3.INF)
	_t.check("what has no side closes the ring", is_equal_approx(mark.shape().half, PI) and mark.id == "flood", str(mark.shape()))
	mark.clear()
	_hit(world, "chaser", BEHIND, 0.0)
	_t.check("a blow that cost nothing leaves no mark", not mark.shown())
	world.flow.playing = false
	_hit(world, "chaser", BEHIND)
	_t.check("outside play nothing is marked", not mark.shown())
	world.flow.playing = true


func _one_at_a_time(world: World, mark) -> void:
	_hit(world, "lobber", RIGHT, 12.0, true)
	var heavy: Dictionary = mark.shape()
	_hit(world, "chaser", BEHIND, 3.0)
	_t.check("a lighter blow does not push a heavier one away", mark.id == "lobber" and mark.shape().way.x > 0.95, mark.id)
	_hit(world, "miniboss", BEHIND, 20.0)
	_t.check("a heavier one does", mark.id == "miniboss" and mark.shape().way.y > 0.95, mark.id)
	mark.clear()
	_hit(world, "lobber", RIGHT, 3.0)
	_t.check("a big hit is wider and its picture larger", heavy.half > mark.shape().half and heavy.picture > mark.shape().picture)
	var stood := _time_left(mark)
	_t.check("it goes after 1.2 seconds", absf(stood - HurtMark.SECONDS) <= STEP * 1.5, "%.2f s" % stood)
	_hit(world, "lobber", RIGHT, 3.0)
	for i in 12:
		mark._process(STEP)
	_hit(world, "lobber", RIGHT, 3.0)
	stood = _time_left(mark)
	_t.check("the same machine hitting on keeps its mark up", stood > HurtMark.SECONDS - HurtMark.IN_S - STEP * 1.5, "%.2f s" % stood)
	_hit(world, "chaser", BEHIND, 1.0)
	_t.check("the next light blow after it gets its own", mark.id == "chaser" and mark.shown(), mark.id)
	mark.clear()


func _time_left(mark) -> float:
	var out := 0.0
	while mark.shown() and out < 5.0:
		mark._process(STEP)
		out += STEP
	return out


func _hit(world: World, source: String, side: Vector3, lost := 5.0, marked := false) -> void:
	if "--plant-turned" in OS.get_cmdline_user_args() and side.is_finite():
		side.z = -side.z
	world.events.player_blow.emit({"amount": 5.0, "lost": lost, "source": source, "from": side, "side": side, "by": null, "marked": marked})
