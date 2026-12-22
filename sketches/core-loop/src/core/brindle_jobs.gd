extends RefCounted

# Admiral Brindle after his fight: one small job in each world, and what he is doing in it right now.
# Rows say where he works. The mind knows no nodes: it hears when the ball comes by and names the move to play.

const ROWS := {
	"park_islands": {
		"job": "desk",
		# Ten metres left of the tram's cable, looking up the deck to the lip the ball comes over two seconds earlier.
		"at": Vector2(-10.0, -412.0),
		"looks_at": Vector2(-1.0, -440.0),
	},
}

# work: nobody there. rise: he has seen you. hold: until you are past. greet: as you go by. after: once you are gone.
const JOBS := {
	"desk": {
		"furniture": "res://assets/models/camp/story/ticket_desk.glb",
		# How far in front of him the middle of it stands, and what of it he takes in his paw: {node: bone}.
		"ahead": 0.62,
		"held": {"Stamp": "stamp"},
		"hooked": {"work": "desk_work", "rise": "desk_rise", "hold": "desk_offer", "greet": "desk_salute", "after": "desk_after_free"},
		"singed": {"work": "desk_work", "rise": "desk_bill", "hold": "desk_bill_hold", "greet": "", "after": "desk_after_bill"},
	},
}

const SEES_S := 2.3
const SEES_PAST_M := 40.0
const GREETS_S := 0.45
const NEAR_M := 13.0
const LEFT_M := 17.0
const LEFT_S := 0.35


static func row(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})


class Mind:
	var moves: Dictionary
	var state := "work"
	var left := 0.0
	var _away := 0.0
	var _greeted := false
	var _lengths: Dictionary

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
			"after":
				if coming or metres < NEAR_M:
					return _start("rise")
				if left <= 0.0:
					return _start("work")
		return ""

	# How much his head follows the ball, 0 to 1.
	func attention() -> float:
		match state:
			"rise", "hold", "greet":
				return 1.0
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
