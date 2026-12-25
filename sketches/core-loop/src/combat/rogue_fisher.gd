extends "res://src/combat/rival.gd"

# It leaps along beside the ball on its own hook and fishes for it. A catch pulls the
# fisher, not the ball: it is dragged behind, through its own side and into walls. A hook
# that missed lies there on a tight rope, and coming near the low half of it is a catch too.
# When the ride is over the rope slings it ahead of the ball, where it lies open. Between
# casts it lifts whoever stands nearest, or its own boiler, and throws that.

const Rope := preload("res://src/combat/rival_rope.gd")
const View := preload("res://src/combat/rival_view.gd")
const Aim := preload("res://src/combat/rival_aim.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const Leaf := preload("res://src/combat/rival_leaf.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const FISH := {
	"leap_beats": 4.0, "beside": 15.0, "level": 5.0, "too_high": 8.0, "down": [15.0, 25.0, 38.0], "down_ways": 12, "tries": 8, "looks": 3, "gave_up_beats": 1.5, "ahead": 12.0, "ahead_s": 1.2, "ahead_max": 34.0, "leap_max": 62.0, "leap_long": 78.0, "leap_speed": 37.0, "clears": 3.0, "comes_in_low": 0.6, "leap_longest": 3.6,
	# A meeting can end a flight from this share of it on; a way is swept in this many straight stretches. Out of a
	# tight place it looks this far, in its own reaches, and crosses no ball this close by.
	"lands_from": 0.4, "sweep_steps": 10, "out_reaches": [1.5, 2.5, 3.5], "ball_by": 12.0, "shut_look_s": 0.2,
	"view_metres": [18.0, 26.0, 36.0], "view_degrees": [35.0, 48.0, 24.0], "stays_off": 32.0, "shortest": 8.0,
	"cast_beats": 3.0, "fly_beats": 1.0, "cast_radius": 5.5, "stuck_beats": 7.0, "swerve": 8.0, "grab": 6.0, "rope_height": 5.0, "snag": 5.0, "low_half": 0.45,
	"rope": 12.0, "tow_seconds": 3.5, "tow_longest": 7.0, "close": 4.0, "sling_beats": 3.0, "sling_ahead": 1.0, "reel": 2.0, "reel_max": 40.0, "skid": 5.0, "slack_speed": 3.0, "slack_seconds": 1.4,
	"wall_speed": 7.0, "wall_damage": 4.5, "wall_hardest": 20.0, "snap_speed": 15.0, "friend_damage": 2.6, "own_share": 14.0,
	"lift_beats": 4.0, "throw_beats": 1.5, "lift_reach": 70.0, "throw_radius": 6.0, "steady_turn": 0.6, "steady_speed": 3.0, "steady_s": 0.3, "aim_longest": 1.4, "looks_again": 0.15, "tires": 3.0, "throw_reach": 105.0, "thrown_damage": 45.0, "thrown_clear": 14.0,
	# A stand further down the way: it leaves for it early enough to be there this long before the ball, and
	# no later than that it gives the stand up for the next. From the ball's edge a stand is clear_of off its line.
	"there_before": 2.2, "too_late": 1.2, "off_line": 45.0, "clear_of": 8.0,
	# Left behind: it hangs on its crane this long, bent this far, and only goes after a ball it can still catch up with.
	"slump_beats": 5.0, "slump_tilt": 0.5, "chases_to": 29.0,
	"open_beats": 7.0, "off_balance_beats": 7.0,
	"leave_beats": 3.0, "leave_metres": 70.0, "leave_seconds": 2.2, "gone_metres": 120.0, "leave_leaps": 4, "held_s": 12.0, "line_room_m": 3.0,
}
# Places too tight for it, such as a gate or a ridden trough. Each member of the group answers
# shuts(place, body): whether a machine that wide takes no place there just now.
const SHUT_PLACES := &"crane_shut_places"
# A ball that goes by close and fast, or scrapes along it too slowly to hurt, gets an answer of its own.
signal missed(at: Vector3, speed: float, gap: float)
signal grazed(at: Vector3, speed: float)

# One pass, one answer: after a miss, a graze or a blow the next miss or graze waits rest_s.
const PASS := {"gap": 1.5, "mps": 10.0, "rest_s": 1.5, "after_ring_s": 0.5}
const HOOK_REST := Vector3(0.0, 0.6, -6.9)
const LEAF_REST := Vector3(0.0, -1.06, -6.9)
const JIB_TIP := Vector3(0.0, 3.1, -6.9)
# Under this height on its body are its feet, the base it stands on: they are beside the ball and not before the lens,
# so they stay drawn when the rest of it goes near the lens. Nothing further out than FOOT_REACH belongs to them.
const FOOT_TOP := -2.3
const FOOT_REACH := 2.3
const CUT := &"cut_at_feet"
# Where its drawn outline is tried, seen from above, in its own space at full size: under the feet and the leaf on its
# hook as low as its model is drawn, under cab, beacon and boom as high, and round its body at its middle. The boxes of
# its feet are off while it flies, so the sweep of its body does not see them.
const LOW_AT: Array[Vector2] = [Vector2(-1.9, -2.2), Vector2(1.9, -2.2), Vector2(-1.9, 2.2), Vector2(1.9, 2.2),
	Vector2(-1.3, -7.07), Vector2(1.3, -7.07)]
const MIDDLE_AT: Array[Vector2] = [Vector2(-2.4, 0.0), Vector2(2.4, 0.0), Vector2(0.0, -2.4), Vector2(0.0, 2.4)]
const HIGH_AT: Array[Vector2] = [Vector2(0.0, 0.6), Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(0.0, -4.7), Vector2(0.0, -7.2)]
# In flight none of it comes between a trough's walls lower than this over the higher edge, asked every so far.
const OVER_EDGE_M := 0.5
# From beneath, its parts stay this far under the wood: no two flights are quite alike.
const UNDER_ROOM_M := 0.3
const LANDS_OFF_M := 1.0
# Within this much over its own reach of the lens its feet are a part apart, and whole again beyond the second.
const APART_M := Vector2(6.0, 8.0)
# A ball that rises this fast, or whose underside is this far over the ground, is in the air.
const RISING_MPS := 1.0
const OFF_GROUND_M := 0.5
const OUTLINE_EVERY_M := 2.0
# Asking about a flight costs, so each step has only so much work to give it and a question goes on into the next:
# the body swept along one arc, one place on the way where its outline is tried, and one where no trough is near.
const STEP_WORK := 120
const SWEEP_WORK := 80
const SAMPLE_WORK := 3
const NO_LIMIT := 1 << 30
# An answer holds for a crane that has turned no further than this since.
const SAME_WAY := 0.2
# The parts of one question, in turn.
enum Part { BODY, OUTLINE, HIGH_BODY, HIGH_OUTLINE }
const TILT := 1.15
const REEL := 0.5
# Its hanging leaf rammed: a real hit, and it takes that long to find its balance. As long the ball rolls on past it.
const TUGGED_S := 0.8
const SWAYS_AT := 14.0
# Half its foot, how far the ball passes beside it, over which low edges it is dragged, and how it comes to rest.
const FOOT_HALF := 1.9
const SWEPT_CLEAR := 0.4
const SWEPT_OVER := 1.0
const SWEPT_LEAST_S := 0.05
# Together with its turn it stays under SLIDE_TOP_MPS.
const SWEPT_TOP_MPS := 24.0
const SWEPT_ENDS := 0.25
# Its lamp stands on the mast, over everything else, with a round glass that is seen from every side. It burns while the
# crane warns and is out at any other time. This fast it lights and dies down, in parts per second.
const LAMP := preload("res://assets/models/rogues/crane_lamp.glb")
const LAMP_GLASS := preload("res://assets/shaders/beacon_glass.gdshader")
const LAMP_RATE := Vector2(14.0, 5.0)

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
# Times it stood in a tight place with no way out, and went on from there.
var stayed_tight := 0

var _leaf := Leaf.new()
var _passes := false
var _past_left := 0.0
# The side it is dragged to while the ball rolls past it.
var _swept_to := 0.0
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
var _slack := 0.0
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
# It came down on a stand ahead of the ball and lets it come.
var _is_ahead := false
var _steady := 0.0
# Work left to this step for questions about flights. Outside a step there is no limit.
var _flight_work := NO_LIMIT
# The question being worked out, the answers of the search it belongs to, and the places that search goes through.
var _asking := {}
var _asked: Dictionary[Vector3, Array] = {}
var _kept := {}
# Whether a question asked since this was last cleared has no answer yet.
var _unanswered := false
# The answers for the stands ahead it may spring for.
var _stands: Dictionary[Vector3, Array] = {}
# Its outline, at the heights its model is drawn to.
var _outline: Array[Vector3] = []
# How long it has stood with no way to leave.
var _held_s := 0.0
# Its feet as a part of their own, and the hull with them on it.
var _lens_feet: MeshInstance3D
var _whole: ArrayMesh
# It was about to cast and the ball was in the air: it casts when that is down.
var _holds_cast := false
# How far the flying hook has gone from its mark after the ball.
var _swerve := Vector3.ZERO
var _heading := Vector3.ZERO
var _rope: Node3D
# The spot it has found for its next throw or cast, and how long that winds up.
var _aimed := {}
var _winds := 0.0
var _lamp: MeshInstance3D
var _lamp_lit := 0.0
var _tilt := 0.0
var _tilt_way := Vector3.FORWARD
# Up on a rock: the places down it has still to ask about, and whether it found none.
var _down: Array[Vector3] = []
var _no_way_down := false
# Its next leap is out of a tight place, and how long until it asks again whether it stands in one.
var _gets_out := false
var _shut_wait := 0.0


func _begin(next: int) -> void:
	act = next as Act
	_gets_out = false
	# A leap takes the answer its stand was checked with.
	if next != Act.LEAP:
		_stands.clear()
	_down.clear()
	_no_way_down = false
	_holds_cast = false
	_asking = {}
	_kept.clear()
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


func lay_hook(at: Vector3) -> void:
	_hook_at = at


# In a jump or a fall: not on anything, and going up or well over the ground.
func _ball_in_air() -> bool:
	if target.state.grounded:
		return false
	var ball := _ball()
	return target.state.velocity.y > RISING_MPS or ball.y - terrain.height(ball.x, ball.z) > Tuning.RADIUS + OFF_GROUND_M


# Where the hook is just now. INF while it hangs on its crane.
func hook_at() -> Vector3:
	return _hook_at


func hook_hangs() -> bool:
	return not _hook_at.is_finite()


func in_flight() -> bool:
	return _airborne


# Its body never stops the ball: the ball rolls on through, and only the blow counts.
func gives_way() -> bool:
	return true


func _physics_process(delta: float) -> void:
	_update_flash(delta)
	_pose(delta)
	if not _in_play() or not is_instance_valid(target):
		_move(delta, Vector3.ZERO)
		return
	_clock += delta
	give_work(STEP_WORK)
	_watch(delta)
	_watch_turns(delta)
	watch_pass(delta)
	_watch_shut(delta)
	_unanswered = false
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
	give_work(NO_LIMIT)
	# A search that no step went on with is over: the next one looks afresh.
	if not _asking.get("touched", false):
		_asking = {}
		_asked.clear()
		_kept.clear()
	else:
		_asking.touched = false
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
	if _unanswered:
		return
	if ahead.is_finite() and seconds_ahead(ahead) <= float(FISH.there_before):
		_drop_load(false)
		_hook_at = Vector3.INF
		_begin(Act.LEAP)
		leap_to(ahead, seconds_over(ahead))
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


func shut_out(at: Vector3) -> bool:
	var far := reach_m()
	return get_tree().get_nodes_in_group(SHUT_PLACES).any(func(narrow): return narrow.shuts(at, far))


# Whether it may spring for that place: it is not tight, and some flight there meets the trough or a gate nowhere.
func may_leap_to(to: Vector3, least := 0.0, from := 0.0) -> bool:
	return not shut_out(to) and is_finite(clear_seconds(to, least if least > 0.0 else seconds_over(to), from))


# The work a step may still give to questions about flights.
func give_work(units: int) -> void:
	_flight_work = units


# Takes that much of the step's work, if so much is left. Work with no limit is never used up.
func _spend(units: int) -> bool:
	if _flight_work >= NO_LIMIT:
		return true
	if _flight_work < units:
		return false
	_flight_work -= units
	return true


# How long the flight there takes to pass clear: as asked, or on a higher arc in more beats, as far as a leap ever
# takes. INF where the highest still meets a tight place. NAN while it is worked out over several steps.
func clear_seconds(to: Vector3, seconds: float, from := 0.0) -> float:
	if _flight_work < NO_LIMIT:
		var had := _known(to, seconds, from)
		if not had.is_empty():
			return had.answer
	if _asking.is_empty() or not _is_the_question(_asking, to, seconds, from):
		# One question at a time: another asked this step must not start it over.
		if _asking.get("touched", false) and _flight_work < NO_LIMIT:
			_unanswered = true
			return NAN
		_asking = {"to": to, "first": seconds, "from": from, "at": global_position, "yaw": rotation.y, "seconds": seconds,
			"part": Part.BODY, "k": 0, "out": false}
	_asking.touched = true
	var answer := _work_on(_asking)
	if is_nan(answer):
		_unanswered = true
		return NAN
	_asking.answer = answer
	_asked.get_or_add(to, []).append(_asking)
	_asking = {}
	return answer


func _is_the_question(ask: Dictionary, to: Vector3, seconds: float, from: float) -> bool:
	return ask.to == to and absf(float(ask.first) - seconds) < 0.02 and ask.from == from and global_position.distance_to(ask.at) < 0.3


# The answer had for this question, by this search or for a stand. Empty without one.
func _known(to: Vector3, seconds: float, from: float) -> Dictionary:
	for answers: Dictionary in [_asked, _stands]:
		for had: Dictionary in answers.get(to, []):
			if _is_the_question(had, to, seconds, from) and absf(angle_difference(rotation.y, had.yaw)) <= SAME_WAY:
				return had
	return {}


# As far as the work of this step goes. NAN when it is used up.
func _work_on(ask: Dictionary) -> float:
	var highest := float(FISH.leap_longest)
	while true:
		if ask.part == Part.BODY or ask.part == Part.HIGH_BODY:
			if not _spend(SWEEP_WORK):
				return NAN
			var meets := meets_shut(ask.to, ask.seconds, ask.from)
			if not meets:
				ask.part = Part.OUTLINE if ask.part == Part.BODY else Part.HIGH_OUTLINE
			elif ask.part == Part.HIGH_BODY or ask.seconds >= highest:
				return INF
			else:
				ask.seconds = minf(float(ask.seconds) + beat(), highest)
		else:
			var hangs := _try_outline(ask)
			if hangs < 0:
				return NAN
			if hangs == 0:
				return ask.seconds
			# Its drawn parts hang lower than its body is swept. Asking costs too much to try every arc: the highest is left.
			if ask.part == Part.HIGH_OUTLINE or ask.seconds >= highest:
				return INF
			ask.merge({"seconds": highest, "part": Part.HIGH_BODY, "k": 0, "out": false}, true)
	return INF


# Whether the flight there takes any of its drawn outline between a trough's walls and under the higher edge. One that
# starts there may get out of it, but not go back, and none may end there.
func hangs_into_a_trough(to: Vector3, seconds: float) -> bool:
	var had := _flight_work
	_flight_work = NO_LIMIT
	var hangs := _try_outline({"to": to, "seconds": seconds, "k": 0, "out": false})
	_flight_work = had
	return hangs == 1


# Goes on along the flight from the place `ask.k` on: 1 into a trough, 0 clear to the end, -1 out of work.
func _try_outline(ask: Dictionary) -> int:
	var troughs := get_tree().get_nodes_in_group(SHUT_PLACES).filter(func(place): return place.has_method("under_edge"))
	if troughs.is_empty():
		return 0
	var to: Vector3 = ask.to
	var turned := Basis(Vector3.UP, rotation.y).scaled(Vector3.ONE * site_scale)
	var flat := Vector2(to.x - global_position.x, to.z - global_position.z).length()
	var steps := maxi(1, ceili(flat / OUTLINE_EVERY_M))
	while _spend(SAMPLE_WORK):
		var k: int = ask.k
		var at := global_position if k == 0 else (to if k == steps else _on_the_way(to, ask.seconds, k / float(steps)))
		# The path asked about is as low as the flight ever comes, and it may run that much over it, under the wood too.
		# Where it stands to begin with it is where it is.
		var room := 0.0 if k == 0 else UNDER_ROOM_M + float(FISH.comes_in_low)
		var inside := _outline_in(troughs, at, turned, room)
		if k == steps and not inside:
			# It comes down a little short of where it aims, or past it.
			var off := ((to - global_position) * Vector3(1.0, 0.0, 1.0)).normalized() * LANDS_OFF_M
			inside = _outline_in(troughs, to - off, turned, room) or _outline_in(troughs, to + off, turned, room)
		if inside and ask.out:
			return 1
		ask.out = ask.out or not inside
		if k == steps:
			return 1 if inside else 0
		ask.k = k + 1
	return -1


# What a search goes through is held while it has a question unanswered, so that it comes to an end.
func _hold(what: String, make: Callable) -> Variant:
	if _flight_work >= NO_LIMIT:
		return make.call()
	if not _kept.has(what):
		_kept[what] = make.call()
	return _kept[what]


# A part over the trough counts at the height of the lowest one too: the whole of it goes over, or none of it.
func _outline_in(troughs: Array, at: Vector3, turned: Basis, room: float) -> bool:
	var low := at.y + (turned * _outline[0]).y - OVER_EDGE_M
	for part in _outline:
		var place := at + turned * part
		for trough in troughs:
			# A part well above the lowest is asked about where it is too: the lowest may be under the trough's floor.
			# As low as its lowest and where it is, for from beneath the lowest may be under the wood; and raised, so
			# that it keeps off the wood from below.
			for height: float in [low, place.y, place.y + room]:
				if trough.under_edge(Vector3(place.x, height, place.z)) > 0.0:
					return true
	return false


# Knocked or come down where it takes no place: it leaps out again as soon as it can. A blow already marked
# lands first, and on the rope the ball decides where it goes.
func _watch_shut(delta: float) -> void:
	_shut_wait -= delta
	if _shut_wait > 0.0 or leaving or not started or _airborne or _gets_out or act in [Act.CAST, Act.FLY, Act.TOW, Act.LIFT, Act.THROW, Act.LEAVE]:
		return
	_shut_wait = float(FISH.shut_look_s)
	if shut_out(global_position):
		_breaks_off()


# Only where there is a way out does it drop what it does. With none it goes on from where it stands, hanging on
# its crane included, and looks again after a while.
func _breaks_off() -> bool:
	var out := way_out_of_shut()
	if _unanswered:
		_shut_wait = 0.0
		return false
	if not out.is_finite():
		stayed_tight += 1
		_shut_wait = beat()
		return false
	_drop_load(false)
	_hook_at = Vector3.INF
	_begin(Act.LEAP)
	_gets_out = true
	_look_in = beat()
	return true


# A beat of the swinging hook, as a leap's warning, and it is off.
func _step_out() -> void:
	_whirl()
	if _look_in > 0.0 or not (is_on_floor() or _clock > beat()):
		return
	var spot := way_out_of_shut()
	if _unanswered:
		return
	_gets_out = false
	if spot.is_finite():
		_knock = Vector3.ZERO
		_is_ahead = false
		_flight_s = 0.0
		leap_to(spot, seconds_over(spot), float(FISH.lands_from))


# The nearest ring with a free place, and on it the one furthest from the ball.
func way_out_of_shut() -> Vector3:
	var ball := _ball()
	_unanswered = false
	for reaches in FISH.out_reaches:
		var spots: Array[Vector3] = []
		for i in int(FISH.down_ways):
			var spot := _on_ground(global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / float(FISH.down_ways)) * reach_m() * float(reaches))
			if _gets_to(spot) and not _crosses(spot, ball):
				spots.append(spot)
		# Asking about a flight costs: the furthest first, and no more than until one will do.
		spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(ball) > b.distance_squared_to(ball))
		for spot in spots:
			if may_leap_to(spot, 0.0, float(FISH.lands_from)):
				return spot
			if _unanswered:
				return Vector3.INF
	return Vector3.INF


# Whether the way there goes over a ball close by.
func _crosses(spot: Vector3, ball: Vector3) -> bool:
	var way := (spot - global_position) * Vector3(1.0, 0.0, 1.0)
	var to := _flat_to_ball()
	if to.length() > float(FISH.ball_by) or way.is_zero_approx():
		return false
	var along := to.dot(way.normalized())
	return along > 0.0 and along < way.length() and (to - way.normalized() * along).length() < radius + Tuning.RADIUS


# How far out from its middle its parts go: the leaf on its hook hangs well ahead of it.
func reach_m() -> float:
	var far := maxf(radius, (absf(Leaf.HANGS.z) + Leaf.SIZE.x * 0.5) * site_scale)
	for id in get_shape_owners():
		var at := shape_owner_get_transform(id).origin
		for i in shape_owner_get_shape_count(id):
			var box := shape_owner_get_shape(id, i) as BoxShape3D
			if box != null:
				far = maxf(far, Vector2(at.x, at.z).length() + Vector2(box.size.x, box.size.z).length() * 0.5)
	return far


# --- the ball goes by, or scrapes past ---

var _nearest := INF # the closest this pass came; -INF once it has had its answer
var _pass_quiet := 0.0
var _since_ring := INF

func watch_pass(delta: float) -> void:
	_pass_quiet = maxf(0.0, _pass_quiet - delta)
	_since_ring += delta
	if _reaction_bus != null and not _reaction_bus.near_miss.is_connected(_on_ring_left):
		_reaction_bus.near_miss.connect(_on_ring_left)
	if _airborne or act == Act.TOW:
		_nearest = INF
		return
	var off := _ball() - global_position
	var gap := Vector2(off.x, off.z).length() - radius - Tuning.RADIUS if absf(off.y) <= half_height + Tuning.RADIUS else INF
	if gap <= 0.0:
		_nearest = -INF
	elif gap <= minf(_nearest, PASS.gap):
		_nearest = gap
	elif is_finite(_nearest):
		# It is going away again: that was the closest it came.
		_answer_miss(_nearest)
		_nearest = -INF
	if gap > PASS.gap:
		_nearest = INF


func _on_ring_left(_kind: String, _at: Vector3) -> void:
	_since_ring = 0.0


# A foot's dust and a swing after the ball. Inside a warning ring the ring has its own sound.
func _answer_miss(gap: float) -> void:
	var speed: float = target.planar_velocity().length()
	var mark := telegraph()
	if speed < PASS.mps or _pass_quiet > 0.0 or _since_ring < PASS.after_ring_s or mark != null and mark.contains(_ball()):
		return
	_pass_quiet = PASS.rest_s
	var out := _flat_to_ball().normalized()
	_lean_way = out
	_lean = 0.5
	var at := global_position + out * radius
	missed.emit(Vector3(at.x, _ball().y, at.z), speed, gap)


# A touch too slow to strike: sparks where the ball touched, and nothing off its bar.
func graze(speed: float) -> void:
	_nearest = -INF
	if _pass_quiet > 0.0:
		return
	_pass_quiet = PASS.rest_s
	grazed.emit(_ball() - _flat_to_ball().normalized() * Tuning.RADIUS, speed)


func on_struck(hit_kind: String, part: String, result: Dictionary) -> void:
	super.on_struck(hit_kind, part, result)
	# A blow is its own answer, and the ball coming off it is neither a miss nor a graze.
	if hit_kind in ["ram", "slam", "stomp"]:
		_nearest = -INF
		_pass_quiet = PASS.rest_s


# --- getting about: every step is a leap on the hook, on the beat ---

func _step_leap(delta: float) -> void:
	if not _airborne:
		_move(delta, Vector3.ZERO)
		_look_in -= delta
		if _gets_out:
			_step_out()
			return
		if (is_on_floor() or _clock > beat()) and _look_in <= 0.0:
			_is_ahead = false
			var spot := Vector3.INF
			if _down.is_empty():
				spot = landing_spot()
				if _unanswered:
					_whirl()
					return
				if not spot.is_finite():
					spot = stand_ahead()
					if _unanswered:
						_whirl()
						return
					_is_ahead = spot.is_finite()
					_flight_s = 0.0 if _is_ahead else _flight_s
				if not spot.is_finite() and is_perched():
					_down = ways_down()
			if not _down.is_empty():
				# One place a step: asking whether a ball rolls there costs too much to ask them all at once.
				var want: Vector3 = _down.pop_front()
				_unanswered = false
				var may := may_leap_to(want)
				if _unanswered:
					_down.push_front(want)
					_whirl()
					return
				if may and ball_can_come(want, _ball()):
					spot = want
					_flight_s = 0.0
					_down.clear()
				elif not _down.is_empty():
					_whirl()
					return
			if not spot.is_finite() and is_left_behind() and not _can_catch_up():
				_slump()
				return
			if not spot.is_finite() and not ball_in_reach():
				_flight_s = 0.0
				spot = _spot_behind()
				if _unanswered:
					_whirl()
					return
			if spot.is_finite():
				_looked = 0
				leap_to(spot, seconds_over(spot, _flight_s))
			elif _looked >= int(FISH.looks):
				# Nowhere to go that the player would see: it lets the hook hang, then throws from where it stands.
				_looked = 0
				if is_perched():
					# No way down: it hangs there, and looks again after a while.
					_slump()
					_no_way_down = true
					return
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
	elif shut_out(global_position) and (_breaks_off() or _unanswered):
		# Down where it takes no place after all: nothing is wound up there, also while the way out is worked out.
		if _unanswered:
			_drop_load(false)
			_hook_at = Vector3.INF
			_begin(Act.LEAP)
			_gets_out = true
		_arrive()
	elif is_perched():
		# Up there no ball gets to it: it winds nothing up and is off again.
		_begin(Act.LEAP)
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
			elif _ball_in_air():
				_begin(Act.AIM)
				_holds_cast = true
			elif _finds_a_spot(Act.CAST):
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
	_unanswered = false
	for at in place.get("goes_ahead", []):
		var spot := _on_ground(Vector3(float(at[0]), 0.0, float(at[1])))
		var to := spot - _ball()
		var along := to.dot(v.normalized())
		var beside := absf(to.dot(v.normalized().cross(Vector3.UP)))
		if along <= 0.0 or beside > float(FISH.off_line) or beside - Tuning.RADIUS < float(FISH.clear_of) or not _gets_to(spot) or seconds_ahead(spot) < float(FISH.too_late) or not _stand_is_clear(spot):
			continue
		# Of two stands side by side the one further off the ball's line.
		if along < soonest - 5.0 or (along < soonest + 5.0 and beside > widest):
			soonest = along
			widest = beside
			best = spot
	return Vector3.INF if _unanswered else best


func _stand_is_clear(spot: Vector3) -> bool:
	# It asks for its stands every tick. An answer holds while it neither moves nor turns far, and is then the one it
	# leaps by.
	var had := _known(spot, seconds_over(spot), 0.0)
	if not had.is_empty():
		return is_finite(had.answer)
	var may := may_leap_to(spot)
	if _unanswered:
		return false
	if _asked.has(spot):
		_stands[spot] = _asked[spot]
	return may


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
	if is_perched():
		_hook_at = Vector3.INF
		_gave_up = 0.0
		_begin(Act.LEAP)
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
	elif _holds_cast:
		if not _ball_in_air():
			_holds_cast = false
			if _finds_a_spot(Act.CAST):
				begin_act(Act.CAST)
	elif _steady >= float(FISH.steady_s) or _clock >= float(FISH.aim_longest):
		if _goes_in_front():
			return
		# No throw at a ball in the air: the mark could lie where it comes down. It asks on the first tick it is down.
		if _ball_in_air():
			_look_in = 0.0
			return
		_look_in -= delta
		if _look_in > 0.0:
			return
		# With a gate or a wall before every spot it does not throw yet, and in the end goes where it can.
		_look_in = float(FISH.looks_again)
		if _finds_a_spot(Act.LIFT):
			_look_in = 0.0
			_throws += 1
			begin_act(Act.LIFT)
		elif _clock >= float(FISH.tires):
			_look_in = 0.0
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
	if _no_way_down:
		if _clock >= _beat_of(FISH.slump_beats):
			_begin(Act.LEAP)
	elif not is_left_behind():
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
	_unanswered = false
	for more in [0.0, 1.0, 2.0]:
		_flight_s = (FISH.leap_beats + more) * beat()
		var spot := _spot_in(_flight_s, FISH.leap_max if more == 0.0 else FISH.leap_long)
		if spot.is_finite() or _unanswered:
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
	var wants: Array = _hold("around %.2f" % seconds, func() -> Array: return _places_around(ball, cam))
	for want: Vector3 in wants:
		var spot := _within(want, reach)
		if seconds_over(spot, seconds) > seconds + 0.01 or shut_out(spot) or _is_too_high(spot, ball):
			continue
		if not View.shows(cam, from, ball, spot) or not View.unhidden(cam, from, spot + Vector3.UP * half_height):
			continue
		if not View.shows(cam, from, ball, touches_down(spot, seconds)):
			continue
		if not may_leap_to(spot, seconds):
			if _unanswered:
				return Vector3.INF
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


# On a rock high over the ball, where no ball rolls to it.
func is_perched() -> bool:
	return _is_too_high(global_position, _ball()) and not ball_can_come(global_position, _ball())


func _is_too_high(spot: Vector3, ball: Vector3) -> bool:
	return spot.y - half_height - ball.y > float(FISH.too_high)


# Places round the ball to come down on from up there, seen or not: whatever is better than a rock.
# The nearer ring first, and on each the nearest to it first. Which of them a ball rolls to is not asked here.
func ways_down() -> Array[Vector3]:
	var ball := _ball()
	var ways: Array[Vector3] = []
	for metres in FISH.down:
		var ring: Array[Vector3] = []
		for i in int(FISH.down_ways):
			var spot := _on_ground(ball + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / float(FISH.down_ways)) * float(metres))
			if not _is_too_high(spot, ball) and _gets_to(spot) and not shut_out(spot):
				ring.append(spot)
		ring.sort_custom(func(a, b): return global_position.distance_squared_to(a) < global_position.distance_squared_to(b))
		ways.append_array(ring)
	return ways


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
		var lead := clampf(v.length() * float(FISH.ahead_s), float(FISH.ahead), float(FISH.ahead_max))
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
	_unanswered = false
	var way: Vector3 = _hold("behind", func() -> Vector3: return PackPressure.predict(target, FISH.leap_beats * beat())) - global_position
	way.y = 0.0
	var far := way.length() - float(FISH.stays_off)
	var spot := _within(global_position + way.normalized() * far) if far > float(FISH.shortest) else Vector3.INF
	return spot if spot.is_finite() and may_leap_to(spot) else Vector3.INF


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
	return _on_ground(global_position + step.limit_length(reach))


func _on_ground(spot: Vector3) -> Vector3:
	var rect: Rect2 = terrain.map().play_rect if terrain.has_method("map") else Rect2(-1e6, -1e6, 2e6, 2e6)
	var x := clampf(spot.x, rect.position.x, rect.end.x)
	var z := clampf(spot.z, rect.position.y, rect.end.y)
	return terrain.drop_point(x, z, half_height + 0.1)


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
	var high := _on_the_way(to, seconds, 0.9)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape.shape
	query.transform = Transform3D(_shape.global_basis, high + _shape.global_position - global_position)
	query.motion = to - high
	query.collision_mask = Hitscan.WORLD
	var share := get_world_3d().direct_space_state.cast_motion(query)[0]
	return to if share >= 1.0 else high + query.motion * share


# Where a flight there is at this share of it, as low as it really comes.
func _on_the_way(to: Vector3, seconds: float, share: float) -> Vector3:
	return global_position.lerp(to, share) + Vector3.UP * (GRAVITY * seconds * seconds * 0.5 * share * (1.0 - share) - float(FISH.comes_in_low))


# Whether its body, swept along the flight from that share of it on, meets the world in a tight place. A meeting too
# early to end the flight turns it aside and it can still come down there, so every stretch is asked. touches_down
# asks only about the last metres, for what the player sees.
func meets_shut(to: Vector3, seconds: float, from := 0.0) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape.shape
	query.collision_mask = Hitscan.WORLD
	var off := _shape.global_position - global_position
	var at := _on_the_way(to, seconds, from)
	for k in range(1, int(FISH.sweep_steps) + 1):
		var next := _on_the_way(to, seconds, lerpf(from, 1.0, k / float(FISH.sweep_steps)))
		query.transform = Transform3D(_shape.global_basis, at + off)
		query.motion = next - at
		var safe := get_world_3d().direct_space_state.cast_motion(query)[0]
		if safe < 1.0 and shut_out(at + query.motion * safe):
			return true
		at = next
	return false


func leap_to(to: Vector3, seconds: float, from := 0.0) -> void:
	# It never springs on half an answer: what was not asked before is worked out now.
	var had := _known(to, seconds, from)
	var clear: float
	if had.is_empty():
		var work := _flight_work
		_flight_work = NO_LIMIT
		clear = clear_seconds(to, seconds, from)
		_flight_work = work
	else:
		clear = had.answer
		# It faces as it did when asked.
		rotation.y = had.yaw
	_asking = {}
	_asked.clear()
	_stands.clear()
	_kept.clear()
	seconds = clear if is_finite(clear) else seconds
	var way := to - global_position
	velocity = Vector3(way.x / seconds, way.y / seconds + GRAVITY * seconds * 0.5, way.z / seconds)
	_hook_at = to + Vector3.UP * 1.0
	goes_to = to
	if not leaving:
		_make_room(to)
	_airborne = true
	_leap_s = seconds
	_clock = 0.0
	_pass_through(true)


# True on the tick it lands. The ball passes through a body in the air.
func _fly_body(delta: float, seconds: float) -> bool:
	velocity.y -= GRAVITY * delta
	move_and_slide()
	if (not is_on_floor() or _clock < seconds * float(FISH.lands_from)) and _clock < seconds + 1.0:
		return false
	_airborne = false
	goes_to = Vector3.INF
	_hook_at = Vector3.INF
	velocity = Vector3.ZERO
	_pass_through(false)
	_rescue()
	return true


func _pass_through(on: bool) -> void:
	_passes = on
	for id in _feet:
		shape_owner_set_disabled(id, on)
	if target.get("exceptions") == null:
		return
	if on:
		target.exceptions.hold(self)
	else:
		# A rolling ball is never set beside it.
		target.exceptions.release(self, true)


# --- the cast ---

func _commit() -> void:
	var casting := act == Act.CAST
	attack = String(row.attacks[0 if casting else 1])
	if _aimed.is_empty() and not _finds_a_spot(act):
		_aimed = {"at": PackPressure.predict(target, _warns_for(act)), "seconds": _warns_for(act)}
	var seconds := float(_aimed.seconds)
	var at: Vector3 = _aimed.at
	_aimed = {}
	_swerve = Vector3.ZERO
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
	_aimed = Aim.find(get_viewport().get_camera_3d(), get_world_3d().direct_space_state, terrain, target, _warns_for(next),
		FISH.cast_radius if next == Act.CAST else FISH.throw_radius)
	return not _aimed.is_empty()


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
	# After a ball in the air it goes no further: that one can no longer change where it comes down.
	if not _ball_in_air():
		var off := _ball() - _mark
		off.y = 0.0
		_swerve = off.limit_length(float(FISH.swerve))
	var lands := _mark + _swerve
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
	_slack = 0.0
	_struck.clear()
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
	velocity = _ride
	move_and_slide()
	_drag += velocity - _ride
	_tilt_way = line.normalized() if line.length() > 0.1 else _tilt_way
	_hit_friends()
	if act != Act.TOW:
		return
	if _hit_wall(_ride):
		return
	_slack = _slack + delta if target.planar_velocity().length() < float(FISH.slack_speed) else 0.0
	if _slack >= float(FISH.slack_seconds) or _clock >= float(FISH.tow_longest) or (_clock >= float(FISH.tow_seconds) and over <= float(FISH.close)):
		_sling()


# The rope lets go by itself and slings it over the ball. It comes down in the ball's way,
# a second before the ball is there, and lies open.
func _sling() -> void:
	var seconds: float = FISH.sling_beats * beat()
	var ball := PackPressure.predict(target, seconds)
	var to := _within(PackPressure.predict(target, seconds + float(FISH.sling_ahead)))
	var cam := get_viewport().get_camera_3d()
	to = _hold("sling", func() -> Vector3: return to)
	# Straight ahead of a rolling ball is no place that hides the way it came. For a slow one it is.
	_unanswered = false
	var sees := cam == null or (to - ball).dot(View.ahead(cam)) >= View.OFF_LINE
	if not (sees and ball_can_come(to, ball) and may_leap_to(to, seconds_over(to, seconds))):
		if _unanswered:
			return
		to = landing_spot()
		if _unanswered:
			return
		seconds = _flight_s
	if not to.is_finite():
		_let_go(FISH.off_balance_beats)
		return
	_owed = true
	_begin(Act.LEAP)
	leap_to(to, seconds_over(to, seconds))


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
	_boiler.mesh = boiler_mesh(BOILER.radius * size, BOILER.length * size)
	var paint := _dress_painted(Palette.solid(Color.WHITE), 1.8)
	paint.vertex_color_use_as_albedo = true
	paint.metallic = 0.3
	_boiler.material_override = paint
	# The machines' own paint opens round the ball and keeps its ink line, and near the lens it goes as a
	# whole like anything that stands in the park. It is no part of the crane's body, which has rules of its own.
	EnemyModelKit.wear(_boiler)
	NearLens.stand(_boiler)
	world_root.add_child(_boiler)
	_boiler.global_position = global_position + Vector3.UP * half_height


# Dark iron, two brass bands and a cap. No red: that is for what hurts.
static func boiler_mesh(wide: float, tall: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := Palette.CHARCOAL.lightened(0.18)
	st.set_color(iron)
	Projectile.add_bevel_cyl(st, Vector3.ZERO, wide, wide, tall, 16, 0.08)
	st.set_color(Palette.BRASS)
	for side in [-1.0, 1.0]:
		Projectile.add_bevel_ring(st, Vector3(0.0, side * tall * 0.27, 0.0), wide * 0.92, wide * 1.06, tall * 0.08, 16, 0.03)
	st.set_color(iron.lightened(0.12))
	Projectile.add_bevel_cyl(st, Vector3(0.0, tall * 0.55, 0.0), wide * 0.62, wide * 0.42, tall * 0.1, 16, 0.05)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_name(0, "rogue_boiler")
	return mesh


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
	_clear_telegraph()
	_beats_open = FISH.off_balance_beats
	open_or_follow(Act.OPEN)


func _carry() -> void:
	if _boiler != null:
		var to := _hook_at + Vector3.DOWN * BOILER.length * 0.5
		# It comes down on its base and never sinks into what it lands on. Sunk, the ball would stand
		# higher than its middle, and what the ball rides on is kept drawn near the lens.
		var floor_y: float = terrain.height(to.x, to.z)
		if act == Act.THROW and Vector2(to.x - _mark.x, to.z - _mark.z).length() <= float(FISH.throw_radius):
			floor_y = maxf(floor_y, _mark.y)
		to.y = maxf(to.y, floor_y + BOILER.length * 0.5)
		_boiler.global_position = _boiler.global_position.lerp(to, 0.35)
	if is_instance_valid(_load) and not _load.is_dead():
		_load.global_position = _load.global_position.lerp(_hook_at + Vector3.DOWN, 0.35)
	else:
		_load = null


# What hangs on its hook. The boiler keeps its shadow, as everything does that is gone near the lens.
func _show_hung(shown: bool) -> void:
	if _boiler != null:
		_boiler.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shown else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if is_instance_valid(_load):
		_load.visible = shown


# What it carries just now, if that is one of the others.
func carries() -> Node3D:
	return _load if is_instance_valid(_load) else null


# A machine that hits the ball breaks on it. One that lands beside it is thrown clear.
func _drop_load(landed: bool, hit := false) -> void:
	if _boiler != null:
		var way := (_mark - _hook_from) if landed else Vector3.ZERO
		way.y = 0.0
		NearLens.stand(Scrap.throw_off(world_root, terrain, _boiler.mesh, _boiler.material_override, _boiler.global_transform, way.limit_length(9.0) + Vector3.UP * 4.0, true))
		_boiler.queue_free()
		_boiler = null
	var body := _load
	_load = null
	if not is_instance_valid(body):
		return
	body.visible = true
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
	_drop_load(false)
	_clear_telegraph()
	_facts_end(true)
	_pass_through(false)
	_airborne = false
	_leaps = 0
	_hook_at = Vector3.INF
	_begin(Act.LEAVE)
	_tell("rogue_left")


func _step_leave(delta: float) -> void:
	if _airborne:
		if _fly_body(delta, _leap_s):
			_leaps += 1
			_clock = _beat_of(FISH.leave_beats) - beat()
			if _leaps >= int(FISH.leave_leaps) or _flat_to_ball().length() > float(FISH.gone_metres):
				_gone()
		return
	_move(delta, Vector3.ZERO)
	_whirl()
	if _clock >= _beat_of(FISH.leave_beats):
		var spot := _leave_spot()
		if _unanswered:
			return
		if spot.is_finite():
			leap_to(spot, maxf(FISH.leave_seconds, seconds_over(spot)))
		else:
			# Every way is tight: it stays, and looks again in a beat. Held short of a line there may be none for good,
			# so it goes from where it stands once the ball is well off, and after a while in any case.
			_clock -= beat()
			if place.has("leaves_short_of_z"):
				_held_s += beat()
				if _flat_to_ball().length() > float(FISH.gone_metres) or _held_s >= float(FISH.held_s):
					_gone()


# Beaten, it goes on ahead the way the ball rolls, where it is seen going. Otherwise, and from a ball that stands,
# straight away from it. Or as near to that as it may come down.
func _leave_spot() -> Vector3:
	var rolls: Vector3 = target.planar_velocity()
	var out := rolls if fight_share() <= 0.0 and rolls.length() >= ROLLING else -_flat_to_ball()
	out = out.normalized() if out.length() > 0.5 else global_basis.z
	out = _hold("away", func() -> Vector3: return out)
	_unanswered = false
	# Its place may name a line it never leaves beyond, so that it is gone from what comes after. It comes down a
	# little past where it aims, so it aims that much short.
	var short_of := float(place.get("leaves_short_of_z", INF))
	for share in [1.0, 0.7]:
		for degrees in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 130.0, -130.0]:
			var spot := _on_ground(global_position + out.rotated(Vector3.UP, deg_to_rad(degrees)) * float(FISH.leave_metres) * share)
			if spot.z <= short_of - float(FISH.line_room_m) and may_leap_to(spot, maxf(FISH.leave_seconds, seconds_over(spot))):
				return spot
			if _unanswered:
				return Vector3.INF
	return Vector3.INF


func _die() -> void:
	_drop_load(false)
	super._die()


func _exit_tree() -> void:
	# Its own boiler goes with it, only a body it holds is set down.
	if is_instance_valid(_boiler):
		_boiler.queue_free()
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
	_build_lamp()
	for wear in WEARS:
		var piece := _box(wear.size, wear.at, _dress_painted(Palette.solid(wear.tint), 1.6))
		if wear.at.y < FOOT_TOP:
			piece.set_meta(NearLens.OWN_RULE, true)
			piece.set_meta(NearLens.SOLID, true)
		_loose.append(piece)
	var drawn := _drawn_heights()
	_outline = []
	for row: Array in [[LOW_AT, drawn.x], [MIDDLE_AT, 0.0], [HIGH_AT, drawn.y]]:
		for at: Vector2 in row[0]:
			_outline.append(Vector3(at.x, row[1], at.y))


# The lowest and the highest point it is drawn to, from its middle.
func _drawn_heights() -> Vector2:
	var heights := Vector2(INF, -INF)
	for mesh: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		var at := mesh.transform
		var up := mesh.get_parent() as Node3D
		while up != _body:
			at = up.transform * at
			up = up.get_parent() as Node3D
		var box := at * mesh.get_aabb()
		heights = Vector2(minf(heights.x, box.position.y), maxf(heights.y, box.end.y))
	return heights


# Its hull comes as one mesh. Only near the lens are the feet cut off it, to have a rule of their own there: further
# off it costs one draw.
func by_the_lens(metres: float) -> void:
	var apart := _lens_feet != null and _lens_feet.visible
	var wants := metres < hull_reach() + (APART_M.y if apart else APART_M.x)
	if _rig == null or wants == apart:
		return
	var hull := _body.find_child(String(MODELS[kind].prefix) + "Hull", true, false) as MeshInstance3D
	if _lens_feet == null:
		_whole = hull.mesh as ArrayMesh
		# Kept on the mesh it was cut from: every crane wears the same one.
		if not _whole.has_meta(CUT):
			_whole.set_meta(CUT, _cut_at_feet(_whole))
		_lens_feet = hull.duplicate() as MeshInstance3D
		_lens_feet.name = "CraneFeet"
		_lens_feet.mesh = _whole.get_meta(CUT)[0]
		_lens_feet.set_meta(NearLens.OWN_RULE, true)
		_lens_feet.set_meta(NearLens.SOLID, true)
		hull.add_sibling(_lens_feet)
		# It is one more of its drawn parts.
		_lod_geo_cached = false
	_lens_feet.visible = wants
	hull.mesh = _whole.get_meta(CUT)[1] if wants else _whole


# [the solid parts that are wholly feet, all the others]
static func _cut_at_feet(mesh: ArrayMesh) -> Array[ArrayMesh]:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Corners at one place are one, so that a solid part holds together.
	var welded := {}
	var spot: Array[int] = []
	for point in points:
		spot.append(welded.get_or_add(point.snappedf(0.001), welded.size()))
	var up: Array = range(welded.size())
	var of := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	for t in range(0, index.size(), 3):
		for k in [1, 2]:
			up[of.call(spot[index[t + k]])] = of.call(spot[index[t]])
	var other := {}
	for i in points.size():
		if points[i].y > FOOT_TOP or absf(points[i].z) > FOOT_REACH:
			other[of.call(spot[i])] = true
	var feet := PackedInt32Array()
	var rest := PackedInt32Array()
	for t in range(0, index.size(), 3):
		var corners := index.slice(t, t + 3)
		if other.has(of.call(spot[index[t]])):
			rest.append_array(corners)
		else:
			feet.append_array(corners)
	return [_only(mesh, arrays, feet), _only(mesh, arrays, rest)]


# A mesh of these triangles of `mesh`, with the corners they use and no others.
static func _only(mesh: ArrayMesh, arrays: Array, triangles: PackedInt32Array) -> ArrayMesh:
	var moved := {}
	var index := PackedInt32Array()
	for corner in triangles:
		index.append(moved.get_or_add(corner, moved.size()))
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for slot in Mesh.ARRAY_MAX:
		if slot == Mesh.ARRAY_INDEX or typeof(arrays[slot]) == TYPE_NIL or arrays[slot].is_empty():
			continue
		var from: Variant = arrays[slot]
		var wide: int = from.size() / count
		var to: Variant = from.slice(0, 0)
		for corner: int in moved:
			to.append_array(from.slice(corner * wide, (corner + 1) * wide))
		out[slot] = to
	out[Mesh.ARRAY_INDEX] = index
	var part := ArrayMesh.new()
	part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	part.surface_set_material(0, mesh.surface_get_material(0))
	return part


# Open, it never goes wholly near the lens.
func shows_while_open() -> bool:
	return is_weak()


# In the air it keeps the way it faces: its flight was asked about with its parts where they are. So it does while
# the question is being worked out.
func _pose(delta: float) -> void:
	var faced := rotation.y
	super._pose(delta)
	if _airborne or not _asking.is_empty():
		rotation.y = faced


# It burns from the first of the mark until what it threw is down.
func lamp_burns() -> bool:
	return telegraph() != null and act in [Act.CAST, Act.FLY, Act.LIFT, Act.THROW]


# How far its glass is lit: 0 is out, 1 is the full red of the warning.
func lamp() -> float:
	return _lamp_lit


func _build_lamp() -> void:
	var scene := LAMP.instantiate()
	_lamp = scene.find_children("*", "MeshInstance3D", true, false)[0]
	_lamp.owner = null
	_lamp.name = "CraneLamp"
	_lamp.get_parent().remove_child(_lamp)
	scene.free()
	var glass := ShaderMaterial.new()
	glass.shader = LAMP_GLASS
	glass.set_shader_parameter("warning", WornPaint.LAMP_RED)
	for i in _lamp.mesh.get_surface_count():
		_lamp.set_surface_override_material(i, glass if _lamp.mesh.surface_get_material(i).resource_name == "lamp_glass" else WornPaint.material())
	_body.add_child(_lamp)


func _light_lamp(delta: float) -> void:
	var want := 1.0 if lamp_burns() else 0.0
	_lamp_lit = move_toward(_lamp_lit, want, (LAMP_RATE.x if want > _lamp_lit else LAMP_RATE.y) * delta)
	_lamp.set_instance_shader_parameter("inst_lamp", _lamp_lit)


# The lamp gives the warning. The core in its back stays dark until the plates open on it.
func _show_core() -> void:
	super._show_core()
	if state == State.WIND:
		_core.scale = Vector3.ONE
		_core.material_override = _core_material


func hanging_leaf() -> Leaf:
	return _leaf


# The ball rolled into the leaf. The leaf takes no speed from it; its weight tugs at the machine.
func _swing_leaf(delta: float) -> void:
	var at := _stands_at()
	if is_instance_valid(target) and _in_play():
		_let_past(delta)
		if _leaf.step(delta, at, site_scale, _lift, _ball(), target.planar_velocity(), Tuning.RADIUS, not _passes and not is_dead()):
			_tug(target.planar_velocity().length())
	if is_zero_approx(_leaf.out):
		return
	var turn := _leaf.turned(at)
	_bone("Leaf", Vector3(0.0, _lift, 0.0) + turn * (LEAF_REST + Vector3(0.0, _lift, 0.0) - Leaf.TIP) - (LEAF_REST + Vector3(0.0, _lift, 0.0) - Leaf.TIP), turn)
	if hook_hangs():
		_bone("Hook", turn * (HOOK_REST - Leaf.TIP) - (HOOK_REST - Leaf.TIP), turn)


func _tug(speed: float) -> void:
	var struck_already := false
	if target.get("exceptions") != null:
		struck_already = target.exceptions.passing(self)
		target.exceptions.hold(self)
	if struck_already or speed < SpeedTier.MULTIPLES[SpeedTier.CRUISE] * target.tuning.tier_cruise():
		clanked.emit(global_position)
	else:
		target.struck.emit(self, "ram", speed)
		if target.get("exceptions") != null:
			target.exceptions.struck_through(self)
	_lean_way = _leaf.way()
	_lean = maxf(_lean, minf(1.0, speed / SWAYS_AT))
	# As long as the ball needs to be past it.
	_past_left = maxf(TUGGED_S, ((global_position - _ball()).dot(_leaf.way()) + _half_across(_leaf.way()) + Tuning.RADIUS * 2.0) / speed)
	_swept_to = gives_way_to(_ball(), _leaf.way())


# The pulled rope drags it off the ball's way: a ball that comes straight at it rolls past beside it, not through it.
func _sweep_aside(way: Vector3) -> void:
	var speed: float = target.planar_velocity().length()
	var to := global_position - _ball()
	var ahead := to.dot(way)
	var half := _half_across(way)
	if ahead <= -half or speed < Leaf.LEAST_MPS:
		_swept_to = 0.0
		_knock = Vector3(_knock.x * SWEPT_ENDS, _knock.y, _knock.z * SWEPT_ENDS)
		return
	var side := way.cross(Vector3.UP)
	var left := maxf(0.0, half + Tuning.RADIUS + SWEPT_CLEAR - to.dot(side) * _swept_to)
	var pull := side * _swept_to * minf(SWEPT_TOP_MPS, left / maxf(SWEPT_LEAST_S, (ahead - half - Tuning.RADIUS) / speed))
	_knock = Vector3(pull.x, _knock.y, pull.z)


# Which side of a ball rolling that way it can be dragged to: 1 or -1, the nearer one first. 0 where the ground leaves
# it no room on either.
func gives_way_to(ball: Vector3, way: Vector3) -> float:
	var side := way.cross(Vector3.UP)
	var off := (global_position - ball).dot(side)
	var clear := _half_across(way) + Tuning.RADIUS + SWEPT_CLEAR
	var nearer := 1.0 if off >= 0.0 else -1.0
	var over := global_transform.translated(Vector3.UP * SWEPT_OVER)
	for to in [nearer, -nearer]:
		if absf(off) >= clear or not test_move(over, side * (to * clear - off)):
			return to
	return 0.0


# Half its foot as a ball rolling that way sees it.
func _half_across(way: Vector3) -> float:
	var facing := minf(1.0, absf(global_basis.z.normalized().dot(way)))
	return FOOT_HALF * site_scale * (facing + sqrt(1.0 - facing * facing))


func _let_past(delta: float) -> void:
	if _past_left <= 0.0:
		return
	if _swept_to != 0.0 and not _passes and not is_dead():
		_sweep_aside(_leaf.way())
	_past_left -= delta
	if _past_left <= 0.0:
		_swept_to = 0.0
		if not _passes and target.get("exceptions") != null:
			target.exceptions.release(self, true)


# A shot at the leaf hits it like one at its middle. The leaf stops nothing else.
func weak_points() -> Array:
	return [] if is_dead() else [{"id": "leaf", "at": _leaf.pose(_stands_at(), site_scale, _lift).origin, "radius": Leaf.SIZE.x * 0.5 * site_scale}]


func _stands_at() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rotation.y), global_position)


func _pose_model(delta: float, blend: float) -> void:
	super._pose_model(delta, blend)
	_light_lamp(delta)
	_swing_leaf(delta)
	if _hook_at.is_finite():
		_bone("Hook", _rig.global_transform.affine_inverse() * _hook_at - HOOK_REST)
	_tilt = lerpf(_tilt, TILT if act == Act.TOW else (float(FISH.slump_tilt) if act == Act.SLUMP else 0.0), blend)
	var reel := REEL * sin(PI * _lean) if act != Act.TOW else 0.0
	_body.basis = (_leaning(_tilt_way, -_tilt) * _leaning(_lean_way, reel)).scaled(Vector3.ONE * site_scale)


func _leaning(way: Vector3, angle: float) -> Basis:
	var axis := Vector3.UP.cross(way)
	axis = global_basis.inverse() * (axis.normalized() if axis.length() > 0.01 else Vector3.RIGHT)
	return Basis(axis.normalized(), angle)


func _draw_rope() -> void:
	if _rope == null:
		_rope = Rope.new()
		add_child(_rope)
	# Gone near the lens, it takes its line and what hangs on it along: nothing is left in the air. What it has thrown
	# flies on to be seen.
	_show_hung(not gone_at_lens or act == Act.THROW)
	if not _hook_at.is_finite() or _rig == null or gone_at_lens:
		_rope.hide_rope()
		return
	var tip := _rig.global_transform * JIB_TIP
	var slack := 0.0 if act in [Act.TOW, Act.CAST, Act.LIFT] else minf(2.0, tip.distance_to(_hook_at) * 0.06)
	_rope.span(tip, _hook_at, slack)
