extends SceneTree

const HurtMark := preload("res://src/ui/hurt_mark.gd")
const T := preload("res://tests/support/t.gd")

# What hurt you, from where: the red arc round the ball (ui/hurt_mark.gd). The camera looks
# along -Z, so +Z is behind the ball.
# PLANT --plant-turned -> [a blow from behind stands under the ball]
# PLANT --plant-bare -> [the picture stands clear of the ball]: the mark hears nothing of the ball's armour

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


class Build extends RefCounted:
	var reach := 1.0

	func shell_reach() -> float:
		return 1.0 if "--plant-bare" in OS.get_cmdline_user_args() else reach


class World extends RefCounted:
	var build := Build.new()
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
	_clear_of_the_ball(world, mark)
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


# From every side, bare or grown with armour, near the lens or far: the picture is whole on the screen and
# never on the ball. As the blow's side goes round the ball it slides along, and springs once at most.
func _clear_of_the_ball(world: World, mark) -> void:
	var cam: Camera3D = world.camera.cam
	var stood := cam.global_transform
	var ball := world.player.shown_position()
	mark.in_sight = func(_cam, _place) -> bool: return false
	# The last one looks uphill: the ball stands so low that under it there is no room for the picture.
	for pose: Array in [[Vector3(0.0, 5.0, 9.5), 1.5], [Vector3(0.0, 3.6, 7.0), 1.5], [Vector3(0.0, 3.6, 7.0), 4.0]]:
		var eye: Vector3 = pose[0]
		cam.look_at_from_position(eye, Vector3(0.0, pose[1], -2.0))
		for reach: float in [1.0, 1.4, 1.6]:
			world.build.reach = reach
			for heavy: bool in [false, true]:
				var on_ball := []
				var off_screen := []
				var springs := 0
				var last := Vector2.INF
				mark.clear()
				for degrees in range(0, 360, 2):
					var side := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(degrees)) * 9.0 + ball
					_hit(world, "chaser", side, 5.0, heavy)
					var at: Dictionary = mark.shape()
					var middle: Vector2 = mark.rect().get_center()
					var ball_px: float = at.centre.distance_to(cam.unproject_position(ball + cam.global_basis.x * maxf(reach, 1.32)))
					if middle.distance_to(at.centre) < ball_px + at.disc:
						on_ball.append(degrees)
					if not Rect2(Vector2.ZERO, Vector2(VIEW)).encloses(mark.rect()):
						off_screen.append(degrees)
					springs += int(last.is_finite() and middle.distance_to(last) > 40.0)
					last = middle
				var what := "%.1f m away%s, armour to %.1f m, %s" % [eye.distance_to(ball), " uphill" if pose[1] > 2.0 else "", reach, "heavy" if heavy else "light"]
				_t.eq("the picture stands clear of the ball: %s" % what, on_ball, [])
				_t.eq("and is whole on the screen: %s" % what, off_screen, [])
				_t.check("and springs once at most: %s" % what, springs <= 1, "%d times" % springs)
	# Straight from behind, a little to either side in turn.
	var ways := {}
	var least := INF
	for i in 20:
		_hit(world, "chaser", ball + Vector3(0.4 if i % 2 == 0 else -0.4, 0.0, 9.0), 5.0, true)
		ways[mark.rect().get_center().x > VIEW.x * 0.5] = true
		var at: Dictionary = mark.shape()
		least = minf(least, absf(at.way.angle_to(at.seat)))
	_t.check("from straight behind, with no room under the ball, the picture goes round it", least > 0.1, "%.2f" % least)
	_t.eq("and keeps to one side", ways.size(), 1)
	cam.global_transform = stood
	mark.in_sight = Callable()
	mark.clear()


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
