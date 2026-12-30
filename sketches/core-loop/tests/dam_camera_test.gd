# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# What the player sees in the fight with the Dam's Warden: the lens as it is drawn, after everything that moves it.
# It stays over the ground and away from the ball, nothing hides the ball from it, and it looks where the player points it.
# What wears the see-through paint opens before the ball and does not hide it.
# When the fight is over nothing of the Warden holds the camera.
# PLANT --plant-low-lens -> [90 Hz, at the gate, looks out: the lens is over the ground]
# PLANT --plant-plain-wall -> [90 Hz, rolls into the bend before the west gate, looks out: nothing hides the ball]
# PLANT --plant-held -> [90 Hz, won: the arm is the player's again]

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const ClearSight := preload("res://tests/support/clear_sight.gd")
# The camera keeps the lens 0.35 m over the ground.
const OVER_M := 0.3
# Nearest and farthest from the ball. Measured: 7.0 to 7.9 m at rest, 5.5 to 8.2 m on a roll, 5.8 to 8.4 m on the water.
const RESTS := Vector2(6.5, 8.5)
const MOVES := Vector2(5.0, 9.0)
# In the bend of the banked wall the lens gives way as near as it has to, but never loses the ball.
# NOT CHECKED: the pocket behind that bend, before the west gate, ball at x -22, z 606. There the wall hides the ball
# from a lens that looks at the dam, and one that looks out comes as near as 1.9 m.
const BENDS := Vector2(0.0, 9.0)
const AIM_DEG := 0.5
# Before a bank or a wall the lens may stand in the ground, which is not drawn from there. So its height counts only
# where the ground behind the ball is level this far, past the farthest lens at rest.
const BEHIND_M := 9.0
const LEVEL_M := 0.8
# The arm may stand this much over the player's pitch by itself. Whatever holds on to it raises it by 0.4.
const HELD := 0.3
# Name, ball x and z, whether the lens looks at the dam, pitch.
const POSES := [["in the yard, looks out", 0.0, 596.0, false, 0.5], ["at the gate, looks at it", 0.0, 606.0, true, 0.0],
	["at the gate, looks up", 0.0, 606.0, true, 0.5], ["at the gate, looks out", 0.0, 606.0, false, 0.0],
	["at the gate, looks out and up", 0.0, 606.0, false, 0.5], ["at the gate, looks out and down", 0.0, 606.0, false, -0.4],
	["between gates, looks at it", 11.0, 606.0, true, 0.0], ["under the drum, looks at it", 0.0, 584.0, true, 0.5],
	["under the drum, looks out", 0.0, 584.0, false, 0.3]]
# Name, where the ball starts, which way it rolls at 20 m/s, for how many seconds, where the lens looks, pitch, distance.
const ROLLS := [["rolls past the gates, looks ahead", Vector2(-6, 606), Vector3.RIGHT, 1.5, Vector3.RIGHT, -0.2, MOVES],
	["rolls past the gates, looks at them", Vector2(-6, 606), Vector3.RIGHT, 1.5, Vector3.BACK, 0.3, MOVES],
	["rolls past the gates, looks out", Vector2(-6, 606), Vector3.RIGHT, 1.5, Vector3.FORWARD, 0.3, MOVES],
	["rolls into the bend before the west gate, looks ahead", Vector2(4, 604), Vector3.LEFT, 1.5, Vector3.LEFT, -0.2, BENDS],
	["rolls into the bend before the west gate, looks out", Vector2(4, 604), Vector3.LEFT, 1.5, Vector3.FORWARD, 0.3, BENDS],
	["rolls under the drum to the dam", Vector2(0, 566), Vector3.BACK, 1.8, Vector3.BACK, 0.3, MOVES],
	["rolls under the drum from the dam", Vector2(0, 604), Vector3.FORWARD, 1.8, Vector3.FORWARD, 0.3, MOVES]]

var t
var game
var w
var d
var home := Vector3.ZERO
var eye: Eye
var hz := 90
var _held_nodes: Array[Node3D] = []


# The last node to run in a picture, so it reads the lens as it is drawn.
class Eye extends Node:
	var game
	var low := false
	var look := Vector2.ZERO
	var seen := {}

	func _init() -> void:
		process_priority = 4096

	func start(heading: Vector3, pitch: float) -> void:
		game.camera.snap(heading, pitch)
		look = Vector2(game.camera.yaw, game.camera.pitch)
		clear()

	func clear() -> void:
		seen = {"pictures": 0, "over": INF, "near": INF, "far": 0.0, "level": 0, "aim": 0.0, "hidden": 0, "by": "", "out": 0, "raised": 0.0, "at": "", "near_at": ""}

	func _process(_delta: float) -> void:
		if seen.is_empty():
			return
		var cam: Camera3D = game.camera.cam
		var ball: Vector3 = game.player.shown_position()
		if low:
			cam.global_position.y = game.ctx.terrain.floor_height(cam.global_position.x, cam.global_position.z) - 0.5
		var lens := cam.global_position
		var over: float = lens.y - game.ctx.terrain.floor_height(lens.x, lens.z)
		var level := _level(ball, lens)
		seen.level += int(level)
		if level and over < seen.over:
			seen.over = over
			seen.at = "ball %s lens %s" % [ball.snapped(Vector3.ONE * 0.1), lens.snapped(Vector3.ONE * 0.1)]
		seen.pictures += 1
		if lens.distance_to(ball) < seen.near:
			seen.near = lens.distance_to(ball)
			seen.near_at = "ball %s lens %s" % [ball.snapped(Vector3.ONE * 0.1), lens.snapped(Vector3.ONE * 0.1)]
		seen.far = maxf(seen.far, lens.distance_to(ball))
		var pointed := Vector3.FORWARD.rotated(Vector3.RIGHT, look.y).rotated(Vector3.UP, look.x)
		seen.aim = maxf(seen.aim, rad_to_deg(pointed.angle_to(-cam.global_basis.z)))
		seen.raised = maxf(seen.raised, game.camera.pitch - game.camera.arm.rotation.x)
		seen.out += int(not cam.is_position_in_frustum(ball))
		var hit := ClearSight.hides(cam, ball, [game.player.body().get_rid()])
		if not hit.is_empty():
			seen.hidden += 1
			seen.by = "%s at %s" % [hit.collider.name, (hit.position as Vector3).snapped(Vector3.ONE * 0.1)]

	func _level(ball: Vector3, lens: Vector3) -> bool:
		var way := Vector3(lens.x - ball.x, 0.0, lens.z - ball.z).normalized()
		var under: float = game.ctx.terrain.floor_height(ball.x, ball.z)
		for i in int(BEHIND_M):
			var at := ball + way * (i + 1.0)
			if absf(game.ctx.terrain.floor_height(at.x, at.z) - under) > LEVEL_M:
				return false
		return true


func _initialize() -> void:
	t = T.new("dam_camera_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	t.eq("the hole round the ball is worked out as the shader draws it", ClearSight.formula("chase_coverage").md5_text(), ClearSight.HOLE_FORMULA)
	await _boot()
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _start()
		await _stands()
		await _rolls()
		await _leaves()
		await _wins()
	_drop_held()
	eye.queue_free()
	game.queue_free()
	await process_frame
	quit(t.verdict())


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	eye = Eye.new()
	eye.game = game
	eye.low = T.plant_active("--plant-low-lens")
	root.add_child(eye)
	await physics_frame
	await physics_frame


func _start() -> void:
	eye.seen = {}
	_drop_held()
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _fight()


func _fight() -> void:
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	home = w.home
	if T.plant_active("--plant-plain-wall"):
		for view: MeshInstance3D in game.world.pipe_works.get_node("PipeLook/return_wall").find_children("*", "MeshInstance3D", true, false):
			view.material_override = StandardMaterial3D.new()
	_ball(Vector2(0, 500), Vector3.ZERO)
	game.ctx.spawner.strike(w, "ram", 1.0)
	await physics_frame


func _ball(at: Vector2, speed: Vector3) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.y, 1.05), speed)


# The last lamp never comes on, so no water moves the ball.
func _wait(seconds: float) -> void:
	for i in int(seconds * hz):
		if is_instance_valid(w) and w.hp > 0.0:
			d.count.time = -2.0
		await physics_frame


func _judge(label: String, apart: Vector2) -> void:
	var s := eye.seen
	print("LENS %s level %d over %.2f near %.2f far %.2f aim %.2f hidden %d/%d %s out %d raised %.2f low: %s near: %s" % [label, s.level, s.over, s.near, s.far, s.aim, s.hidden, s.pictures, s.by, s.out, s.raised, s.at, s.near_at])
	t.check(label + ": the lens is over the ground", s.level > 0 and s.over >= OVER_M, "%.2f m in %d of %d pictures, %s" % [s.over, s.level, s.pictures, s.at])
	t.check(label + ": it keeps its distance from the ball", s.near >= apart.x and s.far <= apart.y, "%.2f to %.2f m, %s" % [s.near, s.far, s.near_at])
	t.check(label + ": nothing hides the ball", s.hidden == 0, "%d of %d pictures, %s" % [s.hidden, s.pictures, s.by])
	t.eq(label + ": the ball is in the picture", s.out, 0)
	t.check(label + ": it looks where the player points it", s.aim <= AIM_DEG, "%.2f degrees off" % s.aim)


func _stands() -> void:
	for pose: Array in POSES:
		_ball(Vector2(pose[1], pose[2]), Vector3.ZERO)
		eye.start(Vector3.BACK if pose[3] else Vector3.FORWARD, pose[4])
		await _wait(0.6)
		eye.clear()
		await _wait(0.2)
		_judge("%d Hz, %s" % [hz, pose[0]], RESTS)
	t.check("%d Hz: the fight is on" % hz, game.flow.engaged() and w.hp > 0.0)


func _rolls() -> void:
	for roll: Array in ROLLS:
		_ball(roll[1], roll[2] * 20.0)
		eye.start(roll[4], roll[5])
		await _wait(0.1)
		eye.clear()
		await _wait(roll[3])
		_judge("%d Hz, %s" % [hz, roll[0]], roll[6])


func _free_again(label: String) -> void:
	for pose: Array in [POSES[0], POSES[3]]:
		_ball(Vector2(pose[1], pose[2]), Vector3.ZERO)
		eye.start(Vector3.FORWARD, pose[4])
		await _wait(0.6)
		eye.clear()
		await _wait(0.2)
		_judge("%d Hz, %s, %s" % [hz, label, pose[0]], RESTS)
		t.check("%d Hz, %s: the arm is the player's again" % [hz, label], eye.seen.raised < HELD, "%.2f rad, %s" % [eye.seen.raised, pose[0]])


func _leaves() -> void:
	_hold()
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	t.check("%d Hz: the fight was left" % hz, not game.flow.engaged())
	w = game.flow.warden
	d = w.mount_driver
	await _free_again("left")
	await _fight()


func _drop_held() -> void:
	game.camera.set_contact_subject(null)
	for node in _held_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_held_nodes.clear()


# Whatever of the Warden asked the camera for something and forgot to end it.
func _hold() -> void:
	if T.plant_active("--plant-held"):
		var left := Node3D.new()
		root.add_child(left)
		left.global_position = home
		_held_nodes.append(left)
		game.camera.set_contact_subject(left)


func _wins() -> void:
	for speed in [47.0, 30.0, 16.0]:
		_ball(Vector2(0, 500), Vector3.ZERO)
		for tick in hz * 25:
			if d.sheet_live() and d.count.time >= Count.COUNT + d.TIMBER_TIME and d.count.time < Count.COUNT + 1.5:
				break
			# The lamps are not looked at here.
			if d.count.time > 0.0:
				d.count.time = maxf(d.count.time, Count.COUNT - 0.2)
			await physics_frame
		var left: int = w.chunks_left()
		var foot: Vector3 = d.foot(w)
		_ball(Vector2(foot.x, foot.z + 1.0), Vector3.BACK * speed)
		eye.start(Vector3.BACK, 0.1)
		await physics_frame
		eye.clear()
		var highest := -INF
		for tick in hz * 4:
			await physics_frame
			highest = maxf(highest, game.player.shown_position().y)
			if not is_instance_valid(w) or not game.flow.sealed or w.chunks_left() < left:
				break
		for tick in hz / 2:
			await physics_frame
		_judge("%d Hz, the water lifts it at %d m/s" % [hz, speed], MOVES)
		print("LENS rose to %.1f, sealed %s" % [highest, game.flow.sealed])
	t.check("%d Hz: the fight is won" % hz, not game.flow.sealed)
	_hold()
	await _free_again("won")
