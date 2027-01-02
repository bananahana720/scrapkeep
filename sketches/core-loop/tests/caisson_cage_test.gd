extends SceneTree
# guards: src/combat/caisson_cage.gd build pose tear stand fall_away sides _leaves_by _whole
# guards: src/combat/caisson_torn_side.gd build fly _physics_process _pose
# guards: src/combat/caisson_fight.gd lose _bars_lie

# PLANT --plant-mends -> [each piece he loses costs him one side for good]
# PLANT --plant-first-side -> [the side torn off is the one that looks the way the ball goes]
# PLANT --plant-starts-off -> [the torn side starts where it hung]
# PLANT --plant-skips -> [it flies on without a jump]
# PLANT --plant-hovers -> [it ends with its foot in the floor of the bowl]
# PLANT --plant-over-the-bank -> [it ends with its foot in the floor of the bowl]
# PLANT --plant-creeps -> [it keeps still once it has stuck]
# PLANT --plant-straight-on -> [over the middle of the bowl it stays clear of the lens behind the ball]
# PLANT --plant-stays-broken -> [a fight begun anew has the whole cage and no torn sides]
# PLANT --plant-tidies-up -> [after the last blow the torn sides stay in the floor]
# PLANT --plant-one-a-call -> [three pieces lost at once cost three sides]
# PLANT --plant-no-speed -> [the fight tears his cage the way the ball goes]

# What a blow that counts does to the Lamp Warden's cage, on a bare warden over a flat floor with no park. The test makes
# the steps itself, at three step rates. The place on the floor comes from the fight's own rule.
# Evidence limit: the lens is a point behind and above the ball, not the chase camera, and the floor is flat.

const Cage := preload("res://src/combat/caisson_cage.gd")
const TornSide := preload("res://src/combat/caisson_torn_side.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [23.0, 47.0]
# The bowl of the park's `caisson_pit` row: radius and depth.
const BOWL := Vector2(40.0, 4.0)
# How high he hangs over the floor when he is struck, and how far from the middle of the bowl.
const HANGS_M := 13.0
const OUT_M := [0.0, 15.0, 30.0]
# The ball meets him so far before his middle, and so far beside it.
const MEETS_M := 3.0
const BESIDE_M := [-2.0, 0.0, 2.0]
# The ball goes straight on. The lens behind and above it, and the nearest the middle of a torn side may come to it.
const LENS_BEHIND_M := 9.0
const LENS_ABOVE_M := 4.0
const LENS_CLEAR_M := 6.0
# A torn side may go this fast, in metres and in radians a second. A jump covers more in one step.
const FLIES_MPS := 80.0
const TURNS_RAD_S := 16.0
const WATCHED_S := 3.0


class Ground extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Ball extends RefCounted:
	var held := RigidBody3D.new()

	func body() -> RigidBody3D:
		return held


class Warden extends Node3D:
	var fleet: Object = null
	var terrain := Ground.new()
	var target := Ball.new()


# Planted faults in the torn side itself.
class BadSide extends TornSide:
	func fly(from: Transform3D, floor_at: Vector3, tall: float, seconds: float) -> void:
		var start := from.translated(Vector3.UP * 2.0) if T.plant_active("--plant-starts-off") else from
		super(start, floor_at + Vector3.UP * (4.0 if T.plant_active("--plant-hovers") else 0.0), tall, seconds)

	func _pose() -> void:
		super()
		if T.plant_active("--plant-skips") and _age > _flies_s * 0.5:
			global_position = _to.origin
		if T.plant_active("--plant-creeps") and _age > _flies_s:
			global_position += Vector3.RIGHT * _age * 0.2

	func _physics_process(delta: float) -> void:
		super(delta)
		if T.plant_active("--plant-creeps"):
			set_physics_process(true)


# The real cage, with the planted faults in it.
class TestCage extends Cage:
	func build(warden: Node3D, keeps: Node3D) -> void:
		super(warden, keeps)
		for k in _torn.size():
			var real := _torn[k]
			var view := real.get_child(0) as MeshInstance3D
			var bad := BadSide.new()
			bad.build(view.mesh, TALL, view.material_override as StandardMaterial3D, Color.WHITE, Callable())
			bad.visible = false
			bad.set_physics_process(false)
			bad.top_level = true
			real.get_parent().add_child(bad)
			real.free()
			_torn[k] = bad

	func pose(delta: float, open: bool) -> void:
		super(delta, open)
		if T.plant_active("--plant-mends") and not open:
			for petal in _petals:
				petal.visible = true

	func tear(lost: int, velocity: Vector3, beside: Vector3, lies: Callable) -> void:
		super(mini(lost, _lost + 1) if T.plant_active("--plant-one-a-call") else lost, velocity, beside, lies)
		if T.plant_active("--plant-straight-on"):
			var onward := velocity.normalized()
			for torn in _torn:
				if torn.is_physics_processing():
					torn.fly(torn.global_transform, torn.global_position + onward * LANDS_M, TALL, FLIES_S.y)

	func stand() -> void:
		if T.plant_active("--plant-stays-broken"):
			_whole()
			return
		super()

	func fall_away() -> void:
		super()
		if T.plant_active("--plant-tidies-up"):
			for torn in _torn:
				torn.visible = false

	func _leaves_by(onward: Vector3) -> int:
		if T.plant_active("--plant-first-side"):
			for k in SIDES:
				if _petals[k].visible:
					return k
		return super(onward)


# The cage as the fight calls it.
class HeardCage extends Cage:
	var calls: Array = []

	func tear(lost: int, velocity: Vector3, beside: Vector3, lies: Callable) -> void:
		calls.append([lost, Vector3.ZERO if T.plant_active("--plant-no-speed") else velocity, beside, lies.is_valid()])

	func stand() -> void:
		calls.append("stand")

	func fall_away() -> void:
		calls.append("fall away")


class BareRig extends Rig:
	func drain(_left: int) -> void:
		pass


class BareFight extends Fight:
	func set_up(warden: Warden) -> void:
		_warden = warden
		bowl = BOWL
		centre = Vector3.ZERO

	func lies_at(at: Vector3) -> Vector3:
		return at * Vector3(1, 0, 1) if T.plant_active("--plant-over-the-bank") else _bars_lie(at)


# One warden in his cage over the bowl.
class Yard extends RefCounted:
	var ground := Node3D.new()
	var keeps := Node3D.new()
	var warden := Warden.new()
	var cage := TestCage.new()
	var fight := BareFight.new()
	var petals: Array[Node3D] = []
	var torn: Array[Node3D] = []

	func _init(at := Vector3.UP * HANGS_M, turned := 0.0) -> void:
		(Engine.get_main_loop() as SceneTree).root.add_child(ground)
		ground.add_child(keeps)
		ground.add_child(warden)
		warden.position = at
		warden.rotation.y = turned
		fight.set_up(warden)
		cage.build(warden, keeps)
		for petal: Node3D in cage.find_children("CageSide*", "MeshInstance3D", true, false):
			petals.append(petal)
		for side: Node in keeps.get_children():
			if side is TornSide:
				torn.append(side as Node3D)
		swing(true)

	# He opens or shuts himself, all the way.
	func swing(open: bool) -> void:
		for i in 10:
			cage.pose(Cage.SHUTS_S * 0.2, open)

	func strike(lost: int, velocity: Vector3, beside := Vector3.RIGHT) -> void:
		cage.tear(lost, velocity, beside, fight.lies_at)

	func standing() -> Array[Node3D]:
		return petals.filter(func(petal: Node3D) -> bool: return petal.is_visible_in_tree())

	func lying() -> Array[Node3D]:
		return torn.filter(func(side: Node3D) -> bool: return side.is_visible_in_tree())

	# One step of everything that moves by itself.
	func step(delta: float) -> void:
		if cage.is_processing():
			cage._process(delta)
		for side: TornSide in torn:
			if side.is_physics_processing():
				side._physics_process(delta)

	func run(seconds: float, hz := 60) -> void:
		for i in roundi(seconds * hz):
			step(1.0 / hz)

	func close() -> void:
		warden.target.held.free()
		ground.free()


var t := T.new("caisson_cage_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_counted()
	_at_once()
	_which()
	_flight()
	_lens()
	_anew()
	_last_blow()
	_called()
	MotionPrefs.reset_for_tests()
	quit(t.verdict())


static func _heading(degrees: float) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, deg_to_rad(degrees))


static func _middle_of(petal: Node3D) -> Transform3D:
	return petal.global_transform.translated_local(Vector3.UP * Cage.TALL * 0.5).orthonormalized()


func _counted() -> void:
	var wrong: Array = []
	var yard := Yard.new()
	for lost: int in [1, 2, 3]:
		yard.swing(true)
		yard.strike(lost, _heading(70.0 * lost) * 24.0)
		var left := yard.standing()
		for open: bool in [false, true, false]:
			yard.run(0.5)
			yard.swing(open)
			if yard.standing() != left or left.size() != Cage.SIDES - lost or yard.cage.sides() != left.size() or yard.lying().size() != lost:
				wrong.append([lost, open, yard.standing().size(), yard.cage.sides(), yard.lying().size()])
	yard.close()
	var _ok_1 := t.check("each piece he loses costs him one side for good", wrong.is_empty(), str(wrong))


func _at_once() -> void:
	var wrong: Array = []
	for lost: int in [1, 2, 3]:
		var yard := Yard.new()
		yard.strike(lost, _heading(10.0) * 24.0)
		# The same count again tears nothing more.
		yard.strike(lost, _heading(10.0) * 24.0)
		yard.run(WATCHED_S)
		if yard.standing().size() != Cage.SIDES - lost or yard.cage.sides() != Cage.SIDES - lost or yard.lying().size() != lost:
			wrong.append([lost, yard.standing().size(), yard.cage.sides(), yard.lying().size()])
		yard.close()
	var _ok_2 := t.check("three pieces lost at once cost three sides", wrong.is_empty(), str(wrong))


func _which() -> void:
	var wrong: Array = []
	var blows := 0
	for turned: float in [0.0, 0.7]:
		for first in range(5, 360, 25):
			var yard := Yard.new(Vector3.UP * HANGS_M, turned)
			for lost: int in [1, 2, 3]:
				var onward := _heading(first + 20.0 * lost)
				var was := yard.standing()
				var most := -INF
				var looks := {}
				for petal in was:
					looks[petal] = ((petal.global_position - yard.warden.global_position) * Vector3(1, 0, 1)).normalized().dot(onward)
					most = maxf(most, looks[petal])
				yard.strike(lost, onward * 24.0 + Vector3.DOWN * 15.0)
				var left := yard.standing()
				var gone := was.filter(func(petal: Node3D) -> bool: return petal not in left)
				blows += 1
				if gone.size() != 1 or looks[gone[0]] < most - 0.001:
					wrong.append([turned, first, lost, gone.size()])
			yard.close()
	var _ok_3 := t.check("the side torn off is the one that looks the way the ball goes", wrong.is_empty(), "%d blows, wrong %s" % [blows, wrong.slice(0, 4)])


func _flight() -> void:
	var off: Array = []
	var jumped: Array = []
	var loose: Array = []
	var moved: Array = []
	var fastest := 0.0
	var turned := 0.0
	var farthest := 0.0
	for reduced: bool in [false, true]:
		MotionPrefs.reduced_motion = reduced
		for hz: int in RATES:
			for speed: float in SPEEDS:
				for out: float in OUT_M:
					var yard := Yard.new(Vector3(out, HANGS_M, 0.0))
					for lost: int in [1, 2, 3]:
						var run := [reduced, hz, speed, out, lost]
						var hung := {}
						for petal in yard.standing():
							hung[petal] = _middle_of(petal)
						yard.strike(lost, _heading(50.0 + 60.0 * lost) * speed)
						var side := yard.torn[lost - 1]
						for petal in yard.standing():
							var _was_there := hung.erase(petal)
						var from: Transform3D = hung.values()[0]
						if side.global_position.distance_to(from.origin) > 0.01 or _turn(from, side.global_transform) > 0.01:
							off.append(run + [side.global_position - from.origin, _turn(from, side.global_transform)])
						var was := side.global_transform
						for i in roundi(WATCHED_S * hz):
							yard.step(1.0 / hz)
							var now := side.global_transform
							fastest = maxf(fastest, now.origin.distance_to(was.origin) * hz)
							turned = maxf(turned, _turn(was, now) * hz)
							if now.origin.distance_to(was.origin) * hz > FLIES_MPS or _turn(was, now) * hz > TURNS_RAD_S:
								jumped.append(run + [i, now.origin.distance_to(was.origin), _turn(was, now)])
							was = now
						var foot := was * (Vector3.DOWN * Cage.TALL * 0.5)
						var flat := Vector2(foot.x, foot.z).length()
						farthest = maxf(farthest, flat)
						if foot.y > -0.3 or foot.y < -2.5 or was.origin.y < 1.0 or flat > BOWL.x:
							loose.append(run + [foot, was.origin.y])
						yard.run(1.0, hz)
						if side.global_transform != was:
							moved.append(run + [side.global_position - was.origin])
					yard.close()
	MotionPrefs.reset_for_tests()
	var _ok_4 := t.check("the torn side starts where it hung", off.is_empty(), str(off.slice(0, 3)))
	var _ok_5 := t.check("it flies on without a jump", jumped.is_empty(), "%.0f m/s and %.1f rad/s at most %s" % [fastest, turned, jumped.slice(0, 3)])
	var _ok_6 := t.check("it ends with its foot in the floor of the bowl", loose.is_empty(), "%.1f m from the middle at most %s" % [farthest, loose.slice(0, 3)])
	var _ok_7 := t.check("it keeps still once it has stuck", moved.is_empty(), str(moved.slice(0, 3)))


static func _turn(a: Transform3D, b: Transform3D) -> float:
	return a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())


func _lens() -> void:
	for out: float in OUT_M:
		var near: Array = []
		var closest := {}
		for hz: int in RATES:
			for speed: float in SPEEDS:
				for degrees in range(0, 360, 15):
					for beside: float in BESIDE_M:
						var yard := Yard.new(Vector3(0.0, HANGS_M, out))
						var onward := _heading(degrees)
						var ball := yard.warden.position - onward * MEETS_M + onward.cross(Vector3.UP) * beside
						yard.strike(1, onward * speed, yard.warden.position - ball)
						var least := INF
						var when := 0.0
						for i in roundi(WATCHED_S * hz) + 1:
							var lens := ball + onward * (speed * i / hz - LENS_BEHIND_M) + Vector3.UP * LENS_ABOVE_M
							var gap := yard.torn[0].global_position.distance_to(lens)
							if gap < least:
								least = gap
								when = float(i) / hz
							yard.step(1.0 / hz)
						closest[speed] = snappedf(minf(closest.get(speed, INF), least), 0.01)
						if least < LENS_CLEAR_M:
							near.append([hz, speed, degrees, beside, snappedf(least, 0.01), snappedf(when, 0.01)])
						yard.close()
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[4] < b[4])
		var where := "over the middle of the bowl" if out == 0.0 else "%.0f m out" % out
		var _ok_8 := t.check("%s it stays clear of the lens behind the ball" % where, near.is_empty(),
				"metres at each speed %s, %d too near %s" % [closest, near.size(), near.slice(0, 4)])


func _anew() -> void:
	var wrong: Array = []
	# Begun anew while the third side still flies, and after the last blow.
	for last: bool in [false, true]:
		var yard := Yard.new()
		for lost: int in [1, 2, 3]:
			yard.strike(lost, _heading(40.0 * lost) * 24.0)
			yard.run(0.3)
		if last:
			yard.cage.fall_away()
			yard.run(1.0)
		yard.cage.stand()
		yard.run(1.0)
		yard.swing(false)
		var straight := yard.petals.all(func(petal: Node3D) -> bool: return petal.rotation.is_zero_approx() and petal.global_basis.get_scale().is_equal_approx(Vector3.ONE))
		if yard.standing().size() != Cage.SIDES or yard.cage.sides() != Cage.SIDES or not straight or not yard.lying().is_empty():
			wrong.append([last, yard.standing().size(), yard.cage.sides(), straight, yard.lying().size()])
		yard.strike(1, _heading(0.0) * 24.0)
		if yard.standing().size() != Cage.SIDES - 1 or yard.lying().size() != 1:
			wrong.append([last, "the next blow", yard.standing().size(), yard.lying().size()])
		yard.close()
	var _ok_9 := t.check("a fight begun anew has the whole cage and no torn sides", wrong.is_empty(), str(wrong))


func _last_blow() -> void:
	var yard := Yard.new()
	yard.strike(3, _heading(20.0) * 24.0)
	yard.run(WATCHED_S)
	var lay := yard.torn.map(func(side: Node3D) -> Transform3D: return side.global_transform)
	yard.cage.fall_away()
	yard.run(1.0)
	var lies := yard.torn.map(func(side: Node3D) -> Transform3D: return side.global_transform)
	var _ok_10 := t.check("after the last blow the torn sides stay in the floor", yard.lying().size() == 3 and lay == lies, "%d lie there" % yard.lying().size())
	var _ok_11 := t.check("and nothing hangs round him any more", yard.standing().is_empty(), "%d sides" % yard.standing().size())
	yard.close()


func _called() -> void:
	var yard := Yard.new(Vector3(4.0, HANGS_M, 2.0))
	var heard := HeardCage.new()
	var rig := BareRig.new()
	yard.ground.add_child(heard)
	yard.ground.add_child(rig)
	yard.fight.cage = heard
	yard.fight.rig = rig
	var ball := yard.warden.target.held
	yard.ground.add_child(ball)
	ball.global_position = Vector3(1.0, HANGS_M, 2.0)
	ball.linear_velocity = Vector3(31.0, -4.0, 7.0)
	for left: int in [4, 3, 2, 1, 0]:
		yard.fight.lose(left)
	var beside := Vector3(3.0, 0.0, 0.0)
	var going := ball.linear_velocity
	var want := ["stand", [1, going, beside, true], [2, going, beside, true], [3, going, beside, true], "fall away"]
	var _ok_12 := t.check("the fight tears his cage the way the ball goes", heard.calls == want, str(heard.calls))
	ball.get_parent().remove_child(ball)
	yard.close()
