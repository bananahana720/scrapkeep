extends Node3D

# A tank held on a slope by five chocks. Knock one out, roll up close behind it, or let water reach it, and it runs
# down the slope, clears the enemies out of its way and bursts at the foot. One tank_rows entry of a park file places one.

const Roller := preload("res://src/world/roller.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const TANK := preload("res://assets/models/world_one/surge_tank.glb")

const CHOCKS := 5
const CHOCK_STEP_M := 1.6
const CHOCK_M := Vector3(1.34, 1.25, 2.43)
const CHOCK_AHEAD_M := 2.52
const RADIUS_M := 3.55
const PACE := 26.0
const FASTEST := 44.0
const EASE := 0.6
const DAMAGE := 120.0
const TOSS := 22.0
const NEAR_M := 9.0
# A ball that overtook it would drag the camera through the inside of the tank. So a fast ball sets it off this much
# earlier, and while the ball is near behind or beside it, it outruns the ball by OUTRUN.
const HEADSTART_S := 0.3
const CHASED_M := 24.0
const OUTRUN := 4.0
const CHASED_EASE := 2.5
const SLACK_M := 0.15

var tank := Roller.new()

var _ctx
var _id := ""
var _channel: Roller.Channel


static func rows_in(park: Dictionary) -> Array:
	return park.get("tank_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Tank_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_id = String(row.id)
	_channel = Roller.Channel.new(row.run)
	var along := _channel.line.tangent(0.0)
	var way := Vector3(along.x, 0.0, along.y)
	var at := _channel.line.at(0.0)
	tank.phase = Roller.RESTING
	tank.radius = RADIUS_M
	tank.pace = PACE
	tank.fastest = FASTEST
	tank.ease_in = EASE
	tank.damage = DAMAGE
	tank.toss = TOSS
	tank.model_turn = Basis(Vector3.UP, -PI * 0.5)
	tank.axle = Vector3.UP.cross(way)
	tank.at = Vector3(at.x, _seat(at, along), at.y)
	for i in CHOCKS:
		var foot := tank.at + way * CHOCK_AHEAD_M + tank.axle * (i - (CHOCKS - 1) * 0.5) * CHOCK_STEP_M
		_ctx.destructibles.add_piece({"id": chock_id(i), "tier": 1, "at": Vector3(foot.x, _ctx.terrain.height(foot.x, foot.z) + CHOCK_M.y * 0.5, foot.z),
			"size": CHOCK_M, "yaw_deg": rad_to_deg(atan2(along.x, along.y)), "family": "timber", "scrap_reward": 1,
			"model": "world_one/surge_tank_chock"})
	if draw:
		tank.view = TANK.instantiate()
		PieceSurfaces.dress(tank.view)
		add_child(tank.view)
		tank.show()


func chock_id(i: int) -> String:
	return "%s_chock_%d" % [_id, i + 1]


# The height of its middle that rests it on a slope: the highest any point of its curve needs.
func _seat(at: Vector2, along: Vector2) -> float:
	var y := -INF
	for i in range(-6, 7):
		var ahead := RADIUS_M * i / 7.0
		var foot := at + along * ahead
		y = maxf(y, _ctx.terrain.height(foot.x, foot.y) + sqrt(RADIUS_M * RADIUS_M - ahead * ahead))
	return y + SLACK_M


func _freed(ball: Vector3, ball_velocity: Vector3) -> bool:
	var along := _channel.line.tangent(0.0)
	var coming := maxf(0.0, Vector2(ball_velocity.x, ball_velocity.z).dot(along))
	if ball.distance_to(tank.at) < NEAR_M + coming * HEADSTART_S or _ctx.terrain.material_at(tank.at + Vector3.DOWN * RADIUS_M).get("material", "") == "water":
		return true
	for i in CHOCKS:
		if _ctx.destructibles.state_of(chock_id(i)) != "intact":
			return true
	return false


func _let_go() -> void:
	var along := _channel.line.tangent(0.0)
	var way := Vector3(along.x, 0.0, along.y)
	for i in CHOCKS:
		if _ctx.destructibles.state_of(chock_id(i)) == "intact":
			_ctx.destructibles.hit_piece(chock_id(i), _id, INF, tank.at, way, PACE, false, _id)
	tank.roll(tank.at, way * PACE * 0.3)
	_ctx.events.world_fact.emit("surge_loose", tank.at)


func _keep_ahead(ball: Vector3, ball_velocity: Vector3) -> void:
	var here := Vector2(tank.at.x, tank.at.z)
	var along := _channel.line.tangent(_channel.line.project(here).x)
	var lead := (here - Vector2(ball.x, ball.z)).dot(along)
	var chased := ball.distance_to(tank.at) < CHASED_M and lead > -RADIUS_M
	tank.pace = clampf(Vector2(ball_velocity.x, ball_velocity.z).dot(along) + OUTRUN, PACE, FASTEST) if chased else PACE
	tank.ease_in = CHASED_EASE if chased else EASE


func _physics_process(delta: float) -> void:
	if tank.phase == Roller.SPENT:
		return
	var ball: Vector3 = _ctx.player.ball_position()
	if tank.phase == Roller.RESTING:
		if _freed(ball, _ctx.player.state.velocity):
			_let_go()
		return
	_keep_ahead(ball, _ctx.player.state.velocity)
	tank.step(_channel, _ctx.terrain, delta)
	if tank.phase == Roller.SINKING:
		tank.phase = Roller.SPENT
		_ctx.events.world_fact.emit("surge_burst", tank.at)
		return
	if tank.meet_ball(ball, _ctx.player.state.velocity):
		_ctx.events.world_fact.emit("pig_struck", tank.at)
	tank.meet_enemies(get_tree(), _id)


func _process(_delta: float) -> void:
	if tank.phase != Roller.RESTING:
		tank.show()
