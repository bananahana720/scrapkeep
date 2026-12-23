extends "res://src/world/hung_prizes.gd"
# The prize that rides on the great ball. Whoever hangs on its line feels every knock of its flat side, and so do the rings:
# every few knocks one breaks. Letting go loses nothing, the rings that are gone stay gone.
#
# `row` (great_rows.gd): "id", "rings", "knocks" for each ring, "rarities" what the prize is drawn from.

const GreatBall := preload("res://src/world/great_ball.gd")

const OVER_M := GreatBall.RADIUS + 7.0

var _stone: GreatBall
var _pay := Callable()


func ride(ball_ref, stone: GreatBall, row: Dictionary, had: Callable, pay: Callable) -> void:
	ball = ball_ref
	_stone = stone
	_pay = pay
	# "knocks" break a ring, "felt" is how many there were so far.
	prizes.append({"id": row.id, "at": _over(), "rings": row.rings, "left": row.rings, "won": had.call(row.id), "on": stone.body(),
		"knocks": int(row.knocks), "felt": 0})
	stone.knocked.connect(_knock)


func ready_for(_prize: Dictionary) -> bool:
	return _stone.body().holds(ball)


func _physics_process(_delta: float) -> void:
	prizes[0].at = _over()


func _over() -> Vector3:
	return _stone.centre() + Vector3.UP * OVER_M


func _knock(kind: String, _at: Vector3) -> void:
	var p := prizes[0]
	if kind != "long" or p.won or not ready_for(p):
		return
	p.felt += 1
	_hold(p, maxi(0, int(p.rings) - int(p.felt) / int(p.knocks)))
	if p.left == 0:
		p.won = true
		p.at = _over()
		_pay.call(p.id, ball.ball_position())
		won.emit(p)
