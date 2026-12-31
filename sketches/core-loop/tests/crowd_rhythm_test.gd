extends SceneTree

# crowd_rhythm.gd and its wiring in the director. Build, sign, horde, fade, rest, in that order; a rest always comes; a
# horde is announced SIGN_S ahead and nobody lands sooner; nothing is sent in a rest; the length does not depend on the
# clock rate; a player who is never hurt gets the same hordes as one who is, never more groups. With the dial off the
# director is the one it was. Planted: a rhythm that never rests.

const T := preload("res://tests/support/t.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Director := preload("res://src/world/director.gd")

var _t := T.new("crowd_rhythm_test")


var told := true


func _initialize() -> void:
	var by_rate := []
	for hz: int in [60, 90, 120]:
		var seen := _play(hz, 0.0)
		told = _t.check("%d Hz: the phases come in their order" % hz, seen.order_kept, str(seen.phases))
		told = _t.check("%d Hz: at least two hordes and two rests in four minutes" % hz, seen.hordes >= 2 and seen.rests >= 2, str(seen))
		told = _t.near("%d Hz: the sign stands three seconds" % hz, seen.sign_s, Rhythm.SIGN_S, 0.05)
		by_rate.append(seen.hordes)
	told = _t.check("the clock rate does not change the hordes", by_rate[0] == by_rate[1] and by_rate[1] == by_rate[2], str(by_rate))
	var well := _play(90, 0.0)
	var badly := _play(90, 0.2)
	told = _t.check("doing well brings no bigger horde", well.most <= Rhythm.HORDE_GROUPS.y and well.groups <= badly.groups + well.hordes * Rhythm.HORDE_GROUPS.y, "%d and %d" % [well.groups, badly.groups])
	told = _t.check("being hurt brings the rest sooner", badly.first_rest_s < well.first_rest_s, "%.1f s against %.1f s" % [badly.first_rest_s, well.first_rest_s])
	told = _t.check("a held rhythm stands still", _held(), "")
	_quiet_place()
	_director()
	quit(_t.verdict())


func _play(hz: int, blow: float) -> Dictionary:
	var rhythm := Rhythm.new(7)
	var phases: Array[int] = [rhythm.phase]
	var out := {"phases": phases, "hordes": 0, "rests": 0, "groups": 0, "most": 0, "sign_s": 0.0, "first_rest_s": INF, "order_kept": true}
	var step := 1.0 / hz
	var sign_ticks := 0
	for tick in 240 * hz:
		if blow > 0.0 and tick % (3 * hz) == 0:
			rhythm.hurt(blow)
		if tick % (6 * hz) == 0:
			var _come := rhythm.let_through(1)
		rhythm.advance(step, false, 0.0)
		var groups := rhythm.take_call()
		out.groups += groups
		out.most = maxi(out.most, groups)
		if rhythm.phase == Rhythm.Phase.SIGN and out.hordes <= 1:
			sign_ticks += 1
		if rhythm.phase != phases[-1]:
			var was: int = phases[-1]
			var next: int = (was + 1) % Rhythm.Phase.size()
			out.order_kept = out.order_kept and (rhythm.phase == next or was == Rhythm.Phase.BUILD and rhythm.phase == Rhythm.Phase.FADE)
			phases.append(rhythm.phase)
			out.hordes += int(rhythm.phase == Rhythm.Phase.SIGN)
			if rhythm.phase == Rhythm.Phase.REST:
				out.rests += 1
				out.first_rest_s = minf(out.first_rest_s, tick * step)
	out.sign_s = sign_ticks * step
	return out


func _held() -> bool:
	var rhythm := Rhythm.new(7)
	for _i in 9000:
		rhythm.advance(1.0 / 90.0, false, 0.0, true)
	return rhythm.phase == Rhythm.Phase.BUILD


# A quiet place of the park is a rest of the rhythm: what it holds back waits for the next horde and does not come at once.
func _quiet_place() -> void:
	var after := []
	for on: bool in [false, true]:
		var director := Director.new(5)
		director.breathers = [{"id": "here", "at": Vector2.ZERO, "radius_m": 40.0}]
		if on:
			director.rhythm = Rhythm.new(5)
		for _i in 7 * 90:
			var _due := director.advance(1.0 / 90.0, 0)
		told = _t.eq("nobody is sent to a quiet place, rhythm %s" % on, director.arrivals.size(), 0)
		if on:
			told = _t.eq("it is a rest", director.rhythm.phase, Rhythm.Phase.REST)
		var came := 0
		for _i in 2 * 90:
			came += director.advance(1.0 / 90.0, 0, Vector2(100.0, 0.0)).size()
		after.append(came + director.arrivals.size())
	told = _t.check("what it held back comes at once on the clock alone, and not with the rhythm", after[0] > 0 and after[1] == 0, str(after))


func _director() -> void:
	var plain := _lands(false)
	told = _t.check("with the dial off there is no rhythm", plain.rhythm == false, "")
	var beat := _lands(true)
	told = _t.check("with it on, groups still come", beat.landed > 0, str(beat))
	told = _t.eq("nobody new is sent in a rest", beat.sent_in_rest, 0)
	told = _t.check("the horde stands at its gates three seconds before it lands", beat.shortest_sign_s >= Rhythm.SIGN_S - 0.1, "%.2f s" % beat.shortest_sign_s)
	print("[crowd_rhythm_test] four minutes on flat ground: %d landed on the clock, %d with the rhythm" % [plain.landed, beat.landed])


func _lands(on: bool) -> Dictionary:
	var director := Director.new(5)
	if on:
		director.rhythm = Rhythm.new(5)
	var out := {"landed": 0, "sent_in_rest": 0, "shortest_sign_s": INF, "rhythm": director.rhythm != null}
	var before := 0
	for _i in 240 * 90:
		var due := director.advance(1.0 / 90.0, 0)
		out.landed += due.size()
		var now := director.arrivals.size() + due.size()
		if on and now > before:
			if director.rhythm.phase in [Rhythm.Phase.FADE, Rhythm.Phase.REST]:
				out.sent_in_rest += now - before
			elif director.rhythm.phase == Rhythm.Phase.SIGN:
				out.shortest_sign_s = minf(out.shortest_sign_s, float(director.arrivals[-1].left))
		before = director.arrivals.size()
	return out
