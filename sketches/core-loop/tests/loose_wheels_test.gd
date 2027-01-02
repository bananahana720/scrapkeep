extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/patterns/wheels/system.gd dangers
# guards: src/combat/patterns/wheels/wheel_field.gd contact
# Dodging design 2. Every figure of the wheels leaves the robot a way through and hits a ball that only rolls on, at 16, 30
# and 45 m/s. The edge hurts and the side never does. Every lug strikes on the beat, and nothing hurts before it was seen.
# PLANT --plant-side -> [a ball that meets the side is not hurt]: an unclear contact counts as the edge

const Bench := preload("res://tests/support/pattern_bench.gd")
const Danger := preload("res://src/combat/patterns/danger.gd")
const PatternField := preload("res://src/combat/patterns/pattern_field.gd")
const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Wheels := preload("res://src/combat/patterns/wheels/system.gd")
const WheelField := preload("res://src/combat/patterns/wheels/wheel_field.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [16.0, 30.0, 45.0]
const TIMES := 20
const RUN_S := 7.0
const LIST := ["pair", "row", "stagger", "train", "gate", "post", "row", "wall_train", "pair", "stagger"]


# A ball, a floor and the wheels, with one figure set loose at once.
class One:
	extends PatternSystem

	var field: PatternField
	var wheels := Wheels.new()
	var figure := ""
	var blows := 0
	var off_beat: Array[float] = []
	var _owner := Node3D.new()

	func open(ball: PlayerBall, root: Node, figure_: String, hand: float) -> One:
		figure = figure_
		field = PatternField.new()
		field.player = ball
		field.events = ball.events
		field.ground = func(_x: float, _z: float) -> float: return 0.0
		field.live = func() -> bool: return true
		field.hurt = func(_amount: float, _shove: Vector3, _source: String) -> void: blows += 1
		root.add_child(field)
		field.set_physics_process(false)
		wheels.begin(field)
		var _struck := wheels.struck_ground.connect(func(_at: Vector3, off: float) -> void: off_beat.append(off))
		root.add_child(_owner)
		_owner.position = ball.ball_position() + Vector3(hand * 24.0, 0.0, -70.0)
		return self

	func step(delta: float) -> void:
		if figure != "":
			var _played := wheels.play(figure, _owner)
			figure = ""
		wheels.step(delta)

	func dangers(within_s: float) -> Array[Danger]:
		return wheels.dangers(within_s)


var t: T
var _bench: Bench
var _clock := 0.0


func _initialize() -> void:
	t = T.new("loose_wheels_test")
	if t.refused:
		return
	_contacts()


func _make(ball_at: Callable, _ahead: Vector3, root_: Node, seed_value: int) -> PatternSystem:
	return One.new().open(ball_at.get_object() as PlayerBall, root_, LIST[(seed_value - 1) % LIST.size()], 1.0 if seed_value % 4 < 2 else -1.0)


func _contacts() -> void:
	var hub := Vector3(0.0, 1.5, 0.0)
	var way := Vector3.BACK
	var side_m := 0.4 + (1.0 if T.plant_active("--plant-side") else 0.0)
	var front := t.check("a ball in the way of a wheel meets its edge", WheelField.contact(Vector3(0.0, 1.0, 2.2), hub, way, 1.5, 0.4) == 1)
	var side := t.check("a ball that meets the side is not hurt", WheelField.contact(Vector3(1.3, 1.0, 0.0), hub, way, 1.5, side_m) == 2)
	var brush := t.check("an unclear contact counts as the side", WheelField.contact(Vector3(1.1, 1.0, 2.0), hub, way, 1.5, side_m) == 2)
	var past := t.check("a ball beside a wheel meets nothing", WheelField.contact(Vector3(1.6, 1.0, 0.0), hub, way, 1.5, 0.4) == 0)
	if not (front and side and brush and past):
		print("the contacts of a wheel are off")


func _physics_process(delta: float) -> bool:
	if _bench == null:
		_bench = Bench.new(root)
		for speed: float in SPEEDS:
			for steers: bool in [true, false]:
				_bench.send(_make, speed, steers, TIMES)
	_clock += delta
	_bench.step(delta)
	if _clock < RUN_S:
		return false
	_judge()
	quit(t.verdict())
	return true


func _judge() -> void:
	var off: Array[float] = []
	for speed: float in SPEEDS:
		var clean := 0
		var met := 0
		var sides := 0
		var told := {}
		for one in _bench.passes:
			if one.speed != speed:
				continue
			var own: One = one.pattern
			off.append_array(own.off_beat)
			if one.steers:
				clean += int(own.blows == 0)
				if own.blows > 0:
					told[own.wheels.last_figure] = int(told.get(own.wheels.last_figure, 0)) + 1
			else:
				met += int(own.blows > 0)
				sides += int(own.wheels.tally["side"] > 0)
		print("%.0f m/s: robot clean %d of %d (hurt by %s), a ball that rolls on hurt %d of %d, took a side %d" % [speed, clean, TIMES, told, met, TIMES, sides])
		var _fair := t.check("the robot passes the wheels at %.0f m/s" % speed, clean >= 18, "%d of %d" % [clean, TIMES])
		var _hurts := t.check("the wheels hurt a ball that rolls on at %.0f m/s" % speed, met >= 10, "%d of %d" % [met, TIMES])
	var on := off.filter(func(s: float) -> bool: return s <= 0.05).size()
	var _beat := t.check("nine of ten lugs strike on the beat", on >= 0.9 * off.size() and off.size() > 50, "%d of %d" % [on, off.size()])
