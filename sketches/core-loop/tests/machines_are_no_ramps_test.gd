extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# A ball that rolls into a machine at rest, at 14 and 25 m/s, from the front and 30 degrees off it, bounces off as off any
# hull, at every size: nothing on the machine throws it into the air like a ramp. When the flipper does throw, its flap is
# solid only while it is drawn on the machine, and the throw keeps its strength. The boom tender's back hangs out as well,
# so it is rolled into too.
# --plant-one-plate makes the flipper's flap one tilted plate that comes down in front of it.
# --plant-solid-flap leaves the flap solid while the flipper throws.
# --plant-high-hull lets the tender's hull begin where it is drawn, at a leader's size over the middle of the ball.

const Game := preload("res://src/game.gd")
const Flipper := preload("res://src/combat/ramp_flipper.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const T := preload("res://tests/support/t.gd")

# How fast the ball may go up off each of them, in m/s: its own ordinary bounce and a little more.
const UP_MPS := {"ramp_flipper": 7.5, "drill_crew": 5.5, "hooker": 3.5, "lamp_swarm": 7.5, "prop_crew": 1.0, "boom_tender": 3.5}
const SIZES := ["normal", "crew", "leader"]
const SPEEDS := [14.0, 25.0]
const OFF_DEG := [0.0, 30.0]
const SPOT := Vector2(-20.0, -40.0)

var t := T.new("machines_are_no_ramps_test")
var game
var hz := 60


class YardGame extends Game:
	func _chosen_table():
		return YardTable


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_tender")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	hz = Engine.physics_ticks_per_second
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.ctx.calm = true
	game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	for kind: String in UP_MPS:
		for size: String in SIZES:
			for speed: float in SPEEDS:
				for off: float in OFF_DEG + ([180.0] if kind == "boom_tender" else []):
					await _roll(kind, size, speed, off)
	game.ctx.calm = false
	await _throw()
	game.free()
	quit(t.verdict())


func _alone() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame


func _roll(kind: String, size: String, speed: float, off: float) -> void:
	await _alone()
	var at: Vector3 = game.ctx.terrain.drop_point(SPOT.x, SPOT.y, 2.6)
	var unit
	if size == "normal":
		unit = game.combat.spawn_enemy(kind, at)
	else:
		unit = game.ctx.spawner.muster(PackMuster.ranks([kind])[0] if size == "leader" else PackMuster.recruit(kind), at)
	unit.hp = 1.0e6
	unit.set("walk_speed", 0.0)
	unit.target = null
	game.player.reset_to(game.ctx.terrain.drop_point(SPOT.x + 40.0, SPOT.y, 1.05))
	for i in roundi(hz * 0.6):
		await physics_frame
	unit.rotation.y = 0.0
	if kind == "ramp_flipper" and T.plant_active("--plant-one-plate"):
		_one_plate(unit)
	if kind == "boom_tender" and T.plant_active("--plant-high-hull"):
		_high_hull(unit)
	var way := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(off))
	var from: Vector3 = unit.global_position - way * 8.0 * unit.body_size
	game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, 1.02), way * speed)
	var up := 0.0
	var slowest := speed
	for i in roundi(hz * (8.0 * unit.body_size / speed + 0.3)):
		await physics_frame
		var motion: Vector3 = game.player.body().linear_velocity
		up = maxf(up, motion.y)
		slowest = minf(slowest, motion.dot(way))
	t.check("%s %s, %.0f m/s, %.0f degrees off its front: the ball stays low" % [size, kind, speed, off],
		up <= UP_MPS[kind] and slowest < speed * 0.9, "%.2f m/s up, slowest %.1f" % [up, slowest])


func _throw() -> void:
	await _alone()
	game.player.reset_to(game.ctx.terrain.drop_point(SPOT.x, SPOT.y, 1.05))
	for i in roundi(hz * 0.4):
		await physics_frame
	var unit = game.combat.spawn_enemy("ramp_flipper", game.ctx.terrain.drop_point(SPOT.x, SPOT.y + 12.0, 1.4))
	unit.hp = 1.0e6
	var bones: Skeleton3D = unit.machine.skeleton
	var plate := bones.find_bone("RampPlate")
	var apart := 0
	var gone := 0
	var up := 0.0
	for tick in hz * 7:
		if unit.flings == 0 and unit.phase == unit.Phase.ROAM:
			unit.prime_attack()
		await physics_frame
		if T.plant_active("--plant-solid-flap"):
			for part in _flap(unit):
				unit.shape_owner_set_disabled(part, false)
		var drawn: bool = bones.get_bone_pose_scale(plate).x > 0.5
		gone += int(not drawn)
		for part in _flap(unit):
			apart += int(unit.is_shape_owner_disabled(part) == drawn)
		up = maxf(up, game.player.body().linear_velocity.y)
	t.check("the flap is solid only while it is drawn on the flipper", gone > 0 and apart <= 4, "%d ticks off the machine, %d ticks solid and drawing disagree" % [gone, apart])
	t.check("the flipper throws a standing ball with all its strength", unit.flings > 0 and up > Flipper.FLING_UP * 0.95, "%d throws, %.2f m/s up" % [unit.flings, up])


# The solid parts of the flipper's flap: the ones wider than its hull.
func _flap(unit) -> Array[int]:
	var wide: Array[int] = []
	for part in unit.get_shape_owners():
		if unit.shape_owner_get_owner(part) == unit:
			var box := unit.shape_owner_get_shape(part, 0) as BoxShape3D
			if box != null and box.size.x > 3.0:
				wide.append(part)
	return wide


func _one_plate(unit) -> void:
	var flap := _flap(unit)
	var plate := BoxShape3D.new()
	plate.size = Vector3(3.60, 0.34, 3.10)
	unit.shape_owner_clear_shapes(flap[0])
	unit.shape_owner_add_shape(flap[0], plate)
	unit.shape_owner_set_transform(flap[0], Transform3D(Basis(Vector3.RIGHT, 0.650), Vector3(0.0, 1.29 - unit.half_height / unit.body_size, 0.10)))
	unit.shape_owner_set_disabled(flap[1], true)


func _high_hull(unit) -> void:
	for part in unit.get_shape_owners():
		if unit.shape_owner_get_owner(part) == unit:
			unit.remove_shape_owner(part)
	Footprint.box(unit, Vector3(0.0, 1.07 - unit.half_height / unit.body_size, 0.11), Vector3(1.92, 0.74, 3.02))
