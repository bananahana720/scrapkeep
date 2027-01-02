extends SceneTree
# guards: src/boss/safe_return.gd place way _spots _clear

# PLANT --plant-no-marks -> [a ball set back beside a mark that lies across its way is turned out of it, as fast as before]
# PLANT --plant-no-answer -> [a part that is not solid yet is kept clear of, and is solid a second later]

# The place and the way a ball gets when a fight sets it back, on a bare floor with blocks: what is free, what is taken, what
# only the boss knows of, and the same answer every time and at every tick rate.

const SafeReturn := preload("res://src/boss/safe_return.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RING := 26.0
const WISH := Vector3(0.0, 2.0, RING)
const MACHINE := Vector3(0.0, 0.0, -10.0)
# A place costs about 0.035 ms in the cloud, and a way walked from it ten times that.
const MOST_PLACES := 48
const RATES := [60, 90, 120]

var _t := T.new("safe_return_test")
var _room: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var usual := Engine.physics_ticks_per_second
	var answers := []
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		answers.append(await _cases(rate))
	Engine.physics_ticks_per_second = usual
	var _r1 := _t.check("the same places at 60, 90 and 120 ticks a second", answers[0] == answers[1] and answers[1] == answers[2], str(answers[0]))
	await _comes_later()
	await _few_places()
	await _out_of_marks()
	await _past_a_wide_wall()
	await _off_the_way_in()
	quit(_t.verdict())


func _cases(rate: int) -> Array:
	var found := []
	await _clear()
	var _r2 := _t.check("%d: a free place is kept as it is" % rate, _place() == WISH, str(_place()))

	var block := _block(Vector3(0.0, 0.0, RING), Vector3(6.0, 8.0, 6.0))
	await physics_frame
	var beside := _place()
	found.append(beside)
	var _r3 := _t.check("%d: a block on the place sends it along the ring to the nearest room" % rate,
		_gap(block, beside) >= Tuning.RADIUS and absf(_out(beside) - RING) < 0.1 and beside.distance_to(WISH) < 8.0, str(beside))
	var _r4 := _t.check("%d: asked twice it answers the same" % rate, _place() == beside)

	await _clear()
	var wall := _block(Vector3(0.0, 0.0, RING - 5.0), Vector3(8.0, 8.0, 1.0))
	await physics_frame
	var round_it := _place()
	found.append(round_it)
	var _r5 := _t.check("%d: with a wall between it and the middle it goes where the way in is open" % rate,
		absf(round_it.x) > 4.0 + Tuning.RADIUS and absf(_out(round_it) - RING) < 0.1, "%s, wall %s" % [round_it, wall.position])

	await _clear()
	for k in 48:
		var turned := _block(Vector3(0.0, 0.0, RING).rotated(Vector3.UP, TAU * k / 48.0), Vector3(4.0, 8.0, 3.0))
		turned.rotation.y = TAU * k / 48.0
	await physics_frame
	var nearer := _place()
	found.append(nearer)
	var _r6 := _t.check("%d: with the whole ring taken it takes another ring, inside it" % rate, _out(nearer) < RING - 2.0 and nearer.y > 0.0, str(nearer))

	await _clear(Vector3(200.0, 2.0, 40.0))
	var edge := _place()
	found.append(edge)
	var _r7 := _t.check("%d: without a floor there it goes where one is" % rate, absf(edge.z) < 20.0 and edge.y > 0.0, str(edge))

	await _clear()
	var last := _place(func(_at: Vector3) -> bool: return false)
	found.append(last)
	var _r8 := _t.check("%d: with every place refused it takes the one farthest from the machine" % rate,
		last.distance_to(MACHINE) > RING + 8.0 and last.is_finite(), str(last))
	var on_it := _block(Vector3(0.0, 0.0, RING + 3.0), Vector3(6.0, 8.0, 6.0))
	await physics_frame
	var next := _place(func(_at: Vector3) -> bool: return false)
	found.append(next)
	var _r9 := _t.check("%d: and never one inside a body" % rate, _gap(on_it, next) >= Tuning.RADIUS and next.distance_to(MACHINE) > RING, str(next))

	await _clear(Vector3.ZERO)
	var _r10 := _t.check("%d: with no floor anywhere it still gives a place" % rate, _place() == WISH, str(_place()))

	await _clear()
	var tangent := Vector3(15.0, -9.0, 0.0)
	var _r11 := _t.check("%d: a ball that rolls along the ring keeps its way" % rate, _way(tangent).is_equal_approx(Vector3(15.0, 0.0, 0.0)), str(_way(tangent)))
	for rolling: Vector3 in [Vector3(0.0, 0.0, 20.0), Vector3(9.0, 4.0, 12.0), Vector3(-3.0, 0.0, 14.0)]:
		var now := _way(rolling)
		found.append(now)
		var _r12 := _t.check("%d: one that rolls out is turned to stay in, as fast as before" % rate,
			now.z <= 1.5 and is_equal_approx(now.length(), Vector2(rolling.x, rolling.z).length()), "%s to %s" % [rolling, now])
	var _r13 := _block(Vector3(6.0, 0.0, RING), Vector3(2.0, 8.0, 12.0))
	await physics_frame
	var off := _way(tangent)
	found.append(off)
	var _r14 := _t.check("%d: one that would roll into a wall is turned off it, as fast as before" % rate,
		off.z < -4.0 and is_equal_approx(off.length(), 15.0), str(off))
	return found


# The body's layer is off now, and only the boss knows. A second later it is solid.
func _comes_later() -> void:
	await _clear()
	var late := _block(Vector3(0.0, 0.0, RING), Vector3(6.0, 8.0, 6.0))
	late.collision_layer = 0
	await physics_frame
	var knows := func(here: Vector3) -> bool: return T.plant_active("--plant-no-answer") or _gap(late, here) > Tuning.RADIUS + 0.5
	var at := _place(knows)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	late.collision_layer = 1
	await physics_frame
	var ball := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS
	ball.shape = shape
	ball.transform.origin = at
	var _r15 := _t.check("a part that is not solid yet is kept clear of, and is solid a second later",
		root.world_3d.direct_space_state.intersect_shape(ball).is_empty() and absf(_out(at) - RING) < 0.1, str(at))


# With nothing free, every place that is tried is counted. The bowl of the first boss is the widest.
func _few_places() -> void:
	await _clear(Vector3(200.0, 2.0, 200.0))
	var asked: Array[Vector3] = []
	var never := func(here: Vector3) -> bool:
		asked.append(here)
		return false
	var at := SafeReturn.place(root.world_3d.direct_space_state, Vector3(0.0, 2.0, 50.0), Vector3.ZERO, never, MACHINE)
	var _few := _t.check("with nothing free in the widest arena it tries %d places at most, and gives one" % MOST_PLACES,
		asked.size() > 20 and asked.size() <= MOST_PLACES and at.is_finite(), "%d places, %s" % [asked.size(), at])


# A mark across the way the ball goes, beside the place it lands on. Its way in is free.
func _out_of_marks() -> void:
	await _clear()
	for side: float in [1.0, -1.0]:
		var mark := Hazard.new()
		mark.commit_lane("across", Hazard.Threat.Type.LANE, Vector3(side * 8.0, 0.0, RING - 10.0), Vector3.BACK, 0.0, 30.0, 3.0, 3.0, 1.0, 1.0)
		var marks: Array = [] if T.plant_active("--plant-no-marks") else [mark]
		var going := SafeReturn.way(root.world_3d.direct_space_state, WISH, Vector3(side * 15.0, 0.0, 0.0), Vector3.ZERO, marks)
		var hot := 0
		for i in 40:
			hot += int(mark.will_burn(Vector3(0.0, 1.0, RING) + going.normalized() * 0.5 * i))
		var _out_of := _t.check("a ball set back beside a mark that lies across its way is turned out of it, as fast as before",
			hot == 0 and is_equal_approx(going.length(), 15.0) and mark.will_burn(Vector3(side * 8.0, 1.0, RING)), "%s, %d of 40 points burn" % [going, hot])
		mark.free()


# So wide that the first places tried all face it. The machine stands where the farthest of them is the wanted place.
func _past_a_wide_wall() -> void:
	for wide: float in [12.0, 18.0, 24.0]:
		await _clear()
		var _wall := _block(Vector3(0.0, 0.0, RING - 5.0), Vector3(wide, 8.0, 1.0))
		await physics_frame
		var at := _place()
		var _past := _t.check("with a wall %d m wide on the way in it goes past its end" % roundi(wide),
			absf(at.x) > wide * 0.5 + Tuning.RADIUS or at.z < 0.0, str(at))


# A mark across the way in, and a ball that rolls nearly straight at it. Both ways along the ring are free.
func _off_the_way_in() -> void:
	await _clear()
	var mark := Hazard.new()
	mark.commit_lane("inwards", Hazard.Threat.Type.LANE, Vector3(-30.0, 0.0, RING - 7.0), Vector3.RIGHT, 0.0, 60.0, 3.0, 3.0, 1.0, 1.0)
	for lean: float in [0.0, 20.0, -20.0, 45.0, -45.0, 90.0]:
		var going := SafeReturn.way(root.world_3d.direct_space_state, WISH, Vector3(0.0, 0.0, -15.0).rotated(Vector3.UP, deg_to_rad(lean)), Vector3.ZERO, [mark])
		var hot := 0
		for i in 20:
			hot += int(mark.will_burn(Vector3(0.0, 1.0, RING) + going.normalized() * 0.5 * i))
		var _off := _t.check("a ball that rolls %d degrees off the way in is turned out of the mark on it" % roundi(lean),
			hot == 0 and is_equal_approx(going.length(), 15.0), "%s, %d of 20 points burn" % [going, hot])
	mark.free()


func _place(allowed := func(_at: Vector3) -> bool: return true) -> Vector3:
	return SafeReturn.place(root.world_3d.direct_space_state, WISH, Vector3.ZERO, allowed, MACHINE)


func _way(rolling: Vector3) -> Vector3:
	return SafeReturn.way(root.world_3d.direct_space_state, WISH, rolling, Vector3.ZERO)


func _clear(ground := Vector3(200.0, 2.0, 200.0)) -> void:
	if _room != null:
		_room.free()
	_room = Node3D.new()
	root.add_child(_room)
	if ground != Vector3.ZERO:
		var _r16 := _block(Vector3(0.0, -ground.y, 0.0), ground)
	await physics_frame
	await physics_frame


# `at` is the middle of its underside.
func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	body.add_child(holder)
	body.position = at + Vector3.UP * size.y * 0.5
	_room.add_child(body)
	return body


# From the side of an upright block to this point, seen from above.
static func _gap(block: StaticBody3D, at: Vector3) -> float:
	var holder: CollisionShape3D = block.get_child(0)
	var box: BoxShape3D = holder.shape
	var half := box.size * 0.5
	var off := block.to_local(at).abs() - half
	return Vector2(maxf(off.x, 0.0), maxf(off.z, 0.0)).length()


static func _out(at: Vector3) -> float:
	return Vector2(at.x, at.z).length()
