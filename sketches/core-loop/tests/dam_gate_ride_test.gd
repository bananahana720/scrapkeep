# smoke: solo fixed-fps=90 timeout=300s
# guards: src/combat/warden_dam.gd sheet_live
extends SceneTree

const Game := preload("res://src/game.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# How much of its speed a ball may lose on the way up to the drum. The game runs at 90 Hz; the coarser 60 Hz costs a
# very fast ball a little more.
const LOSS := {60: 0.07, 90: 0.05, 120: 0.05}
var t
var game
var w
var d
var hz := 90
var rides := 0


func _initialize() -> void:
	t = T.new("dam_gate_ride_test")
	if t.refused:
		return
	_run.call_deferred()


# Only a ball the water carries breaks a piece off the Dam's Warden, and the water carries it onto the drum at full speed.
func _run() -> void:
	await _boot()
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _start()
		await _without_the_water()
		for speed in [47.0, 30.0, 16.0]:
			await _ride(speed)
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
	await physics_frame
	await physics_frame
	game.events.world_fact.connect(func(id: String, _at: Vector3): rides += int(id == "ride_sheet"))


func _start() -> void:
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
	game.player.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))


# A new stage gives the run its own hull again, and three fights in a row would wear it out. A dead ball never rides.
func _stay_alive() -> void:
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)


# The next open gate, with no timber on its way down and a second or more left.
func _open_gate() -> void:
	_wait_here()
	_stay_alive()
	for tick in hz * 25:
		if d.sheet_live() and d.count.time >= Count.COUNT + d.TIMBER_TIME and d.count.time < Count.COUNT + 1.5:
			return
		await physics_frame


# Balls thrown at the drum past the open water: from both sides, from above and from behind.
func _without_the_water() -> void:
	rides = 0
	for from in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3(0, 0.4, 1).normalized()]:
		await _open_gate()
		# The drum comes down to the crest once a ball is near.
		game.player.reset_to(d.crest(w) + from * 9.0, -from * 30.0)
		var near := INF
		var open := true
		for tick in hz / 2:
			await physics_frame
			open = open and d.sheet_live()
			near = minf(near, game.player.shown_position().distance_to(w.family_point_at()))
		var label := "%d Hz, thrown from %s: " % [hz, from]
		t.check(label + "the ball meets the drum while the water runs", open and near <= Dam.CORE_RADIUS + game.player.tuning.RADIUS, "%.2f m" % near)
		t.eq(label + "it breaks no piece", w.chunks_left(), 3)
	t.eq("%d Hz: none of them was a ride" % hz, rides, 0)


func _ride(speed: float) -> void:
	await _open_gate()
	rides = 0
	var left: int = w.chunks_left()
	var label := "%d Hz, piece %d at %d m/s: " % [hz, 4 - left, speed]
	var foot: Vector3 = d.foot(w)
	game.player.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z + 1.0, 1.05), Vector3.BACK * speed)
	var slowest := INF
	var near := INF
	var hit := false
	for tick in hz * 4:
		await physics_frame
		slowest = minf(slowest, game.player.planar_velocity().length())
		if not is_instance_valid(w) or not game.flow.sealed or w.chunks_left() < left:
			hit = true
			break
		near = minf(near, game.player.shown_position().distance_to(w.family_point_at()))
	print("RIDE %s hit %s slowest %.2f near %.2f rides %d" % [label, hit, slowest, near, rides])
	t.check(label + "the ball lands on the drum, not over it", hit, "nearest %.2f m" % near)
	t.check(label + "it keeps its speed", slowest >= speed * (1.0 - LOSS[hz]), "%.2f m/s" % slowest)
	t.eq(label + "it counts as one ride", rides, 1)
