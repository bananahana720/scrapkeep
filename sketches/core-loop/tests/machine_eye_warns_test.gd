extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# The lamp in a machine's head turns red with its warning, and whoever sits behind the ball can see it do so:
# every built kind, in a blow it starts by itself, at 60, 90 and 120 steps a second.
# --hz=60 runs one rate alone, --kinds=chaser+foreman these kinds alone. --plant-white-eye keeps the lamp of one kind warm. --plant-looks-away turns the head of one kind to its feet.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# Metres from the ball at which each starts a blow by itself.
const CLOSE := {"chaser": 8.0, "boom_tender": 8.0, "plated_brute": 5.0, "dispatcher": 20.0, "prop_crew": 9.0, "anchor_crew": 12.0, "ballast_heavy": 6.0}
const FAR := 15.0
const PATIENCE_S := 12.0
# The lamp has this long to turn, and this much of it must face the player.
const RED_WITHIN_S := 0.15
const FACING := 0.35
# Where the player's eye is: behind the ball and over it.
const EYE_BACK := 6.0
const EYE_UP := 2.6

var t := T.new("machine_eye_warns_test")
var white_eye := T.plant_active("--plant-white-eye")
var looks_away := T.plant_active("--plant-looks-away")
var game


func _initialize() -> void:
	EnemyClips.headless = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)


func _run() -> void:
	await _boot()
	var rates := RATES
	var kinds: Array = MachineBody.BUILT
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kinds="):
			kinds = Array(arg.trim_prefix("--kinds=").split("+"))
		if arg.begins_with("--hz="):
			rates = [int(arg.trim_prefix("--hz="))]
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		for kind: String in kinds:
			await _warns(kind, hz)
	Engine.physics_ticks_per_second = 60
	game.free()
	quit(t.verdict())


func _warns(kind: String, hz: int) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.body().freeze = false
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	# Both strike only at a ball that stands on the ground.
	if not kind in ["burrower", "prop_crew"]:
		game.player.body().freeze = true
	await _frames(6)
	var at: Vector3 = game.player.ball_position() + Vector3(CLOSE.get(kind, FAR), 0.0, 0.0)
	var unit = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(at.x, at.z, 2.1))
	unit.max_hp = 100000.0
	unit.hp = 100000.0
	if kind == "foreman":
		# It whistles for a hurt machine of its own.
		var hurt = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(at.x + 4.0, at.z, 2.1))
		hurt.set_physics_process(false)
		hurt.hp = hurt.max_hp * 0.25
	elif kind == "ballast_heavy":
		# It leaves for the rim of its island unless it strikes first.
		unit.prime_attack()
	if white_eye and kind == "chaser":
		unit.machine.panic(true)
	var label := "%d Hz, %s" % [hz, kind]
	for i in roundi(PATIENCE_S * hz):
		if unit.attack_phase_now() == TelegraphRecord.PHASE_STARTUP:
			break
		await physics_frame
	if not t.check("%s starts a blow" % label, unit.attack_phase_now() == TelegraphRecord.PHASE_STARTUP):
		return
	var red_after := INF
	var ticks := 0
	var stayed := true
	var best := -1.0
	var clip := ""
	while is_instance_valid(unit) and unit.attack_phase_now() == TelegraphRecord.PHASE_STARTUP and ticks < 6 * hz:
		await physics_frame
		ticks += 1
		if not is_instance_valid(unit) or unit.attack_phase_now() != TelegraphRecord.PHASE_STARTUP:
			break
		clip = unit.machine.clip
		var red: float = unit.machine.lamp()
		if red > 0.99:
			red_after = minf(red_after, float(ticks) / hz)
			best = maxf(best, _faces_player(kind, unit.machine))
		elif red_after < INF:
			stayed = false
	print("%s: %.2f s of warning, red after %.3f, clip %s, facing %.2f" % [label, float(ticks) / hz, red_after, clip, best])
	t.check("%s: its lamp is red at once" % label, red_after <= RED_WITHIN_S, "after %.3f s" % red_after)
	t.check("%s: and until the blow" % label, stayed and red_after < INF)
	t.check("%s: the player sees the red" % label, best >= FACING, "%.2f" % best)


# How squarely the glass faces the player's eye: 1 straight on, 0 from the side.
func _faces_player(kind: String, machine) -> float:
	var lamp: Array = MachineBody.stock(kind).table.sockets.WarningLamp
	var bone: int = machine.skeleton.find_bone(lamp[0])
	var built: Basis = Basis(MachineBody.stock(kind).own[bone]).inverse()
	var pose: Transform3D = machine.skeleton.global_transform * machine.skeleton.get_bone_global_pose(bone) * Transform3D(built, Vector3.ZERO)
	var glass := pose * Vector3(lamp[1], lamp[2], lamp[3])
	var out := (pose.basis * Vector3(lamp[4], lamp[5], lamp[6])).normalized()
	if looks_away and kind == "chaser":
		out = Vector3.DOWN
	var ball: Vector3 = game.player.ball_position()
	var back := ball - glass
	back.y = 0.0
	return out.dot(glass.direction_to(ball + back.normalized() * EYE_BACK + Vector3.UP * EYE_UP))
