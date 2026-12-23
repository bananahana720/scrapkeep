extends SceneTree

# An attacking body sends one push, the one its attack asks for. A lunge or charge moves far
# faster than any walk, and the ball's solid contact with that body must not add a push of its
# own: a resting ball leaves at the attack's push and the attacker is not hurt by it, a rolling or
# crossing ball keeps its travel, and a fast ball still strikes the body it meets.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Roster := preload("res://src/combat/roster.gd")
const LevelGround := preload("res://tests/support/level_ground.gd")
const T := preload("res://tests/support/t.gd")

# What the crane turns after the ball in one step.
const TURN_DEG := 9.3
# The lift of the push and a tick of the slope.
const SLACK := 2.0
# What a lunge's push sends upward (chaser.gd).
const LUNGE_UP := 2.0
const WATCH_S := 2.0
# Closer than this an attack has no run at the ball.
const NEAREST := 4.0

var _t := T.new("attack_body_push_test")
var _game
var _spot := Vector3.ZERO
var _hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _boot()
	await _resting("chaser", Chaser.State.WINDUP, Chaser.SHOVE)
	await _resting("miniboss", Miniboss.State.CHARGE_BRACE, Miniboss.CHARGE_SHOVE)
	await _resting("rogue_skip", Rogue.State.WIND, Rogue.ATTACKS["haul"]["shove"])
	await _head_on()
	await _crossing()
	await _one_ram(13.0)
	await _one_ram(25.0)
	await _swung_gate()
	quit(_t.verdict())


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_game.run.events.player_hit.connect(func(_amount, _source): _hits += 1)
	for i in 3:
		await physics_frame
	_spot = LevelGround.near_spawn(_game.ctx.terrain)


# The attacker starts `away` metres from a ball held at rest until it winds up the attack of
# `warning`, chosen by its own behaviour, from far enough to run at it. Returns it at that tick,
# or null if it never does.
func _stage(kind: String, warning: int, away: float) -> Node3D:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in 90:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z + away, 3.5))
	enemy.hp = 100000.0
	_game.ctx.calm = false
	for i in 30 * Engine.physics_ticks_per_second:
		for other in get_nodes_in_group("enemy"):
			if other != enemy:
				other.free()
		var apart := _planar(enemy.global_position - at).length()
		# A ball just hit is immune to the next push, so wait for a warning it is open to.
		if enemy.state == warning and apart >= NEAREST and player.immune_left <= 0.0:
			_hits = 0
			return enemy
		# A slam leaves the body on the ball: hold the ball further off for what comes next.
		if apart < NEAREST and enemy.state != warning:
			var side := -1.0 if at.z > _spot.z - away * 0.5 else 1.0
			at = _game.ctx.terrain.drop_point(_spot.x, enemy.global_position.z + side * away, 1.05)
		player.reset_to(at)
		await physics_frame
	_t.check("%s: winds up its attack at a ball in front of it" % kind, false)
	enemy.free()
	return null


func _planar(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _resting(kind: String, warning: int, push: float) -> void:
	var enemy := await _stage(kind, warning, 8.0)
	if enemy == null:
		return
	var fastest := 0.0
	var rose := 0.0
	var whole: float = enemy.hp
	var from: Vector3 = _game.player.shown_position()
	for i in int(WATCH_S * Engine.physics_ticks_per_second):
		await physics_frame
		fastest = maxf(fastest, _planar(_game.player.state.velocity).length())
		rose = maxf(rose, _game.player.state.velocity.y)
		if _hits > 0 and _planar(_game.player.shown_position() - from).length() > 1.0:
			break
	_t.check("%s: the attack reaches the resting ball" % kind, _hits > 0)
	_t.check("%s: the ball leaves at the attack's push, %.0f m/s" % [kind, push], fastest > push * 0.5 and fastest <= push + SLACK, "fastest %.1f" % fastest)
	_t.check("%s: the attack does not hurt the attacker" % kind, is_equal_approx(enemy.hp, whole), "%.0f of %.0f" % [enemy.hp, whole])
	if kind == "chaser":
		_t.check("chaser: the ball is not thrown upward", rose <= LUNGE_UP + SLACK, "rose at %.1f m/s" % rose)
	enemy.free()


func _until_running(enemy: Node3D) -> void:
	for i in 4 * Engine.physics_ticks_per_second:
		if enemy.state == Chaser.State.LUNGE:
			return
		await physics_frame


func _head_on() -> void:
	var enemy := await _stage("chaser", Chaser.State.WINDUP, 8.0)
	if enemy == null:
		return
	await _until_running(enemy)
	var player = _game.player
	var toward: Vector3 = enemy.global_position - player.shown_position()
	var heading := Vector3(toward.x, 0.0, toward.z).normalized()
	# A body that the ram broke could push nothing, so this chaser stays standing.
	Roster.ROWS["chaser"]["outlasts_fast_ram"] = true
	player.set_velocity_now(heading * 25.0)
	var whole: float = enemy.hp
	var slowest := 25.0
	for i in int(0.4 * Engine.physics_ticks_per_second):
		await physics_frame
		slowest = minf(slowest, player.state.velocity.dot(heading))
	_t.check("head-on: the fast ball strikes the lunging body", enemy.hp < whole, "%.0f of %.0f" % [enemy.hp, whole])
	_t.check("head-on: and keeps going its way, less the push at most", slowest >= 25.0 - Chaser.SHOVE - SLACK, "slowest %.1f along its heading" % slowest)
	enemy.free()
	Roster.ROWS["chaser"].erase("outlasts_fast_ram")


# One contact is one ram, at the speed the ball brought to it. The chaser has its own health: the
# ball's two ways of striking a body differ by whether the next ram would beat it.
func _one_ram(speed: float) -> void:
	var enemy := await _stage("chaser", Chaser.State.WINDUP, 8.0)
	if enemy == null:
		return
	enemy.hp = enemy.max_hp
	await _until_running(enemy)
	var player = _game.player
	var rams: Array[float] = []
	var note := func(_body, kind: String, force: float):
		if kind == "ram":
			rams.append(force)
	player.struck.connect(note)
	var toward: Vector3 = enemy.global_position - player.shown_position()
	player.set_velocity_now(Vector3(toward.x, 0.0, toward.z).normalized() * speed)
	for i in int(0.5 * Engine.physics_ticks_per_second):
		await physics_frame
	player.struck.disconnect(note)
	_t.check("%.0f m/s into a lunge: one ram, at the speed the ball brought" % speed,
		rams.size() == 1 and absf(rams[0] - speed) <= SLACK, "rams %s" % [rams])
	if is_instance_valid(enemy):
		enemy.free()


# The ball crosses the lane so that both arrive at the same point together.
func _crossing() -> void:
	var enemy := await _stage("chaser", Chaser.State.WINDUP, 8.0)
	if enemy == null:
		return
	await _until_running(enemy)
	var player = _game.player
	var at: Vector3 = player.shown_position()
	var toward := at - enemy.global_position
	var lane := Vector3(toward.x, 0.0, toward.z).normalized()
	var heading := lane.cross(Vector3.UP).normalized()
	var meet: float = Vector2(toward.x, toward.z).length() - enemy.hit_reach()
	player.reset_to(at - heading * 14.0 * (meet / Chaser.LUNGE_SPEED))
	player.set_velocity_now(heading * 14.0)
	var slowest := 14.0
	for i in int(0.4 * Engine.physics_ticks_per_second):
		await physics_frame
		slowest = minf(slowest, player.state.velocity.dot(heading))
	_t.check("crossing: the lunge reaches the ball", _hits > 0)
	_t.check("crossing: the ball keeps its own heading's speed", slowest >= 14.0 - SLACK, "slowest %.1f across the lane" % slowest)
	enemy.free()


# The crane's gate hangs far out in front of it, so a turn on the spot sweeps it much faster than
# the body moves. It stands here without thinking and is turned as far as it turns in one step.
func _swung_gate() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in 90:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _game.combat.spawn_enemy("rogue_crane", _spot + Vector3(0.0, 2.0, 12.0))
	enemy.live = func(): return false
	enemy.hp = 100000.0
	enemy.fit_site(Rogue.SITE_FULL_M * Rogue.SCALE_MAX)
	var out := 0.0
	for id in enemy.get_shape_owners():
		out = maxf(out, -enemy.shape_owner_get_transform(id).origin.z)
	var body := at + Vector3(2.4, 0.0, out)
	body.y = _game.ctx.terrain.height(body.x, body.z) + enemy.half_height
	enemy.global_position = body
	enemy.rotation = Vector3.ZERO
	for i in 30:
		player.reset_to(at)
		await physics_frame
	enemy.rotation.y = deg_to_rad(TURN_DEG)
	var fastest := 0.0
	for i in 10:
		await physics_frame
		fastest = maxf(fastest, _planar(player.state.velocity).length())
	_t.check("swung gate: a resting ball %.1f m from the crane's centre is not thrown" % _planar(body - at).length(),
		fastest <= SLACK, "fastest %.1f" % fastest)
	enemy.free()
