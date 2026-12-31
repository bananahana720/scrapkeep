extends SceneTree

# PLANT --plant-marks-on-the-swing -> [no mark begins on the swing, nor right after it]
const T := preload("res://tests/support/t.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Activities := preload("res://src/world/activities.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
var t := T.new("flume_swing_test")


func _initialize() -> void:
	for hz in [60, 90, 120]:
		for speed in [14.0, 20.0, 27.0]:
			_lift(hz, speed)
		_release(hz)
		_buy_time(hz)
		_entrance(hz)
		_rest(hz)
		_beat_of_marks(hz)
		_swing_without_marks(hz)
		_pressure(hz)
		_clear_water(hz)
		_help(hz)
		_reverse(hz)
		_late_brake(hz)
		_ahead(hz)
		_let_go(hz)
	_tracks()
	_booms()
	quit(t.verdict())


func _turn(s: Swing, hz: int, speed: float, seconds: float, gap := 0.0) -> void:
	for i in roundi(hz * seconds) + 1:
		var radial := Vector2.RIGHT.rotated(i * speed / (24.0 * hz))
		s.step(1.0 / hz, radial * 24.0, -radial.orthogonal() * speed, true, gap, false)


func _lift(hz: int, speed: float) -> void:
	var label := "%d Hz at %d m/s" % [hz, speed]
	var s: Swing
	for round_no: int in [1, 2]:
		s = Swing.new()
		s.phase = round_no
		_turn(s, hz, speed, 24.0 * s.needed() * 0.5 / speed)
		t.near(label + " half of round %d's way buys half" % round_no, s.lift, 0.5, 0.01)
		t.near(label + " heat follows the lid", s.heat, 0.275, 0.01)
	var duration := 24.0 * PI / (4.0 * speed)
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
		_turn(s, hz, 24.0, s.needed() - 0.1)
		t.check("not before the whole way", not s.ready())
		s = Swing.new()
		_turn(s, hz, 24.0, s.needed() + dt)
		t.check("hot after it", s.ready())
		var beat := s.step(dt, Vector2.ZERO, Vector2.ZERO, false, 0.0, release)
		t.eq("only a release opens", beat, Swing.Beat.OPEN if release else Swing.Beat.EARLY)
	s = Swing.new()
	s.lift = 1.0
	var vents := 0
	for i in 2 * hz:
		var beat := s.step(dt, Vector2.RIGHT * 24.0, Vector2.DOWN * 14, vents == 0, 0.0, false)
		if i + 1 == roundi(0.25 * hz):
			t.near("glow halfway to the last strand %d Hz" % hz, s.heat, 0.70, 0.01)
		if beat == Swing.Beat.VENT:
			vents += 1
			t.near("vent time %d Hz" % hz, (i + 1) * dt, 1.2)
	t.eq("one vent", vents, 1)
	t.near("partial drop", s.lift, 0.65)
	for phase in [1, 2, 3]:
		s = Swing.new()
		s.phase = phase
		s.lift = 1.0
		var last := 0.0
		var alone := 0
		var torn := 0.0
		for i in 2 * hz:
			if s.step(dt, Vector2.RIGHT * 24.0, Vector2.DOWN * 14, true, 0.0, false) == Swing.Beat.VENT:
				break
			t.check("the line only gets hotter", s.heat >= last and s.heat <= 1.0)
			last = s.heat
			alone += int(last >= 0.85)
			t.check("the warning runs with the last strand", s.parting() >= torn and (s.parting() > 0.005) == (last > 0.85075))
			torn = s.parting()
		t.near("the last strand holds 0.7 s in piece %d at %d Hz" % [phase, hz], alone * dt, 0.7, 1.6 * dt)
		t.check("it parts at full heat", last > 0.98)
		t.near("the warning has run through when it parts", torn, 1.0, 1.6 * dt / 0.7)
		t.eq("no warning once it has parted", s.parting(), 0.0)


func _buy_time(hz: int) -> void:
	var dt := 1.0 / hz
	for more: float in [0.0, 90.0, 162.0]:
		var s := Swing.new()
		var degrees := rad_to_deg(s.needed()) + more
		var seconds := degrees / 180.0
		for i in roundi(seconds * hz) + 1:
			var radial := Vector2.RIGHT.rotated(PI * i * dt)
			s.step(dt, radial * 8.0, -radial.orthogonal() * 27.0, true, 0.0, false)
		var beat := s.step(dt, Vector2.RIGHT, Vector2.ZERO, false, 0.0, true)
		t.eq("earned opening at %d degrees" % degrees, beat, Swing.Beat.OPEN)
		t.near("arc buys time %d Hz" % hz, s.open_seconds(), minf(5.0, 3.0 + more / rad_to_deg(Swing.TURN) * 3.0), 0.03)
	var s := Swing.new()
	for phase in 3:
		s.lift = 1.0
		var at := 0.0
		for i in hz * 2:
			at += dt
			if s.step(dt, Vector2.RIGHT * 30, Vector2.ZERO, true, 0.0, false) == Swing.Beat.VENT:
				break
		t.near("the fuse of round %d" % (phase + 1), at, [1.2, 0.9, 1.2][phase], dt + 0.0001)
		if phase < 2:
			s.advance()
		else:
			t.eq("last blast raises the handle", s.return_left, Swing.CREST)
			s.step(Swing.CREST, Vector2.RIGHT * 30, Vector2.ZERO, false, 0.0, false)
			t.near("hot pawl stays put", s.lift, 0.65)
			t.near("the blast throws the ring all the way up", s.answer_height(), 9.0)
			s.catch_crest()
			s.step(Swing.CREST, Vector2.RIGHT * 30, Vector2.ZERO, false, 0.0, false)
			t.eq("handle returns with the wave", s.return_left, 0.0)


func _help(hz: int) -> void:
	var s := Swing.new()
	var offers := 0
	for i in 45 * hz:
		var before := s.unproven()
		if s.step(1.0 / hz, Vector2.RIGHT, Vector2.ZERO, false, 0.0, false) == Swing.Beat.HELPING:
			t.near("offer after twenty seconds", (i + 1.0) / hz, 20.0, 1.01 / hz)
			t.check("until then nobody has caught the wheel, after it that no longer counts", before and not s.unproven())
			offers += 1
	t.eq("one offer", offers, 1)
	s = Swing.new()
	for round_no: int in [1, 2]:
		t.check("round %d starts without a catch" % round_no, s.phase == round_no and s.unproven())
		s.step(1.0 / hz, Vector2(20, 0), Vector2(0, 16), true, 0.0, false)
		t.check("the first one counts", not s.unproven())
		s.step(1.0 / hz, Vector2(20, 0), Vector2(0, 16), false, 9.0, true)
		t.check("and still does once the line is gone", not s.unproven())
		s.advance()
	t.check("the last round asks for none", s.phase == 3 and not s.unproven())


func _tracks() -> void:
	var s := Swing.new()
	for phase in 3:
		for i in 5:
			var beat := s.step(0.1, Vector2.RIGHT * 24, Vector2.LEFT * 14, false, 0, false, false, true)
			t.eq("ram %d" % i, beat, Swing.Beat.RAM if i < 4 else Swing.Beat.OPEN)
			t.eq("one blow, one notch", s.step(0.1, Vector2.RIGHT * 23, Vector2.LEFT * 14, false, 0, false), Swing.Beat.NONE)
		if phase < 2:
			s.advance()
			t.eq("new track starts cold", s.lift, 0.0)
			s.step(0.1, Vector2.RIGHT * 10, Vector2.DOWN * 14, true, 0, false)
			s.step(0.1, Vector2.RIGHT.rotated(0.1) * 10, Vector2.DOWN * 14, true, 0, false)
			t.eq("while the wheel swings away nothing winds", s.lift, 0.0)
			s.step(0.1, Vector2.RIGHT, Vector2.ZERO, false, 0, true)
			# However near the ball is when the line goes on, a tight line winds.
			var near := Swing.new()
			near.phase = s.phase
			for step in 3:
				near.step(0.1, Vector2.RIGHT.rotated(0.1 * step) * 10, Vector2.DOWN.rotated(0.1 * step) * 14, true, 0, false)
			t.check("piece %d winds from ten metres too" % s.phase, near.lift > 0.0, "%.2f" % near.lift)


func _entrance(hz: int) -> void:
	var dt := 1.0 / hz
	for speed in [25.0, 30.0, 35.0]:
		for track in [-12.0, 0.0, 12.0]:
			var p := Pressure.new()
			p.origin = Vector3(230, -14, 480)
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
			# A piece lost one second in starts its own rest.
			var wait := 1.0 + Pressure.REST if track > 0.0 else 2.0
			t.check("the first mark waits out the entry and the rest", absf(elapsed - wait) <= dt * 2.0 + 0.00001, "%.2f s" % elapsed)
			t.check("whole first mark clear of the entry", absf((p.strike - start).dot(side)) >= 23.99)
			var hit := false
			for i in hz * 2:
				elapsed += dt
				hit = p.step_strike(dt, 1, start + v * elapsed, v, false) or hit
				if p.spray > 0.0:
					break
			t.check("straight arrival clears the first blast", not hit and p.spray > 0.0)


# The next mark waits until the player has seen the piece fall, also when one was on the floor just then.
func _rest(hz: int) -> void:
	for before in [0.2, 0.9, 2.0]:
		var p := Pressure.new()
		for i in roundi(before * hz):
			p.step_strike(1.0 / hz, 1, Vector3.RIGHT * 20.0, Vector3.ZERO, false)
		p.change(null)
		t.check("a lost piece clears the floor", p.warning == 0.0 and p.spray == 0.0)
		var quiet := 0.0
		while p.warning == 0.0 and quiet < 4.0:
			t.check("nothing hits during the rest", not p.step_strike(1.0 / hz, 2, Vector3.RIGHT * 20.0, Vector3.ZERO, false))
			quiet += 1.0 / hz
		t.near("%d Hz rest after a piece lost at %.1f s" % [hz, before], quiet, Pressure.REST, 2.01 / hz)


# Marks come in one steady beat, in the second round in threes with a quiet behind (flume_threes_test has those). While the ball is out of sight none is laid, one already on the floor goes on, and the
# next is there with its full warning as soon as the ball is seen again.
func _beat_of_marks(hz: int) -> void:
	var dt := 1.0 / hz
	var aside := Vector3.RIGHT * 20.0
	for phase in [1, 2, 3]:
		for on_line: bool in [true, false]:
			var every := Pressure.ROLLS_EVERY if phase == 1 and not on_line else Pressure.EVERY
			var p := Pressure.new()
			var laid: Array[float] = []
			for i in roundi(hz * (every * 2.0 + 2.0)):
				var before := p.warning
				p.step_strike(dt, phase, aside, Vector3.ZERO, on_line)
				if before == 0.0 and p.warning > 0.0:
					laid.append(i * dt)
			var case := "%d Hz piece %d %s" % [hz, phase, "on the line" if on_line else "rolling"]
			t.check(case + ": lays marks", laid.size() >= 3)
			if phase == 2:
				t.near(case + ": two marks right after each other", laid[1] - laid[0], Pressure.WARN, 3.01 * dt)
				continue
			for n in laid.size() - 1:
				t.near(case + ": mark to mark", laid[n + 1] - laid[n], every, 2.01 * dt)
	var p := Pressure.new()
	for i in hz * 4:
		p.step_strike(dt, 2, aside, Vector3.ZERO, false, false)
		t.check("no mark while the ball is hidden", p.warning == 0.0)
	p.step_strike(dt, 2, aside, Vector3.ZERO, false, true)
	t.near("the next mark warns in full", p.warning, Pressure.WARN, 0.0001)
	var burst := false
	for i in ceili(Pressure.WARN * hz) + 1:
		p.step_strike(dt, 2, aside, Vector3.ZERO, false, false)
		burst = burst or p.spray > 0.0
	t.check("a mark already laid goes on", burst)


# When the next mark begins for a ball that circles at `speed` from the start and is off the line after `off` seconds.
# A mark is due 0.4 s in. The lid is up from `up` seconds on.
func _next_mark(hz: int, phase: int, speed: float, off: float, first := 0.0, up := INF) -> float:
	var dt := 1.0 / hz
	var p := Pressure.new()
	for i in roundi(first * hz):
		p.step_strike(dt, phase, Vector3.RIGHT * 14.0, Vector3.ZERO, false)
	var laid := p.warning > 0.0
	for i in hz * 12:
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * dt * speed / 14.0)
		var on_line := i * dt < off
		var circling := on_line and not OS.get_cmdline_user_args().has("--plant-marks-on-the-swing")
		var before := p.warning
		p.step_strike(dt, phase, out * 14.0, Vector3.UP.cross(out) * speed, on_line, true, circling, circling and i * dt >= up)
		if laid and p.spray > 0.0:
			return i * dt
		if not laid and before == 0.0 and p.warning > 0.0:
			t.near("%d Hz: the mark that waited warns in full" % hz, p.warning, Pressure.WARN, 0.0001)
			return i * dt
	return INF


# Going round on the line and letting go is one thing to do at a time: no mark begins until it is over. But the line is no
# shelter, and a mark that is already there runs on.
func _swing_without_marks(hz: int) -> void:
	for phase in [1, 2, 3]:
		# All of these are over before the ball has gone round once.
		for off: float in [1.0, 2.5, 3.5]:
			var began := _next_mark(hz, phase, 21.0, off)
			t.check("no mark begins on the swing, nor right after it", began >= off + Pressure.OFF_LINE - 1.01 / hz, "%d Hz, round %d: let go after %.1f s, mark after %.2f s" % [hz, phase, off, began])
			t.check("then it comes at once", began <= off + Pressure.OFF_LINE + 2.01 / hz, "%d Hz, round %d: let go after %.1f s, mark after %.2f s" % [hz, phase, off, began])
		t.near("%d Hz, round %d: who stays on the line has it after one circle" % [hz, phase], _next_mark(hz, phase, 21.0, INF), 0.4 + TAU * 14.0 / 21.0, 2.01 / hz)
		t.near("%d Hz, round %d: who just hangs there has it too" % [hz, phase], _next_mark(hz, phase, 1.0, INF), 0.4 + Pressure.LONGEST, 2.01 / hz)
		# The circle is full after 4.6 s, with the lid up and the throw still to come.
		t.near("%d Hz, round %d: with the lid up it waits for the throw" % [hz, phase], _next_mark(hz, phase, 21.0, 5.0, 0.0, 4.3), 5.0 + Pressure.OFF_LINE, 2.01 / hz)
		t.near("%d Hz, round %d: a mark from before the catch runs on" % [hz, phase], _next_mark(hz, phase, 21.0, INF, 0.8), Pressure.WARN - 0.4, 2.01 / hz)


func _pressure(hz: int) -> void:
	for speed in [14.0, 20.0, 24.0, 28.0]:
		for dodge in ["straight", "jump", "brake", "turn", "from centre"]:
			var p := Pressure.new()
			var dt := 1.0 / hz
			var v := Vector3.RIGHT * float(speed)
			var at := Vector3(24.0, 1, 0) - v * Pressure.WARN
			for i in hz:
				p.step_strike(dt, 2, at, v, false)
				if p.warning > 0.0:
					break
			t.check("the mark warns at least 0.9 s", p.warning >= 0.9)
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
		var point: Vector2 = p.surge.route.at(30.0).normalized() * (36.0 if high else 23.0)
		var beats := []
		var first_mark := INF
		var first := 0.0
		for i in roundi((Pressure.RISE + 4.5) * hz):
			p.step_strike(1.0 / hz, 3, Vector3.ZERO, Vector3.ZERO, false)
			if p.warning > 0.0:
				first_mark = minf(first_mark, float(i + 1) / hz)
			var beat := p.step_surge(1.0 / hz, Vector3(point.x, 2.7 if high else 1.0, point.y), Vector3.ZERO)
			if beat != Pressure.Wash.CLEAR:
				if beats.is_empty():
					first = float(i + 1) / hz
				beats.append(beat)
		t.check("wait for dry floor before the next mark", first_mark >= Pressure.RISE + Pressure.FLOOD + 0.4 - 0.0001 and first_mark < Pressure.RISE + Pressure.FLOOD + 0.5)
		if high:
			t.eq("one lift per crest", beats, [Pressure.Wash.HIGH])
		else:
			t.near("rise then half a second to escape", first, Pressure.RISE + 0.5, 1.01 / hz)
			t.eq("one burn, then a dry crossing", beats, [Pressure.Wash.LOW])
			t.check("floor dries between pulses", not p.flooded())


func _clear_water(hz: int) -> void:
	var p := Pressure.new()
	var activities := Activities.new()
	p.change(activities.pump_loop(Vector3.ZERO))
	activities.free()
	var burns := []
	# Get wet for 0.3 s, clear the surface for 0.4 s, then land again.
	for tick in roundi((Pressure.RISE + 1.3) * hz):
		var seconds := float(tick) / hz
		var height := Pressure.WATER_TOP + (1.01 if seconds >= Pressure.RISE + 0.3 and seconds < Pressure.RISE + 0.7 else 0.99)
		var beat := p.step_surge(1.0 / hz, Vector3(20, height, 0), Vector3.ZERO)
		if beat == Pressure.Wash.LOW:
			burns.append(seconds)
	t.eq("%d Hz shallow hop resets contact" % hz, burns.size(), 1)
	if not burns.is_empty():
		t.near("%d Hz burn follows landing" % hz, burns[0], Pressure.RISE + 1.2, 1.01 / hz)

	# The water lies against the bank. Outside it, where the way out is as low as the floor, nobody burns.
	for place: Vector2 in [Vector2(31.0, 1.0), Vector2(33.0, 0.0), Vector2(-33.0, 1.0), Vector2(-37.0, 0.0)]:
		var shore := Pressure.new()
		var again := Activities.new()
		shore.change(again.pump_loop(Vector3.ZERO))
		again.free()
		var burnt := 0
		for tick in roundi((Pressure.RISE + 1.7) * hz):
			if shore.step_surge(1.0 / hz, Vector3(place.x, 1.0, 0), Vector3.ZERO) == Pressure.Wash.LOW:
				burnt += 1
		t.eq("%d Hz burns %.0f m from the middle" % [hz, place.x], burnt, int(place.y))

	var quiet := 0
	for tick in 14 * hz:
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
	t.near("opposite arc winds the bell", s.lift, 1.0 / Swing.TURN, 0.02)
	s.advance()
	t.eq("either way on the last crest", s.turn, 0.0)
	t.eq("crest before the final hook", s.return_left, Swing.CREST)
	var _ok := t.near("a wave that is ridden brings it down as the water goes", Pressure.RISE + Swing.CREST * 0.5, Pressure.RISE + Pressure.FLOOD, 0.1)
	_turn(s, hz, 24.0, 2.4)
	t.near("without a wave the handle waits at its peak", s.answer_height(), 9.0, 0.03)
	_turn(s, hz, 24.0, Swing.LONGEST_UP - 2.4 - 0.05)
	t.eq("until it is down nothing winds", s.lift, 0.0)
	_turn(s, hz, 24.0, 0.05 + 2.0 / hz)
	t.eq("a missed wave keeps it up no longer than that", s.return_left, 0.0)
	_turn(s, hz, 24.0, 1.4)
	t.check("then it winds", s.lift > 0.25)
	s = Swing.new()
	s.advance()
	s.advance()
	s.catch_crest()
	_turn(s, hz, 24.0, Swing.CREST + 2.0 / hz)
	t.eq("a wave brings it down sooner", s.return_left, 0.0)


# A brake pulled 0.45 s after the mark appears stops the ball short of the ring. The pull is what a braking ball loses
# on the drum's floor in the game.
func _late_brake(hz: int) -> void:
	var dt := 1.0 / hz
	for speed in [10.0, 14.0, 20.0, 24.0, 28.0]:
		var p := Pressure.new()
		var x := -20.0
		var v := float(speed)
		var warned := 0.0
		var hit := false
		for i in hz * 3:
			hit = p.step_strike(dt, 2, Vector3(x, 1, 0), Vector3.RIGHT * v, false) or hit
			if p.spray > 0.0:
				break
			if p.warning > 0.0:
				warned += dt
			if warned > 0.45:
				v = maxf(0.0, v - 21.6 * dt)
			x += v * dt
		t.check("%d Hz, %d m/s: a late brake stops short of the ring" % [hz, speed], p.spray > 0.0 and not hit)


# From the second piece on a mark lies where the ball will be if the player changes nothing: rolling
# straight on or hanging on the line, anywhere on the floor. Any answer at all gets out of it.
func _ahead(hz: int) -> void:
	var dt := 1.0 / hz
	for speed in [14.0, 20.0, 27.0, 30.0]:
		for radius in [12.0, 16.0, 24.0, 30.0, 37.0]:
			for swinging in [true, false]:
				var p := Pressure.new()
				var turn: float = speed / radius if swinging else 0.0
				var from := Vector3(radius, 1.0, 0.0)
				var motion := Vector3(0.0, 0.0, -speed)
				if not swinging:
					from = Vector3(radius * 0.5, 1.0, speed * (Pressure.WARN - 0.7))
				var laid := INF
				var hit := false
				for i in 3 * hz:
					var t_now := i * dt
					var at := from.rotated(Vector3.UP, turn * t_now) if swinging else from + motion * t_now
					var v := motion.rotated(Vector3.UP, turn * t_now)
					hit = p.step_strike(dt, 2, at, v, swinging) or hit
					if p.warning > 0.0 and laid == INF:
						laid = t_now
						t.check("the mark ends at the wall", Vector2(p.strike.x, p.strike.z).length() + Pressure.RADIUS <= 40.001)
					if p.spray > 0.0:
						break
				var how := "on the line %d m out" % radius if swinging else "rolling, %d m" % radius
				t.check("%d Hz, %d m/s, %s: who changes nothing is hit" % [hz, speed, how], hit)
	_ahead_where_it_bends(hz)


# The line draws the ball in while it goes round, and on the bank a rolling ball bends. Both change nothing, and both are hit.
func _ahead_where_it_bends(hz: int) -> void:
	var dt := 1.0 / hz
	for drawn: bool in [true, false]:
		for side: float in [1.0, -1.0]:
			var p := Pressure.new()
			var at := Vector3(27.0, 1.0, 0.0)
			var v := Vector3(-17.0, 0.0, -13.0 * side) if drawn else Vector3(-6.0, 0.0, -17.0 * side)
			var spin := 27.0 * 13.0 * side
			var hit := false
			for i in 3 * hz:
				if drawn:
					var out := Vector3(at.x, 0.0, at.z)
					var closing := 17.0 if out.length() > 12.0 else 0.0
					v = out.normalized() * -closing + Vector3.UP.cross(out.normalized()) * spin / out.length()
				else:
					v = v.rotated(Vector3.UP, 0.7 * side * dt)
				hit = p.step_strike(dt, 2, at, v, drawn) or hit
				if p.spray > 0.0:
					break
				at += v * dt
			t.check("%d Hz, %s, way %+.0f: who changes nothing is hit" % [hz, "drawn in by the line" if drawn else "bending on the bank", side], hit)
	# The first ride on the line teaches: its mark lies where the ball is, and going on is enough. A ball that only rolls
	# about in the first round has the mark on its way.
	for on_line: bool in [true, false]:
		var first := Pressure.new()
		for i in hz:
			first.step_strike(dt, 1, Vector3(10, 1, 0), Vector3.BACK * 20.0, on_line)
		var ahead_by := first.strike.z
		t.near("round one, %s: how far ahead the mark lies" % ("on the line" if on_line else "rolling"), ahead_by, 0.0 if on_line else 20.0 * Pressure.WARN, 0.01)


# The whole swing with the line's own pull, from every way in. The horn is passed while the cap is open: for at least half
# a second letting go carries the ball straight into the mouth, and just after the cap opens it is still too early.
func _let_go(hz: int) -> void:
	var dt := 1.0 / hz
	for speed in [16.0, 22.0, 30.0]:
		# Ten metres is as near as a ball can pass: the pump's foot ends at 7.8 m.
		for track in [-22.0, -14.0, 10.0, 18.0]:
			var label := "%d Hz, %d m/s, %d m beside the pump" % [hz, speed, track]
			var s := Swing.new()
			var booms := Booms.new()
			booms.yaw = Booms.yaw_of(Vector3(-26, 0, track)) + PI
			var at := Vector3(-26.0, 1.0, track)
			var v := Vector3.RIGHT * float(speed)
			var handle := Booms.yaw_of(at)
			var rope := INF
			var turning := false
			var opened := 0
			var best := INF
			var good := 0
			var wait := 0
			var runs := 0
			var since := INF
			var fastest := 0.0
			var frame := 0.0
			var vented := false
			for i in 10 * hz:
				handle = rotate_toward(handle, Booms.yaw_of(at), 4.0 * dt)
				var grip := Vector3.RIGHT.rotated(Vector3.UP, handle) * 9.2 + Vector3.UP * 5.0
				var dir := (grip - at).normalized()
				var dist := at.distance_to(grip)
				rope = maxf(6.0, minf(rope, dist))
				var flat := Vector3(dir.x, 0.0, dir.z)
				if dist > 6.0:
					# The reel stops at its shortest line. In the game the ball then goes round without a tremor.
					v += flat * clampf(minf(16.0, (dist - 6.0) / dt) - v.dot(dir), 0.0, 45.0 * dt)
				v -= flat * maxf(0.0, v.dot(dir) - sqrt(90.0 * maxf(0.0, dist - 6.0)))
				if dist > rope:
					v += flat * (maxf(0.0, -v.dot(dir)) + (dist - rope) * 12.0)
				var spin := Vector2(at.x, at.z).normalized().cross(Vector2(v.x, v.z))
				if s.taut and not turning:
					turning = true
					booms.engage(at, v)
				if turning:
					var old := booms.yaw
					booms.turn(dt, at, v, s.lift)
					frame = absf(angle_difference(old, booms.yaw)) / dt
					fastest = maxf(fastest, frame)
				var beat := s.step(dt, Vector2(at.x, at.z), Vector2(v.x, v.z), true, rope - dist, false, turning and booms.in_place())
				if beat == Swing.Beat.VENT:
					vented = true
					break
				if s.ready():
					opened += 1
					var to := booms.mouth() - at
					to.y = 0.0
					var way := v.normalized()
					var miss := (to - way * to.dot(way)).length()
					best = minf(best, miss)
					var goes_in := miss <= Booms.MOUTH * 0.9 and to.dot(way) > 0.0
					good += int(goes_in)
					wait += int(good == 0)
					# A break shorter than a player can see is none.
					runs += int(goes_in and since >= 0.05)
					since = 0.0 if goes_in else since + dt
					t.check(label + ": the frame turns slower than the ball", frame <= 0.8 * v.length() / Vector2(at.x, at.z).length() + 0.02 or opened <= 1)
				at += v * dt
			t.check(label + ": the cap opens and the line gives way in the end", vented, "%d ticks open" % opened)
			var _two := t.near(label + ": the window is the whole fuse", opened * dt, s.fuse_seconds(), 2.1 * dt)
			print("  %s: too early for %.2f s, right for %.2f s, best %.1f m off, frame up to %.1f rad/s" % [label, wait * dt, good * dt, best, fastest])
			t.check(label + ": at the right moment it flies into the middle", best <= 1.0, "%.1f m" % best)
			t.check(label + ": the moment is half a second long", good * dt >= 0.5, "%.2f s" % (good * dt))
			t.eq(label + ": the horn comes once", runs, 1)
			t.check(label + ": letting go at once is too early", wait * dt >= 0.05, "%.2f s" % (wait * dt))


func _booms() -> void:
	var booms := Booms.new()
	booms.yaw = PI
	var ball := Vector3(13, 1, 0).rotated(Vector3.UP, 0.5)
	var left := Vector3.FORWARD.rotated(Vector3.UP, 0.5) * 20.0
	booms.engage(ball, left)
	t.eq("rising yaw is the positive way round", booms.side, 1.0)
	var first := booms.live
	booms.engage(ball, -left)
	t.check("each way round has its own horn", booms.live != first)
	booms.lose()
	t.eq("a torn horn is gone", booms.standing.count(true), 2)
	booms.engage(ball, left)
	t.eq("the other side still has its horn", booms.live, first)
	booms.lose()
	booms.engage(ball, -left)
	t.check("the last horn serves both ways", booms.standing[booms.live])
	for i in 120:
		booms.turn(1.0 / 60.0, ball, -left, 0.99)
	t.check("and gets into place", booms.in_place())
	booms = Booms.new()
	for i in Booms.COUNT:
		var cap := booms.horn_point(i)
		cap.y = 1.0
		t.eq("a fast ball strikes cap %d" % i, booms.struck(cap, Vector3.RIGHT * 14.0, 12.0), i)
		t.eq("a slow one does not", booms.struck(cap, Vector3.RIGHT * 8.0, 12.0), -1)
	t.eq("nothing to strike in the middle", booms.struck(Vector3.UP, Vector3.RIGHT * 20.0, 12.0), -1)
