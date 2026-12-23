extends SceneTree

const HurtMark := preload("res://src/ui/hurt_mark.gd")
const T := preload("res://tests/support/t.gd")

# What hurt you, from where: the red arc round the ball (ui/hurt_mark.gd). The camera looks
# along -Z, so +Z is behind the ball.
# PLANT --plant-turned -> [a blow from behind stands under the ball]
# PLANT --plant-one-size -> [a quarter of a hit is short and thin]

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


# A run at the first stage, where an ordinary hit costs 10.
class Run extends RefCounted:
	var stage := 1
	var last := false

	func took_last_health() -> bool:
		return last or "--plant-one-size" in OS.get_cmdline_user_args()


class World extends RefCounted:
	var run := Run.new()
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
	_by_cost(world, mark)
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
	for i in 6:
		_emit(world, "chaser", BEHIND, 2.5)
		mark._process(STEP)
	_t.check("little ones after it neither take over nor shrink it", mark.id == "lobber" and is_equal_approx(mark.shape().half, HurtMark.HALF.x))
	_emit(world, "lobber", RIGHT, 2.5)
	_t.check("nor does a little one from the same machine", is_equal_approx(mark.shape().half, HurtMark.HALF.x))
	mark.clear()


func _emit(world: World, source: String, side: Vector3, hull: float, armoured := 0.0, marked := false) -> void:
	world.events.player_blow.emit({"amount": 10.0, "lost": hull + armoured, "hull": hull, "armoured": armoured,
		"source": source, "from": side, "side": side, "by": null, "marked": marked})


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
