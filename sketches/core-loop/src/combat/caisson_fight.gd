extends RefCounted

const Enemy := preload("res://src/combat/enemy.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const Cage := preload("res://src/combat/caisson_cage.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Objectives := preload("res://src/core/objectives.gd")

const BANK_BEYOND := 14.0
const RIM_M := 3.0
const RIM_NEAR := 30.0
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
# How far beside the middle of a mouth and before it a ball gets round its flare.
const CORNER_M := Vector2(24.0, 6.0)
# What a job in the park wins here, and how far ahead of the ball in time he then comes down, how high and how near the wall.
const HE_DROPS := "he_drops"
const DROPS_AHEAD_S := 1.5
const DROPS_HIGH_M := 3.0
const DROPS_OFF_WALL_M := 9.0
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
const WAY_TURNS: Array[float] = [22.0, 13.0, 8.0, 60.0]
const WAY_CRUISE := 14.0
# From the middle of a mark of his to that way: the mark and the ball beside it, with a little ground between.
const WAY_CLEAR := Rig.DANGER + 3.0
# Where along it he puts the next one, in seconds from now: as the ball comes by, or else further on.
const WAY_BESIDE: Array[float] = [1.2, 1.6, 2.0, 0.8, 2.6, 0.3]
# And how much further out, when there is no room right beside it.
const WAY_FURTHER: Array[float] = [0.5, 5.0, 9.0]
# A mark the ball turns towards is taken up again until this share of its time has run, and waits for another place.
const TAKEN_UP := 0.6
const ELSEWHERE_M: Array[float] = [14.0, 23.0, 32.0]
const ELSEWHERE_TURNS := 12
# So long under STILL_BELOW a ball has stopped and is not only turning round: the marks come down on it.
const STILL_BELOW := 5.0
const STILL_S := 0.9
# As far out as this his marks follow a ball that has stopped, up the bank too. One that rolls sees them inside the bowl.
const STILL_REACH := 60.0
const ROLL_REACH := 47.0
# The way stays where it was when the ball last made for its end: headed there, or turning towards it. A ball that drifts to
# the side comes among the blows beside it. One that is LOST_M away or stays off it for LOST_S gets a new way from there, and
# so does one that makes for the end again for BACK_S, or was off it for less than a blink. When the end of the way changes
# every ball does for a moment: it has yet to turn.
const WIDE_M := 5.0
const WIDE_AFTER_S := 1.2
const LOST_M := 14.0
const LOST_S := 4.0
const BACK_S := 0.8
# Once it has strayed for so long his own mark goes to where it is headed, and not to the side of a way it has left.
const STRUCK_S := 0.8
# A ball that was headed for the end once has its way straight from there. WIDE_M beside that line it is wide, also when it
# rolls along it, and is struck this soon.
const WIDE_STRUCK_S := 0.3
const BLINK_S := 0.6
# Further than this no ball rolls between two looks at it.
const PUT_M := 12.0
# A shorter turn than this is only the ground under it.
const MEANT_S := 0.25
# Headed there within this share of its speed, or turning towards it by so many m/s each second.
const HEADED := 0.35
const TURNS := 1.5
# A ball that bends round to it may still look so far past it.
const BENDS := 0.8
const TURN_SMOOTH_S := 0.25
# No more red than this at a time, his and his machines' together.
const MOST_RED := 2
# A machine this near the way walks off it.
const WAY_BODY := 6.0
# His machines strike beside the way, not on it: this far from its middle, this long before the ball comes by there.
const LANE_OUT: Array[float] = [8.0, 11.0, 14.0]
const LANE_AHEAD: Array[float] = [1.5, 2.1, 1.0, 2.7, 0.6]
const LANE_SPOT := 7.0
# As far as this a machine can put a blow down away from itself.
const LANE_REACH := 17.0
# A strip a machine burns or rushes along starts at its own feet and may not cross the way: its length, its half width with
# the ball beside it, and how near the way it comes to be worth it.
const STRIP_M := 18.0
const STRIP_CLEAR := 4.5
const STRIP_NEAR := 12.0
const STRIP_TURNS := 12
# These can strike at a spot instead of along a strip, and this is what each calls it.
const SPOT_BLOW := {"burrower": "burst", "drill_crew": "bore", "pit_jaw": ""}
# From so far a prop crew reaches a ball, and from so far it walks up to one that has stopped.
const PROP_NEAR := 9.0
const PROP_FAR := 30.0
# These strike all round themselves, this wide.
const ALL_ROUND := {"lamp_swarm": 10.5, "prop_crew": 7.0}
const DIVES := "swarm_remnant"
# One that has no such place gives its turn to the next, for so long, and goes to where it will have one, this fast.
const NO_PLACE_S := 0.3
const TO_POST := 14.0
const POST_OUT := 13.0
# While the ball is in a tube they gather round the plate, this far out, and leave the ways to the mouths free.
const GATHER_M: Array[float] = [19.0, 27.0]
# As near the ball as this a machine can have a part in the fight. When none of them has begun a blow for CROWD_DUE_S,
# he leaves one of the two places for red to them.
const CROWD_NEAR := 24.0
const CROWD_DUE_S := 2.5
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
var sends_beside := true
var strikes_wide := true
# False goes on striking a ball that has turned back to the end of its way, until it is on the old line again.
var lets_back := true
var hangs_aside := true
# False lets him go out of the ball's view while he is open as well: the same.
var stays_whole := true
# The player's job has loosened his chain: in the first round the blow on the plate brings him down, without a ride.
var drops := false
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
# Where a ball that has just begun to leave them rolls on from here: until it is wide in earnest that is free as well.
var _from_here: Array[PackedVector3Array] = []
# The way has been looked at again and the spots beside it have not.
var _way_new := false
# The prop crews on their way to a ball that has stopped.
var _closing := []
var _ways_age := INF
var _next_mark := 6.0
var _way_end := Vector3.INF
var _end_age := 0.0
var _strays := 0.0
var _headed_from := Vector3.INF
var _looked_at := Vector3.INF
var _wide := false
var _makes := 0.0
# So long it has been rolling at the end itself, or bending towards it, wherever it began.
var _aims := 0.0
var _travel := Vector3.ZERO
var _turn := Vector3.ZERO
# The side it strayed to, 0 while it keeps to the way: the next blow comes down there and not on the other one.
var _stray_side := 0.0
# Which machine is sent beside the way next, to which side of it, and how long ago the last of them began a blow.
var _next_foe := 0
var _lane_side := 1.0
var _crowd_quiet := 0.0
var _sent := false
# The ways on as places a stride apart, for the many questions about what lies beside them.
var _lane := PackedVector2Array()
var _striking := {}
var _nest := 0.0
var _brood
var _called := false
var _lamped := false
var _inside := false
var _meet := Vector3.ZERO
var _dropped := false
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
	cage.refused.connect(show_next)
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


# What the park's finished jobs have taken from him. Asked again until it stands.
func help(names: Array) -> void:
	if drops or not HE_DROPS in names:
		return
	drops = true
	cage.fly_pennants()


# His chain runs out: he comes down in front of the ball and lies open. Missed, the round goes on with its tube as ever.
func _drop(warden, ball: Vector3) -> void:
	var travel: Vector3 = warden.target.planar_velocity()
	var stride := ((ball + travel * DROPS_AHEAD_S - centre) * Vector3(1, 0, 1)).limit_length(bowl.x - DROPS_OFF_WALL_M)
	_meet = centre + stride + Vector3.UP * (DROPS_HIGH_M + stride.length_squared() * curve_of(bowl))
	_dropped = true
	flying = lit
	_age = 0.0
	_echo = -1.0
	warden.open_guard(WINDOW)
	_sound(warden, warden.global_position, 35.0)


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
	var before := lip - axis * 16.0 * outside * smoothstep(-11.0, 0.0, depth)
	for k in ways.size():
		if k == i or _across(k, ball) * _across(k, before) < 0.0:
			before = _past_flare(k, ball, before)
	return before


# How far to the side of the way into the mouth `i` a place lies.
func _across(i: int, at: Vector3) -> float:
	return (at - mouth(i)).dot(ways[i].first.x)


# Beside a sleeve its flared wall stands between the ball and what lies beyond it: then first past the corner of the flare.
func _past_flare(i: int, ball: Vector3, to: Vector3) -> Vector3:
	var axis: Vector3 = ways[i].first.z
	var depth := (ball - mouth(i)).dot(axis)
	var side := _across(i, ball)
	if depth <= 0.0 or absf(side) > CORNER_M.x * 2.0 or ball.y - mouth(i).y > 9.0 or ways[i].contains(ball):
		return to
	var corner: Vector3 = mouth(i) + ways[i].first.x * (CORNER_M.x if side >= 0.0 else -CORNER_M.x) - axis * CORNER_M.y
	return to.lerp(corner, smoothstep(0.0, 3.0, depth))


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
	# One that is tossed up where it stands has not begun to roll.
	_still = _still + delta if warden.target.planar_velocity().length() < STILL_BELOW else 0.0
	if riding < 0 and flying < 0:
		_floor(warden, ball, speed, delta)
		_spare_way(warden, ball, delta)
	else:
		_while_away(warden, delta)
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


# The same with where the ball rolls on from here.
func _off_course(at: Vector3) -> float:
	return ((_nearest(at, _ways_on + _from_here) - at) * Vector3(1, 0, 1)).length()


func _nearest(at: Vector3, among := _ways_on) -> Vector3:
	var best := Vector3.INF
	var least := INF
	for way in among:
		for p in way:
			var off := Vector2(p.x - at.x, p.z - at.z).length_squared()
			if off < least:
				least = off
				best = p
	return best


func _look_on(warden, ball: Vector3) -> void:
	var travel: Vector3 = warden.target.planar_velocity()
	var mouths := _onward(ball, travel)
	# A ball that was put somewhere else has not strayed there.
	if _looked_at.is_finite() and ball.distance_to(_looked_at) > PUT_M:
		_ways_on.clear()
		_ways_age = INF
		_strays = 0.0
	_looked_at = ball
	if is_inf(_ways_age):
		_ways_age = 0.0
		_end_age = 0.0
	if _strayed(ball, travel, mouths[0]):
		_strays += _ways_age
		# What lies behind the ball is no longer on.
		for i in _ways_on.size():
			_ways_on[i] = _ways_on[i].slice(_abreast(_ways_on[i], ball))
		var way := _ways_on[0]
		if _wide:
			var line := (_way_end - _headed_from).slide(Vector3.UP)
			_stray_side = signf(line.cross(Vector3.UP).dot(ball - _headed_from))
		elif way.size() > 1 and _off_way(ball) > WIDE_M:
			_stray_side = signf((way[1] - way[0]).cross(Vector3.UP).dot(ball - way[0]))
	else:
		_strays = 0.0
		_ways_on.clear()
		for turn in WAY_TURNS:
			_ways_on.append(way_on(ball, travel, turn, mouths[0]))
		if mouths.size() > 1:
			_ways_on.append(way_on(ball, travel, WAY_TURNS[1], mouths[1]))
		_stray_side = 0.0
	_ways_age = 0.0
	_way_new = true
	_from_here.clear()
	if _strays > 0.0 and not _struck():
		for turn: float in [WAY_TURNS[1], WAY_TURNS[2], 0.0]:
			_from_here.append(way_on(ball, travel, turn, mouths[0]))
	_thin_out()


func _strayed(ball: Vector3, travel: Vector3, to: int) -> bool:
	var end := centre if wants_knock() else mouth(to)
	_end_age = _end_age + _ways_age if end.is_equal_approx(_way_end) else 0.0
	if _end_age == 0.0:
		_headed_from = Vector3.INF
	_way_end = end
	var flat := travel.slide(Vector3.UP)
	if _ways_age > 0.0:
		_turn = _turn.lerp((flat - _travel) / _ways_age, 1.0 - exp(-_ways_age / TURN_SMOOTH_S))
	_travel = flat
	var cruise := maxf(flat.length(), WAY_CRUISE)
	var missing := ((centre if wants_knock() else approach(to, ball)) - ball).slide(Vector3.UP).normalized() * cruise - flat
	_makes = _makes + _ways_age if missing.length() < HEADED * cruise or _turn.dot(missing.normalized()) > TURNS else 0.0
	# One that rolls along beside its way goes by the end; one that comes back to it does not.
	var past := (end - ball).slide(Vector3.UP).slide(flat.normalized()).length() if flat.length() > STILL_BELOW else INF
	var aims := missing.length() < BENDS * cruise if _turn.dot(missing.normalized()) > TURNS else missing.length() < HEADED * cruise and past < WIDE_M
	_aims = _aims + _ways_age if aims else 0.0
	_wide = false
	if not strikes_wide or _ways_on.is_empty() or _end_age < WIDE_AFTER_S or _strays > LOST_S:
		_headed_from = Vector3.INF
		return false
	if not _headed_from.is_finite() and missing.length() < HEADED * cruise:
		_headed_from = ball
	if _headed_from.is_finite():
		var line := (end - _headed_from).slide(Vector3.UP).normalized()
		var beside := (ball - _headed_from).slide(Vector3.UP).slide(line).length()
		_wide = beside > WIDE_M and beside < LOST_M
		if beside >= LOST_M:
			_headed_from = Vector3.INF
		elif _wide and _aims > MEANT_S and lets_back:
			_wide = false
			if _aims > BACK_S:
				_headed_from = ball
			return false
		if _wide:
			return true
	var off := _off_way(ball)
	return off < LOST_M and not (_makes > MEANT_S and (off < WIDE_M or _strays < BLINK_S or _makes > BACK_S))


static func _abreast(way: PackedVector3Array, ball: Vector3) -> int:
	var best := 0
	for i in way.size():
		if way[i].slide(Vector3.UP).distance_squared_to(ball.slide(Vector3.UP)) < way[best].slide(Vector3.UP).distance_squared_to(ball.slide(Vector3.UP)):
			best = i
	return best


# Its way no longer protects it from his own mark.
func _struck() -> bool:
	return _strays >= (WIDE_STRUCK_S if _wide else STRUCK_S)


func _sides(turn: float) -> Array:
	var first := _stray_side if _stray_side != 0.0 else turn
	return [first, -first]


# The places the ways lead over.
func lane() -> Array:
	return Array(_lane).map(func(at: Vector2) -> Vector3: return Vector3(at.x, centre.y, at.y))


func _thin_out() -> void:
	_lane.clear()
	for way in _ways_on + _from_here:
		for p in way:
			var at := Vector2(p.x, p.z)
			var apart := true
			for other in _lane:
				if other.distance_squared_to(at) < 5.0:
					apart = false
					break
			if apart:
				_lane.append(at)


func _off_lane(x: float, z: float) -> float:
	var at := Vector2(x, z)
	var least := INF
	for p in _lane:
		least = minf(least, p.distance_squared_to(at))
	return sqrt(least)


# A place for the next mark that leaves the way free: where the ball will be if that is off it, or else beside it, to one
# side and the other in turn. INF while there is none; then it waits.
func _beside_way(warden, ball: Vector3, lead: Vector3) -> Vector3:
	_look_on(warden, ball)
	var spots := [lead]
	for further in WAY_FURTHER:
		for sign: float in _sides(_side):
			for soon in WAY_BESIDE:
				var i := roundi(soon / WAY_TICK)
				for way in _ways_on:
					if i + 1 < way.size():
						var out := (way[i + 1] - way[i - 1]).normalized().cross(Vector3.UP) * sign
						spots.append(way[i] + out * (WAY_CLEAR + further))
	for at: Vector3 in spots:
		var from := Vector2(at.x - centre.x, at.z - centre.z).length()
		if from <= bowl.x - 4.0 and _off_course(at) >= WAY_CLEAR and rig.has_room(at):
			return Vector3(at.x, centre.y, at.z)
	return _elsewhere(ball)


# With no place beside the way: the one nearest to the ball in the rest of the bowl.
func _elsewhere(ball: Vector3) -> Vector3:
	var best := Vector3.INF
	for from in ELSEWHERE_M:
		for i in ELSEWHERE_TURNS:
			var at := centre + Vector3.BACK.rotated(Vector3.UP, TAU * i / ELSEWHERE_TURNS) * from
			if at.distance_squared_to(ball) < best.distance_squared_to(ball) and _off_lane(at.x, at.z) >= WAY_CLEAR + 1.0 and rig.has_room(at):
				best = at
	return best


# His machines keep to both sides of the way: they are sent to spots beside it and strike there, so it is a lane between
# blows. None stands on it. A blow that the way has turned into is broken off, and there are never more than MOST_RED.
func _spare_way(warden, ball: Vector3, delta: float) -> void:
	var foes := _bowl_foes(warden)
	_hear_crowd(foes, delta)
	if not _spares(warden):
		if _sent and _still >= STILL_S:
			_next_mark = minf(_next_mark, 0.0)
		_let_go(foes)
		if _still >= STILL_S and not warden.is_dead() and not warden.staggered():
			_close_in(foes, ball)
		return
	# The ball rolls again: none of them walks on into its way.
	for foe in _closing:
		if is_instance_valid(foe):
			foe.cancel_rally()
	_closing.clear()
	_ways_age += delta
	if _ways_age >= WAY_TICK:
		_look_on(warden, ball)
		if not _struck() and rig.take_up(func(at: Vector3) -> bool: return _off_course(at) < Rig.DANGER + Tuning.RADIUS, TAKEN_UP):
			_next_mark = 0.0
	var idle := []
	# A dive that has begun cannot be broken off, so it comes first.
	var red: int = rig.falls.size() + foes.filter(func(foe) -> bool: return foe.kind == DIVES and foe.is_telegraphing() and _in_sight(foe, ball)).size()
	for foe in foes:
		if _off_way(foe.global_position) < WAY_BODY and Enemy.is_ordinary_kind(foe.kind) \
				and not _lit_mouth_near(foe.global_position, CLEAR_MOUTH + 1.0).is_finite():
			foe.keep_off(_nearest(foe.global_position), WAY_BODY)
		# Its prop falls on the ball that runs into it, so it does not walk up to one that rolls.
		if foe.kind == "prop_crew" and not foe.is_telegraphing() and foe.global_position.distance_to(ball) < PROP_NEAR:
			foe.cancel_rally()
			foe.keep_off(ball, PROP_NEAR)
		if not foe.is_telegraphing():
			if _can_be_sent(foe):
				idle.append(foe)
			continue
		if foe.kind == DIVES:
			continue
		var mark = foe.telegraph()
		var counts := _in_sight(foe, ball)
		if (counts and red >= MOST_RED) or (mark != null and mark.has_method("gap_to") and _on_way(mark)):
			foe.break_attack()
		elif counts:
			red += 1
	if _way_new and sends_beside:
		_way_new = false
		# Where the way has turned to since it was sent, a machine does not begin a blow.
		for foe in idle:
			if _spot_taken(foe):
				_send_beside(foe)
	if not idle.is_empty() and sends_beside:
		_next_foe = (_next_foe + 1) % idle.size()
		_send_beside(idle[_next_foe])
	if red >= MOST_RED:
		AttackBudget.hold_new(QUIET_S)


# A rack is one: it is spoken to through the drone that leads it.
func _can_be_sent(foe) -> bool:
	return Enemy.is_ordinary_kind(foe.kind) and (foe.get("swarm") == null or foe.swarm.lead() == foe)


func _hear_crowd(foes: Array, delta: float) -> void:
	_crowd_quiet += delta
	var now := {}
	for foe in foes:
		if foe.is_telegraphing():
			now[foe.get_instance_id()] = true
			if not _striking.has(foe.get_instance_id()):
				_crowd_quiet = 0.0
				_lane_side = -_lane_side
	_striking = now


func _let_go(foes: Array) -> void:
	if _sent:
		_sent = false
		for foe in foes:
			foe.go_beside(Vector3.INF)


# A crew with a prop keeps to its mates and does not seek the ball, so one that was sent away does not come back by itself.
# It walks up to a ball that has stopped, and strikes there.
func _close_in(foes: Array, ball: Vector3) -> void:
	for foe in foes:
		if foe.kind != "prop_crew" or foe.is_rallying() or not foe.can_rally():
			continue
		var off: Vector3 = (foe.global_position - ball) * Vector3(1, 0, 1)
		if off.length() > PROP_NEAR and off.length() < PROP_FAR:
			foe.rally_to(_on_floor(ball + off.normalized() * (PROP_NEAR - 2.0)), off.length() / TO_POST)
			_closing.append(foe)


# The ball is in a tube or in the air. His machines go back to their places round the plate, and one that has been quiet
# strikes there, off the ways: the bowl the ball looks down on is not a calm one.
func _while_away(warden, delta: float) -> void:
	var foes := _bowl_foes(warden)
	_hear_crowd(foes, delta)
	if riding < 0 or not spares_way:
		_let_go(foes)
		return
	_gather(foes)
	var red: int = rig.falls.size()
	for foe in foes:
		if foe.is_telegraphing():
			red += 1
			if red > MOST_RED and foe.kind != DIVES:
				foe.break_attack()
	if red >= MOST_RED:
		AttackBudget.hold_new(QUIET_S)
	if _crowd_quiet < CROWD_DUE_S:
		_let_go(foes)
		return
	for foe in foes:
		if (foe.kind == "lamp_swarm" or SPOT_BLOW.has(foe.kind)) and not foe.is_telegraphing():
			var out: Vector3 = (foe.global_position - centre) * Vector3(1, 0, 1)
			if out.length() > GATHER_M[0] - 4.0:
				if SPOT_BLOW.has(foe.kind):
					foe.next_attack = SPOT_BLOW[foe.kind]
				_point_at(foe, foe.global_position + out.normalized().cross(Vector3.UP) * 9.0)


# Before he can be struck again they are back: round the plate, off the ways to the mouths.
func _gather(foes: Array) -> void:
	var idle := foes.filter(func(foe) -> bool: return _can_be_sent(foe) and foe.get("swarm") == null and foe.can_rally())
	if idle.is_empty():
		return
	_next_foe = (_next_foe + 1) % idle.size()
	var foe = idle[_next_foe]
	var best := Vector3.INF
	var here: Vector3 = foe.global_position
	for out_m in GATHER_M:
		for i in 8:
			var out := Vector3.BACK.rotated(Vector3.UP, TAU * (i + 0.5) / 8.0)
			var at := _on_floor(centre + out * out_m)
			var free := ways.all(func(way) -> bool: return absf((at - centre).dot(way.first.x)) > POST_OUT - 3.0 or (at - centre).dot(way.first.z) < 0.0) \
				and idle.all(func(other) -> bool: return other == foe or other.global_position.distance_to(at) > 6.0)
			if free and (not best.is_finite() or here.distance_squared_to(at) < here.distance_squared_to(best)):
				best = at
	if best.is_finite():
		foe.rally_to(best, here.distance_to(best) / TO_POST)


func _on_floor(at: Vector3) -> Vector3:
	return Vector3(at.x, centre.y + ((at - centre) * Vector3(1, 0, 1)).length_squared() * curve_of(bowl), at.z)


func _send_beside(foe) -> void:
	var rack = foe.get("swarm")
	var here: Vector3 = rack.centre if rack != null else foe.global_position
	var spot := Vector3.INF
	if SPOT_BLOW.has(foe.kind):
		spot = _lane_spot(here, LANE_REACH)
		if spot.is_finite():
			foe.next_attack = SPOT_BLOW[foe.kind]
	elif foe.kind == "prop_crew":
		# It strikes where it stands.
		var off := _off_lane(here.x, here.z)
		if off >= ALL_ROUND[foe.kind]:
			if off <= LANE_OUT.back():
				_point_at(foe, here.move_toward(_nearest(here), 2.0))
			else:
				foe.go_beside(Vector3.INF)
			return
	else:
		spot = _strip_from(here)
		if foe.kind == "lamp_swarm" and _off_lane(here.x, here.z) < ALL_ROUND[foe.kind]:
			foe.next_attack = "flash_beam"
	if spot.is_finite():
		_point_at(foe, spot)
		return
	if rack != null:
		# A dive cannot be held back for long: without a place it goes away from the way.
		_point_at(foe, here + ((here - _nearest(here)) * Vector3(1, 0, 1)).normalized() * STRIP_M * 0.6)
		return
	AttackBudget.clock_out(foe, NO_PLACE_S)
	var post := _lane_spot(here, INF, POST_OUT, true)
	if not post.is_finite():
		return
	foe.rally_to(post, here.distance_to(post) / TO_POST)
	_point_at(foe, post)


# The way runs over the spot it was sent to, or over the strip a rack dives along.
func _spot_taken(foe) -> bool:
	var spot: Vector3 = foe.target.beside
	if not spot.is_finite():
		return false
	if foe.get("swarm") == null:
		return SPOT_BLOW.has(foe.kind) and _off_lane(spot.x, spot.z) < LANE_SPOT
	var half: Vector3 = foe.swarm.centre.lerp(spot, 0.5)
	return minf(_off_lane(half.x, half.z), _off_lane(spot.x, spot.z)) < STRIP_CLEAR


func _point_at(foe, spot: Vector3) -> void:
	_sent = true
	if foe.get("swarm") == null:
		foe.go_beside(spot)
		return
	for drone in foe.swarm.alive():
		drone.go_beside(spot)


# Beside the way, ahead of the ball, on one side and the other in turn, no further than `reach` from `here`.
func _lane_spot(here: Vector3, reach: float, out_least := 0.0, walks := false) -> Vector3:
	var way := _ways_on[1] if _ways_on.size() > 1 else PackedVector3Array()
	for sign: float in _sides(_lane_side):
		for out_m in LANE_OUT:
			for soon in LANE_AHEAD:
				var i := roundi(soon / WAY_TICK)
				if i + 1 >= way.size():
					continue
				var at := way[i] + (way[i + 1] - way[i - 1]).normalized().cross(Vector3.UP) * sign * maxf(out_m, out_least)
				if Vector2(at.x - here.x, at.z - here.z).length() <= reach and _off_lane(at.x, at.z) >= LANE_SPOT and (not walks or _walks_round(here, at)):
					return _on_floor(at)
	return Vector3.INF


# A machine that goes to its post does not run across the way, where it would meet the ball.
func _walks_round(here: Vector3, at: Vector3) -> bool:
	var least := minf(_off_lane(here.x, here.z), WAY_BODY) - 1.0
	var steps := ceili(here.distance_to(at) / 3.0)
	for i in steps:
		var on := here.lerp(at, float(i + 1) / steps)
		if _off_lane(on.x, on.z) < least:
			return false
	return true


# Which way to strike along the floor from `here` so that the strip runs close by the way and does not cross it.
func _strip_from(here: Vector3) -> Vector3:
	var best := Vector3.INF
	var least := STRIP_NEAR
	for i in STRIP_TURNS:
		var along := Vector3.BACK.rotated(Vector3.UP, TAU * i / STRIP_TURNS)
		var near := INF
		var m := 0.0
		while m <= STRIP_M and near >= STRIP_CLEAR:
			near = minf(near, _off_lane(here.x + along.x * m, here.z + along.z * m))
			m += 3.0
		if near >= STRIP_CLEAR and near < least:
			least = near
			best = here + along * STRIP_M * 0.6
	return best


# What is drawn red counts, also where it does not strike yet.
func _on_way(mark) -> bool:
	for way in _ways_on + _from_here:
		for p in way:
			if mark.gap_to(p) <= 0.0:
				return true
	return false


# Whether he may lay a mark of his own now.
func _has_place(warden) -> bool:
	var ball: Vector3 = warden.target.shown_position()
	var due: bool = _crowd_quiet >= CROWD_DUE_S and _bowl_foes(warden).any(func(foe): return foe.global_position.distance_to(ball) < CROWD_NEAR)
	return red_up(warden) < MOST_RED - int(due)


# How much red is up in his bowl.
func red_up(warden) -> int:
	var ball: Vector3 = warden.target.shown_position()
	return rig.falls.size() + _bowl_foes(warden).filter(func(foe): return foe.is_telegraphing() and _in_sight(foe, ball)).size()


# A blow up on the far bank is not one of the reds round the ball.
func _in_sight(foe, ball: Vector3) -> bool:
	return ((foe.global_position - centre) * Vector3(1, 0, 1)).length() <= bowl.x + RIM_M or foe.global_position.distance_to(ball) < RIM_NEAR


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
func show_next() -> void:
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
				at = _beside_way(warden, ball, ball) if _has_place(warden) else Vector3.INF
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
	if distance > STILL_REACH:
		return
	_next_mark -= delta
	if _owes_roof:
		_second_roof(warden, ball)
	elif _next_mark <= 0.0 and distance < (STILL_REACH if _still >= STILL_S else ROLL_REACH) and (_left < 4 or lit >= 0) and not (clears_open and warden.staggered()):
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
	var stride := ((aim - centre) * Vector3(1, 0, 1)).limit_length(STILL_REACH if _still >= STILL_S else bowl.x - 4.0)
	aim = centre + stride
	if _spares(warden):
		if not _has_place(warden):
			return
		if not _struck():
			aim = _beside_way(warden, ball, aim)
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
		# It is the other half of the vent's blow, so the crowd's turn does not come between them.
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
	if _left == 4 and drops:
		_drop(warden, ball)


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
		if _age <= 0.55 and not _dropped:
			_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1, curve_of(bowl))
		if ball.distance_to(warden.global_position) <= TOUCH and warden.staggered():
			warden.fleet.combat.strike(warden, "ram", warden.target.body().linear_velocity.length())
		elif _age >= WINDOW:
			# A miss: the same answer calls again, lamps and knocks.
			_dropped = false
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
	_dropped = false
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
	_from_here.clear()
	_ways_age = INF
	_still = 0.0
	_ways_on.clear()
	_next_mark = 6.0 if left == 4 else 0.48
	_vent = left != 2
