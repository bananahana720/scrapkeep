# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# Metres from the foot of the water, up the ramp, where a ball lies still before it sets off.
const RESTS := [-18.0, -10.0, -4.0, 0.0, 4.0, 8.0, 12.0, 24.0]
# Where a ball crosses the edge of the water, which way it rolls (degrees off straight in), how fast, and what the
# player holds from there: x to the side it already rolls to, y towards the gate.
const GRAZES := [
	{"name": "along the foot", "at": Vector2(-10, 1), "off": 80.0, "speed": 12.0, "hold": Vector2(1, 0)},
	{"name": "along the foot, fast", "at": Vector2(-10, 1), "off": 80.0, "speed": 24.0, "hold": Vector2(1, 0)},
	{"name": "half in, steers out", "at": Vector2(2, 1), "off": 40.0, "speed": 12.0, "hold": Vector2(1, -1)},
	{"name": "half in, steers out, fast", "at": Vector2(2, 1), "off": 40.0, "speed": 20.0, "hold": Vector2(1, -1)},
	{"name": "nearly straight, turns to the side", "at": Vector2(6, 1), "off": 20.0, "speed": 12.0, "hold": Vector2(1, 0)},
	{"name": "slowly to the side", "at": Vector2(0, 6), "off": 90.0, "speed": 3.0, "hold": Vector2(1, 0)},
	{"name": "slowly out", "at": Vector2(0, 6), "off": 180.0, "speed": 4.0, "hold": Vector2(0, -1)},
	{"name": "lies there, steers to the side", "at": Vector2(0, 6), "off": 0.0, "speed": 0.0, "hold": Vector2(1, 0)},
	{"name": "straight, turns back", "at": Vector2(0, 1), "off": 0.0, "speed": 11.0, "hold": Vector2(0, -1)},
]
var t
var game
var w
var d
var hz := 90
var rides := 0


func _initialize() -> void:
	t = T.new("dam_water_carries_test")
	if t.refused:
		return
	_run.call_deferred()


# Holding forward is enough: the water takes a ball that set off from rest right before it or on it. It takes nobody
# who is on the way out.
func _run() -> void:
	await _boot()
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _start()
		for from in RESTS:
			await _from_rest(from)
		for graze in GRAZES:
			for side in [-1.0, 1.0]:
				await _graze(graze, side)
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
	await physics_frame
	await physics_frame
	game.events.world_fact.connect(func(id: String, _at: Vector3): rides += int(id == "ride_sheet"))


func _start() -> void:
	game.player.source.hold = {}
	rides = 0
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	_wait_here()
	game.ctx.spawner.strike(w, "ram", 1.0)
	await physics_frame


func _wait_here() -> void:
	game.player.source.hold = {}
	game.player.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))


# The first gate, open in the middle and staying open.
func _open_gate() -> void:
	_wait_here()
	d.riding = false
	w.posture_model().chunks = 3
	# The drum swings for two seconds from a blow that counted.
	for tick in hz * 2:
		await physics_frame
	d.count = Count.new()
	d.count.time = Count.COUNT
	d.count.duration = 12.0
	rides = 0
	await physics_frame


func _put(at: Vector2, velocity := Vector3.ZERO) -> void:
	var foot: Vector3 = d.foot(w)
	game.player.reset_to(game.ctx.terrain.drop_point(foot.x + at.x, foot.z + at.y, 1.05), velocity)
	game.camera.yaw = PI


func _from_rest(from: float) -> void:
	await _open_gate()
	_put(Vector2(0, from))
	game.player.source.hold = {"move": Vector2.DOWN}
	var foot: Vector3 = d.foot(w)
	var caught := INF
	var push := 0.0
	var peak := 0.0
	var speed := 0.0
	for tick in hz * 7:
		await physics_frame
		var at: Vector3 = game.player.shown_position()
		var up: float = game.player.body().linear_velocity.y
		if rides > 0 and caught == INF:
			caught = at.z - foot.z
			speed = game.player.planar_velocity().length()
		push = maxf(push, up)
		peak = maxf(peak, at.y)
		if w.chunks_left() < 3:
			break
	print("REST %d Hz from %.0f: caught %.1f m at %.1f m/s, up %.1f m/s, peak %.1f, left %d, %s" % [hz, from, caught, speed, push, peak, w.chunks_left(), game.player.shown_position() - foot])
	t.eq("%d Hz, from rest %.0f m up the ramp: the water carries it onto the drum" % [hz, from], w.chunks_left(), 2)


func _graze(graze: Dictionary, side: float) -> void:
	await _open_gate()
	var way: Vector3 = Vector3.BACK.rotated(Vector3.UP, deg_to_rad(graze.off) * side)
	_put(Vector2(graze.at.x * side, graze.at.y), way * graze.speed)
	# Looking at the gates, the right hand is -x.
	game.player.source.hold = {"move": Vector2(-graze.hold.x * side, graze.hold.y)}
	var foot: Vector3 = d.foot(w)
	var peak := 0.0
	var deep := 0.0
	for tick in roundi(hz * 1.5):
		await physics_frame
		var at: Vector3 = game.player.shown_position()
		peak = maxf(peak, at.y - game.ctx.terrain.height(at.x, at.z))
		deep = maxf(deep, at.z - foot.z)
	print("GRAZE %d Hz %s %+d: rides %d, peak %.1f, deepest %.1f, ends %s" % [hz, graze.name, side, rides, peak, deep, game.player.shown_position() - foot])
	t.check("%d Hz, %s (%+d): the water leaves it alone" % [hz, graze.name, side], rides == 0 and peak < 2.0, str([rides, peak]))
