extends RefCounted

# The admiral's ring round the bowl. It bends inward round his own wreck, with room for the ball that
# chases him. Where a ramp, a kicker or a mast fills that gap he spins about and comes back.
const Rules := preload("res://src/boss/boss_rules.gd")
const STEPS := 180
const INNER := 30.0
const ROOM := 3.4
const HALF := Vector2(1.4, 2.2)
# Metres inward for each metre along: he leans into the bend, he does not jump sideways.
const LEAN := 0.6

var _radius := PackedFloat32Array()
var _shut := PackedByteArray()


func plan(arena, wreck: Vector3, heading: Vector3, half: Vector2) -> void:
	_radius.resize(STEPS)
	_shut.resize(STEPS)
	var ahead := heading.slide(Vector3.UP).normalized()
	for i in STEPS:
		var r := Rules.SCOOTER_RING
		while r > INNER and not _clear_of(arena.point_at(_angle(i), r) - wreck, ahead, half):
			r -= 0.5
		_radius[i] = r
	var step := TAU / STEPS * Rules.SCOOTER_RING * LEAN
	for turn in 2:
		for i in STEPS:
			_radius[i] = minf(_radius[i], _radius[posmod(i - 1, STEPS)] + step)
		for k in STEPS:
			var i := STEPS - 1 - k
			_radius[i] = minf(_radius[i], _radius[(i + 1) % STEPS] + step)
	for i in STEPS:
		var at: Vector3 = arena.point_at(_angle(i), _radius[i])
		_shut[i] = 0 if arena.stands_clear(at, arena.tangent(_angle(i)), HALF) and _clear_of(at - wreck, ahead, half) else 1


static func _angle(i: int) -> float:
	return TAU * i / STEPS


static func _clear_of(offset: Vector3, ahead: Vector3, half: Vector2) -> bool:
	var along := maxf(absf(offset.dot(ahead)) - half.y, 0.0)
	var across := maxf(absf(offset.dot(ahead.cross(Vector3.UP))) - half.x, 0.0)
	return Vector2(across, along).length() >= ROOM


func radius(angle: float) -> float:
	if _radius.is_empty():
		return Rules.SCOOTER_RING
	var at := fposmod(angle, TAU) / TAU * STEPS
	var i := int(at) % STEPS
	return lerpf(_radius[i], _radius[(i + 1) % STEPS], at - floorf(at))


func shut(angle: float) -> bool:
	return not _shut.is_empty() and _shut[roundi(fposmod(angle, TAU) / TAU * STEPS) % STEPS] == 1


# The first place this way round where he has his whole ring.
func open_spot(angle: float, side: float) -> float:
	for k in STEPS:
		var there := angle + side * _angle(k)
		if not shut(there) and radius(there) >= Rules.SCOOTER_RING - 0.1:
			return there
	return angle
