extends SceneTree
# smoke: solo timeout=600s fixed-fps=360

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
const Tuning := preload("res://src/movement/tuning.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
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
# What a counted lunge leaves a standing ball with, along its lane.
const PUSHED_MIN := 3.0
const PUSHED_MAX := 8.0
# A step this far beyond the ball's own speed is something else moving it.
const STEP_SLACK := 0.05
# The most one step of a lunge may change the ball's speed along the ground.
const FLING_MAX := 8.0
# The hit is its own event: it can come before the bodies touch, on that step or after it.
const ORDERS := ["before the touch", "on the touch", "a step after the touch"]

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
	await _calm_hit()
	await _centred_shell()
	var hz := Engine.physics_ticks_per_second
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		for order in ORDERS:
			await _ordered(order, rate)
		await _in_turn(rate, false)
		for speed in [1.0, 4.0, 8.0]:
			await _rolling(speed, rate)
		await _from_behind(rate)
		await _own_shove(rate)
		await _no_fling(0.0, true, rate)
		await _no_fling(12.6, false, rate)
	await _in_turn(90, true)
	Engine.physics_ticks_per_second = hz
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
	physics_frame.connect(_keep_ground_quiet)
	_spot = LevelGround.near_spawn(_game.ctx.terrain)


# Ground beside a fight boils up under a ball that stays there for ten seconds, as this one does. Its hit
# would spend the stage's gap, and the blow under test would be refused.
func _keep_ground_quiet() -> void:
	if Engine.get_physics_frames() % Engine.physics_ticks_per_second == 0:
		_game.combat.boils.reset()


# A machine that came into a calm field needs no first look from the camera before it may strike.
func _spawn(kind: String, at: Vector3) -> Node3D:
	var calm: bool = _game.ctx.calm
	_game.ctx.calm = true
	var enemy = _game.combat.spawn_enemy(kind, at)
	_game.ctx.calm = calm
	return enemy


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
	var enemy = _spawn(kind, _game.ctx.terrain.drop_point(at.x, at.z + away, 3.5))
	enemy.hp = 100000.0
	_game.ctx.calm = false
	for i in 30 * Engine.physics_ticks_per_second:
		for other in get_nodes_in_group("enemy"):
			if other != enemy:
				other.free()
		var apart := _planar(enemy.global_position - at).length()
		# A ball just hit is immune to the next push, and a stopped one spends a second strike inside
		# the stage's gap, so wait for a warning it is open to.
		if enemy.state == warning and apart >= NEAREST and player.immune_left <= 0.0 and LandingBook.open():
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


# From this speed up the ball rams what it moves into.
func _ram_speed() -> float:
	return SpeedTier.MULTIPLES[SpeedTier.CRUISE] * _game.player.tuning.tier_cruise()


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


# A charge that runs through a standing ball, with its hit handed on when the case asks. A chaser's
# lunge halts short of a standing ball, so the miniboss's charge carries the three orders.
func _ordered(order: String, rate: int) -> void:
	var enemy := await _stage("miniboss", Miniboss.State.CHARGE_BRACE, 8.0)
	if enemy == null:
		return
	for i in rate * 4:
		if enemy.state == Miniboss.State.CHARGE:
			break
		await physics_frame
	var player = _game.player
	var lane: Vector3 = enemy.telegraph().dir
	var takers: Array = enemy.hit_player.get_connections()
	for taker in takers:
		enemy.hit_player.disconnect(taker["callable"])
	var given := [false]
	var touched := [false]
	var give := func():
		for taker in takers:
			taker["callable"].call(10.0, lane * Miniboss.CHARGE_SHOVE + Vector3.UP * LUNGE_UP)
		given[0] = true
	var on_touch := func(_body):
		touched[0] = true
		if order == ORDERS[1] and not given[0]:
			give.call()
	player.body().attacked.connect(on_touch)
	var since := 0
	var along := 0.0
	var was: Vector3 = enemy.global_position
	for i in rate:
		var step := _planar(enemy.global_position - was).length()
		was = enemy.global_position
		var gap: float = _planar(enemy.global_position - player.ball_position()).length() - enemy.radius - Tuning.RADIUS
		if not given[0] and ((order == ORDERS[0] and step > 0.0 and gap <= step) or (order == ORDERS[2] and touched[0])):
			give.call()
		await physics_frame
		if given[0] and touched[0]:
			since += 1
			if since == rate / 10:
				along = player.state.velocity.dot(lane)
				break
	player.body().attacked.disconnect(on_touch)
	var name := "%d Hz, hit %s" % [rate, order]
	_t.check("%s: the bodies touch and the hit lands" % name, given[0] and touched[0], "hit %s, touch %s" % [given[0], touched[0]])
	_t.check("%s: the ball is pushed along the lane" % name, along >= Miniboss.CHARGE_SHOVE * 0.5 and along <= Miniboss.CHARGE_SHOVE + SLACK,
		"%.1f m/s" % along)
	enemy.free()


# Three chasers take turns at one standing ball. `immune` holds off the push, so the lunge alone
# has to leave the ball clear.
func _in_turn(rate: int, immune: bool) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	_game.ctx.calm = true
	player.reset_to(_spot)
	for i in rate:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var units: Array[Node3D] = []
	for k in 3:
		var off := Vector3.BACK.rotated(Vector3.UP, TAU * k / 3.0) * 8.0
		var enemy = _spawn("chaser", _game.ctx.terrain.drop_point(at.x + off.x, at.z + off.z, 2.5))
		enemy.hp = 100000.0
		enemy.live = func(): return false
		units.append(enemy)
	_game.ctx.calm = false
	for k in 3:
		var enemy = units[k]
		for i in rate * 2:
			player.reset_to(at)
			if i > rate and player.immune_left <= 0.0:
				break
			await physics_frame
		if immune:
			player.grant_immunity(30.0)
		enemy.live = func(): return true
		var lane := Vector3.ZERO
		var ran := false
		for i in rate * 30:
			if enemy.state == Chaser.State.LUNGE:
				ran = true
				lane = enemy.telegraph().dir
				break
			player.reset_to(at)
			await physics_frame
		_hits = 0
		var along := 0.0
		var since := 0
		for i in rate:
			await physics_frame
			if _hits > 0:
				since += 1
				if since == rate / 10:
					along = player.state.velocity.dot(lane)
			if enemy.state != Chaser.State.LUNGE and (immune or since >= rate / 10):
				break
		enemy.live = func(): return false
		for i in rate / 2:
			await physics_frame
		var name := "%d Hz, chaser %d of 3%s" % [rate, k + 1, ", immune ball" if immune else ""]
		_t.check("%s: lunges" % name, ran)
		if not immune:
			_t.check("%s: its hit pushes the standing ball along the lane" % name,
				_hits == 1 and along >= PUSHED_MIN and along <= PUSHED_MAX, "%d hits, %.1f m/s" % [_hits, along])
		var inside := units.filter(func(u): return _planar(u.global_position - player.ball_position()).length() < u.radius + Tuning.RADIUS - 0.05)
		_t.check("%s: no attacker is left in the ball" % name, inside.is_empty(),
			"%s" % [inside.map(func(u): return "%.2f m" % _planar(u.global_position - player.ball_position()).length())])
	for enemy in units:
		enemy.free()


# A calm field, as in a dev yard, brings nobody new: a hit there still pushes.
func _calm_hit() -> void:
	var enemy := await _stage("chaser", Chaser.State.WINDUP, 8.0)
	if enemy == null:
		return
	_game.ctx.calm = true
	enemy.live = func(): return false
	var player = _game.player
	enemy.hit_player.emit(Chaser.DAMAGE, Vector3.RIGHT * Chaser.SHOVE)
	for i in Engine.physics_ticks_per_second / 10:
		await physics_frame
	_t.check("calm: a hit still pushes the standing ball", player.state.velocity.x >= PUSHED_MIN,
		"%.1f m/s" % player.state.velocity.x)
	_game.ctx.calm = false
	enemy.free()


# A lobbed shell that lands square on a standing ball pushes it too, not only up.
func _centred_shell() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _spawn("lobber", _game.ctx.terrain.drop_point(at.x + 14.0, at.z, 2.5))
	enemy.hp = 100000.0
	_game.ctx.calm = false
	for i in 30 * Engine.physics_ticks_per_second:
		if not get_nodes_in_group("enemy_shot").is_empty():
			break
		player.reset_to(at)
		await physics_frame
	_hits = 0
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		if _hits > 0:
			break
	for i in Engine.physics_ticks_per_second / 10:
		await physics_frame
	var speed := _planar(player.state.velocity).length()
	_t.check("a shell square on a standing ball pushes it along the ground", _hits > 0 and speed >= PUSHED_MIN,
		"%d hits, %.1f m/s" % [_hits, speed])
	enemy.free()


# The pace of a held ball on tick `i`: `roll`, with a quicker stir now and then. Only the first, before any
# warning, is fast enough to end a stop. The later ones stay below what calls a lunge off.
func _stirred(i: int, rate: int, roll: Vector3) -> Vector3:
	if i < 2:
		return Vector3(12.0, 0.0, 0.0)
	return Vector3(roll.length() + Chaser.QUICKER - 1.0, 0.0, 0.0) if i % (rate * 4 / 5) < 2 else roll


# A lunge begun at a ball that still rolls. Its body never carries the ball: no tick moves the ball
# farther than the ball's own speed does.
func _rolling(speed: float, rate: int) -> void:
	var player = _game.player
	for way in {"away": 0.0, "across": PI * 0.5, "toward": PI}.values():
		for enemy in get_nodes_in_group("enemy"):
			enemy.free()
		player.reset_to(_spot)
		var at: Vector3 = player.shown_position()
		var enemy = _spawn("chaser", _game.ctx.terrain.drop_point(at.x, at.z + 8.0, 2.5))
		enemy.hp = 100000.0
		var toward: Vector3 = at - enemy.global_position
		toward.y = 0.0
		var roll: Vector3 = toward.normalized().rotated(Vector3.UP, way) * speed
		_game.ctx.calm = false
		# Held where it is at its rolling speed, with a quick roll now and then so that it never
		# counts as a stopped one, until the machine lunges of its own accord.
		for i in rate * 30:
			if enemy.state == Chaser.State.LUNGE:
				break
			player.reset_to(at, _stirred(i, rate, roll))
			await physics_frame
		player.reset_to(at, roll)
		_hits = 0
		var lunged: bool = enemy.state == Chaser.State.LUNGE
		var was: Vector3 = player.shown_position()
		var before := speed
		var worst := 0.0
		for i in rate:
			await physics_frame
			var now := _planar(player.state.velocity).length()
			worst = maxf(worst, _planar(player.shown_position() - was).length() - maxf(before, now) / rate)
			was = player.shown_position()
			before = now
		_t.check("%d Hz, a lunge at a ball rolling %.0f m/s at %.0f deg: the body never carries it" % [rate, speed, rad_to_deg(way)],
			lunged and worst <= STEP_SLACK, "lunged %s, worst step %.2f m beyond its speed" % [lunged, worst])
		# A ball that stays on the lane is caught, not merely stopped short of.
		if way != PI * 0.5 or speed <= 1.0:
			_t.check("%d Hz, a lunge at a ball rolling %.0f m/s at %.0f deg: a ball still in its lane is hit" % [rate, speed, rad_to_deg(way)],
				_hits > 0, "%d hits" % _hits)
		enemy.free()


# A blow from behind takes a rolling ball to ramming speed. Neither the machine that gave it nor one
# beside that one is rammed with the speed; one truly in the ball's way is.
func _from_behind(rate: int) -> void:
	var player = _game.player
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	player.reset_to(_spot)
	var at: Vector3 = player.shown_position()
	var enemy = _spawn("chaser", _game.ctx.terrain.drop_point(at.x, at.z + 8.0, 2.5))
	enemy.hp = 100000.0
	var lane: Vector3 = at - enemy.global_position
	lane.y = 0.0
	lane = lane.normalized()
	var roll := lane * 5.0
	_game.ctx.calm = false
	for i in rate * 30:
		if enemy.state == Chaser.State.LUNGE:
			break
		player.reset_to(at, _stirred(i, rate, roll))
		await physics_frame
	var lunged: bool = enemy.state == Chaser.State.LUNGE
	# The machine walked while it chose its moment, and may have led a stir of the ball: the ball is
	# set on the lunge's own line, ahead of the machine.
	if lunged:
		lane = enemy.telegraph().dir
		roll = lane * 5.0
		var ahead: Vector3 = enemy.global_position + lane * 3.0
		at = _game.ctx.terrain.drop_point(ahead.x, ahead.z, at.y - _game.ctx.terrain.height(ahead.x, ahead.z))
	player.reset_to(at, roll)
	var others: Array = []
	var side := lane.cross(Vector3.UP)
	for off in [lane * -2.5 + side * 2.2, lane * 7.0]:
		var to: Vector3 = at + off
		var still = _spawn("chaser", _game.ctx.terrain.drop_point(to.x, to.z, 1.0))
		still.hp = 100000.0
		still.live = func(): return false
		others.append(still)
	# The bow only breaks what the ram would finish, so the one beside is nearly beaten.
	others[0].hp = 1.0
	var ids: Array = ([enemy] + others).map(func(unit): return unit.get_instance_id())
	var rammed: Array = []
	var note := func(body, _kind, _force): rammed.append(body.get_instance_id())
	player.struck.connect(note)
	_hits = 0
	var fastest := 0.0
	for i in rate:
		# The one beside stays within the bow's reach until the blow has landed.
		if _hits == 0 and is_instance_valid(others[0]):
			var to: Vector3 = player.shown_position() - lane * 0.5 + side * 2.2
			others[0].global_position = _game.ctx.terrain.drop_point(to.x, to.z, 1.0)
		await physics_frame
		fastest = maxf(fastest, _planar(player.state.velocity).length())
	player.struck.disconnect(note)
	var name := "%d Hz, a blow from behind" % rate
	_t.check("%s: lands and takes the ball to ramming speed" % name,
		lunged and _hits > 0 and fastest >= _ram_speed(), "%d hits, %.1f m/s" % [_hits, fastest])
	_t.check("%s: rams neither the attacker nor the one beside it" % name,
		not rammed.has(ids[0]) and not rammed.has(ids[1]), "attacker %s, beside %s" % [rammed.has(ids[0]), rammed.has(ids[1])])
	_t.check("%s: bowls over one that is in the way" % name, rammed.has(ids[2]), "%d strikes" % rammed.size())
	for unit in [enemy] + others:
		if is_instance_valid(unit):
			unit.free()


# A lunge met with no room to give way, the ball standing with its back to a wall or rolling head-on
# into the machine, never flings it within one step.
func _no_fling(speed: float, walled: bool, rate: int) -> void:
	var player = _game.player
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	player.reset_to(_spot)
	for i in rate:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _spawn("chaser", _game.ctx.terrain.drop_point(at.x, at.z + 8.0, 2.5))
	enemy.hp = 100000.0
	var lane: Vector3 = at - enemy.global_position
	lane.y = 0.0
	lane = lane.normalized()
	var wall: StaticBody3D = null
	if walled:
		wall = StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(8.0, 3.0, 1.0)
		shape.shape = box
		wall.add_child(shape)
		root.add_child(wall)
		wall.global_position = at + lane * (Tuning.RADIUS + box.size.z * 0.5)
	var roll := -lane * speed
	_game.ctx.calm = false
	for i in rate * 30:
		if enemy.state == Chaser.State.LUNGE:
			break
		var stir := speed > 0.0 and i % (rate * 4 / 5) < 2
		player.reset_to(at, Vector3(12.0, 0.0, 0.0) if stir else roll)
		await physics_frame
	player.reset_to(at, roll)
	var lunged: bool = enemy.state == Chaser.State.LUNGE
	_hits = 0
	var before := speed
	var worst := 0.0
	for i in rate:
		await physics_frame
		var now := _planar(player.state.velocity).length()
		worst = maxf(worst, absf(now - before))
		before = now
	var name := "%d Hz, a lunge at a ball %s" % [rate, "against a wall" if walled else "rolling %.1f m/s head-on" % speed]
	_t.check("%s: meets it and never flings it in one step" % name, lunged and _hits > 0 and worst <= FLING_MAX,
		"lunged %s, %d hits, worst step %.1f m/s" % [lunged, _hits, worst])
	enemy.free()
	if wall != null:
		wall.free()


# A blow that drags the ball at the one who dealt it brings it there at ramming speed, and that speed
# does not ram them.
func _own_shove(rate: int) -> void:
	var player = _game.player
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_game.ctx.calm = true
	player.reset_to(_spot)
	for i in rate:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _spawn("chaser", _game.ctx.terrain.drop_point(at.x, at.z + 4.0, 1.0))
	enemy.hp = 100000.0
	enemy.live = func(): return false
	var toward: Vector3 = enemy.global_position - at
	toward.y = 0.0
	var rammed: Array = []
	var note := func(body, _kind, _force): rammed.append(body)
	player.struck.connect(note)
	enemy.hit_player.emit(0.0, toward.normalized() * (player.tuning.tier_cruise() + 4.0))
	var fastest := 0.0
	var nearest := INF
	for i in rate:
		await physics_frame
		fastest = maxf(fastest, _planar(player.state.velocity).length())
		nearest = minf(nearest, _planar(enemy.global_position - player.ball_position()).length())
	player.struck.disconnect(note)
	var name := "%d Hz, a blow that drags the ball into its dealer" % rate
	_t.check("%s: brings it there at ramming speed" % name,
		fastest >= _ram_speed() and nearest <= enemy.radius + Tuning.RADIUS + 0.2,
		"%.1f m/s, nearest %.1f m" % [fastest, nearest])
	_t.check("%s: does not ram the dealer" % name, not rammed.has(enemy))
	_game.ctx.calm = false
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
	# The ball stood through the warning. The chaser takes it for one that crossed at this pace all along.
	enemy.read_pace = 14.0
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
	var enemy = _spawn("rogue_crane", _spot + Vector3(0.0, 2.0, 12.0))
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
