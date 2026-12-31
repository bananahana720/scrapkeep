# smoke: timeout=60s
extends SceneTree

# A new park is only shown in single pictures under the cover, each after the driver has made what is new, and never in a
# picture in which the game moves. --plant-eager shows it before the driver is done.

const ParkLooks := preload("res://src/presentation/park_looks.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const LONGEST_MS := 40000
const T := preload("res://tests/support/t.gd")

var t := T.new("park_looks_test")


# Stands in for the node that has the driver make everything: done three pictures after it was asked.
class Maker extends Node:
	var asked := 0
	var left := 0
	var eager := false

	func mark(_rooms := false) -> void:
		asked += 1
		left = 0 if eager else 3

	func settled() -> bool:
		left -= 1
		return left <= 0 or eager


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
		ended = looks.enough(maker, false)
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
		while SimClock.display_msec() < until and not quick.enough(maker, false):
			seen += int(quick.shows)
			await process_frame
		var _ok := t.eq("a look within %d ms: so many are taken" % row_ms[0], seen, row_ms[1])
	maker.free()
	quit(t.verdict())
