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
	"park_kilns": {
		"job": "coal",
		# So far behind the first fire that the ball has him in plain sight for two seconds at 20 m/s. Both roads bend away
		# from this side: the salt road has left before him, the glass road turns right after him, and nobody cuts a bend here.
		"at": Vector2(-15.5, -411.0),
		"walks_to": Vector2(-15.5, -406.0),
		"looks_at": Vector2(0.0, -446.0),
	},
}

# held: what of the furniture he takes in his paw, {node: bone}. lamp: the one lantern he works by.
# work: nobody there. rise: he has seen you. hold: until you are past. greet: as you go by. after: once you are gone.
# Only at the scales: look: the plate felt you. book: he writes it down. awed: you are much heavier than last time.
# shield: a fight comes near and he covers his work. guard: he goes on writing under it. ease: it is over.
# Only with the bucket, where he goes to and fro between the row's "at" and "walks_to": free_paws: he has nothing to sell.
# back_s: so long after you left his paws are still free, and he goes on waving when you come back.
# sees_s: he notices you so long before you are there, SEES_S without it. A bucket takes its time to put down.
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
		"held": {"Counter": "counter", "Rider": "rider", "Pebble1": "pebble", "Ink": "ink"},
		"hooked": {"work": "scale_work", "rise": "scale_rise", "hold": "scale_watch", "greet": "", "after": "scale_missed", "look": "scale_look", "book": "scale_write", "awed": "scale_impressed", "shield": "scale_shield", "guard": "scale_guard", "ease": "scale_ease"},
		"singed": {"work": "scale_work", "rise": "scale_rise", "hold": "scale_watch", "greet": "", "after": "scale_missed", "look": "scale_look", "book": "scale_write", "awed": "scale_impressed", "shield": "scale_shield", "guard": "scale_guard", "ease": "scale_ease"},
	},
	# He carries one bucket of coal, warm at last, and puts it down to wave: src/presentation/coal_bucket.gd.
	"coal": {
		"free_paws": true,
		"lamp": {"energy": 1.4, "range_m": 3.0},
		"held": {"Bucket": "bucket"},
		"hooked": {"work": "coal_walk", "rise": "coal_down", "hold": "coal_wave", "greet": "", "after": "coal_up", "back_s": 1.3, "sees_s": 3.6},
		"singed": {"work": "coal_walk", "rise": "coal_down", "hold": "coal_wave", "greet": "", "after": "coal_up", "back_s": 1.3, "sees_s": 3.6},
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
# While he covers his book: when he peers at the fight, in seconds of the move he goes on with.
const PEERS := Vector2(2.2, 3.0)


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
	var sees_s := SEES_S
	var _away := 0.0
	var _greeted := false
	var _lengths: Dictionary
	var _found := ""
	var _guarding := 0.0

	# lengths: seconds of every move that is played once.
	func _init(own_moves: Dictionary, lengths: Dictionary) -> void:
		moves = own_moves
		sees_s = float(own_moves.get("sees_s", SEES_S))
		_lengths = lengths

	# seconds: until the ball is nearest, 0 when it is going away. past: metres it will miss him by. metres: how far it is now.
	# fight: somebody is fighting right beside him. His book comes first then, and the ball may roll by.
	# Returns the move that starts now, or "".
	func step(dt: float, seconds: float, past: float, metres: float, fight := false) -> String:
		left = maxf(0.0, left - dt)
		_guarding += dt
		var coming := seconds > 0.0 and seconds < sees_s and past < SEES_PAST_M
		_away = 0.0 if metres < LEFT_M or coming else _away + dt
		if fight and moves.has("shield") and state in ["work", "rise", "hold", "after", "ease"]:
			return _start("shield")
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
			"shield":
				if left <= 0.0:
					_guarding = 0.0
					return _start("guard")
			"guard":
				if not fight:
					return _start("ease")
			"ease":
				if left <= 0.0:
					return _start("work")
			"look":
				if left <= 0.0:
					return _start("awed" if _found == "much_heavier" else "book")
			"after", "book", "awed":
				# He lets nothing come between him and his book.
				if state == "after" and (coming or metres < NEAR_M):
					if not moves.has("back_s"):
						return _start("rise")
					if float(_lengths.get(moves.after, 0.0)) - left < float(moves.back_s):
						return _start("hold")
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
			"guard":
				var into := fmod(_guarding, float(_lengths.get(moves.guard, INF)))
				return 1.0 if into > PEERS.x and into < PEERS.y else 0.0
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


# Whether there is a fight beside him: it begins when somebody hostile is near, and is over when all of them have been away a while.
class Fight:
	const NEAR := 20.0
	const FAR := 27.0
	const OVER_S := 2.0

	var on := false
	var _quiet := 0.0

	# metres: to the nearest of them, INF without any.
	func step(dt: float, metres: float) -> bool:
		_quiet = 0.0 if metres < (FAR if on else NEAR) else _quiet + dt
		on = _quiet < OVER_S if on else _quiet <= 0.0
		return on


# His way with the bucket, to and fro between two places. He turns on the spot, and only while he has the bucket in his paws:
# on the ground it would go round with him.
class Walk:
	const MPS := 0.5  # as fast as his feet go in coal_walk: tools/blender/pilots/brindle_moves.py
	const TURN := 2.6  # radians a second at the end of his way
	const WHIRL := 7.5  # and when somebody comes: half round before he bends down
	const STEPS_OFF := 0.35  # he sets off once he looks this nearly along his way

	var at: Vector2
	var yaw: float
	var _ends: Array[Vector2]
	var _to := 1
	var _greets: float

	func _init(from: Vector2, to: Vector2, looks_at: Vector2) -> void:
		_ends = [from, to]
		at = from
		yaw = toward(to - from)
		_greets = toward(looks_at - from)

	static func toward(way: Vector2) -> float:
		return atan2(-way.x, -way.y)

	func step(dt: float, state: String) -> void:
		if state == "rise":
			yaw = rotate_toward(yaw, _greets, WHIRL * dt)
		elif state == "work":
			var along := toward(_ends[_to] - _ends[1 - _to])
			yaw = rotate_toward(yaw, along, TURN * dt)
			if absf(angle_difference(yaw, along)) < STEPS_OFF:
				at = at.move_toward(_ends[_to], MPS * dt)
				if at.is_equal_approx(_ends[_to]):
					_to = 1 - _to
