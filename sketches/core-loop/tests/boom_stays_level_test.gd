extends SceneTree
# smoke: fixed-fps=60 timeout=120s

# The boom tender's floats are drawn where they strike: from the blow until the reel picks them up they lie on the
# ground at their counted places, however hard the body rocks, at each size and clock rate.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(-20.0, -40.0)
# The widest ring of a float.
const FLOAT_RADIUS := 0.455
const FLOATS := 5
# The pose is reached after this long, then watched for this long.
const DOWN_S := 0.07
const WATCH_S := 0.6
const SINKS := 0.12
const STRAYS := 0.3


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var t := T.new("boom_stays_level_test")


func _initialize() -> void:
	SimClock.ticks = true
	# Without this nothing plays headless, and the machine would stand at rest.
	EnemyClips.headless = true
	_run.call_deferred()


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_tender")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass


func _strikes(hz: int, leads: bool) -> void:
	Engine.physics_ticks_per_second = hz
	var rank: Dictionary = PackMuster.ranks(["boom_tender"])[0]
	var size: float = rank.size if leads else 1.0
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var ball: Vector3 = game.ctx.terrain.drop_point(START.x, START.y, 1.05)
	game.player.reset_to(ball)
	for tick in hz / 3:
		await physics_frame
	var at: Vector3 = game.ctx.terrain.drop_point(START.x, START.y + 6.0 * size, 1.4 * size)
	var unit = game.ctx.spawner.muster(rank, at) if leads else game.combat.spawn_enemy("boom_tender", at)
	unit.hp = 10000.0
	for tick in hz * 5:
		if unit.phase == unit.Phase.WARN:
			break
		unit.prime_attack()
		await physics_frame
	while unit.phase == unit.Phase.WARN:
		await physics_frame
	var bones: Skeleton3D = unit.machine.skeleton
	var sinks := 0.0
	var strays := 0.0
	var rocks := 0.0
	var hull := bones.find_bone("TenderHull")
	var level := bones.get_bone_global_pose(hull).basis
	for tick in roundi((DOWN_S + WATCH_S) * hz):
		await physics_frame
		rocks = maxf(rocks, rad_to_deg(level.get_rotation_quaternion().angle_to(bones.get_bone_global_pose(hull).basis.get_rotation_quaternion())))
		if tick < roundi(DOWN_S * hz):
			continue
		for i in FLOATS:
			var drawn: Vector3 = bones.to_global(bones.get_bone_global_pose(bones.find_bone("Float%d" % (i + 1))).origin)
			var counted: Vector3 = unit.float_position(i)
			sinks = maxf(sinks, game.ctx.terrain.height(drawn.x, drawn.z) - (drawn.y - FLOAT_RADIUS * size))
			if tick < roundi(0.16 * hz):
				strays = maxf(strays, Vector2(drawn.x - counted.x, drawn.z - counted.z).length())
	var who := "%d Hz, %s" % [hz, "leader" if leads else "normal"]
	t.check("%s: the body rocks at the blow" % who, rocks > 5.0, "%.1f degrees" % rocks)
	t.check("%s: no float sinks into the ground" % who, sinks <= SINKS * size, "%.2f m, limit %.2f" % [sinks, SINKS * size])
	t.check("%s: each float is drawn where it strikes" % who, strays <= STRAYS * size, "%.2f m, limit %.2f" % [strays, STRAYS * size])


func _run() -> void:
	await _boot()
	for hz: int in [60, 90, 120]:
		for leads: bool in [false, true]:
			await _strikes(hz, leads)
	Engine.physics_ticks_per_second = 60
	game.free()
	quit(t.verdict())
