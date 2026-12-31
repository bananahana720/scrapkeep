# smoke: timeout=300s fixed-fps=60 (the real Pit, the real ball and the game's own camera, headless)
extends SceneTree

# A slow ball on the hoist's ramps and on a skip that has tipped. The iron there leaves a wall of 4 m at the crest, and the
# lens has to come round it. It slides: no picture shows it more than a step from where it was, it is never inside
# the iron, and the ball is neither behind iron nor under the lower edge for long.
# PLANT --plant-instant -> [the lens never jumps]

const PlayerBall := preload("res://src/movement/player_ball.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")

const SKIP := 1
# Metres out, metres beside the middle, how far the view is turned from the cage, its pitch, how far the skip is down,
# the ball's speed and how fast the view turns. The first six made the lens jump by 1.6 to 3.9 m.
const ROLLS := [[25.6, 5.5, -0.1, -0.07, 1.0, 3.0, 0.0], [39.6, 0.3, -1.1, -0.16, 1.0, 0.4, 0.0], [39.6, 0.6, -0.5, -0.15, 1.0, 5.0, 0.0],
	[37.0, -5.4, -0.3, 0.03, 1.0, 3.0, 0.2], [39.0, 0.6, -0.3, -0.39, 1.0, 4.0, 0.0], [42.5, -0.9, 0.3, 0.11, 0.5, 6.0, 0.0],
	[43.0, 3.2, 2.5, 0.31, 1.0, 3.0, -0.9], [37.0, -4.0, 1.2, 0.0, 1.0, 1.0, 0.0], [44.0, 0.0, 0.0, -0.1, 1.0, 10.5, 0.0]]
const PICTURES := 45
# Metres from one picture to the next, at any rate.
const STEP_M := 0.6
const HIDDEN_S := 0.25
# A ball set down at the foot of the wall is the longest: from there the lens can only look down on it.
const LOW_S := 0.55

var t := T.new("pit_lens_step_test")
var game
var player
var pit
var rows := []
# How far from its place each roll began, metres.
var strays: Array[float] = []
var label := ""


# Looks after everything else has moved the lens.
class Eye:
	extends Node
	var test

	func _process(delta: float) -> void:
		if test.label != "":
			test.look(delta)


func _initialize() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	if t.check("the Pit stands its hoist", pit != null):
		if T.plant_active("--plant-instant"):
			game.camera.channel = _instant
		var eye := Eye.new()
		eye.test = self
		eye.process_priority = 100000
		root.add_child(eye)
		for roll: Array in ROLLS:
			await _roll(roll)
		_judge()
	quit(t.verdict())


func _roll(roll: Array) -> void:
	var rig = pit.rig
	var out: Vector3 = rig.bearings[SKIP]
	var middle: Vector3 = rig.global_position
	player.reset_to(middle + out * 100.0 + Vector3.UP * 30.0, Vector3.ZERO)
	for i in 50:
		_tip(roll[4])
		await physics_frame
	var at: Vector3 = middle + out * float(roll[0]) + out.cross(Vector3.UP) * float(roll[1])
	# Off the iron's edge the ball stands on the land.
	var ground: Rig.Ground = rig.ground
	at.y = ground.height(at.x, at.z) + 1.05
	var aim := (-out).rotated(Vector3.UP, roll[2])
	player.reset_to(at, aim * float(roll[5]))
	game.camera.snap(aim, roll[3])
	for i in 6:
		_tip(roll[4])
		await process_frame
	var ball: PlayerBall = player
	strays.append(ball.shown_position().distance_to(at))
	label = str(roll)
	for i in PICTURES:
		_tip(roll[4])
		game.camera.yaw += float(roll[6]) / 60.0
		await process_frame
	label = ""


func _tip(share: float) -> void:
	pit.hoist.phase = Hoist.Phase.SKIP
	pit.hoist.last_skip = SKIP
	pit.hoist.height = Hoist.LEVEL * share
	pit.hoist.speed = 0.0
	pit.hoist.open_left = 0.0
	pit.hoist.idle = 0.0
	pit.ore.clear()


func look(delta: float) -> void:
	var ball: Vector3 = player.shown_position()
	var cam: Camera3D = game.camera.cam
	var eye := cam.global_position
	var before: Dictionary = rows[-1] if not rows.is_empty() and rows[-1].roll == label else {}
	var hidden := _blind(ball, eye)
	var low := cam.is_position_behind(ball) or cam.unproject_position(ball).y > root.get_visible_rect().size.y
	rows.append({"roll": label, "off": eye - ball, "deep": pit.rig.surface(eye.x, eye.z) - eye.y,
		"step": (eye - ball).distance_to(before.off) if not before.is_empty() else 0.0,
		"hidden": (before.get("hidden", 0.0) + delta) if hidden else 0.0, "low": (before.get("low", 0.0) + delta) if low else 0.0})


func _judge() -> void:
	t.check("every roll is seen", rows.size() == ROLLS.size() * PICTURES, "%d pictures" % rows.size())
	var _ok := t.check("every roll begins at its place", strays.max() < 3.0, "%.1f m off at most" % strays.max())
	for row: Array in [["the lens never jumps", "step", STEP_M, "m in one picture"], ["the lens is never inside the iron", "deep", 0.02, "m deep"],
			["no iron stays between the lens and the ball", "hidden", HIDDEN_S, "s"], ["the ball does not stay under the lower edge", "low", LOW_S, "s"]]:
		var worst: Dictionary = rows[0]
		for one: Dictionary in rows:
			worst = one if one[row[1]] > worst[row[1]] else worst
		t.check(row[0], worst[row[1]] <= row[2], "%.2f %s, roll %s" % [worst[row[1]], row[3], worst.roll])


# A guard as it was: from its usual place to the nearest one that sees the ball, within a picture.
func _instant(eye: Vector3, ball: Vector3, _looks: Vector3) -> Vector3:
	var share := 1.0
	while share > 0.45 and _blind(ball, ball.lerp(eye, share)):
		share -= 0.1
	var out := ball.lerp(eye, share)
	out.y = maxf(out.y, pit.rig.surface(out.x, out.z) + 0.6)
	return out


func _blind(ball: Vector3, eye: Vector3) -> bool:
	for k in range(1, 20):
		var on := ball.lerp(eye, k / 20.0)
		if on.y < pit.rig.surface(on.x, on.z) - 0.02:
			return true
	return false
