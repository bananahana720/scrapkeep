extends "res://src/combat/crew_machine.gd"
# The crew's mini-boss in the Dig: an ore stamp mill on wheels. Five stamps rise, and four of them fall one after the
# other in the jumping order of a real mill, each down a lane of its own. The fifth hangs and comes late, on another lane
# every time. Whoever stands behind it gets all five at once. While it stamps, its bull wheel runs open at the back: a ram
# there jams the shaft, and the whole mill stands still.

const HP := 620.0
const WARN := 1.35
const STAMPS := 5
const ORDER := [0, 2, 4, 1, 3]
const NAMES := ["Stamp1", "Stamp2", "Stamp3", "Stamp4", "Stamp5"]
# Lanes that spread like a hand: near it they touch, out there a ball fits between them.
const SPREAD := deg_to_rad(13.0)
const PITCH := 1.2
const FRONT := 1.7
const LENGTH := 23.0
const WIDTH := 2.1
const REACH := 2.2
# One stamp after the other, and how much later the one comes that hangs.
const GAP := 0.32
const HANGS := 1.25
const DAMAGE := 14.0
const SHOVE := 13.0
const PACK_DAMAGE := 44.0
const PACK_THROW := 13.0
# All five at once, for a ball that stands behind it.
const ALL_RADIUS := 8.5
const ALL_NEAR := 9.0
const BEHIND := -0.25
const LEAD := 0.8
const LEAD_MOST := 9.0

# Below half its strength it stamps faster, and two of them hang.
const HALF_DOWN := 0.5
const GAP_FAST := 0.24
const HANGS_FAST := 0.95

const JAM_SIDE := 0.2
const JAM_STUN := 4.0
const JAM := 70.0

# How a stamp moves: a cam lifts it evenly, then it falls by its own weight.
const LIFT := 1.55
const RISES_S := 0.50
const RISES_APART := 0.13
const FALLS_S := 0.11
# At work, on the road: small, even and rolling.
const WORK_LIFT := 0.34
const WORK_S := 1.10
const WORK_UP := 0.26
const WORK_FALL := 0.10
const SETTLES := 4.0

var rounds := 0
var blows := 0
var jams := 0
var second := false
# Which lane each blow of this round takes, and when, in seconds after the warning began.
var order: Array[int] = []
var falls_at: Array[float] = []
var _lanes: Array[Mark] = []
var _all := false
var _down := 0
var _heading := Vector3.FORWARD
var _since := 0.0
var _heights: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _working := 0.0
var _shaft := 0.0


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 30
	weight = 5.0
	walk_speed = 3.4
	keep_near = 9.0
	keep_far = 17.0
	attack_range = 24.0
	warn_seconds = WARN
	live_seconds = 4.0
	rest_seconds = 2.6
	first_rest = 1.0
	recovery_seconds = 1.0
	interruptible = false


func _refresh_priority() -> void:
	super()
	_is_priority = true


# So big a machine never turns once in ten steps.
func _needs_active_physics() -> bool:
	return lod_tier == LodTier.NEAR


func _commit(to_ball: Vector3) -> Node3D:
	rounds += 1
	_since = 0.0
	_down = 0
	var ahead := global_basis.orthonormalized().z
	_all = to_ball.length() < grown(ALL_NEAR) and to_ball.normalized().dot(ahead) < BEHIND
	if _all:
		order.assign(ORDER)
		falls_at.assign([warn_seconds, warn_seconds, warn_seconds, warn_seconds, warn_seconds])
		live_seconds = 0.45
		return _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, global_position, grown(ALL_RADIUS), REACH))
	_heading = _aim(LEAD, LEAD_MOST)
	_facing(_heading)
	_plan()
	var last: Mark
	for i in STAMPS:
		last = _lay(i)
		_lanes.append(last)
	# The lane of the last blow is the one that stands for the whole round.
	last = _lanes[order[-1]]
	return _seat_strike_with(last)


# Every round another one hangs, never the same as before.
func _plan() -> void:
	var gap := GAP_FAST if second else GAP
	var late := (rounds * 2 + _unit_serial) % STAMPS
	var hanging := 2 if second else 1
	order.clear()
	falls_at.clear()
	for k in STAMPS:
		order.append(int(ORDER[(late + 1 + k) % STAMPS]))
	var at := warn_seconds
	for k in STAMPS:
		if k > 0:
			at += (HANGS_FAST if second else HANGS) if k >= STAMPS - hanging else gap
		falls_at.append(at)
	live_seconds = at - warn_seconds + 0.45


func _lay(stamp: int) -> Mark:
	var side := stamp - (STAMPS - 1) * 0.5
	# Seen from behind it the first stamp stands on the left.
	var right := _heading.cross(Vector3.UP)
	var way := _heading.rotated(Vector3.UP, -SPREAD * side)
	var from := global_position + _heading * grown(FRONT) + right * grown(PITCH) * side
	var lane := Telegraph.lane(world_root, terrain, Threat.Type.LANE, from, way, grown(LENGTH), grown(WIDTH), REACH) as Mark
	lane.soften(STRIKE_LIGHT)
	return lane


func _seat_strike_with(lane: Mark) -> Node3D:
	var lanes := _lanes
	_lanes = []
	var seated := _seat_strike(lane)
	_lanes = lanes
	return seated


func _clear_telegraph() -> void:
	super()
	for lane in _lanes:
		if is_instance_valid(lane):
			lane.queue_free()
	_lanes = []


func _go_live() -> void:
	pass


func _live(_delta: float) -> bool:
	return _down < STAMPS or _t < live_seconds


func _step_counter(delta: float, tick_dt: float) -> void:
	var was := phase
	super(delta, tick_dt)
	if _dead or phase == Phase.ROAM or was == Phase.ROAM:
		return
	_since += delta
	while phase != Phase.ROAM and _down < order.size() and _since >= falls_at[_down]:
		_down += 1
		_blow(order[_down - 1])
	_fill_lanes()


func _fill_lanes() -> void:
	if _all or phase == Phase.ROAM:
		return
	for k in range(_down, order.size()):
		var lane := _lanes[order[k]] if order[k] < _lanes.size() else null
		if is_instance_valid(lane):
			lane.set_progress(clampf(_since / falls_at[k], 0.0, 1.0))


func _blow(stamp: int) -> void:
	blows += 1
	# The picture is a step behind the blow: the stamp is down when it lands.
	_heights[stamp] = 0.0
	body.slide_part(NAMES[stamp], Vector3.ZERO)
	var _nods := body.answer("strike")
	if _all:
		if _down < STAMPS:
			return
		_strike_in(_mark(), Vector3.ZERO)
		_clear_telegraph()
		return
	var lane := _lanes[stamp] if stamp < _lanes.size() else null
	if not is_instance_valid(lane):
		return
	_strike_in(lane, lane.dir)
	body.burst("crack_debris", lane.center + lane.dir * 0.6, 12)
	for k in 4:
		body.burst("timber_dust", lane.center + lane.dir * lane.length * (0.06 + 0.27 * k), 10 - 2 * k)
	# The lane of a stamp that has fallen is free road. The last one goes with the round.
	if _down < STAMPS:
		lane.visible = false


# No way: it goes outwards, away from the mill.
func _strike_in(mark: Mark, way: Vector3) -> void:
	if mark == null:
		return
	if _player() != null and mark.contains(_real_ball()):
		var out := way if way != Vector3.ZERO else _flat_to_ball().normalized()
		hit_player.emit(DAMAGE, out * SHOVE + Vector3.UP * 4.0)
	for foe in _crew_near(global_position, grown(LENGTH + FRONT)):
		if mark.contains(foe.global_position):
			var off := way if way != Vector3.ZERO else ((foe.global_position - global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
			_hit_crew(foe, PACK_DAMAGE, off + Vector3.UP * 0.3, PACK_THROW)
	if _all:
		body.burst("timber_dust", global_position, 24)


# While it stamps the wheel runs, and what runs into it from behind or beside jams the shaft.
func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	note_player_bait(kind_hit)
	if phase != Phase.LIVE or not kind_hit in ["ram", "slam"] or _flat_to_ball().normalized().dot(global_basis.orthonormalized().z) > JAM_SIDE:
		return
	jams += 1
	broken_by = "jammed"
	body.burst("crack_debris", global_position + Vector3.UP * 1.8 - global_basis.orthonormalized().z * 1.5, 22)
	_discover("late_stamp", global_position)
	_stagger()
	stun_left = maxf(stun_left, JAM_STUN)
	_rest = maxf(_rest, JAM_STUN)
	_hit_crew.call_deferred(self, JAM, Vector3.ZERO, 0.0, true)


func take_damage(amount: float) -> float:
	var removed := super(amount)
	if not _dead and not second and hp <= max_hp * HALF_DOWN:
		second = true
		body.burst("crack_debris", global_position + Vector3.UP * 4.0, 20)
		if is_instance_valid(_reaction_bus) and _reaction_bus.has_signal("fight_phase_changed"):
			_reaction_bus.fight_phase_changed.emit(kind, 2, 2)
	return removed


# How high stamp `stamp` hangs, 0 to LIFT.
func height_of(stamp: int) -> float:
	return _heights[stamp]


func _pose() -> void:
	var stopped := stunned() or recovering()
	if phase == Phase.ROAM:
		if not stopped:
			_working = fposmod(_working + passed / WORK_S, 1.0)
			_shaft += passed * PI / WORK_S
		for i in STAMPS:
			var want := 0.0 if stopped else _at_work(fposmod(_working - ORDER.find(i) / float(STAMPS), 1.0))
			_heights[i] = move_toward(_heights[i], want, passed * SETTLES)
	else:
		for k in STAMPS:
			_heights[order[k]] = _lifted(k)
		# The shaft turns while it lifts, and strains when only the late one hangs on it.
		_shaft += passed * (PI * 1.1 if _down < STAMPS - 1 else 0.25)
	for i in STAMPS:
		body.slide_part(NAMES[i], Vector3.UP * height_of(i))
	body.turn_part("Camshaft", _shaft)
	body.turn_part("BullWheel", _shaft * 0.5)


static func _at_work(share: float) -> float:
	if share < WORK_UP:
		return WORK_LIFT * share / WORK_UP
	if share < WORK_UP + WORK_FALL:
		return WORK_LIFT * (1.0 - pow((share - WORK_UP) / WORK_FALL, 2.0))
	return 0.0


# In a round: up one after the other, held on the cam, then down so that it lands with its blow.
func _lifted(turn: int) -> float:
	var starts := 0.0 if _all else turn * RISES_APART
	var left: float = falls_at[turn] - _since
	if left <= 0.0:
		# It jumps a little on the iron.
		return 0.12 * maxf(0.0, sin(PI * minf(1.0, -left / 0.16)))
	if left < FALLS_S:
		return LIFT * (1.0 - pow(1.0 - left / FALLS_S, 2.0))
	return maxf(_heights[order[turn]] if _since < starts else 0.0, LIFT * clampf((_since - starts) / RISES_S, 0.0, 1.0))


func _reset_tool_for_pool() -> void:
	second = false
	_down = 0
	order.clear()
	falls_at.clear()
	_heights.assign([0.0, 0.0, 0.0, 0.0, 0.0])
