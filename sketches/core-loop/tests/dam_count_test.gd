extends SceneTree

const Count := preload("res://src/combat/dam_count.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_count_test")


func _initialize() -> void:
	for hz in [60, 90, 120]:
		_cycle(hz)
		_stuck(hz)
		_asked(hz)
		_keeps_its_word(hz)
		_gift(hz)
		_calls_home(hz)
		_one_gate_a_count(hz)
		for speed in [16.01, 24.0, 35.0]:
			for lane in [-1, 0, 1]:
				_rise(hz, lane, speed)
				_arrival(hz, lane, speed)
	_washed()
	_takes()
	quit(t.verdict())


# The water asks where a ball wants to go, never how fast it is.
func _takes() -> void:
	var gates := Vector3.BACK
	for speed: float in [0.0, 1.0, 2.0, 5.0, 9.9, 10.1, 35.0]:
		var at := "at %.1f m/s: " % speed
		t.check(at + "steered at the gate it is lifted", Count.takes(gates * speed, gates))
		t.check(at + "rolling there with no key held too, one that lies still is not", Count.takes(gates * speed, Vector3.ZERO) == (speed >= Count.LIES))
		for off in [90, 135, 180, 225, 270]:
			var way := gates.rotated(Vector3.UP, deg_to_rad(off))
			t.check(at + "steered %d degrees off it is let go" % off, not Count.takes(gates * speed, way))
			t.check(at + "rolling %d degrees off it is let go" % off, speed < Count.LIES or not Count.takes(way * speed, gates))


# How each opening went: its gate and how long the water stood.
func _openings(c, hz: int, seconds: float, across: float) -> Array:
	var out := []
	var was := false
	for i in int(seconds * hz):
		c.advance(1.0 / hz, across)
		if c.live() and not was:
			out.append([c.lane, 0.0])
		was = c.live()
		if was:
			out[-1][1] += 1.0 / hz
	return out


# Until the water has carried the ball once, every water comes through all gates and stands long.
func _gift(hz: int) -> void:
	for across: float in [-60.0, -22.0, 0.0, 22.0, 60.0]:
		var at := "%d Hz, from %.0f m: " % [hz, across]
		var c := Count.new(true)
		var gates := []
		var stood := []
		for i in 2:
			gates.append(c.jammed)
			stood.append_array(_openings(c, hz, Count.COUNT + Count.GIFT_OPEN + 0.5, across))
			_openings(c, hz, Count.RESET - 0.5, across)
		t.check(at + "all three gates open and stand for eight seconds", gates == [true, true] and stood.size() == 2 and stood.all(func(one): return absf(one[1] - Count.GIFT_OPEN) < 0.05), str([gates, stood]))
		c.carries()
		_openings(c, hz, Count.COUNT + Count.GIFT_OPEN + Count.RESET, across)
		var open := _openings(c, hz, 40.0, across)
		t.check(at + "once it has carried, one gate opens, before the ball", not c.jammed and open.size() > 2 and open.all(func(one): return one[0] == signi(int(across)) and one[1] < Count.HELP_OPEN + 0.05), str(open))
	var won := Count.new(true)
	_openings(won, hz, 4.0, 0.0)
	won.lose_chunk()
	t.eq("%d Hz: and not after the first piece" % hz, won.duration, Count.STAYS)


# Until the first piece is off the water comes to the ball. Then the gates take turns, but for a ball beside the yard.
func _calls_home(hz: int) -> void:
	for phase in [1, 2]:
		for across: float in [-60.0, -30.0, 30.0, 60.0]:
			var c := Count.new()
			if phase == 2:
				c.lose_chunk()
			# Before a ball that lands no blow all openings come to it, so only the first are looked at.
			var lanes := _openings(c, hz, 40.0, across).map(func(one): return one[0])
			var there := signi(int(across))
			var at := "%d Hz, piece %d, from %.0f m: " % [hz, phase, across]
			if phase == 1 or absf(across) > Count.AWAY_M:
				t.check(at + "every water comes to the ball", lanes.size() >= 3 and lanes.all(func(lane): return lane == there), str(lanes))
			else:
				t.check(at + "the gates take turns", lanes.size() >= 2 and lanes[0] == -lanes[1], str(lanes))


# However the ball swings about, a gate whose lamps count is the gate that opens.
func _one_gate_a_count(hz: int) -> void:
	for phase in [1, 2]:
		var c := Count.new(true)
		if phase == 2:
			c.lose_chunk()
		var broken := []
		for i in 60 * hz:
			var turn: int = c.turns
			var lane: int = c.lane
			var said: bool = c.counting()
			c.advance(1.0 / hz, 60.0 * sin(i * 0.7 / hz))
			if said and (c.turns != turn or c.lane != lane):
				broken.append(snappedf(float(i) / hz, 0.01))
		t.eq("%d Hz, piece %d: the gate that counts is the gate that opens" % [hz, phase], broken, [])
	var swings := Count.new(true)
	var lanes := {}
	for i in 5 * hz:
		swings.approach(110.0 - 24.0 * i / hz, 22.0 if floori(i / 9.0) % 2 == 0 else -22.0, Vector3.BACK * 24.0)
		if swings.time > Count.FAR_OFF:
			lanes[swings.lane] = true
	t.eq("%d Hz: a ball that swings on its way in changes nothing either" % hz, lanes.size(), 1)


# The front takes along what lies still or rolls out before it, and leaves everything else alone.
func _washed() -> void:
	var soon := 0.5
	var at := Count.past_m(soon) - 3.0
	var out := Vector3.FORWARD
	t.check("a ball that lies still is washed out into the yard", Count.washes(soon, at, Vector3.ZERO, Vector3.ZERO).dot(out) > 0.0)
	t.check("one that rolls out already too", Count.washes(soon, at, out * 5.0, out).dot(out) > 0.0)
	t.eq("but never faster than the water", Count.washes(soon, at, out * (Count.WASH_MPS + 0.1), out), Vector3.ZERO)
	t.eq("one before the front lies dry", Count.washes(soon, at + 4.0, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	t.eq("nobody is washed before the gate opens", Count.washes(-0.1, 0.0, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for i in 16:
		var way := out.rotated(Vector3.UP, TAU * i / 16)
		if way.dot(out) < 0.7:
			t.eq("a ball that rolls %d degrees off the water's way keeps its line and speed" % roundi(22.5 * i), Count.washes(soon, at, way * 4.0, Vector3.ZERO), Vector3.ZERO)
			t.eq("one steered %d degrees off is let go" % roundi(22.5 * i), Count.washes(soon, at, Vector3.ZERO, way), Vector3.ZERO)


# Going for the drum brings the water to the player once, and pays nothing to do again and again.
func _asked(hz: int) -> void:
	var dt := 1.0 / hz
	for phase in [1, 2]:
		for across in [-30.0, 0.0, 30.0]:
			var c := Count.new()
			if phase == 2:
				c.lose_chunk()
			for i in hz:
				c.advance(dt, 0.0)
			var label := "%d Hz, piece %d, from %.0f m: " % [hz, phase, across]
			t.check(label + "the drum is asked once", c.ask(across) and not c.ask(across))
			# Lamps that already count for this gate go on, at every other gate they start from the first.
			var left := 2 if phase == 1 and across == 0.0 else 3
			var lit := {}
			var wait := 0.0
			while not c.live() and wait < 5.0:
				c.advance(dt, across)
				lit[c.lamps()] = true
				wait += dt
			t.check(label + "every lamp counts, and the water stands within two seconds", wait < 2.05 and lit.size() == left + 1 and lit.has(left), str([wait, lit]))
			t.eq(label + "at the gate nearest to the player", c.lane, signi(int(across)))
			var open := 0.0
			var again := false
			while c.live():
				again = again or c.ask(across)
				c.advance(dt, across)
				open += dt
			t.check(label + "for twelve seconds", absf(open - Count.ASKED_OPEN) < 0.05 and not again, str(open))
			var quiet := 0.0
			while not c.ask(across) and quiet < 40.0:
				c.advance(dt, across)
				quiet += dt
			t.check(label + "and not again while it rests", quiet >= Count.ASKED_PAUSE - 0.05, str(quiet))
	var steady := Count.new()
	var plain := Count.new()
	for i in 2 * hz:
		steady.advance(dt, 0.0)
		plain.advance(dt, 0.0)
	steady.ask(0.0)
	t.check("%d Hz: lamps that already count for that gate do not start over" % hz, steady.time == plain.time and steady.turns == plain.turns)
	var last := Count.new()
	last.lose_chunk()
	last.lose_chunk()
	last.advance(dt, 0.0)
	t.check("%d Hz: at the last piece all gates open together" % hz, last.ask(30.0) and last.jammed and last.lane == 0)


# The lamps are a promise: once one has gone out the water comes, whoever lands no blow and wherever they wait.
func _keeps_its_word(hz: int) -> void:
	var dt := 1.0 / hz
	for phase in [1, 2, 3]:
		for across in [-30.0, 0.0, 30.0]:
			for asks in [false, true]:
				var c := Count.new()
				for i in phase - 1:
					c.lose_chunk()
				if asks:
					c.ask(across)
				var broken := []
				var help := 0.0
				for i in 90 * hz:
					var lamps := c.lamps()
					c.advance(dt, across)
					if lamps in [1, 2] and c.lamps() > lamps:
						broken.append(snappedf(i * dt, 0.01))
					if help == 0.0 and c.live() and c.lane == (0 if phase == 3 else signi(int(across))) and c.duration >= Count.HELP_OPEN and i * dt > Count.HELP:
						help = i * dt
				var label := "%d Hz, piece %d, from %.0f m, %s: " % [hz, phase, across, "asked" if asks else "not asked"]
				t.eq(label + "no lamp that went out is lit again before the water", broken, [])
				t.check(label + "and the long opening still comes to a ball without luck", help > 0.0 and help < Count.HELP + 12.0, str(help))


func _cycle(hz: int) -> void:
	var c := Count.new()
	var dt := 1.0 / hz
	var transitions := []
	var shuts := int(Count.COUNT + Count.STAYS)
	for i in shuts * hz:
		var before := c.lamps()
		c.advance(dt, 0)
		if before != c.lamps():
			transitions.append(i + 1)
		if i == int(1.7 * hz):
			t.eq("first ground lamp", c.lit_steps(), 1)
		if i == int(2.8 * hz):
			t.eq("all ground lamps", c.lit_steps(), 3)
		if i == 3 * hz - 1:
			t.check("opens at third clunk %d" % hz, c.live())
		if i == shuts * hz - 2:
			t.check("wet for as long as the gate stays %d" % hz, c.live())
	t.eq("clunk ticks %d" % hz, transitions, [hz, 2 * hz, 3 * hz, shuts * hz])
	t.check("and then shut %d" % hz, not c.live())
	var ridden := Count.new()
	for i in (shuts + 1) * hz:
		if i > 4 * hz:
			ridden.hold(dt)
		ridden.advance(dt, 0)
	t.check("stays open under a rider %d" % hz, ridden.live() and ridden.turns == 0)
	ridden.advance(dt, 0)
	ridden.advance(dt, 0)
	t.check("shuts behind a rider who left %d" % hz, not ridden.live())
	c.lose_chunk()
	t.eq("player left first", c.lane, 1)
	var round_s := shuts + Count.RESET
	for i in int(round_s * hz):
		c.advance(dt, 0.0)
	t.eq("then right", c.lane, -1)
	c.idle = 0.0
	for i in int(round_s * hz):
		c.advance(dt, 0.0)
	t.eq("back left", c.lane, 1)
	# It would be the other gate's turn.
	for i in int((round_s + Count.HELP_DARK) * hz) + 2:
		c.advance(dt, 21.0)
	t.check("after 20 seconds the gate closest to the ball %d" % hz, c.lane == 1 and c.helped and c.duration == Count.HELP_OPEN)
	c.lose_chunk()
	t.check("boiler opens all three %d" % hz, c.phase == 3 and c.jammed and c.duration == 12.0)
	for tick in hz * 21:
		c.advance(dt, -30.0)
	t.check("help keeps all three doors centred", c.jammed and c.lane == 0)
	c = Count.new()
	c.jam(7.0)
	c.advance(dt, 0.0)
	t.check("external hold uses caller duration", c.jammed and c.duration == 7.0 and c.phase == 1)
	c.lose_chunk()
	c.lose_chunk()
	t.check("early boiler still runs away on three", c.jammed and c.broken and c.phase == 3)


# A ball that lands no blow: after a while the gates come to it, wherever it waits or drives.
func _stuck(hz: int) -> void:
	var dt := 1.0 / hz
	for x in [-30.0, -3.0, 21.0]:
		var c := Count.new()
		var opened := []
		var most := 0.0
		var last := c.travel()
		for i in 240 * hz:
			var was := c.live()
			c.advance(dt, x)
			most = maxf(most, absf(c.travel() - last))
			last = c.travel()
			if c.live() and not was:
				opened.append([i * dt, c.lane, c.duration])
		var late: Array = opened.filter(func(o): return o[0] > Count.STUCK + Count.COUNT + 1.1)
		var label := "%d Hz, ball at %d: " % [hz, x]
		t.check(label + "then every opening is before the ball and lasts",
			late.size() >= 12 and late.all(func(o): return o[1] == clampi(roundi(x / Count.PITCH), -1, 1) and o[2] >= Count.HELP_OPEN), str(late))
		t.check(label + "the drum runs there and never jumps", most < 60.0 * dt, "%.2f m in a tick" % most)
	var moved := Count.new()
	moved.dry = Count.STUCK
	for i in 20 * hz:
		if moved.live():
			break
		moved.advance(dt, 0.0 if moved.time < 0.5 else -22.0)
	t.check("%d Hz: the count goes on where its first lamp lit" % hz, moved.live() and moved.lane == 0 and moved.duration == Count.HELP_OPEN, str(moved.lane))
	while moved.live():
		moved.advance(dt, 0.0)
	var dark := 0.0
	while not moved.live() and dark < 20.0:
		moved.advance(dt, 0.0 if moved.time < -0.5 and moved.lane == 0 else 22.0)
		dark += dt
	t.check("%d Hz: a ball that changed lanes in the dark gets the gate it stands before" % hz, moved.lane == 1 and dark < 7.6, str([moved.lane, dark]))
	moved.lose_chunk()
	t.check("%d Hz: the first piece starts the clock again" % hz, not moved.stuck() and moved.dry == 0.0 and moved.duration == Count.STAYS)
	for i in int((Count.STUCK + 20.0) * hz):
		moved.advance(dt, -22.0)
	t.check("%d Hz: and without a second one the gates come again" % hz, moved.stuck() and moved.lane == -1 and moved.duration == Count.HELP_OPEN, str([moved.lane, moved.duration]))
	moved.lose_chunk()
	for i in int((Count.STUCK + 20.0) * hz):
		moved.advance(dt, -22.0)
	t.check("%d Hz: the second piece ends it" % hz, not moved.stuck() and moved.jammed)


func _rise(hz: int, lane: int, speed: float) -> void:
	var p := Vector3(22 * lane, 0, -34.0)
	var v := Vector3.BACK * speed
	var dt := 1.0 / hz
	while p.z < 0.0:
		v += (Count.lift(-p.z, p.y, v, 26.0) + Vector3.DOWN * 26.0) * dt
		p += v * dt
	var label := "%d Hz lane %d at %.2f" % [hz, lane, speed]
	t.check(label + " reaches the face", absf(p.y - Count.RISE) < 0.8, str(p))
	t.check(label + " no steering or slowdown", p.x == 22 * lane and is_equal_approx(v.z, speed))


func _arrival(hz: int, lane: int, speed: float) -> void:
	var c := Count.new()
	var distance := speed * 4.0
	c.approach(120.0, 22.0 * lane, Vector3.BACK * 14.0)
	t.check("first stripe at 154 m", c.time > 0 and not c.live() and c.lane == lane)
	var dt := 1.0 / hz
	while distance > 0.0 and not c.live():
		c.approach(distance, lane * Count.PITCH, Vector3.BACK * speed)
		if not c.live():
			distance -= speed * dt
	t.check("first gate meets approach", c.lane == lane and absf(distance / speed - 1.0) <= dt * 1.01)
