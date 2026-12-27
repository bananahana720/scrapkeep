extends RefCounted
## Drives the Dam's powerhouse the way a keyboard does: the view turns toward the next point of a
## line at a player's rate, forward is held and the ball strafes toward the point, with boost, jump or a
## slam pressed at named points.
## It reads what a driver would care about: speed on the way out, where the ball comes down, how
## fast it then rolls at the Warden, how long it takes to reach them and what broke on the way.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const TURN_RATE := 150.0
const REACH_M := 7.0
## A travel this far off the next point is worth a strafe.
const STRAFE_ABOVE_DEG := 2.0
## The Warden hangs on the dam face here; a ball this near it has arrived.
const WARDEN := Vector2(0.0, 590.0)
const ARRIVED_M := 32.0
## The roll out of a landing is read this long after touching down.
const ROLL_S := 0.5
const BREAKABLE: Array[String] = ["hall_door_west", "hall_door_out", "powerhouse_grate"]
## Speed lost is read on the roof from the bend's mouth on, and past the west wall as far as here. The
## roof reads the whole velocity, so climbing the bank is not a loss; past the wall only the level part
## counts, so coming down to land is not one either.
const BEND_Z := 504.0
const ROOF_Y := 12.0
const PAST_X := 60.0
## The hall's first door, the middle of its floor there, and the end of its channel outside the last door.
const HALL_X := 113.5
const HALL_DOOR_Z := 484.0
const LIP_X := 79.0


static func boot(tree: SceneTree) -> Node:
	StageLocks.active = false
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	tree.root.add_child(game)
	await tree.process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 120:
		await tree.physics_frame
	game.ctx.calm = true
	game.run.set_max_hp(99999.0)
	return game


## From here on the ball passes machines. One that happens to stand in the lane and survives the ram takes the ball from
## 24 m/s to 6, and each ram comes out a little different from run to run, which says nothing about the powerhouse.
static func let_ball_pass_machines(tree: SceneTree) -> void:
	tree.physics_frame.connect(func() -> void:
		for machine: CollisionObject3D in tree.get_nodes_in_group("enemy"):
			machine.collision_layer = 0)


## A line is {from: Vector2, speed, via: [[x, z, {key: true}], ...], seconds}. Keys are "boost",
## "jump", "slam" (pressed once, coming within reach of the point), "brake" and "coast" (held while
## heading there) and "follow", which looks where the ball is going instead of at the point, as a
## driver who only holds forward does. A line with "from_y" starts at that height, going level, instead of on the ground.
## One with "until_past" ends behind both bends and says nothing of the landing or the Warden.
static func drive(tree: SceneTree, game: Node, line: Dictionary) -> Dictionary:
	game.world.rebuild_pipe_works()
	game.world.rebuild_destructibles()
	# Hits add up across drives, and a dead ball is held where it is put.
	game.run.heal(game.run.max_hp)
	for i in 3:
		await tree.physics_frame
	var player = game.player
	var from: Vector2 = line.from
	var first: Array = line.via[0]
	var toward := (Vector2(first[0], first[1]) - from).normalized()
	var ground: float = game.ctx.terrain.height(from.x, from.y)
	var ahead: float = game.ctx.terrain.height(from.x + toward.x * 4.0, from.y + toward.y * 4.0)
	var at := Vector3(from.x, float(line.get("from_y", ground + 1.15)), from.y)
	var heading := Vector3(toward.x * 4.0, 0.0 if line.has("from_y") else ahead - ground, toward.y * 4.0).normalized()
	player.source.hold = {}
	player.reset_to(at, heading * float(line.speed))
	game.camera.snap(Vector3(toward.x, 0.0, toward.y))
	var rate := Engine.physics_ticks_per_second
	var out := {"exit_mps": 0.0, "exit_y": 0.0, "landing": Vector3.INF, "warden_s": -1.0, "warden_mps": 0.0,
		"past_mps": 0.0, "roll_mps": -1.0, "broke": [], "top_y": 0.0, "max_mps": 0.0, "min_mps": INF, "trace": [], "end": Vector3.ZERO, "stuck_s": 0.0, "lost": {}}
	var next := 0
	var ticks := 0
	var still := 0
	var landed_at := 0
	var arrived_at := 0
	var airborne := 0
	var pressed := {}
	var slam_wanted := false
	var slam_flew := false
	while ticks < int(float(line.get("seconds", 20.0)) * rate):
		at = player.ball_position()
		var velocity: Vector3 = player.state.velocity
		var point: Array = line.via[next]
		var goal := Vector2(point[0], point[1])
		var to_goal := goal - Vector2(at.x, at.z)
		var passed := to_goal.dot(Vector2(velocity.x, velocity.z)) < 0.0 and to_goal.length() < 30.0
		if (to_goal.length() < REACH_M or passed) and next < line.via.size() - 1:
			next += 1
			continue
		var keys: Dictionary = point[2] if point.size() > 2 else {}
		var want := atan2(-to_goal.x, -to_goal.y)
		if keys.has("follow") and Vector2(velocity.x, velocity.z).length() > 4.0:
			want = atan2(-velocity.x, -velocity.z)
		game.camera.yaw = rotate_toward(game.camera.yaw, want, deg_to_rad(TURN_RATE) / rate)
		var hold := {"move": Vector2(0, -1) if keys.has("brake") else (Vector2.ZERO if keys.has("coast") else Vector2(0, 1))}
		# Above cruise forward adds nothing and drowns a strafe held with it, so a driver aiming
		# somewhere lets go of forward and holds the strafe key alone.
		var planar := Vector2(velocity.x, velocity.z)
		if not keys.has("follow") and not keys.has("brake") and planar.length() > game.ctx.tuning.f("cruise"):
			var off := angle_difference(atan2(-planar.x, -planar.y), atan2(-to_goal.x, -to_goal.y))
			if absf(off) > deg_to_rad(STRAFE_ABOVE_DEG):
				hold["move"] = Vector2(-signf(off), 0.0)
		# Each press happens once, as the ball comes within reach of its point.
		if to_goal.length() < float(keys.get("within", 14.0)) and not pressed.has(next):
			pressed[next] = true
			if keys.has("boost"):
				hold["shift_pressed"] = true
			if keys.has("jump"):
				hold["jump_pressed"] = true
			slam_wanted = slam_wanted or keys.has("slam")
		# A slam is the brake held in the air; the brake held on the ground only brakes.
		# It is let go once the ball is down again.
		if slam_wanted and not player.state.grounded:
			hold["brake_held"] = true
			slam_flew = true
		elif slam_flew:
			slam_wanted = false
			slam_flew = false
		player.source.hold = hold
		await tree.physics_frame
		ticks += 1
		at = player.ball_position()
		var mps: float = player.state.velocity.length()
		out.max_mps = maxf(out.max_mps, mps)
		out.top_y = maxf(out.top_y, at.y)
		if ticks > rate:
			out.min_mps = minf(out.min_mps, mps)
		if ticks % (rate / 6) == 0:
			out.trace.append([snappedf(float(ticks) / rate, 0.01), at, mps, next, player.state.velocity])
		var stretch := ""
		if out.exit_mps == 0.0 and at.z >= BEND_Z and at.y > ROOF_Y:
			stretch = "roof"
		elif out.exit_mps > 0.0 and at.x > PAST_X:
			stretch = "out"
		if stretch != "":
			var held: Vector3 = player.state.velocity
			_read_loss(out.lost, stretch, held.length() if stretch == "roof" else Vector2(held.x, held.z).length(), at)
		# Out of the building: the first time the ball is west of its wall, south of its doors.
		if out.exit_mps == 0.0 and at.x < 99.0 and at.z > 484.0:
			out.exit_mps = mps
			out.exit_y = at.y
		# Behind both bends, where nothing of the building can take speed any more. Level, so a fall adds nothing.
		if out.exit_mps > 0.0 and out.past_mps == 0.0 and at.x <= PAST_X:
			out.past_mps = Vector2(player.state.velocity.x, player.state.velocity.z).length()
			if line.has("until_past"):
				break
		if out.exit_mps > 0.0 and out.landing == Vector3.INF:
			airborne = airborne + 1 if not player.state.grounded else 0
			if airborne == 0 and out.has("flew"):
				out.landing = at
			elif airborne > rate / 6:
				out["flew"] = true
			elif not out.has("flew") and at.x < 70.0:
				out.landing = at
		if out.landing != Vector3.INF and landed_at == 0:
			landed_at = ticks
		if landed_at > 0 and ticks == landed_at + int(ROLL_S * rate):
			var aim := (WARDEN - Vector2(at.x, at.z)).normalized()
			out.roll_mps = aim.dot(Vector2(player.state.velocity.x, player.state.velocity.z))
		if out.warden_s < 0.0 and Vector2(at.x, at.z).distance_to(WARDEN) <= ARRIVED_M:
			out.warden_s = float(ticks) / rate
			out.warden_mps = mps
			arrived_at = ticks
		# A ball that arrives in the air is followed until it has come down and rolled.
		if arrived_at > 0 and (out.roll_mps >= 0.0 or ticks - arrived_at > 2 * rate):
			break
		still = still + 1 if mps < 3.0 and ticks > rate else 0
		if still > rate:
			break
	out.stuck_s = float(still) / rate
	out.broke = BREAKABLE.filter(func(id): return game.ctx.destructibles.state_of(id) == "shattered")
	out.end = player.ball_position()
	return out


## A ball let go on the hall's middle at `from_z` with `mps` along it and no key held: how fast it gets, how long it
## takes from the first door to the channel's lip outside, and how long to the Warden's yard. -1 is never.
static func hall(tree: SceneTree, game: Node, from_z: float, mps: float) -> Dictionary:
	game.world.rebuild_pipe_works()
	game.world.rebuild_destructibles()
	for i in 3:
		await tree.physics_frame
	var player = game.player
	player.source.hold = {}
	var ground: float = game.ctx.terrain.height(HALL_X, from_z) + 1.15 if from_z < HALL_DOOR_Z else 2.0
	player.reset_to(Vector3(HALL_X, ground, from_z), Vector3(0.0, 0.0, mps))
	var rate := Engine.physics_ticks_per_second
	var out := {"top_mps": 0.0, "lip_s": -1.0, "yard_s": -1.0, "end": Vector3.ZERO}
	var door_at := -1
	for tick in 14 * rate:
		await tree.physics_frame
		var at: Vector3 = player.ball_position()
		if door_at < 0:
			if at.z < HALL_DOOR_Z:
				continue
			door_at = tick
		out.end = at
		var since := float(tick - door_at) / rate
		if out.lip_s < 0.0:
			out.top_mps = maxf(out.top_mps, player.state.velocity.length())
			if at.x < LIP_X:
				out.lip_s = since
		elif Vector2(at.x, at.z).distance_to(WARDEN) <= ARRIVED_M:
			out.yard_s = since
			break
	return out


static func describe_hall(d: Dictionary) -> String:
	return "lip after %.2f s, %.0f m/s at the fastest, yard after %.1f s, end (%.0f, %.0f, %.0f)" % [d.lip_s, d.top_mps, d.yard_s,
		d.end.x, d.end.y, d.end.z]


## The deepest fall of the speed below its best so far: what share, from what, to what and where.
static func _read_loss(lost: Dictionary, stretch: String, mps: float, at: Vector3) -> void:
	var held: Dictionary = lost.get_or_add(stretch, {"best": 0.0, "share": 0.0, "from": 0.0, "to": 0.0, "at": at})
	held.best = maxf(held.best, mps)
	var share: float = 1.0 - mps / maxf(held.best, 0.1)
	if share > held.share:
		held.merge({"share": share, "from": held.best, "to": mps, "at": at}, true)


static func describe_loss(d: Dictionary) -> String:
	var parts := PackedStringArray()
	for stretch: String in d.lost:
		var held: Dictionary = d.lost[stretch]
		parts.append("%s -%.0f%% %.0f>%.0f at (%.0f, %.0f, %.0f)" % [stretch, held.share * 100.0, held.from, held.to,
			held.at.x, held.at.y, held.at.z])
	return "; ".join(parts)


static func describe(name: String, d: Dictionary) -> String:
	var land: String = "-" if d.landing == Vector3.INF else "(%.0f, %.0f, %.0f)" % [d.landing.x, d.landing.y, d.landing.z]
	return "%-18s out %4.0f at y %4.0f, past %2.0f | down %-16s roll %3.0f | Warden %5.1f s at %3.0f m/s | max %3.0f | end (%.0f, %.0f, %.0f) | broke %s" % [
		name, d.exit_mps, d.exit_y, d.past_mps, land, d.roll_mps, d.warden_s, d.warden_mps, d.max_mps, d.end.x, d.end.y, d.end.z,
		", ".join(d.broke)]
