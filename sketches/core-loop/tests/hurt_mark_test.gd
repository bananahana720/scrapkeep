extends SceneTree

const HurtMark := preload("res://src/ui/hurt_mark.gd")
const T := preload("res://tests/support/t.gd")

# What hurt you, from where: the red arc round the ball (ui/hurt_mark.gd). The camera looks
# along -Z, so +Z is behind the ball.
# PLANT --plant-turned -> [a blow from behind stands under the ball]
# PLANT --plant-one-size -> [a quarter of a hit is short and thin]
# PLANT --plant-bare -> [the picture stands clear of the ball]: the mark hears nothing of the ball's armour
# PLANT --plant-nobody -> [a machine ahead in plain sight is marked too]: the blow names nobody
# PLANT --plant-reborn -> [the next machine in that body is not marked]: a body does not say which life it is
# PLANT --plant-thin -> [on red ground a dark edge parts the arc from it]
# PLANT --plant-bare-arc -> [the arc is drawn with that edge]: the edge is left out of the drawing
# PLANT --plant-unwarned -> [a warning from the same side takes the mark away]
# PLANT --plant-stays -> [its next warning takes the mark away]

const VIEW := Vector2i(1600, 900)
const BEHIND := Vector3(0.0, 1.0, 9.0)
const RIGHT := Vector3(9.0, 1.0, 0.0)
const AHEAD := Vector3(0.0, 1.0, -9.0)
const STEP := 0.05


class Bus extends RefCounted:
	signal player_blow(blow: Dictionary)
	signal stage_entered(stage: int, retry: bool)


class Flow extends RefCounted:
	var playing := true

	func in_play() -> bool:
		return playing


class Ball extends RefCounted:
	func shown_position() -> Vector3:
		return Vector3(0.0, 1.0, 0.0)


class Eye extends RefCounted:
	var cam: Camera3D


# A run at the first stage, where an ordinary hit costs 10.
class Run extends RefCounted:
	var stage := 1
	var last := false

	func took_last_health() -> bool:
		return last or "--plant-one-size" in OS.get_cmdline_user_args()


class Build extends RefCounted:
	var reach := 1.0

	func shell_reach() -> float:
		return 1.0 if "--plant-bare" in OS.get_cmdline_user_args() else reach


class Machine extends Node3D:
	var radius := 1.0
	var winds := false
	var dead := false
	var lives := 0

	func is_dead() -> bool:
		return dead

	func life() -> int:
		return 0 if "--plant-reborn" in OS.get_cmdline_user_args() else lives

	func winding_up() -> bool:
		return winds


# Notes what it draws.
class Drawn extends "res://src/ui/hurt_mark.gd":
	var arcs: Array = []

	func _arc(centre: Vector2, radius: float, a: float, b: float, width: float, color: Color) -> void:
		if "--plant-bare-arc" in OS.get_cmdline_user_args() and color.get_luminance() < 0.1:
			return
		arcs.append([width, color])
		super(centre, radius, a, b, width, color)


class World extends RefCounted:
	var run := Run.new()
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
	var mark := Drawn.new()
	view.add_child(mark)
	mark.setup(world)
	mark.size = Vector2(VIEW)
	_sides(world, mark)
	_one_at_a_time(world, mark)
	_by_cost(world, mark)
	_clear_of_the_ball(world, mark)
	_who(world, mark)
	_warned(world, mark)
	await _draws_the_edge(world, mark)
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
	_t.check("the last blow is the one that shows", mark.id == "chaser" and mark.shape().way.y > 0.95, mark.id)
	mark.clear()
	_emit(world, "lobber", RIGHT, 17.0, 0.0, true, null, 7)
	_emit(world, "chaser", BEHIND, 8.0, 0.0, false, null, 7)
	_t.check("of two within one step the dearer one", mark.id == "lobber" and mark.shape().way.x > 0.95, mark.id)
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


# A little blow's mark is shorter, thinner and sooner gone than a lot; one that took no health has none.
func _by_cost(world: World, mark) -> void:
	# [health it took, whether it took the last, whether it is a little one, what it is]
	for row in [[10.0, false, false, "a full hit"], [30.0, false, false, "three hits' worth"],
			[4.6, false, false, "0.46 of a hit"], [4.4, false, true, "0.44 of a hit"],
			[2.5, false, true, "a quarter of a hit"], [0.2, false, true, "a scratch"],
			[2.0, true, false, "one that took the last health"]]:
		mark.clear()
		world.run.last = row[1]
		_emit(world, "chaser", BEHIND, row[0])
		world.run.last = false
		var little: bool = row[2]
		var at: Dictionary = mark.shape()
		var length: float = at.get("half", 0.0) / HurtMark.HALF.x
		var thick: float = at.get("stroke", 0.0) / HurtMark.STROKE
		var stood := _time_left(mark) / HurtMark.SECONDS
		_t.check("%s is %s" % [row[3], "short and thin" if little else "full"],
			is_equal_approx(length, HurtMark.LITTLE_LENGTH if little else 1.0)
				and is_equal_approx(thick, HurtMark.LITTLE_THICKNESS if little else 1.0), "length %.2f, thickness %.2f" % [length, thick])
		_t.check("%s stays %s" % [row[3], "a shorter time" if little else "the full time"],
			absf(stood - (HurtMark.LITTLE_SECONDS if little else 1.0)) <= STEP * 1.5 / HurtMark.SECONDS, "%.2f" % stood)
	mark.clear()
	_emit(world, "chaser", BEHIND, 0.0, 5.0)
	_t.check("a blow the armour paid alone leaves no red", not mark.shown())
	_emit(world, "chaser", BEHIND, 0.0)
	_t.check("nor does one turned away", not mark.shown())
	_emit(world, "chaser", BEHIND, 2.5)
	_emit(world, "lobber", RIGHT, 10.0)
	_t.check("after a little one a lot takes over at its own size", mark.id == "lobber" and is_equal_approx(mark.shape().half, HurtMark.HALF.x))
	_emit(world, "lobber", RIGHT, 2.5)
	_t.check("a little one from the same machine does not shrink it", is_equal_approx(mark.shape().half, HurtMark.HALF.x))
	mark.clear()


# Who did it: splinters fly off a machine in the picture, the face of one outside of it stands at the edge.
func _who(world: World, mark) -> void:
	var cam: Camera3D = world.camera.cam
	var view := Rect2(Vector2.ZERO, Vector2(VIEW))
	var machine := Machine.new()
	mark.get_parent().add_child(machine)
	machine.global_position = AHEAD
	_strike(world, machine)
	var at: Dictionary = mark.splinters()
	_t.check("a machine ahead in plain sight is marked too", mark.shown() and not at.is_empty())
	_t.check("the splinters stand round it", not at.is_empty() and at.centre.distance_to(cam.unproject_position(AHEAD + Vector3.UP * 0.5)) < 1.0, str(at))
	_t.check("and its face covers nothing", not mark.rect().has_area())
	var ring: Dictionary = mark.shape()
	_t.check("the keys can tell where the arc is", mark.arc_rect().has_point(ring.centre + ring.way * ring.radius), str(mark.arc_rect()))
	var first: float = at.get("reach", 0.0)
	machine.global_position = AHEAD + Vector3(4.0, 0.0, 12.0)
	at = mark.splinters()
	_t.check("they go with it", not at.is_empty() and at.centre.distance_to(cam.unproject_position(machine.global_position + Vector3.UP * 0.5)) < 1.0 and at.reach > first, str(at))
	for i in ceili(HurtMark.SPLINTERS_S / STEP):
		mark._process(STEP)
	_t.check("they are gone after 0.7 seconds, the arc stays a little longer", mark.splinters().is_empty() and mark.shown())
	mark.clear()

	var on_ball := []
	var off_screen := []
	var wrong_way := []
	var ball := cam.unproject_position(world.player.shown_position())
	for degrees in range(0, 360, 5):
		machine.global_position = Vector3.BACK.rotated(Vector3.UP, deg_to_rad(degrees)) * 30.0
		_strike(world, machine)
		if mark.faces() == null:
			mark.clear()
			continue
		var face: Rect2 = mark.rect()
		if not view.encloses(face):
			off_screen.append(degrees)
		if face.get_center().distance_to(ball) < mark.shape().radius:
			on_ball.append(degrees)
		var side := machine.global_position.x
		if absf(side) > 12.0 and signf(face.get_center().x - ball.x) != signf(side):
			wrong_way.append(degrees)
		mark.clear()
	_t.eq("the face at the edge is whole on the screen", off_screen, [])
	_t.eq("it never lies on the ball or its arc", on_ball, [])
	_t.eq("it stands on the machine's side", wrong_way, [])
	machine.global_position = BEHIND * 3.0
	_strike(world, machine)
	_on_red(world, mark, machine)
	_strike(world, machine)
	_t.check("a machine behind the ball has its face at the edge and no splinters", mark.faces() == machine and mark.rect().has_area() and mark.splinters().is_empty())

	# Out of the picture and only just back in: the face does not flicker there.
	var changes := 0
	var was: bool = mark.faces() != null
	var edge := cam.project_position(Vector2(VIEW.x - 10.0, VIEW.y * 0.5), 20.0) - Vector3.UP * 0.5
	for i in 20:
		machine.global_position = edge + cam.global_basis.x * (0.4 if i % 2 == 0 else -0.05)
		var now: bool = mark.faces() != null
		changes += int(now != was)
		was = now
	_t.check("at the border the face stays put", changes == 0 and was, "%d changes" % changes)
	mark.clear()

	machine.global_position = AHEAD
	machine.winds = true
	_strike(world, machine)
	mark._process(STEP)
	_t.check("the end of the blow itself leaves the mark up", mark.shown())
	machine.winds = false
	mark._process(STEP)
	machine.winds = "--plant-stays" not in OS.get_cmdline_user_args()
	mark._process(STEP)
	_t.check("its next warning takes the mark away", not mark.shown() and mark.splinters().is_empty())
	machine.winds = false
	_strike(world, machine)
	_emit(world, "pocket_veil", Vector3.INF, 0.3)
	_t.check("what wears the ball down bit by bit hides no machine", mark.striker() == machine)
	mark.clear()

	# The dead of a crowd come back as another machine in the same body.
	machine.global_position = BEHIND * 3.0
	_strike(world, machine)
	machine.lives += 1
	mark._process(STEP)
	_t.check("the next machine in that body is not marked", mark.shown() and mark.striker() == null and mark.faces() == null)
	_strike(world, machine)
	_t.check("until it hits as well", mark.faces() == machine)
	mark.clear()
	machine.global_position = AHEAD
	_strike(world, machine)
	machine.dead = true
	mark._process(STEP)
	_t.check("a machine that dies of its own blow leaves the arc and no face", mark.shown() and mark.shape().way.y < -0.95 and mark.splinters().is_empty() and not mark.rect().has_area())
	mark.clear()
	_strike(world, machine)
	_t.check("also when it was dead before the blow was told", mark.shown() and not mark.rect().has_area())
	machine.dead = false
	mark.clear()
	_strike(world, machine)
	world.events.stage_entered.emit(2, false)
	_t.check("the next park starts without it", not mark.shown())
	_strike(world, machine)
	machine.free()
	mark._process(STEP)
	_t.check("nor does one that is freed", mark.shown() and not mark.rect().has_area())
	_t.check("a machine that is gone leaves nothing round it", mark.splinters().is_empty() and mark.faces() == null)
	mark.clear()


# What comes is before what was. From another side both stand.
func _warned(world: World, mark) -> void:
	var sides: Array = []
	if "--plant-unwarned" not in OS.get_cmdline_user_args():
		mark.warned_from = func() -> Array: return sides
	for source: String in ["flood", "chaser"]:
		mark.clear()
		sides.clear()
		_hit(world, source, RIGHT)
		mark._process(STEP * 3.0)
		sides.append(Vector2.LEFT)
		mark._process(STEP)
		_t.check("a warning from the other side leaves the mark up: %s" % source, _time_left(mark) > HurtMark.OUT_S * 2.0)
		_hit(world, source, RIGHT)
		mark._process(STEP * 3.0)
		sides.append(Vector2.RIGHT)
		mark._process(STEP)
		_t.check("a warning from the same side takes the mark away: %s" % source, _time_left(mark) <= HurtMark.OUT_S + STEP)
	mark.warned_from = Callable()
	mark.clear()


# The numbers can be right and the drawing still leave the edge out.
func _draws_the_edge(world: World, mark: Drawn) -> void:
	_hit(world, "chaser", BEHIND)
	mark._process(0.2)
	mark.arcs.clear()
	mark.queue_redraw()
	for i in 3:
		await process_frame
	# Two halves, first the edge of both, then the red.
	var last := mark.arcs.slice(-4)
	var right := last.size() == 4
	for i in last.size():
		var dark: bool = last[i][1].get_luminance() < 0.1 and last[i][1].a > 0.8
		right = right and dark == (i < 2) and (not dark or last[i][0] >= last[-1][0] + 7.0)
	_t.check("the arc is drawn with that edge", right, str(last))
	mark.clear()


# In red water the view away from the machine has the arc alone, red on red. The dark edge has to part them: wide enough to be
# seen on both sides, as dark as the splinters' own, and as wide for a little blow.
func _on_red(world: World, mark, machine: Machine) -> void:
	var red := Color("8e1f16")
	for cost: float in [0.3, 10.0]:
		mark.clear()
		_emit(world, "chaser", RIGHT, cost, 0.0, false, machine)
		var at: Dictionary = mark.shape()
		var rim: float = 1.0 if "--plant-thin" in OS.get_cmdline_user_args() else at.rim
		var edge := red.lerp(HurtMark.RIM_INK, HurtMark.RIM_INK.a)
		_t.check("on red ground a dark edge parts the arc from it: %s" % ("a little blow" if cost < 1.0 else "a full one"),
			rim >= 3.5 and edge.get_luminance() < red.get_luminance() * 0.4, "%.1f px, %.3f on %.3f" % [rim, edge.get_luminance(), red.get_luminance()])
	mark.clear()


# The blow says the ball was pushed from the right, wherever the machine stands.
func _strike(world: World, machine: Machine) -> void:
	_emit(world, "chaser", RIGHT, 10.0, 0.0, false, null if "--plant-nobody" in OS.get_cmdline_user_args() else machine)


func _emit(world: World, source: String, side: Vector3, hull: float, armoured := 0.0, marked := false, by: Node3D = null, frame := -1) -> void:
	world.events.player_blow.emit({"amount": 10.0, "lost": hull + armoured, "hull": hull, "armoured": armoured,
		"source": source, "from": side, "side": side, "by": by, "marked": marked, "frame": frame})


func _time_left(mark) -> float:
	var out := 0.0
	while mark.shown() and out < 5.0:
		mark._process(STEP)
		out += STEP
	return out


func _hit(world: World, source: String, side: Vector3, lost := 5.0, marked := false) -> void:
	if "--plant-turned" in OS.get_cmdline_user_args() and side.is_finite():
		side.z = -side.z
	# Raised past the start of a lot, so these blows differ only in what they took.
	_emit(world, source, side, lost + 5.0 if lost > 0.0 else 0.0, 0.0, marked)
