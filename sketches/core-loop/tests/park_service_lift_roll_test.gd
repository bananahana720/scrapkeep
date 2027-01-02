extends "res://tests/park_hollow_lift_roll_test.gd"
# guards: src/world/contraptions.gd instantiate_landmark _build_spec
# guards: src/world/map_gorge.gd _specs
# smoke: solo fixed-fps=15 timeout=900s

# The dam's service_lift stays down until a ball rests on it (contraptions.gd WEIGHED_LIFT). A ball that rolls across goes
# on as over ground; a ball that rests goes up, gets off, and the plate comes down only when nobody is at it, level again.
# park_hollow_lift_roll_test.gd has the game set-up and the readers. park_tipple_lift_roll_test.gd and
# park_great_room_lift_roll_test.gd read the other two.
# Every roll is read against the same roll with the lift's collider off, so the plate answers for its own loss only.
# PLANT --plant-impatient -> [service_lift: straight +x at 14 m/s does not raise the plate], [service_lift: at 60 Hz moving faster starts the time again]: a ball at any speed counts as resting, and the crossings raise the plate.

# Where a crossing starts, short of the middle, and the speed it may lose over what the ground alone takes.
const OUT_M := 13.0
const LOSS_MPS := 0.3
const SPEEDS := [8.0, 11.0, 14.0, 20.0]
const RATES := [60, 90, 120]
# A lift is up or down within this.
const LEVEL_M := 0.02

var box: Dictionary
var contraptions
# How often the plate has said a ball is on it.
var told := 0


func _test_name() -> String:
	return "park_service_lift_roll_test"


func _lift() -> Array:
	return ["service_lift", 1, "park_dam", false]


func _aimed_by_a_ride() -> bool:
	return false


func _waiting_table(lift_id: String) -> void:
	contraptions = lift.get_parent()
	for l: Dictionary in contraptions.lifts:
		if l["body"] == lift:
			box = l
	_reader_controls(lift_id)
	game.events.world_fact.connect(func(kind: String, _at: Vector3): told += 1 if kind == "lift_weighed" else 0)
	if OS.get_cmdline_user_args().has("--plant-impatient"):
		box["weigh"]["slow_mps"] = 1000.0
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	t.check("%s rests level with nobody on it" % lift_id, _raised() < LEVEL_M and cycle.phase == SteamCycle.READY,
		"up %.2f m, phase %d" % [_raised(), cycle.phase])
	await _crossings(lift_id)
	await _clocks(lift_id)
	await _breath_over_a_roll(lift_id)
	await _ride_up(lift_id)


func _raised() -> float:
	return lift.global_position.y - (box["home"] as Vector3).y


func _top() -> float:
	return lift.global_position.y + _bounds_y(true)


func _flat() -> Vector3:
	return Vector3(lift.global_position.x, 0.0, lift.global_position.z)


func _planar(at: Vector3) -> float:
	return Vector2(at.x - lift.global_position.x, at.z - lift.global_position.z).length()


# One roll over the middle along `dir`, coasting unless `steer` says otherwise.
func _cross(dir: Vector3, speed: float, steer := {}) -> Dictionary:
	var player = game.player
	var start := _flat() - dir * OUT_M
	source.hold = {}
	game.camera.yaw = atan2(-dir.x, -dir.z)
	player.reset_to(Vector3(start.x, _ground(start) + Tuning.RADIUS + 0.05, start.z), dir * speed)
	var out := {"before": -1.0, "after": -1.0, "slowest": INF, "on_s": 0.0, "up": 0.0, "under": false, "shut": 0, "breathed": false}
	var told_before := told
	var hz := Engine.physics_ticks_per_second
	for i in int(OUT_M * 2.0 / 3.0 * hz):
		source.hold = steer
		player.grant_immunity(1.0)
		await physics_frame
		var at: Vector3 = player.ball_position()
		var now: float = player.planar_velocity().length()
		var s: float = (at - start).dot(dir)
		out["up"] = maxf(out["up"], _raised())
		out["shut"] = maxi(out["shut"], _shut())
		out["breathed"] = out["breathed"] or (box["haze"] as Node3D).visible
		out["under"] = out["under"] or _touch(at, null).has("under")
		if _planar(at) <= radius:
			out["slowest"] = minf(out["slowest"], now)
			out["on_s"] += 1.0 / hz
		if out["before"] < 0.0 and s >= OUT_M - radius - 1.0:
			out["before"] = now
		if s >= OUT_M + radius + 1.0:
			out["after"] = now
			break
	source.hold = {}
	out["told"] = told - told_before
	return out


# How many of the rim's marks are closed.
func _shut() -> int:
	return (box["closers"] as Array).filter(func(m: Node3D): return m.visible).size()


# Looking down from the sky finds the rock over a cave, so a hit far over the lift is looked for again from under it.
func _ground(at: Vector3) -> float:
	var y := super(at)
	if box.is_empty() or y <= (box["home"] as Vector3).y + 12.0:
		return y
	var floor_y: float = (box["home"] as Vector3).y
	var space := game.player.body().get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, floor_y + 12.0, at.z), Vector3(at.x, floor_y - 30.0, at.z))
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	return y if hit.is_empty() else float(hit.position.y)


# A fresh lift. The cycle is a new object after a reset.
func _fresh_lift() -> void:
	contraptions.reset()
	cycle = box["cycle"]


# The same roll over the ground the plate lies in, with the lift taking no weight.
func _bare(dir: Vector3, speed: float, steer := {}) -> Dictionary:
	var layer := lift.collision_layer
	var weigh: float = box["weigh"]["slow_mps"]
	box["weigh"]["slow_mps"] = 0.0
	lift.collision_layer = 0
	await physics_frame
	var out := await _cross(dir, speed, steer)
	lift.collision_layer = layer
	box["weigh"]["slow_mps"] = weigh
	await physics_frame
	return out


# Whether the ground alone lets a ball cross this lane without slowing to a rest.
func _crosses(bare: Dictionary) -> bool:
	return bare["after"] >= 0.0 and bare["slowest"] > 4.0 + LOSS_MPS


func _judge(lift_id: String, what: String, dir: Vector3, speed: float, steer := {}) -> void:
	_fresh_lift()
	var bare := await _bare(dir, speed, steer)
	if not _crosses(bare):
		print("  | %s | %s | %.0f | the ground there does not let a ball cross: %.2f -> %.2f, slowest %.2f |" % [lift_id, what, speed,
			bare["before"], bare["after"], bare["slowest"]])
		return
	_fresh_lift()
	for i in 2:
		await physics_frame
	var roll := await _cross(dir, speed, steer)
	print("  | %s | %s | %.0f | %.2f -> %.2f | %.2f -> %.2f | %.2f | %.2f | %.2f |" % [lift_id, what, speed, roll["before"], roll["after"],
		bare["before"], bare["after"], roll["slowest"], roll["on_s"], roll["up"]])
	t.check("%s: %s at %.0f m/s does not raise the plate" % [lift_id, what, speed], roll["up"] < LEVEL_M and not roll["under"],
		"up %.2f m, under %s" % [roll["up"], roll["under"]])
	t.check("%s: %s at %.0f m/s gets no answer from the plate" % [lift_id, what, speed], roll["shut"] == 0 and roll["told"] == 0,
		"%d marks closed, said %d times" % [roll["shut"], roll["told"]])
	var lost: float = roll["before"] - roll["after"]
	var ground_lost: float = bare["before"] - bare["after"]
	t.check("%s: %s at %.0f m/s loses no more on the plate than on the ground" % [lift_id, what, speed],
		roll["after"] >= 0.0 and lost <= ground_lost + LOSS_MPS, "lost %.2f, ground %.2f m/s" % [lost, ground_lost])


func _crossings(lift_id: String) -> void:
	print("  | lift | way | m/s | before -> after on the plate | on the ground | slowest on it | s on it | plate up m |")
	for speed: float in SPEEDS:
		await _judge(lift_id, "straight -z", Vector3.FORWARD, speed)
		await _judge(lift_id, "straight +x", Vector3.RIGHT, speed)
	await _judge(lift_id, "slow curve", Vector3.FORWARD, 6.0, {"move": Vector2(0.6, 1.0)})
	# One after another with the lift left as the last one found it.
	for speed: float in [14.0, 20.0]:
		var worst := 0.0
		var up := 0.0
		var crossed := 0
		_fresh_lift()
		for k in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
			var bare := await _bare(dir, speed)
			if not _crosses(bare):
				continue
			crossed += 1
			var roll := await _cross(dir, speed)
			up = maxf(up, roll["up"])
			var more: float = (roll["before"] - roll["after"]) - (bare["before"] - bare["after"])
			worst = maxf(worst, INF if roll["after"] < 0.0 else more)
		print("  | %s | eight rolls | %.0f | %d of 8 lanes cross | worst loss over the ground's %.2f m/s | plate up %.2f |" % [lift_id, speed, crossed, worst, up])
		t.check("%s: eight rolls at %.0f m/s never raise it and lose no more than on the ground" % [lift_id, speed],
			crossed >= 4 and up < LEVEL_M and worst <= LOSS_MPS, "up %.2f m, %.2f m/s over" % [up, worst])


# A fresh lift with the ball well off it.
func _cleared() -> void:
	var clear := _flat() + Vector3.BACK * OUT_M
	game.player.reset_to(Vector3(clear.x, _ground(clear) + Tuning.RADIUS + 0.05, clear.z))
	await physics_frame
	_fresh_lift()


# Puts the ball at rest on the middle of the plate.
func _set_down() -> void:
	game.player.reset_to(Vector3(lift.global_position.x, _top() + Tuning.RADIUS + 0.02, lift.global_position.z))


# Seconds from now until the plate fires, or -1.
func _until_fired(limit: float) -> float:
	var hz := Engine.physics_ticks_per_second
	for i in roundi(limit * hz):
		game.player.grant_immunity(1.0)
		await physics_frame
		if cycle.phase == SteamCycle.FIRING:
			return float(i + 1) / hz
	return -1.0


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		game.player.grant_immunity(1.0)
		await physics_frame


func _clocks(lift_id: String) -> void:
	var was := Engine.physics_ticks_per_second
	var need: float = box["weigh"]["rest_s"]
	source.hold = {}
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _cleared()
		await _wait(0.2)
		_set_down()
		var took := await _until_fired(3.0)
		await _cleared()
		_set_down()
		await _wait(need * 0.7)
		game.player.reset_to(game.player.ball_position(), Vector3.RIGHT * 6.0)
		await _wait(0.05)
		_set_down()
		var again := await _until_fired(3.0)
		print("  %s at %d Hz: rests %.3f s and goes; after moving off again %.3f s" % [lift_id, hz, took, again])
		await _taking_hold(lift_id, hz, need)
		await _breathing(lift_id, hz)
		t.check("%s: at %d Hz a resting ball is taken after %.1f s" % [lift_id, hz, need], took >= need - 2.0 / hz and took <= need + 0.25, "%.3f s" % took)
		t.check("%s: at %d Hz moving faster starts the time again" % [lift_id, hz], again >= need - 2.0 / hz, "%.3f s" % again)
	Engine.physics_ticks_per_second = was
	await _cleared()
	await _wait(0.2)
	# A ball that rolls on and brakes to a stop.
	var start := _flat() - Vector3.FORWARD * OUT_M
	game.camera.yaw = 0.0
	game.player.reset_to(Vector3(start.x, _ground(start) + Tuning.RADIUS + 0.05, start.z), Vector3.FORWARD * 8.0)
	var braked := false
	for i in 8 * Engine.physics_ticks_per_second:
		source.hold = {"brake_held": true} if _planar(game.player.ball_position()) < radius * 0.6 else {}
		await physics_frame
		braked = braked or cycle.phase == SteamCycle.FIRING
	source.hold = {}
	t.check("%s: a ball that brakes to a stop on it is taken up" % lift_id, braked, "phase %d, ball %.1f m out" % [cycle.phase, _planar(game.player.ball_position())])


# A ball set down is answered at once, and the rim closes mark by mark until the plate goes.
func _taking_hold(lift_id: String, hz: int, need: float) -> void:
	await _cleared()
	await _wait(0.2)
	var was_told := told
	_set_down()
	for i in 3:
		await physics_frame
	var gave: float = -(box["plate"] as Node3D).position.y
	var seen := [_shut()]
	for i in 3:
		await _wait(need * 0.25)
		seen.append(_shut())
	await _until_fired(1.0)
	seen.append(_shut())
	var marks: int = (box["closers"] as Array).size()
	print("  %s at %d Hz: plate gave %.3f m in 3 ticks, marks closed %s of %d" % [lift_id, hz, gave, seen, marks])
	t.check("%s: at %d Hz the plate gives at once and says so once" % [lift_id, hz], gave > 0.01 and told - was_told == 1, "%.3f m, said %d times" % [gave, told - was_told])
	t.check("%s: at %d Hz the rim closes piece by piece and is whole as it goes" % [lift_id, hz], seen[0] < seen[1] and seen[1] < seen[2]
		and seen[2] < seen[3] and seen[3] < marks and seen[4] == marks, str(seen))


# Breaths in 11 s with the ball `away` metres off, held high so that the ground does not matter.
func _breaths(away: float) -> Array:
	var at := _flat() + Vector3.BACK * away
	var height: float = lift.global_position.y + 60.0
	_fresh_lift()
	var starts := []
	var was := false
	for i in 11 * Engine.physics_ticks_per_second:
		game.player.reset_to(Vector3(at.x, height, at.z))
		await physics_frame
		var now: bool = (box["haze"] as Node3D).visible
		if now and not was:
			starts.append(float(i) / Engine.physics_ticks_per_second)
		was = now
	return starts


func _breathing(lift_id: String, hz: int) -> void:
	var near := await _breaths(20.0)
	var far := await _breaths(60.0)
	var apart: float = near[1] - near[0] if near.size() > 1 else 0.0
	print("  %s at %d Hz: breaths at %s s with a ball 20 m off, %d with it 60 m off" % [lift_id, hz, near, far.size()])
	t.check("%s: at %d Hz a resting plate breathes every 3 to 4 s for a near ball, not for a far one" % [lift_id, hz],
		near.size() >= 3 and apart >= 3.0 and apart <= 4.0 and far.is_empty(), "%s, far %s" % [near, far])


# A breath that starts under a rolling ball changes nothing about its roll.
func _breath_over_a_roll(lift_id: String) -> void:
	_fresh_lift()
	var bare := await _bare(Vector3.RIGHT, 14.0)
	_fresh_lift()
	for i in 2:
		await physics_frame
	box["breath"] = 3.499
	var roll := await _cross(Vector3.RIGHT, 14.0)
	t.check("%s: a breath under a rolling ball does not move it" % lift_id, roll["breathed"] and roll["up"] < LEVEL_M
		and absf(roll["after"] - bare["after"]) < 0.05, "breathed %s, %.2f m/s against %.2f" % [roll["breathed"], roll["after"], bare["after"]])
	_fresh_lift()


# Whether a zip takes the rider off at the top, so it never stands on the raised plate.
func _zips_away() -> bool:
	return false


# Sets a ball down and waits for the plate to start up.
func _send_up() -> float:
	await _cleared()
	await _wait(0.2)
	_set_down()
	return await _until_fired(3.0)


# The rider is thrown over the plate, comes down on it, and rolls off.
func _rider_stays(lift_id: String, rise: float, floor_y: float) -> void:
	await _wait(7.0)
	var at: Vector3 = game.player.ball_position()
	t.check("%s: carries the ball up and waits under it" % lift_id, at.y - floor_y >= rise - 1.0 and _raised() >= rise - LEVEL_M,
		"ball up %.1f, plate up %.1f of %.0f" % [at.y - floor_y, _raised(), rise])
	game.camera.yaw = 0.0
	var off := false
	for i in 6 * Engine.physics_ticks_per_second:
		source.hold = {"move": Vector2(0.0, 1.0)}
		game.player.grant_immunity(1.0)
		await physics_frame
		if _planar(game.player.ball_position()) > radius + 0.6:
			off = true
			break
	source.hold = {}
	t.check("%s: the rider rolls off at the top" % lift_id, off, "%.1f m out" % _planar(game.player.ball_position()))


func _rider_zips(lift_id: String, rise: float, floor_y: float) -> void:
	# The rider is thrown over the plate, comes down on it, and rolls through the hoop beside it: a cable takes a ball only
	# through its hoop (src/world/cable_hoop.gd).
	var top := _flat() + Vector3.UP * (floor_y + rise)
	var cable: Dictionary = {}
	for c: Dictionary in game.world.contraptions[game.run.stage].cables:
		if cable.is_empty() or (c["from"] as Vector3).distance_to(top) < (cable["from"] as Vector3).distance_to(top):
			cable = c
	var way: Vector3 = cable["to"] - cable["from"]
	game.camera.yaw = atan2(-way.x, -way.z)
	var peak := floor_y
	for i in 10 * Engine.physics_ticks_per_second:
		var landed: bool = game.player.state.grounded and game.player.ball_position().y >= floor_y + rise - 1.5
		if landed:
			source.hold = {"move": Vector2(0.0, 1.0)}
		game.player.grant_immunity(1.0)
		await physics_frame
		peak = maxf(peak, game.player.ball_position().y)
		if game.world.ride != null and _planar(game.player.ball_position()) > radius + LOSS_MPS:
			break
	source.hold = {}
	t.check("%s: carries the ball to the top, where a zip takes it" % lift_id, peak - floor_y >= rise - 1.5
		and game.world.ride != null and _planar(game.player.ball_position()) > radius + LOSS_MPS,
		"up %.1f of %.0f, ride %s, %.1f m out" % [peak - floor_y, rise, game.world.ride != null, _planar(game.player.ball_position())])
	for i in 30 * Engine.physics_ticks_per_second:
		if game.world.ride == null:
			break
		game.player.grant_immunity(1.0)
		await physics_frame


func _ride_up(lift_id: String) -> void:
	var rise := float(box["spec"]["rise"])
	var took := await _send_up()
	var floor_y: float = game.player.ball_position().y
	t.check("%s: a resting ball fires it" % lift_id, took > 0.0, "phase %d" % cycle.phase)
	if _zips_away():
		await _rider_zips(lift_id, rise, floor_y)
	else:
		await _rider_stays(lift_id, rise, floor_y)
	# Sent up again, with the ball put down beside the foot the moment it starts.
	t.check("%s: a resting ball fires it again" % lift_id, await _send_up() > 0.0, "phase %d" % cycle.phase)
	# The second ball holds its brake, so it stays beside the foot on any slope.
	source.hold = {"brake_held": true}
	var beside := _flat() + Vector3.BACK * (radius + Tuning.RADIUS + 0.3)
	var by_foot := Vector3(beside.x, _ground(beside) + Tuning.RADIUS + 0.05, beside.z)
	game.player.reset_to(by_foot)
	await _wait(cycle.rise)
	var lowest := INF
	var struck := false
	for i in 4 * Engine.physics_ticks_per_second:
		game.player.grant_immunity(1.0)
		await physics_frame
		lowest = minf(lowest, _raised())
		struck = struck or _touch(game.player.ball_position(), null).has("under")
	t.check("%s: stays up while a ball is beside its edge" % lift_id, lowest >= rise - LEVEL_M and not struck,
		"lowest %.1f m, struck from above %s" % [lowest, struck])
	var clear := _flat() + Vector3.BACK * OUT_M
	var away := Vector3(clear.x, _ground(clear) + Tuning.RADIUS + 0.05, clear.z)
	game.player.reset_to(away)
	await _wait(cycle.hold + cycle.sink * 0.5)
	var half := _raised()
	game.player.reset_to(by_foot)
	await _wait(1.5)
	t.check("%s: stops on its way down for a ball beside it" % lift_id, half > LEVEL_M and half < rise - LEVEL_M
		and absf(_raised() - half) < 1.0 and not _touch(game.player.ball_position(), null).has("under"), "%.1f then %.1f m" % [half, _raised()])
	game.player.reset_to(away)
	await _wait(cycle.hold + cycle.sink + 0.5)
	source.hold = {}
	t.check("%s: comes down empty and ends level" % lift_id, absf(_raised()) < LEVEL_M and cycle.phase == SteamCycle.READY,
		"up %.2f m, phase %d" % [_raised(), cycle.phase])
