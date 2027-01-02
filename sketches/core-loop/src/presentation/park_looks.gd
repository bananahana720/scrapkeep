extends RefCounted

# Lets a new park be drawn under a cover without a long still picture. Three things would make one: the driver has to
# make everything that stands, the first real picture gives it a second long list, and enemies that come out in a picture
# are drawn in the same one. So the game moves in the dark for a picture or two (`moves`), then the driver makes what is new
# beside the cover, then the park is shown for a single picture (`shows`) and is dark until the driver has nothing left.

const SimClock := preload("res://src/core/sim_clock.gd")
const WorkerLine := preload("res://src/core/worker_line.gd")
const LOOKS := 4

enum { MOVE, ASK, MADE, SHOWN, REST }

var shows := false
var moves := false
# A look that took no longer than this found a driver that knows the park already: then no other look is needed.
# 0, as long as nobody calls at_known_park: all of them.
var _quick_ms := 0
var _began := 0
var _step := ASK
var _looked := 0
var _ticks := -1
var _line := WorkerLine.new()


# For a park that stands and that the driver knows from the one before it. The game moves first: whatever its first step
# puts up would else come in plain sight, because one quick look is all that such a park gets.
func at_known_park(ms: int) -> void:
	_quick_ms = ms
	_step = MOVE


# Changes with everything that gets done.
func how_far() -> int:
	return _looked * REST + _step


# Ask once a picture. `first_draws` is the node of that name.
func enough(first_draws: Node) -> bool:
	match _step:
		MOVE:
			# A quick picture may come and go without a step of the game in it.
			if not moves:
				moves = true
				_ticks = Engine.get_physics_frames()
			elif Engine.get_physics_frames() > _ticks:
				_step = ASK
		ASK:
			moves = false
			_began = SimClock.display_msec()
			first_draws.mark()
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
				_looked = LOOKS if SimClock.display_msec() - _began <= _quick_ms else _looked + 1
				_step = MOVE
	return _looked >= LOOKS
