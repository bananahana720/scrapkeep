extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# A park's ground gives no bounce to a ball that rolls, so a crease does not lift it. A ball that falls still hops, as
# high as off ground of the usual kind. Walls and props keep their bounce.
# PLANT --plant-usual-ground -> [90 Hz, a crease of 12 degrees at 26 m/s: the ball stays on the ground]: usual ground

const GroundTouch := preload("res://src/movement/ground_touch.gd")
# The ball counts as off the ground from this gap on.
const LIFT_M := 0.005
const RUN_M := 40.0
# Falls onto level ground, in metres.
const LOW_M := 0.4
const HIGH_M: Array[float] = [5.0, 15.0]
# How high above the park the test ground lies.
const UP_M := 120.0


func _suite() -> String:
	return "ground_touch_test"


func _all() -> void:
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		var lifted := 0.0
		for speed: float in [14.0, 26.0]:
			for degrees: float in [6.0, 12.0, 20.0]:
				var usual := await _crease(degrees, speed, false)
				var ours := await _crease(degrees, speed, not T.plant_active("--plant-usual-ground"))
				var label := "%d Hz, a crease of %.0f degrees at %.0f m/s: " % [hz, degrees, speed]
				_t.check(label + "the ball stays on the ground", ours <= LIFT_M, "%.3f m, off usual ground %.3f m" % [ours, usual])
				lifted = maxf(lifted, usual)
		_t.check("%d Hz, usual ground lifts the ball at such creases" % hz, lifted > 2.0 * LIFT_M, "%.3f m" % lifted)
		await _ramps(hz)
		_t.check("%d Hz, a fall of %.1f m does not hop" % [hz, LOW_M], await _hop(LOW_M, true) <= LIFT_M, "")
		for height in HIGH_M:
			var usual := await _hop(height, false)
			var ours := await _hop(height, true)
			_t.check("%d Hz, a fall of %.0f m hops as on usual ground" % [hz, height], ours > LIFT_M and absf(ours - usual) <= usual * 0.1,
				"%.2f m, usual %.2f m" % [ours, usual])


# The steeper a ramp, the more of its bounce comes back, evenly: none lifts the ball at once, and a wall has all of it.
func _ramps(hz: int) -> void:
	var shares := []
	for degrees: float in [40.0, 50.0, 55.0, 65.0]:
		shares.append(await _crease(degrees, 26.0, not T.plant_active("--plant-usual-ground")) / await _crease(degrees, 26.0, false))
	var says := "%s of the usual lift at 40, 50, 55 and 65 degrees" % str(shares.map(func(s: float) -> float: return snappedf(s, 0.01)))
	_t.check("%d Hz, the bounce comes back evenly from ramp to wall" % hz,
		shares[0] < 0.1 and shares[1] < 0.4 and shares[2] > shares[1] and shares[2] < 0.75 and absf(shares[3] - 1.0) < 0.05, says)


# Level ground, then a slope that rises by so many degrees.
func _ground(degrees: float, ours: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	if ours:
		body.physics_material_override = GroundTouch.material()
	var shape := ConcavePolygonShape3D.new()
	var rise := tan(deg_to_rad(degrees)) * RUN_M
	var a := [Vector3(-9, 0, -RUN_M), Vector3(9, 0, -RUN_M), Vector3(-9, 0, 0), Vector3(9, 0, 0), Vector3(-9, rise, RUN_M), Vector3(9, rise, RUN_M)]
	shape.set_faces(PackedVector3Array([a[0], a[1], a[2], a[1], a[3], a[2], a[2], a[3], a[4], a[3], a[5], a[4]]))
	shape.backface_collision = true
	var held := CollisionShape3D.new()
	held.shape = shape
	body.add_child(held)
	_game.add_child(body)
	body.global_position = _spot("open") + Vector3.UP * UP_M
	return body


# The widest gap under the ball in the first third of a second past the crease.
func _crease(degrees: float, speed: float, ours: bool) -> float:
	var body := _ground(degrees, ours)
	var at := body.global_position
	for i in 2:
		await physics_frame
	_game.player.reset_to(at + Vector3(0.0, Tuning.RADIUS + 0.02, -8.0), Vector3(0.0, 0.0, speed))
	var tilt := deg_to_rad(degrees)
	var widest := 0.0
	var past := 0
	@warning_ignore("integer_division")
	while past < Engine.physics_ticks_per_second / 3:
		await physics_frame
		var from: Vector3 = _game.player.ball_position() - at
		# Both faces hold the ball by its radius: the nearer one counts.
		var gap := minf(from.y, from.dot(Vector3(0.0, cos(tilt), -sin(tilt)))) - Tuning.RADIUS
		if from.z > -2.0:
			past += 1
			widest = maxf(widest, gap)
	body.free()
	return widest


# How high a ball hops that fell so far onto level ground.
func _hop(height: float, ours: bool) -> float:
	var body := _ground(0.0, ours)
	var at := body.global_position
	for i in 2:
		await physics_frame
	_game.player.reset_to(at + Vector3(0.0, Tuning.RADIUS + height, 0.0))
	var hop := 0.0
	var met := -1
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		var gap: float = _game.player.ball_position().y - at.y - Tuning.RADIUS
		if met < 0 and gap < 0.1:
			met = i
		elif met >= 0 and i > met + 2:
			hop = maxf(hop, gap)
			if i > met + Engine.physics_ticks_per_second:
				break
	body.free()
	return hop
