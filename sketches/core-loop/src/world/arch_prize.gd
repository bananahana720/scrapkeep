extends "res://src/world/hung_prizes.gd"
# A prize that hangs over the wall of a siding (world/great_sidings.gd) by one ring. When the great ball breaks the wall the ring
# goes with it, and the prize drops into the open arch, behind the great ball. There it lies until somebody rolls through.

const PlayerBall := preload("res://src/movement/player_ball.gd")
const GreatSidings := preload("res://src/world/great_sidings.gd")

# Over the great ball and under the crown of the arch, on the side the great ball comes from.
const HANGS_M := 17.5
const BEFORE_M := 2.5
const LIES_M := 2.0
const FALLS_AFTER_S := 0.5
# As fast as whatever else falls in the game.
const FALL := 26.0
const TOUCH_M := Tuning.RADIUS + 4.5

var _ball: PlayerBall
var _sidings: GreatSidings
var _pay := Callable()
# Seconds since its wall broke, by prize.
var _since: Array[float] = []
var _holders: Array[Node3D] = []


func hang(ball_ref: PlayerBall, sidings: GreatSidings, had: Callable, pay: Callable) -> void:
	ball = ball_ref
	_ball = ball_ref
	_sidings = sidings
	_pay = pay
	for i in sidings.sidings.size():
		var one := sidings.sidings[i]
		if not one.row.has("prize"):
			continue
		var holder := Node3D.new()
		add_child(holder)
		_holders.append(holder)
		var id := "arch_%s" % one.id
		prizes.append({"id": id, "at": Vector3.ZERO, "rings": 1, "left": 0 if one.open else 1, "won": had.call(id), "on": holder, "which": i})
		_since.append(INF if one.open else 0.0)
		_put(prizes.size() - 1)


func ready_for(prize: Dictionary) -> bool:
	return _sidings.lies_for(prize.which)


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	for i in prizes.size():
		var p := prizes[i]
		if p.won or not _sidings.sidings[p.which].open:
			continue
		if _since[i] == 0.0:
			_hold(p, 0)
		_since[i] += delta
		_put(i)
		if _ball.ball_position().distance_to(p.at) < TOUCH_M and _height(i) == LIES_M:
			p.won = true
			_pay.call(p.id, p.at, _sidings.sidings[p.which].row.prize.rarities)
			won.emit(p)


func _height(i: int) -> float:
	var falls := maxf(0.0, _since[i] - FALLS_AFTER_S)
	return maxf(LIES_M, HANGS_M - 0.5 * FALL * falls * falls) if is_finite(falls) else LIES_M


func _put(i: int) -> void:
	var one := _sidings.sidings[prizes[i].which]
	var at := _sidings.to_global(one.at - one.way * BEFORE_M + Vector3.UP * _height(i))
	prizes[i].at = at
	_holders[i].global_position = at
