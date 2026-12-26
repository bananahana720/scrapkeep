# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# The winch that opens a gate of the Dam lets the drum of its Warden down into the stream. There a ball that only rolls
# meets the open eye, wherever in the lane it comes in, when its player steers at the eye and nothing else. The drum moves
# sideways along its rail and never towards the ball.
# PLANT --plant-high -> [60 Hz: 0.6 s after the gate opens it stands where a ball rolls]: the drum stays up
# PLANT --plant-follows -> [120 Hz, part 1, 10 m aside at 24 m/s, drifting 0: until the last metres it stands in the middle of its lane]: it stands before the ball the whole way

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("dam_drum_down_test")
var game
var w
var d


func _initialize() -> void:
	_run.call_deferred()


# A fight in its first or second part, the lamps of the middle or the east gate about to light up, the ball in the yard.
func _fight(phase: int, lane: int) -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	_wait(lane * Count.PITCH)
	game.ctx.spawner.strike(w, "ram", 1.0)
	d.count = Count.new()
	d.count.phase = phase
	d.count.lane = lane
	d.count.time = 2.0
	for i in 3:
		await physics_frame


func _wait(across: float) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(w.home.x + across, 516.0, 1.05))


# Where the drum stands. The plant leaves it hanging.
func _drum() -> Vector3:
	var at: Vector3 = w.family_point_at()
	return at + Vector3.UP * (d.HANGS - Count.STANDS) if T.plant_active("--plant-high") else at


func _comes_down(hz: int) -> void:
	await _fight(1, 0)
	_wait(0.0)
	var shut: float = w.family_point_at().y
	while d.count.time < Count.COUNT:
		await physics_frame
	for i in ceili(0.6 * hz):
		_wait(0.0)
		await physics_frame
	var open := _drum()
	t.check("%d Hz: shut the drum hangs over the yard" % hz, shut > 9.0, "%.1f m" % shut)
	t.check("%d Hz: 0.6 s after the gate opens it stands where a ball rolls" % hz, open.y < Count.STANDS + 0.4 and absf(open.x - w.home.x) < 0.5, str(open))


# The player looks at the eye and rolls. No water has to carry them.
func _steers_at_it(hz: int, phase: int, lane: int, aside: float, speed: float, drifts := 0.0) -> void:
	await _fight(phase, lane)
	d.timber = false
	d.count.time = Count.COUNT
	d.count.duration = 9.0
	var middle: float = w.home.x + lane * Count.PITCH
	var foot: Vector3 = d.foot(w)
	game.player.reset_to(game.ctx.terrain.drop_point(middle + aside, foot.z - 14.0, 1.05), Vector3(drifts, 0.0, speed))
	game.player.source.hold = {"move": Vector2(0, 1)}
	var parts: int = w.chunks_left()
	var off := 0.0
	var along := 0.0
	var before: float = INF
	for i in 5 * hz:
		await physics_frame
		if w.chunks_left() < parts:
			break
		var drum: Vector3 = w.family_point_at()
		if T.plant_active("--plant-follows"):
			drum.x = game.player.shown_position().x
		game.camera.snap(((drum - game.player.shown_position()) * Vector3(1, 0, 1)).normalized())
		if d.crest(w).z - game.player.shown_position().z > d.MEETS_M + 1.0:
			off = maxf(off, absf(drum.x - middle))
		if before != INF:
			along = maxf(along, before - drum.z)
		before = drum.z
	game.player.source.hold = {}
	var says := "%d Hz, part %d, %.0f m aside at %.0f m/s, drifting %.0f: " % [hz, phase, aside, speed, drifts]
	t.check(says + "steering at the eye takes a part off", w.chunks_left() < parts, str(game.player.shown_position()))
	t.check(says + "until the last metres it stands in the middle of its lane", off < 0.6, "%.1f m" % off)
	t.check(says + "it never comes towards the ball", along < 0.05, "%.2f m" % along)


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
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	await physics_frame
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _comes_down(hz)
		for roll in [[1, 0, 0.0, 14.0], [1, 0, 10.0, 24.0], [2, 1, 8.0, 14.0], [2, 1, -8.0, 30.0], [2, -1, 5.0, 20.0]]:
			await _steers_at_it(hz, roll[0], roll[1], roll[2], roll[3])
		# In at an angle, as one comes who turned late: it leaves the water right before the drum.
		await _steers_at_it(hz, 2, 1, 5.0, 14.0, -5.0)
	quit(t.verdict())
