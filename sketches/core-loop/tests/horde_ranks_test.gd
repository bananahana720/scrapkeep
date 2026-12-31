extends SceneTree

const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const Trapper := preload("res://src/combat/mag_trapper.gd")
const Drill := preload("res://src/combat/drill_crew.gd")
const Cutter := preload("res://src/combat/line_cutter.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const Drone := preload("res://src/combat/swarm_remnant.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

var _t := T.new("horde_ranks_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Table:
	var spatial_hash := SpatialHash.new()
	var known: Array = []

	func crowd_table() -> Table:
		return self

	func racks() -> Array:
		return known


class Ramp:
	var passes := 0
	var samples := 0

	func height(x: float, z: float) -> float:
		return maxf(0.0, 0.08 * (z + 82.0) + x * 0.04)

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		passes += 1
		samples += points.size()
		var out := PackedFloat64Array()
		for point in points:
			out.append(height(point.x, point.y))
		return out


class Target:
	func ball_position() -> Vector3:
		return Vector3.UP

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _approach(hz, false)
		await _approach(hz, true)
		await _swarm_flash(hz)
		await _flight_clock(hz, Enemy.LodTier.MID)
		await _flight_clock(hz, Enemy.LodTier.FAR)
		await _bank_racks(hz, false)
		await _bank_racks(hz, true)
		_incoming(hz)
		# A new middle pack can land on any tick of the steering cycle.
		for slot in 16:
			await physics_frame
			_converging(hz)
			_mixed_rank(hz, Enemy.LodTier.MID)
		_mixed_rank(hz, Enemy.LodTier.FAR)
	Engine.physics_ticks_per_second = hz_before
	quit(_t.verdict())


# `by_table`: the racks know of each other from the table that steps them, as in a run, and not from the index.
func _bank_racks(hz: int, by_table: bool) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Target.new()
	var terrain := Flat.new()
	var live := func(): return true
	var grid := SpatialHash.new()
	var table := Table.new()
	var fleet := {"combat": {"spatial_hash": grid}}
	if by_table:
		fleet = {"combat": table}
	var start := Vector3(0.0, Drone.HOVER, -27.0)
	var drones: Array[Enemy] = []
	var racks: Array[Swarm] = []
	for group in 3:
		var rack := Swarm.new(fleet)
		racks.append(rack)
		table.known.append(rack)
		rack.facing = Vector3.BACK
		for i in rack.size():
			var drone := Drone.new()
			stage.add_child(drone)
			drone.position = start
			drone.setup(target, terrain, stage, live, 1.0, {"swarm": rack})
			drone.position = rack.slot(i)
			drone.set_lod_tier(Enemy.LodTier.FAR)
			drone.set_lod_horde_context(48 + drones.size(), true)
			grid.insert(drone)
			drone.track_movement(grid)
			drones.append(drone)
	var dt := 1.0 / hz
	for step in 2 * hz:
		await physics_frame
		Enemy.step_lod_batch_fast(drones, dt, Engine.get_physics_frames(), true, target, target.ball_position(), live, true, true, terrain)
	var gap := INF
	var error := 0.0
	var distance := 0.0
	for rack in racks:
		distance = maxf(distance, rack.centre.distance_to(target.ball_position()))
		for peer in racks:
			if rack != peer:
				gap = minf(gap, rack.centre.distance_to(peer.centre))
		for drone in rack.drones:
			error = maxf(error, drone.position.distance_to(rack.slot(drone.index)))
	_t.check("Three overlapping racks find separate approaches at %d Hz%s" % [hz, " by the table" if by_table else ""],
		gap > 5.0 and distance < Swarm.STANDOFF + 1.0, str([gap, distance]))
	_t.check("Each six-drone triangle stays assembled at %d Hz%s" % [hz, " by the table" if by_table else ""], error < 1.0, str(error))
	for drone in drones:
		drone.track_movement(null)
	# The racks hold the table and the table holds them.
	table.known.clear()
	grid.clear()
	stage.free()


func _flight_clock(hz: int, tier: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Target.new()
	var terrain := Ramp.new()
	var live := func(): return true
	var rack := Swarm.new(null)
	var drones: Array[Enemy] = []
	var start := Vector3(0.0, Drone.HOVER, -85.0)
	for i in rack.size():
		var drone := Drone.new()
		stage.add_child(drone)
		drone.position = start
		drone.setup(target, terrain, stage, live, 1.0, {"swarm": rack})
		drone.set_lod_tier(tier)
		drone.set_lod_horde_context(24 + i, true)
		drones.append(drone)
	rack.facing = Vector3.BACK
	for i in drones.size():
		drones[i].position = rack.slot(i)
	var dt := 1.0 / hz
	var peak := 0.0
	var stopped := 0
	var previous := PackedVector3Array(drones.map(func(e): return e.position))
	for step in hz:
		await physics_frame
		var tick := Engine.get_physics_frames()
		# The crowd can leave a walking offset on a newly ranked drone.
		for drone in drones:
			drone.set_lod_separation(Vector3.RIGHT * 2.0)
		Enemy.step_lod_batch_fast(drones, dt, tick, true, target, target.ball_position(), live, true, true, terrain)
		for i in drones.size():
			var travel := drones[i].position.distance_to(previous[i])
			previous[i] = drones[i].position
			peak = maxf(peak, travel)
			if step > hz / 3 and travel < dt:
				stopped += 1
	var row := "middle" if tier == Enemy.LodTier.MID else "rear"
	var label := "%s drone rack at %d Hz" % [row, hz]
	var progress := rack.centre.z - start.z
	_t.check("One second advances a single clock for the entire " + label,
		absf(rack.t - 1.0) < 0.001 and absf(progress - Swarm.FORM_SPEED) < 0.01, str([rack.t, progress]))
	_t.check("Every member glides between decisions in the " + label,
		peak <= (Drone.MAX_SPEED + 0.01) * dt and stopped == 0, str([peak, stopped]))
	var clearance_error := 0.0
	var bank_error := 0.0
	for drone in drones:
		var pos := drone.position
		bank_error = maxf(bank_error, absf(pos.x - rack.slot(drone.index).x))
		clearance_error = maxf(clearance_error, absf(pos.y - terrain.height(pos.x, pos.z) - Drone.HOVER))
	_t.check("Drones share a terrain pass between decisions in the " + label,
		terrain.passes <= hz and terrain.samples >= hz * drones.size() * 0.85, str([terrain.passes, terrain.samples]))
	_t.check("Each member follows its own point on the ramp in the " + label, clearance_error < 0.001, str(clearance_error))
	_t.check("A walking offset never pulls a wing off the " + label, bank_error < 0.001, str(bank_error))
	stage.free()


func _swarm_flash(hz: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var drones: Array[Enemy] = []
	for i in 4:
		var drone := Drone.new()
		drone.setup(null, Flat.new(), stage, func(): return true, 1.0)
		drone.position = Vector3(3.0 * i, Drone.HOVER, -8.0)
		stage.add_child(drone)
		drone.set_lod_horde_context(8 + i, true)
		drones.append(drone)
	await physics_frame
	for drone in drones:
		drone.flash()
	await physics_frame
	var levels := drones.map(func(e): return e.flash_amount())
	_t.check("Hovering drones start fading between steering updates at %d Hz" % hz,
		levels.all(func(v): return v < 1.0 and v > 0.70), str(levels))
	for tick in ceili(hz * 0.16):
		await physics_frame
	_t.check("The whole hovering rank returns to its own paint at %d Hz" % hz,
		drones.all(func(e): return e.flash_amount() == 0.0))
	stage.free()


func _approach(hz: int, crowded: bool) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(48.0, 1.0, 48.0)
	collider.shape = slab
	ground.add_child(collider)
	ground.position.y = -0.5
	stage.add_child(ground)
	var target := Target.new()
	var pair: Array[Chaser] = []
	for x in [-1.55, 1.55]:
		var actor := Chaser.new()
		actor.setup(target, Flat.new(), stage, func(): return true, 1.0)
		actor.position = Vector3(x, 1.5, -20.0)
		stage.add_child(actor)
		actor.set_lod_horde_context(1, crowded)
		pair.append(actor)
	for tick in roundi(hz * 1.3):
		await physics_frame
	pair.sort_custom(func(a, b): return a.position.z > b.position.z)
	var lead := pair.front() as Chaser
	var rear := pair.back() as Chaser
	var gap := lead.position - rear.position
	if crowded:
		_t.check("Second rank runs behind a shoulder at %d Hz" % hz,
			gap.z > 1.6 and gap.z < 3.0 and absf(gap.x) > 0.5 and absf(gap.x) < 1.6, str(gap))
		var before := rear.position
		lead.free()
		for tick in roundi(hz * 0.4):
			await physics_frame
		var advance := rear.position.z - before.z
		_t.check("Runner fills a broken front at %d Hz" % hz,
			advance > 1.6 and advance < Chaser.SPEED * 0.45, str(advance))
	else:
		_t.near("An ordinary pair stays abreast at %d Hz" % hz, gap.z, 0.0, 0.15)
		_t.check("Both close at normal pace at %d Hz" % hz, rear.position.z > -14.1, str(rear.position))
	stage.free()
	AttackBudget.reset_tree(self)


func _incoming(hz: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Target.new()
	var pair: Array[Chaser] = []
	var terrain := Flat.new()
	var live := func(): return true
	for x in [-1.55, 1.55]:
		var actor := Chaser.new()
		actor.setup(target, terrain, stage, live, 1.0)
		actor.position = Vector3(x, 1.5, -26.0)
		stage.add_child(actor)
		actor.set_lod_tier(Enemy.LodTier.FAR)
		actor.set_lod_horde_context(42, true)
		pair.append(actor)
	var tick := Engine.get_physics_frames()
	for i in roundi(hz * 1.3):
		tick += 1
		Enemy.step_lod_batch_fast(pair, 1.0 / hz, tick, true, target, target.ball_position(), live, true, true, terrain)
	pair.sort_custom(func(a, b): return a.position.z > b.position.z)
	var gap := pair[0].position - pair[1].position
	_t.check("Incoming proxies form ranks before the clash at %d Hz" % hz,
		gap.z > 1.6 and gap.z < 3.0 and absf(gap.x) > 0.5 and absf(gap.x) < 1.6, str(gap))
	var leader: Chaser = pair.pop_front()
	leader.free()
	var before := pair[0].position
	for i in roundi(hz * 0.5):
		tick += 1
		Enemy.step_lod_batch_fast(pair, 1.0 / hz, tick, true, target, target.ball_position(), live, true, true, terrain)
	_t.check("A lone incoming runner resumes pursuit at %d Hz" % hz,
		pair[0].position.z - before.z > 1.9 and pair[0].velocity.z > 4.4, str(pair[0].velocity))
	stage.free()
	AttackBudget.reset_tree(self)


func _converging(hz: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Target.new()
	var terrain := Flat.new()
	var live := func(): return true
	var front: Array[Chaser] = []
	for i in 4:
		var actor := Chaser.new()
		actor.setup(target, terrain, stage, live, 1.0)
		actor.position = Vector3(0.0, 1.5, -26.0)
		stage.add_child(actor)
		if actor.lod_slot_id() % 2 != 0:
			actor.free()
			continue
		actor.set_lod_tier(Enemy.LodTier.FAR)
		actor.set_lod_horde_context(42, true)
		front.append(actor)
	var tick := Engine.get_physics_frames()
	for i in hz:
		tick += 1
		Enemy.step_lod_batch_fast(front, 1.0 / hz, tick, true, target, target.ball_position(), live, true, true, terrain)
	var gap := absf(front[0].position.x - front[1].position.x)
	_t.check("Two converging leads open separate paths at %d Hz" % hz, gap > 2.1 and gap < 3.6, str(gap))
	for actor in front:
		_t.check("Each lead keeps closing at %d Hz" % hz, actor.position.z > -22.5 and actor.position.z <= -21.49,
			str(actor.position))
	stage.free()
	AttackBudget.reset_tree(self)


func _mixed_rank(hz: int, tier: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Target.new()
	var terrain := Flat.new()
	var live := func(): return true
	var units: Array[Enemy] = [Trapper.new(), Drill.new(), Cutter.new()]
	var grid := SpatialHash.new()
	var kinds := ["mag_trapper", "drill_crew", "line_cutter"]
	for i in units.size():
		var unit := units[i]
		stage.add_child(unit)
		unit.setup(target, terrain, stage, live, 1.0, {"kind": kinds[i]})
		unit.global_position = Vector3(0.0, 1.1, -30.0)
		grid.insert(unit)
		unit.track_movement(grid)
		unit.set_lod_tier(tier)
		unit.set_lod_horde_context(42 + i, true)
	var tick := Engine.get_physics_frames()
	for i in hz:
		tick += 1
		if tier == Enemy.LodTier.MID and tick % 4 == 0:
			for unit in units:
				if (int(tick / 4) + unit.lod_slot_id()) % 2 == 0:
					unit.space_mid_rank(tick)
		Enemy.step_lod_batch_fast(units, 1.0 / hz, tick, true, target, target.ball_position(), live, true, true, terrain)
	var lead := units[0].position
	var centre := units[1].position
	var tail := units[2].position
	var rank := "middle" if tier == Enemy.LodTier.MID else "rear"
	_t.check("A mixed Spillway, Dig and Highdraft %s rank divides a shared path at %d Hz" % [rank, hz],
		absf(lead.x - centre.x) > 1.35 and absf(tail.x - centre.x) > 1.35 and absf(lead.x - tail.x) > 2.7,
		str([lead, centre, tail]))
	# Middle crews accelerate to their own walking speed. The far batch
	# advances all three at 4.5 m/s. Both must keep closing on the player.
	var advancing := true
	for unit in units:
		var speed := 4.5 if tier == Enemy.LodTier.FAR else float(unit.get("walk_speed"))
		var minimum := 3.6 if tier == Enemy.LodTier.FAR else speed * 0.65
		var progress := unit.position.z + 30.0
		advancing = advancing and progress >= minimum and progress <= speed + 0.02
	_t.check("All three in the %s rank keep approaching at %d Hz" % [rank, hz], advancing, str([lead, centre, tail]))
	for unit in units:
		unit.track_movement(null)
	grid.clear()
	stage.free()
	AttackBudget.reset_tree(self)
