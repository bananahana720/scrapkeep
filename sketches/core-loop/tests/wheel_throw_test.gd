extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/patterns/wheels/system.gd _touched
# guards: src/combat/patterns/wheels/system.gd answer_press _quiet_the_gun
# guards: src/combat/patterns/wheels/system.gd _tumble
# guards: src/combat/patterns/wheels/system.gd _lands_on _step_mine _mine_meets clear
# Dodging design 2, what the player does with a wheel. A ball that rams the side of one takes it. Thrown on the beat it lays
# the whole row of the wheel it meets flat, off the beat only that one. What the player lays flat strikes the machine beside it.
# The press that throws fires no gun, and a blow that clears the field in the middle of a step is the last one of it.
# PLANT --plant-untaken -> [a ball that rams the side of a wheel takes it]: the rammed wheel only falls over
# PLANT --plant-alone -> [a throw on the beat lays the whole row flat]: a wheel that is met takes no other down with it
# PLANT --plant-all -> [a wheel of another figure rolls on]: a row takes the wheels of every figure down with it
# PLANT --plant-always -> [a throw off the beat stops in the first wheel]: every throw counts as one on the beat
# PLANT --plant-soft -> [a wheel laid flat strikes the machine beside it]: a wheel comes down on nobody
# PLANT --plant-wide -> [a machine 10 m from it is not struck]: a wheel comes down on every machine
# PLANT --plant-late -> [the press that throws a wheel does not fire the gun]: the wheels answer a press one step later
# PLANT --plant-deaf -> [fire held on shoots once the quiet is over]: the gun stays quiet for as long as fire is held
# PLANT --plant-blind -> [a thrown wheel strikes nobody once its blow clears the field]: nobody is told that the field was cleared
# PLANT --plant-blind -> [a wheel laid flat strikes nobody once its blow clears the field]: the same
# PLANT --plant-blind -> [a thrown wheel stops once the wheel it fells clears the field]: the same

const Bench := preload("res://tests/support/pattern_bench.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const PatternField := preload("res://src/combat/patterns/pattern_field.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Wheels := preload("res://src/combat/patterns/wheels/system.gd")
const WheelField := preload("res://src/combat/patterns/wheels/wheel_field.gd")
const T := preload("res://tests/support/t.gd")

const SPEED := 30.0
const ROW := 5
const ROW_APART_M := 7.5
const ROW_FIGURE := 7
# The ball rams its wheel after a third of a second. On the second beat of the wheels' own clock it throws, or half a beat before.
const ON_BEAT_S := Wheels.OWN_BEAT_S * 2.0
const OFF_BEAT_S := Wheels.OWN_BEAT_S * 1.5
const SHOT_S := 0.5
const RUN_S := 1.9


# The wheels with one thing broken, as the plant asks.
class Planted:
	extends Wheels

	func answer_press() -> void:
		if T.plant_active("--plant-deaf") and tally["thrown"] > 0:
			_home.player.hold_fire()
		elif not T.plant_active("--plant-late"):
			super()

	func step(delta: float) -> void:
		if T.plant_active("--plant-late"):
			super.answer_press()
		super(delta)

	func clear() -> void:
		super()
		if T.plant_active("--plant-blind"):
			_clears -= 1

	func _roll_mine(wheel: WheelField.Wheel, way: Vector3, speed: float) -> void:
		if T.plant_active("--plant-untaken"):
			_fell(wheel, "ball")
		else:
			super(wheel, way, speed)

	func _mine_meets(wheel: WheelField.Wheel, delta: float, machines: Array[Node3D]) -> void:
		wheel.on_beat = wheel.on_beat or T.plant_active("--plant-always")
		super(wheel, delta, machines)

	func _tumble(first: WheelField.Wheel) -> void:
		if T.plant_active("--plant-all"):
			for one in field.wheels:
				one.figure = first.figure
		if not T.plant_active("--plant-alone"):
			super(first)

	func _lands_on(wheel: WheelField.Wheel) -> void:
		if T.plant_active("--plant-wide"):
			for machine in _machines():
				_strikes(machine, Vector3.FORWARD, wheel)
		elif not T.plant_active("--plant-soft"):
			super(wheel)


# As much of the combat as the wheels ask for. It only notes who was struck.
class Combat:
	extends Node3D

	class Effects:
		func spark(_at: Vector3, _tone: Color) -> void:
			pass

	var machine_throw := MachineThrow.new()
	var effects := Effects.new()
	var struck: Array[Node3D] = []
	# Called once, in the middle of the first blow, as when a boss turns to its next phase.
	var at_first_blow := Callable()

	func heft() -> float:
		return 1.0

	func cannon_audio() -> Object:
		return null

	func strike(machine: Node3D, _kind: String, force: float) -> void:
		if force > 0.0:
			struck.append(machine)
		if at_first_blow.is_valid() and struck.size() == 1:
			at_first_blow.call()

	func stand(at: Vector3) -> Node3D:
		var one := Node3D.new()
		add_child(one)
		one.global_position = at
		one.add_to_group(&"enemy")
		return one


# Stands later in the tree than every ball, as the gun does, and notes what is left of the fire key for it.
class Gun:
	extends Node

	var one: One
	var early := 0
	var later := 0

	func _physics_process(_delta: float) -> void:
		if one.pressed_at == INF:
			return
		var intent := one.ball.player.intent
		if one.wheels.field.clock - one.pressed_at < Wheels.QUIET_S - 0.01:
			early += int(intent.fire_pressed or intent.fire_held)
		else:
			later += int(intent.fire_pressed)


# A ball on a lane of its own and the wheels that are set before it by hand.
class One:
	var ball: Bench.Pass
	var wheels := Planted.new()
	var rammed: WheelField.Wheel
	var row: Array[WheelField.Wheel] = []
	var other: WheelField.Wheel
	var taken := false
	var blows := 0
	var throws_at := INF
	var pressed_at := INF

	func open(ball_: Bench.Pass, parent: Node) -> One:
		ball = ball_
		var field := PatternField.new()
		field.player = ball.player
		field.events = ball.player.events
		field.ground = func(_x: float, _z: float) -> float: return 0.0
		field.live = func() -> bool: return true
		field.hurt = func(_amount: float, _shove: Vector3, _source: String) -> void: blows += 1
		parent.add_child(field)
		field.set_physics_process(false)
		wheels.begin(field)
		wheels.only = "none"
		return self

	# A wheel that rolls at once, from a place seen from where the ball starts.
	func wheel(from: Vector3, way: Vector3, speed: float, figure: int) -> WheelField.Wheel:
		var path := PackedVector3Array()
		for i in 33:
			var _added := path.append(Vector3(ball.from.x, 0.0, ball.from.z) + from + way * WheelField.PITCH * i)
		var one := wheels.field.add(path, Wheels.SMALL.x, Wheels.SMALL.y, speed, 0.0)
		one.figure = figure
		return one

	# One wheel across the way of the ball, a row behind it that comes on, and one of another figure beside the row.
	func throws(at_s: float) -> One:
		rams(at_s)
		for i in ROW:
			row.append(wheel(Vector3((i - (ROW - 1) * 0.5) * ROW_APART_M, 0.0, -70.0), Vector3.BACK, 10.0, ROW_FIGURE))
		other = wheel(Vector3((ROW + 1) * 0.5 * ROW_APART_M, 0.0, -70.0), Vector3.BACK, 10.0, ROW_FIGURE + 1)
		return self

	func rams(at_s: float) -> void:
		throws_at = at_s
		rammed = wheel(Vector3(-3.0, 0.0, -10.0), Vector3.RIGHT, 9.0, 1)

	# Fire is pressed and held on.
	func step(delta: float) -> void:
		var presses := pressed_at == INF and wheels.field.clock + delta >= throws_at
		if presses:
			taken = rammed.state == WheelField.MINE
			ball.source.press = {"fire_pressed": true}
			ball.source.hold["fire_held"] = true
		wheels.step(delta)
		if presses:
			pressed_at = wheels.field.clock

	func standing() -> int:
		return row.filter(func(one: WheelField.Wheel) -> bool: return one.state == WheelField.ROLLS).size()

	func told() -> String:
		return "%s, %d of the row still roll, %d blows" % [wheels.tally, standing(), blows]


var t: T
var _bench: Bench
var _on: One
var _off: One
var _flat: One
var _combat: Combat
var _gun := Gun.new()
# The lanes on which the first blow clears the field: by a thrown wheel, by one laid flat, by one that a thrown wheel fells.
var _cleared: Array[One] = []
var _fights: Array[Combat] = []
var _near: Node3D
var _far: Node3D
var _target: WheelField.Wheel
var _shot := false
var _clock := 0.0


func _initialize() -> void:
	t = T.new("wheel_throw_test")


func _open() -> void:
	_bench = Bench.new(root)
	var on_way := {"move": Vector2(0.0, 1.0)}
	_on = One.new().open(_bench.ball(0, SPEED, on_way), root).throws(ON_BEAT_S)
	_off = One.new().open(_bench.ball(1, SPEED, on_way), root).throws(OFF_BEAT_S)
	_combat = Combat.new()
	root.add_child(_combat)
	_flat = One.new().open(_bench.ball(2, 0.0, {}), _combat)
	_target = _flat.wheel(Vector3(-10.0, 0.0, -20.0), Vector3.RIGHT, 10.0, 1)
	# Beside the place where the wheel is when it is shot.
	var falls := _target.path[0] + Vector3.RIGHT * 10.0 * SHOT_S
	_near = _combat.stand(falls + Vector3(0.0, 1.0, -2.5))
	_far = _combat.stand(falls + Vector3(0.0, 1.0, -10.0))
	_open_cleared(falls - _flat.ball.from)
	_gun.one = _on
	root.add_child(_gun)


func _open_cleared(falls: Vector3) -> void:
	for i in 3:
		var fight := Combat.new()
		root.add_child(fight)
		var rolls := i != 1
		var one := One.new().open(_bench.ball(3 + i, SPEED if rolls else 0.0, {"move": Vector2(0.0, 1.0)} if rolls else {}), fight)
		fight.at_first_blow = one.wheels.clear
		_fights.append(fight)
		_cleared.append(one)
	var ahead := Vector3(0.0, 0.0, -60.0)
	# Two machines in one place, so the same step meets both.
	_cleared[0].rams(ON_BEAT_S)
	for up: float in [0.0, 0.5]:
		var _met := _fights[0].stand(_cleared[0].ball.from + ahead + Vector3.UP * up)
		var _beside := _fights[1].stand(_cleared[1].ball.from + falls + Vector3(0.0, up, -2.5))
	_cleared[1].rammed = _cleared[1].wheel(Vector3(-10.0, 0.0, -20.0), Vector3.RIGHT, 10.0, 1)
	# A wheel that all but stands, and a machine so close behind it that the thrown wheel meets both in one step.
	_cleared[2].rams(ON_BEAT_S)
	var _slow := _cleared[2].wheel(ahead, Vector3.BACK, 0.01, ROW_FIGURE)
	var _behind := _fights[2].stand(_cleared[2].ball.from + ahead + Vector3.FORWARD * 0.1)


func _physics_process(delta: float) -> bool:
	if t.refused:
		return false
	if _bench == null:
		_open()
	_clock += delta
	for one: One in [_on, _off, _flat]:
		one.step(delta)
	for one in _cleared:
		one.step(delta)
	if not _shot and _clock >= SHOT_S:
		_shot = true
		_shoot(_flat, _target)
		_shoot(_cleared[1], _cleared[1].rammed)
	if _clock < RUN_S:
		return false
	_judge()
	quit(t.verdict())
	return true


func _shoot(one: One, at: WheelField.Wheel) -> void:
	var hub := at.hub(one.wheels.field.clock)
	var player: PlayerBall = one.ball.player
	player.events.shot_fired.emit("cannon", hub + Vector3.BACK * 15.0, hub + Vector3.FORWARD)


func _judge() -> void:
	var on := _on.wheels.tally
	var off := _off.wheels.tally
	var _takes := t.check("a ball that rams the side of a wheel takes it", _on.taken and _off.taken and on["side"] == 1 and on["edge"] == 0, _on.told())
	var _row := t.check("a throw on the beat lays the whole row flat", on["thrown_on_beat"] == 1 and on["felled_by_wheel"] == 1 \
			and on["felled_by_row"] == ROW - 1 and _on.standing() == 0, _on.told())
	var _only := t.check("a wheel of another figure rolls on", _on.other.state == WheelField.ROLLS)
	var _first := t.check("a throw off the beat stops in the first wheel", off["thrown"] == 1 and off["thrown_on_beat"] == 0 \
			and off["felled_by_wheel"] == 1 and off["felled_by_row"] == 0 and _off.standing() == ROW - 1, _off.told())
	var shot: bool = _flat.wheels.tally["felled_by_shot"] == 1
	var _beside := t.check("a wheel laid flat strikes the machine beside it", shot and _combat.struck.count(_near) == 1)
	var _spared := t.check("a machine 10 m from it is not struck", shot and not _combat.struck.has(_far))
	var _quiet := t.check("the press that throws a wheel does not fire the gun", on["thrown"] == 1 and _gun.early == 0, "%d steps with fire" % _gun.early)
	var _again := t.check("fire held on shoots once the quiet is over", _gun.later == 1, "%d presses" % _gun.later)
	var blows := _fights.map(func(fight: Combat) -> int: return fight.struck.size())
	var _thrown := t.check("a thrown wheel strikes nobody once its blow clears the field", blows[0] == 1, "%d blows" % blows[0])
	var _laid := t.check("a wheel laid flat strikes nobody once its blow clears the field", blows[1] == 1, "%d blows" % blows[1])
	var _fells := t.check("a thrown wheel stops once the wheel it fells clears the field", blows[2] == 1, "%d blows" % blows[2])
