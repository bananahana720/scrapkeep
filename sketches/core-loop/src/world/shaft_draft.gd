extends RefCounted
## The air that comes up an open shaft: a ball that has dropped in is blown out and set down rolling.
##
## Every layout row stamped as a sinkhole that a ball drops into has one. It blows while nothing covers the hole.
## The throw has two parts. In the shaft the ball only goes up, since a sideways push would drive it into the wall.
## Above the rim it is given the sideways speed it lacks to roll clear of the bowl round the hole.

const STAMP := "sinkhole"
const VERB := "drop"
const UP_MPS := 36.0
## How far under the rim the air takes hold. A ball that crosses the hole fast never gets this deep.
const DEPTH := 3.4
const REST_S := 1.0
## Enough to roll up and out of a bowl 4 m deep. A slower ball turns on its side and comes back to the hole.
const OUT_MPS := 20.0
## The ball's middle is this far over the rim before it is pushed sideways: clear of the edge.
const CLEAR_M := 1.6
## Slower than this over the ground a ball goes nowhere of its own.
const DRIFTS_MPS := 4.0
## The rim is measured this far outside the hole, where the ground is level all round.
const RIM_M := 2.0
const RIM_LOOKS := 16
const PUFF_EVERY_S := 1.3
const PUFF_SIZE := 6.0
const PUFF_SEEN_M := 220.0


class Shaft extends RefCounted:
	## The middle of the hole, level with its rim.
	var mouth := Vector3.ZERO
	var radius := 0.0
	var rest := 0.0
	var thrown := false
	## The way the ball rolled when it dropped in.
	var came := Vector2.ZERO
	var inside := false
	var puff := PUFF_EVERY_S


var shafts: Array[Shaft] = []
## Set by step(): the shaft has just thrown the ball, and the places where steam comes up.
var threw := false
var puffs: Array[Vector3] = []

var _covered: Callable


func _init(rows: Array, height: Callable, covered: Callable) -> void:
	_covered = covered
	for row: Dictionary in rows:
		if String(row.get("stamp", "")) != STAMP or String(row.get("verb", "")) != VERB:
			continue
		var shaft := Shaft.new()
		shaft.radius = float(row["size"][0]) * 0.5
		var rim := -INF
		for k in RIM_LOOKS:
			var side := Vector2.RIGHT.rotated(TAU * k / RIM_LOOKS) * (shaft.radius + RIM_M)
			rim = maxf(rim, height.call(row["at"][0] + side.x, row["at"][1] + side.y))
		shaft.mouth = Vector3(row["at"][0], rim, row["at"][1])
		shafts.append(shaft)


## The push the ball takes this tick.
func step(delta: float, ball: Vector3, velocity: Vector3, gravity: float) -> Vector3:
	threw = false
	puffs.clear()
	var push := Vector3.ZERO
	var closed: bool = not shafts.is_empty() and _covered.call()
	for shaft in shafts:
		if closed:
			shaft.thrown = false
			shaft.inside = false
			continue
		push += _blow(shaft, delta, ball - shaft.mouth, velocity, gravity)
		shaft.puff -= delta
		if shaft.puff <= 0.0 and ball.distance_to(shaft.mouth) < PUFF_SEEN_M:
			shaft.puff = PUFF_EVERY_S
			puffs.append(shaft.mouth + Vector3.DOWN * DEPTH)
	return push / maxf(delta, 0.0001)


## The change of speed one shaft gives a ball at `local`, measured from the middle of its mouth.
func _blow(shaft: Shaft, delta: float, local: Vector3, velocity: Vector3, gravity: float) -> Vector3:
	shaft.rest = maxf(0.0, shaft.rest - delta)
	var at := Vector2(local.x, local.z)
	var going := Vector2(velocity.x, velocity.z)
	var over := at.length() <= shaft.radius
	if shaft.rest <= 0.0:
		shaft.thrown = false
	if shaft.thrown and local.y >= CLEAR_M:
		shaft.thrown = false
		shaft.inside = false
		return away(at, going, shaft.came)
	if not over:
		shaft.inside = shaft.thrown
		return Vector3.ZERO
	if not shaft.inside and local.y < CLEAR_M:
		shaft.inside = true
		shaft.came = going.normalized() if going.length() >= DRIFTS_MPS else Vector2.ZERO
	if local.y > -DEPTH or shaft.rest > 0.0 or velocity.y >= UP_MPS or clears(shaft.radius, local, velocity, gravity):
		return Vector3.ZERO
	shaft.rest = REST_S
	shaft.thrown = true
	threw = true
	return Vector3.UP * (UP_MPS - velocity.y)


## Whether a ball in the shaft is over the rim by the time it reaches the wall, as it flies now.
static func clears(radius: float, local: Vector3, velocity: Vector3, gravity: float) -> bool:
	var at := Vector2(local.x, local.z)
	var going := Vector2(velocity.x, velocity.z)
	if velocity.y <= 0.0 or going.length() < DRIFTS_MPS:
		return false
	var way := going.normalized()
	var along := at.dot(way)
	var far := sqrt(maxf(0.0, radius * radius - at.length_squared() + along * along)) - along
	var seconds := far / going.length()
	return local.y + velocity.y * seconds - 0.5 * gravity * seconds * seconds >= CLEAR_M


## The sideways speed a thrown ball lacks. It keeps the way it goes, else the way it came, else it leaves the middle.
static func away(at: Vector2, going: Vector2, came: Vector2) -> Vector3:
	var way := going.normalized()
	if going.length() < DRIFTS_MPS:
		way = came if came != Vector2.ZERO else (at.normalized() if at.length() > 0.1 else Vector2.DOWN)
	var lacks := maxf(0.0, OUT_MPS - going.dot(way))
	return Vector3(way.x, 0.0, way.y) * lacks
