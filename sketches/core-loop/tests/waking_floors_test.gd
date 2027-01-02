extends SceneTree
# guards: src/boss/waking_floors.gd tick _stray_slab _arm_reaches

const BigBlow := preload("res://src/boss/big_blow.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const Machine := preload("res://src/presentation/arena_waking_machine.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Posture := preload("res://src/combat/boss_posture.gd")
const T := preload("res://tests/support/t.gd")

# The Waking's floor rule (src/boss/waking_floors.gd) on its own, no Game: one floor per
# phase, all live at start; chunks 1..floors drop one floor each, highest first; the
# last chunk is defeat and drops nothing; a repeated or lower count never raises a floor;
# over 200 seeded chunk sequences the live set only shrinks and the ball's floor height
# never rises; the floor count follows the phase names it is given.
#
# Evidence limit: the rule only. The fight's wiring
# (waking.gd) is not exercised.

const SEQUENCES := 200
const STEPS := 12
const GROUND := 0.0

var _t := T.new("waking_floors_test")


func _initialize() -> void:
	_start()
	_drops()
	_defeat()
	_never_rise()
	_monotone()
	_tracks_names()
	_ahead_of_broom(60)
	for hz in [60, 90, 120]:
		_sorter(hz)
		_marks(hz)
		_far_drum(hz)
		_finale(hz)
		_goal_stands(hz)
		_broom(hz)
		_climb_slabs(hz)
		_strips(hz)
	_curl()
	_guide()
	_lamps()
	_dials()
	quit(_t.verdict())


func _start() -> void:
	var f := Floors.new()
	_t.eq("floor_count is the phase count", f.floor_count(), Rules.PHASE_NAMES.size())
	_t.eq("one overlay per floor", f.overlays().size(), f.floor_count())
	var ids := {}
	var all_live := true
	for o in f.overlays():
		ids[o["id"]] = true
		all_live = all_live and o["live"]
	_t.eq("overlay ids unique", ids.size(), f.floor_count())
	_t.check("all floors live at start", all_live and f.live_floors().size() == f.floor_count())
	_t.eq("start on the top floor", f.current_floor(), 1)
	_t.check("not defeated at start", not f.defeated())


func _drops() -> void:
	var f := Floors.new()
	for k in range(1, f.floor_count() + 1):
		var before := _heights(f)
		f.chunks_shattered(k)
		var after := _heights(f)
		_t.eq("chunk %d leaves %d live floors" % [k, f.floor_count() - k], f.live_floors().size(), f.floor_count() - k)
		_t.check("chunk %d drops floor %d, the highest live" % [k, k], not f.live_floors().has(k) and is_inf(after[k - 1]) and after[k - 1] < 0.0, "overlay_height %s" % after[k - 1])
		var others := true
		for j in range(after.size()):
			if j != k - 1 and after[j] != before[j]:
				others = false
		_t.check("chunk %d leaves the other floors unchanged" % k, others, "before %s after %s" % [before, after])
	_t.eq("pit after the last floor", f.current_floor(), 0)


func _defeat() -> void:
	var f := Floors.new()
	f.chunks_shattered(f.floor_count())
	var before := f.live_floors()
	_t.check("not defeated before the last chunk", not f.defeated())
	f.on_posture(0)
	_t.check("chunk %d sets defeated" % Posture.CHUNKS, f.defeated())
	_t.eq("defeat drops no floor", f.live_floors(), before)


func _never_rise() -> void:
	var f := Floors.new()
	f.chunks_shattered(2)
	var live := f.live_floors()
	var repeated := f.chunks_shattered(2)
	_t.eq("a repeated count keeps the floors", f.live_floors(), live)
	_t.check("a repeated count is accepted as no change", repeated)
	var lower := f.chunks_shattered(1)
	_t.eq("a lower count keeps the floors", f.live_floors(), live)
	_t.check("a lower count is refused and counted", not lower and f.ignored == 1, "returned %s, ignored %d" % [lower, f.ignored])
	f.on_posture(Posture.CHUNKS)
	_t.eq("a full chunk bar later keeps the floors", f.live_floors(), live)


func _monotone() -> void:
	var grew := 0
	var rose := 0
	var unordered := 0
	var f0 := Floors.new()
	for k in range(1, f0.floor_count() + 1):
		var below := f0.floor_height(k + 1) if k < f0.floor_count() else 0.0
		if not f0.floor_height(k) > below:
			unordered += 1
	_t.eq("heights strictly increase from the pit upward", unordered, 0)
	for s in SEQUENCES:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 + s
		var f := Floors.new()
		var live := f.live_floors()
		var height := _ball_height(f)
		for i in STEPS:
			if rng.randi() % 2 == 0:
				f.chunks_shattered(rng.randi_range(0, Posture.CHUNKS))
			else:
				f.on_posture(rng.randi_range(0, Posture.CHUNKS))
			var now := f.live_floors()
			for k in now:
				if not live.has(k):
					grew += 1
			var h := _ball_height(f)
			if h > height:
				rose += 1
			live = now
			height = h
	_t.eq("live floor set never grows over %d sequences" % SEQUENCES, grew, 0)
	_t.eq("ball floor height never rises over %d sequences" % SEQUENCES, rose, 0)


func _tracks_names() -> void:
	for n in [1, 2, 5]:
		var names := []
		for i in n:
			names.append("Tier%d" % i)
		var f := Floors.new(names, n + 1)
		_t.eq("floor_count tracks %d injected names" % n, f.floor_count(), n)
		_t.eq("overlays track %d injected names" % n, f.overlays().size(), n)


func _heights(f) -> Array:
	var out := []
	for o in f.overlays():
		out.append(f.overlay_height(o["id"], GROUND))
	return out


# What a map's terrain.height gives under the ball: the ground raised to the highest live
# overlay.
func _ball_height(f) -> float:
	var h := GROUND
	for o in f.overlays():
		h = maxf(h, f.overlay_height(o["id"], GROUND))
	return h


func _sorter(hz: int) -> void:
	var f := Floors.new()
	var dt := 1.0 / hz
	var a := Floors.spoke(2) * 18.0
	var counts := {}
	var still := true
	for tick in 25 * hz:
		var before := f.hump
		var frozen := f.bite_left > 0.0
		var cue := f.tick(dt, a)
		still = still and (not frozen or f.hump == before)
		if cue != "":
			counts[cue] = int(counts.get(cue, 0)) + 1
	_t.eq("an untouched floor is bitten once and then in twos", counts.get("bite", 0), 6)
	_t.eq("one guide in an idle stretch at %d" % hz, counts.get("guide", 0), 1)
	_t.check("time alone leaves every sieve intact", f.opening < 0 and f.shattered == 0)
	_t.check("bite freezes the hump", still and counts.has("bite"))
	_t.check("ram cracks the chosen leaf", f.strike(a, false, 18) and f.leaves[2] == Floors.CRACK)
	_t.check("one plate alone never opens the floor", not f.strike(a, false, 21) and f.strike(a, true, 0) and f.leaves[2] == Floors.TORN and f.opening < 0)
	var next := Floors.spoke(3) * 18.0
	f.hump = next
	_t.check("a second plate does, with a slam above the hump", f.strike(next, true, 0) and not f.strike(next, false, 21) and f.strike(next, true, 0) and f.opening == 3)
	f.descend(1)
	for i in 2:
		f.strike(a, true, 0)
	for j in 12 * hz:
		f.tick(dt, a)
	_t.eq("first hole patched", f.leaves[2], Floors.PATCH)
	f.tick(dt, -a)
	_t.check("a patched leaf tears with one slow ram", f.strike(a, false, 9) and f.leaves[2] == Floors.TORN)
	for i in [3, 4, 5, 0]:
		for n in 2:
			f.strike(Floors.spoke(i) * 18.0, true, 0)
	_t.check("break faster than repairs", f.strike(a, true, 0) and f.opening == 2)
	f.descend(2)
	for i in [1, 2, 3]:
		f.strike(Floors.spoke(i) * 18.0, true, 0)
	for j in 12 * hz:
		f.tick(dt, a)
	_t.check("broom knocks out three fitters", f.swept == 3 and f.brood.count(Vector3.ZERO) == 3)
	_t.check("reverse pass changes direction and keeps the deck locked", f.direction < 0.0 and not f.ready(2))
	for i in [4, 5]:
		f.strike(Floors.spoke(i) * 18.0, true, 0)
	for j in 13 * hz:
		f.tick(dt, a)
	_t.check("return pass feeds two more fitters to the chute", f.swept == 5)
	_t.check("the broom cannot drop the player", f.opening < 0 and f.strike(a, true, 0))
	var arm := Vector3.BACK.rotated(Vector3.UP, f.broom)
	var run := arm.rotated(Vector3.UP, f.direction * PI * 0.5)
	_t.check("brush catches slow roll", f.brush_hits(arm * 18, run * 11.0, 1.0))
	_t.check("ride with or jump the brush", not f.brush_hits(arm * 18, run * (absf(f.broom_rate()) * 18.0 + 0.1), 1.0) and not f.brush_hits(arm * 18, Vector3.ZERO, 2.5))
	f.descend(3)
	_t.check("crest turns in from the wall", Floors.radius_at(Floors.RAMP_ARC) <= 13.0)
	var crest := f.ramp_at(Floors.RAMP_ARC - 0.06) + Vector3.UP
	_t.check("no shortcut at the crest", not f.ride(crest, true))
	f.ride(f.ramp_at(0.1) + Vector3.UP, true)
	f.ride(f.ramp_at(2.0) + Vector3.UP, true)
	_t.check("a jump stays part of the climb", not f.ride(f.ramp_at(2.2) + Vector3.UP * 4.5, false) and f.riding)
	f.ride(f.ramp_at(2.2) + Vector3.RIGHT.rotated(Vector3.UP, 2.2) * 40.0, false)
	_t.check("off the planks is off the climb", not f.riding)
	f.ride(f.ramp_at(2.2 + Floors.LAID_AHEAD) + Vector3.UP, true)
	_t.check("no way back in above the laid planks", not f.riding)
	f.ride(f.ramp_at(1.9) + Vector3.UP, true)
	_t.check("laid planks take the climb up again", f.riding)
	f.ride(f.ramp_at(1.9) + Vector3.RIGHT.rotated(Vector3.UP, 1.9) * 40.0, false)
	f.ride(f.ramp_at(2.9) + Vector3.UP, true)
	_t.check("so do the planks that lie ahead of the last ride", f.riding)
	f = _at_ramp()
	for step in 1 + 8 * hz:
		var angle := lerpf(0.1, Floors.RAMP_ARC - 0.21, step / float(8 * hz))
		f.ride(f.ramp_at(angle) + Vector3.UP, true)
	_t.check("a bottom-to-top ride lands the final hit", f.ride(crest, true))
	var angle_at_hit := Floors.RAMP_ARC - Floors.STRIKE_ARC + 0.001
	for edge in [-6.4, 0.0, 6.4]:
		var side := f.ramp_line.rotated(Vector3.UP, angle_at_hit)
		var rim: Vector3 = f.ramp_at(angle_at_hit) + side * edge
		f.tick(dt, Vector3(rim.x, 0, rim.z))
		var hit := f.ride(rim + Vector3.UP, true)
		_t.check("bolt meets the ball across the crest", hit and f.bolt_at().distance_to(rim + Vector3.UP) < 2.2)
		_t.check("press drives into the fixed seat", f.bolt_at(1.0).is_equal_approx(f.ramp_at(Floors.RAMP_ARC)))


# The ram over the last bolt is what the climb is about. It goes ahead of the ball at first and then stands
# still for at least a second and a half before the fastest ball reaches it.
func _goal_stands(hz: int) -> void:
	var f := _at_ramp()
	var at := 0.0
	var still := 0.0
	var nearest := INF
	var last := Machine.ram_over(f)
	while at < Floors.RAMP_ARC - Floors.STRIKE_ARC:
		at += 30.0 / hz / Floors.radius_at(at)
		f.ride_angle = at
		f.built_angle = at
		var now := Machine.ram_over(f)
		still = still + 1.0 / hz if now.is_equal_approx(last) else 0.0
		if still == 0.0:
			nearest = minf(nearest, now.distance_to(f.ramp_at(at)))
		last = now
	_t.check("the goal stands still long before the ball reaches it", still >= 1.5 and nearest > 12.0, "%.2f s, while it moves never nearer than %.0f m" % [still, nearest])


func _at_ramp() -> Floors:
	var f := Floors.new()
	f.ramp_line = Floors.spoke(2)
	f.descend(3)
	return f


# After 20 idle seconds the arrow must name a leaf, not the drum that hangs on the ball.
func _guide() -> void:
	for k in [1, 2, 3]:
		var f := Floors.new()
		if k > 1:
			f.descend(k - 1)
		var ball := Floors.spoke(1) * 9.0
		for tick in 21 * 60:
			f.tick(1.0 / 60.0, ball)
		_t.check("help comes on floor %d" % k, f.guided)
		_t.eq("the arrow stands on the nearest leaf of floor %d" % k, f.guide_at(), Floors.spoke(1) * Floors.RING)
		f.tick(1.0 / 60.0, Floors.spoke(2) * 9.0)
		_t.eq("the arrow keeps its leaf on floor %d" % k, f.guide_at(), Floors.spoke(1) * Floors.RING)
		f.leaves.fill(Floors.TORN if k > 1 else Floors.CRACK)
		f.leaves[4] = Floors.WHOLE
		_t.check("and never points at finished work on floor %d" % k,
			f.guide_at() == Floors.spoke(4) * Floors.RING if k > 1 else f.guide_at() != Floors.spoke(4) * Floors.RING)


func _marks(hz: int) -> void:
	var f := Floors.new()
	var dt := 1.0 / hz
	var ball := Vector3.FORWARD * 16.0
	var travel := Vector3.RIGHT * 15.0
	for speed: float in [6.0, 14.0, 24.0, 30.0]:
		# Straight on, hands off, across the middle of the deck.
		var g := Floors.new()
		g.next_attack = 1.0
		var at := Vector3(12.0 - speed * 2.0, 0, 4)
		g.hump = Vector3(-6, 0, 0)
		var least := INF
		for tick in 4 * hz:
			at += Vector3.RIGHT * speed * dt
			var cue := g.tick(dt, at, Vector3.RIGHT * speed)
			if cue == "rattle":
				# From the middle of the mark a cruising ball still gets out.
				_t.check("a mark can be left at 14 m/s", Floors.BITE_REACH / 14.0 < Floors.BITE_WARN * 0.5)
			if cue == "bite":
				least = at.distance_to(g.hump)
				break
		_t.check("a ball that only rolls on at %.0f m/s is bitten at %d Hz" % [speed, hz], least < Floors.BITE_REACH, "%.2f m" % least)
	f = Floors.new()
	f.strike(f.target(0), true, 0)
	var bites := []
	var longer := []
	for tick in 20 * hz:
		if f.tick(dt, ball) == "bite":
			bites.append(tick * dt)
			longer.append(BigBlow.longer(f.big))
	_t.near("a cracked floor rests its own time between two sets", bites[3] - bites[2], Floors.BITE_CRACKED + longer[3], 0.03)
	f.descend(1)
	var calls := 0
	for tick in 21 * hz:
		if f.tick(dt, ball) == "guide":
			calls += 1
	_t.eq("one Sort guide after the first 20 seconds", calls, 1)
	f.descend(1)
	for i in 4:
		for tap in 2:
			f.strike(f.target(i), true, 0)
	var jobs := []
	var blows := []
	for tick in 51 * hz:
		var cue := f.tick(dt, ball, travel)
		if cue == "loose":
			jobs.append(f.repaired)
		if cue in ["bite", "fall"]:
			blows.append(tick * dt)
	_t.eq("every repair shakes a slab loose", jobs, [1, 2, 3, 4])
	_t.check("the slab falls where the roll will be", f.debris.distance_to(ball + travel) < Floors.BITE_REACH)
	var gap := INF
	for i in range(1, blows.size()):
		gap = minf(gap, blows[i] - blows[i - 1])
	_t.check("two blows never land together", gap >= Floors.BLOW_GAP, "%.2f s" % gap)


# On the second floor the drum gives the ball room, whatever the ball does, and the five
# lamps say how many leaves are open. --plant-drum-near puts it back on the deck.
func _far_drum(hz: int) -> void:
	var f := Floors.new()
	f.descend(1)
	var dt := 1.0 / hz
	var least := INF
	var crossed := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ball := Vector3.BACK * 10.0
	var travel := Vector3.RIGHT * 26.0
	for tick in 120 * hz:
		if tick % (2 * hz) == 0:
			travel = travel.rotated(Vector3.UP, rng.randf_range(-2.0, 2.0))
		if tick % (15 * hz) < 6 * hz:
			# Six seconds round the bank at full speed, straight at the drum.
			travel = ball.normalized().cross(Vector3.UP) * 26.0
		elif ball.length() > 34.0:
			travel = (-ball).normalized().rotated(Vector3.UP, rng.randf_range(-0.8, 0.8)) * 26.0
		ball = (ball + travel * dt).limit_length(35.0)
		var cue := f.tick(dt, ball, travel)
		if T.plant_active("--plant-drum-near"):
			f.hump = f.hump.normalized() * 20.0
		if tick > 2 * hz:
			least = minf(least, f.hump.distance_to(ball) - Floors.DRUM_SIZE)
		if cue == "rattle":
			var aim := (ball + travel * (Floors.TEETH_WARN + BigBlow.longer(f.big))).limit_length(28.0)
			var off := absf((aim - f.lane_from).cross(f.lane_dir).y)
			crossed = crossed and off < 0.1 and (aim - f.lane_from).dot(f.lane_dir) < f.lane_length
			crossed = crossed and (f.lane_from + f.lane_dir * f.lane_length).length() < 31.0
	_t.check("the drum keeps %d m from the ball at %d Hz" % [Floors.DRUM_CLEAR, hz], least >= Floors.DRUM_CLEAR, "%.2f m" % least)
	_t.check("its teeth reach the ball across the deck", crossed)


func _lamps() -> void:
	var f := Floors.new()
	_t.eq("no lamps to count on the first floor", f.lamps(), 0)
	f.descend(1)
	var seen := []
	for i in 5:
		for tap in 2:
			f.strike(f.target(i), true, 0)
		seen.append(f.lamps())
	_t.eq("one lamp for each open leaf", seen, [1, 2, 3, 4, 5])
	_t.check("five lamps mean the floor can go", f.ready(2))
	for tick in 13 * 60:
		f.tick(1.0 / 60.0, Vector3.BACK * 10.0)
	_t.eq("a patched leaf puts one out", f.lamps(), 4)
	_t.check("and the floor holds again", not f.ready(2))
	f.descend(2)
	f.swept = 3
	_t.eq("the third floor counts fitters thrown out", f.lamps(), 3)


# The closing scene on one clock: every beat once, in order, at any rate; quiet between
# the last bolt and the first knock; a long knock, then one half as long. A knock that never
# comes moves no bolt.
func _finale(hz: int) -> void:
	for answered in [true, false]:
		var scene := Finale.new()
		_t.check("the scene waits for the bolt", not scene.running())
		var beats: Array = []
		var ups := {"long": 0.0, "short": 0.0}
		var quiet := 0.0
		var knocks: Array = []
		var spoke_over := false
		scene.blow(1)
		while scene.clock < 20.0:
			for beat in scene.tick(1.0 / hz):
				beats.append(beat)
				if beat == "knock" and answered:
					knocks = [scene.clock + 0.4, scene.clock + 0.4 + Finale.GAP]
				if beat == "speak":
					spoke_over = scene.hop() > 0.0
			if not knocks.is_empty() and scene.clock >= knocks[0]:
				knocks.pop_front()
				scene.blow(1 if knocks.size() == 1 else 2)
			var up := scene.hop()
			var since := scene.since_knock()
			if since < 0.0:
				quiet = maxf(quiet, up)
			elif since < Finale.GAP - 0.05:
				ups.long = maxf(ups.long, up)
			else:
				ups.short = maxf(ups.short, up)
		_t.eq("each beat once and in order at %d Hz" % hz, beats,
			["win", "go", "place", "knock", "speak", "over"])
		if answered:
			_t.check("two hops, the first high and the second low", ups.long > 0.9 and ups.short > 0.4 and ups.short < ups.long * 0.6, str(ups))
		else:
			_t.check("no knock, no hop: the scene goes on without one", ups.long == 0.0 and ups.short == 0.0, str(ups))
		_t.check("nothing stirs before the knock, and the bolts lie still before the line", quiet == 0.0 and not spoke_over)
	var cut := Finale.new()
	while cut.clock < Finale.KNOCK:
		cut.tick(1.0 / hz)
	var heard := [cut.blow(2), cut.blow(1), cut.blow(1), cut.blow(2), cut.blow(1), cut.blow(2)]
	_t.eq("a knock cut off comes again from its long blow, and ends with one short", heard, [false, true, true, true, false, false])
	_t.check("nothing at all happens for a while before the knock, which comes about seven seconds after the hit",
		Finale.KNOCK - Finale.PLACE >= 1.5 and absf(Finale.KNOCK - 7.0) < 0.5)


# Rolling with the sweep is the way through. Whoever meets the arm otherwise is hit at any
# speed and any clock. --plant-broom-point asks once a tick, as the old rule did.
func _broom(hz: int) -> void:
	var dt := 1.0 / hz
	var missed := []
	for speed: float in [0.0, 8.0, 14.0, 24.0, 30.0, 38.0]:
		for turn: float in [180.0, 135.0, 90.0, 60.0, -90.0, -60.0, -135.0]:
			var f := Floors.new()
			f.descend(2)
			f.age = 5.0
			var meet := 0.4 + 0.5 * dt
			var angle := 1.0 + Floors.BROOM_RATE * meet
			var travel := Vector3.BACK.rotated(Vector3.UP, angle + PI * 0.5 + deg_to_rad(turn)) * speed
			if speed * cos(deg_to_rad(turn)) >= Floors.BROOM_RATE * 16.0:
				continue
			f.broom = 1.0
			var ball := Vector3.BACK.rotated(Vector3.UP, angle) * 16.0 - travel * meet
			f.ball_at = ball
			var hit := false
			for tick in ceili(0.8 * hz):
				ball += travel * dt
				f.tick(dt, ball, travel)
				if T.plant_active("--plant-broom-point"):
					f.ball_at = ball
					hit = hit or absf(ball.rotated(Vector3.UP, -f.broom).x) < 0.25
				else:
					hit = hit or f.brush_hits(ball, travel, 1.0)
			if not hit:
				missed.append([speed, turn])
	_t.check("nobody slips through the broom at %d Hz" % hz, missed.is_empty(), str(missed))
	var g := Floors.new()
	g.descend(2)
	g.age = 5.0
	var arm := Vector3.BACK * 16.0
	g.broom = 0.0
	g.ball_at = arm
	_t.check("the ball that rolls with it is spared", not g.brush_hits(arm, Vector3.RIGHT * 12.5, 1.0) and g.brush_hits(arm, Vector3.RIGHT * 11.0, 1.0))
	_t.check("so is the one that jumps it", not g.brush_hits(arm, Vector3.LEFT * 20.0, 2.1))
	g.age += 1.0
	_t.check("the hub is open ground", not g.brush_hits(Vector3.BACK * 3.0, Vector3.ZERO, 1.0) and g.brush_hits(Vector3.BACK * 5.5, Vector3.ZERO, 1.0))


# A ball the arm has just passed rolls on ahead of it, slower and slower, so the arm is late to catch it. Until then a slab
# comes, or the arm is there within nine seconds. And on every shift, either way round, one slab leaves the next its time.
func _ahead_of_broom(hz: int) -> void:
	var dt := 1.0 / hz
	var alone: Array[String] = []
	var close: Array[String] = []
	var slabs := 0
	for pace: float in [1.0, 0.9, 0.85, 0.8]:
		for direction: float in [1.0, -1.0]:
			for step in 21:
				var speed := 0.5 * step
				var f := Floors.new()
				f.descend(2)
				f.pace = pace
				f.direction = direction
				f.age = 5.0
				f.on_deck = true
				f.stray = 0.0
				f.alone = 0.0
				f.broom = 0.02 * direction
				f.ball_at = Vector3.BACK * 19.0
				var angle := 0.0
				var waited := 0.0
				var since := INF
				var next := TAU
				for tick in 40 * hz:
					# Every ten seconds somebody sets it rolling again.
					var rolls := speed * exp(-0.143 * fposmod(tick * dt, 10.0))
					angle += direction * rolls / 19.0 * dt
					waited += dt
					since += dt
					var at := Vector3.BACK.rotated(Vector3.UP, angle)
					var cue := f.tick(dt, at * 19.0, at.rotated(Vector3.UP, direction * PI * 0.5) * rolls)
					var here := "%.1f m/s, shift %.2f, way %.0f: " % [speed, pace, direction]
					if cue == "loose":
						slabs += 1
						if since < Floors.STRAY_AGAIN * pace:
							close.append(here + "%.1f s" % since)
						since = 0.0
						waited = 0.0
					elif (f.broom - angle) * direction >= next:
						next += TAU
						waited = 0.0
					elif waited > 9.0:
						alone.append(here + "from %.0f s on" % (tick * dt - waited))
						break
	var _a := _t.check("a ball that rolls on ahead of the broom is not left alone at %d Hz" % hz, alone.is_empty() and slabs > 0, ", ".join(alone))
	var _b := _t.check("no slab comes right behind another at %d Hz" % hz, close.is_empty() and slabs > 0, ", ".join(close))
	_working_ahead_of_broom(dt)


# Whoever strikes a plate every three seconds works, and no slab comes for him on the ground the arm sweeps.
func _working_ahead_of_broom(dt: float) -> void:
	var struck := 0
	var early: Array[String] = []
	for pace: float in [1.0, 0.9, 0.8]:
		for direction: float in [1.0, -1.0]:
			for speed: float in [0.0, 3.0, 6.0, 9.0, 12.0]:
				var f := Floors.new()
				f.descend(2)
				f.pace = pace
				f.direction = direction
				f.age = 5.0
				f.on_deck = true
				f.stray = 0.0
				f.alone = 0.0
				f.ball_at = Vector3.BACK * 19.0
				var angle := 0.0
				var since := 0.0
				for tick in roundi(40.0 / dt):
					angle += direction * speed / 19.0 * dt
					since += dt
					var at := Vector3.BACK.rotated(Vector3.UP, angle)
					if since >= 3.0:
						f.leaves.fill(Floors.WHOLE)
						struck += int(f.strike(at * 19.0, true, 0.0))
						since = 0.0
					if f.tick(dt, at * 19.0, at.rotated(Vector3.UP, direction * PI * 0.5) * speed) == "loose":
						early.append("%.0f m/s, shift %.2f, way %.0f: %.1f s after" % [speed, pace, direction, since])
	var _c := _t.check("no slab comes for a ball that works on the plates", early.is_empty() and struck > 300, "%d struck, %s" % [struck, ", ".join(early)])


# The floor is marked before the arm comes to it, on every pass, both ways and on the hardest
# shift. --plant-late-strip marks each strip only when the arm is there.
func _strips(hz: int) -> void:
	for pace: float in [1.0, 0.7]:
		var f := Floors.new()
		f.descend(2)
		f.pace = pace
		var marked := []
		var bare := 0
		var least := INF
		for i in Floors.LEAVES:
			f.strike(Floors.spoke(i) * 18.0, true, 0.0)
		for tick in 20 * hz:
			var cue := f.tick(1.0 / hz, Vector3.BACK * 33.0)
			if cue == "reverse":
				marked.clear()
			for i in 2:
				var strip := f.next_strip()
				if not strip.is_empty():
					strip["since"] = f.age
					marked.append(strip)
			if f.age < Floors.BROOM_START or f.reversing > 0.0:
				continue
			var here := marked.filter(func(s): return f.broom >= minf(s.from, s.to) - 0.001 and f.broom <= maxf(s.from, s.to) + 0.001)
			if here.is_empty():
				bare += 1
			elif not here[0].has("met"):
				here[0]["met"] = true
				least = minf(least, 0.0 if T.plant_active("--plant-late-strip") else f.age - here[0].since)
				_t.check("the strip fills when the arm is there at %d Hz" % hz, absf(f.age - here[0].since - here[0].warn) < 0.05,
					"%.3f against %.3f" % [f.age - here[0].since, here[0].warn])
		_t.check("the arm never sweeps an unmarked floor at %d Hz, pace %.1f" % [hz, pace], bare == 0 and f.direction < 0.0, "%d ticks" % bare)
		_t.check("and the mark is a second old when it comes", least >= 0.9, "%.2f s" % least)


# The planks curl up on the outer side past the foot: nothing for a slow ball in the middle,
# a wall for a fast one. The rule and the ball's floor agree.
func _curl() -> void:
	var f := _at_ramp()
	var out := func(angle: float, off: float) -> float:
		var side := f.ramp_line.rotated(Vector3.UP, angle)
		return f.ramp_surface(f.ramp_at(angle) + side * off) - f.ramp_height(f.ramp_at(angle) + side * off)
	_t.check("the first planks are flat, so anybody rolls on", out.call(0.05, 6.0) == 0.0 and out.call(0.15, 6.0) < 0.02)
	_t.check("the wall stands before a fast ball reaches the bend", out.call(0.6, 6.2) > 2.5, "%.2f" % out.call(0.6, 6.2))
	_t.check("the middle and the inside stay flat", out.call(4.6, 0.0) == 0.0 and out.call(4.6, -6.0) == 0.0)
	_t.check("the outside is a wall in the bend", out.call(4.6, 6.2) > 2.5, "%.2f" % out.call(4.6, 6.2))


# Three slabs on the climb, one for each third, each where the ride is going and each with
# the other side of the planks left open.
func _climb_slabs(hz: int) -> void:
	for speed: float in [14.0, 24.0]:
		var f := _at_ramp()
		var dt := 1.0 / hz
		var a := 0.1
		var thrown := 0
		var caught := 0
		var open := 0
		while a < Floors.RAMP_ARC - 0.2:
			a += speed / Floors.radius_at(a) * dt
			var at := f.ramp_at(a) + f.ramp_line.rotated(Vector3.UP, a) * 2.0
			var roll := f.ramp_line.rotated(Vector3.UP, a + PI * 0.5) * speed
			var cue := f.tick(dt, at * Vector3(1, 0, 1), roll)
			f.ride(at + Vector3.UP, true)
			if cue == "loose":
				thrown += 1
			if cue == "fall":
				var flat := f.debris * Vector3(1, 0, 1)
				caught += int(flat.distance_to(at * Vector3(1, 0, 1)) < Floors.CLIMB_REACH)
				var other := f.ramp_at(f.ramp_angle(f.debris)) - f.ramp_line.rotated(Vector3.UP, f.ramp_angle(f.debris)) * 3.1
				open += int(other.distance_to(f.debris) > Floors.CLIMB_REACH + 1.0)
		_t.eq("a slab for each third of the climb at %.0f m/s, %d Hz" % [speed, hz], thrown, 3)
		_t.check("each lands on a ride that only goes on", caught == 3, "%d of 3" % caught)
		_t.check("and leaves the other side open", open == 3, "%d of 3" % open)


# A harder shift must be felt in this fight too. Every hand it has on the floor does something.
func _dials() -> void:
	var plain := _bitten(Floors.new())
	var quick := Floors.new()
	quick.pace = 0.8
	_t.check("a quicker shift bites sooner", _bitten(quick)[1] < plain[1] - 0.8)
	var short := Floors.new()
	short.warns.bite -= 0.1
	_t.near("a shorter warning", _bitten(short)[0], plain[0] - 0.1, 0.03)
	var twice := Floors.new()
	twice.chain = 1
	var bites := _bitten(twice)
	_t.check("a combo bites twice, never closer than one blow", bites[1] - bites[0] < 3.0 and bites[1] - bites[0] >= Floors.BLOW_GAP, str(bites))
	for holds in [false, true]:
		var f := Floors.new()
		f.descend(1)
		f.patch_holds = holds
		f.patch_time = 6.0
		for tap in 2:
			f.strike(f.target(1), true, 0)
		f.crew_shown = true
		for tick in 7 * 60:
			f.tick(1.0 / 60.0, Vector3.BACK * 10.0)
		_t.eq("a quicker crew closes a leaf in half the time", f.leaves[1], Floors.PATCH)
		f.strike(f.target(1), true, 0)
		_t.eq("a patch %s" % ("that holds takes two hits" if holds else "gives at one hit"), f.leaves[1], Floors.CRACK if holds else Floors.TORN)


func _bitten(f: Floors) -> Array:
	var out := []
	for tick in 20 * 60:
		if f.tick(1.0 / 60.0, Vector3.BACK * 10.0) == "bite":
			out.append(tick / 60.0)
	return out
