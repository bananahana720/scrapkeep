extends "res://tests/support/safe_return_case.gd"
# guards: src/boss/safe_return.gd place way
# guards: src/boss/boss.gd rescue_point rescue_velocity may_set_down

# smoke: fixed-fps=90

# The first boss: a ball that comes back lands beside what stands there, and rolls on round the bowl the way it was going.

const Boss := preload("res://src/boss/boss.gd")
const Arena := preload("res://src/boss/arena.gd")

# Less than the block moves the landing round the bowl.
const STEEP_DEG := 4.0


func _suite() -> String:
	return "safe_return_brindle_test"


func _cases() -> void:
	await _brindle()


func _brindle() -> void:
	Harness.enter_world(_game, 1)
	await physics_frame
	var boss: Boss = _game.ctx.boss
	var arena: Arena = boss.arena
	var mid := arena.global_position
	var out := Arena.dir(2.0)
	var place := arena.point_at(2.0, 50.0, 2.0)
	await _lay_block(place)
	await _back("the first boss, over the rim", place, mid + out * 70.0 + Vector3.UP * 12.0, out)
	await _back("the first boss, through the floor", place, arena.point_at(2.0, 50.0) + Vector3.DOWN * 14.0, out)
	# Almost straight out, and the block moves the landing round: the turn it had where it left still counts.
	# Towards the block it is turned off it, so only the side is asked for.
	for side: float in [1.0, -1.0]:
		var from := mid + out * 70.0 + Vector3.UP * 12.0
		_ball.reset_to(from, out.rotated(Vector3.UP, signf(out.cross(Arena.tangent(2.0)).y) * side * deg_to_rad(STEEP_DEG)) * SPEED)
		var at := await _returned(from)
		var round_it := Arena.tangent(arena.angle_of(at)) * side
		var _kept := _t.check("the first boss: set back beside the block it keeps its way round, %+d" % side,
			at.is_finite() and at.distance_to(place) > BLOCK_R and _ball.planar_velocity().normalized().dot(round_it) > 0.5,
			"%s from %s" % [_ball.planar_velocity(), at])
	_drop_block()
	for side: float in [1.0, -1.0]:
		var along := Arena.tangent(2.0) * side
		var from := mid + out * 70.0 + Vector3.UP * 12.0
		_ball.reset_to(from, (out + along).normalized() * SPEED)
		var _at := await _returned(from)
		var going := _ball.planar_velocity()
		var _on := _t.check("the first boss: it rolls on round the bowl the way it was going, %+d" % side,
			going.normalized().dot(along) > 0.97 and absf(going.length() - SPEED) < 1.5, str(going))
	boss.exit_arena()
