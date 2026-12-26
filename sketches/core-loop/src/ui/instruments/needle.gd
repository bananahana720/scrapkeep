extends RefCounted

# A needle on a spring. Solved exactly for any step, so it swings the same at every frame rate.

var at := 0.0
var speed := 0.0
var _pull: float
var _drag: float


func _init(hz := 2.6, damping := 0.42) -> void:
	_pull = TAU * hz
	_drag = clampf(damping, 0.05, 0.98)


func jump(to: float) -> void:
	at = to
	speed = 0.0


func kick(by: float) -> void:
	speed += by


func step(target: float, delta: float) -> float:
	var off := at - target
	var ring := _pull * sqrt(1.0 - _drag * _drag)
	var fade := exp(-_drag * _pull * delta)
	var c := cos(ring * delta)
	var s := sin(ring * delta)
	var b := (speed + _drag * _pull * off) / ring
	at = target + fade * (off * c + b * s)
	speed = fade * (speed * c - (_pull * _pull * off + _drag * _pull * speed) / ring * s)
	return at


func still(target: float) -> bool:
	return absf(at - target) < 0.0005 and absf(speed) < 0.002
