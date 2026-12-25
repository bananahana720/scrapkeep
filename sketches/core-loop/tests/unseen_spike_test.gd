extends SceneTree

# A machine that calls out unseen gets one red spike beside the ball. It points at the machine, goes with it, and is gone
# with it. While that machine's own hit closes in on a standing ball, only the wedge of the hit speaks for it.
# `--plant-stays` leaves the spike where the machine stood when it called.

const StopRing := preload("res://src/ui/stop_ring.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")
const BALL := Vector3(0.0, 1.0, 0.0)


class Events:
	signal world_fact(kind: String, at: Vector3)


class Flow:
	func in_play() -> bool:
		return true


class View:
	var cam: Camera3D


class Ball:
	func shown_position() -> Vector3:
		return BALL


class Stand:
	var events := Events.new()
	var flow := Flow.new()
	var camera := View.new()
	var player := Ball.new()


var t := T.new("unseen_spike_test")
var game := Stand.new()
var ring: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game.camera.cam = Camera3D.new()
	root.add_child(game.camera.cam)
	game.camera.cam.look_at_from_position(Vector3(0.0, 5.0, 10.0), BALL)
	ring = StopRing.new()
	ring.setup(game)
	root.add_child(ring)
	var machine := _machine(Vector3(-20.0, 1.0, 0.0))
	_machine(Vector3(20.0, 1.0, 0.0))
	game.events.world_fact.emit(StopRing.CALL_FACT, machine.global_position)
	await _drawn()
	t.eq("one spike", ring.wedges.size(), 1)
	t.check("to the left, where it stands", ring.wedges[0].dir.x < -0.99, str(ring.wedges[0].dir))
	if not T.plant_active("--plant-stays"):
		machine.global_position = Vector3(0.0, 1.0, 20.0)
	await _drawn()
	t.check("it goes behind the ball with the machine", ring.wedges[0].dir.y > 0.99, str(ring.wedges[0].dir))
	var points := StopRing.spike(Vector2.ZERO, Vector2.RIGHT, StopRing.SPIKE_LENGTH, StopRing.SPIKE_HALF, StopRing.SPIKE_NOTCH)
	t.check("the tip lies away from the ball, and it is far longer than wide",
		points[0].x == StopRing.SPIKE_LENGTH and points[0].x > 2.5 * points[1].distance_to(points[3]), str(points))

	LandingBook.watch(BALL, 0.0, true, 1)
	LandingBook.claim(machine, 0.5)
	await physics_frame
	await _drawn()
	t.eq("its own hit closes in: one mark for one machine", ring.wedges.map(func(wedge: Dictionary) -> bool: return wedge.has("left")), [false])
	LandingBook.watch(BALL, LandingBook.GO_SPEED, false, 1)
	await _drawn()
	t.eq("the ball rolls off, the spike is back", ring.wedges.map(func(wedge: Dictionary) -> bool: return wedge.has("left")), [true])
	machine.free()
	await _drawn()
	t.eq("it is gone with the machine", ring.wedges.size(), 0)
	quit(t.verdict())


func _machine(at: Vector3) -> Node3D:
	var body := Node3D.new()
	body.add_to_group("enemy")
	root.add_child(body)
	body.global_position = at
	return body


func _drawn() -> void:
	await process_frame
	await process_frame
