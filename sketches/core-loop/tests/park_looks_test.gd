# smoke: timeout=60s
extends SceneTree

# A new park is only shown in single pictures under the cover, each after the driver has made what is new, and never in a
# picture in which the game moves. --plant-eager shows it before the driver is done. A park that the driver knows gets
# one look, and the game has made a real step in the dark before it.

const ParkLooks := preload("res://src/presentation/park_looks.gd")
const Game := preload("res://src/game.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const LONGEST_MS := 40000
const T := preload("res://tests/support/t.gd")

var t := T.new("park_looks_test")


# Stands in for the node that has the driver make everything: done three pictures after it was asked.
class Maker extends Node:
	var asked := 0
	var left := 0
	var eager := false

	func mark() -> void:
		asked += 1
		left = 0 if eager else 3

	func settled() -> bool:
		left -= 1
		return left <= 0 or eager


	func holds_workers() -> bool:
		return false


# Stands in for everything in the park: it makes a step only while the tree is not paused.
class Stepper extends Node:
	var steps := 0

	func _physics_process(_delta: float) -> void:
		steps += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var maker := Maker.new()
	maker.eager = "--plant-eager" in OS.get_cmdline_user_args()
	root.add_child(maker)
	var looks := ParkLooks.new()
	var shown := 0
	var row := 0
	var longest := 0
	var moved := 0
	var both := 0
	var early := 0
	var asked_at_look := []
	var since := 0
	var ended := false
	# It waits for worker threads in between, on a busy computer for many pictures.
	var until := SimClock.display_msec() + LONGEST_MS
	while SimClock.display_msec() < until:
		ended = looks.enough(maker)
		if ended:
			break
		since += 1
		if looks.moves:
			moved += 1
			since = 0
		if looks.moves and looks.shows:
			both += 1
		row = row + 1 if looks.shows else 0
		longest = maxi(longest, row)
		if looks.shows:
			shown += 1
			asked_at_look.append(maker.asked)
			if since < 3:
				early += 1
		await process_frame
	t.check("it comes to an end", ended)
	t.eq("the park is shown so many times", shown, ParkLooks.LOOKS)
	t.eq("for one picture each", longest, 1)
	t.eq("the driver was asked anew before each", asked_at_look, range(1, ParkLooks.LOOKS + 1))
	t.eq("and was done", early, 0)
	t.check("the game moved in between", moved >= ParkLooks.LOOKS - 1)
	t.eq("never while the park was shown", both, 0)
	t.check("in the end nothing is let through any more", not looks.shows and not looks.moves)
	maker.eager = true
	for row_ms: Array in [[LONGEST_MS, 1], [0, ParkLooks.LOOKS]]:
		var quick := ParkLooks.new()
		quick.quick_ms = row_ms[0]
		var seen := 0
		until = SimClock.display_msec() + LONGEST_MS
		while SimClock.display_msec() < until and not quick.enough(maker):
			seen += int(quick.shows)
			await process_frame
		var _ok := t.eq("a look within %d ms: so many are taken" % row_ms[0], seen, row_ms[1])
	await _moves_first(maker)
	_game_asks_for_it(maker)
	maker.free()
	quit(t.verdict())


func _moves_first(maker: Maker) -> void:
	const PICTURES := 50
	var stepper := Stepper.new()
	root.add_child(stepper)
	paused = true
	await process_frame
	stepper.steps = 0
	maker.asked = 0
	var known := ParkLooks.new()
	known.at_known_park(LONGEST_MS)
	# No step of the game fits in between these, as with pictures that come much faster than steps.
	var ended := false
	for i in PICTURES:
		ended = known.enough(maker) or ended
	var _ok := t.check("known park: it waits in the dark for a step, however many pictures pass",
			known.moves and not known.shows and not ended and maker.asked == 0,
			"moves %s, driver asked %d times" % [known.moves, maker.asked])
	known = ParkLooks.new()
	known.at_known_park(LONGEST_MS)
	ended = false
	var seen := 0
	var steps_before := -1
	var until := SimClock.display_msec() + LONGEST_MS
	while not ended and SimClock.display_msec() < until:
		paused = not known.moves
		await process_frame
		ended = known.enough(maker)
		if known.shows:
			seen += 1
			if steps_before < 0:
				steps_before = stepper.steps
	paused = false
	_ok = t.check("known park: the game made a step before the first look", steps_before >= 1, "%d steps" % steps_before)
	_ok = t.eq("known park: one look is all", seen, 1)
	_ok = t.check("known park: it comes to an end", ended)
	stepper.free()


# The game's own step of a crossing, on a game that stands in no tree. One picture tells which comes first.
func _game_asks_for_it(maker: Maker) -> void:
	const FRAME_USEC := 12000
	for row: Array in [["a crossing lets the game move first", 400, true], ["a Continue has the driver asked first", 0, false]]:
		var game := Game.new()
		game.first_draws = maker
		game._going_on = true
		game._park_covered = true
		maker.asked = 0
		var ended: bool = game._step_going_on(FRAME_USEC, row[1])
		var moves: bool = not game.pause_wanted()
		var _ok := t.check("game.gd: %s" % row[0], not ended and moves == row[2] and (maker.asked == 0) == row[2],
				"time runs %s, driver asked %d times" % [moves, maker.asked])
		game.first_draws = null
		game.free()
