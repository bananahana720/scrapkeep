extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Parts := preload("res://src/build/parts.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Synergies := preload("res://src/build/synergies.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ActiveOffers := preload("res://src/combat/actives/active_offers.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const Consumables := preload("res://src/build/consumables.gd")
const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GateWay := preload("res://src/build/gate_way.gd")


signal chosen(part_id: String)
# The bar of gate `index` lifted: from now on a crossing of its middle takes its part.
signal unbarred(index: int, at: Vector3)
# The lamps on the ground have led to this gate, and it calls.
signal calls(at: Vector3)

# The names are laid out once the camera stands for this frame, and before the marks that keep clear of them.
const AFTER_LENS := 110
const SPREAD := 9.0
const WIDTH := 8.0
const HEIGHT := 7.0
const SLOPE_BELOW := 4.0
# How far from a gate's middle a ball still goes through it.
const REACH := WIDTH * 0.5 + 1.0
const REACH_END_M := 12.0
# How fast the way to the gate follows a change of the ball's speed, per second.
const WAY_READS := 6.0
# A ball the game sets rolling keeps clear of the gates for so long, with so much air beside them.
const PAST_S := 2.5
const PAST_AIR_M := 3.0
const PAST_TURN_STEP := 15.0
# A post hangs this much over the ground unseen, and a pier goes this deep into it.
const FOOT_M := 0.05
const PIER_IN_M := 0.4
# How far before the arches the painted arms begin, and how wide they are.
const ARMS_OUT_M := 7.0
const ARMS_WIDE_M := 0.7
# The gates in a map's slots are one row: a ball that crosses it between two of them goes to the nearer gate, or to the
# nearest one that is up. A ball that rolls past the last post still goes to that gate, up to REACH_END_M from its middle.
# Painted arms on the ground lead from there to the posts. From behind only
# an arch itself takes every ball, the rest of the row one that is steered to a gate. A map whose slots say "open_gaps"
# has no such row.
# The gate a ball is about to go to stands lit from LIT_S before the line, and until LIT_BACK_S if the ball slows.
# Another gate takes the light, and with it the ball, only once it is nearer by LIT_STAY_M and has been so for LIT_TURN_S.
const LIT_S := 1.0
const LIT_BACK_S := 1.3
const LIT_STAY_M := 1.5
const LIT_TURN_S := 0.12
# No gate ahead for this long puts the light out.
const LIT_HOLD_S := 0.25
const LIT_FADE_S := 0.12
# A ball that is further than this from its last step was put somewhere else: it crossed nothing on the way.
const LEAP_M := 8.0
# A ball that only the ground rolls back through a gate gets no card: since it last lay or rolled on (ROLLS_MS), its player
# has not touched the stick and nothing has thrown it (THROWN_MS2, more than any slope gives).
const TOUCHED := 0.15
const THROWN_MS2 := 60.0
# A gate standing in one of the map's slots remembers a ball that came in from outside and went through while the gate
# was still shut, no flatter to its line than 30 degrees (ONWARD). Once its bar is up the ball gets its card, if it is
# still behind the gate and the stick presses on (PRESSES) or it rolls on (ROLLS_MS). Steering or rolling back ends it.
const ONWARD := 0.5
const PRESSES := 0.3
const ROLLS_MS := 0.5
# A gate takes nothing until it has stood drawn this long, and then only from a ball that comes in from outside:
# a ball already in its mouth (in_mouth) at that moment passes freely, until it rolls out or stands slow there.
const READY_S := 1.0
# A ball that stops in a gate's mouth arms it there too: once the gate has stood READY_S and the ball has rolled
# no faster than SLOW_MS in that mouth for SLOW_S without a break (no step for longer than SLOW_GAP_S is a break).
# Such a gate takes at the next crossing of its middle, either way; its bar lifting takes nothing.
const SLOW_MS := 3.0
const SLOW_S := 1.0
const SLOW_GAP_S := 0.25
# So many gates find a place sooner or later. A longer row is shortened by one for every FEWER_S it waits.
const ROW_SURE := 4
const FEWER_S := 0.5
# How long a lifting bar takes to rise out of the arch, and where it rests while the gate is shut.
const BAR_LIFT_S := 0.4
const BAR_REST := Vector3(0.0, HEIGHT * 0.48, 0.0)
# How long a gate stands on whose card was taken for a ball behind it.
const TAKEN_S := 2.0
# Gates placed during play stand off the ball's straight line, this far from each gate's middle, and stay where
# they stood until one is taken.
const COURSE_M := 8.0
# All of them stand in the player's view: no gate's middle lies farther off the ball's heading than this. Only a ball at
# rest gets others (REST_S).
const VIEW_DEG := 49.0
# The places tried, the smallest turn first, then the nearest, then the widest apart. At the narrowest a ball still
# rolls between two gates.
const TURN_STEP := 5.0
const TURN_MOST := 45.0
const DISTANCES := [18.0, 21.0, 24.0, 27.0, 30.0, 34.0, 38.0, 42.0]
const SPREADS := [9.0, 8.2, 7.0, 6.1]
const CLIMB_TOLERANCE := 0.75
# Where none of those will do: gates higher up a bank, which a ball at 11 m/s still climbs, and gates that face up to
# this many degrees away from the line on which they stand.
const FAR_TURN_STEP := 10.0
const FAR_DISTANCES := [18.0, 24.0, 30.0, 38.0, 42.0]
const FAR_SPREADS := [8.2, 6.1]
const FAR_CLIMB := 2.5
# A ball this fast carries itself higher.
const FAST_MS := 20.0
const FAST_CLIMB := 5.0
const SKEWS := [0.0, 15.0, -15.0, 30.0, -30.0]
# While no place will do the gates wait, and look at this many of the places in each step.
const TRIES_A_STEP := 60
# Where the player looks another way than the ball rolls, the gates wait this long for a place that lies in both views.
const LOOK_S := 1.5
# A ball keeps its speed at least this long before it reaches the gates: READY_S, and a little to spare. Nearer places
# are tried only after the gates have waited LATE_S.
const ARRIVE_S := 1.4
const LATE_S := 2.0
const ROLLING_MS := 0.5
# A ball that has rolled no faster than REST_MS for REST_S while the player looked one way, give or take REST_TURN_DEG,
# has no place in view and will not come to one: then the gates stand up out of view, at the place the player turns to
# least. These are tried in turns of REST_TURN_STEP all the way round.
const REST_S := 3.0
const REST_MS := 3.0
const REST_TURN_DEG := 10.0
const REST_TURN_STEP := 10.0
const PATH_SAMPLES := 6
const PROBE_RADIUS := 1.0
# The probe stands a ball's width off the ground along its normal, read over this step; ground drawn in flat pieces
# may stand up to PROBE_LIFT above its height.
const SLOPE_STEP := 0.5
const PROBE_LIFT := 0.07
const ROLLS_OVER_M := 0.8
# A floor that lies over the ground, as over the Sinkhole's pool after the win, is looked for up to so high above it.
const FLOOR_M := 4.5
const FLOOR_HALF_M := 2.0
# The probe follows the ground in steps no longer than this, so that it passes over nothing in a hollow.
const PROBE_STEP := 3.0
const WAY_STEP := 6.0
# A gate is taken by rolling in through it: a ball's width must be clear this far straight in, and RUN_OUT past it.
const RUN_IN := 12.0
const RUN_OUT := 6.0
const SLOT_LINE_DROP := 1.5
const NAME_DROP := 6.0
const NAME_GAP := 12.0
const NAME_HOLD := 32.0
const DETAIL_BACK := 16.0
const ROWS_BACK := 16.0
const NAME_TIE_M := 1.0
# Air between a name with its effect and the left and right edge of the picture.
const NAME_SIDE := 24.0
const KEEP_CLEAR_GROUP := "word_keep_clear"
const SPEECH_KEEP_CLEAR_GROUP := "speech_keep_clear"
const BESIDE := -1
# From here the ball can turn in and buy what hangs beside the gates: its price shows, and goes again PRICE_BACK_M further out.
const PRICE_M := 40.0
const PRICE_BACK_M := 6.0

var offers: Array = []
var mark_for: Callable
var active_row: Callable
# The way the stick presses the ball, level.
var steers := Callable()
# Whether the ball is on its way out of the park without an arch: then nothing leads it to one.
var leaves := Callable()

var _terrain
var _ball := Vector3.INF
var _name_rects: Array[Rect2] = []
var _name_frame := -1
var _shown := {}
var _detail := {}
var _rows := {}
var _above := {}
var playing := Callable()
# One thing for sale beside the gates, named as they are: {"id", "price", "purse", "key", "top", "low"}, `top` being the highest point it
# hangs from and `low` a place under its price.
var beside := {}
var _beside_name: Label
var _beside_of := {}
var _ids: Array = []
var _held: Array = []
var _last_side := {}
# The gate whose card is taken, for as long as it still stands.
var _taken: Node3D
var _gates: Array[Node3D] = []
var _spin := 0.0
var _waiting := false
var _heading := Vector3.FORWARD
var _waited_s := 0.0
var _next_try := 0
var _tries: Array[Dictionary] = []
var _rest_tries: Array[Dictionary] = []
var _rest_s := 0.0
var _rest_look := Vector3.ZERO
var _rest_tick := -1
var _fixed := false
var _one_way := false
var _closed_row := false
# The gate the goal lamp marks and the lamps on the ground lead to, -1 before anyone has asked.
var _goal := -1
var _way: GateWay
var _rock_query: PhysicsShapeQueryParameters3D
var _ground_bodies: Array = []
# The ball at the last tick, and its speed evened out: with a crowd alive it is told only every sixth tick.
var _way_ball := Vector3.INF
var _way_v := Vector3.ZERO
var _lit := -1
# The gate the ball last headed for, and for how long now.
var _ahead := -1
var _ahead_s := 0.0
# Which gates the ball has been in front of, outside their mouths, and the shut gate it went through last (-1: none).
var _in_front: Array[bool] = []
var _passed := -1
# How long that gate's bar has been going up, -1 while it is still down.
var _passed_up_s := -1.0
var _last_at := Vector3.INF
var _drifts := false
var _rolled_ms := 0.0
var _seen_s: Array[float] = []
var _armed: Array[bool] = []
var _slow_s: Array[float] = []
var _both_ways: Array[bool] = []
var _step_at := Vector3.INF
var _step_tick := -1
# Physics ticks in which the game ran: a pause is no time.
var _run_ticks := 0
var _mesh_cache := {}
var _curtain_shader := Shader.new()


func _init() -> void:
	add_to_group(KEEP_CLEAR_GROUP)
	add_to_group(SPEECH_KEEP_CLEAR_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(terrain) -> void:
	process_priority = AFTER_LENS
	_terrain = terrain
	visible = false
	if _way == null:
		_way = GateWay.new()
		add_child(_way)
		_way.arrived.connect(calls.emit)
	_way.setup(_floor_at, _way_shut)


# Stands the gates up where a ball at `ball` going `heading` sees them and can roll into each. Where no such place is,
# they wait: the answer is empty, and `step` stands them up as soon as the ball has rolled to where there is one, or, for
# a ball at rest, out of view after REST_S.
# `heading` is the ball's way, as long as its speed where that is known: then the gates stand no nearer than the ball
# comes while they are still shut, unless nothing else has done for LATE_S. `look` is where the player looks, or nothing where that does not count.
func open(part_ids: Array, ball: Vector3, heading: Vector3, held: Array = [], look := Vector3.ZERO) -> Array:
	_ids = part_ids
	_goal = -1
	_held = held.duplicate()
	_ground_bodies = []
	_place(ball, heading, look)
	visible = true
	return offers


func close() -> void:
	visible = false
	if is_instance_valid(_taken):
		_taken.queue_free()
	_taken = null
	_goal = -1
	_way_ball = Vector3.INF
	_way_v = Vector3.ZERO
	if _way != null:
		_way.stop()
	_waiting = false
	offers = []
	_name_rects.clear()
	_shown.clear()
	_detail.clear()
	_rows.clear()
	_above.clear()
	for gate in _gates:
		gate.queue_free()
	_gates.clear()
	beside = {}
	_name_beside()
	_forget()
	_seen_s.clear()
	_armed.clear()
	_slow_s.clear()
	_both_ways.clear()


# The gate a player is sent to, INF while there is none: the one nearest to the ball when it is first asked for. It stays
# until the choice is over.
func goal_at(ball: Vector3) -> Vector3:
	if offers.is_empty():
		return Vector3.INF
	if _goal < 0 or _goal >= offers.size():
		_goal = 0
		for i in offers.size():
			if ball.distance_squared_to(offers[i]["at"]) < ball.distance_squared_to(offers[_goal]["at"]):
				_goal = i
	return offers[_goal]["at"]


func goal() -> int:
	return _goal


# A run that is continued gets the gate it had.
func send_to(index: int) -> void:
	_goal = index


# Where the lamps on the ground are lit now, from the ball to the gate.
func way_lamps() -> Array[Vector3]:
	return _way.spots() if _way != null else [] as Array[Vector3]


func is_open() -> bool:
	return not offers.is_empty()


# The ball was put down elsewhere, as after a fall: it went through no arch on the way.
func ball_put_down() -> void:
	_last_side.clear()
	_last_at = Vector3.INF
	_way_ball = Vector3.INF


# The way a ball is set rolling at `at`, as after a fall: turned as little as it takes for its first seconds to lead past
# every gate. A card is taken by a player who steers for it.
func past_gates(at: Vector3, velocity: Vector3) -> Vector3:
	for k in roundi(180.0 / PAST_TURN_STEP) + 1:
		for turn: float in _both_ways_round(k * PAST_TURN_STEP):
			var way := velocity.rotated(Vector3.UP, deg_to_rad(turn))
			if not _leads_through(at, at + way * PAST_S):
				return way
	return Vector3.ZERO


func _leads_through(from: Vector3, to: Vector3) -> bool:
	for offer in offers:
		var facing: Vector3 = offer["facing"]
		var before: float = (from - offer["at"]).dot(facing)
		var after: float = (to - offer["at"]).dot(facing)
		if before * after > 0.0 or before == after:
			continue
		var cut := from.lerp(to, before / (before - after))
		var side := facing.cross(Vector3.UP).normalized() * PAST_AIR_M
		if [cut, cut + side, cut - side].any(func(at: Vector3) -> bool: return gate_at(Vector3(at.x, offer["at"].y, at.z)) >= 0):
			return true
	return false


# `heading` is where the ball goes, or where the player looks from a ball at rest; without it the ball's own way counts.
func step(ball: Vector3, heading := Vector3.ZERO, look := Vector3.ZERO) -> void:
	if offers.is_empty():
		if _waiting:
			_look_again(ball, heading, look)
		return
	_ball = ball
	# The ball's speed since the last step, counted in physics ticks the game ran; several steps in one tick count no time.
	var tick := _run_ticks
	var dt := float(tick - _step_tick) / Engine.physics_ticks_per_second if _step_tick >= 0 else 0.0
	var speed := ball.distance_to(_step_at) / dt if dt > 0.0 else INF
	if dt > 0.0 or _step_tick < 0:
		_step_tick = tick
		_step_at = ball
	var leaps := _last_at.is_finite() and ball.distance_to(_last_at) > LEAP_M
	var from := _last_at if _last_at.is_finite() and not leaps else ball
	if dt > 0.0 and _last_at.is_finite() and not leaps:
		_read_drift((ball - from).dot(offers[0]["facing"]) / dt, dt)
	for i in offers.size():
		var mouth := in_mouth(ball - offers[i]["at"], offers[i]["facing"])
		if dt > 0.0:
			_slow_s[i] = _slow_s[i] + dt if mouth and speed <= SLOW_MS and dt <= SLOW_GAP_S else 0.0
		if not _armed[i] and _seen_s[i] >= READY_S and (not mouth or _slow_s[i] >= SLOW_S):
			_armed[i] = true
			_both_ways[i] = mouth
			set_gate_state(i, "ready")
			unbarred.emit(i, offers[i]["at"])
	for i in offers.size():
		var along: float = (ball - (offers[i]["at"] as Vector3)).dot(offers[i]["facing"])
		var was: float = along if leaps else _last_side.get(i, along)
		_last_side[i] = along
		var onward := was < 0.0 and along >= 0.0
		if onward or (was > 0.0 and along <= 0.0):
			# Where the ball cut the gate's line: with a crowd alive the steps lie six ticks apart.
			var cut := from.lerp(ball, was / (was - along))
			if gate_at(cut) == i and (onward or _takes_back(i, cut)):
				if _armed[i]:
					_choose(i)
					return
				if onward and _remembers(i, ball - from):
					_passed = i
					_passed_up_s = -1.0
		_in_front[i] = along < 0.0 and (_in_front[i] or not in_mouth(ball - offers[i]["at"], offers[i]["facing"]))
	_give_late(ball, dt)
	if dt > 0.0 and not offers.is_empty():
		var ahead := _gate_ahead(ball, (ball - from) / dt)
		_ahead_s = _ahead_s + dt if ahead == _ahead else 0.0
		_ahead = ahead
		if _lit < 0 or _ahead_s >= (LIT_HOLD_S if ahead < 0 else LIT_TURN_S):
			_light(ahead)
	_last_at = ball


func _look_again(ball: Vector3, heading: Vector3, look: Vector3) -> void:
	var rolled := (ball - _step_at) * Vector3(1.0, 0.0, 1.0)
	if heading.length() > 0.5:
		_heading = heading
	elif rolled.length() > ROLLING_MS / Engine.physics_ticks_per_second:
		_heading = rolled * Engine.physics_ticks_per_second
	_step_at = ball
	_waited_s += 1.0 / Engine.physics_ticks_per_second
	var looks := (look if look != Vector3.ZERO else _heading) * Vector3(1.0, 0.0, 1.0)
	var was_resting := _rest_s >= REST_S
	_count_rest(rolled.length(), looks)
	var resting := _rest_s >= REST_S
	if resting != was_resting:
		_next_try = 0
	var places := _rest_places() if resting else _places()
	var plan := _first_clear(ball, looks if resting else _heading, _asked(), places.slice(_next_try, _next_try + TRIES_A_STEP),
		look if _waited_s < LOOK_S else Vector3.ZERO)
	_next_try = (_next_try + TRIES_A_STEP) % places.size()
	if not plan.is_empty():
		_stand_up(plan)


# The gate a ball goes to that cuts the gates' line at `cut`, -1 for none.
func gate_at(cut: Vector3) -> int:
	var near := _nearest(cut, false)
	if near < 0:
		return -1
	var rel: Vector3 = cut - offers[near]["at"]
	if inside_arch(rel, offers[near]["facing"]):
		return near
	if not _closed_row or not _in_row(cut) or rel.y >= HEIGHT or rel.y <= -SLOPE_BELOW:
		return -1
	var up := _nearest(cut, true)
	return up if up >= 0 else near


# Which gate stands lit, -1 for none: the one the ball goes to if it rolls on as it does.
func lit() -> int:
	return _lit


func _nearest(at: Vector3, only_up: bool) -> int:
	var best := -1
	var best_m := INF
	for i in offers.size():
		var aside := sideways(at - offers[i]["at"], offers[i]["facing"]) - (LIT_STAY_M if i == _lit else 0.0)
		if aside < best_m and (_armed[i] or not only_up):
			best = i
			best_m = aside
	return best


func _in_row(at: Vector3) -> bool:
	var sides := offers.map(func(offer: Dictionary) -> float: return (at - offer["at"]).dot(offer["facing"].cross(Vector3.UP)))
	return sides.min() < REACH_END_M and sides.max() > -REACH_END_M


# How far from its middle gate `index` takes a ball on that side, 1 to the right of its way through and -1 to the left.
func _row_reach(index: int, side: float) -> float:
	var next := INF
	for offer in offers:
		var off: float = (offer["at"] - offers[index]["at"]).dot(offer["facing"].cross(Vector3.UP)) * side
		next = minf(next, off) if off > 0.5 else next
	return maxf(REACH, next * 0.5) if is_finite(next) else REACH_END_M


# Whether gate `i` takes a ball that comes back from behind and cuts its line at `cut`. Through the arch itself always. In
# the row's gaps and beside its last posts only while the stick is held over to a gate: whoever just rolls back there has
# chosen nothing, and whoever turns round to get to a gate is not sent on another lap.
func _takes_back(i: int, cut: Vector3) -> bool:
	if _drifts or not (_both_ways[i] or (_fixed and not _one_way)):
		return false
	return inside_arch(cut - offers[i]["at"], offers[i]["facing"]) or _steers_over(cut)


# Whether the stick is held sideways (PRESSES) to a gate on that side of `at`.
func _steers_over(at: Vector3) -> bool:
	var side: Vector3 = offers[0]["facing"].cross(Vector3.UP)
	var over: float = (steers.call() as Vector3).dot(side) if steers.is_valid() else 0.0
	return absf(over) > PRESSES and offers.any(func(offer: Dictionary) -> bool: return (offer["at"] - at).dot(side) * over > 0.0)


func _read_drift(rolls: float, dt: float) -> void:
	var touched := not steers.is_valid() or (steers.call() as Vector3).length() > TOUCHED
	if touched or absf(rolls - _rolled_ms) > THROWN_MS2 * dt:
		_drifts = false
	elif rolls >= -ROLLS_MS:
		_drifts = true
	_rolled_ms = rolls


# Whether shut gate `i` remembers a ball that goes to it `way`.
func _remembers(i: int, way: Vector3) -> bool:
	var level := way * Vector3(1.0, 0.0, 1.0)
	return _fixed and visible and _in_front[i] and level.dot(offers[i]["facing"]) >= level.length() * ONWARD


func _gate_ahead(ball: Vector3, velocity: Vector3) -> int:
	if _passed >= 0:
		return _passed
	var facing: Vector3 = offers[0]["facing"]
	var along: float = (ball - offers[0]["at"]).dot(facing)
	var closes := -signf(along) * velocity.dot(facing)
	if closes <= 0.0 or absf(along) > closes * (LIT_S if _lit < 0 else LIT_BACK_S):
		return -1
	var cut := ball + velocity * absf(along) / closes
	var i := gate_at(cut)
	if i < 0:
		return -1
	if along > 0.0:
		return i if _armed[i] and _takes_back(i, cut) else -1
	return i if _armed[i] or _remembers(i, velocity) else -1


# The lit gate wears a second, wider frame with an arrow on each post into its mouth, the same from both sides.
func _light(index: int) -> void:
	if index == _lit:
		return
	for i: int in [_lit, index]:
		var mark := _gates[i].get_node_or_null("Lit") as Node3D if i >= 0 and i < _gates.size() else null
		if mark == null:
			continue
		var on := i == index
		if mark.has_meta("fade"):
			(mark.get_meta("fade") as Tween).kill()
			mark.remove_meta("fade")
		mark.visible = on
		mark.scale = Vector3.ONE
		if on and not MotionPrefs.reduced_motion and mark.is_inside_tree():
			mark.scale = Vector3(1.12, 1.06, 1.0)
			var fade := mark.create_tween()
			fade.tween_property(mark, "scale", Vector3.ONE, LIT_FADE_S)
			mark.set_meta("fade", fade)
	_lit = index


# How long the ball has been at rest under one look; several steps in one tick count no time, and neither does a pause.
func _count_rest(rolled_m: float, looks: Vector3) -> void:
	var tick := Engine.get_physics_frames()
	var dt := float(tick - _rest_tick) / Engine.physics_ticks_per_second
	_rest_tick = tick
	if dt > SLOW_GAP_S:
		return
	if _rest_look == Vector3.ZERO or rolled_m > REST_MS * dt or looks.angle_to(_rest_look) > deg_to_rad(REST_TURN_DEG):
		_rest_s = 0.0
		_rest_look = looks
	else:
		_rest_s += dt


# How many gates to look for a place for. Where fewer stand than were asked for, the first parts of the list go: the ones
# earned on top come last.
func _asked() -> int:
	return maxi(clampi(_ids.size(), 1, ROW_SURE), _ids.size() - floori(_waited_s / FEWER_S))


func _forget() -> void:
	_in_front.clear()
	_passed = -1
	_lit = -1
	_ahead = -1
	_last_at = Vector3.INF
	_drifts = false
	_rolled_ms = 0.0


func _give_late(ball: Vector3, dt: float) -> void:
	if _passed < 0 or dt <= 0.0 or not _last_at.is_finite():
		return
	var facing: Vector3 = offers[_passed]["facing"]
	var presses: float = (steers.call() as Vector3).dot(facing) if steers.is_valid() else 0.0
	var rolls := (ball - _last_at).dot(facing) / dt
	var behind := (ball - (offers[_passed]["at"] as Vector3)).dot(facing) >= 0.0
	if not behind or presses < -PRESSES or (presses <= PRESSES and rolls < -ROLLS_MS):
		_passed = -1
		return
	if not _armed[_passed]:
		return
	# The bar starts to go up in the step that opens the gate: that step's own time is before it.
	_passed_up_s = _passed_up_s + minf(dt, SLOW_GAP_S) if _passed_up_s >= 0.0 else 0.0
	if _passed_up_s >= BAR_LIFT_S and (presses > PRESSES or rolls > ROLLS_MS):
		_choose(_passed)


func _choose(index: int) -> void:
	var id: String = offers[index]["part_id"]
	close()
	chosen.emit(id)


# Takes gate `index` for a ball that cannot come through it any more. The gate stays up for TAKEN_S and shows that it is
# spent. Nothing before it has stood drawn for READY_S.
func take(index: int) -> void:
	if index < 0 or index >= offers.size() or _seen_s[index] < READY_S:
		return
	_light(-1)
	set_gate_state(index, "taken")
	var gate: Node3D = _gates.pop_at(index)
	gate.reparent(get_parent())
	# Its name is no longer led along with the view, and the launch word says it. The next park must not find either.
	var said := gate.get_node_or_null("Name") as Label
	if said != null:
		said.visible = false
	gate.create_tween().tween_callback(gate.queue_free).set_delay(TAKEN_S)
	_choose(index)
	_taken = gate


# Whether gate `index` would take a ball that comes in through it now.
func armed(index: int) -> bool:
	return index >= 0 and index < _armed.size() and _armed[index]


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or get_tree().paused:
		return
	_run_ticks += 1
	if offers.is_empty() or not visible or (playing.is_valid() and not playing.call()):
		return
	for i in _seen_s.size():
		_seen_s[i] += delta
	_show_way(delta)


func _show_way(delta: float) -> void:
	var goal_gate := goal_at(_ball) if _ball.is_finite() else Vector3.INF
	if not goal_gate.is_finite() or not _armed[_goal] or _passed >= 0 or (leaves.is_valid() and leaves.call()):
		_way.stop()
		return
	var rolled := (_ball - _way_ball) / delta if _way_ball.is_finite() else Vector3.ZERO
	_way_v = _way_v.lerp(rolled, 1.0 - exp(-delta * WAY_READS))
	_way_ball = _ball
	_way.step(_ball, _way_v, goal_gate, delta)


# Every gate stands up shut and opens once it has been seen; see READY_S.
func _stand_shut() -> void:
	_forget()
	_seen_s.clear()
	_armed.clear()
	_slow_s.clear()
	_both_ways.clear()
	_step_tick = -1
	for i in _gates.size():
		_in_front.append(false)
		_seen_s.append(0.0)
		_armed.append(false)
		_slow_s.append(0.0)
		_both_ways.append(false)
		set_gate_state(i, "locked")


static func sideways(rel: Vector3, facing: Vector3) -> float:
	return absf(rel.dot(facing.cross(Vector3.UP).normalized()))


static func inside_arch(rel: Vector3, facing: Vector3) -> bool:
	return sideways(rel, facing) <= REACH and rel.y < HEIGHT and rel.y > -SLOPE_BELOW


# Whether a ball at `rel` from a gate stands in its mouth. A gate arms only while the ball is out of it, so a ball
# that was in it when it stood up must roll out before it can take that gate.
static func in_mouth(rel: Vector3, facing: Vector3) -> bool:
	return inside_arch(rel, facing) and absf(rel.dot(facing)) < WIDTH


func _build_offer_record(part_id: String, at: Vector3, facing: Vector3) -> Dictionary:
	if ActiveOffers.is_offer(part_id):
		var row: Dictionary = active_row.call(ActiveOffers.active_of(part_id)) if active_row.is_valid() else {}
		return ActiveOffers.gate_record(part_id, row).merged({"at": at, "facing": facing, "width": WIDTH,
			"refill_s": row.get("recharge", 0.0)})
	if Consumables.is_offer(part_id):
		return Consumables.gate_record(part_id).merged({"at": at, "facing": facing, "width": WIDTH})
	var d: Resource = Parts.offer_def(part_id, _held)
	var completes := Parts.completed_by(part_id, _held)
	return {
		"part_id": part_id, "at": at, "facing": facing, "width": WIDTH,
		"name": Parts.display_name(part_id),
		"headline": Parts.offer_headline(part_id, _held),
		"verb": d.verb if d != null else "",
		"punch": d.punch if d != null else 0.0,
		"text": d.text if d != null else "",
		"rarity": d.rarity if d != null else "common",
		"hotwired": not Parts.hotwired(part_id).is_empty(),
		"tier": d.tier if d != null else 1,
		"synergy": Synergies.ROWS[completes]["name"] if completes != "" else "",
		"mark": mark_for.call(part_id) if mark_for.is_valid() else "",
		"family": d.family if d != null else "stat",
		"icon": "cat_" + d.icon_category if d != null and d.icon_category != "" else "",
		"trigger_icon": "trg_" + d.trigger if d != null and d.trigger != "" else "",
		"element_icon": "el_" + d.element if d != null and d.element != "" else "",
	}


func reroll_offers(rng: RandomNumberGenerator, class_id: String, held: Array) -> int:
	if offers.is_empty():
		return 0
	_held = held.duplicate()
	var used: Array = []
	for o in offers:
		if o is Dictionary and o.has("part_id"):
			used.append(String(o["part_id"]))
	var changed := 0
	var next_ids: Array = []
	var spots: Array = []
	var facings: Array = []
	for i in offers.size():
		var o: Dictionary = offers[i]
		var pid := String(o.get("part_id", ""))
		spots.append(o.get("at", Vector3.ZERO))
		facings.append(o.get("facing", Vector3.FORWARD))
		if ActiveOffers.is_offer(pid) or Consumables.is_offer(pid):
			next_ids.append(pid)
			continue
		var d: Resource = Parts.def(pid)
		if d == null:
			next_ids.append(pid)
			continue
		var min_tier := int(d.tier)
		var rarities: Array = ["rare"] if min_tier >= 2 else ["common", "rare"]
		var pool: Array = Parts.offer_pool(class_id, rarities).filter(func(id):
			var pd: Resource = Parts.def(id)
			return pd != null and int(pd.tier) >= min_tier and not (id in used) and not Parts.stacked_out(id, held))
		if min_tier >= 2:
			var impact_pool: Array = pool.filter(func(id): return Parts.is_high_impact(id))
			if not impact_pool.is_empty():
				pool = impact_pool
		if not pool.is_empty():
			pool.sort()
			var picked := String(pool[rng.randi_range(0, pool.size() - 1)])
			next_ids.append(picked)
			used.append(picked)
			changed += 1
		else:
			next_ids.append(pid)
	if changed <= 0:
		return 0
	_ids = next_ids
	for gate in _gates:
		gate.queue_free()
	_gates.clear()
	offers = []
	_shown.clear()
	_detail.clear()
	_rows.clear()
	_above.clear()
	for i in _ids.size():
		var rec := _build_offer_record(String(_ids[i]), spots[i], facings[i])
		offers.append(rec)
		_gates.append(_build_gate(spots[i], facings[i], rec))
	_stand_shut()
	return changed


func _place(ball: Vector3, heading: Vector3, look: Vector3) -> void:
	for gate in _gates:
		gate.queue_free()
	_gates.clear()
	offers = []
	_last_side = {}
	_shown.clear()
	_detail.clear()
	_rows.clear()
	_above.clear()
	_waited_s = 0.0
	_rest_s = 0.0
	_rest_look = Vector3.ZERO
	_rest_tick = Engine.get_physics_frames()
	var plan := choose_placement(ball, heading, look)
	_waiting = plan.is_empty()
	if _waiting:
		_heading = heading
		_next_try = 0
		_step_at = ball
		return
	_stand_up(plan)


func _stand_up(plan: Dictionary) -> void:
	_waiting = false
	_fixed = plan.get("fixed", false)
	_one_way = plan.get("one_way", false)
	_closed_row = _fixed and not plan.get("open_gaps", false)
	var facing: Vector3 = plan["facing"]
	_ids = _ids.slice(_ids.size() - (plan["spots"] as Array).size())
	for i in _ids.size():
		var at: Vector3 = plan["spots"][i]
		var rec := _build_offer_record(String(_ids[i]), at, facing)
		offers.append(rec)
		_gates.append(_build_gate(at, facing, rec))
	if _closed_row:
		for i in _gates.size():
			_paint_arms(i)
	_stand_shut()


# Where the gates would stand for a ball at `ball` going `heading`, or nothing where no place will do.
func choose_placement(ball: Vector3, heading: Vector3, look := Vector3.ZERO) -> Dictionary:
	var count := maxi(1, _ids.size())
	for shown in range(count, 0, -1):
		var fixed := _slot_plan(shown)
		if not fixed.is_empty():
			return fixed
	return _first_clear(ball, heading, count, _places(), look)


# Every place to try, in order of preference.
func _places() -> Array[Dictionary]:
	if _tries.is_empty():
		for k in roundi(TURN_MOST / TURN_STEP) + 1:
			for turn: float in _both_ways_round(k * TURN_STEP):
				for distance: float in DISTANCES:
					for spread: float in SPREADS:
						_tries.append({"turn": turn, "skew": 0.0, "distance": distance, "spread": spread, "climb": CLIMB_TOLERANCE, "far": false})
		for k in floori(TURN_MOST / FAR_TURN_STEP) + 1:
			for turn: float in _both_ways_round(k * FAR_TURN_STEP):
				for skew: float in SKEWS:
					for distance: float in FAR_DISTANCES:
						for spread: float in FAR_SPREADS:
							_tries.append({"turn": turn, "skew": skew, "distance": distance, "spread": spread, "climb": FAR_CLIMB, "far": true})
	return _tries


# Every place round a ball at rest: the smallest turn first, then level ways before climbs, then the nearest.
func _rest_places() -> Array[Dictionary]:
	if _rest_tries.is_empty():
		for k in roundi(180.0 / REST_TURN_STEP) + 1:
			for turn: float in _both_ways_round(k * REST_TURN_STEP):
				for distance: float in DISTANCES:
					for spread: float in SPREADS:
						_rest_tries.append({"turn": turn, "skew": 0.0, "distance": distance, "spread": spread, "climb": CLIMB_TOLERANCE, "far": false, "behind": true})
				for skew: float in SKEWS:
					for distance: float in FAR_DISTANCES:
						for spread: float in FAR_SPREADS:
							_rest_tries.append({"turn": turn, "skew": skew, "distance": distance, "spread": spread, "climb": FAR_CLIMB, "far": true, "behind": true})
	return _rest_tries


static func _both_ways_round(turn: float) -> Array:
	return [turn, -turn] if turn > 0.0 else [0.0]


# The first of `places` that will do. One marked "behind" counts as in view once the player has turned to it.
func _first_clear(ball: Vector3, heading: Vector3, count: int, places: Array[Dictionary], look: Vector3) -> Dictionary:
	var base := Vector3(heading.x, 0.0, heading.z).normalized()
	if base.length() < 0.5:
		base = Vector3.FORWARD
	var exclude := _prop_probe_exclude()
	var seen := Vector3(look.x, 0.0, look.z).normalized()
	var nearest := minf(heading.length() * ARRIVE_S, DISTANCES[-1]) if _waited_s < LATE_S else 0.0
	for place in places:
		if place["distance"] < nearest:
			continue
		var out := base.rotated(Vector3.UP, deg_to_rad(place["turn"]))
		var facing := out.rotated(Vector3.UP, deg_to_rad(place["skew"]))
		var spots := _row(ball + out * place["distance"], facing, place["spread"], count)
		var rests: bool = place.get("behind", false)
		var ahead := out if rests else base
		# Two gates can always leave the ball's line free between them or beside them; a longer row may have to stand on it.
		var off_course: bool = count <= 2 or not place["far"]
		# Nor does one stand on the look of a ball at rest: whoever rolls off straight ahead would take a card unasked.
		if not spots.all(func(at: Vector3): return in_view(at, ball, ahead) and not (off_course and on_course(at, ball, ahead)) and not (rests and on_course(at, ball, base))):
			continue
		if seen != Vector3.ZERO and not spots.all(func(at: Vector3): return in_view(at, ball, seen)):
			continue
		var climb := _climb(ball, spots)
		var highest: float = FAST_CLIMB if place["far"] and heading.length() >= FAST_MS else place["climb"]
		if climb <= highest and not spots.any(func(at: Vector3): return _lane_blocked(at, facing, exclude) or _way_blocked(ball, at, WAY_STEP, exclude)):
			return {"facing": facing, "spots": spots, "climb": climb, "distance": place["distance"], "blocked": false}
	return {}


func _slot_plan(count: int) -> Dictionary:
	var m = _terrain.map() if _terrain.has_method("map") else null
	if m == null or not "gate_slots" in m or (m.gate_slots as Array).is_empty():
		return {}
	var slots: Array = m.gate_slots
	var facing: Vector3 = slots[0]["facing"]
	var spots: Array[Vector3] = []
	if count > slots.size():
		var first: Vector2 = slots[0]["at"]
		var last: Vector2 = slots[-1]["at"]
		var centre := (first + last) * 0.5
		var across := facing.cross(Vector3.UP)
		var step := Vector2(across.x, across.z).normalized() * 2.0 * SPREAD
		if slots.size() > 1:
			step = (last - first) / float(slots.size() - 1)
		var ground := 0.0
		for slot in slots:
			ground += _terrain.height(slot["at"].x, slot["at"].y) / slots.size()
		for i in count:
			var at := centre + step * (float(i) - (count - 1) * 0.5)
			if slots.size() > 1 and absf(_terrain.height(at.x, at.y) - ground) > SLOT_LINE_DROP:
				return {}
			spots.append(_terrain.drop_point(at.x, at.y, 0.0))
		return {"facing": facing, "spots": spots, "climb": 0.0, "distance": 0.0, "blocked": false, "fixed": true, "one_way": slots[0].get("one_way", false), "open_gaps": slots[0].get("open_gaps", false)}
	for i in count:
		var pick := (slots.size() - 1) / 2 if count == 1 else roundi(float(i) * (slots.size() - 1) / (count - 1))
		var at: Vector2 = slots[mini(pick, slots.size() - 1)]["at"]
		spots.append(_terrain.drop_point(at.x, at.y, 0.0))
	return {"facing": facing, "spots": spots, "climb": 0.0, "distance": 0.0, "blocked": false, "fixed": true, "one_way": slots[0].get("one_way", false), "open_gaps": slots[0].get("open_gaps", false)}


func _row(middle: Vector3, facing: Vector3, spread: float, count: int) -> Array[Vector3]:
	var side := facing.cross(Vector3.UP).normalized()
	var spots: Array[Vector3] = []
	for i in count:
		var spot := middle + side * (float(i) - (count - 1) * 0.5) * 2.0 * spread
		spots.append(_terrain.drop_point(spot.x, spot.z, 0.0))
	return spots


# The highest the ground rises over the ball's own on its straight ways to the spots.
func _climb(ball: Vector3, spots: Array[Vector3]) -> float:
	var climb := -INF
	for spot in spots:
		for k in PATH_SAMPLES + 1:
			var p := ball.lerp(spot, float(k) / PATH_SAMPLES)
			climb = maxf(climb, _terrain.height(p.x, p.z))
	return climb - _terrain.height(ball.x, ball.z)


# Whether a gate at `at` stands in the view of a player whose ball at `ball` goes `heading`.
static func in_view(at: Vector3, ball: Vector3, heading: Vector3) -> bool:
	var rel := Vector3(at.x - ball.x, 0.0, at.z - ball.z)
	return rel.angle_to(heading) <= deg_to_rad(VIEW_DEG)


# Whether a ball at `ball` going `heading` would run into a gate standing at `at` without turning.
static func on_course(at: Vector3, ball: Vector3, heading: Vector3) -> bool:
	var rel := Vector3(at.x - ball.x, 0.0, at.z - ball.z)
	return rel.dot(heading) > 0.0 and absf(rel.dot(heading.cross(Vector3.UP).normalized())) < COURSE_M


func _prop_probe_exclude() -> Array:
	if _terrain == null or not _terrain.has_method("geometry_root"):
		return []
	var holder: Node3D = _terrain.geometry_root(_terrain.stage)
	if holder == null:
		return []
	var ground := holder.get_node_or_null("Ground")
	var exclude: Array[RID] = []
	if ground == null:
		return exclude
	if ground is CollisionObject3D:
		exclude.append(ground.get_rid())
	for body in ground.find_children("*", "CollisionObject3D", true, false):
		exclude.append(body.get_rid())
	return exclude


# Whether a ball can roll straight in through a gate standing at `at` and facing `facing`.
func lane_clear(at: Vector3, facing: Vector3) -> bool:
	return not _lane_blocked(at, facing, _prop_probe_exclude())


func _lane_blocked(spot: Vector3, facing: Vector3, exclude: Array) -> bool:
	var start := spot - facing * RUN_IN
	return _stands_inside(start, exclude) or _way_blocked(start, spot + facing * RUN_OUT, PROBE_STEP, exclude)


# Whether something stands in a ball's way over the ground between two places. What it touches where it starts does not
# count.
func _way_blocked(from_xz: Vector3, to_xz: Vector3, step_m: float, exclude: Array) -> bool:
	var steps := maxi(1, ceili(Vector2(to_xz.x - from_xz.x, to_xz.z - from_xz.z).length() / step_m))
	for i in steps:
		var from := from_xz.lerp(to_xz, float(i) / steps)
		# A cast passes through whatever it starts inside, so the end of the first one is looked at too.
		if i == 1 and _stands_inside(from, exclude):
			return true
		if _segment_blocked(from, from_xz.lerp(to_xz, float(i + 1) / steps), exclude):
			return true
	return false


func _stands_inside(at: Vector3, exclude: Array) -> bool:
	var space := _space()
	return space != null and is_finite(_terrain.height(at.x, at.z)) and not space.intersect_shape(_probe(at, exclude), 1).is_empty()


func _segment_blocked(from_xz: Vector3, to_xz: Vector3, exclude: Array) -> bool:
	var space := _space()
	if space == null:
		return false
	if not is_finite(_terrain.height(from_xz.x, from_xz.z)) or not is_finite(_terrain.height(to_xz.x, to_xz.z)):
		return true
	var query := _probe(from_xz, exclude)
	query.motion = _probe_centre(to_xz) - query.transform.origin
	return space.cast_motion(query)[1] < 1.0


# The height a ball rolls on at x, z: the ground, or a level floor that lies over it. What is no wider than a crate, and
# the rock that stands in the ground, is no floor.
func _floor_at(x: float, z: float) -> float:
	var height: float = _terrain.height(x, z)
	if _space() == null or not is_finite(height):
		return height
	if _ground_bodies.is_empty():
		_ground_bodies = _prop_probe_exclude()
	var floor_y := _over(x, z, height)
	if is_finite(floor_y) and [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].all(func(side: Vector2) -> bool:
			return absf(_over(x + side.x * FLOOR_HALF_M, z + side.y * FLOOR_HALF_M, height) - floor_y) < 0.1):
		return floor_y
	return height


# The height of what lies over `height` at x, z, the ground itself left out. INF for nothing.
func _over(x: float, z: float, height: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, height + FLOOR_M, z), Vector3(x, height, z), 1, _ground_bodies)
	var hit := _space().intersect_ray(query)
	return hit.position.y if not hit.is_empty() else INF


# Whether a way to the goal gate may not lead from one place on the ground to the other: over rock, or through the row at
# a place where another gate takes the ball.
func _way_shut(from: Vector3, to: Vector3) -> bool:
	for i in offers.size():
		var facing: Vector3 = offers[i]["facing"]
		var before: float = (from - offers[i]["at"]).dot(facing)
		var after: float = (to - offers[i]["at"]).dot(facing)
		if before * after < 0.0 and not gate_at(from.lerp(to, before / (before - after))) in [-1, _goal]:
			return true
	return _rock_between(from, to)


# Whether something higher than a ball rolls over stands between two places on the ground.
func _rock_between(from: Vector3, to: Vector3) -> bool:
	var space := _space()
	if space == null:
		return false
	if _rock_query == null:
		_rock_query = PhysicsShapeQueryParameters3D.new()
		_rock_query.shape = SphereShape3D.new()
		_rock_query.shape.radius = PROBE_RADIUS
		_rock_query.collision_mask = 1
	_rock_query.transform.origin = from + Vector3.UP * (PROBE_RADIUS + ROLLS_OVER_M)
	_rock_query.motion = to - from
	return space.cast_motion(_rock_query)[1] < 1.0


func _space() -> PhysicsDirectSpaceState3D:
	var world := get_world_3d() if is_inside_tree() else null
	return world.direct_space_state if world != null else null


func _probe(at: Vector3, exclude: Array) -> PhysicsShapeQueryParameters3D:
	var sphere := SphereShape3D.new()
	sphere.radius = PROBE_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = 1
	query.exclude = exclude
	query.transform = Transform3D(Basis.IDENTITY, _probe_centre(at))
	return query


# Held straight up over a bank, a ball-sized probe would touch the very ground a ball rolls on, and in a boss bowl that
# ground is one body with the pieces standing on it.
func _probe_centre(at: Vector3) -> Vector3:
	var h: float = _terrain.height(at.x, at.z)
	var rise_x := _rise(h, at.x + SLOPE_STEP, at.z) - _rise(h, at.x - SLOPE_STEP, at.z)
	var rise_z := _rise(h, at.x, at.z + SLOPE_STEP) - _rise(h, at.x, at.z - SLOPE_STEP)
	var normal := Vector3(-rise_x, 2.0 * SLOPE_STEP, -rise_z).normalized()
	return Vector3(at.x, h, at.z) + normal * (PROBE_RADIUS + PROBE_LIFT)


func _rise(h: float, x: float, z: float) -> float:
	var there: float = _terrain.height(x, z)
	return there - h if is_finite(there) else 0.0


static func rarity_color(rarity: String) -> Color:
	var id := ItemGen.resolve_rarity(rarity)
	return ItemGen.RARITY[id]["color"] if id != "" else ItemGen.RARITY["common"]["color"]


static func roll_cobalt_boss_picks(rng: RandomNumberGenerator, class_id: String, held: Array, count := 2, stage := 1) -> Array:
	var plain: Array = Parts.offer_pool(class_id, ["rare"]).filter(func(key): return not Parts.changes_behaviour(key))
	var picks: Array = Parts.roll_for_stage(rng, ["rare"], class_id, held, count, stage, plain, {}, true)
	if picks.size() < count:
		var more: Array = Parts.roll_for_stage(rng, ["rare"], class_id, held, count - picks.size(), stage, picks, {}, true)
		picks.append_array(more)
	return picks


static func glyph_ids(offer: Dictionary) -> Array:
	return [offer.get("icon", ""), offer.get("trigger_icon", ""), offer.get("element_icon", "")] \
		.filter(func(id): return id != "")


static func prompt_parts(offer: Dictionary) -> Dictionary:
	var words: PackedStringArray = String(offer.get("name", "")).split(" ", false)
	var title := " ".join(words.slice(0, WorldPrompt.TITLE_WORDS))
	var first := String(offer.get("text", ""))
	if first == "":
		first = String(offer.get("verb", ""))
	if offer.get("punch", 0.0) > 0.0 and not "punch" in first.to_lower():
		first += ", +%d punch" % int(offer["punch"])
	var lines := PackedStringArray([first])
	if offer.get("active", "") != "":
		var refill := float(offer.get("refill_s", 0.0))
		var maker := ActiveOffers.maker_name(offer)
		var caption := (("%ds refill   " % refill if refill > 0.0 else "") + maker).strip_edges()
		if not caption.is_empty():
			lines.append(caption)
	elif offer.get("price", 0) > 0:
		lines.append(WorldPrompt.price_line(offer["price"], offer["purse"]))
	elif offer.get("synergy", "") != "":
		lines.append("Completes %s" % String(offer["synergy"]))
	elif offer.get("mark", "") != "":
		lines.append(offer["mark"])
	return {"title": title, "detail": "\n".join(lines), "icon": "obj_gate"}


func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


func _gate_post_mesh() -> ArrayMesh:
	return _cached_mesh("gate_post", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.22, 0.0), Vector3(1.18, 0.44, 1.18), 0.05, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.56, 0.0), Vector3(0.92, 0.26, 0.92), 0.04, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, HEIGHT * 0.5, 0.0), Vector3(0.56, HEIGHT - 0.5, 0.62), 0.05, 0.45)
		for y in [1.8, HEIGHT * 0.52, HEIGHT - 1.2]:
			CraftMeshes.bevel_box(st, Vector3(0.0, y, 0.0), Vector3(0.76, 0.26, 0.78), 0.035, 0.6)
		CraftMeshes.bevel_box(st, Vector3(0.0, HEIGHT - 0.18, 0.0), Vector3(0.96, 0.42, 0.96), 0.05, 0.5)
		for sx in [-0.42, 0.42]:
			for sz in [-0.42, 0.42]:
				CraftMeshes.bevel_cyl(st, Vector3(sx, 0.47, sz), 0.055, 0.05, 0.08, 6, 0.01, 1.0)
	)


# On a slope the arch stands level, so the lower of its posts gets a pier down into the ground.
func _stand_on_ground(gate: Node3D, x: float, paint: Material) -> void:
	var foot := gate.to_global(Vector3(x, 0.0, 0.0))
	var gap: float = foot.y - _terrain.height(foot.x, foot.z)
	if gap <= FOOT_M:
		return
	var long := gap + PIER_IN_M
	var pier := MeshInstance3D.new()
	pier.name = "PierL" if x < 0.0 else "PierR"
	pier.mesh = CraftMeshes.bevel_prop_box(Vector3(1.0, long, 1.0))
	pier.material_override = paint
	pier.position = Vector3(x, FOOT_M - long * 0.5, 0.0)
	gate.add_child(pier)


func _gate_crossbar_mesh() -> ArrayMesh:
	return _cached_mesh("gate_crossbar", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.0, 0.0), Vector3(WIDTH + 1.1, 0.62, 0.72), 0.06, 0.45)
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.36, 0.0), Vector3(WIDTH - 0.4, 0.18, 0.44), 0.035, 0.6)
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.46, 0.0), Vector3(2.1, 0.28, 0.86), 0.045, 0.6)
		for sx in [-WIDTH * 0.5, WIDTH * 0.5]:
			CraftMeshes.bevel_box(st, Vector3(sx, -0.34, 0.0), Vector3(0.88, 0.24, 0.82), 0.03, 0.6)
	)


func _gate_status_strips_mesh() -> ArrayMesh:
	return _cached_mesh("gate_status_strips", func(st: SurfaceTool):
		for sx: float in [-1.0, 1.0]:
			var x := sx * (WIDTH * 0.5 - 0.32)
			CraftMeshes.bevel_box(st, Vector3(x, HEIGHT * 0.52, 0.0), Vector3(0.14, HEIGHT - 1.3, 0.22), 0.025, 0.8)
		CraftMeshes.bevel_box(st, Vector3(0.0, HEIGHT - 0.36, 0.0), Vector3(WIDTH - 0.7, 0.14, 0.24), 0.025, 0.8)
	)


func _gate_lock_bar_mesh() -> ArrayMesh:
	return _cached_mesh("gate_lock_bar", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.0, 0.0), Vector3(WIDTH - 0.4, 0.38, 0.36), 0.04, 0.6)
		for x in [-WIDTH * 0.32, 0.0, WIDTH * 0.32]:
			CraftMeshes.bevel_box(st, Vector3(x, 0.0, 0.0), Vector3(0.32, 0.52, 0.44), 0.03, 0.8)
	)


func _gate_lit_mesh() -> ArrayMesh:
	return _cached_mesh("gate_lit", func(st: SurfaceTool):
		var side := WIDTH * 0.5 + 0.85
		CraftMeshes.bevel_box(st, Vector3(0.0, HEIGHT + 0.62, 0.0), Vector3(side * 2.0 + 0.4, 0.4, 0.5), 0.04, 0.8)
		for sx: float in [-1.0, 1.0]:
			CraftMeshes.bevel_box(st, Vector3(sx * side, (HEIGHT + 0.8) * 0.5, 0.0), Vector3(0.4, HEIGHT + 0.8, 0.5), 0.04, 0.8)
			for sy: float in [-1.0, 1.0]:
				CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(1.7, 0.42, 0.5), 0.04, 0.8,
					Transform3D(Basis(Vector3.BACK, -sx * sy * PI * 0.25), Vector3(sx * (side - 0.95), HEIGHT * 0.5 + sy * 0.5, 0.0)))
	)


static func _gate_topper_mesh(rarity: String) -> ArrayMesh:
	var resolved := ItemGen.resolve_rarity(rarity)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match resolved:
		"rare", "relic", "evolved":
			var tall := 2.4 if resolved != "rare" else 1.75
			CraftMeshes.bevel_box(st, Vector3(0.0, 0.0, 0.0), Vector3(1.5, tall * 0.55, 0.42), 0.07, 0.7,
				Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3.ZERO))
			CraftMeshes.bevel_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.62, tall, 0.54), 0.06, 0.7)
			CraftMeshes.bevel_cyl(st, Vector3(0.0, -tall * 0.42, 0.0), 0.32, 0.44, 0.24, 8, 0.03, 0.8)
		_:
			CraftMeshes.bevel_box(st, Vector3(0.0, 0.0, 0.0), Vector3(1.68, 0.52, 0.46), 0.06, 0.7)
			CraftMeshes.bevel_box(st, Vector3(0.0, 0.0, 0.0), Vector3(1.24, 0.72, 0.34), 0.05, 0.7)
			for sx in [-0.62, 0.62]:
				CraftMeshes.bevel_cyl(st, Vector3(sx, 0.0, 0.24), 0.06, 0.05, 0.08, 6, 0.01, 1.0,
					Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	st.generate_tangents()
	var built: ArrayMesh = st.commit()
	built.set_meta("topper_shape", "prism" if resolved in ["rare", "relic", "evolved"] else "slab")
	return built


func _relic_heart_mesh() -> ArrayMesh:
	return _cached_mesh("gate_relic_heart", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.42, 0.42, 0.84, 8, 0.12, 0.9)
	)


static func _hotwired_stripe_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(2.45, 0.22, 0.56), 0.035, 0.8)
	st.generate_tangents()
	return st.commit()


func _threshold(gate: Node3D, tint: Color) -> void:
	var curtain := MeshInstance3D.new()
	curtain.name = "Curtain"
	curtain.mesh = _cached_mesh("threshold", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3.UP * HEIGHT * 0.5, Vector3(WIDTH - 0.7, HEIGHT, 0.04), 0.0))
	var shimmer := ShaderMaterial.new()
	shimmer.shader = _curtain_shader
	if _curtain_shader.code.is_empty():
		_curtain_shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color;
uniform float drift;
uniform float strength;
varying vec3 local_at;
void vertex() {
	local_at = VERTEX;
}
void fragment() {
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	float thread = sin(local_at.x * 6.0 + sin(local_at.y * 1.6 - drift));
	float edge = smoothstep(2.3, 3.65, abs(local_at.x));
	ALBEDO = tint;
	ALPHA = strength * (0.07 + 0.04 * thread + 0.24 * edge + 0.16 * fresnel);
}
"""
	shimmer.set_shader_parameter("tint", tint)
	shimmer.set_shader_parameter("strength", FlashGuard.info(1.0))
	curtain.material_override = shimmer
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(curtain)
	var runway := MeshInstance3D.new()
	runway.name = "Chevrons"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [1.0, 2.9, 4.8]:
		for side: float in [-1.0, 1.0]:
			for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				var p := Vector3(uv.x * side * 2.1, 0, z + uv.x * 1.1 + uv.y * 0.47)
				var world := gate.to_global(p)
				p.y = float(_terrain.height(world.x, world.z)) - gate.global_position.y + 0.09
				st.add_vertex(p)
	runway.mesh = st.commit()
	var paint := Palette.unshaded(tint)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	runway.material_override = paint
	runway.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	curtain.add_child(runway)


# Two arms on the ground on each side of the arch, from as far out as the gate takes a ball to its posts: whatever rolls in
# between them is led in.
func _paint_arms(index: int) -> void:
	var gate := _gates[index]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := Vector2(WIDTH * 0.5 + 0.6, 0.6)
	for corner: Vector2 in [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]:
		var side := corner.x
		if _one_way and corner.y < 0.0:
			continue
		var outer := Vector2(_row_reach(index, side) - ARMS_WIDE_M, ARMS_OUT_M)
		var steps := ceili(outer.distance_to(inner))
		for i in steps:
			var quad: Array[Vector2] = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]
			# Mirrored, the painted side would lie face down.
			if corner.x * corner.y < 0.0:
				quad.reverse()
			for uv in quad:
				var on := inner.lerp(outer, (i + uv.y) / steps)
				var p := Vector3((on.x + uv.x * ARMS_WIDE_M) * side, 0.0, on.y * corner.y)
				var world := gate.to_global(p)
				p.y = float(_terrain.height(world.x, world.z)) - gate.global_position.y + 0.09
				st.add_vertex(p)
	var arms := MeshInstance3D.new()
	arms.name = "Arms"
	arms.mesh = st.commit()
	arms.material_override = (gate.get_node("Curtain/Chevrons") as MeshInstance3D).material_override
	arms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.get_node("Curtain").add_child(arms)


func _build_gate(at: Vector3, facing: Vector3, offer: Dictionary) -> Node3D:
	var gate := Node3D.new()
	add_child(gate)
	gate.global_position = at
	gate.global_basis = Basis.looking_at(facing, Vector3.UP)
	var tint := rarity_color(offer["rarity"])
	_threshold(gate, tint)
	var frame := Node3D.new()
	frame.name = "ArchFrame"
	gate.add_child(frame)
	var frame_mat := CraftMeshes.weathered_material(Palette.STEEL.lerp(tint, 0.28), 0.56, 0.42, 0.18, "gate_frame", true)
	var strip_mat := StandardMaterial3D.new()
	strip_mat.resource_name = "gate_strip"
	strip_mat.albedo_color = tint
	strip_mat.emission_enabled = true
	strip_mat.emission = tint
	strip_mat.emission_energy_multiplier = FlashGuard.emit(1.65)
	strip_mat.roughness = 0.3

	for x in [-WIDTH * 0.5, WIDTH * 0.5]:
		var post := MeshInstance3D.new()
		post.name = "PostL" if x < 0.0 else "PostR"
		post.mesh = _gate_post_mesh()
		post.material_override = frame_mat
		post.position = Vector3(x, 0.0, 0.0)
		frame.add_child(post)
		_stand_on_ground(gate, x, frame_mat)
	var bar := MeshInstance3D.new()
	bar.name = "Crossbar"
	bar.mesh = _gate_crossbar_mesh()
	bar.material_override = frame_mat
	bar.position = Vector3(0.0, HEIGHT, 0.0)
	frame.add_child(bar)

	var strips := MeshInstance3D.new()
	strips.name = "StatusStrips"
	strips.mesh = _gate_status_strips_mesh()
	strips.material_override = strip_mat
	strips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(strips)

	var lock_bar := MeshInstance3D.new()
	lock_bar.name = "LockBar"
	lock_bar.mesh = _gate_lock_bar_mesh()
	lock_bar.material_override = CraftMeshes.weathered_material(Palette.RUST.lerp(Palette.CHARCOAL, 0.45), 0.72, 0.35, 0.0, "gate_lock", true)
	lock_bar.position = BAR_REST
	lock_bar.visible = false
	frame.add_child(lock_bar)

	var lit_mark := Node3D.new()
	lit_mark.name = "Lit"
	lit_mark.visible = false
	gate.add_child(lit_mark)
	var lit_frame := MeshInstance3D.new()
	lit_frame.name = "LitFrame"
	lit_frame.mesh = _gate_lit_mesh()
	lit_frame.material_override = Palette.unshaded(tint.lerp(Color.WHITE, 0.55))
	lit_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lit_mark.add_child(lit_frame)

	var topper_mat := StandardMaterial3D.new()
	topper_mat.resource_name = "gate_topper"
	topper_mat.albedo_color = tint
	topper_mat.emission_enabled = true
	topper_mat.emission = tint
	topper_mat.emission_energy_multiplier = FlashGuard.emit(2.2)
	topper_mat.metallic = 0.35
	topper_mat.roughness = 0.32
	var topper := _topper(offer["rarity"], topper_mat)
	topper.name = "Topper"
	topper.position = Vector3(0.0, HEIGHT + 1.35, 0.0)
	gate.add_child(topper)
	if offer.get("hotwired", false):
		topper.add_child(_stripe())
	if offer["rarity"] == "relic":
		var heart := MeshInstance3D.new()
		heart.name = "RelicHeart"
		heart.mesh = _relic_heart_mesh()
		heart.material_override = Palette.solid(Palette.ARC, 2.4)
		topper.add_child(heart)
	var ids := glyph_ids(offer)
	for i in ids.size():
		var glyph := Sprite3D.new()
		glyph.name = "Glyph%d" % i
		glyph.texture = Icons.texture(ids[i])
		glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glyph.pixel_size = 0.018
		glyph.modulate = Icons.tint(ids[i], tint.lerp(Color.WHITE, 0.4))
		glyph.position = Vector3((float(i) - (ids.size() - 1) * 0.5) * 1.5, HEIGHT + 2.9, 0.0)
		gate.add_child(glyph)
	gate.set_meta("pulse", offer["synergy"] != "")
	gate.set_meta("state", "ready")
	gate.set_meta("tint", tint)
	gate.set_meta("frame_mat", frame_mat)
	gate.set_meta("strip_mat", strip_mat)
	gate.set_meta("topper_mat", topper_mat)
	gate.set_meta("phase", float(absi(hash("%s:%.1f:%.1f" % [String(offer.get("part_id", "")), at.x, at.z])) % 360) * 0.01745)
	gate.add_child(_name_prompt(offer, tint))
	return gate


func set_gate_state(index: int, state: String) -> void:
	if index < 0 or index >= _gates.size():
		return
	var gate: Node3D = _gates[index]
	if not is_instance_valid(gate):
		return
	var normalized := state if state in ["ready", "locked", "taken"] else "ready"
	var was := String(gate.get_meta("state", "ready"))
	gate.set_meta("state", normalized)
	if normalized != was:
		_end_lift(gate)
	_apply_gate_state_look(gate)
	if was == "locked" and normalized == "ready":
		_lift_bar(gate)


# The bar rises out of the arch, then is gone; with reduced motion it is gone at once.
func _lift_bar(gate: Node3D) -> void:
	var bar := gate.get_node_or_null("ArchFrame/LockBar") as Node3D
	if bar == null or MotionPrefs.reduced_motion or not gate.is_inside_tree():
		return
	bar.visible = true
	var lift := gate.create_tween()
	lift.tween_property(bar, "position:y", HEIGHT * 0.95, BAR_LIFT_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	lift.tween_callback(func() -> void:
		bar.visible = String(gate.get_meta("state", "ready")) == "locked"
		bar.position = BAR_REST)
	gate.set_meta("lift", lift)


# A lift still under way stops the moment the gate changes again, with the bar back where it rests.
func _end_lift(gate: Node3D) -> void:
	if not gate.has_meta("lift"):
		return
	(gate.get_meta("lift") as Tween).kill()
	gate.remove_meta("lift")
	var bar := gate.get_node_or_null("ArchFrame/LockBar") as Node3D
	if bar != null:
		bar.position = BAR_REST


func gate_state(index: int) -> String:
	if index < 0 or index >= _gates.size() or not is_instance_valid(_gates[index]):
		return ""
	return String(_gates[index].get_meta("state", "ready"))


func _apply_gate_state_look(gate: Node3D) -> void:
	var st := String(gate.get_meta("state", "ready"))
	var tint: Color = gate.get_meta("tint", Palette.ARC)
	var frame_mat := gate.get_meta("frame_mat") as StandardMaterial3D if gate.has_meta("frame_mat") else null
	var strip_mat := gate.get_meta("strip_mat") as StandardMaterial3D if gate.has_meta("strip_mat") else null
	var topper_mat := gate.get_meta("topper_mat") as StandardMaterial3D if gate.has_meta("topper_mat") else null
	var lock_bar := gate.get_node_or_null("ArchFrame/LockBar") as Node3D
	var topper := gate.get_node_or_null("Topper") as Node3D
	gate.get_node("Curtain").visible = st == "ready"
	if lock_bar != null:
		lock_bar.visible = st == "locked"
	match st:
		"locked":
			if frame_mat != null:
				frame_mat.albedo_color = Palette.SLATE.darkened(0.35)
				frame_mat.emission_energy_multiplier = 0.0
			if strip_mat != null:
				strip_mat.albedo_color = Palette.RUST.darkened(0.25)
				strip_mat.emission = Palette.RUST
				strip_mat.emission_energy_multiplier = 0.25
			if topper_mat != null:
				topper_mat.albedo_color = Palette.SLATE
				topper_mat.emission = Palette.SLATE
				topper_mat.emission_energy_multiplier = 0.15
			if topper != null:
				topper.position.y = HEIGHT + 1.1
				topper.scale = Vector3.ONE * 0.72
		"taken":
			if frame_mat != null:
				frame_mat.albedo_color = Palette.OLD_VERDIGRIS.lerp(Palette.CHARCOAL, 0.35)
				frame_mat.emission_energy_multiplier = 0.08
			if strip_mat != null:
				strip_mat.albedo_color = Palette.AMBER.darkened(0.3)
				strip_mat.emission = Palette.AMBER
				strip_mat.emission_energy_multiplier = 0.45
			if topper_mat != null:
				topper_mat.albedo_color = Palette.AMBER
				topper_mat.emission = Palette.AMBER
				topper_mat.emission_energy_multiplier = 0.65
			if topper != null:
				topper.position.y = HEIGHT + 2.35
				topper.scale = Vector3.ONE * 0.55
		_:
			if frame_mat != null:
				frame_mat.albedo_color = Palette.STEEL.lerp(tint, 0.28)
				frame_mat.emission_energy_multiplier = 0.18
			if strip_mat != null:
				strip_mat.albedo_color = tint
				strip_mat.emission = tint
				strip_mat.emission_energy_multiplier = FlashGuard.emit(1.65)
			if topper_mat != null:
				topper_mat.albedo_color = tint
				topper_mat.emission = tint
				topper_mat.emission_energy_multiplier = FlashGuard.emit(2.2)
			if topper != null:
				topper.position.y = HEIGHT + 1.35
				topper.scale = Vector3.ONE


static func _name_prompt(offer: Dictionary, tint: Color, verb := "") -> Label:
	var parts := prompt_parts(offer)
	var prompt := WorldPrompt.new()
	prompt.name = "Name"
	prompt.owner_placed = true
	prompt.set_parts(parts["title"], parts["detail"], parts["icon"])
	prompt.set_key(verb)
	prompt.set_equipment(String(offer.get("part_id", "")))
	prompt.add_theme_color_override("font_color", tint.lerp(Color.WHITE, 0.25))
	prompt.visible = false
	var one := PackedStringArray([parts["title"]])
	var two := WorldPrompt.split_name(parts["title"])
	var lines := String(parts["detail"]).split("\n", false)
	var big := WorldPrompt.SIGN_NAME_SIZE
	var small := WorldPrompt.SIGN_DETAIL_SIZE
	var font := UiFonts.bold()
	var detail_w := 0.0
	for line in lines:
		detail_w = maxf(detail_w, WorldPrompt.row_width(line, small))
	if verb != "":
		detail_w = maxf(detail_w, WorldPrompt.row_width(lines[-1], small) + prompt.cap_width())
	var two_w := 0.0
	for row in two:
		two_w = maxf(two_w, WorldPrompt.row_width(row, big))
	# Keep the full sightline for names. The fitted mark arrives with the effect when both fit.
	var title_w := WorldPrompt.row_width(one[0], big)
	prompt.set_meta("fit", {
		"w1": title_w + 2.0 * WorldPrompt.SIGN_PAD,
		"w2": two_w + 2.0 * WorldPrompt.SIGN_PAD, "two": two,
		"h1": font.get_height(big), "h2": 2.0 * font.get_height(big) + WorldPrompt.LINE_GAP,
		"dw": maxf(detail_w, title_w + prompt.sign_margin()) + 2.0 * WorldPrompt.SIGN_PAD,
		"dh": lines.size() * (font.get_height(small) + WorldPrompt.LINE_GAP),
	})
	return prompt


static func _stripe() -> MeshInstance3D:
	var band := MeshInstance3D.new()
	band.name = "Stripe"
	band.mesh = _hotwired_stripe_mesh()
	band.rotation = Vector3(0.0, 0.0, deg_to_rad(35.0))
	band.material_override = Palette.solid(Palette.AMBER, 2.6)
	return band


static func _topper(rarity: String, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _gate_topper_mesh(rarity)
	node.material_override = mat
	return node


func _process(delta: float) -> void:
	if offers.is_empty():
		return
	if get_tree().paused:
		_place_names()
		return
	var motion_on := not MotionPrefs.reduced_motion
	if motion_on:
		_spin += delta * 1.8
	for gate in _gates:
		if not is_instance_valid(gate):
			continue
		var st := String(gate.get_meta("state", "ready"))
		var topper := gate.get_node_or_null("Topper") as Node3D
		var frame := gate.get_node_or_null("ArchFrame") as Node3D
		var strip_mat := gate.get_meta("strip_mat") as StandardMaterial3D if gate.has_meta("strip_mat") else null
		var phase := float(gate.get_meta("phase", 0.0))
		if st != "ready":
			if frame != null:
				frame.rotation = Vector3.ZERO
			continue
		var curtain := gate.get_node("Curtain") as MeshInstance3D
		curtain.material_override.set_shader_parameter("drift", _spin if motion_on and not FlashGuard.on else 0.0)
		var pull := 0.0
		var local_dir := Vector3.ZERO
		if _ball.is_finite():
			var to_ball := _ball - gate.global_position
			var dist := Vector2(to_ball.x, to_ball.z).length()
			pull = clampf(1.0 - dist / 24.0, 0.0, 1.0)
			if dist > 0.1:
				local_dir = (gate.global_basis.inverse() * Vector3(to_ball.x, 0.0, to_ball.z)).normalized()
		if topper != null:
			if motion_on:
				var hum_bob := sin(_spin * 2.2 + phase) * 0.16
				topper.position.y = HEIGHT + 1.35 + hum_bob + pull * 0.18
				var lean_x := clampf(local_dir.z * 0.24 * pull, -0.24, 0.24)
				var lean_z := clampf(-local_dir.x * 0.24 * pull, -0.24, 0.24)
				topper.rotation = Vector3(lean_x, _spin * (1.0 + 0.65 * pull) + phase, lean_z)
				var pulse_amp := 0.18 if gate.get_meta("pulse", false) else 0.05
				var pulse_val := 1.0 + pulse_amp * sin(_spin * 2.6 + phase) + 0.08 * pull
				topper.scale = Vector3.ONE * pulse_val
			else:
				topper.position.y = HEIGHT + 1.35
				topper.rotation = Vector3.ZERO
				topper.scale = Vector3.ONE
		if frame != null:
			if motion_on and pull > 0.01:
				frame.rotation = Vector3(clampf(local_dir.z * 0.045 * pull, -0.05, 0.05), 0.0, clampf(-local_dir.x * 0.045 * pull, -0.05, 0.05))
			else:
				frame.rotation = Vector3.ZERO
		if strip_mat != null:
			var hum := 0.5 + 0.5 * sin(_spin * 2.4 + phase) if motion_on else 0.5
			var rest_e := 1.45 + 0.35 * pull
			var peak_e := 1.95 + 0.45 * pull
			strip_mat.emission_energy_multiplier = FlashGuard.spike(rest_e, lerpf(rest_e, peak_e, hum))
	_place_names()


func keep_clear_rects() -> Array[Rect2]:
	if offers.is_empty():
		return []
	# As they are drawn: whoever asks before the camera stands gets the last frame's.
	if _name_frame < Engine.get_process_frames() - 1:
		_place_names()
	return _name_rects.duplicate()


static func taken_look(part_id: String) -> Dictionary:
	if ActiveOffers.is_offer(part_id):
		var row := ActiveDefs.row(ActiveOffers.active_of(part_id))
		return {"name": String(row.get("name", "")), "icon": ActiveOffers.ICON, "color": rarity_color(ActiveOffers.rarity_of(row))}
	if Consumables.is_offer(part_id):
		var rec := Consumables.gate_record(part_id)
		return {"name": String(rec.get("name", "")), "icon": String(rec.get("icon", "")), "color": rarity_color(String(rec.get("rarity", "common")))}
	var d: Resource = Parts.def(part_id)
	if d == null and Parts.token(part_id).is_empty():
		return {}
	return {
		"name": Parts.display_name(part_id),
		"icon": "cat_" + d.icon_category if d != null and d.icon_category != "" else "",
		"color": rarity_color(d.rarity if d != null else "common"),
	}


func _name_beside() -> void:
	var what := {"id": beside["id"], "price": beside["price"], "purse": beside["purse"], "key": beside["key"]} if not beside.is_empty() else {}
	if what == _beside_of:
		return
	var same: bool = what.get("id", "") == _beside_of.get("id", "")
	_beside_of = what
	if _beside_name != null:
		_beside_name.queue_free()
		_beside_name = null
	if not same:
		for seen: Dictionary in [_shown, _detail, _rows, _above]:
			seen.erase(BESIDE)
	if what.is_empty():
		return
	var offer := _build_offer_record(what["id"], beside["top"], Vector3.BACK).merged({"price": what["price"], "purse": what["purse"]})
	_beside_name = _name_prompt(offer, rarity_color(offer["rarity"]), "interact" if what["key"] else "")
	add_child(_beside_name)


func _place_names() -> void:
	_name_frame = Engine.get_process_frames()
	_name_rects.clear()
	_name_beside()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var view := get_viewport().get_visible_rect()
	# The screen labels are CanvasItems. Hiding the arch's Node3D alone
	# leaves the choices floating above the falling drum. Nor do they stand before a big enemy that still falls.
	if not visible or (is_inside_tree() and (get_tree().paused or ScreenCards.falls(get_tree()) or (playing.is_valid() and not playing.call()))):
		for gate in _gates:
			var hidden := gate.get_node_or_null("Name") as Label
			if hidden != null:
				hidden.visible = false
		if _beside_name != null:
			_beside_name.visible = false
		return
	var from: Vector3 = _ball if _ball.is_finite() else (cam.global_position if cam != null else Vector3.ZERO)
	var entries: Array = []
	var live: Array = []
	var signs: Array = []
	for i in _gates.size():
		signs.append([i, _gates[i].get_node_or_null("Name"), _gates[i].global_position + Vector3.UP * HEIGHT])
	if _beside_name != null:
		signs.append([BESIDE, _beside_name, beside["top"]])
	for row: Array in signs:
		var i: int = row[0]
		var prompt := row[1] as Label
		if prompt == null:
			continue
		var point: Vector3 = row[2]
		var col := Vector2.ZERO if cam == null or cam.is_position_behind(point) else cam.unproject_position(point)
		if cam == null or cam.is_position_behind(point) or col.x < view.position.x or col.x > view.end.x or col.y > view.end.y:
			prompt.visible = false
			_shown[i] = false
			continue
		var fit: Dictionary = prompt.get_meta("fit")
		entries.append(fit.merged({"index": i, "col": col, "dist": Vector2(from.x - point.x, from.z - point.z).length() if i == BESIDE else from.distance_to(_gates[i].global_position), "over": i == BESIDE, "low": cam.unproject_position(beside["low"]) if i == BESIDE else col,
			"was_shown": _shown.get(i, false), "was_detail": _detail.get(i, false), "was_rows": _rows.get(i, 1), "was_above": _above.get(i, false)}))
		live.append(prompt)
	var out := fit_names(entries, name_space(view.size), ScreenRegions.ball_box(cam, _ball), ScreenRegions.corner(view.size))
	for k in live.size():
		var prompt: Label = live[k]
		var i: int = entries[k]["index"]
		var got: Dictionary = out[k]
		_shown[i] = got["shown"]
		_detail[i] = got["shown"] and got["detail"]
		if got["shown"]:
			_rows[i] = got["rows"]
			_above[i] = got["above"]
		prompt.visible = got["shown"]
		if not got["shown"]:
			continue
		prompt.name_rows = entries[k]["two"] if got["rows"] == 2 else PackedStringArray([prompt.parts()["title"]])
		prompt.detail_shown = got["detail"]
		prompt.position = (got["rect"] as Rect2).position
		prompt.crossbar_x = float(entries[k]["col"].x) - prompt.position.x
		prompt.size = got["rect"].size
		_name_rects.append(got["rect"])


# Where names may stand: between the HUD's top and bottom bands, off the sides.
static func name_space(view: Vector2) -> Rect2:
	var band_end := ScreenRegions.rect("top", view).end.y
	return Rect2(NAME_SIDE, band_end, view.x - 2.0 * NAME_SIDE, ScreenRegions.rect("bottom", view).position.y - band_end)


# `ball` is the box the ball fills on the screen. What is for sale never covers it: first its price gives way, then its name.
# `gauges` is the corner of the gauges: a name stands above it.
static func fit_names(entries: Array, space := Rect2(Vector2.ZERO, Vector2.INF), ball := Rect2(), gauges := Rect2()) -> Array:
	var bottom := space.end.y
	var order: Array = range(entries.size())
	order.sort_custom(func(a, b):
		var ea: Dictionary = entries[a]
		var eb: Dictionary = entries[b]
		# What is for sale gives way to the gates' own names, however near it comes.
		if bool(ea.get("over", false)) != bool(eb.get("over", false)):
			return bool(eb.get("over", false))
		var da := snappedf(float(ea["dist"]), NAME_TIE_M)
		var db := snappedf(float(eb["dist"]), NAME_TIE_M)
		if da != db:
			return da < db
		if bool(ea["was_shown"]) != bool(eb["was_shown"]):
			return bool(ea["was_shown"])
		return int(ea["index"]) < int(eb["index"]))
	var out: Array = []
	out.resize(entries.size())
	var placed: Array[Rect2] = []
	for k in order:
		var e: Dictionary = entries[k]
		var room := space.size.x
		for other in entries:
			if other != e:
				room = minf(room, absf(float(other["col"].x) - float(e["col"].x)) - NAME_GAP)
		var forms: Array = []
		var one_row := float(e["w1"]) + (ROWS_BACK if int(e.get("was_rows", 1)) == 2 else 0.0) <= room
		if one_row:
			var spare := 0.0 if e["was_detail"] else DETAIL_BACK
			var in_reach: bool = not e.get("over", false) or float(e["dist"]) <= PRICE_M + (PRICE_BACK_M if e["was_detail"] else 0.0)
			if in_reach and float(e["dh"]) > 0.0 and float(e["dw"]) + spare <= room:
				forms.append({"rows": 1, "detail": true})
			forms.append({"rows": 1, "detail": false})
		else:
			forms.append({"rows": 2, "detail": false})
		# A name on show keeps the gap too: two that touch read as one.
		var reach := -NAME_GAP if e["was_shown"] else -NAME_HOLD
		var result := {"shown": false, "rows": 1, "detail": false, "above": false, "rect": Rect2()}
		for form in forms:
			var width: float = e["w1"] if form["rows"] == 1 else e["w2"]
			var height: float = e["h1"] if form["rows"] == 1 else e["h2"]
			if form["detail"]:
				width = maxf(width, float(e["dw"]))
				height += float(e["dh"])
			if width > space.size.x or height > space.size.y:
				continue
			var column: Vector2 = e["col"]
			var x := clampf(column.x - width * 0.5, space.position.x, space.end.x - width)
			var y := maxf(column.y + NAME_DROP, space.position.y)
			# What hangs under a beam keeps its own sign in sight: its name stands on the beam.
			var above := bool(e.get("over", false)) or y + height > bottom - (0.0 if not e.get("was_above", false) else NAME_HOLD)
			if above:
				y = column.y - NAME_DROP - height
				# Close up the beam leaves the picture. Then the name hangs under the price, never on it.
				if e.get("over", false) and y < space.position.y + (0.0 if e.get("was_above", false) else NAME_HOLD):
					above = false
					y = (e["low"] as Vector2).y + NAME_DROP
				y = clampf(y, space.position.y, bottom - height)
			var rect := Rect2(Vector2(x, y), Vector2(width, height))
			if rect.intersects(gauges):
				rect.position.y = gauges.position.y - height
			var stood: bool = e["was_detail"] if form["detail"] else e["was_shown"]
			if e.get("over", false) and ball.has_area() and rect.intersects(ball.grow(0.0 if stood else NAME_HOLD)):
				continue
			if placed.all(func(r): return _overlap(rect, r) <= reach):
				result = {"shown": true, "rows": form["rows"], "detail": form["detail"], "above": above, "rect": rect}
				break
		if result["shown"]:
			placed.append(result["rect"])
		out[k] = result
	return out


static func _overlap(a: Rect2, b: Rect2) -> float:
	var ix := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var iy := minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
	return minf(ix, iy)
