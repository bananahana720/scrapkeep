extends SceneTree

# What a beaten machine drops bursts away from the ball, falls and lies on the ground within half
# a second, the same at every physics rate, and every unit is still there to pick up.
# A ram's pieces and gears wait a quarter of a second before they fly to the ball, and none is lost by it.
# Planted faults: `-- plant_never_lands` takes the ground looks away, `-- plant_no_wait` the wait.
const Field := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")
const SCRAP := 8
const COGS := 4
const SLOPE := 0.3
const SLOPE_X := 60.0
const PIT := Vector3(200.0, 1.0, 0.0)

var t := T.new("scrap_fall_test")


func _initialize() -> void:
	_run.call_deferred()


func _slab(at: Vector3, size: Vector3, tilt := 0.0) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.basis = Basis(Vector3.FORWARD, -atan(tilt))
	body.position = at + body.basis * Vector3(0.0, -size.y * 0.5, 0.0)
	root.add_child(body)


# The floor is at zero, the ramp climbs eastwards through (SLOPE_X, 0), and the pit has neither.
func _ground(at: Vector3) -> float:
	return (at.x - SLOPE_X) * SLOPE if at.x > SLOPE_X - 15.0 else 0.0


func _field() -> Field:
	var field := Field.new()
	root.add_child(field)
	field.setup()
	if "plant_never_lands" in OS.get_cmdline_user_args():
		field.ground_looks_per_step = 0
	return field


func _smash(field: Field, at: Vector3, ball: Vector3) -> void:
	field.step(ball, 0.0, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	field.drop(at, SCRAP, rng)
	field.drop_cogs(at, COGS)


func _run_for(field: Field, ball: Vector3, seconds: float, hz: int) -> Array:
	var taken := 0
	var cogs := 0
	for i in roundi(seconds * hz):
		taken += field.step(ball, 0.0, 1.0 / hz).size()
		for value in field.cog_values:
			cogs += int(value)
	return [taken, cogs]


# How far the underside of each piece is above the ground below it.
func _clearances(field: Field) -> Array:
	var out := []
	for piece in field.loose():
		out.append(piece.at.y - piece.under - _ground(piece.at))
	return out


func _spots(field: Field) -> Array:
	var out := []
	for piece in field.loose():
		out.append(piece.rest.snappedf(0.001))
	return out


func _lands(name: String, at: Vector3, ball: Vector3, hz: int) -> Array:
	var field := _field()
	_smash(field, at, ball)
	_run_for(field, ball, 0.1, hz)
	t.eq("%s: every piece is still falling at 0.1 s (%d Hz)" % [name, hz], field.airborne(), SCRAP + COGS)
	_run_for(field, ball, 0.5, hz)
	t.eq("%s: every piece has landed at 0.6 s (%d Hz)" % [name, hz], field.airborne(), 0)
	var gaps := _clearances(field)
	t.check("%s: every piece lies on the ground (%d Hz)" % [name, hz],
		gaps.all(func(gap): return absf(gap) < 0.1), "gaps %.2f to %.2f m" % [gaps.min(), gaps.max()])
	var way := Vector3(at.x - ball.x, 0.0, at.z - ball.z).normalized()
	t.check("%s: none comes back over the ball's side (%d Hz)" % [name, hz],
		field.loose().all(func(piece): return (piece.rest - at).dot(way) > 0.0))
	t.check("%s: what lies about is not marked to shine (%d Hz)" % [name, hz],
		field.loose().all(func(piece): return not piece.shines))
	var spots := _spots(field)
	field.free()
	return spots


func _run() -> void:
	_slab(Vector3.ZERO, Vector3(90.0, 2.0, 90.0))
	_slab(Vector3(SLOPE_X, 0.0, 0.0), Vector3(28.0, 2.0, 40.0), SLOPE)
	for i in 3:
		await physics_frame
	var flat := {}
	for hz in [60, 90, 120]:
		flat[hz] = _lands("level", Vector3(0.0, 1.0, 0.0), Vector3(-20.0, 1.0, 0.0), hz)
		_lands("slope", Vector3(SLOPE_X, 1.0, 0.0), Vector3(SLOPE_X, 1.0, 20.0), hz)
		_lands("hit in the air", Vector3(10.0, 9.0, 10.0), Vector3(-10.0, 9.0, 10.0), hz)
	t.check("the same pieces lie in the same places at 60, 90 and 120 Hz", flat[60] == flat[90] and flat[90] == flat[120])
	_stays("over a pit", PIT)
	_stays("too high above the ground", Vector3(0.0, 30.0, 0.0))
	_pulled_in_flight()
	for hz in [60, 90, 120]:
		for speed in [15.0, 40.0]:
			_rammed(speed, hz)
		_round_ends(hz)
	quit(t.verdict())


func _stays(name: String, at: Vector3) -> void:
	var field := _field()
	var ball := at + Vector3(-20.0, 0.0, 0.0)
	_smash(field, at, ball)
	_run_for(field, ball, 0.6, 90)
	t.check("%s: the pieces stay at the machine's height" % name,
		field.airborne() == 0 and field.loose().all(func(piece): return is_equal_approx(piece.rest.y, at.y + Field.FALL_FROM)))
	_pays(name, field)


# Parks the ball on each piece still lying until none is left.
func _pays(name: String, field: Field) -> void:
	var taken := 0
	var cogs := 0
	var guard := 0
	while not field.loose().is_empty() and guard < 200:
		guard += 1
		var paid := _run_for(field, field.loose()[0].rest, 0.1, 90)
		taken += paid[0]
		cogs += paid[1]
	t.eq("%s: every unit is paid once" % name, [taken, cogs], [SCRAP, COGS])
	field.free()


# The machine's drop as a kill makes it.
func _kill(field: Field, at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var waits := not "plant_no_wait" in OS.get_cmdline_user_args()
	field.drop(at, SCRAP, rng, waits)
	field.drop_cogs(at, COGS, waits)


# The ball runs into a machine at the origin and keeps going.
func _rammed(speed: float, hz: int) -> void:
	var field := _field()
	var ball := Vector3(-6.0, 1.0, 0.0)
	var step := Vector3(speed / hz, 0.0, 0.0)
	while ball.x < -1.5:
		ball += step
		field.step(ball, speed, 1.0 / hz)
	_kill(field, Vector3(0.0, 1.0, 0.0))
	var taken := 0
	var cogs := 0
	var first := -1.0
	var last := -1.0
	for i in hz:
		ball += step
		var now := field.step(ball, speed, 1.0 / hz).size()
		var gears := 0
		for value in field.cog_values:
			gears += int(value)
		if now + gears > 0:
			taken += now
			cogs += gears
			last = (i + 1.0) / hz
			if first < 0.0:
				first = last
	var name := "ram at %d m/s, %d Hz" % [int(speed), hz]
	t.eq("%s: all the scrap and gears arrive within a second" % name, [taken, cogs], [SCRAP, COGS])
	t.check("%s: none of it in the first quarter second" % name, first > 0.249, "first at %.3f s, last at %.3f s" % [first, last])
	field.free()


func _round_ends(hz: int) -> void:
	var field := _field()
	var ball := Vector3(-2.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	_kill(field, Vector3(0.0, 1.0, 0.0))
	var taken := 0
	var cogs := 0
	for i in hz / 10:
		taken += field.step(ball, 0.0, 1.0 / hz).size()
		for value in field.cog_values:
			cogs += int(value)
	taken += field.settle_bursts().size()
	for value in field.cog_values:
		cogs += int(value)
	t.eq("a round that ends during the wait still pays all of it (%d Hz)" % hz, [taken, cogs], [SCRAP, COGS])
	t.eq("and nothing is left to pay twice (%d Hz)" % hz, field.count() + field.cog_count(), 0)
	field.free()


func _pulled_in_flight() -> void:
	var field := _field()
	var ball := Vector3(-3.0, 1.0, 0.0)
	_smash(field, Vector3(0.0, 1.0, 0.0), ball)
	var tick := Engine.physics_ticks_per_second
	var first := _run_for(field, ball, 1.0 / tick, tick)
	var caught := field.loose().filter(func(piece): return piece.caught).size()
	t.check("what jumps to the ball is marked to shine",
		field.loose().all(func(piece): return piece.shines == piece.caught))
	t.check("a piece still flying is already pulled", caught + first[0] + first[1] == SCRAP + COGS, "%d caught" % caught)
	var rest := _run_for(field, ball, 1.0, 90)
	t.eq("and all of them arrive", [first[0] + rest[0], first[1] + rest[1]], [SCRAP, COGS])
	field.free()
