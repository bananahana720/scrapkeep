# PLANT --plant-no-lead -> [jolt layer: a rolling ball is led along its line]
extends SceneTree

const JoltLayer := preload("res://src/combat/jolt_layer.gd")
const BoomTender := preload("res://src/combat/boom_tender.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const T := preload("res://tests/support/t.gd")

# W1-66 (gameplay critique finding 4): the jolt layer lays its mat, and the boom tender aims its lane,
# where the ball's roll carries it by the time the threat is live, so a ball holding its line meets it
# and the answer is a jump (the mat) or a turn (the boom), not only speed. counter.gd _ahead is the one
# rule: the ball's predicted spot along its curve, capped at a reach, at the ball's height.
#
# Evidence limit: a stand-in ball on a straight roll; whether a player reads the lead is a play check.

class Ball extends RefCounted:
	var at := Vector3(10.0, 2.0, -4.0)
	var v := Vector3.ZERO
	func ball_position() -> Vector3:
		return at
	func planar_velocity() -> Vector3:
		return v
	func speed_tier() -> int:
		return SpeedTier.of(v.length(), 14.0)


# The commits run for real; only the drawing they hand to the telegraph layer is stubbed, so no world is needed.
class Mat extends "res://src/combat/jolt_layer.gd":
	func _commit_ring(_type: int, _at: Vector3, _radius: float, _reach := 3.5, _tint := Palette.HAZARD) -> Node3D:
		return null
	func _on_water(_at: Vector3) -> bool:
		return false


class Boom extends "res://src/combat/boom_tender.gd":
	func _player():
		return target
	func _commit_lane(_type: int, _from: Vector3, _heading: Vector3, _length: float, _width: float,
			_reach := 3.5, _rush_warn := 0.0) -> Node3D:
		return null


class Still extends RefCounted:
	func ball_position() -> Vector3:
		return Vector3(1.0, 0.0, 1.0)


var _t := T.new("lay_ahead_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	PackPressure.observe(Vector3.ZERO)
	var ball := Ball.new()
	for kind in [JoltLayer, BoomTender]:
		var enemy = kind.new()
		enemy.target = ball
		var name: String = "jolt layer" if kind == JoltLayer else "boom tender"
		ball.v = Vector3.ZERO
		_t.eq("%s: a still ball is aimed at as it stands" % name, enemy._ahead(1.0, 12.0), ball.at)
		ball.v = Vector3.ZERO if T.plant_active("--plant-no-lead") else Vector3(6.0, 0.0, 0.0)
		_t.check("%s: a rolling ball is led along its line" % name, enemy._ahead(1.0, 12.0).is_equal_approx(ball.at + Vector3(6.0, 0.0, 0.0)), str(enemy._ahead(1.0, 12.0)))
		ball.v = Vector3(0.0, 0.0, 40.0)
		var far: Vector3 = enemy._ahead(1.0, 12.0)
		_t.near("%s: the lead stops at its reach" % name, Vector2(far.x - ball.at.x, far.z - ball.at.z).length(), 12.0, 0.001)
		_t.near("%s: the lead keeps the ball's height" % name, far.y, ball.at.y)
		enemy.target = Still.new()
		_t.eq("%s: a target with no velocity is aimed at as it stands" % name, enemy._ahead(1.0, 12.0), Vector3(1.0, 0.0, 1.0))
		enemy.free()
	# The commits themselves (review, 16 Nov): a revert of either kind to the ball's own spot fails here.
	ball.v = Vector3(4.0, 0.0, 0.0)
	var mat = Mat.new()
	root.add_child(mat)
	mat.global_position = ball.at + Vector3(0.0, 0.0, 8.0)
	mat.target = ball
	mat._commit(ball.at - mat.global_position)
	var laid: Vector3 = mat.field.centre if mat.field != null else Vector3.INF
	var pulse_lead: float = mat.warn_seconds + float(preload("res://src/combat/area_field.gd").ROWS[mat.FIELD]["pulse"])
	_t.check("the mat is laid where a rolling ball is when it goes live", laid.is_equal_approx(ball.at + ball.v * pulse_lead), str(laid))
	ball.v = Vector3(6.0, 0.0, 0.0)
	var boom = Boom.new()
	root.add_child(boom)
	boom.global_position = ball.at + Vector3(0.0, 0.0, 8.0)
	boom.target = ball
	boom._commit(ball.at - boom.global_position)
	_t.check("the boom's lane turns ahead of a rolling ball, not at it", boom._heading.x > 0.5, str(boom._heading))
	# At cruise, a row that fades the lead to nothing aims at the ball as it stands.
	PackPressure.observe(ball.v, ball.v.length())
	var cruising = JoltLayer.new()
	root.add_child(cruising)
	cruising.global_position = mat.global_position
	cruising.target = ball
	cruising.spec = {"pressure": {"lead_cruise": 0.0}}
	_t.eq("a ball at cruise on a row that fades the lead is met where it is", cruising._ahead(1.0, 12.0), ball.at)
	cruising.spec = {}
	_t.check("a row with no fade still leads a ball at cruise", cruising._ahead(1.0, 12.0).is_equal_approx(ball.at + ball.v), str(cruising._ahead(1.0, 12.0)))
	PackPressure.observe(Vector3.ZERO)
	_t.check("the mat leads at most two of its radii", JoltLayer.LAY_AHEAD <= 12.0 + 0.001)
	_t.check("the boom leads no further than its lane plus the cruise of half a sweep", BoomTender.LEAD_REACH <= BoomTender.LANE_LENGTH + 2.0)
	quit(_t.verdict())

# smoke: solo timeout=60s
