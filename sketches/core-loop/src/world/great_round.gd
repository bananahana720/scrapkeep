extends "res://src/world/great_ball.gd"
# The great ball on its round through a stage. Its first pass is timed to the player: it stands up the line until they are
# on their way down, and crosses in front of them. From then on the clock alone rolls it. Whoever stands in its way is
# flattened, crews as well as the player.
#
# `row` (great_rows.gd): "way" names the park's way it rolls, "meets" [x, z] where the first pass is, "from_m" how near to that
# spot the player is when it sets off, "in_s" how long it then takes to get there.

const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const ParkLand := preload("res://src/world/park/park_land.gd")

# It went over something of the crews.
signal flattened(at: Vector3)

const SOURCE := "great_ball"
const CREW_DAMAGE := 400.0
const CREW_TOSS := 24.0
const CREW_EVERY_TICKS := 6
# Whoever comes this near to it, or lets it wait this long, sets it off as well.
const NEAR_M := 160.0
const LONGEST_WAIT_S := 25.0

var run
var _meets := Vector3.INF
var _from_m := 0.0
var _waited := 0.0
var _under := {}
var _ticks := 0


func roll(ball_ref, run_ref, park: Dictionary, row: Dictionary) -> void:
	run = run_ref
	setup(ball_ref, ParkLand.way(park, row.way).map(func(p: Array) -> Array: return [p[0], p[2], p[1], p[3]]))
	_meets = path.points[0]
	var spot := Vector2(row.meets[0], row.meets[1])
	for p in path.points:
		if spot.distance_squared_to(Vector2(p.x, p.z)) < spot.distance_squared_to(Vector2(_meets.x, _meets.z)):
			_meets = p
	_from_m = row.from_m
	clock = fposmod(path.wait_for(_meets, 0.0) - float(row.in_s), path.lap_s())
	struck.connect(func(_v: Vector3) -> void: run.big_hit(SOURCE))
	knocked.connect(func(_kind: String, _at: Vector3) -> void: _under.clear())
	_place()


func waiting() -> bool:
	return _meets.is_finite()


# It waits no longer.
func go() -> void:
	_meets = Vector3.INF


func step(delta: float) -> void:
	if waiting():
		# The flight to the way in passes close by. Only a ball in the player's hand counts.
		if ball.frozen():
			_place()
			return
		_waited += delta
		var at: Vector3 = ball.ball_position()
		if _waited > LONGEST_WAIT_S or at.distance_to(to_global(_meets)) < _from_m or at.distance_to(centre()) < NEAR_M:
			go()
		else:
			_place()
			return
	super(delta)
	_ticks += 1
	if _ticks % CREW_EVERY_TICKS == 0 and now.speed > THROW_FROM:
		_flatten()


func _flatten() -> void:
	var at := centre()
	var way: Vector3 = global_basis * now.way
	HazardHits.strike(get_tree(), under.bind(at), SOURCE, CREW_DAMAGE, CREW_TOSS, _under, func(feet: Vector3) -> Vector3:
		flattened.emit(feet)
		return throw_off(way, now.speed, feet - at).normalized())


# Whether something whose feet are there is under a ball with its middle at `at`.
static func under(feet: Vector3, at: Vector3) -> bool:
	return Vector2(feet.x - at.x, feet.z - at.z).length() < RADIUS and absf(feet.y - at.y) < RADIUS + 1.5
