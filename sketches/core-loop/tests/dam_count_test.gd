extends SceneTree

const Count := preload("res://src/combat/dam_count.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_count_test")


func _initialize() -> void:
	for hz in [60, 90, 120]:
		_cycle(hz)
		for speed in [16.01, 24.0, 35.0]:
			for lane in [-1, 0, 1]:
				_rise(hz, lane, speed)
				_arrival(hz, lane, speed)
	t.check("inside the splash", Count.in_splash(Vector3(0, 1, 5)))
	t.check("jump over the splash", not Count.in_splash(Vector3(0, 3, 5)))
	for i in 16:
		var roll := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16) * 14.0 * 0.9
		t.check("rolling straight clears the mark", not Count.in_splash(Vector3(0, 1, 5) + roll))
	t.check("just under the water's speed cannot lift", not Count.skims(Count.SKIM - 0.01))
	t.check("just over it skims", Count.skims(Count.SKIM + 0.01))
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
		if i == int(1.7 * hz):
			t.eq("first ground lamp", c.lit_steps(), 1)
		if i == int(2.8 * hz):
			t.eq("all ground lamps", c.lit_steps(), 3)
		if i == 3 * hz - 1:
			t.check("opens at third clunk %d" % hz, c.live())
		if i == 6 * hz - 2:
			t.check("wet for three seconds %d" % hz, c.live())
	t.eq("clunk ticks %d" % hz, transitions, [hz, 2 * hz, 3 * hz, 6 * hz])
	t.check("shut at six %d" % hz, not c.live())
	var ridden := Count.new()
	for i in 7 * hz:
		if i > 4 * hz:
			ridden.hold(dt)
		ridden.advance(dt, 0)
	t.check("stays open under a rider %d" % hz, ridden.live() and ridden.turns == 0)
	ridden.advance(dt, 0)
	ridden.advance(dt, 0)
	t.check("shuts behind a rider who left %d" % hz, not ridden.live())
	c.lose_chunk()
	t.eq("player left first", c.lane, 1)
	for i in int(9.5 * hz):
		c.advance(dt, 0.0)
	t.eq("then right", c.lane, -1)
	for i in int(9.5 * hz):
		c.advance(dt, 0.0)
	t.eq("back left", c.lane, 1)
	for i in hz:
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
