extends SceneTree
# smoke: fixed-fps=30 timeout=200s
# slow: about 70 s, 40 of them the start of the game
# guards: src/world/flipper_run.gd press swing step _feel_plate _strike _throw meets
# guards: src/combat/combat.gd setup

const Bolts := preload("res://src/combat/bolts.gd")
const Combat := preload("res://src/combat/combat.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const CoreContext := preload("res://src/core/context.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Flow := preload("res://src/core/flow.gd")
const Worlds := preload("res://src/core/worlds.gd")
const FlipperRun := preload("res://src/world/flipper_run.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")

# The giant flipper of the Flume. Rolled over without a press it stays still and takes no speed; a jump or a boost on
# the plate, or a little before it, swings it, and so does a player's shot at its drum, not a turret's; it throws the crew in its reach down the
# road, but not a heavy machine; a ball in the swing keeps its speed. Rolled with a real ball at 60, 90 and 120 Hz.

const STAGE := 2
const RATES: Array[int] = [60, 90, 120]
const MPS := 25.0
const CREW := 3
const CREW_FROM_M := 30.0
const CREW_WATCH_S := 1.5
const FARTHER_M := 8.0
const FROM_M := 11.0
# What a free roll may lose in one step, at any of the rates.
const ROLL_LOSS := 0.6
# How far the swing may turn a rolling ball, in degrees.
const TURN_DEG := 2.0
# How far two rolls down the same road may differ.
const SAME_MPS := 0.2
const EARLY_S := 0.1
const TOO_EARLY_S := 0.3
const SHOT_S := 4.0

var _t := T.new("flipper_run_test")
var _source := Intent.Scripted.new()
var _game: Game
var _ctx: CoreContext
var _player: PlayerBall
var _camera: ChaseCamera
var _terrain: Terrain
var _run: FlipperRun
var _swings := 0
var _by_shot := 0
# How fast the ball leaves the plate, by rate.
var _left_at := {}


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_presses()
	_one_step()
	seed(6)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_ctx = _game.ctx
	_player = _game.player
	_camera = _game.camera
	_terrain = _ctx.terrain
	_player.source = _source
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(30)
	_run = _ctx.root.get_node_or_null("FlipperRun")
	if _t.check("the Flume has its flipper", _run != null):
		var _heard := _run.swung.connect(func(by_shot: bool) -> void:
			_swings += 1
			_by_shot += int(by_shot))
		await _throws_the_crew()
		_ctx.calm = true
		for enemy: Node3D in _near(200.0):
			enemy.queue_free()
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			await _left_alone(hz)
			await _pressed(hz, "boost_pressed", 0.0, 1)
			await _pressed(hz, "boost_pressed", EARLY_S, 1)
			if hz == 90:
				await _pressed(hz, "jump_pressed", 0.0, 1)
				await _pressed(hz, "boost_pressed", TOO_EARLY_S, 0)
			await _ball_in_the_swing(hz)
		await _under_the_bat()
		await _shot()
		_shot_by_itself()
		await _heavy_stands()
		await _takes_nothing()
	quit(_t.verdict())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _near(reach: float) -> Array[Node3D]:
	var host: Combat = _ctx.spawner
	return host.nearest_enemies(_run.global_position, reach, 60)


func _bare() -> FlipperRun:
	var run := FlipperRun.new()
	root.add_child(run)
	run.set_physics_process(false)
	run.setup(null, Worlds.SET_PIECES["park_flume"]["flipper"], func(_x: float, _z: float) -> float: return 0.0, Callable())
	var _heard := run.swung.connect(func(_shot_at: bool) -> void: _swings += 1)
	return run


# The rule by itself: a press counts for a sixth of a second ahead of the plate and no longer.
func _presses() -> void:
	for hz: int in RATES:
		for row: Array in [[0.12, 1], [0.24, 0]]:
			var run := _bare()
			var ahead: float = row[0]
			_swings = 0
			run.press()
			var before := run.to_global(FlipperRun.PLATE + Vector3(0.0, 1.0, -FlipperRun.PLATE_R - 1.0))
			for k in roundi(ahead * hz) - 1:
				run.step(1.0 / hz, before, Vector3.ZERO)
			run.step(1.0 / hz, run.to_global(FlipperRun.PLATE + Vector3.UP), Vector3.ZERO)
			var _same := _t.eq("%d Hz: a press %.2f s before the plate swings it %d times" % [hz, ahead, row[1]], _swings, row[1])
			run.free()


# From before the plate to behind it in one step counts, beside it does not, nor does a ball that was put down there.
func _one_step() -> void:
	for row: Array in [["over it", 0.0, 3.9, 1], ["beside it", FlipperRun.PLATE_R + 1.0, 3.9, 0], ["put down behind it", 0.0, FlipperRun.SWEEP_MAX_M, 0]]:
		var run := _bare()
		var aside: float = row[1]
		var half: float = row[2]
		_swings = 0
		run.step(0.01, run.to_global(FlipperRun.PLATE + Vector3(aside, 1.0, -half)), Vector3.ZERO)
		run.press()
		run.step(0.01, run.to_global(FlipperRun.PLATE + Vector3(aside, 1.0, half)), Vector3.ZERO)
		var _same := _t.eq("one step across the plate, %s: swings" % row[0], _swings, row[3])
		run.free()


func _put(local: Vector3, mps: float) -> void:
	var at := _run.to_global(local)
	var way := _run.global_basis.z
	_source.hold = {}
	_player.abilities.refill()
	_player.reset_to(_terrain.drop_point(at.x, at.z, 1.1), way * mps)
	_camera.snap(way * signf(mps) if mps != 0.0 else way)
	_source.hold = {"move": Vector2(0.0, 1.0)}


func _rest() -> void:
	_put(FlipperRun.PLATE + Vector3(0.0, 0.0, -30.0), 0.0)
	_source.hold = {}
	for k in 2:
		_run.step(FlipperRun.CYCLE_S, _player.shown_position(), Vector3.ZERO)
	_swings = 0


func _ball() -> Vector3:
	return _run.to_local(_player.shown_position())


func _mps() -> float:
	return _player.state.velocity.length()


func _throws_the_crew() -> void:
	_put(FlipperRun.PLATE + Vector3(0.0, 0.0, -CREW_FROM_M), MPS)
	_swings = 0
	var stood := {}
	for k in 6 * Engine.physics_ticks_per_second:
		await physics_frame
		if _ball().z > FlipperRun.PLATE.z - 1.0:
			break
	for enemy: Node3D in _near(30.0):
		stood[enemy] = _run.to_local(enemy.global_position).z
	var thrown: Array[Node3D] = []
	var by_hand: Array[bool] = []
	var _heard := _run.threw.connect(func(enemy: Enemy, _count: int) -> void:
		thrown.append(enemy)
		by_hand.append(enemy.had_hand()))
	_source.press = {"boost_pressed": true}
	await _ticks(roundi(CREW_WATCH_S * Engine.physics_ticks_per_second))
	var _one := _t.eq("a boost on the plate swings it once", _swings, 1)
	var _all := _t.eq("it throws the whole crew", thrown.size(), CREW)
	var _hand := _t.check("and that counts as the player's own doing", not by_hand.has(false))
	# The fall can wreck one of them.
	thrown = thrown.filter(is_instance_valid)
	var _most := _t.check("most of them outlive it", thrown.size() > CREW / 2.0)
	for enemy: Node3D in thrown:
		var was: float = stood.get(enemy, INF)
		var now := _run.to_local(enemy.global_position).z
		var _far := _t.check("a thrown machine ends up further down the road", now >= was + FARTHER_M, "from %.1f m to %.1f m" % [was, now])


# Rolled over, and stood on for a second, it does nothing.
func _left_alone(hz: int) -> void:
	_rest()
	_left_at[hz] = await _roll_over(hz)
	var _still := _t.eq("%d Hz: rolled over without a press it stays still" % hz, _swings, 0)
	_put(FlipperRun.PLATE, 0.0)
	_source.hold = {}
	await _ticks(hz)
	var _stood := _t.eq("%d Hz: stood on it stays still" % hz, _swings, 0)


# The same road without the flipper leaves the ball no faster.
func _takes_nothing() -> void:
	_run.get_parent().remove_child(_run)
	root.add_child(_run)
	_run.set_physics_process(false)
	for body: String in ["Bat", "Hinge"]:
		(_run.get_node(body) as StaticBody3D).collision_layer = 0
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		var free := await _roll_over(hz)
		var with: float = _left_at[hz]
		var _kept := _t.check("%d Hz: rolling over the plate takes no speed" % hz, free > MPS * 0.8 and with >= free - SAME_MPS, "%.2f m/s, %.2f without the flipper" % [with, free])


func _roll_over(hz: int) -> float:
	_put(FlipperRun.PLATE + Vector3(0.0, 0.0, -FROM_M), MPS)
	for k in 3 * hz:
		await physics_frame
		if _ball().z > FlipperRun.PLATE.z + FROM_M:
			return _mps()
	return 0.0


# A real key, pressed on the plate or `ahead` seconds before its edge.
func _pressed(hz: int, key: String, ahead: float, want: int) -> void:
	_rest()
	_put(FlipperRun.PLATE + Vector3(0.0, 0.0, -FROM_M - 4.0), MPS)
	var edge := FlipperRun.PLATE.z - FlipperRun.PLATE_R
	var pressed_at := INF
	var reached := -1.0
	for k in 2 * hz:
		await physics_frame
		if pressed_at == INF and _ball().z + _mps() * (ahead + 1.0 / hz) >= edge + (1.0 if ahead == 0.0 else 0.0):
			pressed_at = k
			_source.press = {key: true}
		if reached < 0.0 and _ball().z >= edge:
			reached = k
		if _ball().z > 0.0:
			break
	var _same := _t.eq("%d Hz: %s, %.2f s before the plate (edge reached %.2f s after it): swings" % [hz, key, ahead, (reached - pressed_at) / hz], _swings, want)


# A ball anywhere in the way of the bat, rolling down the road, up it, or lying still.
func _ball_in_the_swing(hz: int) -> void:
	var bat: StaticBody3D = _run.get_node("Bat")
	for mps: float in [MPS, -MPS, 0.0]:
		for z: float in ([-15.0, -9.0, -3.0] if hz == 90 else [-6.0]):
			_rest()
			var _solid := _t.eq("%d Hz: the bat is solid at rest" % hz, bat.collision_layer, 1)
			_put(Vector3(-8.0, 0.0, z), mps)
			await _ticks(3)
			var start := _player.state.velocity
			_run.swing(false)
			var worst := 0.0
			var turned := false
			var last := _mps()
			var soft := true
			for k in roundi(0.5 * hz):
				await physics_frame
				worst = minf(worst, _mps() - last)
				last = _mps()
				soft = soft and bat.collision_layer == 0
				if start.length() > 1.0:
					var way := Vector2(_player.state.velocity.x, _player.state.velocity.z)
					turned = turned or absf(rad_to_deg(way.angle_to(Vector2(start.x, start.z)))) > TURN_DEG
			var _kept := _t.check("%d Hz: a ball at %.0f m/s, %.0f m from the hinge's line, keeps its speed and way in the swing" % [hz, mps, z],
				worst > -ROLL_LOSS and not turned and soft, "worst step %.2f, ends at %.1f m/s, bat %s" % [worst, last, "soft" if soft else "solid"])


# The bat comes back to rest over a ball that lies there, and is solid only once the ball has gone.
func _under_the_bat() -> void:
	var bat: StaticBody3D = _run.get_node("Bat")
	_rest()
	_run.swing(false)
	await _ticks(ceili(0.2 * Engine.physics_ticks_per_second))
	var under := FlipperRun.along(FlipperRun.REST) * FlipperRun.LONG * 0.6
	_put(under, 0.0)
	_source.hold = {}
	await _ticks(ceili((FlipperRun.CYCLE_S + 0.3) * Engine.physics_ticks_per_second))
	var _soft := _t.eq("the bat does not close on a ball", bat.collision_layer, 0)
	_put(FlipperRun.PLATE, 0.0)
	await _ticks(3)
	var _solid := _t.eq("and is solid again when the ball is away", bat.collision_layer, 1)


# Real shots from the road at the drum on the hinge.
func _shot() -> void:
	Engine.physics_ticks_per_second = 90
	_rest()
	_by_shot = 0
	var drum := _run.to_global(Vector3(0.0, FlipperRun.FlipperView.DRUM_Y, 0.0))
	for k in roundi(SHOT_S * 90):
		_put(Vector3(-4.0, 0.0, -26.0), 0.0)
		var aim := drum - _camera.global_position
		_camera.snap(aim, atan2(aim.y, Vector2(aim.x, aim.z).length()))
		_source.hold = {"fire_held": true, "fire_pressed": true}
		await physics_frame
		if _swings > 0:
			break
	_source.hold = {}
	var _hit := _t.eq("a shot at the drum swings it", [_swings, _by_shot], [1, 1])


# A bolt of a turret or an item on the hinge does nothing, a player's in the same place swings it.
func _shot_by_itself() -> void:
	var hinge: StaticBody3D = _run.get_node("Hinge")
	var host: Combat = _ctx.spawner
	var bolts: Bolts = host.bolts
	for row: Array in [["persistent_actor", 0], ["item_proc", 0], ["weapon", 1]]:
		_rest()
		bolts.on_world_hit.call({"source": row[0], "dir": Vector3.FORWARD}, hinge, hinge.global_position, Vector3.BACK)
		var _same := _t.eq("a bolt of %s on the hinge: swings" % row[0], _swings, row[1])


# One machine in the bat's reach, too heavy first, then at the limit: only then is it thrown and hurt.
func _heavy_stands() -> void:
	Engine.physics_ticks_per_second = 60
	# The swing before is over before anything stands here.
	_rest()
	var host: Combat = _ctx.spawner
	var at := _run.to_global(FlipperRun.along(0.0) * FlipperRun.LONG * 0.6)
	var enemy: Enemy = host.spawn_enemy("chaser", _terrain.drop_point(at.x, at.z, 1.0))
	enemy.max_hp = 400.0
	enemy.hp = enemy.max_hp
	await _ticks(60)
	for row: Array in [["too heavy", FlipperRun.HEAVIEST + 0.1, false], ["just light enough", FlipperRun.HEAVIEST, true]]:
		_rest()
		enemy.weight = row[1]
		# Down on the ground, so that it does not walk off by itself.
		enemy.knockdown(5.0, Vector3.BACK, 0.01)
		await _ticks(10)
		var stood := enemy.global_position
		var whole := enemy.hp
		_run.swing(false)
		await _ticks(40)
		var moved := enemy.global_position.distance_to(stood)
		var goes: bool = row[2]
		var _right := _t.check("a machine %s is %s" % [row[0], "thrown and hurt" if goes else "neither moved nor hurt"],
			moved > 3.0 and enemy.hp < whole and _run.thrown == 1 if goes else moved < 0.5 and enemy.hp == whole and _run.thrown == 0,
			"moved %.2f m, lost %.1f" % [moved, whole - enemy.hp])
	enemy.queue_free()
