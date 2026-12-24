extends "res://src/combat/rival.gd"

# It rolls ahead of the ball with everything it has gathered on its back, and the more it
# carries the slower it is. Every good ram makes it spill. It cannot leave a thing lying: it
# turns round, rushes for it, and lies open while it loads. Chased for long, it tips a piece
# of its load into the ball's way, and then has to go back for that one too. A ball that hardly
# rolls is no safer: it tips a piece on it, comes for that piece along a lane through the ball,
# and with nothing to tip it comes in all the same. After every such run it stands open and loads.

const Aim := preload("res://src/combat/rival_aim.gd")
const View := preload("res://src/combat/rival_view.gd")

const HAUL := {
	"holds": 8, "starts_with": 6, "spills": 1, "spills_open": 2,
	# Its own speed as a share of the ball's: empty and full. Never under or over these.
	"empty": 1.08, "full": 0.84, "slowest": 11.0, "fastest": 24.0, "gather_way": 14.0,
	"ahead": 22.0, "too_far": 38.0, "waits": 0.7,
	"looks_every": 0.15, "looks_m": 14.0, "turns": [0.0, 25.0, -25.0, 50.0, -50.0, 80.0, -80.0, 115.0, -115.0, 150.0, -150.0], "back_for": 1.5,
	# Where its place tells it to run ahead to: from how far off the ball sends it, and how near is there.
	"bolts_at": 70.0, "bolts_near": 5.0,
	"wants_within": 60.0, "there": 3.5, "load_beats": 7.0, "eyes_beats": 2.0,
	"rush_beats": 3.0, "skid_way": 26.0, "stood": 1.5, "rush_mps": 20.0, "rush_width": 5.0, "rush_longest": 3.5,
	"tip_after": 3.2, "tip_beats": 4.0, "fall_beats": 1.5, "tip_radius": 5.5, "tip_near": 8.0, "tip_far": 40.0,
	# Its own losses, so that it never seems tied to the ball: it takes a while to answer, slides
	# in bends, and a full pile makes it lurch.
	"answers": 6.0, "bend_costs": 0.35, "bend_turns": 2.2, "lurch_every": 2.7, "lurch_for": 0.45, "lurch_costs": 0.3, "lurch_from": 0.6,
	"slow_ball": 5.0, "slow_for": 1.0, "rolls_again": 8.0, "show_round": 14.0, "show_mps": 17.0,
	# Round a ball that stands: it tips no sooner than this, and looks no longer for a good side to come from.
	"first_look": 0.5, "lines_up": 0.8, "lined_up": 0.4, "comes_from": 30.0, "goes_past": 16.0, "by_the_ball": 25.0, "thinks_every": 0.15,
	# With no way to the ball for so long, it goes to a piece it has lying about, and lies open there while it loads.
	# Not there after so long either, or with nothing to go to, it lies open where it is.
	"fetches_after": 1.5, "fetches_for": 3.0,
	# A piece this near to it, and this far from the ball, it takes along before it comes in, if that takes no longer.
	"handy": 14.0, "off_the_ball": 6.0, "handy_for": 1.5, "scoops": 5.0,
	# So far back over the edge of its floor it goes for a ball that hardly rolls there.
	"strays": 20.0, "edge_near": 1.5, "sees_edge": 24.0,
	"lane_clear": 9.0, "hop_near": 1.9, "hop_apart": 0.5,
	# Not that far on in so long, and its hull that deep in the ground: it is lifted out of it this fast, and for so long at most.
	"held_for": 0.3, "held_moves": 0.3, "held_deep": 0.3, "lifts_mps": 4.0, "lifts_for": 1.2, "falls_off": 0.5, "clears_ball": 8.0,
	"leave_mps": 24.0, "leave_seconds": 5.0, "gone_metres": 120.0,
}

# What it has gathered: size, place on its own back, colour. The last one on is the first one off.
const GOODS := [
	{"size": Vector3(1.6, 0.9, 1.2), "at": Vector3(-0.7, 2.6, 0.6), "tint": Palette.SAND},
	{"size": Vector3(1.2, 1.2, 1.2), "at": Vector3(0.9, 2.7, 0.4), "tint": Palette.VERDIGRIS},
	{"size": Vector3(0.25, 1.7, 1.7), "at": Vector3(0.0, 3.4, -0.6), "tint": Palette.BRASS},
	{"size": Vector3(1.0, 1.4, 0.9), "at": Vector3(-0.8, 3.6, 0.5), "tint": Palette.RUST},
	{"size": Vector3(1.7, 0.5, 1.0), "at": Vector3(0.8, 3.6, 0.6), "tint": Palette.SAND},
	{"size": Vector3(0.9, 0.9, 0.9), "at": Vector3(0.1, 4.3, 0.2), "tint": Palette.BRASS},
	{"size": Vector3(1.3, 0.7, 0.7), "at": Vector3(-0.7, 4.7, 0.5), "tint": Palette.VERDIGRIS},
	{"size": Vector3(0.7, 1.5, 0.7), "at": Vector3(0.6, 5.0, 0.3), "tint": Palette.RUST},
]

enum Act { WAIT, RUN, SEES, RUSH, LOAD, TIP, FALL, LEAVE, SHOW }

const READS := {
	Act.WAIT: State.STALK, Act.RUN: State.STALK, Act.SEES: State.WIND, Act.RUSH: State.STRIKE,
	Act.SHOW: State.STALK, Act.LOAD: State.WEAK, Act.TIP: State.WIND, Act.FALL: State.STRIKE, Act.LEAVE: State.TURN,
}

var act := Act.WAIT
var spilled := 0
var fetched := 0

var _lying: Array[Node3D] = []
var _wants: Node3D
var _way := Vector3.ZERO
var _heads := Vector3.ZERO
var _look_in := 0.0
var _chased := 0.0
var _speed := 0.0
var _answers := 0.0
var _rolls := 0.0
var _slow_for := 0.0
var _hopped := {}
var _round := 1.0
var _mark := Vector3.ZERO
var _tipped: Node3D
var _tip_from := Vector3.ZERO
var _bolts := false
var _there := false
var _goal := Vector3.INF
var _halts := false
var _rounds := Vector3.ZERO
var _aimed := {}
var _winds := 0.0
var _thinks_in := 0.0
var _held_by_ground := 0.0
var _climbs_for := 0.0
var _was_at := Vector3.INF
var _fetches := false


func _begin(next: int) -> void:
	act = next as Act
	_enter(int(READS[next]))
	weight = WEIGHT_OPEN if is_weak() else WEIGHT
	if is_weak():
		weak_windows += 1
		_open_up()


func begin_act(next: int) -> void:
	started = true
	_arrive()
	_begin(next)
	if next == Act.TIP:
		_commit_tip()
	elif next == Act.SEES:
		_commit_rush()


func carries() -> int:
	return _loose.size()


func lying() -> int:
	return _lying.size()


func things() -> Array[Node3D]:
	return _lying.duplicate()


func look_for(thing: Node3D) -> void:
	_wants = thing


func spill(way: Vector3) -> Node3D:
	return _let_fall(way)


# How fast it can go for a ball at this speed: the fuller, the slower.
func pace(ball_speed: float) -> float:
	var share := lerpf(HAUL.empty, HAUL.full, clampf(float(carries()) / float(HAUL.holds), 0.0, 1.0))
	return clampf(ball_speed * share, HAUL.slowest, HAUL.fastest)


# A full pile sways, and for a moment at a time that costs it speed. By its own clock, so the same run sees the same.
func lurches() -> bool:
	return float(carries()) >= float(HAUL.lurch_from) * float(HAUL.holds) and fmod(_rolls, float(HAUL.lurch_every)) < float(HAUL.lurch_for)


func _physics_process(delta: float) -> void:
	_update_flash(delta)
	_pose(delta)
	if not _in_play() or not is_instance_valid(target):
		_move(delta, Vector3.ZERO)
		return
	_clock += delta
	_watch(delta)
	_answers = move_toward(_answers, target.planar_velocity().length(), float(HAUL.answers) * delta)
	_slow_for = _slow_for + delta if target.planar_velocity().length() < float(HAUL.slow_ball) else 0.0
	_thinks_in -= delta
	_lying = _lying.filter(func(thing) -> bool: return is_instance_valid(thing))
	_hop_aside(delta)
	match act:
		Act.WAIT: _step_wait(delta)
		Act.RUN: _step_run(delta)
		Act.SEES: _step_sees(delta)
		Act.RUSH: _step_rush(delta)
		Act.LOAD: _step_load(delta)
		Act.TIP: _step_tip(delta)
		Act.FALL: _step_fall(delta)
		Act.LEAVE: _step_leave(delta)
		Act.SHOW: _step_show(delta)


# It stands there with its pile to be seen. Where its place has a floor to fight on it runs ahead to that
# before the ball comes too near, loses a piece as it brakes, and is found loading it.
func _step_wait(delta: float) -> void:
	var to := _floor_to_reach()
	_bolts = _bolts or (not gives_way and to != Vector3.ZERO and _flat_to_ball().length() <= float(HAUL.bolts_at))
	if _bolts and not _there and to.length() <= float(HAUL.bolts_near):
		_there = true
		_wants = _let_fall(_heads * 4.0 + Vector3.UP * 4.0)
	var goes := _bolts and not _there
	# It brakes in time: this fast it may still be, that far from the middle of its floor.
	var brakes := sqrt(2.0 * float(HAUL.gather_way) * to.length())
	_drive(delta, to.normalized() if goes else Vector3.ZERO, minf(float(HAUL.fastest), brakes) if goes else 0.0)
	if started:
		_arrive()
		_begin(Act.LOAD if _there and is_instance_valid(_wants) else Act.RUN)


func _floor_to_reach() -> Vector3:
	if not place.has("runs_to"):
		return Vector3.ZERO
	return Vector3(float(place.runs_to[0]) - global_position.x, 0.0, float(place.runs_to[1]) - global_position.z)


# --- it runs ahead ---

func _step_run(delta: float) -> void:
	var gap := _flat_to_ball().length()
	var speed := pace(_answers)
	if _is_ahead():
		speed *= float(HAUL.waits) if gap > float(HAUL.too_far) else 1.0
	elif gap > float(HAUL.too_far):
		speed = HAUL.fastest
	_chased = _chased + delta if gap < float(HAUL.tip_far) else 0.0
	if _slow_for >= float(HAUL.slow_for):
		_begin_show()
		return
	_wants = _nearest_lying()
	var goes_back := _wants != null and _clock >= float(HAUL.eyes_beats) * beat() and ball_in_reach() and _lane_is_clear()
	if goes_back:
		_skid(delta)
	else:
		_drive(delta, _away(), speed)
	if goes_back:
		if _speed > float(HAUL.stood):
			return
		# Lying right beside it, that needs no lane.
		if _flat_to(_wants).length() <= float(HAUL.there):
			_begin(Act.LOAD)
		else:
			begin_act(Act.SEES)
	elif not is_left_behind() and _chased >= float(HAUL.tip_after) and carries() > 1 and gap > float(HAUL.tip_near) and gap < float(HAUL.tip_far) and _finds_a_spot():
		begin_act(Act.TIP)


# It has seen it and skids to a stand: its lane begins where it stands, not where it slid from.
func _skid(delta: float) -> void:
	_drive(delta, Vector3.ZERO, 0.0)
	_speed = move_toward(_speed, 0.0, (float(HAUL.skid_way) - float(HAUL.gather_way)) * delta)


func _flat_to(thing: Node3D) -> Vector3:
	var to := thing.global_position - global_position
	return Vector3(to.x, 0.0, to.z)


func _is_ahead() -> bool:
	return target.planar_velocity().dot(-_flat_to_ball()) >= 0.0


# Ahead of the ball the way it rolls, and beside that line rather than on it.
func _away() -> Vector3:
	var v: Vector3 = target.planar_velocity()
	var way := v.normalized() if v.length() > 4.0 else -_flat_to_ball().normalized()
	var goal := _kept(_ball() + way * (float(HAUL.ahead) + v.length() * 0.5))
	var to := goal - global_position
	to.y = 0.0
	# Already past that: straight on, never back through the ball.
	return to.normalized() if to.dot(way) > 0.0 and to.length() > 2.0 else way


# A spot it may drive to: on its floor, or nearer to it than it is now when it was caught before it got there.
func _may_go(spot: Vector3) -> bool:
	var off := spot.distance_to(_kept(spot))
	return off < 0.01 or off < global_position.distance_to(_kept(global_position)) - 0.5


# Inside the floor its place gives it, once the fight is on.
func _kept(spot: Vector3) -> Vector3:
	return _on_its_floor(spot, float(HAUL.strays) if _slow_for > 0.0 else 0.0)


# `strays`: how far back over the edge it was found at it may go.
func _on_its_floor(spot: Vector3, strays := 0.0) -> Vector3:
	if place.has("keeps_x"):
		spot.x = clampf(spot.x, float(place.keeps_x[0]), float(place.keeps_x[1]))
	if started and place.has("starts_past_z"):
		spot.z = maxf(spot.z, float(place.starts_past_z) - strays)
	if started and place.has("ends_past_z"):
		spot.z = minf(spot.z, float(place.ends_past_z))
	return spot


# Drives that way, or as near to it as the ground lets a wheel go. It gathers speed and loses it, it never jumps.
func _drive(delta: float, way: Vector3, speed: float, looks := float(HAUL.looks_m)) -> void:
	_look_in -= delta
	if way == Vector3.ZERO:
		_way = Vector3.ZERO
	elif _look_in <= 0.0:
		_look_in = float(HAUL.looks_every)
		_way = _open_way(way, looks)
	# It slides on the way it was going and comes round late. The sharper the bend, the more speed it costs.
	if _heads == Vector3.ZERO:
		_heads = -global_basis.z
	var bend := 0.0
	if _way != Vector3.ZERO:
		var off := _heads.signed_angle_to(_way, Vector3.UP)
		bend = clampf(absf(off) / (PI * 0.5), 0.0, 1.0)
		_heads = _heads.rotated(Vector3.UP, clampf(off, -float(HAUL.bend_turns) * delta, float(HAUL.bend_turns) * delta))
	var want := speed * (1.0 - bend * float(HAUL.bend_costs)) * (1.0 - float(HAUL.lurch_costs) if lurches() else 1.0)
	# It brakes for the end of its floor, or it would slide over it.
	var most := sqrt(2.0 * float(HAUL.gather_way) * _floor_ahead())
	_speed = move_toward(_speed, minf(want, most) if _way != Vector3.ZERO else 0.0, float(HAUL.gather_way if _speed <= most else HAUL.skid_way) * delta)
	_rolls += delta if _speed > 1.0 else 0.0
	if _climbs_out(delta):
		return
	_move(delta, _heads * _speed)
	_feel_the_ground(delta)
	_roll = wrapf(_roll + _speed * delta / WHEEL_RADIUS, 0.0, TAU)


# Its hull stands upright. On a steep slope a corner of it can get under the ground, and that holds it from below.
# It shakes to and fro there, so what counts is how far it has got since.
func _feel_the_ground(delta: float) -> void:
	_held_by_ground += delta
	if _speed <= float(HAUL.stood) or global_position.distance_to(_was_at) > float(HAUL.held_moves):
		_was_at = global_position
		_held_by_ground = 0.0
	elif _held_by_ground >= float(HAUL.held_for) and _deepest_corner() > float(HAUL.held_deep):
		_held_by_ground = 0.0
		_climbs_for = float(HAUL.lifts_for)


# While the ground holds it no sliding gets it out. Heading downhill it rolls on level until every corner is over the
# ground, else it is lifted straight up so far. It never rolls on like that near the ball.
func _climbs_out(delta: float) -> bool:
	if _climbs_for <= 0.0:
		return false
	_climbs_for = _climbs_for - delta if _deepest_corner() > 0.0 else 0.0
	velocity = Vector3.ZERO
	if _climbs_for > 0.0:
		global_position += _heads * _speed * delta if _rolls_off() else Vector3.UP * float(HAUL.lifts_mps) * delta
	return _climbs_for > 0.0


func _rolls_off() -> bool:
	var on := global_position + _heads * radius
	return terrain.height(global_position.x, global_position.z) - terrain.height(on.x, on.z) >= radius * float(HAUL.falls_off) \
		and _flat_to_ball().length() >= float(HAUL.clears_ball) + radius


func is_lifted() -> bool:
	return _climbs_for > 0.0


# How far the lowest corner of its hull lies under the ground.
func _deepest_corner() -> float:
	var deepest := -INF
	for part in Footprint.PARTS[kind]:
		for x in [-0.5, 0.5]:
			for z in [-0.5, 0.5]:
				var corner: Vector3 = part[0] + part[1] * Vector3(x, -0.5, z)
				var at := global_transform.orthonormalized() * (corner * site_scale - Vector3.UP * half_height)
				deepest = maxf(deepest, terrain.height(at.x, at.z) - at.y)
	return deepest


# How much of its floor lies before it the way it heads. Off its floor nothing holds it.
func _floor_ahead() -> float:
	if not started or place.is_empty() or not _on_floor(global_position):
		return INF
	for metres in range(1, int(HAUL.sees_edge) + 1):
		if not _on_floor(global_position + _heads * metres):
			return metres - 1.0
	return INF


# As near to that way as it gets, and only where its lane can still go through the ball. From a place where it
# cannot, on a bank or behind a wall, it makes for the ball first.
func _way_round(way: Vector3) -> Vector3:
	for degrees in HAUL.turns:
		var turned := way.rotated(Vector3.UP, deg_to_rad(float(degrees)))
		var spot := global_position + turned * float(HAUL.looks_m) * 0.5
		if _may_go(spot) and ball_can_come(spot, global_position) and ball_can_come(_ball(), spot):
			return turned
	return _flat_to_ball().normalized()


# Caught before it got to its floor it may stand close before something: then a shorter piece of the way will do.
func _open_way(way: Vector3, looks: float) -> Vector3:
	for share in [1.0] if _on_floor(global_position) else [1.0, 0.5, 0.25]:
		for degrees in HAUL.turns:
			var turned := way.rotated(Vector3.UP, deg_to_rad(float(degrees)))
			var spot := global_position + turned * looks * float(share)
			if _may_go(spot) and ball_can_come(spot, global_position):
				# At the end of its floor it comes round for good, or it would only shake there.
				_look_in = float(HAUL.back_for) if absf(float(degrees)) > 90.0 else _look_in
				return turned
	return Vector3.ZERO


# --- what lies there it has to have ---

func _nearest_lying() -> Node3D:
	var best: Node3D = null
	var least := float(HAUL.wants_within)
	for thing in _lying:
		var gap := global_position.distance_to(thing.global_position)
		if gap < least and thing.lies() and _on_floor(thing.global_position):
			least = gap
			best = thing
	return best


# Its lane never begins under the ball: with the ball that close it drives on first.
func _lane_is_clear() -> bool:
	return _flat_to_ball().length() >= float(HAUL.lane_clear) + radius


# It has seen it: the lane it will rush along is marked, and it stands there with its engine up.
func _commit_rush() -> void:
	attack = "haul"
	var to := (_goal if _goal.is_finite() else _wants.global_position) - global_position
	to.y = 0.0
	var heading := to.normalized() if to.length() > 0.5 else -global_basis.z
	AttackBudget.claim(self, float(HAUL.rush_beats) * beat() + float(HAUL.rush_longest))
	var end := global_position + heading * (to.length() + 2.0)
	_commit_lane(Threat.Type.LANE, global_position, heading, global_position.distance_to(_kept(end)), float(HAUL.rush_width), 5.0)
	_book()
	_hits_this_strike = 0


func _book() -> void:
	_facts_manage(telegraph())
	if not _atk.is_empty():
		_atk["row"] = String(ATTACK_IDS[attack])


func _step_sees(delta: float) -> void:
	_drive(delta, Vector3.ZERO, 0.0)
	_fill(_clock / (float(HAUL.rush_beats) * beat()))
	if _clock >= float(HAUL.rush_beats) * beat():
		_begin(Act.RUSH)
		_facts_phase(PHASE_STRIKE)


func _step_rush(delta: float) -> void:
	var lane := telegraph()
	var comes_in := _goal.is_finite()
	if lane == null or not (comes_in or is_instance_valid(_wants)):
		_done()
		_begin(Act.RUN)
		return
	var to := (_goal if comes_in else _wants.global_position) - global_position
	to.y = 0.0
	_speed = move_toward(_speed, float(HAUL.rush_mps), float(HAUL.gather_way) * 2.0 * delta)
	_move(delta, lane.dir * _speed)
	if _hits_this_strike == 0 and _flat_to_ball().length() <= radius + 1.6 and lane.contains(_ball()):
		# It pushes the ball out of its lane, never along it and never back.
		var side: Vector3 = lane.dir.cross(Vector3.UP)
		_land(side if side.dot(_flat_to_ball()) >= 0.0 else -side)
	if comes_in and is_instance_valid(_wants) and _flat_to(_wants).length() <= float(HAUL.scoops):
		_pick_up()
	if to.length() <= float(HAUL.there) or to.dot(lane.dir) <= 0.0 or _clock >= float(HAUL.rush_longest):
		_done()
		_speed = 0.0
		if comes_in and is_instance_valid(_wants) and _flat_to(_wants).length() > float(HAUL.there) * 2.0:
			_wants = null
		# Come in for the ball itself, it has nothing to pick up: then it stands there and sets its pile straight.
		_begin(Act.LOAD if comes_in or to.length() <= float(HAUL.there) * 2.0 else Act.RUN)


func _done() -> void:
	_goal = Vector3.INF
	_clear_telegraph()
	_facts_end(false)


# It loads and has eyes for nothing else. Hit meanwhile, it spills more than it picked up.
func _step_load(delta: float) -> void:
	_drive(delta, Vector3.ZERO, 0.0)
	if not _had_its_chance(delta, float(HAUL.load_beats) * beat()):
		return
	_pick_up()
	_chased = 0.0
	_begin(Act.RUN)


func _pick_up() -> void:
	if not is_instance_valid(_wants) or carries() >= int(HAUL.holds):
		return
	_lying.erase(_wants)
	_wants.queue_free()
	_wants = null
	_put_on()
	fetched += 1


func _put_on() -> void:
	var good: Dictionary = GOODS[carries()]
	_loose.append(_box(good.size, good.at, _dress_painted(Palette.solid(good.tint), 1.6)))


# --- a ball that hardly rolls ---

func _begin_show() -> void:
	var turn := _bearing().signed_angle_to(_good_side(), Vector3.UP)
	_round = 1.0 if turn < 0.0 else -1.0
	# With nothing to tip it does not go round first: it comes in from where it stands, if that is a way.
	_fetches = false
	_halts = carries() <= 1 and _handy() == null and _has_a_way_in()
	_begin(Act.SHOW)


# From the ball to it.
func _bearing() -> Vector3:
	var out := -_flat_to_ball()
	return out.normalized() if out.length() > 0.5 else Vector3.BACK


# Where it likes to come from: the ball between it and its piece. Else from where the player looks.
func _good_side() -> Vector3:
	var thing := _lying_by_the_ball()
	if thing != null:
		var over := _ball() - thing.global_position
		over.y = 0.0
		if over.length() > float(HAUL.there):
			return over.normalized()
	var cam := get_viewport().get_camera_3d()
	return View.ahead(cam) if cam != null else _bearing()


func _lying_by_the_ball() -> Node3D:
	var best: Node3D = null
	var least := float(HAUL.by_the_ball)
	for thing in _lying:
		var gap := thing.global_position.distance_to(_ball())
		if gap < least and thing.lies() and _on_floor(thing.global_position):
			least = gap
			best = thing
	return best


# A ball off its floor has left it, however near it is.
func _ball_is_with_it() -> bool:
	return super._ball_is_with_it() and _on_floor(_ball())


func _on_floor(spot: Vector3) -> bool:
	return _kept(spot).is_equal_approx(spot)


# While one still rolls or lies near, it lets go of no other.
func has_one_out() -> bool:
	return _lying.any(func(thing) -> bool: return is_instance_valid(thing) and global_position.distance_to(thing.global_position) <= float(HAUL.wants_within))


# Far off it comes straight and fast, close by it goes round.
func _circle(delta: float) -> void:
	var out := _bearing()
	var off := clampf((_flat_to_ball().length() - float(HAUL.show_round)) / (float(HAUL.show_round) * 0.5), -1.0, 1.0)
	if _look_in - delta <= 0.0 or _rounds == Vector3.ZERO:
		_rounds = _way_round((out.cross(Vector3.UP) * _round * (1.0 - absf(off) * 0.8) - out * off).normalized())
	_drive(delta, _rounds, lerpf(float(HAUL.show_mps), float(HAUL.fastest), maxf(off, 0.0)))
	if _way == Vector3.ZERO:
		_round = -_round


func _step_show(delta: float) -> void:
	var in_reach := _on_floor(_ball())
	if _halts:
		_skid(delta)
	elif not in_reach:
		_wait_at_the_edge(delta)
	elif _fetches and (_nearest_lying() != null or _clock >= float(HAUL.fetches_after) + float(HAUL.fetches_for)):
		_goes_to(_nearest_lying(), delta)
		if act != Act.SHOW:
			return
	elif not _takes_along(delta):
		_circle(delta)
	# A ball that is only knocked about has not rolled off yet.
	if target.planar_velocity().length() > float(HAUL.rolls_again):
		_begin(Act.RUN)
		return
	if _halts:
		if _speed <= float(HAUL.stood) and _clock >= float(HAUL.first_look):
			_come_in()
		return
	if _clock < float(HAUL.first_look) or _thinks_in > 0.0:
		return
	_thinks_in = float(HAUL.thinks_every)
	var gap := _flat_to_ball().length()
	if gap > float(HAUL.tip_far):
		return
	if carries() > 1 and not has_one_out() and _finds_a_spot():
		attacks += 1
		begin_act(Act.TIP)
		return
	var lined_up := absf(_bearing().signed_angle_to(_good_side(), Vector3.UP)) <= float(HAUL.lined_up)
	_halts = (lined_up or _clock >= float(HAUL.lines_up)) and (_handy() == null or _clock >= float(HAUL.handy_for)) and _has_a_way_in()
	_fetches = in_reach and _clock >= float(HAUL.fetches_after) and not _way_through().is_finite()


func _has_a_way_in() -> bool:
	return _lane_is_clear() and _flat_to_ball().length() <= float(HAUL.comes_from) and _way_through().is_finite()


# A piece it can have without coming near the ball.
func _handy() -> Node3D:
	for thing in _lying:
		if thing.lies() and _flat_to(thing).length() <= float(HAUL.handy) and thing.global_position.distance_to(_ball()) >= float(HAUL.off_the_ball) and carries() < int(HAUL.holds) and _on_floor(thing.global_position) and ball_can_come(thing.global_position, global_position):
			return thing
	return null


func _goes_to(thing: Node3D, delta: float) -> void:
	var gets_it := thing != null and _flat_to(thing).length() <= float(HAUL.there)
	if gets_it or thing == null or _clock >= float(HAUL.fetches_after) + float(HAUL.fetches_for):
		_wants = thing if gets_it else null
		_begin(Act.LOAD)
		return
	_drive(delta, _flat_to(thing).normalized(), float(HAUL.show_mps))


func _takes_along(delta: float) -> bool:
	var thing := _handy() if _clock < float(HAUL.handy_for) else null
	if thing == null:
		return false
	_drive(delta, _flat_to(thing).normalized(), float(HAUL.show_mps))
	if _flat_to(thing).length() <= float(HAUL.there):
		_wants = thing
		_pick_up()
	return true


# A ball that stands off its floor: it comes as near as it may, stands there and looks at it.
func _wait_at_the_edge(delta: float) -> void:
	var to := _on_its_floor(_ball()) - global_position
	to.y = 0.0
	var far := to.length()
	if far <= float(HAUL.edge_near):
		_skid(delta)
	else:
		_drive(delta, to / far, minf(float(HAUL.show_mps), sqrt(2.0 * float(HAUL.gather_way) * far)), minf(far, float(HAUL.looks_m)))


# It stands: from here its lane goes through the ball. If that is no way any more, it drives on and looks again.
func _come_in() -> void:
	_halts = false
	_goal = _way_through() if _lane_is_clear() else Vector3.INF
	if not _goal.is_finite():
		return
	attacks += 1
	_wants = _lying_by_the_ball()
	begin_act(Act.SEES)


# Through the ball and on to what lies behind it, or as far as the ground and its floor let it. INF where it cannot
# get at the ball, or the ball lies off its floor.
func _way_through() -> Vector3:
	if not ball_can_come(_ball(), global_position):
		return Vector3.INF
	var way := -_bearing()
	var past := float(HAUL.goes_past)
	var thing := _lying_by_the_ball()
	if thing != null:
		past = maxf(past, (thing.global_position - _ball()).dot(way))
	for share in [1.0, 0.6, 0.3, 0.0]:
		var spot := _ball() + way * past * float(share)
		if _on_floor(spot) and ball_can_come(spot, _ball()):
			return spot
	return Vector3.INF


# --- it tips a piece into the ball's way ---

func _commit_tip() -> void:
	attack = "dump"
	if _aimed.is_empty() and not _finds_a_spot():
		_aimed = {"at": PackPressure.predict(target, _warns_for_a_tip()), "seconds": _warns_for_a_tip()}
	var seconds := float(_aimed.seconds)
	var at: Vector3 = _aimed.at
	_aimed = {}
	_winds = seconds - float(HAUL.fall_beats) * beat()
	AttackBudget.claim(self, seconds)
	_mark = _commit_ring(Threat.Type.PROJECTILE, at, float(HAUL.tip_radius), 5.0, Palette.HAZARD).center
	_book()


func _warns_for_a_tip() -> float:
	return (float(HAUL.tip_beats) + float(HAUL.fall_beats)) * beat()


# As for every rogue: its mark lies where the ball sees it, or it does not tip. And only on its own floor:
# what lies elsewhere it could not have back.
func _finds_a_spot() -> bool:
	_aimed = Aim.find(get_viewport().get_camera_3d(), get_world_3d().direct_space_state, terrain, target, _warns_for_a_tip(), float(HAUL.tip_radius))
	if not _aimed.is_empty() and not _on_floor(_aimed.at):
		_aimed = {}
	return not _aimed.is_empty()


func _drive_on(delta: float) -> void:
	if _slow_for > 0.0:
		_circle(delta)
	else:
		_drive(delta, _away(), pace(_answers))


# It drives on while it tips: whoever chases it is not let go for that.
func _step_tip(delta: float) -> void:
	_drive_on(delta)
	_fill(_clock / (_winds + float(HAUL.fall_beats) * beat()))
	_tip = minf(1.0, _clock / maxf(_winds, 0.1)) * 0.7
	if is_left_behind():
		# The ball is past and away: the piece just slides off its back.
		_done()
		_chased = 0.0
		_let_fall(Vector3.ZERO)
		clanked.emit(global_position)
		_begin(Act.RUN)
		return
	if _clock < _winds:
		return
	_tipped = _let_fall(Vector3.ZERO)
	_tip_from = _tipped.global_position if _tipped != null else global_position
	_begin(Act.FALL)
	_facts_phase(PHASE_STRIKE)


func _step_fall(delta: float) -> void:
	_drive_on(delta)
	var t := clampf(_clock / (float(HAUL.fall_beats) * beat()), 0.0, 1.0)
	_tip = (1.0 - t) * 0.7
	if is_instance_valid(_tipped):
		_tipped.global_position = _tip_from.lerp(_mark, t) + Vector3.UP * sin(PI * t) * 6.0
	if t < 1.0:
		return
	var ring := telegraph()
	if ring != null and ring.contains(_ball()):
		_land(way_off(_mark))
	_done()
	_tipped = null
	_chased = 0.0
	_begin(Act.RUN)


# --- it spills ---

# The last thing it put on comes off and stays lying where it falls. A thing has no body: no ball is stopped by it.
func _let_fall(way: Vector3) -> Node3D:
	if _loose.is_empty():
		return null
	var good: MeshInstance3D = _loose.pop_back()
	var thing := Scrap.throw_off(world_root, terrain, good.mesh, good.material_override, good.global_transform, way)
	good.queue_free()
	_lying.append(thing)
	return thing


# What lies there has no body and is still no ghost: rolled through, it hops aside and clanks.
func _hop_aside(delta: float) -> void:
	for id in _hopped.keys():
		_hopped[id] -= delta
		if _hopped[id] <= 0.0:
			_hopped.erase(id)
	for thing in _lying:
		if thing == _tipped or _hopped.has(thing.get_instance_id()):
			continue
		var off: Vector3 = thing.global_position - _ball()
		if off.length() > float(HAUL.hop_near):
			continue
		off.y = 0.0
		var v: Vector3 = target.planar_velocity()
		var side := off - v.normalized() * off.dot(v.normalized())
		if side.length() <= 0.1:
			# The ball stands or rolls right on it. Straight up it would only come down there again.
			side = v.cross(Vector3.UP) if v.length() > 0.1 else -_flat_to_ball()
		side = side.normalized()
		thing.hop(side * (3.0 + v.length() * 0.2) + Vector3.UP * 5.0)
		_hopped[thing.get_instance_id()] = float(HAUL.hop_apart)
		clanked.emit(thing.global_position)


func _tear_off(way: Vector3) -> void:
	for i in int(HAUL.spills_open if is_weak() else HAUL.spills):
		if _let_fall(way.rotated(Vector3.UP, 0.5 * i)) != null:
			spilled += 1


# A good ram ends whatever it was about to do: it looks for what it lost.
func _rammed_well() -> void:
	if act == Act.LOAD or act == Act.LEAVE:
		return
	# Caught on its way to its floor: the fight is on, and it makes for that floor from here.
	if not started:
		started = true
		_arrive()
	_clear_telegraph()
	_facts_end(true)
	_tipped = null
	_goal = Vector3.INF
	_tip = 0.0
	_begin(Act.RUN)


# --- it gets away ---

func _start_leaving() -> void:
	_clear_telegraph()
	_facts_end(true)
	_tip = 0.0
	_begin(Act.LEAVE)


func _step_leave(delta: float) -> void:
	_drive(delta, _away(), float(HAUL.leave_mps))
	if _clock >= float(HAUL.leave_seconds) or _flat_to_ball().length() > float(HAUL.gone_metres):
		_gone()


func _build_body() -> void:
	super._build_body()
	for i in int(HAUL.starts_with):
		_put_on()
