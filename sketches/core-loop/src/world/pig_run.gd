extends Node3D

# Pipe pigs that a machine sends rolling down a channel, and a rack of five more on a hump that throws the ball.
# One pig_rows entry of a park file places one run. A pig is no wall: whatever way the ball meets one, the pig is
# knocked on ahead and the ball keeps its way. A pig bowls over every enemy it rolls into. The machine stops
# sending them once it is wrecked.

const Route := preload("res://src/world/route.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const PIG := preload("res://assets/models/world_one/canal_pig.glb")
const RACK := preload("res://assets/models/world_one/canal_pig_rack.glb")

enum { RACKED, ROLLING, SINKING, SPENT }

const RADIUS_M := 1.0
const LIVE_MAX := 6
const PACE := 17.0
const FASTEST := 34.0
const EASE := 1.1
const GRAVITY := 22.0
const BOUNCE := 0.3
const LANES := [-0.45, 0.35, 0.0, 0.55, -0.2]
const HOLD := 1.4
const AWAKE_M := 260.0
# It leaves nose first and swings round to roll on its long side.
const AXLE_EASE := 3.0
const SINK_DRAG := 2.2
const SINK_S := 1.6

const BALL_REACH_M := 2.3
const KICK_GAIN := 1.25
const KICK_MORE := 5.0
const KICK_LIFT := 3.0
const KICK_GAP_S := 0.35

const HIT_M := 2.4
const HIT_MPS := 7.0
const HIT_DAMAGE := 60.0
const HIT_TOSS := 15.0

# The hump's side line as the model has it, [along, up], its ramp towards the ball. Rack slots: across, up, along.
const HUMP := [[-4.5, 0.0], [-3.2, 0.22], [-2.0, 0.68], [-0.9, 1.3], [0.0, 1.9], [3.3, 1.9], [4.5, 0.55], [4.5, 0.0]]
const HUMP_HALF_M := 6.0
const RACK_PIGS := 5
const RACK_SLOT := Vector3(2.2, 3.0, 1.6)
const RACK_TRIP_M := 7.0
const RACK_GAIN := 6.0

var run: Route
var pigs: Array[Pig] = []

var _ctx
var _id := ""
var _crew := ""
var _period := 1.0
var _wait := 0.0
var _sent := 0
var _muzzle := Vector2.ZERO
var _halves := PackedFloat32Array()
var _rack := Transform3D.IDENTITY
var _racked := true


class Pig:
	var phase := RACKED
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var lane := 0.0
	var turn := 0.0
	var axle := Vector3.BACK
	var age := 0.0
	var kick_wait := 0.0
	var struck := {}
	var view: Node3D


static func rows_in(park: Dictionary) -> Array:
	return park.get("pig_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Pigs_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_id = String(row.id)
	_crew = String(row.crew)
	_period = float(row.period_s)
	_wait = _period * 0.25
	_muzzle = Vector2(row.muzzle[0], row.muzzle[1])
	var flat := PackedVector2Array()
	for p in row.run:
		flat.append(Vector2(p[0], p[1]))
		_halves.append(float(p[2]))
	run = Route.new(flat)
	_build_rack(Vector2(row.rack[0], row.rack[1]), float(row.rack_yaw_deg), draw)
	for i in RACK_PIGS + LIVE_MAX:
		var pig := Pig.new()
		pig.phase = RACKED if i < RACK_PIGS else SPENT
		if draw:
			pig.view = PIG.instantiate()
			PieceSurfaces.dress(pig.view)
			add_child(pig.view)
			pig.view.visible = i < RACK_PIGS
		if i < RACK_PIGS:
			pig.at = _rack * Vector3((i - (RACK_PIGS - 1) * 0.5) * RACK_SLOT.x, RACK_SLOT.y, RACK_SLOT.z)
			pig.axle = _rack.basis.z
		pigs.append(pig)
		_show(pig)


func _build_rack(at: Vector2, yaw_deg: float, draw: bool) -> void:
	_rack = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(at.x, _ctx.terrain.height(at.x, at.y), at.y))
	var points := PackedVector3Array()
	for p in HUMP:
		for side: float in [-HUMP_HALF_M, HUMP_HALF_M]:
			points.append(Vector3(side, p[1], p[0]))
			if p[1] == 0.0:
				points.append(Vector3(side, -1.5, p[0]))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var shape := CollisionShape3D.new()
	shape.shape = hull
	var body := StaticBody3D.new()
	body.name = "Hump"
	add_child(body)
	body.add_child(shape)
	body.transform = _rack
	if draw:
		var view: Node3D = RACK.instantiate()
		PieceSurfaces.dress(view)
		add_child(view)
		view.transform = _rack


func running() -> bool:
	return not (_ctx.destructibles.has_piece(_crew) and _ctx.destructibles.state_of(_crew) != "intact")


func rolling() -> Array[Pig]:
	return pigs.filter(func(pig: Pig) -> bool: return pig.phase == ROLLING)


func _physics_process(delta: float) -> void:
	var ball: Vector3 = _ctx.player.ball_position()
	var velocity: Vector3 = _ctx.player.state.velocity
	_wait -= delta
	if _wait <= 0.0 and running() and Vector2(ball.x, ball.z).distance_to(_muzzle) < AWAKE_M:
		_wait = _period
		_send()
	if _racked and _tripped(ball, velocity):
		_let_rack_go(velocity)
	for pig in pigs:
		if pig.phase == ROLLING or pig.phase == SINKING:
			_step(pig, delta)
		if pig.phase == ROLLING:
			_meet_ball(pig, ball, velocity)
			_meet_enemies(pig)


func _send() -> void:
	for i in range(RACK_PIGS, pigs.size()):
		var pig := pigs[i]
		if pig.phase != SPENT:
			continue
		var along := run.tangent(0.0)
		pig.lane = LANES[_sent % LANES.size()]
		_sent += 1
		pig.axle = Vector3(along.x, 0.0, along.y)
		_roll(pig, Vector3(_muzzle.x, _ctx.terrain.height(_muzzle.x, _muzzle.y) + RADIUS_M + 1.0, _muzzle.y), Vector3(along.x, 0.0, along.y) * PACE)
		_ctx.events.world_fact.emit("pig_sent", pig.at)
		return


func _roll(pig: Pig, at: Vector3, velocity: Vector3) -> void:
	pig.phase = ROLLING
	pig.at = at
	pig.velocity = velocity
	pig.age = 0.0
	pig.struck.clear()


func _tripped(ball: Vector3, velocity: Vector3) -> bool:
	var near := _rack.affine_inverse() * ball
	return absf(near.x) < HUMP_HALF_M + 1.0 and near.z > -RACK_TRIP_M and near.z < HUMP[-1][0] and near.y < 6.0 and velocity.length() > HIT_MPS


# The five leave together, ahead of the ball that set them off.
func _let_rack_go(velocity: Vector3) -> void:
	_racked = false
	var pace := clampf(velocity.length() + RACK_GAIN, PACE, FASTEST)
	var along := _rack.basis.z
	for i in RACK_PIGS:
		var out := i - (RACK_PIGS - 1) * 0.5
		pigs[i].lane = clampf(out * 0.3, -0.7, 0.7)
		_roll(pigs[i], pigs[i].at, along * (pace - absf(out) * 1.2) + _rack.basis.x * out + Vector3.UP * 2.0)
	_ctx.events.world_fact.emit("pigs_loose", _rack.origin + Vector3.UP * RACK_SLOT.y)


func _half_at(m: float) -> float:
	for i in range(1, run.lengths.size()):
		if m < run.lengths[i]:
			return lerpf(_halves[i - 1], _halves[i], inverse_lerp(run.lengths[i - 1], run.lengths[i], m))
	return _halves[_halves.size() - 1]


# Rolls along the run, drawn to its own lane, falling where the floor drops away.
func _step(pig: Pig, delta: float) -> void:
	pig.age += delta
	pig.kick_wait -= delta
	var here := run.project(Vector2(pig.at.x, pig.at.z))
	var along := run.tangent(here.x)
	var across := Vector2(-along.y, along.x)
	var middle := run.at(here.x)
	var flat := Vector2(pig.velocity.x, pig.velocity.z)
	if pig.phase == ROLLING:
		var off := (Vector2(pig.at.x, pig.at.z) - middle).dot(across) - pig.lane * _half_at(here.x)
		var side := flat.dot(across)
		var pace := flat.dot(along)
		pace += (PACE - pace) * (1.0 - exp(-EASE * delta))
		side += (-off * HOLD - side * 2.0) * minf(1.0, 2.0 * delta)
		flat = along * pace + across * side
	else:
		flat *= exp(-SINK_DRAG * delta)
	pig.velocity = Vector3(flat.x, pig.velocity.y - GRAVITY * delta, flat.y)
	pig.at += pig.velocity * delta
	var floor_y: float = _ctx.terrain.height(pig.at.x, pig.at.z) + RADIUS_M
	if pig.phase == SINKING:
		floor_y -= pig.age / SINK_S * RADIUS_M * 2.2
	if pig.at.y < floor_y:
		pig.at.y = floor_y
		pig.velocity.y = -pig.velocity.y * BOUNCE if pig.velocity.y < -3.0 else 0.0
	if flat.length() > 0.5:
		var level := Vector3(flat.y, 0.0, -flat.x).normalized()
		pig.axle = pig.axle.lerp(level if level.dot(pig.axle) >= 0.0 else -level, 1.0 - exp(-AXLE_EASE * delta)).normalized()
	pig.turn = fposmod(pig.turn + flat.length() / RADIUS_M * delta, TAU)
	if pig.phase == SINKING:
		if pig.age > SINK_S:
			pig.phase = SPENT
	elif here.x >= run.total - 1.0 or (pig.at.y <= floor_y and _ctx.terrain.material_at(pig.at).get("material", "") == "water"):
		pig.phase = SINKING
		pig.age = 0.0


func _meet_ball(pig: Pig, ball: Vector3, velocity: Vector3) -> void:
	var gap := pig.at - ball
	if pig.kick_wait > 0.0 or gap.length() > BALL_REACH_M:
		return
	pig.kick_wait = KICK_GAP_S
	var out := Vector3(gap.x, 0.0, gap.z).normalized()
	var way := Vector3(velocity.x, 0.0, velocity.z)
	var pace := clampf(maxf(way.length(), PACE * 0.6) * KICK_GAIN + KICK_MORE, PACE, FASTEST)
	pig.velocity = (way.normalized() + out * 0.8).normalized() * pace + Vector3.UP * KICK_LIFT
	pig.struck.clear()
	_ctx.events.world_fact.emit("pig_struck", pig.at)


func _meet_enemies(pig: Pig) -> void:
	if Vector2(pig.velocity.x, pig.velocity.z).length() < HIT_MPS:
		return
	var foot := pig.at - Vector3.UP * RADIUS_M
	HazardHits.strike(get_tree(), func(feet: Vector3) -> bool: return Vector2(feet.x - foot.x, feet.z - foot.z).length() < HIT_M and absf(feet.y - foot.y) < HIT_M,
		_id, HIT_DAMAGE, HIT_TOSS, pig.struck, func(_feet: Vector3) -> Vector3: return pig.velocity.normalized() + Vector3.UP * 0.6)


func _process(_delta: float) -> void:
	for pig in pigs:
		_show(pig)


func _show(pig: Pig) -> void:
	if pig.view == null:
		return
	pig.view.visible = pig.phase != SPENT
	pig.view.transform = Transform3D(Basis(pig.axle, pig.turn) * Basis(Vector3.UP.cross(pig.axle), Vector3.UP, pig.axle), pig.at)
