extends RefCounted

# Lets a new park be drawn under a cover without a long still picture. Three things would make one: the driver has to
# make everything that stands, the first real picture gives it a second long list, and enemies that come out in a picture
# are drawn in the same one. So the game moves in the dark for a picture (`moves`), then the driver makes what is new
# beside the cover, then the park is shown for a single picture (`shows`) and is dark until the driver has nothing left.

const WorkerLine := preload("res://src/core/worker_line.gd")
const LOOKS := 4

enum { MOVE, ASK, MADE, SHOWN, REST }

var shows := false
var moves := false
var _step := ASK
var _looked := 0
var _line := WorkerLine.new()


# Changes with everything that gets done.
func how_far() -> int:
	return _looked * REST + _step


# Ask once a picture. `first_draws` is the node of that name, `rooms` says that a room with a light of its own stands.
func enough(first_draws: Node, rooms: bool) -> bool:
	match _step:
		MOVE:
			moves = true
			_step = ASK
		ASK:
			moves = false
			first_draws.mark(rooms)
			_step = MADE
		MADE:
			if first_draws.settled():
				shows = true
				_step = SHOWN
		SHOWN:
			shows = false
			_line.ask_again()
			_step = REST
		REST:
			if _line.answers():
				_looked += 1
				_step = MOVE
	return _looked >= LOOKS
