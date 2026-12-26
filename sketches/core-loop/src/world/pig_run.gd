extends Node3D

# Pipe pigs that a machine sends rolling down a channel, and a rack of five more on a hump that throws the ball.
# One pig_rows entry of a park file places one run. The machine stops sending them once it is wrecked.
# A row with `perch` stands an enemy of that kind with its feet `up_m` above the machine's roof. Killed there or torn off by a line, it takes
# the machine with it, and the pigs still inside run ahead of the ball.

const Roller := preload("res://src/world/roller.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const HungMachine := preload("res://src/world/hung_machine.gd")
const PIG := preload("res://assets/models/world_one/canal_pig.glb")
const RACK := preload("res://assets/models/world_one/canal_pig_rack.glb")

const LIVE_MAX := 6
const LANES := [-0.45, 0.35, 0.0, 0.55, -0.2]
const AWAKE_M := 260.0
const SENT_UP_M := 1.0

# The hump's side line as the model has it, [along, up], its ramp towards the ball. Rack slots: across, up, along.
const HUMP := [[-4.5, 0.0], [-3.2, 0.22], [-2.0, 0.68], [-0.9, 1.3], [0.0, 1.9], [3.3, 1.9], [4.5, 0.55], [4.5, 0.0]]
# What the ball rolls on, within 0.3 m of the side line. It turns the ball upward in four even steps, for a kink takes from
# the speed what its angle says. It starts below the canal's floor, which slopes down towards it.
const SOLID := [[-5.6, 0.175], [-3.9, 0.34], [-2.6, 0.65], [-1.4, 1.12], [0.0, 1.9], [3.3, 1.9], [4.5, 0.55]]
const HUMP_HALF_M := 6.0
# Where a sign about the hump stands: beside its foot, on the ramp's side and off the ball's line.
const HUMP_GROUP := "launch_hump"
const SIGN := Vector3(7.0, 1.6, -5.0)
const RACK_PIGS := 5
const RACK_SLOT := Vector3(2.2, 3.0, 1.6)
const TRIP_M := 7.0
const TRIP_MPS := 7.0
const RACK_GAIN := 6.0
const BURST_PIGS := 4

# The racked five first, then the ones the machine sends.
var pigs: Array[Roller] = []

var _ctx
var _id := ""
var _crew := ""
var _period := 1.0
var _wait := 0.0
var _sent := 0
var _muzzle := Vector2.ZERO
var _channel: Roller.Channel
var _rack := Transform3D.IDENTITY
var _racked := true
var _guard: HungMachine
var _perch_up_m := 0.0


static func rows_in(park: Dictionary) -> Array:
	return park.get("pig_rows", [])


func sign_place() -> Vector3:
	return _rack * SIGN


# Is a ball at `at` still before the ramp, and so has a use for the sign?
func before_hump(at: Vector3) -> bool:
	return (_rack.affine_inverse() * at).z < HUMP[4][0]


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Pigs_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_id = String(row.id)
	_crew = String(row.crew)
	_period = float(row.period_s)
	_wait = _period * 0.25
	add_to_group(HUMP_GROUP)
	_muzzle = Vector2(row.muzzle[0], row.muzzle[1])
	_channel = Roller.Channel.new(row.run)
	if row.has("perch"):
		_perch_up_m = float(row.perch.up_m)
		_guard = HungMachine.new(_ctx, _id, String(row.perch.kind))
		_guard.ended.connect(_on_guard_ended)
	_build_hump(Vector2(row.rack[0], row.rack[1]), float(row.rack_yaw_deg), draw)
	for i in RACK_PIGS + LIVE_MAX:
		var pig := Roller.new()
		if i < RACK_PIGS:
			pig.phase = Roller.RESTING
			pig.at = _rack * Vector3((i - (RACK_PIGS - 1) * 0.5) * RACK_SLOT.x, RACK_SLOT.y, RACK_SLOT.z)
			pig.axle = _rack.basis.z
		if draw:
			pig.view = PIG.instantiate()
			PieceSurfaces.dress(pig.view)
			add_child(pig.view)
		pigs.append(pig)
		pig.show()


func _build_hump(at: Vector2, yaw_deg: float, draw: bool) -> void:
	_rack = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(at.x, _ctx.terrain.height(at.x, at.y), at.y))
	var body := StaticBody3D.new()
	body.name = "Hump"
	# One hull for each stretch: a single one would span the hollow of the ramp and stand up to 0.4 m over it.
	for i in SOLID.size() - 1:
		var points := PackedVector3Array()
		for p: Array in [SOLID[i], SOLID[i + 1]]:
			for side: float in [-HUMP_HALF_M, HUMP_HALF_M]:
				points.append(Vector3(side, p[1], p[0]))
				points.append(Vector3(side, -1.5, p[0]))
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		body.add_child(shape)
	add_child(body)
	body.transform = _rack
	if draw:
		var view: Node3D = RACK.instantiate()
		PieceSurfaces.dress(view)
		add_child(view)
		view.transform = _rack


func running() -> bool:
	return not (_ctx.destructibles.has_piece(_crew) and _ctx.destructibles.state_of(_crew) != "intact")


func rolling() -> Array[Roller]:
	return pigs.filter(func(pig: Roller) -> bool: return pig.phase == Roller.ROLLING)


func _physics_process(delta: float) -> void:
	var ball: Vector3 = _ctx.player.ball_position()
	var velocity: Vector3 = _ctx.player.state.velocity
	if _guard != null:
		if running() and _ctx.destructibles.has_piece(_crew):
			_guard.hold(_perch() + Vector3.UP * _guard.half_height(), Basis.IDENTITY, delta)
		else:
			_guard.let_go()
	_wait -= delta
	if _wait <= 0.0 and running() and Vector2(ball.x, ball.z).distance_to(_muzzle) < AWAKE_M:
		_wait = _period
		_send()
	if _racked and _tripped(ball, velocity):
		_let_rack_go(velocity)
	for pig in pigs:
		pig.step(_channel, _ctx.terrain, delta)
		if pig.meet_ball(ball, velocity):
			_ctx.events.world_fact.emit("pig_struck", pig.at)
		pig.meet_enemies(get_tree(), _id)


# The machine's roof is asked for as it stands: the world builds the crew's body after this run.
func _perch() -> Vector3:
	var roof: AABB = _ctx.destructibles.bounds_of(_crew)
	return roof.get_center() + Vector3.UP * (roof.size.y * 0.5 + _perch_up_m)


func guard() -> HungMachine:
	return _guard


func _on_guard_ended(how: String, at: Vector3) -> void:
	if how == "let_go" or not running():
		return
	_ctx.destructibles.hit_piece(_crew, "damage", INF, at, Vector3.DOWN, 0.0)
	_ctx.events.world_fact.emit("pigs_loose", at)
	for i in BURST_PIGS:
		_send(_ctx.player.state.velocity.length() + RACK_GAIN)


# Out of the machine nose first, no slower than `least`.
func _send(least := 0.0) -> void:
	for i in range(RACK_PIGS, pigs.size()):
		var pig := pigs[i]
		if pig.phase != Roller.SPENT:
			continue
		var along := _channel.line.tangent(0.0)
		var way := Vector3(along.x, 0.0, along.y)
		pig.lane = LANES[_sent % LANES.size()]
		_sent += 1
		pig.axle = way
		pig.roll(Vector3(_muzzle.x, _ctx.terrain.height(_muzzle.x, _muzzle.y) + pig.radius + SENT_UP_M, _muzzle.y), way * clampf(least, pig.pace, pig.fastest))
		_ctx.events.world_fact.emit("pig_sent", pig.at)
		return


func _tripped(ball: Vector3, velocity: Vector3) -> bool:
	var near := _rack.affine_inverse() * ball
	return absf(near.x) < HUMP_HALF_M + 1.0 and near.z > -TRIP_M and near.z < HUMP[-1][0] and near.y < 6.0 and velocity.length() > TRIP_MPS


# The five leave together, ahead of the ball that set them off.
func _let_rack_go(velocity: Vector3) -> void:
	_racked = false
	var along := _rack.basis.z
	for i in RACK_PIGS:
		var pig := pigs[i]
		var out := i - (RACK_PIGS - 1) * 0.5
		var pace := clampf(velocity.length() + RACK_GAIN, pig.pace, pig.fastest)
		pig.lane = clampf(out * 0.3, -0.7, 0.7)
		pig.roll(pig.at, along * (pace - absf(out) * 1.2) + _rack.basis.x * out + Vector3.UP * 2.0)
	_ctx.events.world_fact.emit("pigs_loose", _rack.origin + Vector3.UP * RACK_SLOT.y)


func _process(_delta: float) -> void:
	for pig in pigs:
		pig.show()
