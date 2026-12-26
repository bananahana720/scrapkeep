# smoke: fixed-fps=90 (one boss bowl after a real win, two balls rolled up its bank)
extends SceneTree

# A gate is taken by rolling in through it, so a gate stands only where a ball's width is clear straight in. In the
# first world's boss bowl the floor, its bank and the pieces raised on it are one body. The bank a gate stands on is no
# wall: on a stretch where nothing stands, the gates' probe finds the lane up to the gate free and a ball rolled up it
# passes the gate line. A raised piece standing in that lane is a wall, at its start (where the probe itself would stand
# in it), in its middle or on the bank's slope before the gate: the probe finds each, and the ball rolled up the lane
# does not reach the gate line.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://gate_bank_lane_test/"
# The gate stands this far from the bowl's middle, up the bank where it rises at about 25 degrees.
const GATE_R := 50.0
const ANGLES := 24
# Nothing stands in a lane whose rays at these heights over the ground, at these offsets across it, hit nothing.
const RAY_UP := [0.3, 0.6, 1.2]
const RAY_ACROSS := [-0.8, 0.0, 0.8]
const RAY_STEP_M := 1.0
const ROLL_MS := 10.0
const ROLL_S := 3.0
# The ball starts its roll this far before the gate, short of a piece at the lane's start.
const RUN_UP_M := 18.0
# The raised piece: its middle this far before the gate, as wide as the lane, its top a metre over the ground.
const PIECES := {"at the lane's start": RewardGates.RUN_IN, "in the lane's middle": RewardGates.RUN_IN * 0.5, "on the bank's slope": 2.5}
const PIECE_SIZE := Vector3(6.0, 1.6, 2.0)
const PIECE_TOP_M := 1.0
const SLOPE_STEP := 0.5
const OPEN_TICKS := 90 * 8
const EJECT_TICKS := 90 * 20

var _t := T.new("gate_bank_lane_test")
var _game


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = DIR + "run.json"
	root.add_child(_game)
	Harness.install(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _frames(2)
	Harness.start_run(_game)
	await _frames(5)
	_game.flow.enter_stage(_game.ctx.stages.last_of(1), Vector3.ZERO, false)
	Harness.enter(_game, Vector3(0.0, 0.0, 16.0))
	await _frames(2)
	var boss = _game.boss
	if _t.check("the first world's arena stands", boss != null and is_instance_valid(boss.arena)) and await _win(boss):
		await _bank(boss)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


# The win as a player has it: the hull ejects its scooter and stands as part of the bowl, and the win's own gates are
# shut so that no roll takes one.
func _win(boss) -> bool:
	boss.jump_to_phase(4)
	for i in EJECT_TICKS:
		if boss.scooter_landed():
			break
		await physics_frame
	if not _t.check("the hull ejects its scooter and the scooter lands", boss.scooter_landed()):
		return false
	Harness.put_ball(_game, Harness.ground_spot(boss, 0.0, 0.0, 1.0))
	await _frames(1)
	Harness.defeat(_game)
	var waiting: Node = null
	for i in OPEN_TICKS:
		waiting = boss.arena.get_node_or_null("BrindleCobaltGates")
		if waiting != null and waiting.is_open():
			break
		await physics_frame
	if not _t.check("the win's gates open", waiting != null and waiting.is_open()):
		return false
	waiting.close()
	return true


func _bank(boss) -> void:
	var ground = boss.arena.ground_query()
	var gates := RewardGates.new()
	gates.name = "BankProbeGates"
	boss.arena.add_child(gates)
	gates.setup(ground)
	await _frames(1)
	var space: PhysicsDirectSpaceState3D = boss.arena.get_world_3d().direct_space_state
	var centre: Vector3 = boss.arena.global_position
	var out := Vector3.ZERO
	var gate := Vector3.ZERO
	for k in ANGLES:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / ANGLES)
		var at: Vector3 = ground.drop_point(centre.x + way.x * GATE_R, centre.z + way.z * GATE_R, 0.0)
		if _open_lane(space, ground, at, way):
			out = way
			gate = at
			break
	if not _t.check("a stretch of the bank lies open: nothing stands in the lane up to a gate %.0f m from the middle" % GATE_R, out != Vector3.ZERO):
		return
	_t.check("the bank under a gate is no wall: the probe finds the lane up it free", gates.lane_clear(gate, out),
		"gate at %.1v on a %.0f degree slope" % [gate, _slope_deg(ground, gate)])
	var through := await _roll(ground, gate, out)
	_t.check("a ball rolled up that lane passes the gate line", through >= 0.0, "it got to %+.1f m of the line" % through)
	for where: String in PIECES:
		var piece := _piece(ground, gate - out * PIECES[where], out)
		boss.arena.add_child(piece)
		await _frames(2)
		_t.check("a raised piece %s is a wall: the probe finds it" % where, not gates.lane_clear(gate, out),
			"piece at %.1v on a %.0f degree slope, %.1f m over the ground" % [piece.global_position, _slope_deg(ground, piece.global_position), PIECE_TOP_M])
		through = await _roll(ground, gate, out)
		_t.check("a raised piece %s: the ball rolled up the lane does not reach the gate line" % where, through < 0.0, "it got to %+.1f m of the line" % through)
		piece.free()
		await _frames(2)
	_t.check("with the pieces gone the probe finds the lane free again", gates.lane_clear(gate, out))
	gates.close()
	gates.queue_free()


# Nothing at all stands in the lane: rays a little over the ground, across the lane's width, hit nothing. Each ray
# spans RAY_STEP_M of the lane, so that it follows the bank's curve.
func _open_lane(space: PhysicsDirectSpaceState3D, ground, gate: Vector3, way: Vector3) -> bool:
	var across := way.cross(Vector3.UP).normalized()
	var along := -RUN_UP_M
	while along < RewardGates.RUN_OUT:
		var next := minf(along + RAY_STEP_M, RewardGates.RUN_OUT)
		for up in RAY_UP:
			for side in RAY_ACROSS:
				var a: Vector3 = gate + way * along + across * side
				var b: Vector3 = gate + way * next + across * side
				a.y = ground.height(a.x, a.z) + up
				b.y = ground.height(b.x, b.z) + up
				var query := PhysicsRayQueryParameters3D.create(a, b, 1, [_game.player.body().get_rid()])
				if not space.intersect_ray(query).is_empty():
					return false
		along = next
	return true


# How far along the gate's way past its line the ball got, rolled up the lane from RUN_UP_M before it.
func _roll(ground, gate: Vector3, way: Vector3) -> float:
	var start: Vector3 = ground.drop_point(gate.x - way.x * RUN_UP_M, gate.z - way.z * RUN_UP_M, Tuning.RADIUS)
	Harness.put_ball(_game, start, way * ROLL_MS)
	var best := -INF
	for i in roundi(ROLL_S * Engine.physics_ticks_per_second):
		await physics_frame
		var rel: Vector3 = _game.player.shown_position() - gate
		if RewardGates.sideways(rel, way) <= RewardGates.WIDTH * 0.5:
			best = maxf(best, rel.dot(way))
	return best


func _piece(ground, middle: Vector3, way: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "RaisedPiece"
	body.collision_layer = 1
	body.collision_mask = 0
	# Its transform is the world's, wherever it hangs in the tree.
	body.top_level = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = PIECE_SIZE
	shape.shape = box
	body.add_child(shape)
	var top: float = ground.height(middle.x, middle.z) + PIECE_TOP_M
	body.transform = Transform3D(Basis.looking_at(way), Vector3(middle.x, top - PIECE_SIZE.y * 0.5, middle.z))
	return body


func _slope_deg(ground, at: Vector3) -> float:
	var h: float = ground.height(at.x, at.z)
	var gx: float = (ground.height(at.x + SLOPE_STEP, at.z) - h) / SLOPE_STEP
	var gz: float = (ground.height(at.x, at.z + SLOPE_STEP) - h) / SLOPE_STEP
	return rad_to_deg(atan(Vector2(gx, gz).length()))


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
