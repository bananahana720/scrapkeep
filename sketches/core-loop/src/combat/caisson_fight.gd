extends RefCounted

const Enemy := preload("res://src/combat/enemy.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const Cage := preload("res://src/combat/caisson_cage.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Objectives := preload("res://src/core/objectives.gd")

const BANK_BEYOND := 14.0
const LAST_GUARDS := 2
# The longest a ball needs from anywhere on the bowl floor to a lit mouth, however it is turned.
# An attack that only a tube answers may give no less notice than this.
const TO_MOUTH_S := 6.0
# Radius and depth of the bowl the fight was first drawn in, for a caller that asks for that one
# by name. The fight itself only ever takes the layout's `caisson_pit` row.
const DISH := Vector2(40.0, 20.0)
const KNOCK_REACH := 9.5
const ANSWER := 0.65
const ECHO := 0.36
# The blow is heard on its way to the mouth: how far along the seam, and how loud.
const STEPS := [[0.15, 13.0], [0.45, 19.0], [0.75, 26.0]]
# So long after the answer the Warden still hangs by the mouth that gave it.
const BY_MOUTH_S := 1.1
const RELAY := 0.12
const WAIT_FOR_LINE := 0.62
const ANSWER_GAP := 0.94
const LONG := 2
const TOUCH := 7.5
const WINDOW := 4.5
const STEP_SPEED := 28.0
# No guard stands this near a lit mouth, at about its height.
const CLEAR_MOUTH := 15.0
const CLEAR_RISE := 6.0
# A guard rack's own post and spread reach this much past its middle.
const RACK_REACH := 8.0
# How long before the way out the Warden is asked for: the first moment it can be in the picture.
const EXIT_CUE := 0.3
# How level the bore must run again before the held keys turn with it, so they do not swing about
# on the upright leg.
const KEYS_TURN_LEVEL := 0.35
# With two tubes lit one of them is pointed out. It keeps the mark until the ball is this much nearer to the other.
const POINT_GAIN_M := 24.0
# Two mouths that are close together ask for less: this share of the way between them.
const POINT_GAIN_SHARE := 0.43
# How far ahead of a rolling ball the first choice looks.
const POINT_AHEAD_M := 40.0
# Slower than this towards a mouth, a ball only rolls back down the bank.
const ON_ITS_WAY := 8.0
# While he is open the machines of his bowl start nothing: asked again every tick, this long at a time.
const QUIET_S := 0.2
# So long after a blow that broke him the ball may still lean on him without being told no.
const AFTER_BREAK_S := 0.6
# The way to the plate and on to the lit mouth is reckoned for a ball that keeps rolling and is steered there.
const WAY_S := 5.0
const WAY_TICK := 0.1
# How hard it is turned, in m/s each second: at once, or as slowly as a fast ball comes round. The way is all between.
const WAY_TURNS: Array[float] = [22.0, 13.0, 8.0]
const WAY_CRUISE := 14.0
# From the middle of a mark of his to that way: the mark and the ball beside it, with a little ground between.
const WAY_CLEAR := Rig.DANGER + 3.0
# Where along it he puts the next one, in seconds from now: as the ball comes by, or else further on.
const WAY_BESIDE: Array[float] = [1.2, 1.6, 2.0, 0.8, 2.6, 0.3]
# And how much further out, when there is no room right beside it.
const WAY_FURTHER: Array[float] = [0.5, 5.0]
# A mark the ball turns towards is taken up again until this share of its time has run, and waits for another place.
const TAKEN_UP := 0.6
# So long under STILL_BELOW a ball has stopped and is not only turning round: the marks come down on it.
const STILL_BELOW := 5.0
const STILL_S := 0.9
# No more red than this at a time, his and his machines' together.
const MOST_RED := 2
# A machine this near the way walks off it.
const WAY_BODY := 6.0
# How far to the side of the plate he hangs until it is struck, and how fast he goes round it.
const ASIDE_M := 17.0
const ASIDE_TURN := 1.8

var ways := []
var bowl := Vector2.ZERO
var rig: Rig
var centre: Vector3
var lit := -1
var riding := -1
# The mouth a blow on the plate is running to.
var answering := -1
var flying := -1
var way_out := false
var alternate := -1
# Which of the two lit tubes the mark is on.
var pointed := -1
# Zero lets the mark jump to whichever is nearer, for the proof that it does not.
var point_gain := POINT_GAIN_M
var cage: Cage
# False leaves the marks where they lie, for the proof that they lay in the way.
var clears_open := true
# False puts the marks before the ball again, and him before the last plate: the same proof for each.
var spares_way := true
var hangs_aside := true
# False lets him go out of the ball's view while he is open as well: the same.
var stays_whole := true
var _warden
var _since_break := INF
var _age := 0.0
var _reply := -1.0
var _echo := -1.0
var _steps := 0
var _echo_below := Vector3.INF
var _below_delay := 0.0
var _left := 4
var _vent := false
var _still := 0.0
var _side := 1.0
# How far round the plate from the ball he hangs: a quarter turn to either side, and past the far side between the two.
var _aside := PI * 0.5
var _came_from := Vector3.BACK
var _owes_roof := false
# The ways on from here, one for each of WAY_TURNS and one to the other lit mouth, and how old they are.
var _ways_on: Array[PackedVector3Array] = []
var _ways_age := INF
var _next_mark := 6.0
var _nest := 0.0
var _brood
var _called := false
var _lamped := false
var _inside := false
var _meet := Vector3.ZERO
var _last := Vector3.INF
# False is the keys as they were before the tubes turned them: the ride proof's planted fault.
var turns_keys := true
var _list_in := 0.0
# False leaves guards where they stand: the same proof's plant for the mouths.
var clears_mouths := true
var _keys_way := -1
var _keys_turn := 0.0


# The guide beacon stands in the middle of the bowl, where the plate to strike is. Unmarked it reads
# as the thing to hit. Flow reads the mark as the park is entered. False is the proof's planted fault.
static var hides_beacon := true


static func reset_for_tests() -> void:
	hides_beacon = true


static func mark(warden) -> void:
	if hides_beacon and rows(warden).size() == 3:
		warden.set_meta("hides_beacon", true)


static func rows(warden) -> Array:
	if warden.fleet == null or not warden.spec.get("park_landmark", false):
		return []
	return layout(warden).return_courses()


# The Warden's own ground only knows heights. The layout is read from the park's terrain.
static func layout(warden):
	return warden.fleet.ctx.terrain


# Radius and depth of the bowl the layout draws round `at`; zero where no layout draws one.
static func dish(terrain, at: Vector3) -> Vector2:
	var map = terrain.map() if terrain.has_method("map") else null
	if map == null or not map.has_method("warden_spec") or not map.ok:
		return Vector2.ZERO
	for row: Dictionary in map.park["park_rows"]:
		var size: Array = row["size"]
		if row["stamp"] == "bowl" and Vector2(at.x - row["at"][0], at.z - row["at"][1]).length() < float(size[0]) * 0.5:
			return Vector2(float(size[0]) * 0.5, float(size[1]))
	return Vector2.ZERO


# How much the floor rises for each square metre of distance from the middle.
static func curve_of(round_bowl: Vector2) -> float:
	return round_bowl.y / (round_bowl.x * round_bowl.x)


func open(warden, base: Node3D, floor_at: Vector3, tubes: Array) -> void:
	centre = floor_at
	ways = tubes
	bowl = dish(layout(warden), floor_at)
	rig = Rig.new()
	rig.name = "Caisson"
	base.add_child(rig)
	rig.build(centre, ways, warden.terrain, bowl)
	warden.weight = 0.1
	warden.set_harpoon_anchor(false)
	# Its bar is the pieces alone: the time left to ram is shown on the Warden.
	warden.set_meta("guardless", true)
	_meet = centre + Vector3.UP * 10.0
	_warden = warden
	cage = Cage.new()
	cage.build(warden)
	cage.refused.connect(_show_next)
	warden.spec["is_shut"] = shut
	# Beaten, he stays beside the plate until the player leaves by a gate.
	warden.spec["lies_s"] = INF
	warden.spec["resting_place"] = rig.resting_place


# Whether he is shut, so that a blow on him costs him nothing. It does not say so to the ball that has just broken him.
func shut() -> bool:
	return is_instance_valid(_warden) and not _warden.staggered() and _since_break > AFTER_BREAK_S


func warning() -> bool:
	return not rig.falls.is_empty()


# The held keys keep their meaning round a bore: how far the travel of a ball in one has been turned,
# or null for a ball in none. Only a ball that came in by the mouth is turned.
func keys_turn(ball: Vector3) -> Variant:
	if _keys_way >= 0 and not ways[_keys_way].contains(ball, 2.0):
		_keys_way = -1
	if _keys_way < 0:
		for i in ways.size():
			if ways[i].contains(ball) and ways[i].locate(ball).x < 1.0:
				_keys_way = i
				_keys_turn = 0.0
				break
	if _keys_way < 0 or not turns_keys:
		return null
	var way = ways[_keys_way]
	var along: Vector3 = way.frame(way.locate(ball).x).basis.z * Vector3(1, 0, 1)
	if along.length() >= KEYS_TURN_LEVEL:
		_keys_turn = (way.first.z * Vector3(1, 0, 1)).signed_angle_to(along, Vector3.UP)
	return _keys_turn


func job() -> String:
	if not _called:
		return ""
	if flying >= 0 or (riding >= 0 and way_out):
		return "ram_warden"
	# The water carries a ball up a lit tube, and the ride is left without a word.
	if riding >= 0 and (riding == lit or riding == alternate):
		return Objectives.IN_TUBE
	if _reply >= 0.0:
		return "hear_tube"
	return "ride_tube" if lit >= 0 else "knock_caisson"


func mouth(i: int) -> Vector3:
	return ways[i].frame(-ways[i].mouth_m).origin


# Outside the flare a ball can be directly above the target, or caught behind
# the sleeve. Show the open side first so the player can turn back into it.
func approach(i: int, ball: Vector3) -> Vector3:
	var lip := mouth(i)
	var axis: Vector3 = ways[i].first.z
	var depth := (ball - lip).dot(axis)
	var side: float = absf((ball - lip).dot(ways[i].first.x))
	var outside := maxf(smoothstep(9.0, 14.0, side), smoothstep(7.0, 10.0, ball.y - lip.y))
	if depth > 0.0 and not ways[i].contains(ball):
		# A ball that rolled under the flared side must also back out.
		outside = maxf(outside, smoothstep(0.0, 3.0, depth))
	return lip - axis * 16.0 * outside * smoothstep(-11.0, 0.0, depth)


# Whose bar is up: nobody's concern far off, no bar at all until the first lamps, then the
# Warden's own.
func plate_claim() -> String:
	if not _called:
		return ""
	return "warden" if _lamped else "wait"


func targets(warden) -> Array:
	match job():
		"knock_caisson": return [{"what": "plate", "at": centre + Vector3.UP}]
		"ride_tube":
			# The lamps alone tell the tubes apart: the marks read the same.
			# Both tubes are lit and either will do, but one mark that stays is easier to follow than one that jumps.
			var tube := pointed if pointed in [lit, alternate] else lit
			return [{"what": "tube", "at": approach(tube, warden.target.shown_position()), "go": true}]
		"ram_warden": return [{"what": "ram", "at": warden.global_position}]
	return []


func offset(warden, delta: float) -> Vector3:
	var look := centre + Vector3.UP * (4.0 if warden.chunks_left() == 1 else 11.0)
	if flying >= 0:
		look = _meet
	elif _left == 1:
		look += _beside_plate(warden.target.shown_position(), delta) if hangs_aside else Vector3.BACK * 6.0
	elif lit >= 0:
		look += ways[lit].first.z * 6.0
	# At the bottom it waits by the seventh lamp until the last reply.
	if _called and (_left > 1 or lit >= 0) and flying < 0 and riding < 0:
		# The tender comes up beside the route, leaving the line to the mouth clear.
		var p: Vector3 = warden.target.shown_position()
		var side: Vector3 = ways[lit].first.x if lit >= 0 else Vector3.RIGHT
		var stride := ((p - centre) * Vector3(1, 0, 1) + side * 6.0).limit_length(bowl.x - 7.0)
		look = centre + stride + Vector3.UP * (11.0 + stride.length_squared() * curve_of(bowl))
	if answering >= 0 and flying < 0 and riding < 0 and (_reply >= 0.0 or _age < BY_MOUTH_S):
		# He goes to the mouth that answers, beside the way in.
		var by: Vector3 = ways[answering].first.z * (bowl.x - 14.0) + ways[answering].first.x * 9.0
		look = centre + by + Vector3.UP * (11.0 + by.length_squared() * curve_of(bowl))
	return warden.global_position.move_toward(look, delta * STEP_SPEED) - warden.home


# On neither side of the line from the ball to the plate's mark is he in it. He takes the side away from the mouth that
# will answer, and changes it only round the back of the plate, never across that line.
func _beside_plate(ball: Vector3, delta: float) -> Vector3:
	var out := (ball - centre) * Vector3(1, 0, 1)
	# On the plate itself there is no line to keep clear of: he stays where he is.
	if out.length() > KNOCK_REACH:
		_came_from = out.normalized()
	out = _came_from
	var onward := (mouth(LONG) - centre).normalized()
	var quarter := out.rotated(Vector3.UP, PI * 0.5).dot(onward)
	var goal := PI * 0.5 if _aside < PI else PI * 1.5
	if absf(quarter) > 0.3:
		goal = PI * 1.5 if quarter > 0.0 else PI * 0.5
	_aside = move_toward(_aside, goal, ASIDE_TURN * delta)
	var stride := out.rotated(Vector3.UP, _aside) * ASIDE_M
	return stride + Vector3.UP * stride.length_squared() * curve_of(bowl)


func step(warden, delta: float) -> void:
	var ball: Vector3 = warden.target.shown_position()
	var speed: float = warden.target.body().linear_velocity.length()
	var gate = warden.spec.get("posture_gate")
	if gate is Callable and gate.is_valid() and gate.call():
		return
	if not _called:
		_called = ball.distance_to(centre) < 72.0
		if not _called:
			return
	_clear_bank()
	_clear_mouths(delta)
	_list_body(warden, delta)
	# While he can be struck he is what the player looks at, so he is drawn whole. If he does stand before the ball then, only
	# the ball's own round is cut out of him.
	if stays_whole and warden.staggered():
		rig.leave_view()
	else:
		rig.clear_view(warden, ball)
	_age += delta
	rig.drop(delta, warden, _brood)
	_ride(warden, ball, delta)
	_last = ball
	_still = _still + delta if speed < STILL_BELOW else 0.0
	if riding < 0 and flying < 0:
		_floor(warden, ball, speed, delta)
		_spare_way(warden, ball, delta)
	_clear_way(warden)
	_lamped = _lamped or lit >= 0
	_point_out(ball, warden.target.planar_velocity())
	_since_break += delta
	cage.pose(delta, warden.staggered())
	rig.pose(delta, lit, _age, alternate)
	rig.hang(delta, ways, lit, alternate, ball)
	rig.beckon(wants_knock(), delta)
	if not warden.staggered():
		warden.show_guard(0.75 if riding >= 0 else (0.45 if lit >= 0 else 0.0))


# The way to the open Warden is free: what was about to fall or to spout there is called off, and no machine of his bowl
# strikes or begins to. It holds from just before the ball leaves the lit tube, so nobody is hit for being early.
func _clear_way(warden) -> void:
	if not clears_open or warden.is_dead() or not (warden.staggered() or (riding >= 0 and way_out)):
		return
	rig.call_off()
	AttackBudget.hold_new(QUIET_S)
	for foe in _bowl_foes(warden):
		if foe.is_telegraphing():
			foe.break_attack()


func _bowl_foes(warden) -> Array:
	return rig.get_tree().get_nodes_in_group("enemy").filter(func(foe): return foe != warden and foe is Enemy and not foe.is_dead() \
		and ((foe.global_position - centre) * Vector3(1, 0, 1)).length() <= bowl.x + BANK_BEYOND)


func _spares(warden) -> bool:
	return spares_way and _still < STILL_S and not warden.is_dead() and not warden.staggered() and (lit >= 0 or _reply >= 0.0 or wants_knock())


# The mouths the ball may make for, first the one it is shown.
func _onward(ball: Vector3, travel: Vector3) -> Array[int]:
	if lit >= 0:
		var mouths: Array[int] = [pointed if pointed >= 0 else lit]
		if alternate >= 0:
			mouths.append(alternate if mouths[0] == lit else lit)
		return mouths
	return [answering if answering >= 0 else (LONG if _left == 1 else ahead(ball, travel))]


# Where a ball that keeps rolling goes from here if it is steered at the plate, and from the plate at the mouth `to`.
func way_on(ball: Vector3, travel: Vector3, turn: float, to := LONG) -> PackedVector3Array:
	var way := PackedVector3Array([ball])
	var at := ball * Vector3(1, 0, 1)
	var speed := travel * Vector3(1, 0, 1)
	var cruise := maxf(speed.length(), WAY_CRUISE)
	var hub := centre * Vector3(1, 0, 1)
	var lip := mouth(to)
	var plate := wants_knock()
	# Until the answer is heard nobody knows where to turn.
	var rolls_on := maxf(_reply, 0.0)
	for i in roundi(WAY_S / WAY_TICK):
		if plate and at.distance_to(hub) < KNOCK_REACH:
			plate = false
			rolls_on = ANSWER
		var next := hub if plate else approach(to, Vector3(at.x, lip.y, at.z)) * Vector3(1, 0, 1)
		if not plate and at.distance_to(lip * Vector3(1, 0, 1)) < 3.0:
			break
		rolls_on -= WAY_TICK
		if rolls_on <= 0.0:
			speed += ((next - at).normalized() * cruise - speed).limit_length(turn * WAY_TICK)
		at += speed * WAY_TICK
		way.append(Vector3(at.x, centre.y, at.z))
	return way


# How far from the ways on `at` lies, and the nearest place on them.
func _off_way(at: Vector3) -> float:
	return ((_nearest(at) - at) * Vector3(1, 0, 1)).length()


func _nearest(at: Vector3) -> Vector3:
	var best := Vector3.INF
	var least := INF
	for way in _ways_on:
		for p in way:
			var off := Vector2(p.x - at.x, p.z - at.z).length_squared()
			if off < least:
				least = off
				best = p
	return best


func _look_on(warden, ball: Vector3) -> void:
	_ways_age = 0.0
	_ways_on.clear()
	var travel: Vector3 = warden.target.planar_velocity()
	var mouths := _onward(ball, travel)
	for turn in WAY_TURNS:
		_ways_on.append(way_on(ball, travel, turn, mouths[0]))
	if mouths.size() > 1:
		_ways_on.append(way_on(ball, travel, WAY_TURNS[1], mouths[1]))


# A place for the next mark that leaves the way free: where the ball will be if that is off it, or else beside it, to one
# side and the other in turn. INF while there is none; then it waits.
func _beside_way(warden, ball: Vector3, lead: Vector3) -> Vector3:
	_look_on(warden, ball)
	var spots := [lead]
	for further in WAY_FURTHER:
		for sign: float in [_side, -_side]:
			for soon in WAY_BESIDE:
				var i := roundi(soon / WAY_TICK)
				for way in _ways_on:
					if i + 1 < way.size():
						var out := (way[i + 1] - way[i - 1]).normalized().cross(Vector3.UP) * sign
						spots.append(way[i] + out * (WAY_CLEAR + further))
	for at: Vector3 in spots:
		var from := Vector2(at.x - centre.x, at.z - centre.z).length()
		if from <= bowl.x - 4.0 and _off_way(at) >= WAY_CLEAR and rig.has_room(at):
			return Vector3(at.x, centre.y, at.z)
	return Vector3.INF


# His machines make room like his own marks: none stands on the way, a blow whose mark lies on it is broken off and wound up
# again later, and none begins one while a mark of his is up or two of theirs are.
func _spare_way(warden, ball: Vector3, delta: float) -> void:
	if not _spares(warden):
		return
	_ways_age += delta
	if _ways_age >= WAY_TICK:
		_look_on(warden, ball)
		if rig.take_up(func(at: Vector3) -> bool: return _off_way(at) < Rig.DANGER + Tuning.RADIUS, TAKEN_UP):
			_next_mark = 0.0
	var red: int = rig.falls.size()
	for foe in _bowl_foes(warden):
		if _off_way(foe.global_position) < WAY_BODY and Enemy.is_ordinary_kind(foe.kind) \
				and not _lit_mouth_near(foe.global_position, CLEAR_MOUTH + 1.0).is_finite():
			foe.keep_off(_nearest(foe.global_position), WAY_BODY)
		if not foe.is_telegraphing():
			continue
		var mark = foe.telegraph()
		if red >= MOST_RED or (mark != null and mark.has_method("gap_to") and _on_way(mark)):
			foe.break_attack()
		else:
			red += 1
	if red >= MOST_RED or not rig.falls.is_empty():
		AttackBudget.hold_new(QUIET_S)


# What is drawn red counts, also where it does not strike yet.
func _on_way(mark) -> bool:
	for way in _ways_on:
		for p in way:
			if mark.gap_to(p) <= 0.0:
				return true
	return false


# How much red is up in his bowl.
func red_up(warden) -> int:
	return rig.falls.size() + _bowl_foes(warden).filter(func(foe): return foe.is_telegraphing()).size()


# The first choice is the mouth the ball is heading for. From then on the mark moves only for a ball that is clearly at the
# other one and no longer on its way to this one.
func _point_out(ball: Vector3, travel: Vector3) -> void:
	if lit < 0:
		pointed = -1
	elif alternate < 0:
		pointed = lit
	elif pointed not in [lit, alternate]:
		var soon := ball + travel.limit_length(POINT_AHEAD_M)
		pointed = lit if soon.distance_to(mouth(lit)) <= soon.distance_to(mouth(alternate)) else alternate
	elif riding < 0 and flying < 0:
		var other := alternate if pointed == lit else lit
		var gain := minf(point_gain, mouth(other).distance_to(mouth(pointed)) * POINT_GAIN_SHARE)
		var left_behind := ball.distance_to(mouth(other)) + gain < ball.distance_to(mouth(pointed))
		if left_behind and travel.dot((mouth(pointed) - ball).normalized()) < ON_ITS_WAY:
			pointed = other


# He cannot be hurt yet: what is to be hit first shows itself once.
func _show_next() -> void:
	if wants_knock():
		rig.nod()
	elif pointed >= 0:
		rig.nod(pointed)


# The plate is the next thing to hit: at the start, and once more at the bottom.
func wants_knock() -> bool:
	return _left in [4, 1] and lit < 0 and _reply < 0.0


func waiting_for_plate() -> bool:
	return _inside and lit < 0 and _reply < 0.0


func _floor(warden, ball: Vector3, speed: float, delta: float) -> void:
	var distance := ball.distance_to(centre)
	var contact := distance < KNOCK_REACH and ball.y < centre.y + 4.5
	if not _inside and contact and speed > 2.0 and lit < 0 and _reply < 0.0 and _left in [4, 1]:
		_echo = -1.0
		_reply = ANSWER
		answering = LONG if _left == 1 else ahead(ball, warden.target.planar_velocity())
		_steps = 0
		rig.send(answering)
		rig.flash = 0.18
		_sound(warden, centre, speed)
		if rig.falls.is_empty() and (_left == 4 or _age > 1.5):
			var at := ball
			if _spares(warden):
				at = _beside_way(warden, ball, ball) if red_up(warden) < MOST_RED else Vector3.INF
			if at.is_finite():
				rig.loosen(warden.terrain, at)
	_inside = contact or (_inside and distance < KNOCK_REACH + 2.5)
	if _reply >= 0.0:
		_reply -= delta
		if answering >= 0 and _steps < STEPS.size() and rig.travelled(answering) >= STEPS[_steps][0]:
			_sound(warden, rig.on_seam(answering, STEPS[_steps][0]), STEPS[_steps][1])
			_steps += 1
		if _reply <= 0.0:
			if _left in [2, 3] and _age < WAIT_FOR_LINE and not _on_line(ball, warden.target.planar_velocity()):
				_reply = 0.0
			else:
				_answer(warden, ball)
	elif _echo >= 0.0:
		_echo -= delta
		if _echo <= 0.0:
			_echo = -1.0
			_knock(warden, alternate if alternate >= 0 else lit)
	# An immediate ram can start the last answer during the two return knocks.
	if _echo_below.is_finite():
		_below_delay -= delta
		if _below_delay <= 0.0:
			_sound(warden, _echo_below, 22.0)
			_echo_below = Vector3.INF
	if distance > 60.0:
		return
	_next_mark -= delta
	if _owes_roof:
		_second_roof(warden, ball)
	elif _next_mark <= 0.0 and distance < 47.0 and (_left < 4 or lit >= 0) and not (clears_open and warden.staggered()):
		_mark(warden, ball)
	if _left > 1 and speed < 7.0:
		_nest += delta
		if _nest >= 1.5 and (_brood == null or _brood.alive().is_empty()) \
				and not _lit_mouth_near(ball, CLEAR_MOUTH + RACK_REACH).is_finite():
			_brood = warden.fleet.spawn_guard(ball, ball + Vector3.BACK * 6.0)
			_nest = 0.0
	else:
		_nest = 0.0


# On a glancing hit the bank can turn the roll during the fall. Give it
# a moment if neither short mouth is within four seconds at cruise.
func _on_line(ball: Vector3, speed: Vector3) -> bool:
	var line := (mouth(ahead(ball, speed)) - ball) * Vector3(1, 0, 1)
	return line.length() <= 64.0 and line.dot(speed) >= 0.5 * line.length() * speed.length()


# The first answer splits the climb with a vent. After a break the tender leads the roll with the next blow. For a ball that
# rolls both lie beside its way; on one that stopped they come down. At the bottom the roof comes down as well.
func _mark(warden, ball: Vector3) -> void:
	var travel: Vector3 = warden.target.planar_velocity()
	var aim := ball + travel.limit_length(18.0) * Rig.WARN
	if _left == 4 and _vent:
		aim = centre + ways[lit].first.z * 24.0
	elif travel.length() < 5.0:
		aim = ball
	var stride := ((aim - centre) * Vector3(1, 0, 1)).limit_length(bowl.x - 4.0)
	aim = centre + stride
	if _spares(warden):
		aim = _beside_way(warden, ball, aim) if red_up(warden) < MOST_RED else Vector3.INF
		if not aim.is_finite():
			return
		_side = -_side
	if not rig.loosen(warden.terrain, aim, _vent):
		return
	var at: Vector3 = rig.falls.back().ring.center
	if _vent:
		warden.fleet.events().world_fact.emit("caisson_vent", at)
	else:
		warden.fleet.events().caisson_roof.emit(at + Vector3.UP * 23.0)
	if _left == 1 and _vent:
		_vent = false
		_owes_roof = true
		if lit < 0 and _age < 1.5:
			_sound(warden, at, 22.0)
			_below_delay = ECHO
		_second_roof(warden, ball)
	else:
		_vent = not _vent
	_next_mark = ANSWER_GAP if _left < 4 else 2.4


# At the bottom the roof comes down as well, at a place of its own: beside the way like the first, or behind a ball that
# stopped. It waits until there is room for it.
func _second_roof(warden, ball: Vector3) -> void:
	var at := Vector3.INF
	if _spares(warden):
		if red_up(warden) < MOST_RED:
			at = _beside_way(warden, ball, Vector3.INF)
	else:
		at = ball
		if not rig.falls.is_empty():
			var first: Vector3 = rig.falls.back().ring.center
			if ((ball - first) * Vector3(1, 0, 1)).length() < 18.0:
				at = first + ((centre - first) * Vector3(1, 0, 1)).normalized() * 19.0 if first != centre else first + Vector3.BACK * 19.0
	if not at.is_finite() or not rig.loosen(warden.terrain, at):
		return
	_owes_roof = false
	_side = -_side
	var roof: Vector3 = rig.falls.back().ring.center
	warden.fleet.events().caisson_roof.emit(roof + Vector3.UP * 23.0)
	if lit < 0 and _age < 1.5:
		_echo_below = roof


func _answer(warden, ball: Vector3) -> void:
	_reply = -1.0
	_age = 0.0
	lit = answering if answering >= 0 else ahead(ball, warden.target.planar_velocity())
	if _left == 4:
		_vent = true
		_next_mark = 0.80
	if _left == 1:
		lit = LONG
		rig.answer_below(lit)
		_sound(warden, centre + Vector3.DOWN * 4.0, 35.0)
		return
	if _left in [2, 3]:
		alternate = LONG
		var home := _guard_post(warden.terrain, lit)
		if _brood == null or _brood.alive().is_empty():
			_brood = warden.fleet.spawn_guard(home, home)
		else:
			_brood.home = home
		rig.send(lit)
		rig.send(alternate)
	_knock(warden, lit)
	_echo = ECHO


func ahead(ball: Vector3, velocity: Vector3) -> int:
	var projected := ball + velocity.normalized() * 40.0
	return 0 if projected.distance_squared_to(mouth(0)) < projected.distance_squared_to(mouth(1)) else 1


# How much of the time to ram is left, 1 to 0; below zero while there is none.
func open_share() -> float:
	return clampf(1.0 - _age / WINDOW, 0.0, 1.0) if flying >= 0 else -1.0


func _knock(warden, i: int) -> void:
	rig.kick(i)
	_sound(warden, mouth(i), 35.0)


func _sound(warden, at: Vector3, speed: float) -> void:
	warden.fleet.events().caisson_knock.emit(at, speed)


func _ride(warden, ball: Vector3, delta: float) -> void:
	if flying >= 0:
		if _age <= 0.55:
			_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1, curve_of(bowl))
		if ball.distance_to(warden.global_position) <= TOUCH and warden.staggered():
			warden.fleet.combat.strike(warden, "ram", warden.target.body().linear_velocity.length())
		elif _age >= WINDOW:
			# A miss: the same answer calls again, lamps and knocks.
			flying = -1
			_age = 0.0
			_knock(warden, lit)
			_echo = ECHO
		return
	if riding < 0:
		for i in ways.size():
			if ways[i].contains(ball) and ways[i].locate(ball).x >= 1.0 - ways[i].mouth_m:
				riding = i
				_age = 0.0
				break
	if riding < 0:
		return
	var way = ways[riding]
	var s: float = way.locate(ball).x
	var along: float = warden.target.body().linear_velocity.dot(way.frame(s).basis.z)
	way_out = (riding == lit or riding == alternate) and along > 0.0 and way.total - s <= along * EXIT_CUE
	if _last.is_finite() and way.leaves(_last, ball):
		if riding != lit and riding != alternate:
			riding = -1
			return
		flying = riding
		riding = -1
		_age = 0.0
		_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1, curve_of(bowl))
		warden.open_guard(WINDOW)
		# He calls from where he is, so the ear finds him as the ball comes out.
		_sound(warden, warden.global_position, 35.0)
	elif s < -way.mouth_m - 1.0 or not way.contains(ball, 2.0):
		riding = -1


# The tender steps into the descending arc. The ball is free to steer past it.
static func landing(origin: Vector3, at: Vector3, velocity: Vector3, bottom: bool, curve: float) -> Vector3:
	var here := at - origin
	var height := 3.0 if bottom else 13.0
	# A ball that left slowly comes down near the far wall: he steps that far out after it.
	var reach := 15.0 if bottom else 36.0
	# The bottom rises `curve` metres for every square metre of radial distance.
	# Find where the falling ball reaches the tender above that sloping floor.
	var lo := 0.0
	var hi := 4.0
	for i in 9:
		var t := (hi + lo) * 0.5
		var arc := here + velocity * t - Vector3.UP * 13.0 * t * t
		if arc.y > height + minf(reach * reach, arc.x * arc.x + arc.z * arc.z) * curve:
			lo = t
		else:
			hi = t
	var stride := (here + velocity * hi) * Vector3(1, 0, 1)
	stride = stride.limit_length(reach)
	return origin + stride + Vector3.UP * (height + stride.length_squared() * curve)


# Off to the pit side of a mouth, clear of the way in and of the mouth itself.
func _guard_post(terrain, i: int) -> Vector3:
	var lip := mouth(i)
	var side: Vector3 = ways[i].first.x
	if side.dot(centre - lip) < 0.0:
		side = -side
	var at := lip + side * (CLEAR_MOUTH + RACK_REACH + 2.0)
	return terrain.drop_point(at.x, at.z, 1.4)


# The floor of the lit mouth nearest `at` within `reach` of it, or Vector3.INF.
func _lit_mouth_near(at: Vector3, reach: float) -> Vector3:
	var found := Vector3.INF
	for i: int in [lit, alternate]:
		if i < 0:
			continue
		var lip := mouth(i)
		lip.y = ways[i].bed(lip)
		var flat := Vector2(at.x - lip.x, at.z - lip.z).length()
		if flat < reach and absf(at.y - lip.y) < CLEAR_RISE:
			reach = flat
			found = lip
	return found


# His body opens round a ball it hides, as the other big bodies do. It is painted after the fight
# opens and changes as he breaks, so the list is kept up.
func _list_body(warden, delta: float) -> void:
	_list_in -= delta
	if _list_in <= 0.0:
		_list_in = 0.5
		HordeCover.register_hull(warden)


# Whoever stands by a lit mouth walks off and nobody walks in. A rack is moved whole, and may not
# dive from there; a machine that cannot walk is taken away.
func _clear_mouths(delta: float) -> void:
	var moved := []
	for foe in rig.get_tree().get_nodes_in_group("enemy"):
		if not foe is Enemy or not Enemy.is_ordinary_kind(foe.kind) or foe.is_dead():
			continue
		var at: Vector3 = foe.global_position
		var lip := _lit_mouth_near(at, CLEAR_MOUTH + 1.0) if clears_mouths else Vector3.INF
		foe.keep_off(lip, CLEAR_MOUTH)
		if not lip.is_finite():
			continue
		var rack = foe.get("swarm")
		if rack != null:
			if rack in moved:
				continue
			moved.append(rack)
			rack.end_dive()
			var away := ((at - lip) * Vector3(1, 0, 1)).normalized() * Enemy.WALK_OFF * delta
			rack.centre += away
			if rack.home is Vector3:
				rack.home += away
		elif foe.get("walk_speed") != null and foe.walk_speed <= 0.0:
			foe.withdraw()


# Keep the first two guards in scene order, excluding machines that
# can spawn reinforcements between this check and the next tick.
func _clear_bank() -> void:
	var guards := 0
	for foe in rig.get_tree().get_nodes_in_group("enemy"):
		if not foe is Enemy or not Enemy.is_ordinary_kind(foe.kind) or foe.is_dead():
			continue
		var offset: Vector3 = foe.global_position - centre
		var on_bank := Vector2(offset.x, offset.z).length() <= bowl.x + BANK_BEYOND
		# A fixed drill cannot plant its feet on a moving bank or inside
		# a twist. Leave the crews on the dry gallery in service.
		if foe.kind == "drill_crew" and (on_bank or ways.any(func(way): return way.contains(foe.global_position, 4.0))):
			foe.withdraw()
			continue
		if _left != 1 or not on_bank:
			continue
		if guards >= LAST_GUARDS or foe.kind in ["splitter", "dispatcher"]:
			foe.withdraw()
		else:
			guards += 1


func lose(left: int) -> void:
	_left = left
	pointed = -1
	_since_break = 0.0 if left < 4 else INF
	if is_instance_valid(cage):
		if left == 0:
			cage.fall_away()
		else:
			cage.stand()
	if left == 1:
		_clear_bank()
	# The guards he called are part of his fight: they and their marks go with him.
	if left == 0 and _brood != null:
		for drone in _brood.alive():
			drone.drop_out()
		_brood = null
	rig.drain(left)
	lit = -1
	alternate = -1
	riding = -1
	flying = -1
	answering = -1
	way_out = false
	_age = 0.0
	_echo = -1.0
	_reply = RELAY if left in [2, 3] else -1.0
	_inside = left == 1 and _last.distance_to(centre) < KNOCK_REACH + 2.5
	_echo_below = Vector3.INF
	_owes_roof = false
	_ways_age = INF
	_still = 0.0
	_next_mark = 6.0 if left == 4 else 0.48
	_vent = left != 2
