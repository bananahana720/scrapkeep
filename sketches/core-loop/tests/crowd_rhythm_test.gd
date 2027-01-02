extends SceneTree

# crowd_rhythm.gd and its wiring in the director. Build, sign, horde, fade, rest, in that order; a rest always comes; a
# horde is announced SIGN_S ahead and nobody lands sooner; nothing is sent in a rest; the length does not depend on the
# clock rate; a longer rest brings no bigger horde. A horde without room is called again later and never told; a beacon
# or a new park ends no sign wrongly; a camp's crew keeps the three seconds too. With the dial off the director is the
# one it was. Planted: a rhythm that never rests, a sign of no length, the reinforcements' own second.

const T := preload("res://tests/support/t.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Director := preload("res://src/world/director.gd")
const World := preload("res://src/world/world.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Dials := preload("res://src/core/challenge_dials.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTable := preload("res://src/world/park_table.gd")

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
	var bruised := _play(90, 0.08)
	told = _t.check("a harder time and its longer rests bring no bigger horde", bruised.hordes >= 3 and bruised.most <= well.most, "%d of %d at most against %d of %d" % [bruised.most, bruised.groups, well.most, well.groups])
	told = _t.check("being hurt brings the rest sooner", badly.first_rest_s < well.first_rest_s, "%.1f s against %.1f s" % [badly.first_rest_s, well.first_rest_s])
	told = _t.check("a held rhythm stands still", _held(), "")
	_quiet_place()
	_director()
	_long_rest()
	_never_empty()
	_called_outside()
	_drives_up()
	_waves()
	_spent()
	_no_room()
	_signs_run_out()
	_camp_crew()
	_dial()
	_after_rest()
	_told()
	_road()
	_shots_out_of_reach()
	quit(_t.verdict())


func _play(hz: int, blow: float) -> Dictionary:
	var rhythm := Rhythm.new(7)
	var phases: Array[int] = [rhythm.phase]
	var out := {"phases": phases, "hordes": 0, "rests": 0, "groups": 0, "most": 0, "sign_s": 0.0, "first_rest_s": INF, "order_kept": true}
	var step := 1.0 / hz
	var sign_ticks := 0
	for tick in 240 * hz:
		if blow > 0.0 and tick % (3 * hz) == 0 and rhythm.phase < Rhythm.Phase.FADE:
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


# In a quiet place of the park nobody comes: what it holds back waits for the next horde and does not come at once. The
# clock of that horde runs on, or a park with many quiet places would stay empty.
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
			told = _t.eq("the way to the next horde goes on there", director.rhythm.phase, Rhythm.Phase.BUILD)
			told = _t.check("and gets what the place held back", director.rhythm.owed > 0, str(director.rhythm.owed))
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
			# A horde with groups still to come goes on through its fade, so only the rest itself is quiet.
			if director.rhythm.phase == Rhythm.Phase.REST:
				out.sent_in_rest += now - before
			elif director.rhythm.phase == Rhythm.Phase.SIGN:
				out.shortest_sign_s = minf(out.shortest_sign_s, float(director.arrivals[-1].left))
		before = director.arrivals.size()
	return out


# A harder time makes the rest longer, and the longer rest puts no more aside for the next horde.
func _long_rest() -> void:
	var aside := []
	var lasted := []
	for heat: float in [0.0, 0.29]:
		var rhythm := Rhythm.new(7)
		rhythm.heat = heat
		rhythm.phase = Rhythm.Phase.FADE
		rhythm.rest_here()
		rhythm.advance(0.0, false, 0.0)
		var ticks := 0
		while rhythm.phase == Rhythm.Phase.REST:
			if ticks % 120 == 0:
				var _come := rhythm.let_through(1)
			rhythm.advance(1.0 / 60.0, true, 0.0)
			ticks += 1
		aside.append(rhythm.owed)
		lasted.append(roundi(ticks / 60.0))
	told = _t.eq("a rest lasts longer after a harder time", lasted, [12, 20])
	told = _t.eq("and puts no more aside", aside[1], aside[0])


# While it builds the groups come at the clock's own pace: half of them held back left whole parks empty. A ball that rolls
# away from a horde gets its rest after four seconds, not after the time an empty fight would take.
func _never_empty() -> void:
	var rhythm := Rhythm.new(7)
	told = _t.eq("every group of the clock comes while it builds", [rhythm.let_through(1), rhythm.let_through(2), rhythm.owed], [1, 2, 0])
	var waited := []
	# Struck by it, driven at by it, alone.
	for row: Array in [[true, false], [false, true], [false, false]]:
		var horde := Rhythm.new(7)
		var ticks := 0
		while horde.phase != Rhythm.Phase.HORDE:
			horde.advance(1.0 / 60.0, false, 0.0)
		while horde.phase != Rhythm.Phase.REST:
			horde.advance(1.0 / 60.0, row[0], 0.0, false, row[1])
			ticks += 1
		waited.append(roundi(ticks / 60.0))
	told = _t.eq("a fought horde takes its time, one still around the ball is no rest yet, one left behind is over after four seconds", waited, [44, 44, 4])


# A horde that landed out of reach and still drives up is not one that was left behind. Asked of a horde with no waves to
# come: a wave on its way keeps a horde on by itself.
func _drives_up() -> void:
	var lasted := []
	for far: float in [90.0, 110.0]:
		var director := Director.new(5)
		director.rhythm = Rhythm.new(5)
		director.rhythm.phase = Rhythm.Phase.HORDE
		var ticks := 0
		while director.rhythm.phase == Rhythm.Phase.HORDE:
			var _due := director.advance(1.0 / 60.0, 0)
			ticks += 1
			director.pack_near = false
			director.packs_near = 0
			director.tell_pack(Vector2(far, 0.0), Vector2.ZERO)
		lasted.append(roundi(ticks / 60.0))
	told = _t.check("machines 90 m away are still coming, 110 m away they are left behind", lasted[0] >= 8 and lasted[1] <= 5, str(lasted))
	var held := (World as GDScript).source_code.get_slice("func director_held(", 1).get_slice("\nfunc ", 0)
	told = _t.check("the world tells the director where the packs are", held.contains("\tcrowd.tell_pack(") and held.contains("\tcrowd.pack_near = false") and held.contains("\tcrowd.packs_near = 0"), "")


# A director with the dam's packs at the start of a horde that has come in by the rhythm's own way, so that the rest of
# it is still to come. Its groups find room as long as nobody is told to be alive.
func _in_horde() -> Director:
	var director := Director.new(5)
	director.author(ParkDefs.DEFS[0], ParkDefs)
	director.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	director.rhythm = Rhythm.new(5)
	while director.rhythm.phase != Rhythm.Phase.HORDE:
		var _due := director.advance(1.0 / 60.0, 0)
	return director


# The seconds at which more machines were sent, and how many each time, with one of the pack always near so that the
# horde stays on.
func _sent_at(director: Director, seconds: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in roundi(seconds * 60):
		var before := director.arrivals.size()
		director.packs_near = 0
		director.tell_pack(Vector2(10.0, 0.0), Vector2.ZERO)
		var due := director.advance(1.0 / 60.0, 0)
		var more := director.arrivals.size() + due.size() - before
		if more > 0:
			out.append(Vector2((i + 1) / 60.0, more))
	return out


func _machines(sent: Array[Vector2]) -> int:
	return int(sent.reduce(func(sum: float, one: Vector2) -> float: return sum + one.y, 0.0))


func _waves() -> void:
	# The fight and its fade, and no further: the next horde has waves of its own.
	var all_s := Rhythm.HORDE_MOST_S + Rhythm.FADE_MOST_S - 1.0
	var director := _in_horde()
	var at := _sent_at(director, all_s)
	var gaps: Array[float] = []
	for i in range(1, at.size()):
		gaps.append(snappedf(at[i].x - at[i - 1].x, 0.01))
	var whole := _machines(at)
	told = _t.check("a horde sends more groups and then stops", at.size() >= 3 and whole < Director.HORDE_COUNT and at.back().x < 20.0, "%d groups, %d machines after the sign, the last at %.1f s" % [at.size(), whole, at.back().x if not at.is_empty() else -1.0])
	told = _t.check("WAVE_S apart or more", at.size() > 1 and absf(at[0].x - Director.WAVE_S) < 0.1 and gaps.all(func(gap: float) -> bool: return gap > Director.WAVE_S - 0.05), "first after %.2f s, then %s" % [at[0].x if not at.is_empty() else -1.0, gaps])
	for hold: String in ["charging", "away"]:
		var held := _in_horde()
		held.set(hold, true)
		var meanwhile := _sent_at(held, 20.0).size()
		held.set(hold, false)
		var after := _machines(_sent_at(held, all_s))
		# At a beacon the clock still sends its own, so what says nothing was spent is that all is still to come.
		# Groups are drawn anew, so the last one may run over by another number.
		told = _t.check("%s: none of the horde is spent, all come after it" % hold, absi(after - whole) <= Director.HORDE_PACK.y, "%d against %d" % [after, whole])
		if hold == "away":
			told = _t.eq("and at a gate nobody at all is sent", meanwhile, 0)
	var resting := _in_horde()
	resting.rhythm.phase = Rhythm.Phase.REST
	var sent := _sent_at(resting, 11.0).size()
	told = _t.check("no wave in the rest", sent == 0 and resting.rhythm.phase == Rhythm.Phase.REST, "%d sent" % sent)


# Hurt to the top of the heat as a horde begins: nobody new comes for the rest of that horde. The next one is whole again.
func _spent() -> void:
	var director := _in_horde()
	director.rhythm.hurt(1.0)
	var sent := 0
	var struck := 0
	var fought := {}
	for _i in roundi((Rhythm.HORDE_MOST_S + Rhythm.FADE_MOST_S - 1.0) * 60):
		var phase := director.rhythm.phase
		if phase not in [Rhythm.Phase.HORDE, Rhythm.Phase.FADE]:
			break
		fought[phase] = true
		sent += _sent_at(director, 1.0 / 60.0).size()
		struck += int(director.horde_strikes())
	told = _t.check("after full heat no wave comes and the horde strikes no more", sent == 0 and struck == 0 and director.rhythm.spent and fought.has(Rhythm.Phase.FADE), "%d sent, %d steps striking, %.2f heat by the end" % [sent, struck, director.rhythm.heat])
	var waited := 0
	while director.rhythm.phase != Rhythm.Phase.SIGN and waited < 200 * 60:
		var _due := director.advance(1.0 / 60.0, 0)
		waited += 1
	while director.rhythm.phase == Rhythm.Phase.SIGN:
		var _due := director.advance(1.0 / 60.0, 0)
	var strikes := director.horde_strikes()
	var again := _machines(_sent_at(director, Rhythm.HORDE_MOST_S + Rhythm.FADE_MOST_S - 1.0))
	told = _t.check("the next horde strikes and has its waves again", strikes and again >= 24, "strikes %s, %d machines" % [strikes, again])
	# No room while the fight lasts, so that the groups are still to come when it fades.
	var clocked := _in_horde()
	clocked.alive_in_all = 24
	var _early := _sent_at(clocked, Rhythm.HORDE_MOST_S + 0.1)
	clocked.alive_in_all = 0
	var faded := clocked.rhythm.phase == Rhythm.Phase.FADE
	var still := clocked.horde_strikes()
	var later := _sent_at(clocked, 15.0).size()
	told = _t.check("a fade by the clock keeps its waves", faded and still and later >= 3, "fading %s, strikes %s, %d waves in 15 s" % [faded, still, later])


# The horde whose time comes in a quiet place waits until the ball has left it.
func _called_outside() -> void:
	var rhythm := Rhythm.new(7)
	for _i in 40 * 60:
		rhythm.rest_here()
		rhythm.advance(1.0 / 60.0, false, 0.0)
	var inside := rhythm.phase
	rhythm.advance(1.0 / 60.0, false, 0.0)
	told = _t.eq("no horde is called in a quiet place, and at once outside", [inside, rhythm.phase], [Rhythm.Phase.BUILD, Rhythm.Phase.SIGN])


# A horde that finds the park full is not told and not lost: it comes once there is room.
func _no_room() -> void:
	var director := Director.new(5)
	director.rhythm = Rhythm.new(5)
	for _i in 60 * 60:
		var _due := director.advance(1.0 / 60.0, 500)
	told = _t.eq("a full park: no horde is told", director.take_horde(Vector2.ZERO), Vector2.INF)
	told = _t.eq("and it still waits", [director.rhythm.phase, director.rhythm.owed >= Rhythm.HORDE_GROUPS.x], [Rhythm.Phase.BUILD, true])
	var waited := 0.0
	while director.take_horde(Vector2.ZERO) == Vector2.INF and waited < 60.0:
		var _due := director.advance(1.0 / 60.0, 0)
		waited += 1.0 / 60.0
	told = _t.check("with room again it is told within %.0f seconds" % Rhythm.WAIT_S, waited <= Rhythm.WAIT_S + 0.1, "%.1f s" % waited)


# The sign ends when its three seconds are over, also if a beacon or a Warden takes the crowd over meanwhile.
func _signs_run_out() -> void:
	for hold: String in ["charging", "paused", "near a crew"]:
		var director := Director.new(5)
		director.rhythm = Rhythm.new(5)
		while director.rhythm.phase != Rhythm.Phase.SIGN:
			var _due := director.advance(1.0 / 60.0, 0)
		if hold == "near a crew":
			director.mind_the_crews(1.0 / 60.0, [{"id": "crew", "at": Vector2.ZERO, "calm_m": {"in": 40.0, "out": 50.0}}], Vector2.ZERO)
		else:
			director.set(hold, true)
		for _i in 190:
			var _due := director.advance(1.0 / 60.0, 0)
		told = _t.eq("%s: the sign runs out" % hold, director.rhythm.phase, Rhythm.Phase.HORDE)
		for _i in 40 * 60:
			var _due := director.advance(1.0 / 60.0, 0)
		told = _t.eq("%s: and then the rhythm stands still" % hold, director.rhythm.phase, Rhythm.Phase.HORDE)


# A camp's crew that is due when the horde is called comes with it, not two seconds earlier.
func _camp_crew() -> void:
	var came := []
	var early := []
	for row: Dictionary in ParkDefs.DEFS:
		var map := String(row.get("map", ""))
		if map not in ["park_pit", "park_sinkhole"]:
			continue
		var director := Director.new(5)
		director.author(row, ParkDefs)
		director.use_row(row)
		director.rhythm = Rhythm.new(5)
		director.stage_time = 600.0
		director.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
		for home: Dictionary in director.homes:
			var id := String(home.id)
			var post: Vector2 = director.home_post(home)["at"]
			for side: float in [60.0, -60.0]:
				director.arrivals.clear()
				for other: String in director.home_timer_ids():
					director.set_home_timer(other, 999.0)
				director.set_home_timer(id, 0.0)
				director.rhythm.phase = Rhythm.Phase.SIGN
				director.rhythm.called = 4
				var _due := director.advance(1.0 / 60.0, 0, post + Vector2(0.0, side), Vector2.ZERO, Vector2(0.0, -signf(side)))
				for arrival: Dictionary in director.arrivals:
					if arrival.get("home", "") == id:
						came.append(id)
					if arrival.left < Rhythm.SIGN_S:
						early.append([map, id, arrival.left])
	told = _t.check("camps send their crews with a horde", came.size() > 0, str(came))
	told = _t.eq("and no crew lands before the sign is over", early, [])


func _dial() -> void:
	told = _t.eq("the sign is three seconds long", Rhythm.SIGN_S, 3.0)
	for on: float in [0.0, 1.0]:
		Dials.reset()
		if on <= 0.0:
			Dials.set_overrides({"mobs.rhythm": on})
		var director := Director.new(5)
		director.use_row({})
		told = _t.eq("dial at %.0f: a rhythm" % on, director.rhythm != null, on > 0.0)
	Dials.reset()


# What was put aside waits for the next horde: the first seconds after a rest bring one group at most.
func _after_rest() -> void:
	var director := Director.new(5)
	director.rhythm = Rhythm.new(5)
	var was := director.rhythm.phase
	var since := INF
	var most := 0
	var came := 0
	for _i in 240 * 60:
		var before := director.arrivals.size()
		var due := director.advance(1.0 / 60.0, 0)
		if was == Rhythm.Phase.REST and director.rhythm.phase == Rhythm.Phase.BUILD:
			since = 0.0
			came = 0
		was = director.rhythm.phase
		since += 1.0 / 60.0
		if since <= 3.0:
			came += director.arrivals.size() + due.size() - before
			most = maxi(most, came)
	told = _t.check("a rest does not end in a rush", since < INF and most <= 4, "%d" % most)


# Seconds from the start of a build until its sign, after `hordes` hordes. The ball is in reach of a shot for the first
# `reach_s` seconds of it.
func _build_s(hz: int, hordes: int, shots: bool, reach_s: float, call_it := false) -> float:
	var rhythm := Rhythm.new(7)
	if shots:
		rhythm.shots_call()
	var step := 1.0 / hz
	if hordes > 0:
		for next: int in [Rhythm.Phase.REST, Rhythm.Phase.BUILD]:
			for _i in 200 * hz:
				if rhythm.phase == next:
					break
				rhythm.advance(step, false, 0.0)
	if call_it:
		rhythm.shot_in_reach = reach_s > 0.0
		var _taken := rhythm.bring_forward()
	var ticks := 0
	while rhythm.phase == Rhythm.Phase.BUILD and ticks < 200 * hz:
		rhythm.shot_in_reach = ticks * step < reach_s
		rhythm.advance(step, false, 0.0)
		ticks += 1
	return ticks * step


# Where no shot can be reached to call the horde, the clock waits as it does in a park without shots.
func _shots_out_of_reach() -> void:
	for hz: int in [60, 90, 120]:
		for hordes: int in [0, 1]:
			var label := "%d Hz, after %d hordes: " % [hz, hordes]
			var longer := Rhythm.SHOTS_WAIT if hordes > 0 else Rhythm.SHOTS_FIRST
			var plain := _build_s(hz, hordes, false, INF)
			var out := _build_s(hz, hordes, true, 0.0)
			var near := _build_s(hz, hordes, true, INF)
			var left := _build_s(hz, hordes, true, plain)
			told = _t.near(label + "out of reach the clock waits as without shots", out, plain, 2.5 / hz)
			told = _t.near(label + "in reach it leaves time for a call", near, plain * longer, 3.5 / hz)
			told = _t.check(label + "a ball that leaves the shots midway waits something between", left > plain + 1.0 and left < near - 1.0, "%.2f s between %.2f and %.2f" % [left, plain, near])
			told = _t.check(label + "a called horde does not wait, in reach or not", _build_s(hz, hordes, true, 0.0, true) <= 1.5 / hz and _build_s(hz, hordes, true, INF, true) <= 1.5 / hz, "")
	var full := Rhythm.new(7)
	full.shots_call()
	full.shot_in_reach = false
	full.left_over(3, true)
	var ticks := 0
	while full.phase == Rhythm.Phase.BUILD and ticks < 10 * 60:
		full.advance(1.0 / 60.0, false, 0.0)
		ticks += 1
	told = _t.near("out of reach, a horde that found no room still waits WAIT_S", ticks / 60.0, Rhythm.WAIT_S, 0.05)
	var step := (ParkTable as GDScript).source_code.get_slice("rhythm.shots_call()", 1).get_slice("\nfunc ", 0)
	told = _t.check("the park table says every step whether a shot is in reach", step.contains("\tcrowd.rhythm.shot_in_reach = _shots.any("), "")


# A horde from its start, with a pack `far` m behind, INF for none left. Between `from_s` and `to_s` something else goes on:
# a machine strikes, the light ones are round the ball, the ball is at a gate or by a crew. `hurt`: full heat at once.
func _drive(far: float, what := "", from_s := 0.0, to_s := 0.0, hard := false, hurt := false) -> Dictionary:
	var director := _in_horde()
	if hurt:
		director.rhythm.hurt(1.0)
	var out := {"rest": INF, "build": INF, "last_near": 0.0, "to_come": 0, "first": INF, "groups": 0}
	var seen := {}
	var crew := {"id": "crew", "at": Vector2.ZERO, "calm_m": {"in": 40.0, "out": 50.0}}
	for i in 150 * 60:
		var t := i / 60.0
		var on := t >= from_s and t < to_s
		director.pack_near = false
		director.packs_near = 0
		director.strike_near = on and what == "strike"
		director.light_near = on and what == "light"
		director.away = on and what == "gate"
		director.mind_the_crews(1.0 / 60.0, [crew] if on and what == "crew" else [], Vector2.ZERO)
		if is_finite(far):
			director.tell_pack(Vector2(-far, 0.0), Vector2.ZERO)
		if hard and director.rhythm.phase == Rhythm.Phase.FADE:
			director.rhythm.heat = Rhythm.CALM
		var before := director.arrivals.size()
		var due := director.advance(1.0 / 60.0, 0)
		var phase := director.rhythm.phase
		if is_inf(out.rest):
			out.to_come = director.to_come()
			if not director.arrivals.is_empty() or not due.is_empty() or director.strike_near or director.light_near:
				out.last_near = t
			if phase == Rhythm.Phase.REST:
				out.rest = t
		elif is_inf(out.build) and phase == Rhythm.Phase.BUILD:
			out.build = t
			seen.clear()
			before = 0
		if is_finite(out.build):
			for n in range(before, director.arrivals.size()):
				var arrival: Dictionary = director.arrivals[n]
				seen[arrival.get("pack", -2 - n)] = true
			if not seen.is_empty() and is_inf(out.first):
				out.first = t - out.build
			if t - out.build >= 1.0:
				break
	out.groups = seen.size()
	return out


# Machines left behind must not hold up the next horde, and the rest counts from the last of the fight.
func _road() -> void:
	var left := _drive(70.0)
	told = _t.check("a horde left behind still sends all its groups", left.to_come < Director.HORDE_PACK.x, "%d machines still to come" % left.to_come)
	told = _t.near("and then fades LEFT_BEHIND_S after the last of them", left.rest - left.last_near, Rhythm.LEFT_BEHIND_S, 0.1)
	told = _t.near("the quiet from the last of the fight to the next build is one rest", left.build - left.last_near, Rhythm.REST_S.x, 0.1)
	told = _t.check("as it ends one group sets out at once", left.first <= 0.05 and left.groups == 1, "after %.2f s, %d groups" % [left.first, left.groups])
	# A gate between two groups is quiet for longer than LEFT_BEHIND_S, with groups still to come.
	var gated := _drive(70.0, "gate", 15.0, 25.0)
	told = _t.check("the fade holds while groups are left, however quiet it was", gated.to_come < Director.HORDE_PACK.x, "%d machines still to come" % gated.to_come)
	var hard := _drive(70.0, "", 0.0, 0.0, true)
	told = _t.near("after a hard time that quiet is the long rest", hard.build - hard.last_near, Rhythm.REST_S.y, 0.2)
	var natural := _drive(INF)
	told = _t.near("a horde with nobody left: the same one rest", natural.build - natural.last_near, Rhythm.REST_S.x, 0.1)
	var near := _drive(40.0, "", 0.0, 0.0)
	told = _t.check("a pack 40 m off holds the fade to its longest", near.rest >= Rhythm.HORDE_MOST_S + Rhythm.FADE_MOST_S - 0.2, "rest after %.1f s" % near.rest)
	for what: String in ["strike", "light"]:
		var held := _drive(70.0, what, 0.0, 38.0)
		told = _t.check("%s: holds the fade, and the rest counts from its end" % what, held.rest >= 38.0 and absf(held.build - held.last_near - Rhythm.REST_S.x) <= 0.1, "rest at %.1f s, quiet %.1f s" % [held.rest, held.build - held.last_near])
	# 30 s of another's rule, begun when the whole horde is in, are no part of the rest.
	var all_in: float = left.last_near + 1.0
	for what: String in ["crew", "gate"]:
		var held := _drive(70.0, what, all_in, all_in + 30.0)
		told = _t.near("%s: time held is no rest" % what, held.build - held.last_near - 30.0, Rhythm.REST_S.x, 0.2)
	var hurt := _drive(70.0, "", 0.0, 0.0, false, true)
	told = _t.check("a badly hurt ball that left its horde does not wait the longest fade", hurt.rest <= 15.0 and hurt.build - hurt.rest >= 1.0, "rest after %.1f s, then %.1f s of it" % [hurt.rest, hurt.build - hurt.rest])
	_blows()


# A blow from elsewhere begins the quiet anew, however long nobody was near before it. The park is full, so that the
# clock's own groups do not end that quiet first.
func _blows() -> void:
	for blows: int in [1, 2]:
		var director := Director.new(5)
		director.rhythm = Rhythm.new(5)
		for _i in 8 * 60:
			var _due := director.advance(1.0 / 60.0, 500)
		var label := "a full blow in the build" if blows == 1 else "and a second one in its fade"
		var built := director.rhythm.phase == Rhythm.Phase.BUILD and director.rhythm.clear_s >= 7.9
		director.rhythm.hurt(1.0)
		if blows == 2:
			for _i in 6 * 60:
				var _due := director.advance(1.0 / 60.0, 500)
			built = built and director.rhythm.phase == Rhythm.Phase.FADE
			director.rhythm.hurt(1.0)
		var ticks := 0
		var resting := 0
		while ticks < 60 * 60 and not (resting > 0 and director.rhythm.phase == Rhythm.Phase.BUILD):
			var _due := director.advance(1.0 / 60.0, 500)
			ticks += 1
			resting += int(director.rhythm.phase == Rhythm.Phase.REST)
		var quiet := ticks / 60.0
		told = _t.check(label + " is followed by the long quiet, most of it the rest's own", built and quiet >= Rhythm.REST_S.y - 0.2 and quiet <= Rhythm.REST_S.y + 0.2 and resting >= 8 * 60, "%.2f s from the blow, %.2f s of rest" % [quiet, resting / 60.0])


class Ground:
	func drop_point(x: float, z: float, up: float) -> Vector3:
		return Vector3(x, up, z)


class Ball:
	extends Node

	func shown_position() -> Vector3:
		return Vector3.ZERO


class View:
	var shown := []

	func show_horde(coming: bool, _gate := Vector3.ZERO) -> void:
		shown.append(coming)


class Ctx:
	var events := GameEvents.new()
	var player := Ball.new()
	var calm := false


# The world tells each horde once, three seconds ahead, at the middle of the places where its machines land.
func _told() -> void:
	var world := World.new()
	var ctx := Ctx.new()
	world.ctx = ctx
	world.terrain = Ground.new()
	var director := Director.new(5)
	director.rhythm = Rhythm.new(5)
	world.director = director
	var view := View.new()
	world.view = view
	var half := 0.0
	var signs := []
	var starts := []
	var _a := ctx.events.event_announced.connect(func(id: String, seconds: float, at: Vector3) -> void: signs.append([id, seconds, at]))
	var _b := ctx.events.event_started.connect(func(id: String) -> void: starts.append(id))
	var landed: Array[Vector2] = []
	for _i in 40 * 60:
		var due := director.advance(1.0 / 60.0, 0)
		world.tell_horde()
		if signs.size() == 1 and director.rhythm.phase in [Rhythm.Phase.SIGN, Rhythm.Phase.HORDE]:
			landed.append_array(due.map(func(d: Dictionary) -> Vector2: return d.at))
		if absf(director.rhythm.sign_share() - 0.5) < 0.01:
			half = world.coming_horde().share
	told = _t.eq("its mast goes up and comes down once", view.shown, [true, false])
	told = _t.near("halfway through the sign the mark at the edge is half full", half, 0.5, 0.02)
	told = _t.eq("a horde that is there has no mark", world.coming_horde(), {})
	told = _t.check("a horde is told once, three seconds ahead", signs.size() == 1 and signs[0][0] == "horde" and signs[0][1] == 3.0, str(signs))
	told = _t.eq("and its start once", starts, ["horde"])
	told = _t.check("it lands where it was told", signs.size() == 1 and landed.size() > 0 and landed.has(Vector2(signs[0][2].x, signs[0][2].z)), "%s, %d landed" % [signs, landed.size()])
	var step := (World as GDScript).source_code.get_slice("func _step_director(", 1).get_slice("\nfunc ", 0)
	told = _t.check("the world asks for it every step", step.contains("\ttell_horde()"), "")
	var ended := (World as GDScript).source_code.get_slice("func _on_stage_content_cleared(", 1).get_slice("\nfunc ", 0)
	told = _t.check("a park that ends takes its sign along", ended.contains("\thorde.forget(view)"), "")
	while director.rhythm.phase != Rhythm.Phase.SIGN or signs.size() < 2:
		var _due := director.advance(1.0 / 60.0, 0)
		world.tell_horde()
	starts.clear()
	ctx.calm = true
	world.tell_horde()
	told = _t.eq("a called-off horde keeps no sign", [world.coming_horde(), view.shown.back()], [{}, false])
	ctx.calm = false
	while director.rhythm.phase != Rhythm.Phase.SIGN or signs.size() < 3:
		var _due := director.advance(1.0 / 60.0, 0)
		world.tell_horde()
	starts.clear()
	world.director = Director.new(5)
	world.director.rhythm = Rhythm.new(6)
	world.tell_horde()
	told = _t.eq("a new park does not begin the old one's horde", starts, [])
	world.free()
	ctx.events.free()
	ctx.player.free()
