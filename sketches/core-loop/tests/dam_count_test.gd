extends SceneTree

const Count := preload("res://src/combat/dam_count.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_count_test")


func _initialize() -> void:
	_ways()
	_alone()
	for hz in [60, 90, 120]:
		_cycle(hz)
		for speed in [16.01, 24.0, 35.0]:
			for lane in [-1, 0, 1]:
				_rise(hz, lane, speed)
				_arrival(hz, lane, speed)
	t.check("15.99 cannot lift", not Count.skims(15.99))
	t.check("16.01 skims", Count.skims(16.01))
	quit(t.verdict())


func _cycle(hz: int) -> void:
	var c := Count.new()
	var dt := 1.0 / hz
	var transitions := []
	for i in 6 * hz:
		var before := c.lamps()
		c.advance(dt, 0)
		if before != c.lamps():
			transitions.append(i + 1)
		if i == 3 * hz - 1:
			t.check("opens at third clunk %d" % hz, c.live())
		if i == 6 * hz - 2:
			t.check("wet for three seconds %d" % hz, c.live())
	t.eq("clunk ticks %d" % hz, transitions, [hz, 2 * hz, 3 * hz, 6 * hz])
	t.check("shut at six %d" % hz, not c.live())
	c.lose_chunk()
	t.eq("player left first", c.lane, 1)
	for i in int((Count.RESET + Count.COUNT + Count.OPEN) * hz):
		c.advance(dt, 0.0)
	t.eq("then right", c.lane, -1)
	for i in int((Count.RESET + Count.COUNT + Count.OPEN) * hz):
		c.advance(dt, 0.0)
	t.eq("back left", c.lane, 1)
	for i in 7 * hz:
		c.advance(dt, -21.0)
	t.check("20 seconds chooses closest gate %d" % hz, c.lane == -1 and c.helped and c.duration == 6.0)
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


func _rise(hz: int, lane: int, speed: float) -> void:
	var p := Vector3(22 * lane, 0, -34.0)
	var v := Vector3.BACK * speed
	var dt := 1.0 / hz
	while p.z < 0.0:
		v += (Count.lift(-p.z, p.y, v, 26.0) + Vector3.DOWN * 26.0) * dt
		p += v * dt
	var label := "%d Hz lane %d at %.2f" % [hz, lane, speed]
	t.check(label + " reaches the face", absf(p.y - 10.0) < 0.8, str(p))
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


# One rule for all three rides: the ball comes the way the ride runs, foot first, and ends at the drum.
func _ways() -> void:
	var c := Count.new()
	t.eq("the first ride runs up to the gate", [c.way(), c.crest()], [Vector3.BACK, Vector3(0, 10, -12)])
	c.meet()
	c.lose_chunk()
	for side in [1, -1]:
		c.lane = side
		t.eq("the second runs along the dam, out of the gate %d" % side, c.way(), Vector3(-side, 0, 0))
		var foot := c.ride_frame(Vector3(26.0 * side, 0, -32.0))
		var drum := c.ride_frame(Vector3(-8.0 * side, 0, -32.0))
		t.check("its foot and its drum lie 34 m apart in its own frame", foot.is_equal_approx(Vector3.ZERO) and drum.is_equal_approx(Vector3(0, 0, 34)), str([foot, drum]))
	c.lose_chunk()
	t.eq("the third runs up the river", c.way(), Vector3.BACK)
	var ends := {}
	var fastest := 0.0
	for i in 840:
		var x := Count.swing(i * 0.01)
		fastest = maxf(fastest, absf(Count.swing(i * 0.01 + 0.01) - x) * 100.0)
		if absf(absf(x) - 22.0) < 0.5:
			ends[signf(x)] = ends.get(signf(x), 0.0) + 0.01
	t.check("the loose drum rests two seconds at either end", ends.size() == 2 and ends[1.0] >= 2.0 and ends[-1.0] >= 2.0, str(ends))
	t.check("and never jumps between them", fastest < 32.0, str(fastest))


# Before anybody comes the gates open by the clock alone, one after the other.
func _alone() -> void:
	var c := Count.new()
	var opened := []
	for i in 40 * 90:
		var was := c.live()
		c.run_alone(1.0 / 90.0)
		if c.live() and not was:
			opened.append(c.lane)
	t.eq("the clock works the gates in turn", opened.slice(0, 5), [0, -1, 0, 1, 0])
	c.approach(120.0, 0.0, Vector3.BACK * 24.0)
	t.check("a ball still a long way off does not hold the gate", c.alone and c.duration == Count.OPEN)
