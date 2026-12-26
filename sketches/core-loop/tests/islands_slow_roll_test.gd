extends "res://tests/highdraft_crossing_test.gd"
# smoke: solo fixed-fps=60 timeout=600s

# Whoever rolls slowly over the Islands and never touches Space falls at every gap. The net carries such a ball from deck to
# deck and then on to the bowl. It does not send it round the side islands first.
# The rolls start in a park just entered, at 60, 90 and 120 Hz.

const SPEEDS := [12.0, 14.5]
const CLOCKS := [60, 90, 120]
const LONGEST_S := 56.0
const MOST_FALLS := 4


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
	Engine.physics_ticks_per_second = hz
	game.free()
	quit(t.verdict())
