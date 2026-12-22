extends SceneTree

const T := preload("res://tests/support/t.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Activities := preload("res://src/world/activities.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
var t := T.new("flume_swing_test")


func _initialize() -> void:
	for hz in [60, 90, 120]:
		for speed in [14.0, 20.0, 27.0]:
			_lift(hz, speed)
		_release(hz)
		_buy_time(hz)
		_entrance(hz)
		_pressure(hz)
		_clear_water(hz)
		_help(hz)
		_reverse(hz)
		_stamp(hz)
	_tracks()
	quit(t.verdict())


func _turn(s: Swing, hz: int, speed: float, seconds: float, gap := 0.0) -> void:
	for i in roundi(hz * seconds) + 1:
		var radial := Vector2.RIGHT.rotated(i * speed / (24.0 * hz))
		s.step(1.0 / hz, radial * 24.0, -radial.orthogonal() * speed, true, gap, false)


func _lift(hz: int, speed: float) -> void:
	var label := "%d Hz at %d m/s" % [hz, speed]
	var s := Swing.new()
	var duration := 24.0 * PI / (4.0 * speed)
	_turn(s, hz, speed, duration)
	t.near(label + " eighth turn buys half", s.lift, 0.5, 0.01)
	t.near(label + " heat follows the lid", s.heat, 0.275, 0.01)
	s = Swing.new()
	_turn(s, hz, speed, duration, 0.5)
	t.eq(label + " slack buys nothing", s.lift, 0.0)
	for i in hz:
		s.step(1.0 / hz, Vector2.RIGHT * 24.0, Vector2.LEFT * speed, true, 0.0, false)
	t.eq(label + " straight haul buys nothing", s.lift, 0.0)


func _release(hz: int) -> void:
	var dt := 1.0 / hz
	var s := Swing.new()
	_turn(s, hz, 20, 0.5)
	var paid := s.lift
	t.eq("early release", s.step(dt, Vector2.ZERO, Vector2.ZERO, false, 0.0, true), Swing.Beat.EARLY)
	t.near("pawl holds early", s.lift, paid)
	for release in [true, false]:
		s = Swing.new()
		_turn(s, hz, 24.0, PI / 2.0 + dt)
		t.check("hot at the first quarter", s.ready())
		var beat := s.step(dt, Vector2.ZERO, Vector2.ZERO, false, 0.0, release)
		t.eq("only a release opens", beat, Swing.Beat.OPEN if release else Swing.Beat.EARLY)
	s = Swing.new()
	s.lift = 1.0
	var vents := 0
	for i in 2 * hz:
		var beat := s.step(dt, Vector2.RIGHT * 24.0, Vector2.DOWN * 14, vents == 0, 0.0, false)
		if i + 1 == roundi(0.6 * hz):
			t.near("glow halfway %d Hz" % hz, s.heat, 0.775, 0.001)
		if beat == Swing.Beat.VENT:
			vents += 1
			t.near("vent time %d Hz" % hz, (i + 1) * dt, 1.2)
	t.eq("one vent", vents, 1)
	t.near("partial drop", s.lift, 0.65)


func _buy_time(hz: int) -> void:
	var dt := 1.0 / hz
	for degrees in [90, 180, 252]:
		var s := Swing.new()
		var seconds: float = degrees / 180.0
		for i in roundi(seconds * hz) + 1:
			var radial := Vector2.RIGHT.rotated(PI * i * dt)
			s.step(dt, radial * 8.0, -radial.orthogonal() * 27.0, true, 0.0, false)
		var beat := s.step(dt, Vector2.RIGHT, Vector2.ZERO, false, 0.0, true)
		t.eq("earned opening at %d degrees" % degrees, beat, Swing.Beat.OPEN)
		t.near("arc buys time %d Hz" % hz, s.open_seconds(), minf(8.0, degrees / 30.0), 0.03)
	var s := Swing.new()
	for phase in 3:
		s.lift = 1.0
		var at := 0.0
		for i in hz * 2:
			at += dt
			if s.step(dt, Vector2.RIGHT * 30, Vector2.ZERO, true, 0.0, false) == Swing.Beat.VENT:
				break
		t.near("shorter fuse on each break", at, 1.2 - phase * 0.30, dt + 0.0001)
		if phase < 2:
			s.advance()
		else:
			t.eq("last blast raises the handle", s.return_left, Swing.CREST)
			s.step(Swing.CREST, Vector2.RIGHT * 30, Vector2.ZERO, false, 0.0, false)
			t.near("hot pawl stays put", s.lift, 0.65)
			t.near("vent cannot push the ring past the cap", s.answer_height() + s.lift * 4.0, 9.0)
			s.catch_crest()
			s.step(Swing.CREST, Vector2.RIGHT * 30, Vector2.ZERO, false, 0.0, false)
			t.eq("handle returns with the wave", s.return_left, 0.0)


func _help(hz: int) -> void:
	var s := Swing.new()
	var offers := 0
	for i in 45 * hz:
		if s.step(1.0 / hz, Vector2.RIGHT, Vector2.ZERO, false, 0.0, false) == Swing.Beat.HELPING:
			t.near("offer after twenty seconds", (i + 1.0) / hz, 20.0, 1.01 / hz)
			offers += 1
	t.eq("one offer", offers, 1)


func _tracks() -> void:
	var s := Swing.new()
	for phase in 3:
		t.eq("floor, bank, mouth", s.minimum_radius(), [0.0, 15.0, 23.0][phase])
		for i in 3:
			s.step(0.1, Vector2.RIGHT * 28, Vector2.LEFT * 14, false, 0, false)
			var beat := s.step(0.1, Vector2.RIGHT * 4, Vector2.LEFT * 14, false, 0, false)
			t.eq("ram %d" % i, beat, Swing.Beat.RAM if i < 2 else Swing.Beat.OPEN)
			t.eq("cannot camp inside", s.step(0.1, Vector2.RIGHT * 3, Vector2.LEFT * 14, false, 0, false), Swing.Beat.NONE)
		if phase < 2:
			s.advance()
			t.eq("new track starts cold", s.lift, 0.0)
			s.step(0.1, Vector2.RIGHT * 10, Vector2.DOWN * 14, true, 0, false)
			s.step(0.1, Vector2.RIGHT.rotated(0.1) * 10, Vector2.DOWN * 14, true, 0, false)
			t.eq("lost lane cannot pull", s.lift, 0.0)
			s.step(0.1, Vector2.RIGHT, Vector2.ZERO, false, 0, true)


func _entrance(hz: int) -> void:
	var dt := 1.0 / hz
	t.check("warned corners inside ten metres", Vector2(Pressure.LENGTH, Pressure.WIDTH).length() <= 20.0)
	for speed in [25.0, 30.0, 35.0]:
		for track in [-12.0, 0.0, 12.0]:
			var p := Pressure.new()
			p.origin = Vector3(230, -14, 470)
			var forward := Vector3(26, 0, 22).normalized()
			var side := forward.cross(Vector3.UP)
			var start: Vector3 = p.origin - forward * 35.0 + side * track + Vector3.UP
			var v: Vector3 = forward * speed
			p.approach(start, v)
			var elapsed := 0.0
			for i in 3 * hz:
				if i == hz and track > 0.0:
					p.change(null)
				elapsed += dt
				p.step_strike(dt, 2 if track > 0.0 else 1, start + v * elapsed, v, false)
				if p.warning > 0.0:
					break
			t.check("wait two seconds before the first mark", elapsed >= 2.0 - 0.00001 and elapsed <= 2.0 + dt + 0.00001)
			t.check("whole first mark clear of the entry", absf((p.strike - start).dot(side)) >= 23.99)
			t.near("mark runs across the entry direction", p.heading.dot(forward), 0.0, 0.001)
			var hit := false
			for i in hz * 2:
				elapsed += dt
				hit = p.step_strike(dt, 1, start + v * elapsed, v, false) or hit
				if p.spray > 0.0:
					break
			t.check("straight arrival clears the first blast", not hit and p.spray > 0.0)


func _pressure(hz: int) -> void:
	for speed in [14.0, 20.0, 24.0, 28.0]:
		for dodge in ["straight", "jump", "brake", "turn", "from centre"]:
			var p := Pressure.new()
			var dt := 1.0 / hz
			var v := Vector3.RIGHT * float(speed)
			var at := Vector3(28.0, 1, 0) - v * Pressure.WARN
			for i in hz:
				p.step_strike(dt, 2, at, v, false)
				if p.warning > 0.0:
					break
			t.check("jet warns at least 0.9 s", p.warning >= 0.9)
			var hit := false
			var stop := p.strike + Vector3.UP
			match dodge:
				"jump": stop.y += 3.0
				"brake": stop = at
				"turn": stop.z += 9.0
				"from centre": stop += Vector3.RIGHT * 14.0 * Pressure.WARN
			for i in hz * 2:
				hit = p.step_strike(dt, 2, stop, v, false) or hit
				if p.spray > 0.0:
					break
			t.eq("%d Hz %d m/s %s" % [hz, speed, dodge], hit, dodge == "straight")
	for high in [true, false]:
		var p := Pressure.new()
		var activities := Activities.new()
		p.change(activities.pump_loop(Vector3.ZERO))
		activities.free()
		var point: Vector2 = p.surge.route.at(30.0).normalized() * (32.0 if high else 23.0)
		var beats := []
		var first_jet := INF
		var first := 0.0
		for i in hz * 6:
			p.step_strike(1.0 / hz, 3, Vector3.ZERO, Vector3.ZERO, false)
			if p.warning > 0.0:
				first_jet = minf(first_jet, float(i + 1) / hz)
			var beat := p.step_surge(1.0 / hz, Vector3(point.x, 1, point.y), Vector3.ZERO)
			if beat != Pressure.Wash.CLEAR:
				if beats.is_empty():
					first = float(i + 1) / hz
				beats.append(beat)
		t.check("wait for dry floor before marking a jet", first_jet >= 4.9 - 0.0001 and first_jet < 5.0)
		if high:
			t.eq("one lift per crest", beats, [Pressure.Wash.HIGH])
		else:
			t.near("rise then half a second to escape", first, 2.0, 1.01 / hz)
			t.eq("three burns, then a dry crossing", beats, [Pressure.Wash.LOW, Pressure.Wash.LOW, Pressure.Wash.LOW])
			t.check("floor dries between pulses", not p.flooded())


func _clear_water(hz: int) -> void:
	var p := Pressure.new()
	var activities := Activities.new()
	p.change(activities.pump_loop(Vector3.ZERO))
	activities.free()
	var burns := []
	# Get wet for 0.3 s, clear the surface for 0.4 s, then land again.
	for tick in roundi(2.8 * hz):
		var seconds := float(tick) / hz
		var height := Pressure.WATER_TOP + (1.01 if seconds >= 1.8 and seconds < 2.2 else 0.99)
		var beat := p.step_surge(1.0 / hz, Vector3(20, height, 0), Vector3.ZERO)
		if beat == Pressure.Wash.LOW:
			burns.append(seconds)
	t.eq("%d Hz shallow hop resets contact" % hz, burns.size(), 1)
	if not burns.is_empty():
		t.near("%d Hz burn follows landing" % hz, burns[0], 2.7, 1.01 / hz)

	var quiet := 0
	for tick in 12 * hz:
		p.step_surge(1.0 / hz, Vector3.UP, Vector3.ZERO)
		if p.surge.elapsed == 0.0:
			break
		if p.surge.front > p.surge.route.total and not p.flooded():
			quiet += 1
	t.near("%d Hz rest after crest" % hz, float(quiet) / hz, Pressure.DRY, 1.01 / hz)
	t.eq("next rise starts", p.surge.elapsed, 0.0)


func _reverse(hz: int) -> void:
	var s := Swing.new()
	var dt := 1.0 / hz
	_turn(s, hz, 24.0, 1.7)
	s.step(dt, Vector2.ZERO, Vector2.ZERO, false, 0.0, true)
	s.advance()
	t.eq("arrows reverse the first spin", s.turn, -1.0)
	_turn(s, hz, 24.0, 1.4)
	t.near("handle lifted during reversal", s.answer_height(), 9.0, 0.03)
	_turn(s, hz, 24.0, 1.8)
	t.eq("old direction no longer winds", s.lift, 0.0)
	s.step(dt, Vector2.ZERO, Vector2.ZERO, false, 0.0, false)
	for i in hz:
		var ray := Vector2.RIGHT.rotated(-i * dt)
		s.step(dt, ray * 24.0, ray.orthogonal() * 24.0, true, 0.0, false)
	t.near("opposite arc winds the bell", s.lift, 2.0 / PI, 0.02)
	s.advance()
	t.eq("either way on the last crest", s.turn, 0.0)
	t.eq("crest before the final hook", s.return_left, Pressure.RISE + Pressure.FLOOD)
	_turn(s, hz, 24.0, 4.4)
	t.eq("first boil keeps the handle up", s.lift, 0.0)
	_turn(s, hz, 24.0, 0.7)
	t.eq("a missed wave keeps the handle up", s.lift, 0.0)
	t.near("handle stays at its peak", s.answer_height(), 9.0, 0.03)
	s.catch_crest()
	_turn(s, hz, 24.0, 2.9)
	t.check("crest brings back the handle", s.lift > 0.25)


func _stamp(hz: int) -> void:
	var dt := 1.0 / hz
	for dodge in [false, true]:
		var p := Pressure.new()
		var v := Vector3.RIGHT * 18.0
		var at := Vector3(-8.0, 1.0, 11.0)
		p.approach(at, v)
		for i in 6 * hz:
			p.step_strike(dt, 1, at, v, false)
			if p.warning > 0.0 and p.stamp:
				break
		t.check("a round warning follows the jet", p.stamp and p.warning >= 1.0)
		var predicted := at + v * Pressure.WARN
		t.near("stamp leads the rider", p.strike.distance_to(predicted - Vector3.UP), 0.0)
		var hit := false
		for i in 2 * hz:
			var path := predicted + Vector3.BACK * (9.0 if dodge else 0.0)
			hit = p.step_strike(dt, 1, path, v, false) or hit
			if p.spray > 0.0:
				break
		t.eq("turn out of the marked circle", hit, not dodge)
