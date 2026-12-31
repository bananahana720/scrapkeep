extends "res://src/world/great_ball.gd"
# The great ball on its round through a stage. Its first pass is timed to how fast the player really is: it stands up the line
# until they are on their way down, sets off so that it crosses LEAD_S before them, and rolls faster or slower as they do.
# If it cannot be across in time any more, it lets them by first. From then on the clock alone rolls it. Whoever stands in
# its way is flattened, crews as well as the player.
#
# `row` (great_rows.gd): "way" names the park's way it rolls, "meets" [x, z] where the first pass is, "in_s" how far up the
# line it stands, in seconds at its own speed, "sidings" the ways beside the round ("id", "way"),
# "crew_damage" and "crew_toss" what it does to a crew.

const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const ParkLand := preload("res://src/world/park/park_land.gd")
const GreatWays := preload("res://src/world/great_ways.gd")

# It went over something of the crews.
signal flattened(at: Vector3)

const SOURCE := "great_ball"
const CREW_EVERY_TICKS := 6
# Whoever comes this near to it, or lets it wait this long, sets it off as well.
const NEAR_M := 120.0
const LONGEST_WAIT_S := 25.0
const LEAD_S := 0.8
# It sets off when this pace would do, and keeps between these two. It takes a second to get to its own speed.
const SETS_OFF_AT := 0.6
const SLOWEST := 0.5
const FASTEST := 1.4
const PACE_PER_S := 1.0
# This near to the meeting place, in seconds at its own speed, it does not stop for anybody any more.
const COMMITTED_S := 1.0
# Slower than this towards the meeting place, nobody is on their way there.
const COMING_FROM := 3.0
# So far past the meeting place whoever was let by has it behind them.
const PAST_M := 40.0

var run
# The same as `path`, with what only a round with sidings knows.
var ways: GreatWays
var _meets := Vector3.INF
var _crew_damage := 0.0
var _crew_toss := 0.0
var _lets_by := false
var _waited := 0.0
var _under := {}
var _ticks := 0


func roll(ball_ref, run_ref, park: Dictionary, row: Dictionary) -> void:
	run = run_ref
	ways = ways_of(park, row)
	path = ways
	put(ball_ref)
	_meets = path.points[0]
	var spot := Vector2(row.meets[0], row.meets[1])
	for p in path.points:
		if spot.distance_squared_to(Vector2(p.x, p.z)) < spot.distance_squared_to(Vector2(_meets.x, _meets.z)):
			_meets = p
	_crew_damage = row.crew_damage
	_crew_toss = row.crew_toss
	pace = 0.0
	lands = func() -> bool: return run.big_hit(SOURCE)
	clock = fposmod(path.wait_for(_meets, 0.0) - float(row.in_s), path.lap_s())
	knocked.connect(func(_kind: String, _at: Vector3) -> void: _under.clear())
	_stand()


static func ways_of(park: Dictionary, row: Dictionary) -> GreatWays:
	var out := GreatWays.new()
	out.setup(_rows(park, row.way))
	for siding: Dictionary in row.get("sidings", []):
		# Its first and its last bit only lead the curve in and out of the round's.
		out.add_siding(siding.id, _rows(park, siding.way).slice(ParkLand.STEPS, -ParkLand.STEPS))
	return out


static func _rows(park: Dictionary, way: String) -> Array:
	return ParkLand.way(park, way).map(func(p: Array) -> Array: return [p[0], p[2], p[1], p[3]])


# It has not set off yet.
func waiting() -> bool:
	return _meets.is_finite() and pace == 0.0


# It waits for nobody any longer.
func go() -> void:
	_meets = Vector3.INF


func step(delta: float) -> void:
	pace = move_toward(pace, _wanted_pace(delta) if _meets.is_finite() else 1.0, PACE_PER_S * delta)
	if pace == 0.0:
		_stand()
		return
	super(delta)
	ways.forget(clock)
	_ticks += 1
	if _ticks % CREW_EVERY_TICKS == 0 and now.speed > THROW_FROM:
		_flatten()


func _stand() -> void:
	now = path.where(clock)
	now.speed = 0.0
	_place()


func _wanted_pace(delta: float) -> float:
	# The flight to the way in passes close by. Only a ball in the player's hand counts.
	if ball.frozen():
		return pace
	_waited += delta
	var at: Vector3 = ball.ball_position()
	var to := to_global(_meets) - at
	to.y = 0.0
	var left := path.wait_for(_meets, clock)
	var velocity: Vector3 = ball.state.velocity
	var coming := velocity.dot(to.normalized())
	if _waited > LONGEST_WAIT_S or left > path.lap_s() * 0.5 or (_lets_by and coming < 0.0 and to.length() > PAST_M) or (not _lets_by and at.distance_to(centre()) < NEAR_M):
		go()
		return 1.0
	var want := 0.0 if coming < COMING_FROM else left / maxf(to.length() / coming - LEAD_S, 0.01)
	if want > FASTEST and left > COMMITTED_S:
		_lets_by = true
	if _lets_by or (pace == 0.0 and want < SETS_OFF_AT):
		return 0.0
	return clampf(want, SLOWEST, FASTEST)


func _flatten() -> void:
	var at := centre()
	var way: Vector3 = global_basis * now.way
	HazardHits.strike(get_tree(), under.bind(at), SOURCE, _crew_damage, _crew_toss, _under, func(feet: Vector3) -> Vector3:
		flattened.emit(feet)
		return throw_off(way, now.speed, feet - at).normalized())


# Whether something whose feet are there is under a ball with its middle at `at`.
static func under(feet: Vector3, at: Vector3) -> bool:
	return Vector2(feet.x - at.x, feet.z - at.z).length() < RADIUS and absf(feet.y - at.y) < RADIUS + 1.5
