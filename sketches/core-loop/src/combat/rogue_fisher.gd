extends "res://src/combat/rival.gd"

# It leaps along beside the ball on its own hook and fishes for it. A catch pulls the
# fisher, not the ball: it is dragged behind, through its own side and into walls. A hook
# that missed lies there on a tight rope, and coming near the low half of it is a catch too.
# When the ride is over the rope slings it ahead of the ball, where it lies open. Between
# casts it lifts whoever stands nearest, or its own boiler, and throws that.

const Rope := preload("res://src/combat/rival_rope.gd")
const Drawbar := preload("res://src/combat/rival_drawbar.gd")
const View := preload("res://src/combat/rival_view.gd")
const Aim := preload("res://src/combat/rival_aim.gd")

const FISH := {
	"leap_beats": 4.0, "beside": 15.0, "level": 5.0, "tries": 8, "looks": 3, "gave_up_beats": 1.5, "ahead": 12.0, "ahead_s": 1.2, "ahead_max": 34.0, "leap_max": 62.0, "leap_long": 78.0, "leap_speed": 37.0, "clears": 3.0, "comes_in_low": 0.6, "leap_longest": 3.6,
	"view_metres": [18.0, 26.0, 36.0], "view_degrees": [35.0, 48.0, 24.0], "stays_off": 32.0, "shortest": 8.0,
	"cast_beats": 3.0, "fly_beats": 1.0, "cast_radius": 5.5, "stuck_beats": 7.0, "swerve": 8.0, "grab": 6.0, "rope_height": 5.0, "snag": 5.0, "low_half": 0.45,
	"rope": 8.4, "aside": 6.8, "swing": 6.0, "swing_max": 20.0, "tow_seconds": 1.0, "sling_beats": 3.0, "sling_ahead": 1.0, "reel": 5.0, "reel_max": 40.0, "skid": 5.0, "slack_speed": 3.0, 
	"wall_speed": 7.0, "wall_damage": 4.5, "wall_hardest": 20.0, "snap_speed": 15.0, "friend_damage": 2.6, "own_share": 14.0,
	"lift_beats": 4.0, "throw_beats": 1.5, "lift_reach": 70.0, "throw_radius": 6.0, "steady_turn": 0.6, "steady_speed": 3.0, "steady_s": 0.3, "aim_longest": 1.4, "looks_again": 0.15, "tires": 3.0, "throw_reach": 105.0, "thrown_damage": 45.0, "thrown_clear": 14.0,
	# A stand further down the way: it leaves for it early enough to be there this long before the ball, and
	# no later than that it gives the stand up for the next. From the ball's edge a stand is clear_of off its line.
	"there_before": 2.2, "too_late": 1.2, "off_line": 45.0, "clear_of": 8.0,
	# So much room it leaves between its own side and a ride of the ball.
	"off_rides": 1.5,
	# Left behind: it hangs its head this long, its jib this far down, and only goes after a ball it can still catch up with.
	"slump_beats": 5.0, "droops": 0.3, "chases_to": 29.0,
	"open_beats": 7.0, "off_balance_beats": 7.0,
	"leave_beats": 3.0, "leave_metres": 70.0, "leave_seconds": 2.2, "gone_metres": 120.0, "leave_leaps": 4, "leave_hangs_s": 1.0,
}
# Its first blow of a run says who it is and what it does: while the ball comes, it slams its boiler down between
# itself and the ball's way. Crane, boiler and mark are in one picture, and a ball that keeps its line rolls past.
const FIRST_BESIDE_M := 9.0
# How long it warns, at the least and in whole beats at the most, and how long before the ball it lands.
const FIRST_WARNS_S := 1.3
const FIRST_BEATS := 6.0
const FIRST_BEFORE_S := 0.4
# For that it gets this far ahead of the ball, in seconds and in metres.
const FIRST_AHEAD_S := 3.4
const FIRST_AHEAD_MAX := 80.0
# So often it looks for a better place. Then it throws like ever after.
const FIRST_LEAPS := 2
const HOOK_REST := Vector3(0.0, 0.6, -6.9)
const JIB_TIP := Vector3(0.0, 3.1, -6.9)
# While the ball drags it the rope is made fast to a bar on its foot, not to its jib: whoever sees it sees a load
# on a line, and a ball that pulls it. Where that foot is on its body: down, and that is ahead once it lies.
const FOOT := Vector3(0.0, -3.3, 0.0)
# It lies on its back while it is dragged, low enough to be looked over: how far it leans, and how much it sinks.
const DRAGGED := 1.45
const DRAGGED_SINKS := 1.2
# So far on the other side of the ball's way, it stays there.
const SWINGS_OVER := 1.0
const REEL := 0.5
# Its lamp sits in its back between two plates, where the ball mostly does not see it. While it warns
# the lamp stands up here on the mast, over everything else, and is seen from every side.
const LAMP_UP := Vector3(0.0, 4.95, 0.4)
const LAMP_SIZE := Vector3(1.25, 1.25, 3.8)
const LAMP_RISES := 7.0

# It comes down with its weight: so long it stands before it may leap again. Its foot presses into the ground, it leans
# on in the way it flew, its jib dips and springs back, and the leaf that hangs from the jib swings through. The leaf
# hangs just over the ground, so it does not dip along.
const SETTLES_S := 0.42
const SETTLES := {"presses": 0.075, "sinks": 0.1, "leans": 0.09, "dips": 0.09, "swings": 0.34, "rests_s": 1.6}
const JIB_AT := Vector3(0.0, 3.16, 0.0)
const LEAF_HANGS := Vector3(0.0, -0.6, -6.9)
# From where it hangs to its lower edge, and how far that is over the ground.
const LEAF_LONG := 2.7
const LEAF_CLEARS := 0.2

# What it wears and loses, one piece to a good ram: size and place on its own body. None reaches
# past its solid base, or the ball would roll into it.
const WEARS := [
	{"size": Vector3(1.2, 1.1, 0.3), "at": Vector3(-1.25, -2.7, -1.8), "tint": Palette.BRASS},
	{"size": Vector3(1.2, 1.1, 0.3), "at": Vector3(1.25, -2.7, -1.8), "tint": Palette.BRASS},
	{"size": Vector3(1.2, 1.1, 0.3), "at": Vector3(-1.25, -2.7, 1.8), "tint": Palette.BRASS},
	{"size": Vector3(1.2, 1.1, 0.3), "at": Vector3(1.25, -2.7, 1.8), "tint": Palette.BRASS},
	{"size": Vector3(0.3, 1.8, 1.6), "at": Vector3(-1.3, -0.6, 0.0), "tint": Palette.SAND},
	{"size": Vector3(0.3, 1.8, 1.6), "at": Vector3(1.3, -0.6, 0.0), "tint": Palette.SAND},
	{"size": Vector3(1.6, 1.6, 0.3), "at": Vector3(0.0, 0.8, 1.4), "tint": Palette.SAND},
	{"size": Vector3(0.7, 0.7, 0.5), "at": Vector3(-0.8, 2.6, -1.2), "tint": Palette.BRASS},
	{"size": Vector3(0.7, 0.7, 0.5), "at": Vector3(0.8, 2.6, -1.2), "tint": Palette.BRASS},
	{"size": Vector3(1.9, 0.3, 1.9), "at": Vector3(0.0, 4.0, 0.4), "tint": Palette.VERDIGRIS},
]
const BOILER := {"radius": 1.1, "length": 2.8}
# While it waits: how far below its jib the boiler swings, how wide and how fast, and how much bigger.
const SWING := {"down": 18.5, "out": 10.0, "angle": 0.95, "seconds": 3.4, "size": 1.7}

# Straight away from the ball, or the nearest way past a ride.
const LEAVES_TO: Array[float] = [0.0, 40.0, -40.0, 80.0, -80.0]

enum Act { WAIT, LEAP, CAST, FLY, STUCK, TOW, LIFT, THROW, OPEN, LEAVE, AIM, STAND, SLUMP }

# What the rest of the game reads of each act: the same words every rogue answers with.
const READS := {
	Act.WAIT: State.STALK, Act.LEAP: State.STALK, Act.AIM: State.STALK, Act.CAST: State.WIND, Act.FLY: State.STRIKE, Act.STUCK: State.WEAK, Act.TOW: State.WEAK,
	Act.LIFT: State.WIND, Act.THROW: State.STRIKE, Act.OPEN: State.WEAK, Act.LEAVE: State.TURN, Act.STAND: State.STALK,
	Act.SLUMP: State.STALK,
}

var act := Act.WAIT
var catches := 0
# The nearest the ball came to the rope of the last cast.
var off_by := INF
var walls_hit := 0
var friends_hit := 0

var _beats_open := 6.0
var _airborne := false
var _leaps := 0
var _side := 1.0
var _mark := Vector3.ZERO
var _hook_at := Vector3.INF
var _hook_from := Vector3.ZERO
var _drag := Vector3.ZERO
var _ride := Vector3.ZERO
var _leap_s := 0.0
# How long ago it came down, and the way it flew.
var _down_s := INF
var _down_way := Vector3.FORWARD
var _flew := Vector3.ZERO
var _let_out := false
var _struck := {}
var _load: Node3D
var _load_layer := 0
var _boiler: MeshInstance3D
var _owed := false
var _went := false
var _look_in := 0.0
var _looked := 0
# How long the hook still hangs before it takes up something to throw.
var _gave_up := 0.0
var _flight_s := 0.0
var _throws := 0
# Its next blow is the first that this player sees of it.
var _introduces := false
var _waited := 0
# It came down on a stand ahead of the ball and lets it come.
var _is_ahead := false
var _steady := 0.0
var _heading := Vector3.ZERO
var _rope: Node3D
var _bar: Drawbar
var _swing_side := 1.0
var _sunk := 0.0
# The spot it has found for its next throw or cast, and how long that winds up.
var _aimed := {}
var _winds := 0.0
var _lamp_rest := Vector3.ZERO
var _dark_glass: StandardMaterial3D
var _lamp_up := 0.0
var _tilt := 0.0
# How far its jib hangs down, and whether that is drawn.
var _droop := 0.0
var _drooped := false
var _tilt_way := Vector3.FORWARD


func _begin(next: int) -> void:
	act = next as Act
	if next in [Act.CAST, Act.LIFT, Act.OPEN, Act.SLUMP]:
		_went = false
	_enter(int(READS[next]))
	weight = WEIGHT_OPEN if is_weak() else WEIGHT
	if is_weak():
		_open_up()


# Takes up one act at once, with its mark on the ground where it has one.
func begin_act(next: int) -> void:
	started = true
	_arrive()
	_begin(next)
	if next == Act.CAST or next == Act.LIFT:
		_commit()


func meet(which: int) -> void:
	super.meet(which)
	_introduces = which == 1


func take_up(kept: Dictionary) -> void:
	super.take_up(kept)
	_introduces = _introduces and kept.is_empty()


func lay_hook(at: Vector3) -> void:
	_hook_at = at


func hook_hangs() -> bool:
	return not _hook_at.is_finite()


func in_flight() -> bool:
	return _airborne


# It has just come down and takes the blow of its own weight.
func is_settling() -> bool:
	return not _airborne and _down_s < SETTLES_S


func _physics_process(delta: float) -> void:
	_update_flash(delta)
	_pose(delta)
	if not _in_play() or not is_instance_valid(target):
		_move(delta, Vector3.ZERO)
		return
	_clock += delta
	_down_s += delta
	_release_ball_under()
	_watch(delta)
	_watch_turns(delta)
	match act:
		Act.WAIT: _step_wait(delta)
		Act.STAND: _step_stand(delta)
		Act.LEAP: _step_leap(delta)
		Act.AIM: _step_aim(delta)
		Act.CAST: _step_cast(delta)
		Act.FLY: _step_fly(delta)
		Act.STUCK: _step_stuck(delta)
		Act.TOW: _step_tow(delta)
		Act.LIFT: _step_lift(delta)
		Act.THROW: _step_throw(delta)
		Act.OPEN: _step_open(delta, _beats_open)
		Act.LEAVE: _step_leave(delta)
		Act.SLUMP: _step_slump(delta)
	_draw_rope()


# It stands where it is met and swings its boiler over the edge, across the way the ball comes,
# to be seen from afar and against the ground below it.
func _step_wait(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	if _boiler == null:
		_hang_boiler(float(SWING.size))
	_hook_at = swings_at(_clock)
	_boiler.global_position = _hook_at + Vector3.DOWN * BOILER.length * float(SWING.size) * 0.5
	var ahead := stand_ahead()
	if ahead.is_finite() and seconds_ahead(ahead) <= (FIRST_AHEAD_S if _introduces else float(FISH.there_before)):
		_drop_load(false)
		_hook_at = Vector3.INF
		_begin(Act.LEAP)
		_leap(ahead, seconds_over(ahead))
		_is_ahead = true
	elif started:
		_mark = _hook_at
		_hook_from = _hook_at
		_drop_load(false)
		_hook_at = Vector3.INF
		_begin(Act.LEAP)


func swings_at(seconds: float) -> Vector3:
	var out := _flat_to_ball()
	out = out.normalized() if out.length() > 0.5 else -global_basis.z
	var angle := float(SWING.angle) * sin(TAU * seconds / float(SWING.seconds))
	var pivot := global_position + out * float(SWING.out) + Vector3.UP * (half_height + 3.0)
	return pivot + (Vector3.DOWN * cos(angle) + out.cross(Vector3.UP) * sin(angle)) * float(SWING.down)


# --- getting about: every step is a leap on the hook, on the beat ---

func _step_leap(delta: float) -> void:
	if not _airborne:
		_move(delta, Vector3.ZERO)
		_look_in -= delta
		if (is_on_floor() or _clock > beat()) and _look_in <= 0.0 and not is_settling():
			_is_ahead = false
			var spot := landing_spot()
			if not spot.is_finite():
				spot = stand_ahead()
				_is_ahead = spot.is_finite()
				_flight_s = 0.0 if _is_ahead else _flight_s
			if not spot.is_finite() and is_left_behind() and not _can_catch_up():
				_slump()
				return
			if not spot.is_finite() and not ball_in_reach():
				_flight_s = 0.0
				spot = _spot_behind()
			if spot.is_finite():
				_looked = 0
				_leap(spot, seconds_over(spot, _flight_s))
			elif _looked >= int(FISH.looks):
				# Nowhere to go that the player would see: it lets the hook hang, then throws from where it stands.
				_looked = 0
				_gave_up = float(FISH.gave_up_beats) * beat()
				# It has just looked: no second search before the throw.
				_went = true
				_arrive()
				_begin(Act.AIM)
				return
			else:
				_looked += 1
				_look_in = beat()
		if not _airborne and _look_in > 0.0:
			_whirl()
		return
	if not _fly_body(delta, _leap_s):
		return
	if not started:
		_begin(Act.STAND)
	elif not ball_in_reach():
		# A ball that keeps rolling away gets the next throw from behind, ahead of where it rolls.
		if can_throw_after():
			_arrive()
			_begin(Act.AIM)
		else:
			_begin(Act.LEAP)
	elif _goes_in_front():
		return
	elif _owed and ball_can_come(global_position, _ball()):
		_arrive()
		_owed = false
		_beats_open = FISH.off_balance_beats
		weak_windows += 1
		_begin(Act.OPEN)
	else:
		attacks += 1
		_arrive()
		if wants_to_throw():
			_begin(Act.AIM)
		else:
			_throws = 0
			if is_left_behind():
				_slump()
			elif not AttackBudget.at_peace() and _finds_a_spot(Act.CAST):
				begin_act(Act.CAST)
			else:
				_begin(Act.AIM)


# On its stand ahead before the fight may begin: it swings its hook until it may.
func _step_stand(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	_whirl()
	if started:
		_arrive()
		_begin(Act.AIM)


# The next stand its place has down the way the ball rolls that it still gets to before the ball does. INF without one.
func stand_ahead() -> Vector3:
	var v: Vector3 = target.planar_velocity()
	if v.length() < ROLLING:
		return Vector3.INF
	var best := Vector3.INF
	var soonest := INF
	var widest := 0.0
	for at in place.get("goes_ahead", []):
		var spot := _stand_at(Vector3(float(at[0]), 0.0, float(at[1])))
		var to := spot - _ball()
		var along := to.dot(v.normalized())
		var beside := absf(to.dot(v.normalized().cross(Vector3.UP)))
		if along <= 0.0 or beside > float(FISH.off_line) or beside - Tuning.RADIUS < float(FISH.clear_of) or not _gets_to(spot) or seconds_ahead(spot) < float(FISH.too_late) or not _clears_rides(spot, seconds_over(spot)):
			continue
		# Of two stands side by side the one further off the ball's line.
		if along < soonest - 5.0 or (along < soonest + 5.0 and beside > widest):
			soonest = along
			widest = beside
			best = spot
	return best


# How long before the ball it would stand there if it leapt now.
func seconds_ahead(spot: Vector3) -> float:
	var v: Vector3 = target.planar_velocity()
	return (spot - _ball()).dot(v.normalized()) / maxf(v.length(), 0.1) - seconds_over(spot)


func _gets_to(spot: Vector3) -> bool:
	var flat := Vector2(spot.x - global_position.x, spot.z - global_position.z).length()
	return flat / seconds_over(spot) <= float(FISH.leap_speed) + 0.5


# A ball that comes for it gets the hook after every throw. One that only rolls on gets two throws first.
func wants_to_throw() -> bool:
	return _throws < (1 if _comes() else 2)


func can_throw_after() -> bool:
	return not is_left_behind() and _flat_to_ball().length() <= float(FISH.throw_reach) and wants_to_throw() and (_is_ahead or not _comes())


func _comes() -> bool:
	var v: Vector3 = target.planar_velocity()
	return v.length() > 4.0 and v.normalized().dot(-_flat_to_ball().normalized()) > 0.6


# It swings its hook and waits for the ball to roll straight, so that the mark lies where the
# ball is going. A ball that keeps turning gets its throw all the same, only less true.
func _step_aim(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	if is_left_behind():
		_slump()
		return
	if _gave_up > 0.0:
		_gave_up -= delta
		_hook_at = Vector3.INF
		_clock = 0.0
		return
	_whirl()
	if not ball_in_reach() and not can_throw_after():
		_hook_at = Vector3.INF
		_begin(Act.LEAP)
	elif _introduces or _steady >= float(FISH.steady_s) or _clock >= float(FISH.aim_longest):
		if _goes_in_front():
			return
		_look_in -= delta
		if _look_in > 0.0:
			return
		# With a gate or a wall before every spot it does not throw yet, and in the end goes where it can.
		_look_in = float(FISH.looks_again)
		if not AttackBudget.at_peace() and _finds_a_spot(Act.LIFT):
			_look_in = 0.0
			_throws += 1
			begin_act(Act.LIFT)
		elif _clock >= float(FISH.tires):
			_look_in = 0.0
			_waited += 1
			_introduces = _introduces and _waited < FIRST_LEAPS
			_went = false
			_hook_at = Vector3.INF
			_begin(Act.LEAP)


# --- the ball has driven off and left it behind ---

# What it had lifted drops with a clang and it hangs on its crane, for whoever looks back.
func _slump() -> void:
	_drop_load(false)
	_clear_telegraph()
	_facts_end(true)
	_hook_at = Vector3.INF
	_gave_up = 0.0
	_begin(Act.SLUMP)
	clanked.emit(global_position)


# A ball that turns round or stops finds it at work again at once.
func _step_slump(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	_tilt_way = -_flat_to_ball().normalized()
	if not is_left_behind():
		_begin(Act.AIM if ball_in_reach() and not _unseen() else Act.LEAP)
	elif _clock >= _beat_of(FISH.slump_beats) and (_can_catch_up() or stand_ahead().is_finite()):
		_begin(Act.LEAP)


func _can_catch_up() -> bool:
	return target.planar_velocity().length() <= float(FISH.chases_to)


func _watch_turns(delta: float) -> void:
	var v: Vector3 = target.planar_velocity()
	var turned: float = absf(_heading.signed_angle_to(v, Vector3.UP)) if v.length() > 1.0 and _heading.length() > 1.0 else PI
	_heading = v
	# A ball that hardly moves is as easy to aim at as one that rolls straight.
	var straight: bool = v.length() < float(FISH.steady_speed) or (target.state.grounded and turned <= float(FISH.steady_turn) * delta)
	_steady = _steady + delta if straight else 0.0


# Where it comes down: beside and ahead of where the ball will be, always in the front of what
# the player sees and never between the camera and the ball. INF when no such place is near.
# Places a ball can roll to come first. From any other it may throw, but it does not open there.
func landing_spot() -> Vector3:
	# The further it goes and the higher the land between, the longer it flies, and the ball rolls on meanwhile.
	for more in [0.0, 1.0, 2.0]:
		_flight_s = (FISH.leap_beats + more) * beat()
		var spot := _spot_in(_flight_s, FISH.leap_max if more == 0.0 else FISH.leap_long)
		if spot.is_finite():
			return spot
	return Vector3.INF


# A place it comes down on within these seconds, and not before.
func _spot_in(seconds: float, reach: float) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var ball := PackPressure.predict(target, seconds)
	var from := View.eye(cam, _ball(), ball) if cam != null else ball
	var best := Vector3.INF
	var least := INF
	var tried := 0
	for want in _places_around(ball, cam):
		var spot := _within(want, reach)
		if seconds_over(spot, seconds) > seconds + 0.01:
			continue
		if not View.shows(cam, from, ball, spot) or not View.unhidden(cam, from, spot + Vector3.UP * half_height):
			continue
		if not View.shows(cam, from, ball, touches_down(spot, seconds)) or not _clears_rides(spot, seconds):
			continue
		var faults := 0.0
		if tried >= int(FISH.tries) or not ball_can_come(spot, ball):
			faults += 4.0
		tried += 1
		if absf(spot.y - half_height - ball.y) > float(FISH.level):
			faults += 2.0
		if is_crowded(spot):
			faults += 1.0
		if faults < least:
			least = faults
			best = spot
		if faults == 0.0:
			break
	return best


# The places it would like, best first.
func _places_around(ball: Vector3, cam: Camera3D) -> Array[Vector3]:
	var places: Array[Vector3] = []
	var v: Vector3 = target.planar_velocity()
	var out := global_position - _ball()
	out.y = 0.0
	if v.length() < 4.0:
		places.append(ball + (out.normalized() if out.length() > 0.5 else Vector3.BACK) * float(FISH.beside))
	else:
		var way := v.normalized()
		# Far enough ahead that the ball passes it while it winds up, in the player's sight.
		var lead := clampf(v.length() * (FIRST_AHEAD_S if _introduces else float(FISH.ahead_s)), float(FISH.ahead), FIRST_AHEAD_MAX if _introduces else float(FISH.ahead_max))
		var right := way.cross(Vector3.UP)
		_side = signf(out.dot(right)) if absf(out.dot(right)) > 2.0 else _side
		for share in [1.0, 0.7, 0.4]:
			for side in [_side, -_side]:
				places.append(ball + way * lead + right * side * float(FISH.beside) * share)
	if cam == null:
		return places
	var ahead := View.ahead(cam)
	var near_side := signf(out.dot(ahead.cross(Vector3.DOWN))) if out.length() > 0.5 else 1.0
	for metres in FISH.view_metres:
		for degrees in FISH.view_degrees:
			for side in [near_side, -near_side]:
				places.append(ball + ahead.rotated(Vector3.UP, deg_to_rad(float(degrees)) * side) * float(metres))
	return places


# Out of reach and no place in sight near enough: it follows, and stays well short of the ball.
func _spot_behind() -> Vector3:
	var way := PackPressure.predict(target, FISH.leap_beats * beat()) - global_position
	way.y = 0.0
	var far := way.length() - float(FISH.stays_off)
	if far <= float(FISH.shortest):
		return Vector3.INF
	var spot := _within(global_position + way.normalized() * far)
	return spot if _clears_rides(spot, seconds_over(spot)) else Vector3.INF


# Close by, but behind the player's back or in front of the lens.
func _unseen() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and ball_in_reach() and not View.shows(cam, View.eye(cam, _ball(), _ball()), _ball(), global_position)


# Once before each act it goes where it is seen.
func _goes_in_front() -> bool:
	if _went or not _unseen():
		return false
	_went = true
	_hook_at = Vector3.INF
	_begin(Act.LEAP)
	return true


func _within(spot: Vector3, reach: float = FISH.leap_max) -> Vector3:
	var step := spot - global_position
	step.y = 0.0
	return _stand_at(global_position + step.limit_length(reach))


# On the ground there, or beside the ride it would stand in the way of.
func _stand_at(spot: Vector3) -> Vector3:
	return _on_ground(_beside.call(spot, radius + float(FISH.off_rides)) if _beside.is_valid() else spot)


func _on_ground(spot: Vector3) -> Vector3:
	var rect: Rect2 = terrain.map().play_rect if terrain.has_method("map") else Rect2(-1e6, -1e6, 2e6, 2e6)
	var x := clampf(spot.x, rect.position.x, rect.end.x)
	var z := clampf(spot.z, rect.position.y, rect.end.y)
	return terrain.drop_point(x, z, half_height + 0.1)


# The ground itself, not where it would stand on it.
func _floor(spot: Vector3) -> Vector3:
	return _on_ground(spot) + Vector3.DOWN * (half_height + 0.1)


# How long the leap takes, in whole beats: longer and higher where the land between is in the way.
func seconds_over(to: Vector3, least := 0.0) -> float:
	var flat := Vector2(to.x - global_position.x, to.z - global_position.z).length()
	# However far it goes, it flies no faster: the player follows it with the eye.
	var seconds: float = maxf(least if least > 0.0 else FISH.leap_beats * beat(), flat / float(FISH.leap_speed))
	for k in range(1, 12):
		var t := k / 12.0
		var at := global_position.lerp(to, t)
		var over: float = terrain.height(at.x, at.z) + half_height + float(FISH.clears) - at.y
		# Near its ends an arc is low whatever its height.
		if over > 0.0 and t > 0.1 and t < 0.9:
			seconds = maxf(seconds, sqrt(2.0 * over / (GRAVITY * t * (1.0 - t))))
	return minf(ceilf(seconds / beat() - 0.01) * beat(), float(FISH.leap_longest))


# Where a flight to this place really ends: a slab, a deck or a slope can meet its body a few metres before.
# The ground's own height does not know them, and a line down its middle passes beside an edge its body lands on.
# Flown tick by tick it comes in lower than on paper, so an edge it would only just clear counts as met.
func touches_down(to: Vector3, seconds: float) -> Vector3:
	return _meets(to, seconds, 0.9, 1)


# From this share of the way on, in so many straight pieces: where it meets something, or `to`.
func _meets(to: Vector3, seconds: float, from: float, pieces: int) -> Vector3:
	var high := _on_the_arc(to, seconds, from)
	for k in range(1, pieces + 1):
		var next := to if k == pieces else _on_the_arc(to, seconds, lerpf(from, 1.0, float(k) / pieces))
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = _shape.shape
		query.transform = Transform3D(_shape.global_basis, high + _shape.global_position - global_position)
		query.motion = next - high
		query.collision_mask = Hitscan.WORLD
		var share := get_world_3d().direct_space_state.cast_motion(query)[0]
		if share < 1.0:
			return high + query.motion * share
		high = next
	return to


func _on_the_arc(to: Vector3, seconds: float, t: float) -> Vector3:
	return global_position.lerp(to, t) + Vector3.UP * (GRAVITY * seconds * seconds * 0.5 * t * (1.0 - t) - float(FISH.comes_in_low))


# Its way down does not end on the wall of a ride of the ball's: over the second half of the leap it meets no wall there.
func _clears_rides(to: Vector3, seconds: float) -> bool:
	if not _beside.is_valid():
		return true
	var meets := _meets(to, seconds, 0.5, 5)
	return (_beside.call(meets, radius) as Vector3).is_equal_approx(meets)


func _leap(to: Vector3, seconds: float) -> void:
	var way := to - global_position
	velocity = Vector3(way.x / seconds, way.y / seconds + GRAVITY * seconds * 0.5, way.z / seconds)
	# On its way out it takes its hook along.
	_hook_at = Vector3.INF if leaving else to + Vector3.UP * 1.0
	goes_to = to
	if not leaving:
		_make_room(to)
	_airborne = true
	_flew = velocity
	_leap_s = seconds
	_clock = 0.0
	_pass_through(true)


# True on the tick it lands. The ball passes through a body in the air.
func _fly_body(delta: float, seconds: float) -> bool:
	velocity.y -= GRAVITY * delta
	move_and_slide()
	if (not is_on_floor() or _clock < seconds * 0.4) and _clock < seconds + 1.0:
		return false
	_airborne = false
	goes_to = Vector3.INF
	_hook_at = Vector3.INF
	_down_s = 0.0
	_down_way = Vector3(_flew.x, 0.0, _flew.z).normalized() if _flew.length() > 1.0 else -_flat_to_ball().normalized()
	velocity = Vector3.ZERO
	_pass_through(false)
	_rescue()
	if _reaction_bus != null and _reaction_bus.has_signal("world_fact"):
		_reaction_bus.world_fact.emit("rogue_lands", global_position + Vector3.DOWN * half_height)
	return true


func _pass_through(on: bool) -> void:
	for id in _feet:
		shape_owner_set_disabled(id, on)
	if target.get("exceptions") == null:
		return
	if on:
		_let_out = false
		target.exceptions.hold(self)
	elif not _airborne and not target.exceptions.clear_of(self):
		# A ball it came down on still has to pass out under its jib and leaf, not only its tower.
		_let_out = true
	else:
		_let_out = false
		target.exceptions.release(self)


func _release_ball_under() -> void:
	if not _let_out or _airborne or target.get("exceptions") == null:
		return
	var flat := _flat_to_ball()
	if target.exceptions.clear_of(self) and (flat.length() > hull_reach() + Tuning.RADIUS + 0.5 or flat.dot(target.planar_velocity()) <= 0.0):
		_let_out = false
		target.exceptions.release(self)


# --- the cast ---

func _commit() -> void:
	var casting := act == Act.CAST
	attack = String(row.attacks[0 if casting else 1])
	if _aimed.is_empty() and not _finds_a_spot(act):
		_aimed = {"at": PackPressure.predict(target, _warns_for(act)), "seconds": _warns_for(act)}
	var seconds := float(_aimed.seconds)
	var at: Vector3 = _aimed.at
	_aimed = {}
	_winds = seconds - _beat_of(FISH.fly_beats if casting else FISH.throw_beats)
	AttackBudget.claim(self, seconds)
	var ring := _commit_ring(Threat.Type.PROJECTILE, at, FISH.cast_radius if casting else FISH.throw_radius, 5.0,
		Palette.BRASS if casting else Palette.HAZARD)
	_mark = ring.center
	_facts_manage(telegraph())
	if not _atk.is_empty():
		_atk["row"] = String(ATTACK_IDS.get(attack, _atk.get("row", "")))
	if not casting:
		_take_up()


# From the first of the mark to the blow.
func _warns_for(next: int) -> float:
	return _wind_time(FISH.cast_beats) + _beat_of(FISH.fly_beats) if next == Act.CAST else _wind_time(FISH.lift_beats) + _beat_of(FISH.throw_beats)


func _finds_a_spot(next: int) -> bool:
	if next == Act.LIFT and _introduces:
		_aimed = _first_spot()
		return not _aimed.is_empty()
	_aimed = Aim.find(get_viewport().get_camera_3d(), get_world_3d().direct_space_state, terrain, target, _warns_for(next),
		FISH.cast_radius if next == Act.CAST else FISH.throw_radius)
	return not _aimed.is_empty()


# Whether the player sees it stand there now.
func is_in_sight() -> bool:
	var cam := get_viewport().get_camera_3d()
	var top := global_position + Vector3.UP * half_height
	return cam == null or (cam.is_position_in_frustum(top) and View.unhidden(cam, cam.global_position, top))


# Where its first blow lands and in how long. Empty while the player would not see all of it.
func _first_spot() -> Dictionary:
	if not is_in_sight():
		return {}
	var longest := _beat_of(FIRST_BEATS)
	var seconds := longest
	var v: Vector3 = target.planar_velocity()
	var out := global_position - _ball()
	out.y = 0.0
	var beside := out.normalized()
	var from := _ball()
	if v.length() >= ROLLING:
		var way := v.normalized()
		var along := out.dot(way)
		seconds = minf(longest, along / v.length() - FIRST_BEFORE_S)
		beside = (out - way * along).normalized()
		from += way * along
	if seconds < FIRST_WARNS_S:
		return {}
	var at := from + beside * FIRST_BESIDE_M
	at.y = terrain.height(at.x, at.z)
	var cam := get_viewport().get_camera_3d()
	if cam != null and not View.unhidden(cam, cam.global_position, at + Vector3.UP * Aim.FALLS_UP):
		return {}
	return {"at": at, "seconds": seconds}


func _beat_of(beats: float) -> float:
	return beats * beat()


func _wind_time(beats: float) -> float:
	return maxf(1.2, _beat_of(beats))


func _step_cast(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	_fill(_clock / (_winds + _beat_of(FISH.fly_beats)))
	_whirl()
	if _clock >= _wind_time(FISH.cast_beats):
		_hook_from = _hook_at
		_begin(Act.FLY)
		_facts_phase(PHASE_STRIKE)


# The hook goes round over its head, faster and wider until it lets go.
func _whirl() -> void:
	var t := _clock / _wind_time(FISH.cast_beats)
	var turn := t * t * TAU * 3.0
	var wide := lerpf(1.5, 5.0, t) * site_scale
	_hook_at = global_position + Vector3(cos(turn) * wide, half_height + 2.5, sin(turn) * wide)


func _step_fly(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	var t := clampf(_clock / _beat_of(FISH.fly_beats), 0.0, 1.0)
	_fill((_winds + _clock) / (_winds + _beat_of(FISH.fly_beats)))
	# In the air it swerves after a ball that turned off a little. It costs the ball nothing.
	var off := _ball() - _mark
	off.y = 0.0
	var lands := _mark + off.limit_length(float(FISH.swerve))
	# Near the ball it comes down at the ball's own height, be that a ledge or a hop.
	var beside := Vector2(_ball().x - lands.x, _ball().z - lands.z).length() <= float(FISH.grab)
	lands.y = _ball().y if beside else _on_ground(lands).y - half_height
	_hook_at = _hook_from.lerp(lands, t) + Vector3.UP * sin(PI * t) * 5.0
	if t < 1.0:
		return
	var shown := telegraph()
	_hook_at = lands
	off_by = off_the_rope()
	var caught: bool = (shown != null and shown.contains(_ball())) or off_by <= float(FISH.grab)
	_clear_telegraph()
	if caught:
		_catch()
	else:
		open_or_follow(Act.STUCK)


# --- it has caught something heavier than itself ---

func _catch() -> void:
	catches += 1
	weak_windows += 1
	_drag = Vector3.ZERO
	_struck.clear()
	_tilt_way = global_position.direction_to(_ball())
	_pass_through(true)
	_begin(Act.TOW)
	_tell("rogue_towed")


func _step_tow(delta: float) -> void:
	var ball := _ball()
	_hook_at = ball
	_drag.y -= GRAVITY * delta
	var flat := Vector3(_drag.x, 0.0, _drag.z)
	if is_on_floor() or test_move(global_transform, Vector3.DOWN * 0.3):
		flat = flat.move_toward(Vector3.ZERO, float(FISH.skid) * delta)
	_drag = Vector3(flat.x, _drag.y, flat.z)
	var line := ball - global_position
	var over := line.length() - float(FISH.rope)
	_ride = _drag
	if over > 0.0:
		var way := line.normalized()
		var lag: float = (target.state.velocity as Vector3).dot(way) - _drag.dot(way)
		_drag += way * maxf(lag, 0.0)
		# The winch takes the rope in on top of that, and leaves no speed behind.
		_ride = _drag + way * minf(over * float(FISH.reel), float(FISH.reel_max))
	_ride += _swings_out(ball)
	velocity = _ride
	move_and_slide()
	_drag += velocity - _ride
	_tilt_way = line.normalized() if line.length() > 0.1 else _tilt_way
	_hit_friends()
	if act != Act.TOW:
		return
	if _hit_wall(_ride):
		return
	if _clock >= float(FISH.tow_seconds):
		_tears()
		_sling()


# The rope is no match for the ball. It parts between the two, and both ends fly back.
func _tears() -> void:
	_rope.tear()
	if _reaction_bus != null and _reaction_bus.has_signal("world_fact"):
		_reaction_bus.world_fact.emit("rope_torn", (hitch() + _ball()) * 0.5)


# Straight behind the ball is where the eye is, and there nobody sees the load. So it swings out like a
# trailer, to the side it is on already, and trails there.
func _swings_out(ball: Vector3) -> Vector3:
	var way: Vector3 = target.planar_velocity()
	if way.length() < float(FISH.slack_speed):
		return Vector3.ZERO
	var across := way.normalized().cross(Vector3.UP)
	var out := (global_position - ball).dot(across)
	if absf(out) > SWINGS_OVER:
		_swing_side = signf(out)
	return across * _swing_side * clampf((float(FISH.aside) - out * _swing_side) * float(FISH.swing), 0.0, float(FISH.swing_max))


# The rope has torn, and what pulled at it slings the crane over the ball. It comes down in the ball's way,
# a second before the ball is there, and lies open.
func _sling() -> void:
	var seconds: float = FISH.sling_beats * beat()
	var ball := PackPressure.predict(target, seconds)
	var to := _within(PackPressure.predict(target, seconds + float(FISH.sling_ahead)))
	var cam := get_viewport().get_camera_3d()
	# Straight ahead of a rolling ball is no place that hides the way it came. For a slow one it is.
	if cam != null and (to - ball).dot(View.ahead(cam)) < View.OFF_LINE or not ball_can_come(to, ball):
		to = landing_spot()
		seconds = _flight_s
	if not to.is_finite():
		_let_go(FISH.off_balance_beats)
		return
	_owed = true
	_begin(Act.LEAP)
	_leap(to, seconds_over(to, seconds))


# A wall takes what speed goes into it. A hard one ends the ride.
func _hit_wall(before: Vector3) -> bool:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var n := hit.get_normal()
		if n.y > 0.6:
			continue
		var into := -before.dot(n)
		if into < float(FISH.wall_speed):
			continue
		walls_hit += 1
		if _reaction_bus != null and _reaction_bus.has_signal("enemy_walled"):
			_reaction_bus.enemy_walled.emit(self, hit.get_position(), n, into)
		_drag = before.bounce(n) * 0.35
		hurt_on_wall(into)
		if act == Act.TOW and into >= float(FISH.snap_speed):
			_let_go(FISH.open_beats)
		return true
	return false


func hurt_on_wall(into: float) -> void:
	_hurt_itself(minf(into, float(FISH.wall_hardest)) * float(FISH.wall_damage))


func _hit_friends() -> void:
	var speed := _ride.length()
	if speed < float(FISH.wall_speed):
		return
	for other in get_tree().get_nodes_in_group("enemy"):
		if other == self or _struck.has(other.get_instance_id()) or not _is_near(other):
			continue
		_struck[other.get_instance_id()] = true
		friends_hit += 1
		if other.has_method("knock"):
			other.knock(_ride + Vector3.UP * speed * 0.3, speed)
		_strike_body(other, speed * float(FISH.friend_damage))
		_hurt_itself(float(FISH.own_share))
		if act != Act.TOW:
			return


func _is_near(other: Node3D) -> bool:
	var wide = other.get("radius")
	return global_position.distance_to(other.global_position) <= radius + (float(wide) if wide != null else 1.0) + 0.8


func _let_go(open: float) -> void:
	_beats_open = open
	_hook_at = Vector3.INF
	_pass_through(false)
	velocity = Vector3.ZERO
	_knock = Vector3(_drag.x, 0.0, _drag.z) * 0.6
	_begin(Act.OPEN)


func _step_open(delta: float, beats: float) -> void:
	_move(delta, Vector3.ZERO)
	if _had_its_chance(delta, _beat_of(beats)):
		_owed = _in_reach < 1.0
		_hook_at = Vector3.INF
		_begin(Act.LEAP)


# It never opens behind the ball's back or where no ball gets to: it leaps to a better place first.
func open_or_follow(next: int) -> void:
	if ball_in_reach() and ball_can_come(global_position, _ball()):
		weak_windows += 1
		_begin(next)
		return
	_owed = true
	_hook_at = Vector3.INF
	_begin(Act.LEAP)


# The hook lies there on its rope: a ball near the hook or the low half of the rope is a catch.
func _step_stuck(delta: float) -> void:
	off_by = minf(off_by, off_the_rope())
	if off_by <= float(FISH.snag):
		_catch()
	else:
		_step_open(delta, FISH.stuck_beats)


# How far the ball is beside the hook and the low half of its rope, in metres.
func off_the_rope() -> float:
	if not _hook_at.is_finite():
		return INF
	var ball := _ball()
	var line := _hook_at - global_position
	var flat := Vector3(line.x, 0.0, line.z)
	var to := ball - global_position
	to.y = 0.0
	var along := clampf(to.dot(flat) / maxf(flat.length_squared(), 0.01), float(FISH.low_half), 1.0)
	var off := ball - (global_position + line * along)
	return Vector2(off.x, off.z).length() if absf(off.y) <= float(FISH.rope_height) else INF


# A good ram into the wind-up spoils it.
func _rammed_well() -> void:
	if act != Act.CAST and act != Act.LIFT:
		return
	_drop_load(false)
	_clear_telegraph()
	_facts_end(true)
	_hook_at = Vector3.INF
	_beats_open = FISH.off_balance_beats
	_begin(Act.OPEN)


# --- it lifts whoever is nearest ---

func _take_up() -> void:
	_load = null
	if _introduces:
		_hang_boiler(float(SWING.size))
		return
	var nearest := float(FISH.lift_reach)
	for other in get_tree().get_nodes_in_group("enemy"):
		# A machine that stands out wears a part the player hunts for: it is nobody's thing to throw.
		if other == self or not other is CharacterBody3D or not is_ordinary_kind(String(other.get("kind"))) or other.stands_out or other.is_dead():
			continue
		var gap := global_position.distance_to(other.global_position)
		if gap < nearest:
			nearest = gap
			_load = other
	if _load == null:
		_hang_boiler(1.0)
		return
	_load.break_attack()
	_load.set_physics_process(false)
	_load_layer = _load.collision_layer
	_load.collision_layer = 0
	if target.get("exceptions") != null:
		target.exceptions.hold(_load)


func _hang_boiler(size: float) -> void:
	_boiler = MeshInstance3D.new()
	_boiler.mesh = _cylinder_mesh(BOILER.radius * size, BOILER.length * size)
	_boiler.material_override = _dress_painted(Palette.solid(Palette.RUST), 1.8)
	_boiler.top_level = true
	add_child(_boiler)
	_boiler.global_position = global_position + Vector3.UP * half_height


func _step_lift(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	if is_left_behind():
		_slump()
		return
	_fill(_clock / (_winds + _beat_of(FISH.throw_beats)))
	_whirl()
	_carry()
	if _clock >= _winds:
		_hook_from = _hook_at
		_begin(Act.THROW)
		_facts_phase(PHASE_STRIKE)


func _step_throw(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	var t := clampf(_clock / _beat_of(FISH.throw_beats), 0.0, 1.0)
	_fill((_winds + _clock) / (_winds + _beat_of(FISH.throw_beats)))
	_hook_at = _hook_from.lerp(_mark, t) + Vector3.UP * sin(PI * t) * 7.0
	_carry()
	if t < 1.0:
		return
	var shown := telegraph()
	var hit: bool = shown != null and shown.contains(_ball())
	if hit:
		_land(way_off(_mark))
	_drop_load(true, hit)
	_introduces = false
	_clear_telegraph()
	_beats_open = FISH.off_balance_beats
	open_or_follow(Act.OPEN)


func _carry() -> void:
	if _boiler != null:
		_boiler.global_position = _boiler.global_position.lerp(_hook_at + Vector3.DOWN * BOILER.length * 0.5, 0.35)
	if is_instance_valid(_load) and not _load.is_dead():
		_load.global_position = _load.global_position.lerp(_hook_at + Vector3.DOWN, 0.35)
	else:
		_load = null


# What it carries just now, if that is one of the others.
func carries() -> Node3D:
	return _load if is_instance_valid(_load) else null


# A machine that hits the ball breaks on it. One that lands beside it is thrown clear.
func _drop_load(landed: bool, hit := false) -> void:
	if _boiler != null:
		var way := (_mark - _hook_from) if landed else Vector3.ZERO
		way.y = 0.0
		Scrap.throw_off(world_root, terrain, _boiler.mesh, _boiler.material_override, _boiler.global_transform, way.limit_length(9.0) + Vector3.UP * 4.0)
		_boiler.queue_free()
		_boiler = null
	var body := _load
	_load = null
	if not is_instance_valid(body):
		return
	# It comes down where the ball is. Until the two are clear of each other the ball rolls through.
	if target.get("exceptions") != null:
		target.exceptions.release(body)
	if body.is_dead():
		return
	body.set_physics_process(true)
	body.collision_layer = _load_layer
	if not landed:
		return
	_strike_body(body, float(FISH.thrown_damage))
	if hit:
		body.take_damage(body.hp + 1.0)
	var clear: Vector3 = body.global_position - _ball()
	clear.y = 0.0
	body.knock(clear if clear.length() > 0.1 else -_flat_to_ball(), float(FISH.thrown_clear))


# --- it gets away ---

func _start_leaving() -> void:
	# Sent home in mid-leap it comes down where it was going, not on what is below.
	var flown := _clock if _airborne and sent_home else -1.0
	_drop_load(false)
	_clear_telegraph()
	_facts_end(true)
	if flown < 0.0:
		_pass_through(false)
		_airborne = false
	_leaps = 0
	_hook_at = Vector3.INF
	_tilt_way = -_flat_to_ball().normalized()
	_begin(Act.LEAVE)
	if flown >= 0.0:
		_clock = flown
	if _reaction_bus != null and _reaction_bus.has_signal("world_fact"):
		_reaction_bus.world_fact.emit("rogue_gives_up", global_position)
	_tell("rogue_left")


func fight_on() -> bool:
	if _airborne or not super.fight_on():
		return false
	_begin(Act.LEAP)
	return true


func _step_leave(delta: float) -> void:
	if _airborne:
		if _fly_body(delta, _leap_s):
			_leaps += 1
			_clock = _beat_of(FISH.leave_beats) - beat()
			if sent_home:
				if _unwatched():
					gone()
			elif _leaps >= int(FISH.leave_leaps) or _flat_to_ball().length() > float(FISH.gone_metres):
				gone()
		return
	_move(delta, _out_of_the_way() if sent_home and not is_settling() else Vector3.ZERO)
	if sent_home and is_home() or is_settling():
		return
	# Before its first leap it hangs its head long enough to be seen.
	var waits := beat() if sent_home else _beat_of(FISH.leave_beats)
	if _clock >= (maxf(waits, float(FISH.leave_hangs_s)) if _leaps == 0 else waits) and not is_flung():
		if sent_home:
			_leap_home()
			return
		var out := -_flat_to_ball()
		out = out.normalized() if out.length() > 0.5 else global_basis.z
		for degrees in LEAVES_TO:
			var spot := _stand_at(global_position + out.rotated(Vector3.UP, deg_to_rad(degrees)) * float(FISH.leave_metres))
			var seconds := maxf(FISH.leave_seconds, seconds_over(spot))
			if _clears_rides(spot, seconds) or degrees == LEAVES_TO[-1]:
				_leap(spot, seconds)
				break


# Home, or a leap nearer to it, over what stands in the way or past it: a machine that flies into a wall slides along it.
func _leap_home() -> void:
	var straight := way_home(FISH.leave_metres)
	var first := Vector3.INF
	for degrees in WAYS_ROUND:
		var spot := _on_ground(global_position + straight.rotated(Vector3.UP, deg_to_rad(degrees)) * float(FISH.leave_metres))
		if first == Vector3.INF:
			if place.has("at") and Vector2(place.at[0] - global_position.x, place.at[1] - global_position.z).length() < float(FISH.leave_metres):
				spot = _on_ground(Vector3(float(place.at[0]), 0.0, float(place.at[1])))
			first = spot
		elif not _leaves_room(spot):
			continue
		for seconds in [maxf(FISH.leave_seconds, seconds_over(spot)), float(FISH.leap_longest)]:
			if _flies_free(spot, seconds):
				_leap(spot, seconds)
				return
	_leap(first, maxf(FISH.leave_seconds, seconds_over(first)))


# Whether nothing built stands in the arc of a leap, up to where it comes down.
func _flies_free(to: Vector3, seconds: float) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape.shape
	query.collision_mask = Hitscan.WORLD
	var from := global_position + Vector3.UP
	for k in range(1, 13):
		var t := k / 13.0
		var next := global_position.lerp(to, t) + Vector3.UP * (GRAVITY * seconds * seconds * 0.5 * t * (1.0 - t))
		query.transform = Transform3D(_shape.global_basis, from + _shape.global_position - global_position)
		query.motion = next - from
		if space.cast_motion(query)[0] < 1.0:
			return false
		from = next
	return true


func _die() -> void:
	_drop_load(false)
	super._die()


func _exit_tree() -> void:
	# Its own boiler goes with it, only a body it holds is set down.
	_boiler = null
	_drop_load(false)
	super._exit_tree()


# --- hits it deals and takes go through the one door every hit uses ---

func _strike_body(body: Node3D, amount: float) -> void:
	var world = world_root.get_node_or_null("World") if world_root != null else null
	if world != null and world.get("ctx") != null and world.ctx.spawner != null:
		world.ctx.spawner.strike(body, "flail", amount, "", "flail")


func _hurt_itself(amount: float) -> void:
	_strike_body(self, amount)


func _tell(moment: String) -> void:
	if _reaction_bus != null and _reaction_bus.has_signal("moment_seen"):
		_reaction_bus.emit_signal("moment_seen", moment, {"by": kind})


# --- the look ---

func _build_body() -> void:
	super._build_body()
	_lamp_rest = _core.position
	_dark_glass = _dress_painted(Palette.solid(Palette.CHARCOAL), 1.6)
	for wear in WEARS:
		_loose.append(_box(wear.size, wear.at, _dress_painted(Palette.solid(wear.tint), 1.6)))


# It burns from the first of the mark until what it threw is down.
func lamp_burns() -> bool:
	return telegraph() != null and act in [Act.CAST, Act.FLY, Act.LIFT, Act.THROW]


# It has given up or goes home: its jib hangs, its hook is still and its lamp is out. It is no danger now.
func hangs_its_head() -> bool:
	return act == Act.SLUMP or (act == Act.LEAVE and not _airborne)


func _show_core() -> void:
	super._show_core()
	if leaving:
		_core.scale = Vector3.ONE
		_core.material_override = _dark_glass
	_core.position = _lamp_rest.lerp(LAMP_UP, _lamp_up)
	if lamp_burns():
		_core.scale = LAMP_SIZE
		_core.material_override = _wind_material(1.0)


func _pose_model(delta: float, blend: float) -> void:
	super._pose_model(delta, blend)
	_lamp_up = move_toward(_lamp_up, 1.0 if lamp_burns() else 0.0, LAMP_RISES * delta)
	_tilt = lerpf(_tilt, DRAGGED if act == Act.TOW else 0.0, blend)
	_droop = lerpf(_droop, float(FISH.droops) if hangs_its_head() else 0.0, blend)
	var reel := REEL * sin(PI * _lean) if act != Act.TOW else 0.0
	_sunk = lerpf(_sunk, DRAGGED_SINKS if act == Act.TOW else 0.0, blend)
	_body.basis = (_leaning(_tilt_way, -_tilt) * _leaning(_lean_way, reel) * _leaning(_down_way, float(SETTLES.leans) * _settles(0.0)) * _pressed()).scaled(Vector3.ONE * site_scale)
	_pose_settling()
	if act == Act.TOW or (_down_s > float(SETTLES.rests_s) + 0.1 and _thrown_s >= ROCKS_S):
		_body.position = Vector3.DOWN * _sunk * site_scale
	# Once the body leans as it is drawn, or the hook would hang beside its rope.
	if _hook_at.is_finite():
		_bone("Hook", _rig.global_transform.affine_inverse() * _hook_at - HOOK_REST)
	# On the ball the hook is no more than the end of the rope.
	_rig.set_bone_pose_scale(_bones["Hook"], Vector3.ONE * (0.001 if act == Act.TOW else 1.0))


# How far it gives, 1 at the most, with a part that hangs a little behind: down fast, back slower, and once more a little.
func _settles(behind_s: float) -> float:
	var s := _down_s - behind_s
	if s <= 0.0 or s > float(SETTLES.rests_s):
		return 0.0
	return smoothstep(0.0, 0.07, s) * exp(-4.5 * s) * (1.35 * cos(7.5 * s) if not MotionPrefs.reduced_motion else 1.0)


# Its tower presses together over its foot.
func _pressed() -> Basis:
	var by := float(SETTLES.presses) * _settles(0.0)
	return Basis.from_scale(Vector3(1.0 + by * 0.35, 1.0 - by, 1.0 + by * 0.35))


func _pose_settling() -> void:
	# It is put back where it stands once, when it has come to rest.
	var droops := _droop > 0.002
	if _down_s > float(SETTLES.rests_s) + 0.1 and not droops and not _drooped:
		return
	_drooped = droops
	var gives := _settles(0.0)
	var foot := Vector3.DOWN * half_height
	_body.position = foot - _leaning(_down_way, float(SETTLES.leans) * gives) * _pressed() * foot + Vector3.DOWN * float(SETTLES.sinks) * maxf(0.0, gives)
	var capsule := _shape.shape as CapsuleShape3D
	capsule.height = maxf(half_height * 2.0 * _pressed().y.y, radius * 2.0 + 0.01)
	_shape.position.y = capsule.height * 0.5 - half_height
	var dip := Quaternion(Vector3.RIGHT, -float(SETTLES.dips) * _settles(0.03) - _droop)
	_bone("Jib", Vector3.ZERO, dip)
	var tip := HOOK_REST - JIB_AT
	var sunk := dip * tip - tip
	var swing := Quaternion(Vector3.RIGHT, float(SETTLES.swings) * _settles(0.12) * signf(-global_basis.z.dot(_down_way) + 0.001))
	# From a jib that hangs down the leaf comes to stand on the ground, and its top sinks on with the hook, towards the crane.
	var lowered := Vector3.ZERO
	if droops:
		lowered = Quaternion(Vector3.RIGHT, -_droop) * tip - tip
		swing *= Quaternion(Vector3.RIGHT, -acos(clampf(1.0 - maxf(0.0, -lowered.y - LEAF_CLEARS) / LEAF_LONG, 0.0, 1.0)))
	var hangs := LEAF_HANGS - Vector3(0.0, -1.06, -6.9)
	_bone("Leaf", Vector3(0.0, _lift, 0.0) + lowered + hangs - swing * hangs, swing)
	_bone("Hook", sunk, Quaternion.IDENTITY)
	if _gate >= 0:
		var turned := Transform3D(Basis(swing), lowered + LEAF_HANGS - Basis(swing) * LEAF_HANGS)
		shape_owner_set_transform(_gate, Transform3D(turned.basis, (turned * (_gate_at() / site_scale)) * site_scale))


func _leaning(way: Vector3, angle: float) -> Basis:
	var axis := Vector3.UP.cross(way)
	axis = global_basis.inverse() * (axis.normalized() if axis.length() > 0.01 else Vector3.RIGHT)
	return Basis(axis.normalized(), angle)


func _draw_rope() -> void:
	if _rope == null:
		_rope = Rope.new()
		add_child(_rope)
		Drawbar.NearLens.leave_to_itself(_rope)
		_bar = Drawbar.new()
		add_child(_bar)
	if act != Act.TOW:
		_bar.let_go(get_physics_process_delta_time())
	if _rope.flies_back(get_physics_process_delta_time(), _foot(), _ball()):
		return
	if not _hook_at.is_finite() or _rig == null:
		_rope.hide_rope()
		return
	if act == Act.TOW:
		_bar.drag(_foot(), _hook_at, velocity, _floor)
		_rope.span(hitch(), _hook_at, tow_slack())
		return
	var tip := _rig.global_transform * JIB_TIP
	_rope.span(tip, _hook_at, 0.0 if act in [Act.CAST, Act.LIFT] else minf(2.0, tip.distance_to(_hook_at) * 0.06))


func _foot() -> Vector3:
	return _body.global_transform * FOOT


# Where the rope is made fast while the ball drags it.
func hitch() -> Vector3:
	return Drawbar.knot_at(_foot(), _hook_at)


# A load on the ball's rope is no danger either, and the player has to see what they pull.
func stays_in_sight() -> bool:
	return act == Act.TOW or super.stays_in_sight()


# How far the rope hangs through while the ball drags it: not at all while the ball pulls, down to the
# ground once the ball is slower than its load.
func tow_slack() -> float:
	var from := hitch()
	var spare := float(FISH.rope) - global_position.distance_to(_hook_at)
	if spare <= 0.0:
		return 0.0
	var middle := (from + _hook_at) * 0.5
	return clampf(sqrt(from.distance_to(_hook_at) * spare * 0.375), 0.0, maxf(0.0, middle.y - _floor(middle).y - Rope.RADIUS))
