# smoke: solo fixed-fps=60 timeout=300s
extends SceneTree

# A ball rolls round the foot of the Flume's Warden while the player looks one way. The lens as it is drawn, after everything
# that moves it, goes round the drawn housing. It is inside only while the Warden stands right behind the ball, and then all
# of the housing is gone: nobody sees it hollow.
# PLANT --plant-no-hull -> [90 Hz, 8 m/s, level, looks 0: it keeps its distance from the ball]
# PLANT --plant-hollow -> [90 Hz, 8 m/s, level, looks 0: his inside does not show]
# PLANT --plant-coat -> [90 Hz, 8 m/s, level, looks 0: nothing else opens his shell]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Driver := preload("res://src/combat/warden_flume.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
# From his middle to the ball's: it all but touches his foot.
const FOOT := 9.7
const SECONDS := 4.0
# Further than this from right behind the ball there is always a place beside him.
const BEHIND_DEG := 60.0
# A part with more glass than this is as good as gone, and a shell with more than that lets its inside be seen.
const GONE := 0.9
const OPEN := 0.3
const BLINK_S := 0.15
const APART := Vector2(4.5, 12.0)

var t := T.new("camera_flume_warden_test")
var game
var driver
var pump
var hz := 90
var eye := Eye.new()


# The last node to run in a picture, so it reads the lens as it is drawn.
class Eye extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096

	func _process(_delta: float) -> void:
		if look.is_valid():
			look.call()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for rate: int in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _start()
		for speed: float in [8.0, 14.0]:
			for pitch: float in [0.0, -15.0]:
				for heading: float in [0.0, 135.0]:
					await _round(speed, pitch, heading)
		game.free()
		await physics_frame
	eye.free()
	quit(t.verdict())


func _start() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 9:
		await physics_frame
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 9:
		await physics_frame
	var w = game.flow.warden
	driver = w.mount_driver
	# A game without a picture builds no looks.
	pump = View.new()
	w.add_child(pump)
	pump.build(w)
	driver.bind_pump(pump)
	game.flow.wake_warden()
	if eye.get_parent() == null:
		root.add_child(eye)
	if T.plant_active("--plant-no-hull"):
		w.find_child("LensHull", true, false).free()
	if T.plant_active("--plant-hollow"):
		pump.housing().clear()
	for i in 9:
		await physics_frame


func _round(speed: float, pitch: float, heading: float) -> void:
	var centre: Vector3 = driver.pressure.origin
	var look := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(heading))
	var body: RigidBody3D = game.player.body()
	# It starts so that he is behind the ball half way.
	var angle := deg_to_rad(heading) - speed * SECONDS * 0.5 / FOOT
	game.player.reset_to(centre + Vector3.BACK.rotated(Vector3.UP, angle) * FOOT + Vector3.UP * 1.05)
	game.camera.snap(look, deg_to_rad(pitch))
	var bell := pump.find_child("Bell", true, false) as MeshInstance3D
	var column := pump.find_child("Column", true, false) as MeshInstance3D
	var seen := {"pictures": 0, "inside": 0, "stray": 0, "hollow": 0, "longest": 0, "near": INF, "far": 0.0, "at": "", "out": 0, "coat": 0, "beside": false}
	eye.look = func() -> void:
		var cam: Camera3D = game.camera.cam
		var ball: Vector3 = game.player.shown_position()
		var lens := cam.global_position
		var inside: bool = Driver.houses(lens - centre)
		var behind := rad_to_deg(((centre - ball) * Vector3(1, 0, 1)).angle_to((lens - ball) * Vector3(1, 0, 1)))
		seen.pictures += 1
		seen.inside += int(inside)
		if inside and behind > BEHIND_DEG:
			seen.stray += 1
			seen.at = "ball %s lens %s" % [ball.snappedf(0.1), lens.snappedf(0.1)]
		var shows: bool = (inside or pump.glass(bell) > OPEN) and pump.glass(column) < GONE
		seen.hollow = seen.hollow + 1 if shows else 0
		seen.longest = maxi(seen.longest, seen.hollow)
		seen.near = minf(seen.near, lens.distance_to(ball))
		seen.far = maxf(seen.far, lens.distance_to(ball))
		seen.out += int(not cam.is_position_in_frustum(ball))
		# A coat that thins right before the lens shows what stands behind the shell, whatever the shell's own glass says.
		# The coats of a picture are chosen by the lens of the one before.
		seen.coat += int(seen.beside and game.combat.view_cover.covers(bell))
		seen.beside = (lens - centre).slide(Vector3.UP).length() < View.HOUSING_NEAR
		if T.plant_active("--plant-coat"):
			for part: MeshInstance3D in pump.housing():
				View.NearLens.leave_to_itself(part, false)
	# Half the rounds are ridden shooting: the lens stands beside the ball then.
	game.player.source.hold = {"fire_held": heading > 0.0}
	for tick in int(SECONDS * hz):
		var now: Vector3 = game.player.shown_position()
		var out := (now - centre).slide(Vector3.UP)
		var goal := centre + out.normalized().rotated(Vector3.UP, speed * 0.25 / FOOT) * FOOT
		body.linear_velocity = (goal - now).slide(Vector3.UP).normalized() * speed + Vector3.UP * body.linear_velocity.y
		driver.pressure.warning = 0.0
		game.run.hp = game.run.max_hp
		await physics_frame
	eye.look = Callable()
	var label := "%d Hz, %.0f m/s, %s, looks %.0f" % [hz, speed, "level" if pitch == 0.0 else "down", heading]
	print("LENS %s: %s" % [label, seen])
	t.check(label + ": he does stand behind the ball on the way", seen.inside > 0)
	t.check(label + ": the lens goes round him wherever there is room", seen.stray == 0, "%d of %d pictures, %s" % [seen.stray, seen.pictures, seen.at])
	t.check(label + ": his inside does not show", seen.longest / 60.0 <= BLINK_S, "%.2f s in a row" % (seen.longest / 60.0))
	t.eq(label + ": nothing else opens his shell", seen.coat, 0)
	t.check(label + ": it keeps its distance from the ball", seen.near >= APART.x and seen.far <= APART.y, "%.1f to %.1f m" % [seen.near, seen.far])
	t.eq(label + ": the ball is in the picture", seen.out, 0)
