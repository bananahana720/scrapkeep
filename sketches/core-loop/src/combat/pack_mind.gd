extends RefCounted
# Whose turn it is in a pack. One warns, the others wait until its blow is over or the ball
# has clearly left its mark. The next is whoever stands best for where the ball is going, from
# another side than the last blow. A pack a fast ball runs at picks its opener beforehand,
# because the longest arm would otherwise always be first.
# A ball that gets out of a mark in time has answered this pack: it rolls by before anybody starts again.
# A fast ball that keeps out of everybody's way gets one of them sent to where it is going.
# AttackBudget and LandingBook still decide whether anybody may strike at all.
#
# A unit that takes turns has strike_point(), strikes_in(), ready_to_strike(soon), telegraph() and attack_range.

const BallSense := preload("res://src/combat/ball_sense.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")

# How long a bid stands before it can win, so that the others can bid too.
const DECIDE_S := 0.05
# How long the ball has to be out of a mark before the next one starts.
const LEFT_S := 0.2
# The stretch round the strike in which the ball must be in the mark to count as still in it.
const ROUND_STRIKE := [-0.1, 0.1, 0.3]
# A pack that has not struck for this long meets the ball anew and picks an opener.
const ANEW_S := 3.0
const OPENER_S := 2.5
# Whoever has rested by then may open too: a pack that arrives together is ready together.
const SOON_S := 0.3
const FAST_MPS := 11.0
# Whoever stops a blow gets this long before the next one starts, and sees the others jolt.
const FELT_S := 0.4
const FELT_REACH := 16.0
const LUCK := 0.3
const AGAIN := 1.5
# Whoever stands this near to the ball's line blocks neither side of it more than the other.
const AHEAD_M := 0.5
# This far from where it was going to be when the blow falls, the ball has steered, braked or boosted out of it.
const ANSWER_M := 2.5
const LET_BY_S := 3.0
# Whoever is sent to cut the corner keeps at it this long, and the pack looks this often whether to send one.
const CUT_S := 4.0
const LOOK_S := 0.1
# How far ahead on the ball's way the pack looks for the one that stands best.
const CUT_AHEAD_S := 1.5

# A test may leave everybody trotting behind.
static var sends_one := true
static var _packs := {}
static var _rng := RandomNumberGenerator.new()
# Who of a pack opens at its first meeting with the ball: one further on with every try at the stage.
static var _turn := 0


static func reset_for_tests() -> void:
	sends_one = true
	_packs = {}
	_rng = RandomNumberGenerator.new()
	_turn = 0


static func forget_all() -> void:
	_packs = {}


# Another try at a stage gets another opener. Drawing lots could give the same one five times running.
static func begin_stage(run_seed: int, stage: int, retries := 0) -> void:
	_packs = {}
	_rng.seed = hash([run_seed, stage, retries, "pack_mind"])
	_turn = hash([run_seed, stage, "opener"]) + retries


# Whether this one may start its blow now. Asking is bidding: ask every step while it wants to.
static func may(unit: Node3D, pack: int, target) -> bool:
	if pack < 0 or not unit.has_method("strike_point"):
		return true
	var mind := _mind(pack)
	var id := unit.get_instance_id()
	_see_answer(mind, target)
	if LandingBook.now() < float(mind.free_from) or _lets_by(mind, unit, pack, target) or _taken(mind, unit, target):
		mind.bids.erase(id)
		return false
	if not _is_opener(mind, unit, pack, target):
		mind.bids.erase(id)
		return false
	var now := LandingBook.now()
	var stale := LandingBook.ticks(DECIDE_S)
	var bid: Dictionary = mind.bids.get(id, {})
	if bid.is_empty() or now - float(bid.at) > stale:
		bid = {"since": now, "luck": _rng.randf() * LUCK}
		mind.bids[id] = bid
	bid.at = now
	bid.score = _score(mind, unit, target) + float(bid.luck)
	if now - float(bid.since) < stale:
		return false
	for other in mind.bids:
		var rival: Dictionary = mind.bids[other]
		if other != id and now - float(rival.at) <= stale and float(rival.score) > float(bid.score):
			return false
	return true


# It has started: the turn is its own until ended().
static func took(unit: Node3D, pack: int, target, lead: float) -> void:
	if pack < 0 or not unit.has_method("strike_point"):
		return
	var mind := _mind(pack)
	mind.holder = unit.get_instance_id()
	mind.last = mind.holder
	mind.left_since = INF
	_aim(mind, target, lead)
	mind.opener = 0
	mind.meets_from = LandingBook.now() + LandingBook.ticks(ANEW_S)
	mind.yaw = _yaw(target, unit)
	mind.bids.clear()


# One that gathered itself first picks its aim again as its mark appears.
static func aimed(unit: Node3D, pack: int, target, lead: float) -> void:
	if _packs.has(pack) and _packs[pack].holder == unit.get_instance_id():
		_aim(_packs[pack], target, lead)


# Its blow falls now. Whether the ball got out of its way shows at this moment, not later.
static func struck(unit: Node3D, pack: int, target) -> void:
	if not _packs.has(pack) or _packs[pack].holder != unit.get_instance_id():
		return
	_see_answer(_packs[pack], target)
	_packs[pack].there = Vector3.INF


static func ended(unit: Node3D, pack: int) -> void:
	if not _packs.has(pack):
		return
	var mind: Dictionary = _packs[pack]
	if mind.holder != unit.get_instance_id():
		return
	var now := LandingBook.now()
	mind.holder = 0
	mind.cut_until = 0.0
	mind.there = Vector3.INF
	mind.meets_from = now + LandingBook.ticks(ANEW_S)
	if now < float(mind.lands) and (unit.is_dead() or unit.is_knocked()):
		stopped(unit, pack)


# The ball has stopped a blow before it fell: nobody starts another until that has been felt.
static func stopped(unit: Node3D, pack: int) -> void:
	var mind := _mind(pack)
	var now := LandingBook.now()
	if now < float(mind.free_from):
		return
	mind.free_from = now + LandingBook.ticks(FELT_S)
	for other in unit.get_tree().get_nodes_in_group("enemy"):
		if other == unit or int(other.get_meta("pack_seq", -1)) != pack or other.is_dead() or other.winding_up():
			continue
		var off: Vector3 = other.global_position - unit.global_position
		if off.length() < FELT_REACH:
			other.react("stagger", off, false, false)


# The side a ball turns to when it gets out of this pack's way: 1 is along `right`, -1 against it. It is
# away from whoever strikes, or from the nearest one that could. Straight ahead, `unit`'s own side.
static func way_out(unit: Node3D, pack: int, ball: Vector3, right: Vector3) -> float:
	var striker = instance_from_id(holder(pack)) if holder(pack) != 0 else null
	if not is_instance_valid(striker) or striker == unit or striker.is_dead():
		striker = null
		for other in unit.get_tree().get_nodes_in_group("enemy"):
			if other == unit or int(other.get_meta("pack_seq", -1)) != pack or other.is_dead() or not other.has_method("strike_point"):
				continue
			if striker == null or other.global_position.distance_squared_to(ball) < striker.global_position.distance_squared_to(ball):
				striker = other
	var off := right.dot(striker.global_position - ball) if striker != null else 0.0
	if absf(off) < AHEAD_M:
		return 1.0 if right.dot(unit.global_position - ball) >= 0.0 else -1.0
	return -signf(off)


# Whether this one is sent to where a fast ball is going, because the ball comes by nobody on its own.
static func cuts_corner(unit: Node3D, pack: int, target) -> bool:
	if pack < 0 or not sends_one or LandingBook.slow() or target.planar_velocity().length() < FAST_MPS:
		return false
	var mind := _mind(pack)
	var now := LandingBook.now()
	var sent = instance_from_id(mind.cutter) if mind.cutter != 0 else null
	if not is_instance_valid(sent) or sent.is_dead():
		mind.cut_until = 0.0
	if now >= float(mind.cut_until) and now >= float(mind.look_at):
		mind.look_at = now + LandingBook.ticks(LOOK_S)
		var pick := _pick_cutter(mind, unit, pack, target)
		if pick != 0:
			mind.cutter = pick
			mind.cut_until = now + LandingBook.ticks(CUT_S)
	return now < float(mind.cut_until) and mind.cutter == unit.get_instance_id()


static func _pick_cutter(mind: Dictionary, unit: Node3D, pack: int, target) -> int:
	var there: Vector3 = BallSense.PackPressure.predict(target, CUT_AHEAD_S)
	var best := 0
	var nearest := INF
	for other in unit.get_tree().get_nodes_in_group("enemy"):
		if int(other.get_meta("pack_seq", -1)) != pack or other.is_dead() or not other.has_method("strike_point"):
			continue
		var ball := BallSense.of(target, other.global_position, other.radius)
		if ball.coming() and ball.gap < float(other.attack_range):
			return 0
		var far: float = other.global_position.distance_squared_to(there)
		# Not the same one twice while another can.
		if other.get_instance_id() == int(mind.cutter):
			far += 1.0e6
		if other.has_method("cuts_corners") and other.ready_to_strike(SOON_S) and far < nearest:
			nearest = far
			best = other.get_instance_id()
	return best


static func holder(pack: int) -> int:
	return int(_packs[pack].holder) if _packs.has(pack) else 0


static func _mind(pack: int) -> Dictionary:
	if not _packs.has(pack):
		_packs[pack] = {"holder": 0, "last": 0, "left_since": INF, "yaw": INF, "opener": 0, "opener_until": 0.0,
			"first": 0, "meets_from": 0.0, "free_from": 0.0, "lands": 0.0, "there": Vector3.INF, "let_by": 0.0, "bids": {},
			"cutter": 0, "cut_until": 0.0, "look_at": 0.0}
	return _packs[pack]


static func _aim(mind: Dictionary, target, lead: float) -> void:
	mind.lands = LandingBook.now() + LandingBook.ticks(lead)
	mind.there = BallSense.PackPressure.predict(target, lead)


static func _see_answer(mind: Dictionary, target) -> void:
	if not mind.there.is_finite() or LandingBook.slow():
		return
	var striker = instance_from_id(mind.holder) if mind.holder != 0 else null
	if not is_instance_valid(striker) or striker.telegraph() == null:
		return
	var now := LandingBook.now()
	var will_be: Vector3 = BallSense.PackPressure.predict(target, LandingBook.seconds(maxf(0.0, float(mind.lands) - now)))
	if Vector2(will_be.x - mind.there.x, will_be.z - mind.there.z).length() > ANSWER_M:
		mind.let_by = now + LandingBook.ticks(LET_BY_S)


# The ball has answered this pack and is not past all of it yet.
static func _lets_by(mind: Dictionary, unit: Node3D, pack: int, target) -> bool:
	if LandingBook.now() >= float(mind.let_by) or LandingBook.slow():
		return false
	for other in unit.get_tree().get_nodes_in_group("enemy"):
		if int(other.get_meta("pack_seq", -1)) == pack and not other.is_dead() and BallSense.of(target, other.global_position, other.radius).coming():
			return true
	mind.let_by = 0.0
	return false


# Somebody else's blow is under way and the ball still has to answer it, or the new one would cross it.
static func _taken(mind: Dictionary, unit: Node3D, target) -> bool:
	var other = instance_from_id(mind.holder) if mind.holder != 0 else null
	if other == null or other == unit or not is_instance_valid(other) or other.is_dead():
		return false
	var mark: Node3D = other.telegraph()
	if mark == null:
		return true
	var now := LandingBook.now()
	if _still_in(mark, other.strikes_in(), target):
		mind.left_since = INF
		return true
	mind.left_since = minf(mind.left_since, now)
	return now - float(mind.left_since) < LandingBook.ticks(LEFT_S) or _crosses(mark, unit)


static func _still_in(mark: Node3D, left: float, target) -> bool:
	var ball: Vector3 = target.ball_position()
	for about in ROUND_STRIKE:
		var at: Vector3 = BallSense.PackPressure.predict(target, maxf(0.0, left + about))
		if mark.contains(Vector3(at.x, ball.y, at.z)):
			return true
	return false


static func _crosses(mark: Node3D, unit: Node3D) -> bool:
	var to: Vector3 = unit.strike_point()
	for i in 7:
		if mark.contains(unit.global_position.lerp(to, i / 6.0)):
			return true
	return false


static func _is_opener(mind: Dictionary, unit: Node3D, pack: int, target) -> bool:
	var now := LandingBook.now()
	if now < float(mind.meets_from) or LandingBook.slow() or target.planar_velocity().length() < FAST_MPS:
		mind.opener = 0
		return true
	if mind.opener == 0:
		mind.opener = _pick_opener(mind, unit, pack, target)
		mind.first = mind.opener
		mind.opener_until = now + LandingBook.ticks(OPENER_S)
	if mind.opener == unit.get_instance_id():
		return true
	var chosen = instance_from_id(mind.opener) if mind.opener != 0 else null
	if chosen == null or not is_instance_valid(chosen) or chosen.is_dead() or not _can_open(chosen, target) or now > float(mind.opener_until):
		mind.opener = 0
		mind.meets_from = now + LandingBook.ticks(ANEW_S)
		return true
	return false


static func _pick_opener(mind: Dictionary, unit: Node3D, pack: int, target) -> int:
	var able: Array[int] = []
	for other in unit.get_tree().get_nodes_in_group("enemy"):
		if int(other.get_meta("pack_seq", -1)) == pack and other.has_method("strike_point") and not other.is_dead() and _can_open(other, target):
			able.append(other.get_instance_id())
	if able.is_empty():
		return 0
	if mind.first == 0:
		return able[posmod(_turn + pack, able.size())]
	if able.size() > 1:
		able.erase(mind.first)
	return able[_rng.randi_range(0, able.size() - 1)]


# The ball is on its way past, and near enough to be reached when it is.
static func _can_open(unit: Node3D, target) -> bool:
	# One that has just found the ball hidden would only keep the others waiting (AttackBudget.blind).
	if not unit.ready_to_strike(SOON_S) or Engine.get_physics_frames() < int(unit.get_meta("attack_budget_blind_until", 0)):
		return false
	var ball := BallSense.of(target, unit.global_position, unit.radius)
	return ball.coming() and ball.gap < float(unit.attack_range)


static func _score(mind: Dictionary, unit: Node3D, target) -> float:
	var off: Vector3 = unit.strike_point() - unit.global_position
	var score := 1.0 - clampf(Vector2(off.x, off.z).length() / float(unit.attack_range), 0.0, 1.0)
	if mind.yaw != INF:
		score += absf(angle_difference(mind.yaw, _yaw(target, unit))) / PI
	if mind.last == unit.get_instance_id():
		score -= AGAIN
	return score


static func _yaw(target, unit: Node3D) -> float:
	var off: Vector3 = unit.global_position - target.ball_position()
	return atan2(off.x, off.z)
