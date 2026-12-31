extends "res://tests/machine_falls_on_ball_test.gd"
# guards: src/combat/enemy.gd _come_onto_ball _over_ball place_in_scene lod_slot_id
# smoke: solo fixed-fps=60 timeout=600s

# The Dam's two scenes that throw a machine off its barrel, on a ball that is just there: the race on the slope and the
# crew at the canal. The ball is never pressed into the ground. One too slow to ram where they meet goes on as if it were
# alone, and a faster one loses no more than in a ram of the same machine standing at that speed. The slopes are steep:
# a ball let go at rest may be at ram speed when it gets there, so the speed is read at the meeting.

# --scene=race or canal, --speed=, --hz= pick a part; what is not named stays this file's own. With --plant-solid no body
# gives way.
# PLANT --plant-solid

const CampWork := preload("res://src/combat/camp_work.gd")
const Acts := preload("res://src/combat/camp_acts.gd")
const Shares := preload("res://tests/support/shares.gd")
# One run of all of it takes too long. The names of the files, and the scene and clock rate each of them plays.
const SHARES := {
	"camp_tumble_test": ["race 90"],
	"camp_tumble_race_60_test": ["race 60"],
	"camp_tumble_race_120_test": ["race 120"],
	"camp_tumble_canal_60_test": ["canal 60"],
	"camp_tumble_canal_90_test": ["canal 90"],
	"camp_tumble_canal_120_test": ["canal 120"],
}

const RACE_BALL := Vector2(124.0, 170.0)
const RACE_SPEED := 30.0
const CANAL_LINE_X := 128.0
const CANAL_FROM_M := 75.0
const CANAL_SPEED := 15.0
const ALL_SPEEDS := [0.0, 5.0, 14.0, 26.0]
const SpeedTier := preload("res://src/movement/speed_tier.gd")
# So far the ball's middle may sink towards the ground it lies on, one radius under it.
const SINKS := 0.2
# When of the way down the ball is under the machine, and how far beside its line.
const MEETS := [0.5, 0.7, 0.85, 1.0]
const ASIDE := [0.0, 0.6]
const AIMS := 3
const AWAY := Vector3(60.0, 0.0, 0.0)
const AFTER_S := 0.3
# A resting ball may be nudged this much by a body that lands beside it.
const NUDGE := 1.0
const RAM_SLACK := 1.5
# The physics layer of the machines.
const MACHINES := 4
# The ram whose share of the ball's speed is the measure.
const RAM_SPEED := 14.0

var _ram_share := {}
var scenes := []


func _suite() -> String:
	return Shares.suite(self)


func _all() -> void:
	speeds = ALL_SPEEDS
	var file := _suite()
	if file == "camp_tumble_test":
		var parts := []
		for scene: String in ["race", "canal"]:
			for hz: int in [60, 90, 120]:
				parts.append("%s %d" % [scene, hz])
		Shares.check_whole(_t, SHARES, parts)
		var _one := _t.check("each file plays one part", SHARES.values().all(func(share: Array) -> bool: return share.size() == 1))
	var mine: String = SHARES[file][0]
	scenes = [mine.get_slice(" ", 0)]
	if rates.size() > 1:
		rates = [int(mine.get_slice(" ", 1))]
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
	var sunk := -INF
	var cases := 0
	var slow_most := 0.0
	var over := -INF
	var passed := 0.0
	var touched := 0
	if not _ram_share.has(hz):
		_ram_share[hz] = await _standing_ram(RAM_SPEED, hz) / RAM_SPEED
	for part in MEETS:
		for aside in ASIDE:
			var step := int(part * (line.size() - 1))
			var put := await _aim(line[step] + Vector3(aside, 0.0, 0.0), speed, step, hz)
			var alone: Dictionary = await _roll_alone(put, line.size() + int(AFTER_S * hz))
			var got := await _ride(scene, put, hz)
			var change := 0.0
			var meets := 0.0
			for i in mini(got.going.size(), alone.going.size()):
				var now: float = (got.going[i] - alone.going[i]).length()
				if change <= NUDGE and now > NUDGE:
					meets = alone.going[maxi(0, i - 1)].length()
				change = maxf(change, now)
			if change > NUDGE and (got.rams > 0) != (meets >= _game.ctx.tuning.f("cruise") * SpeedTier.MULTIPLES[SpeedTier.CRUISE]):
				print("CLASS %d %s %.0f m/s meets=%.2f aside=%.1f: %d rams at %.1f m/s, change %.2f, machine near %s" % [hz, scene, speed, part, aside, got.rams, meets, change, got.near])
			if got.rams > 0 and got.solid_rams == 0:
				# The machine gave way and the blow was only told, so the ball rolls on as it was.
				passed = maxf(passed, change)
			elif got.rams > 0:
				over = maxf(over, change - meets * _ram_share[hz])
			elif got.near:
				# A machine that never came near has changed nothing: that is the ground, on a fast ball in two rides.
				slow_most = maxf(slow_most, change)
			cases += 1
			under += int(got.deepest > 0.0)
			sunk = maxf(sunk, got.deepest - alone.deepest)
			touched += int(got.held > 0 or change > 0.1)
			print("FALL %d %s %.0f m/s meets=%.2f aside=%.1f deepest=%.2f change=%.2f held=%d rams=%d solid=%d at=%.1f sinks=%.2f" % [hz, scene, speed, part, aside, got.deepest, change, got.held, got.rams, got.solid_rams, meets, got.deepest - alone.deepest])
	var label := "%d Hz, %s, ball let go at %.0f m/s: " % [hz, scene, speed]
	_t.check(label + "the machine comes down on it", touched > 0, "%d of %d" % [touched, cases])
	_t.check(label + "never under the ground", under == 0, "under in %d of %d" % [under, cases])
	_t.check(label + "never pressed into it", sunk <= SINKS, "%.2f m deeper than alone" % sunk)
	_t.check(label + "a slow ball goes on as if it were alone", slow_most <= NUDGE, "%.1f m/s" % slow_most)
	_t.check(label + "a machine that gave way and was rammed changes nothing", passed <= NUDGE, "%.1f m/s" % passed)
	_t.check(label + "a fast one loses no more than in a ram", over <= RAM_SLACK, "%.1f m/s more" % over)


func _ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, Tuning.RADIUS + 0.02)


# Where the ball starts so that the slope has brought it under `mark` in this step.
func _aim(mark: Vector3, speed: float, step: int, hz: int) -> Dictionary:
	var put := {"at": mark - Vector3(0.0, 0.0, speed * float(step) / hz), "speed": speed}
	for i in AIMS:
		var path: PackedVector3Array = (await _roll_alone(put, step + 1)).path
		put.at += (mark - path[step]) * Vector3(1.0, 0.0, 1.0)
	return put


func _clear_but(one) -> void:
	for enemy in get_nodes_in_group("enemy"):
		if enemy != one:
			enemy.free()


func _roll_alone(put: Dictionary, steps: int) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	CampWork.clear(self)
	await physics_frame
	_game.player.reset_to(_ground(put.at), Vector3(0.0, 0.0, put.speed))
	var going := PackedVector3Array()
	var path := PackedVector3Array()
	var deepest := -INF
	# The park sends machines in meanwhile, and the ball ran into them.
	var ball: RigidBody3D = _game.player.body()
	var mask := ball.collision_mask
	ball.collision_mask = mask & ~MACHINES
	for i in steps:
		await physics_frame
		var at: Vector3 = _game.player.ball_position()
		going.append(_game.player.state.velocity)
		path.append(at)
		deepest = maxf(deepest, _game.ctx.terrain.height(at.x, at.z) - at.y)
	ball.collision_mask = mask
	return {"going": going, "path": path, "deepest": deepest}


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
	var out := {"machine": PackedVector3Array(), "going": PackedVector3Array(), "deepest": -INF, "held": 0, "rams": 0, "solid_rams": 0, "near": false}
	if faller == null:
		return out
	var count := func(enemy: Node3D, kind: String, _force: float):
		if enemy == faller and kind == "ram":
			out.rams += 1
			out.solid_rams += int(not _game.player.exceptions.holding(faller))
	_game.player.struck.connect(count)
	_clear_but(faller)
	faller.hp = 100000.0
	var spot := _ground(put.at) if not put.is_empty() else _ground(_game.player.shown_position() + AWAY)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, put.get("speed", 0.0)))
	var left := -1
	for i in 3 * hz:
		_clear_but(faller)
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
		out.near = out.near or not _game.player.exceptions.clear_of(faller)
		out.held += int(_game.player.exceptions.holding(faller))
		if _trace:
			print("  %d ball %s going %s machine %s held %s" % [i, at - spot, out.going[-1], faller.global_position - at, _game.player.exceptions.holding(faller)])
		if left >= 0:
			left -= 1
			if left < 0:
				break
	_game.player.struck.disconnect(count)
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
