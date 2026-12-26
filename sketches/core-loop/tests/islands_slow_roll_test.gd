extends "res://tests/highdraft_crossing_test.gd"
# smoke: solo fixed-fps=60 timeout=600s

# Whoever rolls slowly over the Islands and never touches Space falls at every gap. The net carries such a ball from deck to
# deck and then on to the bowl. It does not send it round the side islands first. Whoever rolls about on the middle deck before
# the last gap looks for something, and is not carried past the side islands.
# The rolls start in a park just entered, at 60, 90 and 120 Hz.

const SPEEDS := [12.0, 14.5]
const CLOCKS := [60, 90, 120]
const LONGEST_S := 56.0
const MOST_FALLS := 4
const MIDDLE := [Vector2(-35, -45), Vector2(-35, 15), Vector2(5, 15), Vector2(5, -45)]
const ROAMS_S := 12.0
const LAST_GAP_Z := 135.0
const BOWL_Z := 250.0


func _init() -> void:
	t = T.new("islands_slow_roll_test")


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	var hz := Engine.physics_ticks_per_second
	for clock: int in CLOCKS:
		Engine.physics_ticks_per_second = clock
		for speed: float in SPEEDS:
			await _enter(5)
			var rolled := await _road(speed, false)
			var fits: bool = rolled.decks == DECKS.size() and rolled.seconds <= LONGEST_S and rolled.nets <= MOST_FALLS
			t.check("%d Hz, %.1f m/s: a slow ball that never jumps reaches the bowl in time" % [clock, speed], fits, str(rolled))
		await _enter(5)
		var back := await _explores()
		t.check("%d Hz: who rolled about on the middle deck is not carried past the side islands" % clock, back.z < BOWL_Z and back.y > 0.0, str(back))
	Engine.physics_ticks_per_second = hz
	game.free()
	quit(t.verdict())


# The same roll, but with a while of rolling about on the middle deck. Where the net sets the ball down after the last gap.
func _explores() -> Vector3:
	var player = game.player
	player.reset_to(Vector3(0, game.ctx.terrain.floor_height(0, -730) + 1.1, -730), Vector3.BACK * SPEEDS[0])
	var next := 0
	var roamed := 0.0
	var fell := false
	for i in int(120.0 * Engine.physics_ticks_per_second):
		var p: Vector3 = player.shown_position()
		while next < WAY.size() - 1 and p.z > WAY[next].y - 12.0:
			next += 1
		var to: Vector2 = WAY[next] - Vector2(p.x, p.z)
		if player.state.grounded and p.distance_to(Vector3(DECKS[2].x, p.y, DECKS[2].y)) < 2.0 * ON_DECK_M:
			roamed += 1.0 / Engine.physics_ticks_per_second
		if roamed > 0.0 and roamed < ROAMS_S:
			to = MIDDLE[int(roamed / ROAMS_S * MIDDLE.size() * 2.0) % MIDDLE.size()] - Vector2(p.x, p.z)
		game.camera.snap(Vector3(to.x, 0, to.y).normalized())
		source.hold = {"move": Vector2(0, 1)}
		player.grant_immunity(1.0)
		await physics_frame
		fell = fell or p.z > LAST_GAP_Z and p.y < game.ctx.terrain.map().air()["net_y"]
		if player.state.grounded and (fell or p.z > BOWL_Z):
			source.hold = {}
			return p.round()
	source.hold = {}
	return Vector3.ZERO
