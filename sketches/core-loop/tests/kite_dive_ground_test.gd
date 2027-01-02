# smoke: solo timeout=120s fixed-fps=90
extends SceneTree
# A kite drone that dives and misses stops with its iron in the ground. Nothing else of it sinks in, and nothing jumps.
# guards: src/presentation/machine_body.gd _off_the_ground

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const KiteDrone := preload("res://src/combat/kite_drone.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")

const DEEPEST_M := 0.25
# A dive falls about a tenth of a metre a tick and the climb out of it is faster. The drawing may not move faster than that.
const STEP_M := 0.45

var _t := T.new("kite_dive_ground_test")


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
func _run() -> void:
	EnemyClips.headless = true
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 4:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	# The first park's shelf is level here for forty metres.
	var at: Vector3 = game.ctx.terrain.drop_point(20.0, -514.7, 1.05)
	game.player.reset_to(at)
	var kite: KiteDrone = game.combat.spawn_enemy("kite_drone", game.ctx.terrain.drop_point(11.0, -514.7, 6.0))
	kite.hp = 1e6
	var dives := false
	var left := 90
	var lowest := INF
	var middle := INF
	var step := 0.0
	var was := INF
	for i in 1500:
		await physics_frame
		if kite.phase == KiteDrone.Phase.LIVE and not dives:
			dives = true
			game.player.reset_to(at + Vector3.RIGHT * 14.0)
		if not dives:
			continue
		var ground: float = game.ctx.terrain.height(kite.global_position.x, kite.global_position.z)
		var low := _lowest(kite.machine) - ground
		if was < INF:
			step = maxf(step, absf(low - was))
		was = low
		lowest = minf(lowest, low)
		middle = minf(middle, kite.global_position.y - ground)
		left -= 1
		if left <= 0:
			break
	var _dived := _t.check("the kite dives to the ground", middle < 0.8, "its middle %.2f m over it" % middle)
	var _bites := _t.check("its iron ends in the ground", lowest < 0.0, "%.2f m" % lowest)
	var _sinks := _t.check("no more of it than that", lowest >= -DEEPEST_M, "%.2f m" % lowest)
	var _jumps := _t.check("the drawing never jumps", step < STEP_M, "%.2f m in a tick" % step)
	var _back := _t.check("high up it is drawn where its body is", kite.machine.lifted().length() < 0.001)
	game.free()
	quit(_t.verdict())


func _lowest(machine: MachineBody) -> float:
	var low := INF
	var bones := machine.skeleton
	for part: Array in MachineBody.stock(machine.kind).outline:
		var bone: int = part[0]
		for spot: Vector3 in part[1]:
			low = minf(low, (bones.global_transform * bones.get_bone_global_pose(bone) * spot).y)
	return low
