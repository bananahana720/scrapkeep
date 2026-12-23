extends SceneTree

const HurtMark := preload("res://src/ui/hurt_mark.gd")
const T := preload("res://tests/support/t.gd")

# What hurt you, from where: the red arc round the ball (ui/hurt_mark.gd). The camera looks
# along -Z, so +Z is behind the ball.
# PLANT --plant-turned -> [a blow from behind stands under the ball]
# PLANT --plant-fixed-size -> [a quarter of a hit shows at 55 % of the width]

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


# What a full ordinary hit costs. At 1 every blow of the other checks is a full one.
class Run extends RefCounted:
	var full := 1.0

	func full_blow(_of_health: bool) -> float:
		return full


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


# The mark is as wide and stays as long as the blow cost: health alone where the event says so.
func _by_cost(world: World, mark) -> void:
	world.run.full = 0.0 if "--plant-fixed-size" in OS.get_cmdline_user_args() else 10.0
	# [what the event says, share of the full width, share of the full time, what it is]
	for row in [[{"lost": 10.0}, 1.0, 1.0, "a full hit"], [{"lost": 30.0}, 1.0, 1.0, "three hits' worth"],
			[{"lost": 2.5}, 0.55, 0.6, "a quarter of a hit"], [{"lost": 4.0}, 0.64, 0.68, "0.4 of a hit"],
			[{"lost": 0.2}, 0.55, 0.6, "a scratch"], [{"lost": 10.0, "hull": 2.5}, 0.55, 0.6, "a quarter off the health"],
			[{"lost": 10.0, "hull": 0.0}, 0.55, 0.6, "one the armour took whole"],
			[{"lost": 2.5, "hull": 10.0}, 1.0, 1.0, "a full one off the health"],
			[{"lost": 2.5, "marked": true}, 1.0, 1.0, "a marked hit"]]:
		mark.clear()
		_emit(world, "chaser", BEHIND, row[0])
		var heavy := bool(row[0].get("marked", false))
		var at: Dictionary = mark.shape()
		var width: float = at.get("half", 0.0) / (HurtMark.HALF.y if heavy else HurtMark.HALF.x)
		var picture: float = at.get("picture", 0.0) / (HurtMark.PICTURE.y if heavy else HurtMark.PICTURE.x)
		var stood := _time_left(mark) / HurtMark.SECONDS
		_t.check("%s shows at %d %% of the width" % [row[3], roundi(row[1] * 100.0)],
			absf(width - row[1]) < 0.01 and absf(picture - row[1]) < 0.01, "%.2f, picture %.2f" % [width, picture])
		_t.check("%s stays %d %% of the time" % [row[3], roundi(row[2] * 100.0)],
			absf(stood - row[2]) <= STEP * 1.5 / HurtMark.SECONDS, "%.2f" % stood)
	mark.clear()
	_emit(world, "chaser", BEHIND, {"lost": 0.0, "hull": 0.0})
	_t.check("a blow turned away leaves no red", not mark.shown())
	_emit(world, "chaser", BEHIND, {"lost": 2.5})
	var small: float = mark.shape().half
	_emit(world, "lobber", RIGHT, {"lost": 10.0})
	_t.check("after a small one the bigger takes over at its own size",
		mark.id == "lobber" and mark.shape().half > small * 1.5, "%s %.2f" % [mark.id, mark.shape().half])
	for i in 6:
		_emit(world, "chaser", BEHIND, {"lost": 2.5})
		mark._process(STEP)
	_t.check("small ones after it neither take over nor shrink it", mark.id == "lobber" and mark.shape().half > small * 1.5)
	_emit(world, "lobber", RIGHT, {"lost": 2.5})
	_t.check("nor does a small one from the same machine", mark.shape().half > small * 1.5)
	mark.clear()


func _emit(world: World, source: String, side: Vector3, costs: Dictionary) -> void:
	world.events.player_blow.emit({"amount": 10.0, "source": source, "from": side, "side": side, "by": null, "marked": false}.merged(costs, true))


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
