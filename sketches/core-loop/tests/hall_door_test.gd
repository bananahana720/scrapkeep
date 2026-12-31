# smoke: solo timeout=300s (about 100 short rolls at the hall's two doors)
extends SceneTree
# guards: src/world/destructibles.gd on_ball _register
# The Dam's hall_door_west is drawn half torn open, so a ball that rolls into it goes through:
#  - at 12, 16, 20, 24 and 42 m/s with forward held, as the lightest and the heaviest ball, at 60, 90 and 120 steps a
#    second, the door breaks and takes no more than MAY_LOSE of the ball's speed. A ball far above cruise slows down
#    on open ground too, so the same roll through the broken door says what the door itself takes;
#  - one that touches it and presses on at a slant, or starts at rest against it, goes through too;
#  - a blast breaks it from a distance, and until something breaks it, it is solid cover.
# Planted: the same door without its tear holds those two balls, and one that asks for a hard landing
# (drop_mps) holds every ball.
# hall_door_out, the wide door at the hall's end, is drawn torn as well. What is solid is the whole plate, holes included,
# and it breaks at a touch: at a hole and at the panel beside it, from the hall and from the yard, slow and fast, the
# ball breaks it, loses no more than MAY_LOSE from 12 m/s on and is not left hanging there: the same roll without the
# door gets no more than HANGS_M further. Planted: a whole one holds a slow ball.

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")

const DOOR := "hall_door_west"
const RATES: Array[int] = [60, 90, 120]
const SPEEDS: Array[float] = [12.0, 16.0, 20.0, 24.0, 42.0]
const FROM_Z := 470.0
## The door's near face, and as far behind it as a ball is still at the door.
const FACE_Z := 484.0
const PAST_Z := 487.0
const MAY_LOSE := 0.05
## A ball that touches the door, rolls along it and is steered 20 degrees into it, and one that starts at rest against it.
const SLANT_FROM := Vector3(110.0, 0.0, FACE_Z - 1.3)
const SLANT := Vector3(4.0, 0.0, 0.0)
const SLANT_LOOK := Vector3(0.94, 0.0, 0.34)
const REST_FROM := Vector3(Drive.HALL_X, 0.0, FACE_Z - 1.3)
const OUT := "hall_door_out"
const OUT_X := 99.4
## The middle of a hole in the left leaf, the seam between two leaves, and the middle of a hole in the next leaf.
const OUT_SPOTS := {"hole": 530.5, "panel": 536.2, "second hole": 540.7}
const OUT_SPEEDS: Array[float] = [2.0, 12.0, 45.0]
const SLOW_MPS := 10.0
const HANGS_M := 1.5
## A ball by its weight class, from the lightest to the heaviest.
const BALLS := [["lightest", 1], ["heaviest", 5]]

var _t := T.new("hall_door_test")
var _game: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = await Drive.boot(self)
	var row := _row(DOOR)
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		for ball: Array in BALLS:
			for mps in SPEEDS:
				var from := Vector3(Drive.HALL_X, 0.0, FROM_Z)
				await _rebuild()
				var d := await _roll(from, Vector3(0.0, 0.0, mps), ball[1])
				var free := await _roll(from, Vector3(0.0, 0.0, mps), ball[1])
				var takes: float = (free.low - d.low) / d.met
				_t.check("%d Hz, %s ball at %.0f m/s: through the door with its speed" % [rate, ball[0], mps],
					d.broke and d.past and free.past and takes <= MAY_LOSE,
					"the door takes %.1f%%: %s; without it %.1f at the lowest" % [takes * 100.0, _say(d), free.low])
	Engine.physics_ticks_per_second = 90
	await _rebuild()
	var slanting := await _roll(SLANT_FROM, SLANT, 1, SLANT_LOOK)
	_t.check("a ball that touches it and presses on at a slant goes through", slanting.broke and slanting.past, _say(slanting))
	await _rebuild()
	var resting := await _roll(REST_FROM, Vector3.ZERO, 1)
	_t.check("a ball that starts at rest against it goes through", resting.broke and resting.past, _say(resting))
	row["torn"] = false
	await _rebuild()
	slanting = await _roll(SLANT_FROM, SLANT, 1, SLANT_LOOK)
	_t.check("planted: along a whole door that ball slides and stays outside", not slanting.broke and not slanting.past, _say(slanting))
	await _rebuild()
	resting = await _roll(REST_FROM, Vector3.ZERO, 1)
	_t.check("planted: a whole door holds a ball that starts at rest", not resting.broke and not resting.past, _say(resting))
	row["torn"] = true
	row["drop_mps"] = 999.0
	await _rebuild()
	var held := await _roll(Vector3(Drive.HALL_X, 0.0, FROM_Z), Vector3(0.0, 0.0, 24.0), 5)
	_t.check("planted: a door that asks for a hard landing holds the ball", not held.broke and not held.past, _say(held))
	row.erase("drop_mps")
	await _rebuild()
	var pieces: Node3D = _game.ctx.destructibles
	_t.eq("until something breaks it, it is solid", pieces.body_of(DOOR).collision_layer, 1)
	pieces.on_blast(Vector3(Drive.HALL_X, 3.0, FACE_Z - 6.0), 8.0, "test", 1, 1)
	_t.eq("a blast 6 m before it breaks it", pieces.state_of(DOOR), "shattered")
	await _wide_door()
	quit(_t.verdict())


func _wide_door() -> void:
	for spot: String in OUT_SPOTS:
		for mps in OUT_SPEEDS:
			for way: float in [-1.0, 1.0]:
				await _rebuild()
				var d := await _cross(OUT_SPOTS[spot], way, mps)
				var free := await _cross(OUT_SPOTS[spot], way, mps)
				var named := "the wide door, %s, %s at %.0f m/s" % [spot, "from the hall" if way < 0.0 else "from the yard", mps]
				_t.check("%s: a touch breaks it and it holds nothing back" % named,
					d.broke and (d.past or way > 0.0) and (free.x - d.x) * way <= HANGS_M, "%s, without it %s" % [d, free])
				if mps > SLOW_MPS:
					var takes: float = (free.low - d.low) / mps
					_t.check("%s: the ball keeps its speed" % named, takes <= MAY_LOSE, "the door takes %.1f%%" % (takes * 100.0))
	var row := _row(OUT)
	row["torn"] = false
	await _rebuild()
	var held := await _cross(OUT_SPOTS["hole"], 1.0, OUT_SPEEDS[0])
	row["torn"] = true
	_t.check("planted: a whole wide door holds the slow ball", not held.broke and not held.past, str(held))


## Up to a second and a half with forward held, from beside the wide door towards -x (`way` -1) or +x.
func _cross(z: float, way: float, mps: float) -> Dictionary:
	var player: Node3D = _game.player
	var x := OUT_X - way * (2.2 if mps < SLOW_MPS else 4.0)
	player.source.hold = {}
	player.reset_to(Vector3(x, _game.ctx.terrain.height(x, z) + 1.3, z), Vector3(way * mps, 0.0, 0.0))
	_game.camera.snap(Vector3(way, 0.0, 0.0))
	player.source.hold = {"move": Vector2(0, 1)}
	var out := {"broke": false, "past": false, "x": x, "low": INF}
	for i in int(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		out.x = snappedf(player.ball_position().x, 0.1)
		out.low = minf(out.low, Vector2(player.state.velocity.x, player.state.velocity.z).length())
		out.past = out.past or (out.x - OUT_X) * way > 2.0
		if out.past:
			break
	out.broke = _game.ctx.destructibles.state_of(OUT) == "shattered"
	return out


func _rebuild() -> void:
	_game.world.rebuild_pipe_works()
	_game.world.rebuild_destructibles()
	for i in 3:
		await physics_frame


## Two seconds and a half, with forward held towards `look`, or until it is past the door: its speed 5 m before the door (`met`) and its
## lowest from there on (`low`).
func _roll(from: Vector3, velocity: Vector3, weight: int, look := Vector3.BACK) -> Dictionary:
	_game.run.mass = (RunState.HEFT_CLASS_AT[weight - 1] - 1.0) / RunState.HEFT_PER_MASS + 0.1 * (weight - 1)
	assert(_game.run.heft_class() == weight)
	var player: Node3D = _game.player
	player.source.hold = {}
	player.reset_to(Vector3(from.x, _game.ctx.terrain.height(from.x, from.z) + 1.05, from.z), velocity)
	_game.camera.snap(look)
	player.source.hold = {"move": Vector2(0, 1)}
	var out := {"broke": false, "past": false, "met": 0.0, "low": INF, "end": Vector3.ZERO}
	for i in int(2.5 * Engine.physics_ticks_per_second):
		await physics_frame
		var at: Vector3 = player.ball_position()
		var mps: float = Vector2(player.state.velocity.x, player.state.velocity.z).length()
		out.end = at
		if at.z < FACE_Z - 5.0:
			out.met = mps
			continue
		out.low = minf(out.low, mps)
		if at.z > PAST_Z:
			out.past = true
			break
	out.broke = _game.ctx.destructibles.state_of(DOOR) == "shattered"
	return out


func _row(id: String) -> Dictionary:
	for row: Dictionary in _game.ctx.terrain.map().park["destructible_rows"]:
		if row["id"] == id:
			return row
	return {}


func _say(d: Dictionary) -> String:
	return "%s, %.1f m/s before it, %.1f at the lowest, end (%.0f, %.0f, %.0f)" % [
		"broken" if d.broke else "standing", d.met, d.low, d.end.x, d.end.y, d.end.z]
