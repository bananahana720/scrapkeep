extends SceneTree
@warning_ignore_start("return_value_discarded")
# guards: src/combat/reach.gd lay reaches _leaning _ends floor_at
# guards: src/combat/telegraph.gd contains
# guards: src/combat/ground_light.gd _shape

# A blow and its light on ground that falls away (combat/reach.gd).
# 1. A ring on a ledge hits the ledge and 2 m down its face, never the foot of the cliff inside its circle.
# 2. A ring aimed at the middle of a 62 degree wall hits all round its middle, up and down the face.
# 3. A gentle bank that falls away is hit as far as the ring is wide.
# In all three the light lies exactly where the blow hits.

const T := preload("res://tests/support/t.gd")
const Lit := preload("res://tests/support/lit.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Reach := preload("res://src/combat/reach.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const EDGE := 3.0
const CLIFF_M := 12.0
const WALL_DEG := 62.0
const BANK_DEG := 30.0


# Level up to x = EDGE, then down at one grade for `deep` metres, then level again.
class Drop extends RefCounted:
	var grade := 0.0
	var deep := 0.0

	func _init(rise: float, metres: float) -> void:
		grade = rise
		deep = metres

	func height(x: float, _z: float) -> float:
		return -clampf((x - EDGE) * grade, 0.0, deep)


# One even wall through the middle of the map, up along +x.
class Wall extends RefCounted:
	func height(x: float, _z: float) -> float:
		return x * tan(deg_to_rad(WALL_DEG))


var _t := T.new("mark_on_cliff_test")
var _world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	_cliff()
	_brink()
	_between()
	_wall()
	_bank()
	quit(_t.verdict())


func _ring(ground: RefCounted, at: Vector3, radius: float) -> Telegraph:
	var mark: Telegraph = Telegraph.ring(_world, ground, Threat.Type.INSTANT, at, radius)
	mark.set_progress(0.5)
	return mark


# The blow at a ball that lies on the ground at x, z, and whether the light lies there too.
func _at(name: String, mark: Telegraph, ground: RefCounted, x: float, z: float, hit: bool) -> void:
	var height: float = ground.call(&"height", x, z)
	var ball := Vector3(x, height + Tuning.RADIUS, z)
	_t.eq("%s: the hit" % name, mark.contains(ball), hit)
	var lit := Lit.covers(mark.light(), ball) and Lit.takes(mark.light(), func(at: Vector3) -> float: return ground.call(&"height", at.x, at.z), ball)
	_t.eq("%s: the light" % name, lit, hit)


func _cliff() -> void:
	# A sheer step, and a face steep enough to lie on it in part.
	for grade: float in [1000.0, 4.0]:
		var ground := Drop.new(grade, CLIFF_M)
		var mark := _ring(ground, Vector3.ZERO, 8.0)
		var face := "cliff with grade %d" % grade
		_at("%s, on the ledge" % face, mark, ground, 2.5, 0.0, true)
		_at("%s, at its far side" % face, mark, ground, -7.5, 0.0, true)
		for z: float in [-3.0, 0.0, 3.0]:
			_at("%s, at the foot, z %d" % [face, z], mark, ground, EDGE + CLIFF_M / grade + 1.0, z, false)
		for down: float in [1.0, Reach.CLIMB_M - 0.1, Reach.CLIMB_M + 0.1, 4.0, 8.0]:
			if grade < 10.0:
				_at("%s, %.1f m down the face" % [face, down], mark, ground, EDGE + down / grade, 0.0, down < Reach.CLIMB_M)
		mark.free()


# A mark half a metre from a step stands on level ground: what lies over the step is another floor.
func _brink() -> void:
	for grade: float in [1000.0, 4.0]:
		var ground := Drop.new(grade, CLIFF_M)
		for near: float in [0.1, 0.5, 0.9]:
			var above := _ring(ground, Vector3(EDGE - near, 0.0, 0.0), 5.0)
			_at("%.1f m before a drop of grade %d, on the ledge" % [near, grade], above, ground, EDGE - near - 4.0, 0.0, true)
			_at("%.1f m before a drop of grade %d, at the foot" % [near, grade], above, ground, EDGE + CLIFF_M / grade + 0.8, 0.0, false)
			above.free()
			var foot := EDGE + CLIFF_M / grade
			var below := _ring(ground, Vector3(foot + near, -CLIFF_M, 0.0), 5.0)
			_at("%.1f m before a step of grade %d, on the floor" % [near, grade], below, ground, foot + near + 4.0, 0.0, true)
			_at("%.1f m before a step of grade %d, on top" % [near, grade], below, ground, EDGE - 0.8, 0.0, false)
			below.free()


# A ring half way up a wall lies on the wall and not on the ground at its ends.
func _between() -> void:
	var ground := Drop.new(4.0, CLIFF_M)
	var mark := _ring(ground, Vector3(EDGE + 1.5, ground.height(EDGE + 1.5, 0.0), 0.0), 5.0)
	_at("half way up a wall, in the middle", mark, ground, EDGE + 1.5, 0.0, true)
	_at("half way up a wall, along it", mark, ground, EDGE + 1.5, 4.0, true)
	_at("half way up a wall, on top", mark, ground, EDGE - 1.5, 0.0, false)
	_at("half way up a wall, at the foot", mark, ground, EDGE + CLIFF_M / 4.0 + 1.5, 0.0, false)
	mark.free()


func _wall() -> void:
	var ground := Wall.new()
	for middle: float in [0.0, 6.0]:
		var mark := _ring(ground, Vector3(middle, ground.height(middle, 0.0), 0.0), 4.0)
		_at("wall, in the middle of the ring at x %d" % middle, mark, ground, middle, 0.0, true)
		for k in 8:
			var out := Vector2.from_angle(k * TAU / 8.0)
			for far: float in [2.0, 3.8, 4.2]:
				_at("wall, ring at x %d, %.1f m out at %d degrees" % [middle, far, k * 45], mark, ground, middle + out.x * far, out.y * far, far < 4.0)
		mark.free()


func _bank() -> void:
	var ground := Drop.new(tan(deg_to_rad(BANK_DEG)), 30.0)
	var mark := _ring(ground, Vector3.ZERO, 10.0)
	for x: float in [2.0, 4.0, 6.0, 8.0, 9.8]:
		_at("bank falling away, %.1f m out" % x, mark, ground, x, 0.0, true)
	_at("bank falling away, to the side", mark, ground, 6.0, 7.0, true)
	mark.free()
