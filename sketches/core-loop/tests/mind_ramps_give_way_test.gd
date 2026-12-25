extends SceneTree
# smoke: timeout=420s fixed-fps=90
# PLANT --plant-ramps-stay -> [keeps its speed over the ramp's side at 18.5 m, 24 m/s, 90 Hz]

# The four ramps and the clock's lying hand in the Mind's hall never take a rolling ball's speed. Met from the side, from
# the back or at a slant they are down before the ball is there, and it keeps 95 % of what it has on the bare floor. They
# come up again behind it. Along its way in each stays a ramp and lifts the ball. At 60, 90 and 120 Hz.
# Planted, must fail: `-- --plant-ramps-stay`.
#
# Evidence limit: the ball is let go and not steered, and nothing is drawn.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const ClockHand := preload("res://src/boss/mind_clock_hand.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [10.0, 24.0, 60.0]
const KEEPS := 0.95
const HALL := Vector3(0.0, 400.0, 0.0)
const RADIUS := 1.0
# Metres before the point that is aimed at, and metres rolled. The hall's wall curves up behind the hand's tip.
const RUN_UP := 14.0
const SHORT_RUN_UP := 7.0
const ROLLS := 22.0
const MOST_S := 4.0

var t := T.new("mind_ramps_give_way_test")
var _game
var _room: MindRoom
var _hand: ClockHand
var _bare := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_lay_hall()
	var original := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		await _ramps(hz)
		await _clock_hand(hz)
	Engine.physics_ticks_per_second = original
	_room.free()
	_hand.free()
	_game.free()
	quit(t.verdict())


func _lay_hall() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(240.0, 2.0, 240.0)
	shape.shape = box
	ground.add_child(shape)
	root.add_child(ground)
	ground.global_position = HALL + Vector3.DOWN
	_room = MindRoom.new()
	root.add_child(_room)
	_room.global_position = HALL
	_room.build()
	_hand = ClockHand.new()
	root.add_child(_hand)
	_hand.global_position = HALL
	_hand.heading = Vector3.RIGHT


func _ramps(hz: int) -> void:
	_hand.lift()
	var far := HALL + Vector3.UP * 50.0
	for i in hz:
		_hand.step(1.0 / hz, far)
	_room.raise_kickers(false)
	for speed: float in SPEEDS:
		_bare[speed] = (await _roll(Vector3(15.0, 0.0, 0.0), Vector3.FORWARD, speed, hz))["after"]
	_room.raise_kickers(true)
	for i in 2 * hz:
		_room.step(1.0 / hz, far, null)
	var ramp: Node3D = _room.get_node("Kicker0")
	t.check("the ramp stands, %d Hz" % hz, ramp.collision_layer == 1)
	for speed: float in SPEEDS:
		for r: float in [13.5, 18.5]:
			await _keeps("the ramp's side at %.1f m" % r, ramp, Vector3(r, 0.0, 0.0), Vector3.FORWARD, speed, hz)
		await _keeps("the ramp at a slant", ramp, Vector3(17.0, 0.0, 0.0), Vector3(-1.0, 0.0, -1.0).normalized(), speed, hz)
		await _keeps("the ramp's corner", ramp, Vector3(13.0, 0.0, 5.0), Vector3(1.0, 0.0, 0.0), speed, hz)
		await _keeps("the ramp's back", ramp, Vector3(15.0, 0.0, 0.0), Vector3.RIGHT, speed, hz)
	await _lifts("the ramp", ramp, Vector3(MindRoom.KICK_OUT, 0.0, 0.0), Vector3.LEFT, hz)
	await _lifts("the ramp's edge", ramp, Vector3(MindRoom.KICK_OUT, 0.0, 2.5), Vector3.LEFT, hz)


func _clock_hand(hz: int) -> void:
	_room.raise_kickers(false)
	var far := HALL + Vector3.UP * 50.0
	for i in 2 * hz:
		_room.step(1.0 / hz, far, null)
	_hand.slam()
	for i in 3:
		_hand.step(1.0 / hz, far)
	t.check("the hand lies, solid, %d Hz" % hz, _hand.lying() and _hand.solid())
	for speed: float in SPEEDS:
		for r: float in [11.0, 25.0]:
			await _keeps("the hand's side at %.1f m" % r, _hand, Vector3(r, 0.0, 0.0), Vector3.FORWARD, speed, hz)
		await _keeps("the hand at a slant", _hand, Vector3(18.0, 0.0, 0.0), Vector3(-1.0, 0.0, -1.0).normalized(), speed, hz)
	await _lifts("the hand", _hand, Vector3(ClockHand.TIP_R, 0.0, 0.0), Vector3.LEFT, hz)


func _keeps(what: String, of: Node3D, aim: Vector3, way: Vector3, speed: float, hz: int) -> void:
	var seen := await _roll(of.global_basis * aim, of.global_basis * way, speed, hz)
	var label := "%s, %d m/s, %d Hz" % [what, speed, hz]
	t.check("keeps its speed over " + label, seen["after"] >= KEEPS * _bare[speed], "%.1f of %.1f m/s" % [seen["after"], _bare[speed]])
	t.check("and is not thrown up by " + label, seen["up"] < 0.3, "%.2f m" % seen["up"])
	var far := HALL + Vector3.UP * 50.0
	for i in hz:
		_step(1.0 / hz, far, Vector3.ZERO)
	var stands: bool = _hand.solid() if of == _hand else of.collision_layer == 1
	t.check("it stands again after " + label, stands)


func _lifts(what: String, of: Node3D, aim: Vector3, way: Vector3, hz: int) -> void:
	var seen := await _roll(of.global_basis * aim, of.global_basis * way, 24.0, hz, SHORT_RUN_UP)
	t.check("%s lifts a ball that comes along it, %d Hz" % [what, hz], seen["up"] > 2.0, "%.1f m" % seen["up"])


func _step(delta: float, ball: Vector3, velocity: Vector3) -> void:
	if T.plant_active("--plant-ramps-stay"):
		velocity = Vector3.ZERO
	_room.step(delta, ball, null, velocity)
	_hand.step(delta, ball, velocity)


# The speed the way it was sent, after ROLLS metres.
func _roll(aim: Vector3, way: Vector3, speed: float, hz: int, run_up := RUN_UP) -> Dictionary:
	var player = _game.player
	var from := HALL + aim - way * run_up + Vector3.UP * RADIUS
	player.reset_to(from)
	await physics_frame
	player.body().set_velocity_now(way * speed)
	var out := {"after": 0.0, "up": 0.0}
	for i in ceili(MOST_S * hz):
		await physics_frame
		var ball: Vector3 = player.ball_position()
		_step(1.0 / hz, ball, player.planar_velocity())
		out["up"] = maxf(out["up"], ball.y - HALL.y - RADIUS)
		out["after"] = player.planar_velocity().dot(way)
		if (ball - from).dot(way) > ROLLS:
			break
	return out
