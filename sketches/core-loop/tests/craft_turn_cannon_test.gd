extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# The Cannon's first turn, both sides, on a flat floor in the real game.
# - "shoot to go": every shot throws the ball on along its own way, never slower, never past the launch
#   ceiling and never aside, and reaches about half as far;
# - "one big shot": rolling loads the gun, an early shot is feeble, a full one is far stronger, wider
#   and longer, and the next one starts empty again; at 60, 90 and 120 Hz.
# PLANT --plant-no-turn -> [rolling loads it at 60 Hz], [full, the shot has 6.0 times the damage at 60 Hz]: both sides are played without the turn

const CANNON := "remembered_cannon"
const KICK := "turn_c_kick"
const LOAD := "turn_c_load"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_cannon_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(CANNON)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(CANNON)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("The Cannon is owed a turn in world 2", CraftTurns.due(CANNON, 2), 1)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _kick(hz)
		await _load(hz)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [turn])
	_source.hold = {}
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_player.chain.reset()
	_player.abilities.refill()


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed


func _shoot() -> Dictionary:
	var before: int = _combat.volleys
	_source.press = {"fire_pressed": true, "fire_held": true}
	for i in roundi(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		if _combat.volleys > before:
			return _combat.last_shot
	return {}


func _kick(hz: int) -> void:
	await _take(KICK)
	await _roll(20.0)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _wait(1.0)
	var came: float = _player.planar_velocity().length()
	var last := came
	var worst := 0.0
	var most := 0.0
	var reach := INF
	for shot in 5:
		var rec := await _shoot()
		reach = minf(reach, float(rec.get("reach", INF)))
		last = _player.planar_velocity().length()
		for i in roundi(0.5 * hz):
			await physics_frame
			var now: float = _player.planar_velocity().length()
			worst = minf(worst, now - last)
			most = maxf(most, now)
			last = now
	_t.check("shooting makes it faster at %d Hz" % hz, most > came + 8.0 and last > came + 4.0, "came with %.1f, at most %.1f, left with %.1f" % [came, most, last])
	_t.check("no shot takes speed at %d Hz" % hz, worst > -1.0, "%.2f in one step" % worst)
	_t.check("not past the launch ceiling at %d Hz" % hz, most <= Augments.LAUNCH_CEILING + 0.5, "%.1f" % most)
	_t.check("not thrown aside at %d Hz" % hz, absf(_player.ball_position().x) < 1.0, "%.2f" % _player.ball_position().x)
	_t.check("the lane is short at %d Hz" % hz, reach <= Weapons.CANNON_LANE_REACH * Weapons.KICK_REACH + 0.01, "%.1f m" % reach)
	_source.hold = {}
	await _roll(0.0)
	await _wait(1.2)
	await _shoot()
	await _wait(0.2)
	_t.check("standing still it goes nowhere at %d Hz" % hz, _player.planar_velocity().length() < 1.0)


func _load(hz: int) -> void:
	await _take(LOAD)
	await _roll(0.0)
	await _wait(1.2)
	await _shoot()
	await _wait(1.2)
	var empty := (await _shoot()).duplicate()
	_t.check("a shot without rolling is feeble at %d Hz" % hz, _combat.lane_load() < 0.05)
	await _roll(30.0)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _wait(1.0)
	_t.check("rolling loads it at %d Hz" % hz, _combat.lane_load() > 0.25 and _combat.lane_load() < 0.75, "%.2f" % _combat.lane_load())
	await _wait(2.5)
	_t.check("until it is full at %d Hz" % hz, is_equal_approx(_combat.lane_load(), 1.0), "%.2f" % _combat.lane_load())
	var full := (await _shoot()).duplicate()
	for part in [["damage", 6.0], ["width_mult", 2.5], ["reach", 2.5]]:
		var was := float(empty.get(part[0], 1.0))
		var now := float(full.get(part[0], 0.0))
		_t.check("full, the shot has %s times the %s at %d Hz" % [part[1], part[0], hz], now >= was * part[1], "%.1f from %.1f" % [now, was])
	_t.check("then it is empty again at %d Hz" % hz, _combat.lane_load() < 0.1, "%.2f" % _combat.lane_load())
