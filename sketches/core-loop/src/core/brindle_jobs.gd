extends RefCounted

# Admiral Brindle after his fight: one small job in each world, and what he is doing in it right now.
# Rows say where he works. The mind knows no nodes: it hears when the ball comes by and names the move to play.

const ROWS := {
	"park_pit": {
		"job": "scales",
		# The hut stands ten metres right of the haul track, its plate in the track: the ball rolls over it toward +z.
		"at": Vector2(-36.0, -335.0),
		# Twenty degrees up the road from square: who rolls along it sees his face. tools/blender/weigh_hut.py turns plate and dial back.
		"looks_at": Vector2(-26.0, -338.64),
	},
	"park_islands": {
		"job": "desk",
		# Twelve metres beside the road where the ball lands from the first big jump: he has no body, and nobody lands on the
		# line exactly. The menders' corner is six metres behind him, and the rope spools roll on ahead, away from him.
		# He looks up the road to where the ball comes from.
		"at": Vector2(-12.0, -470.0),
		"looks_at": Vector2(0.0, -507.0),
	},
}

# held: what of the furniture he takes in his paw, {node: bone}. lamp: the one lantern he works by.
# work: nobody there. rise: he has seen you. hold: until you are past. greet: as you go by. after: once you are gone.
# Only at the scales: look: the plate felt you. book: he writes it down. awed: you are much heavier than last time.
const JOBS := {
	"desk": {
		# How far in front of him the middle of the desk stands: src/presentation/ticket_stand.gd.
		"ahead": 0.62,
		"lamp": {"energy": 2.2, "range_m": 5.0},
		"held": {"Stamp": "stamp"},
		"hooked": {"work": "desk_work", "rise": "desk_rise", "hold": "desk_offer", "greet": "desk_salute", "after": "desk_after_free"},
		"singed": {"work": "desk_work", "rise": "desk_bill", "hold": "desk_bill_hold", "greet": "", "after": "desk_after_bill"},
	},
	# He stands at his own desk in front of the weighing hut: src/presentation/weigh_hut.gd.
	"scales": {
		"lamp": {"energy": 1.1, "range_m": 2.6},
		"held": {"Counter": "counter", "Rider": "rider", "Pebble1": "pebble"},
		"hooked": {"work": "scale_work", "rise": "scale_rise", "hold": "scale_watch", "greet": "", "after": "scale_missed", "look": "scale_look", "book": "scale_write", "awed": "scale_impressed"},
		"singed": {"work": "scale_work", "rise": "scale_rise", "hold": "scale_watch", "greet": "", "after": "scale_missed", "look": "scale_look", "book": "scale_write", "awed": "scale_impressed"},
	},
}
# Something of his furniture did not load: he stands there with empty paws, watches the ball and salutes.
const BARE := {"work": "scale_watch", "rise": "scale_watch", "hold": "scale_watch", "greet": "desk_salute", "after": "scale_watch"}

const SEES_S := 2.3
const SEES_PAST_M := 40.0
const GREETS_S := 0.45
const NEAR_M := 13.0
const LEFT_M := 17.0
const LEFT_S := 0.35
# He looks at the arm, at you, at the arm: when his eyes are on you, in seconds after the plate felt you.
const EYES_ON_YOU := Vector2(0.85, 1.45)


static func row(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})


# What there is to remark on when the ball comes by, as rows of moment_rows.gd. What you did for him counts once a stage.
static func moments(first_time: bool) -> Array[String]:
	var out: Array[String] = ["quiet_long"]
	if first_time:
		out.push_front("gave_away")
	return out


class Mind:
	var moves: Dictionary
	var state := "work"
	var left := 0.0
	var _away := 0.0
	var _greeted := false
	var _lengths: Dictionary
	var _found := ""

	# lengths: seconds of every move that is played once.
	func _init(own_moves: Dictionary, lengths: Dictionary) -> void:
		moves = own_moves
		_lengths = lengths

	# seconds: until the ball is nearest, 0 when it is going away. past: metres it will miss him by. metres: how far it is now.
	# Returns the move that starts now, or "".
	func step(dt: float, seconds: float, past: float, metres: float) -> String:
		left = maxf(0.0, left - dt)
		var coming := seconds > 0.0 and seconds < SEES_S and past < SEES_PAST_M
		_away = 0.0 if metres < LEFT_M or coming else _away + dt
		match state:
			"work":
				if coming or metres < NEAR_M:
					return _start("rise")
			"rise":
				if left <= 0.0:
					return _start("hold")
			"hold":
				if seconds > GREETS_S:
					_greeted = false
				elif not _greeted and String(moves.greet) != "" and metres < SEES_PAST_M:
					_greeted = true
					return _start("greet")
				if _away >= LEFT_S:
					return _start("after")
			"greet":
				if left <= 0.0:
					return _start("after" if _away >= LEFT_S else "hold")
			"look":
				if left <= 0.0:
					return _start("awed" if _found == "much_heavier" else "book")
			"after", "book", "awed":
				# He lets nothing come between him and his book.
				if state == "after" and (coming or metres < NEAR_M):
					return _start("rise")
				if left <= 0.0:
					return _start("work")
		return ""

	# The plate felt the ball. found: what brindle_scales.gd says about it. Returns the move that starts now.
	func weighed(found: String) -> String:
		_found = found
		return _start("look")

	# How much his head follows the ball, 0 to 1.
	func attention() -> float:
		match state:
			"rise", "hold", "greet":
				return 1.0
			"look":
				var since := float(_lengths.get(moves.look, 0.0)) - left
				return 1.0 if since > EYES_ON_YOU.x and since < EYES_ON_YOU.y else 0.0
			"after":
				return clampf(1.0 - (float(_lengths.get(moves.after, 1.0)) - left - 0.4) / 0.4, 0.0, 1.0)
		return 0.0

	func _start(next: String) -> String:
		state = next
		if next == "rise":
			_greeted = false
		var move := String(moves[next])
		left = float(_lengths.get(move, 0.0))
		return move
