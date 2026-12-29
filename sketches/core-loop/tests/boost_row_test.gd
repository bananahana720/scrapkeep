extends SceneTree

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

# Sable's Shift gives less each time in a row. A hook that catches, a kick off a wall or a landing makes it whole
# again. No press ever takes speed away.

const RATES := [60, 90, 120]
const SPEED := 14.0
const WALL_X := 40.0

var _t := T.new("boost_row_test")
var _player
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_box(world, Vector3(4000, 2, 4000), Vector3(0, -1, 0))
	_box(world, Vector3(2, 60, 400), Vector3(WALL_X + 1.0, 30, 0))
	var events := GameEvents.new()
	world.add_child(events)
	_player = PlayerBall.new()
	world.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3(0, 1.02, 0))
	_player.source = _source
	_player.fit_class(ClassDef.by_id("pylon_engineer"))
	var kicks := [0]
	events.vault_kicked.connect(func(_at, _speed): kicks[0] += 1)
	var impulse: float = FeelTuning.live().boost_impulse
	var usual := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _start(rate)
		var row := []
		for i in Tuning.BOOST_ROW.size() + 1:
			row.append(await _shift(rate))
		for i in row.size():
			var share: float = Tuning.BOOST_ROW[mini(i, Tuning.BOOST_ROW.size() - 1)]
			_t.near("%d Hz: press %d in a row" % [rate, i + 1], row[i], impulse * share, 0.6)
		_t.check("%d Hz: every press still gives something" % rate, row.min() > 0.0, str(row))

		_source.press = {"jump_pressed": true}
		await _wait(int(1.6 * rate))
		_t.near("%d Hz: after a landing it is whole again" % rate, await _shift(rate), impulse, 0.6)

		await _shift(rate)
		_player.grapple_to(_player.ball_position() + Vector3(0, 12, -14))
		await _wait(3)
		_player.release_grapple()
		await _wait(3)
		_t.near("%d Hz: after a hook it is whole again" % rate, await _shift(rate), impulse, 0.6)

		await _shift(rate)
		var before: int = kicks[0]
		var spent: int = _player.state.boosts_in_row
		_player.drive_basis = Basis.looking_at(Vector3.RIGHT)
		_player.body().teleport(Vector3(WALL_X - 1.8, 15.0, 0.0), Vector3(20.0, 0.0, 0.0))
		_source.press = {"jump_pressed": true}
		await _wait(4)
		_t.check("%d Hz: the ball kicks off the wall" % rate, kicks[0] > before, str(_player.ball_position()))
		_t.check("%d Hz: a wall kick fills it again" % rate, spent > 0 and _player.state.boosts_in_row == 0, "%d, then %d" % [spent, _player.state.boosts_in_row])
	Engine.physics_ticks_per_second = usual
	quit(_t.verdict())


func _box(world: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	world.add_child(body)


func _start(rate: int) -> void:
	_source.hold = {}
	_source.press = {}
	_player.drive_basis = Basis.IDENTITY
	_player.reset_to(Vector3(0, 1.02, 0), Vector3(0, 0, -SPEED))
	await _wait(rate / 10)


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame
		_source.press = {}


# What one press adds to the speed; the wait before it lets the cooldown run out.
func _shift(rate: int) -> float:
	_source.press = {}
	await _wait(int(1.2 * rate))
	var before: float = _player.planar_velocity().length()
	_source.press = {"shift_pressed": true}
	var most := before
	for i in 4:
		await physics_frame
		_source.press = {}
		most = maxf(most, _player.planar_velocity().length())
	return most - before
