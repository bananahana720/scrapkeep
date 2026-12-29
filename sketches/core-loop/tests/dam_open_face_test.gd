# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# The open face of the Dam's Warden takes any ball that comes with speed: off the wave, off a hook or out of a jump. Shut
# it takes none, and open it takes none that only leans on it.
# PLANT --plant-shut -> [60 Hz: a hook off the wave and a flight into the open drum takes a part off]: the gate is shut

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# Where a player let go of the rock beside the west lane (across and along from the Warden's home, and the height), and how
# fast they flew.
const LET_GO := Vector3(-39.2, 6.4, -19.9)
const FLEW := 26.9

var t := T.new("dam_open_face_test")
var game
var w
var d


func _initialize() -> void:
	_run.call_deferred()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# The west gate stands open and the ball lies far from it.
func _open() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	game.player.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))
	game.ctx.spawner.strike(w, "ram", 1.0)
	await _ticks(3)
	d.count = Count.new()
	d.count.lane = -1
	d.count.time = Count.COUNT
	d.count.duration = 60.0


func _rock() -> Vector3:
	return Vector3(w.home.x + LET_GO.x, LET_GO.y, w.home.z + LET_GO.z)


# The ball rolls in at the foot of the water until the water has it.
func _carried(hz: int) -> bool:
	var foot: Vector3 = d.foot(w)
	game.player.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z - 6.0, 1.05), Vector3.BACK * 20.0)
	for i in hz:
		await physics_frame
		if d.riding:
			return true
	return false


func _hang(at: Vector3, ticks: int) -> void:
	for i in ticks:
		game.player.reset_to(at)
		await physics_frame


func _shut_for_the_plant() -> void:
	if T.plant_active("--plant-shut"):
		d.count.time = -3.0


# Lets go and flies free. True once a part is off.
func _fly(hz: int, speed: float) -> bool:
	var parts: int = w.chunks_left()
	var near := INF
	# At where the drum stands or hangs, a little high for the fall on the way.
	var to: Vector3 = w.family_point_at() - _rock()
	var fall: float = game.player.tuning.f("gravity") * to.length() / speed * 0.5
	game.player.reset_to(_rock(), (to.normalized() * speed + Vector3.UP * fall).limit_length(speed))
	for i in int(hz * 1.5):
		await physics_frame
		near = minf(near, game.player.shown_position().distance_to(w.family_point_at()))
		if w.chunks_left() < parts:
			break
	print("FLY nearest %.1f m, parts %d of %d" % [near, w.chunks_left(), parts])
	return w.chunks_left() < parts


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var says := "%d Hz: " % hz
		await _open()
		t.check(says + "the water takes the ball", await _carried(hz))
		await _hang(_rock(), int(hz * 0.5))
		_shut_for_the_plant()
		t.check(says + "a hook off the wave and a flight into the open drum takes a part off", await _fly(hz, FLEW))
		await _open()
		await _hang(_rock(), int(hz * 0.5))
		_shut_for_the_plant()
		t.check(says + "the same flight without the wave takes a part off", await _fly(hz, FLEW))
		await _open()
		await _hang(_rock(), int(hz * 0.5))
		d.count.time = -3.0
		t.check(says + "with the gate shut it takes nothing", not await _fly(hz, FLEW))
		await _open()
		await _hang(_rock(), int(hz * 0.5))
		var parts: int = w.chunks_left()
		for i in int(hz * 0.5):
			game.player.reset_to(w.family_point_at() + Vector3.FORWARD * 5.0, Vector3.BACK * 3.0)
			await physics_frame
		t.check(says + "a ball that leans on it takes nothing", w.chunks_left() == parts)
	quit(t.verdict())
