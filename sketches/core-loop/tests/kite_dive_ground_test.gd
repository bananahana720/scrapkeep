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
# The body itself climbs out of a dive by up to 0.9 m a tick. Where the drawing goes further than its body, this is the most.
const STEP_M := 0.4
# On level ground it needs 0.93 m. More than this is floating.
const FLOATS_M := 1.05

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
	# The first park's shelf is level at the first place for forty metres. At the second a cliff falls away.
	await _dive(game, "level ground", Vector2(20.0, -514.7), true)
	await _dive(game, "down a slope", Vector2(72.0, -432.0), false)
	await _dive(game, "down a second slope", Vector2(76.0, -452.0), false)
	await _dive(game, "an edge", Vector2(53.0, -522.0), false)
	await _dive(game, "a second edge", Vector2(50.0, -522.0), false)
	game.free()
	quit(_t.verdict())


func _dive(game: Game, label: String, place: Vector2, level: bool) -> void:
	var at: Vector3 = game.ctx.terrain.drop_point(place.x, place.y, 1.05)
	game.player.reset_to(at)
	var kite: KiteDrone = game.combat.spawn_enemy("kite_drone", game.ctx.terrain.drop_point(place.x - 9.0, place.y, 6.0))
	kite.hp = 1e6
	var patience := 900
	while kite.phase != KiteDrone.Phase.LIVE and patience > 0:
		patience -= 1
		await physics_frame
	game.player.reset_to(at + Vector3.LEFT * 20.0)
	var lowest := INF
	var middle := INF
	var step := 0.0
	var was := INF
	var body_was := 0.0
	var high := 0.0
	for i in 90:
		await physics_frame
		var ground: float = game.ctx.terrain.height(kite.global_position.x, kite.global_position.z)
		var low := _lowest(kite.machine)
		var stands: float = kite.machine.skeleton.global_position.y
		var body := kite.global_position.y
		if was < INF and absf(stands - was) > absf(body - body_was) + 0.05:
			step = maxf(step, absf(stands - was))
		body_was = body
		was = stands
		high = maxf(high, kite.machine.lifted().y)
		lowest = minf(lowest, low - ground)
		middle = minf(middle, kite.global_position.y - ground)
	var _dived := _t.check(label + ": the kite dives", patience > 0)
	if level:
		var _reaches := _t.check(label + ": its middle comes close to it", middle < 0.8, "%.2f m" % middle)
		var _bites := _t.check(label + ": its iron ends in it", lowest < 0.0, "%.2f m" % lowest)
		var _sinks := _t.check(label + ": no more of it than that", lowest >= -DEEPEST_M, "%.2f m" % lowest)
		var _back := _t.check(label + ": high up it is drawn where its body is", kite.machine.lifted().length() < 0.001)
	var _floats := _t.check(label + ": it comes down all the way", high < FLOATS_M, "drawn %.2f m over its body" % high)
	var _jumps := _t.check(label + ": the drawing never jumps", step < STEP_M, "%.2f m in a tick" % step)
	kite.free()


func _lowest(machine: MachineBody) -> float:
	var low := INF
	var bones := machine.skeleton
	for part: Array in MachineBody.stock(machine.kind).outline:
		var bone: int = part[0]
		for spot: Vector3 in part[1]:
			low = minf(low, (bones.global_transform * bones.get_bone_global_pose(bone) * spot).y)
	return low
