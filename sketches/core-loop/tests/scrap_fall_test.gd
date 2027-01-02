extends SceneTree

# What a beaten machine drops bursts away from the ball, falls and lies on the ground within half
# a second, the same at every physics rate, and every unit is still there to pick up.
# A ram's pieces and gears wait a quarter of a second before they fly to the ball, and none is lost by it.
# What lies can be counted: it lies apart, off the machines beaten by then, and smaller than what is laid.
# Several beaten in one step drop over the next steps, and nothing of it is lost or looks longer for a place than it must.
# So does what falls from crates: a ball that only passes, a magnet card and a save still get all of it.
# Planted faults: `-- plant_never_lands` takes the ground looks away, `-- plant_no_wait` the wait,
# `-- plant_heap` the room the pieces leave each other.
const Field := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")
const SCRAP := 8
const COGS := 4
# A chaser's three scrap at the parks' four to one.
const CHASER_DROP := 12
const SLOPE := 0.3
const SLOPE_X := 60.0
const PIT := Vector3(200.0, 1.0, 0.0)
const FULL_SPEED := 40.0
const MACHINES := 20
# Of 192 pieces.
const LAID_AT_ONCE := 24
const APART := 8.0
const RIDE_Z := 80.0
# Scrap and gears the field on the trunk gets from the same ride.
const TRUNK_PICKED := 240
const CRATES := 12
# A ball at full speed passes this far beside a large drop, which is within its reach for a few steps more.
const PASS_SCRAP := 240
const PASS_COGS := 60
const PASS_ASIDE := 17.0
const PASS_AHEAD := 2.0
# Scrap and gears it got at 60, 90 and 120 Hz when a drop was still laid whole.
const PASS_PICKED := 300
# A ball that leaves just as a drop falls has only the nearest of its pieces in reach. What it got then, by rate.
const EDGE_AHEAD := 9.0
const EDGE_ASIDE := 15.5
const EDGE_SCRAP := 160
const EDGE_COGS := 40
const EDGE_PICKED := {60: 2, 90: 51, 120: 69}


class LevelGround:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, clearance := 1.8) -> Vector3:
		return Vector3(x, clearance, z)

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
	if "plant_heap" in OS.get_cmdline_user_args():
		field.burst_room = 0.0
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
	_slab(Vector3(110.0, 0.0, RIDE_Z), Vector3(280.0, 2.0, 12.0))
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
		_ends_as_it_comes_out(hz)
		_passed_by(hz)
		_ends_after_a_crate(hz)
	_crates_at_once()
	_crate_among_beaten()
	_pulled_as_it_falls()
	_saved_as_it_falls()
	_cleared_as_it_falls()
	_told_apart()
	_several_at_once()
	_counted()
	_laid_shine()
	_continued()
	_ride()
	quit(t.verdict())


# Gears out of one machine start apart, so the first pictures already show them one by one.
func _told_apart() -> void:
	var field := _field()
	var at := Vector3(0.0, 1.0, 0.0)
	var ball := at + Vector3(-20.0, 0.0, 0.0)
	field.step(ball, 0.0, 0.0)
	field.drop_cogs(at, COGS)
	var middle := at + Vector3.UP * Field.FALL_FROM
	var off: Array = field.loose().map(func(piece): return piece.at.distance_to(middle))
	t.check("no gear starts farther than %.2f m from the middle" % Field.BURST_APART_M, off.max() <= Field.BURST_APART_M + 0.001,
		"the farthest %.2f m" % off.max())
	_run_for(field, ball, 0.05, 60)
	var pieces := field.loose()
	var least := INF
	for i in pieces.size():
		for j in i:
			least = minf(least, pieces[i].at.distance_to(pieces[j].at))
	t.check("three pictures in, no two gears are within 0.3 m", least >= 0.3, "nearest two %.2f m" % least)
	field.free()


# Two machines beaten beside each other, each with what a chaser drops in the parks.
func _counted() -> void:
	var field := _field()
	var ball := Vector3(-20.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var machines := [Vector3(0.0, 1.0, -1.2), Vector3(0.0, 1.0, 1.2)]
	for at in machines:
		field.drop(at, CHASER_DROP, rng)
		field.drop_cogs(at, CHASER_DROP)
	_run_for(field, ball, 0.6, 90)
	var pieces := field.loose()
	t.eq("every one of two machines' pieces lies there", pieces.size(), CHASER_DROP * 4)
	var deepest := 0.0
	var nearest := INF
	for i in pieces.size():
		# The pieces come in the order dropped. A machine still standing cannot be kept clear of.
		for machine in machines.slice(0, 1 + i / (CHASER_DROP * 2)):
			nearest = minf(nearest, _level(pieces[i].rest, machine))
		for j in i:
			var wide := maxf(pieces[i].wide, pieces[j].wide)
			deepest = maxf(deepest, (wide - _level(pieces[i].rest, pieces[j].rest)) / wide)
	t.check("none lies inside another by more than a third", deepest <= 1.0 / 3.0, "the deepest by %.2f of its width" % deepest)
	t.check("none lies on its own machine or one beaten before it", nearest >= Field.WRECK_CLEAR_M - 0.001, "the nearest %.2f m from a middle" % nearest)
	field.free()


func _level(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _widest(pieces: Array) -> float:
	return pieces.map(func(piece): return piece.wide).max()


# Lines and trails are laid for the player to follow, so they keep the shine.
func _laid_shine() -> void:
	var field := _field()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	field.lay_out(LevelGround.new(), [[Vector2(-20.0, 40.0), Vector2(20.0, 40.0)]], 1.0, rng)
	var lines := field.loose().size()
	field.lay_trail(LevelGround.new(), {"points": PackedVector2Array([Vector2(-20.0, -40.0), Vector2(20.0, -40.0)]),
		"spacing_m": 3.0, "phrase": 4, "rest": 1})
	var all := field.loose()
	t.check("laid lines and trails shine", lines > 0 and all.size() > lines and all.all(func(piece): return piece.shines),
		"%d of %d shine" % [all.filter(func(piece): return piece.shines).size(), all.size()])
	field.free()


# What was not picked up when the game was closed lies there after Continue, and does not burst again.
func _continued() -> void:
	var before := _field()
	var ball := Vector3(-20.0, 1.0, 0.0)
	_smash(before, Vector3(0.0, 1.0, 0.0), ball)
	var left: Array = before.lying()
	t.check("a game closed at once saves no piece in the air", left.all(func(row): return row[2] < 0.5),
		"highest %.2f m" % left.map(func(row): return row[2]).max())
	_run_for(before, ball, 0.6, 90)
	var wide := _widest(before.loose())
	left = before.lying()
	var spots := _spots(before)
	spots.sort()
	before.free()
	var field := _field()
	field.lay_again(left)
	t.eq("after Continue nothing is in the air", field.airborne(), 0)
	var again := _spots(field)
	again.sort()
	t.check("every piece lies where it lay", again == spots)
	t.check("and is as small as it lay", is_equal_approx(_widest(field.loose()), wide), "%.2f m, was %.2f m" % [_widest(field.loose()), wide])
	var near := Vector3(-12.0, 1.0, 0.0)
	_run_for(field, near, 0.1, 90)
	var held := field.loose().map(func(piece): return piece.at)
	_run_for(field, near, 0.7, 90)
	t.check("and lies still", field.loose().map(func(piece): return piece.at) == held)
	t.check("as bare metal", field.loose().all(func(piece): return not piece.shines))
	_pays("after Continue", field)


# Twenty machines rammed one after another at full speed, and the ball never turns round.
func _ride() -> void:
	var field := _field()
	var rate := Engine.physics_ticks_per_second
	var ball := Vector3(-10.0, 1.0, RIDE_Z)
	var step := Vector3(FULL_SPEED / rate, 0.0, 0.0)
	var next := 0
	var taken := 0
	var cogs := 0
	while ball.x < MACHINES * APART + 80.0:
		ball += step
		if next < MACHINES and ball.x >= next * APART - 1.5:
			_kill(field, Vector3(next * APART, 1.0, RIDE_Z + [0.0, 0.8, -0.8][next % 3]))
			next += 1
		taken += field.step(ball, FULL_SPEED, 1.0 / rate).size()
		for value in field.cog_values:
			cogs += int(value)
	t.check("one ride through %d machines at %d m/s picks up no less than on the trunk" % [MACHINES, int(FULL_SPEED)],
		taken + cogs >= TRUNK_PICKED, "%d of %d, the trunk gets %d" % [taken + cogs, MACHINES * (SCRAP + COGS), TRUNK_PICKED])
	field.free()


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


@warning_ignore_start("return_value_discarded")

# What the steps after four kills in one each had to lay, told by what is drawn: counting it would lay it all.
func _several_at_once() -> void:
	var field := _field()
	var ball := Vector3(-30.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	_four_beaten(field)
	var most := field.pieces_out()
	var was := most
	var steps := 0
	var tick := Engine.physics_ticks_per_second
	while was < 4 * 4 * (SCRAP + COGS) and steps < 30:
		field.step(ball, 0.0, 1.0 / tick)
		most = maxi(most, field.pieces_out() - was)
		was = field.pieces_out()
		steps += 1
	t.check("four beaten in one step lay no more than a step's share at once", most <= LAID_AT_ONCE, "%d pieces" % most)
	t.check("and all of it is out within a fifth of a second", steps * 5 <= tick, "%d steps" % steps)
	t.eq("with every unit and cog there", [field.count(), field.cog_value()], [4 * 4 * SCRAP, 4 * 4 * COGS])
	field.free()


func _four_beaten(field: Field) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 4:
		field.drop(Vector3(i * 0.5, 1.0, 0.0), SCRAP * 4, rng, true)
		field.drop_cogs(Vector3(i * 0.5, 1.0, 0.0), COGS * 4, true)


func _crate(field: Field, at: Vector3, scrap := SCRAP, cogs := COGS) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	field.drop(at, scrap, rng)
	field.drop_cogs(at, cogs)


# Steps until `pieces` are out. The most that came out at once, `was` being out before the drop, and the steps it took.
func _most_at_once(field: Field, ball: Vector3, was: int, pieces: int) -> Array[int]:
	var most := field.pieces_out() - was
	var steps := 0
	was = field.pieces_out()
	while was < pieces and steps < 60:
		field.step(ball, 0.0, 1.0 / Engine.physics_ticks_per_second)
		most = maxi(most, field.pieces_out() - was)
		was = field.pieces_out()
		steps += 1
	return [most, steps]


# Many crates broken in one step, far from the ball.
func _crates_at_once() -> void:
	var field := _field()
	var ball := Vector3(-40.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	for i in CRATES:
		_crate(field, Vector3(i * 2.0, 1.0, 0.0))
	var all := CRATES * (SCRAP + COGS)
	var came := _most_at_once(field, ball, 0, all)
	t.check("%d crates broken in one step lay no more than a step's share at once" % CRATES, came[0] <= Field.BURST_A_STEP, "%d pieces" % came[0])
	t.check("and no step is left unused", came[1] <= ceili(float(all) / Field.BURST_A_STEP), "%d steps" % came[1])
	t.eq("and every piece came out by itself", field.pieces_out(), all)
	t.eq("with every unit and cog of the crates there", [field.count(), field.cog_value()], [CRATES * SCRAP, CRATES * COGS])
	field.free()


# One crate breaks while the loot of four machines still waits: it must not bring that out, nor wait behind it.
func _crate_among_beaten() -> void:
	var beaten := 4 * 4 * (SCRAP + COGS)
	var far := Vector3(-40.0, 1.0, 0.0)
	var field := _field()
	field.step(far, 0.0, 0.0)
	_four_beaten(field)
	field.step(far, 0.0, 1.0 / Engine.physics_ticks_per_second)
	var was := field.pieces_out()
	_crate(field, Vector3(0.0, 1.0, 5.0))
	var came := _most_at_once(field, far, was, beaten + SCRAP + COGS)
	t.check("a crate among waiting loot lays no more than a step's share at once", came[0] <= Field.BURST_A_STEP, "%d pieces" % came[0])
	t.eq("with every unit and cog of both there", [field.count(), field.cog_value()], [4 * 4 * SCRAP + SCRAP, 4 * 4 * COGS + COGS])
	field.free()
	field = _field()
	var ball := Vector3(-1.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	_four_beaten(field)
	_crate(field, Vector3(0.0, 1.0, 0.0))
	# The machines' own may not be taken yet.
	t.eq("and a ball beside it has all of the crate's within a tenth of a second", _run_for(field, ball, 0.1, 60), [SCRAP, COGS])
	field.free()


# The ball is out of reach again before the last piece has come out, or as the first ones do.
func _passed_by(hz: int) -> void:
	var got := _passing(hz, Vector3(PASS_AHEAD, 1.0, PASS_ASIDE), PASS_SCRAP, PASS_COGS)
	t.check("a ball passing a large drop at %d m/s gets no less than when it was laid whole (%d Hz)" % [int(FULL_SPEED), hz],
		got >= PASS_PICKED, "%d, was %d" % [got, PASS_PICKED])
	got = _passing(hz, Vector3(EDGE_AHEAD, 1.0, EDGE_ASIDE), EDGE_SCRAP, EDGE_COGS)
	t.check("nor does one at the edge of its reach (%d Hz)" % hz, got >= EDGE_PICKED[hz], "%d, was %d" % [got, EDGE_PICKED[hz]])


# What a ball at full speed gets of a drop that falls at the origin while it is at `ball`.
func _passing(hz: int, ball: Vector3, scrap: int, cogs: int) -> int:
	var field := _field()
	var step := Vector3(FULL_SPEED / hz, 0.0, 0.0)
	field.step(ball - step, FULL_SPEED, 1.0 / hz)
	field.step(ball, FULL_SPEED, 1.0 / hz)
	_crate(field, Vector3.UP, scrap, cogs)
	var got := 0
	for i in hz * 2:
		ball += step
		got += field.step(ball, FULL_SPEED, 1.0 / hz).size()
		for value in field.cog_values:
			got += int(value)
	field.free()
	return got


# The round ends a twentieth of a second after a large drop fell beside the ball, which had all of it by then
# when it was laid whole.
func _ends_after_a_crate(hz: int) -> void:
	var field := _field()
	var ball := Vector3(-1.5, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	_crate(field, Vector3.UP, EDGE_SCRAP, EDGE_COGS)
	var paid := _run_for(field, ball, 0.05, hz)
	paid[0] += field.settle_bursts().size()
	for value in field.cog_values:
		paid[1] += int(value)
	t.eq("a round that ends just after a large drop fell pays all of it (%d Hz)" % hz, paid, [EDGE_SCRAP, EDGE_COGS])
	t.eq("and nothing of it is left to pay twice (%d Hz)" % hz, field.count() + field.cog_count(), 0)
	field.free()


# The card pulls in the moment the crate breaks, while a machine's loot beside it still waits.
func _pulled_as_it_falls() -> void:
	var field := _field()
	var ball := Vector3(-30.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	_four_beaten(field)
	_crate(field, Vector3.UP, SCRAP * 4, COGS * 4)
	var crate := 4 * (SCRAP + COGS)
	t.eq("the card pulls all of a crate that just broke", field.pull_along_segment(ball, Vector3(5.0, 1.0, 0.0), 5.0, 0.5), crate)
	t.eq("and brings out nothing of the machines beside it", field.pieces_out(), crate)
	t.eq("and nothing of either is lost", [field.count(), field.cog_value()], [(16 + 4) * SCRAP, (16 + 4) * COGS])
	field.free()


# A save right after the blow, and one a step later.
func _saved_as_it_falls() -> void:
	for steps in 2:
		var field := _field()
		var ball := Vector3(-40.0, 1.0, 0.0)
		field.step(ball, 0.0, 0.0)
		_four_beaten(field)
		for i in CRATES:
			_crate(field, Vector3(i * 2.0, 1.0, 0.0))
		for i in steps:
			field.step(ball, 0.0, 1.0 / Engine.physics_ticks_per_second)
		var held := {"scrap": 0, "cogs": 0}
		for row: Array in field.lying():
			held[row[0]] += int(row[4])
		t.eq("a save holds all that fell (%d steps after the blow)" % steps, [held["scrap"], held["cogs"]],
			[(CRATES + 16) * SCRAP, (CRATES + 16) * COGS])
		field.free()


func _cleared_as_it_falls() -> void:
	var field := _field()
	var ball := Vector3(-40.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	for i in CRATES:
		_crate(field, Vector3(i * 2.0, 1.0, 0.0))
	field.clear()
	field.step(ball, 0.0, 1.0 / Engine.physics_ticks_per_second)
	t.eq("nothing comes out of a cleared field", field.pieces_out(), 0)
	field.free()


# The round ends while most of it has not come out. The ball was beside it, so all of it is paid.
func _ends_as_it_comes_out(hz: int) -> void:
	var field := _field()
	var ball := Vector3(-1.0, 1.0, 0.0)
	field.step(ball, 0.0, 0.0)
	_four_beaten(field)
	var taken := 0
	var cogs := 0
	for i in 2:
		taken += field.step(ball, 0.0, 1.0 / hz).size()
		for value in field.cog_values:
			cogs += int(value)
	t.check("most of four machines' scrap still has to come out (%d Hz)" % hz, field.pieces_out() < 2 * 4 * (SCRAP + COGS), "%d out" % field.pieces_out())
	taken += field.settle_bursts().size()
	for value in field.cog_values:
		cogs += int(value)
	t.eq("a round that ends then still pays all of it (%d Hz)" % hz, [taken, cogs], [4 * 4 * SCRAP, 4 * 4 * COGS])
	t.eq("and nothing is left of it (%d Hz)" % hz, field.count() + field.cog_count(), 0)
	field.free()


@warning_ignore_restore("return_value_discarded")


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
	var wide := _widest(field.loose())
	var tick := Engine.physics_ticks_per_second
	var first := _run_for(field, ball, 1.0 / tick, tick)
	var caught := field.loose().filter(func(piece): return piece.caught).size()
	t.check("what jumps to the ball is marked to shine",
		field.loose().all(func(piece): return piece.shines == piece.caught))
	t.check("a piece still flying is already pulled", caught + first[0] + first[1] == SCRAP + COGS, "%d caught" % caught)
	t.check("and does not grow as it is pulled", field.loose().all(func(piece): return piece.wide <= wide + 0.001))
	var rest := _run_for(field, ball, 1.0, 90)
	t.eq("and all of them arrive", [first[0] + rest[0], first[1] + rest[1]], [SCRAP, COGS])
	field.free()
