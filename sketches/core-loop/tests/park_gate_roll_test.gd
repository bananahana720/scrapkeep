extends SceneTree
# smoke: solo fixed-fps=15

# Parallel rolls on the real park colliders. Players collide with the world, not one another.
# Run with -- --gate-hz=60 or 120 for the other physics clocks. No launches, jumps or grapples.
# The gates are told what the game tells them (build.gd): that play goes on, and where the player steers.
# PLANT --plant-shut -> [park_dam 0.00 3 gates], gates that never open

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Gates := preload("res://src/build/reward_gates.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Run := preload("res://src/core/run_state.gd")
const Game := preload("res://src/game.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Warden := preload("res://src/combat/warden.gd")
const Swarm := preload("res://src/combat/warden_swarm.gd")
const Posture := preload("res://src/combat/boss_posture.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const HoistRig := preload("res://src/combat/pit_hoist_rig.gd")
const ShaftDraft := preload("res://src/world/shaft_draft.gd")
const IDS := ["rivet_plating", "pylon_capacitor", "grapple_coil"]
const MASSES := [0.0, 5046.25]
const STARTS := 8
const RADIUS := 18.0
const GRAVITY := 26.0
const BRAKE_M := 3.0
const BRAKE_S := 0.5

var t := T.new("park_gate_roll_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var draw := ParkTerrain.draw_regions
	ParkTerrain.draw_regions = false
	var original_hz := Engine.physics_ticks_per_second
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--gate-hz="):
			var rate := int(arg.get_slice("=", 1))
			assert(rate in [60, 90, 120])
			Engine.physics_ticks_per_second = rate
	print("gate roll Hz=", Engine.physics_ticks_per_second)
	for row in Parks.DEFS:
		var world := Node3D.new()
		root.add_child(world)
		world.add_child(Camera3D.new())
		var terrain := Terrain.new({"DEFS": [row]})
		terrain.build(world)
		terrain.use(1)
		await physics_frame
		await _park(terrain, world)
		world.queue_free()
		await process_frame
		await process_frame
	Engine.physics_ticks_per_second = original_hz
	ParkTerrain.draw_regions = draw
	quit(t.verdict())


func _player(world: Node, mass: float, at: Vector3) -> Player:
	var events := Events.new()
	world.add_child(events)
	var run := Run.new(events)
	run.mass = mass
	var player := Player.new()
	world.add_child(player)
	player.setup(Tuning.new(), events, at)
	player.source = Intent.Scripted.new()
	player.mass_of = func(): return run.mass
	player.heft_of = run.heft
	player.set_process(false)
	return player


# Roll through the narrow channels in the approach, heading into each former pinch.
func _channels(terrain, world) -> void:
	var starts := {
		Vector3.BACK: [Vector2(189, -324), Vector2(24.9, -306.2), Vector2(-111, -280), Vector2(-73, -100), Vector2(75, -14), Vector2(-76, 74)],
		Vector3.FORWARD: [Vector2(-475, -586), Vector2(-347, -572)],
		Vector3.LEFT: [Vector2(124, -365), Vector2(-142, -273), Vector2(-28, -115), Vector2(-136, 183)],
		Vector3.RIGHT: [Vector2(-50, -375)],
	}
	var rows := []
	for direction: Vector3 in starts:
		for start: Vector2 in starts[direction]:
			var at: Vector3 = terrain.drop_point(start.x, start.y, 1.05)
			for mass in MASSES:
				var ball := _player(world, mass, at)
				ball.source.hold.move = Vector2(direction.x, -direction.z)
				rows.append({"ball": ball, "at": at, "direction": direction, "mass": mass})
	for tick in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	var blocked := []
	for row in rows:
		var travel: Vector3 = row.ball.shown_position() - row.at
		if travel.dot(row.direction) < 8.0:
			blocked.append([row.at, row.mass, travel])
		row.ball.queue_free()
	t.check("roll out of %d tube approaches" % rows.size(), blocked.is_empty(), str(blocked))


func _flood() -> float:
	var locks := StageLocks.active
	StageLocks.active = false
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	var player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for k in 2000:
		await physics_frame
		if k > 40 and game.ctx.terrain.is_ready(4):
			break
	var w = game.flow.warden
	for k in 900:
		if is_instance_valid(w) and w.mount_driver.caisson != null:
			break
		await physics_frame
	var floor_y := -INF
	if t.check("park sinkhole uses the caisson", is_instance_valid(w) and w.mount_driver.caisson != null):
		var driver = w.mount_driver
		var fight = driver.caisson
		game.ctx.run.mass = MASSES[1]
		var start: Vector3 = game.ctx.terrain.drop_point(fight.centre.x, fight.centre.z, 1.05)
		player.reset_to(start, Vector3.ZERO)
		player.source.hold.move = Vector2.ZERO
		for k in 5:
			await physics_frame
		# The combat door scales damage after the posture verdict. Double the penultimate
		# hit as impact_force_2x does, then leave the ball on the rising floor.
		for k in Posture.CHUNKS - 1:
			w.open_guard(4.5)
			await physics_frame
			var hit: Dictionary = w.judge_hit("ram", 1000.0, true, 3)
			if k == Posture.CHUNKS - 2:
				hit.dealt *= 2.0
			w.on_struck("ram", hit.part, hit)
			w.take_damage(hit.dealt)
			if k == Posture.CHUNKS - 2:
				t.check("double damage kills with a chunk left", w.is_dead() and w.chunks_left() == 1)
			await physics_frame
		for k in 15 * Engine.physics_ticks_per_second:
			await physics_frame
		var at: Vector3 = player.shown_position()
		var rim: Vector2 = game.ctx.terrain.map().gate_slots[0].at
		var height: float = game.ctx.terrain.height(rim.x, rim.y)
		t.check("occupied floor reaches the gallery without a toss", driver.lifts == 0 and absf(at.y - Tuning.RADIUS - height) < 0.1,
			"ball %s floor %.2f rim %.2f lifts %d" % [at, driver.pool_floor, height, driver.lifts])
		floor_y = driver.pool_floor
	game.queue_free()
	await process_frame
	await process_frame
	StageLocks.active = locks
	return floor_y


func _park(terrain, world) -> void:
	var m = terrain.map()
	var center: Vector2 = m.beacon
	var spec: Dictionary = m.warden_spec()
	var floor_y := -INF
	if spec.mounting == Swarm.SINKHOLE:
		await _channels(terrain, world)
		floor_y = await _flood()
	# Two offers use the outer sockets of a three-slot row. At a single socket the
	# pair instead straddles the centre, so those are two more distinct approaches.
	var counts := [3, 2] if m.gate_slots.size() == 1 else [3]
	var rows := []
	for mass in MASSES:
		for i in STARTS:
			var start := center + Vector2.from_angle(i * TAU / STARTS) * RADIUS
			var at: Vector3 = terrain.drop_point(start.x, start.y, 1.05)
			at.y = maxf(at.y, floor_y + 1.05)
			for count in counts:
				for gate in count:
					rows.append(_approach(world, terrain, at, mass, count, gate))
	# The open shaft is part of the terrain and has its own air, which lifts a ball out of it.
	# The ramps belong to the rig left behind when the Warden dies.
	if spec.has("skips"):
		var anchor: Array = spec.anchor
		var home := Vector3(anchor[0], anchor[1], anchor[2])
		var hoist := Hoist.new(spec.skips.size())
		hoist.lose_chunk(0)
		hoist.step(3.0)
		var rig := HoistRig.new()
		world.add_child(rig)
		rig.build(home + Vector3.UP * (Hoist.LEVEL - Warden.HALF_HEIGHT), spec.skips, terrain, hoist)
		rig.break_deck()
		for row in rows:
			row["draft"] = ShaftDraft.new(m.park["park_rows"], Callable(terrain, "height"), func() -> bool: return false)
	await _roll(rows, is_finite(floor_y))
	for mass in MASSES:
		for count in counts:
			var result := []
			result.resize(count)
			result.fill(0)
			for row in rows:
				if row.mass != mass or row.count != count:
					continue
				if row.hit == row.gate:
					result[row.gate] += 1
				else:
					print("MISS ", m.title, " ", mass, " ", row.start, " gate=", row.gate, " at=", row.last, " hit=", row.hit)
			t.check("%s %.2f %d gates" % [m.title, mass, count], result.count(STARTS) == count, str(result))


func _approach(world, terrain, at: Vector3, mass: float, count: int, gate: int) -> Dictionary:
	var gates := Gates.new()
	world.add_child(gates)
	gates.setup(terrain)
	var offer: Dictionary = gates.open(IDS.slice(0, count), at, Vector3.FORWARD)[gate]
	gates.set_process(false)
	var ball := _player(world, mass, at)
	gates.playing = func() -> bool: return not T.plant_active("--plant-shut")
	gates.steers = ball.held_heading
	var facing: Vector3 = offer.facing
	var row := {
		"ball": ball, "gates": gates, "target": offer.at,
		"dir": facing * signf((offer.at - at).dot(facing)), "count": count, "gate": gate,
		"mass": mass, "start": at, "last": at, "hit": -1, "check": at, "around": 0, "back": false,
	}
	gates.chosen.connect(func(id): row.hit = IDS.find(id))
	return row


func _roll(rows: Array, slow: bool) -> void:
	var hz := Engine.physics_ticks_per_second
	for k in 30 * hz:
		var active := 0
		for r in rows:
			if r.hit >= 0:
				continue
			var ball: Player = r.ball
			r.last = ball.shown_position()
			if r.has("draft"):
				ball.add_external_accel(r.draft.step(1.0 / hz, r.last, ball.body().linear_velocity, GRAVITY))
			r.gates.step(r.last)
			if r.hit >= 0:
				ball.queue_free()
				r.gates.queue_free()
			else:
				ball.source.hold.move = _stick(r, k, hz, slow)
				active += 1
		if active == 0:
			break
		await physics_frame


func _stick(r: Dictionary, tick: int, hz: int, slow: bool) -> Vector2:
	var delta: Vector3 = r.target - r.last
	# A light tap every fourth tick on the flooded floor. Aim just beyond the arch.
	if slow:
		var through: Vector3 = delta + r.dir * 3.0
		return Vector2(through.x, -through.z).normalized() if tick % 4 == 0 else Vector2.ZERO
	# Across the line and nothing taken: the gate was still shut, or its bar was on the way up. Keep on until the ball is
	# out of the mouth, where a gate opens, and only then turn back.
	if delta.dot(r.dir) >= 0.0:
		r.back = false
	elif not Gates.in_mouth(-delta, r.dir):
		r.back = true
	elif not r.back:
		return Vector2(r.dir.x, -r.dir.z)
	# Line up before crossing the row. A straight approach can hit a spire, in which
	# case roll across its face for a second before aiming at the same arch again.
	var wish: Vector3 = delta - r.ball.planar_velocity() * 0.35
	var lead := 6.0 if Gates.sideways(wish, r.dir) < 2.5 else -12.0
	# A ball can come at the row far to one side of its arch: the Pit's air throws one there, and in the Dam some start
	# there. One that would come over the row beside its arch, through a neighbour's, brakes first.
	var toward: Vector3 = r.dir * signf(delta.dot(r.dir))
	var ball: Player = r.ball
	if lead < 0.0 and not r.back and absf(delta.dot(toward)) < BRAKE_M + BRAKE_S * ball.planar_velocity().dot(toward):
		return Vector2(-toward.x, toward.z)
	wish += toward * lead
	if tick % hz == 0:
		if tick > 0 and r.last.distance_to(r.check) < 2.0 and delta.length() > 20.0:
			r.around = hz
		r.check = r.last
	if r.around > 0:
		wish = r.dir.cross(Vector3.UP)
		r.around -= 1
	return Vector2(wish.x, -wish.z).normalized()
