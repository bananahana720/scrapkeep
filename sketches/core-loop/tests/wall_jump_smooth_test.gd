extends SceneTree
# smoke: solo fixed-fps=60 timeout=60s

# A hair's breadth of look or slope never throws the ball another way off a wall, from a hold, in a kick or from a line's
# anchor. More than 30 degrees off straight away or straight at the wall every launch goes where it always went.
# A throw off an anchor above the ball never goes down. Off an anchor below it goes where it always went.
# PLANT --plant-dive -> [no throw off an anchor above the ball goes down]: the throw pushes the ball straight away from an anchor above it.
# PLANT --plant-step -> [one degree of look turns a jump off a wall only a little]: the look along the face counts in full from 6 degrees on.

const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

const STEP_DEG := 1.0
# A launch turns at most this far for one degree of look or slope.
const MOST_DEG := 6.0
# With the anchor up a wall the ball is looking at, the throw passes from off the wall to over it.
const MOST_THROW_DEG := 9.0
const SLOPES := [-50, -30, -15, -5, 0, 3, 5, 6, 10, 20, 30, 40]
const PITCHES := [-30, -10, 0, 10]

var _t := T.new("wall_jump_smooth_test")
var _step := false
var _dive := false


func _initialize() -> void:
	_step = T.plant_active("--plant-step")
	_dive = T.plant_active("--plant-dive")
	var turned := {"deg": 0.0, "at": ""}
	var sloped := {"deg": 0.0, "at": ""}
	var line := {"deg": 0.0, "at": ""}
	var moved := 0.0
	var far := 0
	for pitch: int in PITCHES:
		for beside in range(-180, 180):
			for slope: int in SLOPES:
				var here := _way(slope, beside, pitch)
				if pitch == 0:
					_most(turned, here, _way(slope, beside + STEP_DEG, 0), "slope %d, look %d" % [slope, beside])
				_most(line, _eject(_normal(slope), _look(beside, pitch)), _eject(_normal(slope), _look(beside + STEP_DEG, pitch)), "slope %d, look %d, tilt %d" % [slope, beside, pitch])
				var look := -_look(beside, pitch).z
				if look.slide(_normal(slope)).length() >= 0.5:
					far += 1
					moved = maxf(moved, rad_to_deg(Augments.eject_direction(_normal(slope), _look(beside, pitch)).angle_to(_before(_normal(slope), _look(beside, pitch)))))
	for beside: int in [0, 3, 8, 20, 45, 90, 180]:
		for slope in range(-50, 44):
			_most(sloped, _way(slope, beside, 0), _way(slope + STEP_DEG, beside, 0), "slope %d, look %d" % [slope, beside])
	var rope := {"deg": 0.0, "at": ""}
	var down := 0
	var lowest := 90.0
	var below_moved := 0.0
	for beside in range(0, 181):
		for up in range(-89, 90):
			var here := _throw(up, beside)
			_most(rope, here, _throw(up, beside + STEP_DEG), "anchor %d up, look %d" % [up, beside])
			if up < 89:
				_most(rope, here, _throw(up + STEP_DEG, beside), "anchor %d up, look %d" % [up, beside])
			if up >= 0:
				down += int(here.y < 0.0)
				lowest = minf(lowest, rad_to_deg(asin(here.y)))
			else:
				below_moved = maxf(below_moved, rad_to_deg(here.angle_to(Augments.eject_direction(_rope(up), _look(beside, 0)))))
	_t.check("no throw off an anchor above the ball goes down", down == 0, "%d down, lowest %.0f degrees" % [down, lowest])
	_t.check("a throw off an anchor below goes where it went", below_moved < 0.1, "%.3f degrees" % below_moved)
	_t.check("one degree of look or height turns a throw only a little", rope.deg <= MOST_THROW_DEG, "%.1f degrees at %s" % [rope.deg, rope.at])
	_t.check("one degree of look turns a jump off a wall only a little", turned.deg <= MOST_DEG, "%.1f degrees at %s" % [turned.deg, turned.at])
	_t.check("one degree of slope turns a jump off a wall only a little", sloped.deg <= MOST_DEG, "%.1f degrees at %s" % [sloped.deg, sloped.at])
	_t.check("one degree of look turns a throw off an anchor only a little", line.deg <= MOST_DEG, "%.1f degrees at %s" % [line.deg, line.at])
	_t.check("30 degrees off and more every launch goes where it went", far > 0 and moved < 0.1, "%d looks, %.3f degrees" % [far, moved])
	quit(_t.verdict())


# From an anchor so many degrees above the ball to the ball. The look at 180 is straight at it.
func _rope(up: float) -> Vector3:
	return Vector3(cos(deg_to_rad(up)), -sin(deg_to_rad(up)), 0.0)


func _throw(up: float, beside: float) -> Vector3:
	return Augments.eject_direction(_rope(up), _look(beside, 0)) if _dive else Augments.bank_direction(_rope(up), _look(beside, 0))


func _most(worst: Dictionary, a: Vector3, b: Vector3, at: String) -> void:
	var deg := rad_to_deg(a.angle_to(b))
	if deg > worst.deg:
		worst.deg = deg
		worst.at = at


func _normal(slope: float) -> Vector3:
	return Vector3(cos(deg_to_rad(slope)), sin(deg_to_rad(slope)), 0.0)


func _look(beside: float, pitch: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(beside) - PI * 0.5) * Basis(Vector3.RIGHT, deg_to_rad(pitch))


func _way(slope: float, beside: float, pitch: float) -> Vector3:
	if not _step:
		return Augments.wall_jump_direction(_normal(slope), _look(beside, pitch))
	var dir := _before(_normal(maxf(slope, 0.0)), _look(beside, pitch))
	return dir if dir.y >= 0.0 else Vector3(dir.x, 0.0, dir.z).normalized()


func _eject(normal: Vector3, aim: Basis) -> Vector3:
	return _before(normal, aim) if _step else Augments.eject_direction(normal, aim)


# The way out before the look along the face grew in.
func _before(n: Vector3, aim: Basis) -> Vector3:
	var along := (-aim.z).slide(n)
	if along.length_squared() > 0.01:
		return (along.normalized() * 0.8 + n * 0.6 + Vector3.UP * 0.35).normalized()
	return (n + Vector3.UP * 0.65).normalized()
