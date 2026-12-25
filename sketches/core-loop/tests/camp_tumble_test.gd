extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=600s

# The Dam's two scenes that throw a machine off its barrel, on a ball that is just there: the race on the slope and the
# crew at the canal. The ball is never pressed under the ground, a resting or slow one goes on as if it were alone, and
# a fast one loses no more than in a ram of the same machine standing.

# --scene=race or canal, --speed=, --hz= pick a part. PLANT --plant-solid -> red: no body gives way.

const CampWork := preload("res://src/combat/camp_work.gd")
const Acts := preload("res://src/combat/camp_acts.gd")

const RACE_BALL := Vector2(124.0, 170.0)
const RACE_SPEED := 30.0
const CANAL_LINE_X := 128.0
const CANAL_FROM_M := 75.0
const CANAL_SPEED := 15.0
const ALL_SPEEDS := [0.0, 5.0, 14.0, 26.0]
# Slower than this the ball does not ram.
const SLOW := 7.7
# When of the way down the ball is under the machine, and how far beside its line.
const MEETS := [0.5, 0.7, 0.85, 1.0]
const ASIDE := [0.0, 0.6]
const AIMS := 3
const AWAY := Vector3(60.0, 0.0, 0.0)
const AFTER_S := 0.3
# A resting ball may be nudged this much by a body that lands beside it.
const NUDGE := 1.0
const RAM_SLACK := 1.0

var scenes := ["race", "canal"]


func _suite() -> String:
	return "camp_tumble_test"


func _all() -> void:
	speeds = ALL_SPEEDS
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--scene="):
			scenes = [word.trim_prefix("--scene=")]
		elif word.begins_with("--speed="):
			speeds = [float(word.trim_prefix("--speed="))]
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for scene in scenes:
			var fall := await _ride(scene, {}, hz)
			_t.check("%d Hz, %s: the machine falls off its barrel" % [hz, scene], fall.machine.size() > hz / 2, "%d steps" % fall.machine.size())
			if fall.machine.size() <= hz / 2:
				continue
			for speed in speeds:
				await _under(scene, fall.machine, speed, hz)


func _under(scene: String, line: PackedVector3Array, speed: float, hz: int) -> void:
	var under := 0
	var cases := 0
	var most := 0.0
	var touched := 0
	var may := NUDGE if speed < SLOW else await _standing_ram(speed, hz) + RAM_SLACK
	for part in MEETS:
		for aside in ASIDE:
			var step := int(part * (line.size() - 1))
			var put := await _aim(line[step] + Vector3(aside, 0.0, 0.0), speed, step, hz)
			var alone: PackedVector3Array = (await _roll_alone(put, line.size() + int(AFTER_S * hz))).going
			var got := await _ride(scene, put, hz)
			var change := 0.0
			for i in mini(got.going.size(), alone.size()):
				change = maxf(change, (got.going[i] - alone[i]).length())
			cases += 1
			under += int(got.deepest > 0.0)
			touched += int(got.held > 0 or change > 0.1)
			most = maxf(most, change)
			print("FALL %d %s %.0f m/s meets=%.1f aside=%.1f deepest=%.2f change=%.2f held=%d" % [hz, scene, speed, part, aside, got.deepest, change, got.held])
	var label := "%d Hz, %s, ball at %.0f m/s: " % [hz, scene, speed]
	_t.check(label + "the machine comes down on it", touched > 0, "%d of %d" % [touched, cases])
	_t.check(label + "never under the ground", under == 0, "under in %d of %d" % [under, cases])
	_t.check(label + "the machine gives way", most <= may, "%.1f m/s, may %.1f" % [most, may])


func _ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, Tuning.RADIUS + 0.02)


# Where the ball starts so that the slope has brought it under `mark` in this step.
func _aim(mark: Vector3, speed: float, step: int, hz: int) -> Dictionary:
	var put := {"at": mark - Vector3(0.0, 0.0, speed * float(step) / hz), "speed": speed}
	for i in AIMS:
		var path: PackedVector3Array = (await _roll_alone(put, step + 1)).path
		put.at += (mark - path[step]) * Vector3(1.0, 0.0, 1.0)
	return put


func _roll_alone(put: Dictionary, steps: int) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	CampWork.clear(self)
	await physics_frame
	_game.player.reset_to(_ground(put.at), Vector3(0.0, 0.0, put.speed))
	var going := PackedVector3Array()
	var path := PackedVector3Array()
	for i in steps:
		await physics_frame
		going.append(_game.player.state.velocity)
		path.append(_game.player.ball_position())
	return {"going": going, "path": path}


# What a ram of a standing chaser changes at this speed, on the same slope.
func _standing_ram(speed: float, hz: int) -> float:
	var row: Dictionary = Acts.RACES.park_dam
	var at := _ground(Vector3(row.to.x, 0.0, row.to.y))
	var put := {"at": at, "speed": speed}
	var alone: PackedVector3Array = (await _roll_alone(put, hz)).going
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit("chaser"), at + Vector3(0.0, 30.0, 0.0))
	enemy.knockdown(2.0, Vector3.UP, 0.01)
	var stands := at + Vector3(0.0, 0.0, 4.0)
	enemy.global_position = Vector3(stands.x, _game.ctx.terrain.height(stands.x, stands.z) + enemy.half_height + 0.02, stands.z)
	enemy.velocity = Vector3.ZERO
	_game.player.reset_to(at, Vector3(0.0, 0.0, speed))
	var change := 0.0
	for i in hz:
		await physics_frame
		change = maxf(change, (_game.player.state.velocity - alone[i]).length())
	print("RAM %d %.0f m/s changes %.1f m/s" % [hz, speed, change])
	return change


# The whole scene as the park plays it. In the step its machine begins to fall the ball is put where `put` says, or far
# away, and everybody else is taken out.
func _ride(scene: String, put: Dictionary, hz: int) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	CampWork.clear(self)
	_game.player.set_frozen(false)
	await physics_frame
	var made := await _race() if scene == "race" else await _canal()
	var work: Node3D = made[0]
	var faller = null
	for i in 12 * hz:
		_push(Vector3(0.0, 0.0, 1.0) if scene == "race" else Vector3((CANAL_LINE_X - _game.player.shown_position().x) * 0.06, 0.0, 1.0).normalized(),
			RACE_SPEED if scene == "race" else CANAL_SPEED)
		await physics_frame
		for enemy in made[1]:
			if is_instance_valid(enemy) and not enemy.is_at_work() and work.works_on(enemy):
				# The last racer and the one on the canal's barrel are the ones that fall.
				if scene == "canal" or faller == null or enemy.global_position.z < faller.global_position.z:
					faller = enemy
		if faller != null:
			break
	var out := {"machine": PackedVector3Array(), "going": PackedVector3Array(), "deepest": -INF, "held": 0}
	if faller == null:
		return out
	for enemy in made[1]:
		if enemy != faller and is_instance_valid(enemy):
			enemy.free()
	faller.hp = 100000.0
	var spot := _ground(put.at) if not put.is_empty() else _ground(_game.player.shown_position() + AWAY)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, put.get("speed", 0.0)))
	var left := -1
	for i in 3 * hz:
		await physics_frame
		if not is_instance_valid(faller):
			break
		if left < 0 and work.works_on(faller):
			out.machine.append(faller.global_position)
		elif left < 0:
			left = int(AFTER_S * hz)
		var at: Vector3 = _game.player.ball_position()
		out.deepest = maxf(out.deepest, _game.ctx.terrain.height(at.x, at.z) - at.y)
		out.going.append(_game.player.state.velocity)
		out.held += int(_game.player.exceptions.holding(faller))
		if _trace:
			print("  %d ball %s going %s machine %s held %s" % [i, at - spot, out.going[-1], faller.global_position - at, _game.player.exceptions.holding(faller)])
		if left >= 0:
			left -= 1
			if left < 0:
				break
	return out


func _push(way: Vector3, speed: float) -> void:
	var at: Vector3 = _game.player.shown_position()
	var ground: float = _game.ctx.terrain.height(at.x, at.z)
	var next: float = _game.ctx.terrain.height(at.x + way.x, at.z + way.z)
	var sink: float = _game.player.state.velocity.y - 24.0 / Engine.physics_ticks_per_second
	_game.player.set_velocity_now(way * speed + Vector3.UP * (sink if at.y > ground + 1.6 else (next - ground) * speed))


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _race() -> Array:
	var row: Dictionary = Acts.RACES.park_dam
	var above: Vector3 = _ground(Vector3(RACE_BALL.x, 0.0, RACE_BALL.y))
	_game.player.reset_to(above)
	_game.player.set_frozen(true)
	await _wait(0.5)
	var pack := []
	for i in 2:
		pack.append(_game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(row.from.x + 4.0 * i - 2.0, row.from.y, 1.5)))
	var work = CampWork.line_up(row, pack, _game.ctx.root, _game.ctx.player, _game.ctx.terrain, _game.events)
	await _wait(1.0)
	_game.player.set_frozen(false)
	return [work, pack]


func _canal() -> Array:
	var row: Dictionary = Acts.POSTS.park_dam[0]
	_game.player.reset_to(_ground(Vector3(CANAL_LINE_X, 0.0, row.at.y - CANAL_FROM_M)))
	_game.player.set_frozen(true)
	await _wait(0.5)
	var pack := []
	for i in row.kinds.size():
		pack.append(_game.combat.spawn_enemy(row.kinds[i], _game.ctx.terrain.drop_point(row.at.x + 4.0 * i - 2.0, row.at.y, 1.5)))
	var work = CampWork.gather(pack, _game.ctx.root, _game.ctx.player, _game.ctx.terrain, _game.events, Vector3(row.way.x, 0.0, row.way.y), INF, Vector2.INF, row)
	await _wait(1.0)
	_game.player.set_frozen(false)
	return [work, pack]
