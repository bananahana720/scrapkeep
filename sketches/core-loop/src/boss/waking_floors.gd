extends RefCounted

const Rules := preload("res://src/boss/boss_rules.gd")
const Posture := preload("res://src/combat/boss_posture.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const ID_PREFIX := "waking_floor_"
const SPACING := 9.0
const ANTHEM_BPM_DELTA := [0, 10, 20, 20]


const THICKNESS := 0.8
const LEAVES := 6
const RING := 18.0
const ARC := TAU / LEAVES
# A ball rolling on the stick alone settles at 13.5 m/s and must be able to
# work a leaf. Opening the floor asks for more, or for a slam.
const RAM_SPEED := 12.0
const OPEN_SPEED := 14.0
# How long each mark stands. A player who sees it, needs 0.45 s and then only steers is out of it in
# time, from rest and from any roll, with a tenth of a second to spare. The slowest is a ball that
# just rolls: one at rest starts with a burst. waking_way_out_test measures it.
const SPARE := 0.1
const BITE_WARN := 1.28
const TEETH_WARN := 1.1
const SLAB_WARN := 1.28
const CLIMB_WARN := 1.15
const WARNS := {"bite": BITE_WARN, "teeth": TEETH_WARN, "slab": SLAB_WARN, "climb": CLIMB_WARN}
const BROOM_RATE := 14.0 / RING
const BROOM_IN := 5.0
const BROOM_OUT := 27.0
const BROOM_HALF := 1.65
# Its blow ends where its strip ends: a ball that only touches the edge from outside is safe.
const BROOM_ROUND := BROOM_HALF - Tuning.RADIUS
# Its first strip is marked BROOM_LEAD earlier: after the floor has opened, not while it does.
const BROOM_START := 3.25
# The floor ahead of the arm is marked one leaf's width at a time, this long before it comes.
const BROOM_LEAD := 1.2
const BITE_INTERVAL := 6.0
# Once a leaf is cracked the drum has something to guard.
const BITE_CRACKED := 4.5
const BITE_REACH := 5.0
# Every mark lies where the ball will be when the blow lands if the player does
# nothing. Whoever just rolls on is hit. A turn, a jump or a boost gets out.
const LEAD_SPEED := 30.0
# On the second floor the drum rolls round the wall behind the rail. It strikes
# across the deck with a row of teeth and never comes near the ball itself.
const DRUM_RAIL := 40.0
const DRUM_SIZE := 8.2
const DRUM_CLEAR := 6.0
const DRUM_PACE := 0.35
const DRUM_FLEE := 1.25
const DRUM_SHY := 1.0
const LANE_FROM := 30.0
const LANE_PAST := 9.0
const LANE_HALF := 3.0
# One slab for each third of the climb, over the side the ball rides on.
# The last one still lands on the planks for a ball at 30 m/s.
const CLIMB_SLABS := [0.14, 0.38, 0.6]
const CLIMB_REACH := 3.4
# Where no blow of the floor reaches, a slab comes for whoever stays: off the climb on the last floor, and inside or
# outside of the broom on the third. First after a time to read the floor and then this long, and again at this rhythm.
const STRAY_READS := 3.0
const STRAY_AFTER := 6.0
const STRAY_AGAIN := 4.5
# On the last floor nothing else comes for a ball off the climb, so there the first one comes this long after the landing.
const LAST_FIRST := 4.0
# On the ground the broom sweeps, one comes only for a ball it has not passed for this long, and only where neither its
# arm nor a lit strip of it gets within this time.
const STRAY_SWEPT := 5.5
const STRAY_BEFORE_ARM := 4.2
# Only a real ride ends that count: this many metres up by its own rolling, or higher than a blow can throw it.
const RIDE_UP := 1.0
const THROWN_UP := 3.0
const THROWN_FOR := 2.5
# Off the climb a slab comes down where the ball rolls on to. One that sees the mark, and this long after it only steers
# for the climb, is out from under it by STEER_ROOM, and for STEERS_ON more: the blow lasts, and a
# ball may be quicker. If it rolls, its whole way is free from there
# on, and also the way of one that iron stops at once. If it lies still, STEER_LATE before the fall.
const STEERS_AFTER := 0.45
const STEER_LATE := 0.3
const STEER_ROOM := 1.5
# The rim slopes and bends its way: from here out so much more.
const RIM_FROM := 28.0
const RIM_ROOM := 2.0
const ROLLS := 3.0
const STEERS_ON := 0.6
const STILL_UNDER := 3.0
# How a ball rolls on this deck, measured with all three: the push of a held stick, the speed it leads to, and the rim.
const ROLL_TICK := 0.05
const ROLL_PUSH := 34.0
const ROLL_GRIP := 2.6
const ROLL_PACE := 14.0
const ROLL_DRAG := 1.3
# Pushed at least this much, or near ROLL_PACE, it is taken for one whose stick is held. Seen over so many seconds.
const PUSH_LEAST := 1.8
const PUSH_SEEN := 0.1
# A knock is no stick: more than this does not count.
const PUSH_MOST := 40.0
const RIM := 32.4
# Faster than this against the rim it flies for a moment that nobody can foretell, and cannot steer.
const FLIES := 3.0
# So far beside where it rolls on to, and turned this much, a place is tried. Where none leaves room, the mark stands longer.
const STRAY_ASIDE: Array[float] = [1.8, 2.7, 0.6]
const STRAY_TURNS: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]
const STRAY_LONGER: Array[float] = [1.0, 1.15, 1.35, 1.6, 1.9]
# Still none: it looks again this often, and after WAITS_FOR_ROOM one that only leaves room will do.
const LOOKS_AGAIN := 0.1
const WAITS_FOR_ROOM := 0.8
const STRAY_WIDE: Array[float] = [1.8, 2.7, 4.0, 5.5, 7.0, 9.0]
# No slab comes nearer than this to the low edge of the climb.
const STRAY_OFF_FOOT := 0.27
const STRAY_ON_CLIMB := 0.3
# Two big blows never land closer together than this.
const BLOW_GAP := 0.8
# The game takes one big hit in 0.8 s, and a mark is lit for 0.14 s. Blows land further apart
# than both together, so none ever falls that could not hurt.
const LANDING_GAP := 1.0
# How long nothing may be struck before the arrow comes: sooner for whoever has struck nothing yet.
const HELP_FIRST := 10.0
# The entry. It comes up out of the shaft on one of these seats, past the rim and well short of
# the wall, where no leaf, no plank and no ball ever is.
const SEATS := 12
const ENTRY_RADIUS := 42.0
const SEAT_AWAY := 35.0
const RISE_SECONDS := 1.2
const SEAT_DROP := 26.0
const FIRST_AFTER := 5.5
const FIRST_LATEST := 9.0
# Coming in is no blow. Until then a ball rolling over a bolt of the first floor cracks nothing.
const COMING_IN := 3.0
const HELP_AFTER := 20.0
const CALL_SECONDS := 8.0
# Whoever is over the broom when it passes may come down behind it.
const HOP_GRACE := 0.25
const BEND := 1.18
const SEAT_RADIUS := 12.0
const STRIKE_ARC := 0.115
const REVERSE_TIME := 1.5
const TEARS := 5
const FIRST_PASS := 3
const THROWN := 5
const RAMP_WIDTH := 13.0
const RAMP_ARC := TAU * 5.0 / 6.0
const RAMP_HEIGHT := 10.0
const ENTRY := 21.5
const RAMP_STEPS := 48
# How far ahead of the ride its planks already lie. Whoever lands on one of them rides on from there.
const LAID_AHEAD := 1.35
# A jump, even a double one, stays part of the climb.
const RIDE_HEADROOM := 9.0
# Below this angle a ball does not fit under the planks, so the foot is solid.
# Its prow points up the lane and turns a ball aside before the roof closes.
const FOOT_ARC := 1.2
const PROW_ARC := 0.7
const PATCH_SECONDS := 12.0
# The first leaf of a fight is mended in this part of the time, so that every player sees once what
# the crew does. From then on it needs its full time.
const FIRST_PATCH := 0.5
# The crew's carts stand round the leaf they mend and close in on it as the time runs.
const CREW_FAR := 10.0
const CREW_NEAR := 2.4
# A right blow shakes them off for this long.
const SHAKEN := 0.7
# The outer side curls up into a wall and a little over. A slow ball never meets it.
# A fast one lies in it and is carried round the bend. At the foot it already has its full
# height but stands outside of the way in, and closes on it over the first planks: whoever comes
# in at a slant is led round and not let over.
const CURL_IN := 0.0
const CURL_FULL := 0.1
const CURL_WIDE := 6.5
const CURL_CLOSED := 0.55
const CURL_FROM := 2.2
const CURL_RADIUS := 4.2
const CURL_TURN := 2.2

enum { WHOLE, CRACK, TORN, PATCH, OPEN }

var leaves := [WHOLE, WHOLE, WHOLE, WHOLE, WHOLE, WHOLE]
var strikes := {}
var hump := Vector3.FORWARD * 22.0
var brood: Array[Vector3] = []
var repairs: Array[int] = []
var fitted := 0.0
var shaken := 0.0
var broom := 0.0
var swept := 0
var strip_from := 0.0
var reversing := 0.0
var direction := 1.0
var ride_angle := 0.0
var ramp_line := Vector3.BACK
var riding := false
var opening := -1
var guided := false
# A cracked leaf the ball struck again before the machine was there. The machine comes to it.
var called := -1
var called_left := 0.0
# Cracked plates of this floor that had their second blow before the machine was there.
var early := {}
var guide_leaf := -1
var idle := 0.0
var bite_left := 0.0
var debris := Vector3.ZERO
var debris_left := 0.0
var next_attack := 5.0
var landed := -INF
# Where the ball is being pushed to, in m/s each second: a held stick, or none.
var pushed := Vector3.ZERO
var travel_was := Vector3.ZERO
# In the air a ball cannot steer: no slab is thrown at it then.
var aloft := false
# When a slab for a ball off the climb is looked for next, by `age`.
var look_again := -INF
# Where it came up, and since when the player has had it in the picture.
var seat := Vector3.INF
var met_at := -1.0
var glimpsed := false
var at_work := true
var age := 0.0
var ball_at := Vector3.ZERO
var bite_rise := 0.0
var repaired := 0
# The crew has mended a leaf in this fight. It outlasts the floor, not the fight.
var crew_shown := false
var bites := 0
var lane_from := Vector3.ZERO
var lane_dir := Vector3.FORWARD
var lane_length := 0.0
var slab_due := false
var climb_slabs := 0
# How long the ball has been where nothing else comes for it, counted once it has landed on this floor.
var stray := 0.0
var on_deck := false
# When a blow last threw the ball, and how its present stay on the climb began.
var thrown := -INF
var _on_climb := false
var _got_on := 0.0
var _by_blow := false
var _highest := 0.0
# The difficulty's hand on this fight. The boss sets them on entry and on each floor.
var pace := 1.0
var warns := WARNS.duplicate()
# How long the mark that was made last stands.
var warn := BITE_WARN
var chain := 0
var patch_time := PATCH_SECONDS
var patch_holds := false
var _chained := 0
# What else happened on the tick a blow landed. It is told on the next one.
var _owed := ""
var _moved := Vector3.ZERO
var _broom_was := 0.0
var built_angle := 0.0
var last_struck := -1
# When the ball was last above the broom.
var hopped := -INF
var lockout := 0.0

var names: Array
var chunks: int
var shattered := 0
var ignored := 0


func _init(phase_names: Array = Rules.PHASE_NAMES, chunk_count: int = Posture.CHUNKS) -> void:
	names = phase_names.duplicate()
	chunks = chunk_count


func floor_count() -> int:
	return names.size()


func floor_id(k: int) -> String:
	return "%s%d" % [ID_PREFIX, k]


func floor_height(k: int) -> float:
	return float(floor_count() - k + 1) * SPACING


func live(k: int) -> bool:
	return k >= 1 and k <= floor_count() and k > shattered


func live_floors() -> Array[int]:
	var out: Array[int] = []
	for k in range(1, floor_count() + 1):
		if live(k):
			out.append(k)
	return out


func overlays() -> Array:
	var out := []
	for k in range(1, floor_count() + 1):
		out.append({"id": floor_id(k), "height": floor_height(k), "live": live(k)})
	return out


func overlay_height(id: String, ground: float) -> float:
	if not id.begins_with(ID_PREFIX):
		return -INF
	var tail := id.substr(ID_PREFIX.length())
	if not tail.is_valid_int():
		return -INF
	var k := tail.to_int()
	return ground + floor_height(k) if live(k) else -INF


func chunks_shattered(n: int) -> bool:
	if n < shattered:
		ignored += 1
		return false
	shattered = mini(n, chunks)
	return true


func on_posture(chunks_left: int) -> bool:
	return chunks_shattered(chunks - chunks_left)


func current_floor() -> int:
	var open := live_floors()
	return open[0] if not open.is_empty() else 0


func defeated() -> bool:
	return shattered >= chunks


func music_phase() -> int:
	return clampi(shattered + 1, 1, ANTHEM_BPM_DELTA.size())


func phase_name() -> String:
	var k := current_floor()
	if k > 0 and k <= names.size():
		return String(names[k - 1])
	return "Tidy"


func anthem_bpm_delta() -> int:
	return ANTHEM_BPM_DELTA[music_phase() - 1]


static func sector(at: Vector3) -> int:
	return posmod(roundi(atan2(at.x, at.z) / ARC), LEAVES)


static func spoke(i: int) -> Vector3:
	return Vector3(sin(i * ARC), 0.0, cos(i * ARC))


func descend(k: int) -> void:
	chunks_shattered(k)
	age = 0.0
	leaves.fill(WHOLE)
	strikes.clear()
	early.clear()
	repairs.clear()
	brood.clear()
	fitted = 0.0
	shaken = 0.0
	bite_left = 0.0
	debris_left = 0.0
	next_attack = 5.0
	landed = -INF
	look_again = -INF
	bite_rise = 0.0
	bites = 0
	slab_due = false
	climb_slabs = 0
	stray = STRAY_AFTER - LAST_FIRST if current_floor() == 0 else -STRAY_READS
	on_deck = false
	thrown = -INF
	_on_climb = false
	strip_from = broom
	_chained = 0
	_owed = ""
	repaired = 0
	opening = -1
	last_struck = -1
	hopped = -INF
	lockout = 0.0
	_progress()
	if k == 1:
		for i in 3:
			brood.append(Vector3(-3.0 * i, 0, -24))
	elif k == 2:
		hump = _on_rail(Vector3.BACK.signed_angle_to(-ball_at, Vector3.UP) if not ball_at.is_zero_approx() else PI)
		for i in LEAVES:
			brood.append(spoke(i) * RING)


# The first floor goes at its second plate: one is already broken open, this one is cracked.
func _last_plate(i: int) -> bool:
	return leaves[i] == CRACK and leaves.has(TORN)


# A right blow too early. True when the machine will come and make it count.
func call_machine(at: Vector3) -> bool:
	var i := sector(at)
	if current_floor() != 1 or opening >= 0 or at.length() > 29.5 or at.length() < 2.0 or not _last_plate(i) or ready(i):
		return false
	called = i
	called_left = CALL_SECONDS
	early[i] = true
	return true


# How far the work on this floor has come, 0..1.
func floor_share() -> float:
	if opening >= 0:
		return 1.0
	match current_floor():
		1:
			return _first_share()
		2:
			return _second_share()
		3:
			return _third_share()
	return clampf(snappedf(ride_angle / RAMP_ARC, 0.1), 0.0, 1.0) if riding else 0.0


# The bar on the first floor. A crack takes a little, the plate that breaks takes a lot, and a right blow
# before the machine is there takes a sliver. A rest always stays for the blow that opens the floor.
func _first_share() -> float:
	var cracked := leaves.count(CRACK)
	if not leaves.has(TORN):
		return 0.1 + 0.065 * (cracked - 1) if cracked > 0 else 0.0
	return 0.55 + (0.07 + 0.05 * cracked if cracked > 0 else 0.0) + 0.02 * early.size()


# On the second, in the five plates that need least: a crack is one part, breaking one is two, and
# the last part is the blow that opens the floor. What the crew mends goes back.
func _second_share() -> float:
	var each: Array[int] = []
	for state: int in leaves:
		each.append(0 if state == TORN else 2 if state == CRACK or (state == PATCH and not patch_holds) else 3)
	each.sort()
	var left := 1.0
	for i in TEARS:
		left += each[i]
	return 1.0 - left / (3 * TEARS + 1)


# On the third a plate counts the moment it goes, and a crack for a part of that.
func _third_share() -> float:
	var gone := mini(swept, THROWN)
	return 0.9 * (gone + 0.25 * mini(leaves.count(CRACK), THROWN - gone)) / THROWN


func _progress() -> void:
	idle = 0.0
	called = -1
	guided = false
	guide_leaf = -1


static func _on_rail(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, cos(angle)) * DRUM_RAIL


# What the five lamps on the machine count: open leaves, then fitters thrown out.
func lamps() -> int:
	match current_floor():
		2:
			return mini(repairs.size(), TEARS)
		3:
			return mini(swept, THROWN)
	return 0


func target(i: int) -> Vector3:
	return strikes.get(i, spoke(i) * RING)


func ready(i: int) -> bool:
	match current_floor():
		1:
			# It has bitten once before its own floor can go, so nobody leaves here unwarned.
			return landed >= 0.0 and _last_plate(i) and hump.distance_to(target(i)) <= 8.0
		2:
			return leaves[i] == TORN and repairs.size() >= TEARS
		3:
			return swept >= THROWN and leaves[i] == TORN
	return false


# The whole floor is ready to go: one right blow opens it.
func open_now() -> bool:
	return opening < 0 and range(LEAVES).any(ready)


# The leaf whose middle the ball is on, or -1.
func over(at: Vector3) -> int:
	return sector(at) if current_floor() > 0 and at.length() > 2.0 and at.distance_to(target(sector(at))) < 4.0 else -1


# How fast a roll has to be there to count. 0: there is nothing to do there. INF: only a slam counts,
# as on a cracked leaf of the first floor, so a roll of any speed is told no.
func asks_speed(i: int) -> float:
	if opening >= 0 or not _wanted(i) or last_struck == i:
		return 0.0
	if current_floor() == 1 and leaves[i] != WHOLE:
		return INF
	if ready(i):
		return OPEN_SPEED
	return 8.0 if leaves[i] == PATCH and not patch_holds else RAM_SPEED


# A ram crosses a rivet. A slam can land anywhere on a leaf.
func strike(at: Vector3, slam: bool, speed: float) -> bool:
	if opening >= 0 or current_floor() == 0 or at.length() > 29.5 or at.length() < 2.0:
		return false
	var i := sector(at)
	var old: int = leaves[i]
	var ram := speed >= (8.0 if old == PATCH and not patch_holds else RAM_SPEED) and at.distance_to(target(i)) < 4.0
	ram = ram and (current_floor() != 1 or age >= COMING_IN)
	if not slam and (not ram or last_struck == i or lockout > 0.0):
		return false
	# Whoever works on the plates does not stay away from the fight.
	stray = minf(stray, 0.0)
	if ready(i) and (slam or (current_floor() != 1 and speed >= OPEN_SPEED)) and (current_floor() != 1 or hump.distance_to(at) <= 10.0):
		leaves[i] = OPEN
		opening = i
		ramp_line = spoke(i)
	elif old == WHOLE or old == PATCH:
		leaves[i] = TORN if old == PATCH and not patch_holds else CRACK
		strikes[i] = at
	elif old == CRACK and (current_floor() == 2 or (current_floor() == 1 and slam and not leaves.has(TORN))):
		leaves[i] = TORN
	else:
		return false
	if leaves[i] == TORN and current_floor() == 2:
		repairs.append(i)
	last_struck = i
	lockout = 0.6
	if current_floor() == 2:
		# The crew drops everything and starts over. Whoever keeps striking loses no leaf.
		fitted = 0.0
		shaken = SHAKEN
	_progress()
	return true


# How long the crew needs for the leaf in its hands.
func mend_time() -> float:
	return patch_time * (1.0 if crew_shown else FIRST_PATCH)


# How much of that leaf is mended already, 0 to 1.
func patched() -> float:
	return fitted / mend_time()


# The last scene does no work any more, but it still looks for the ball.
func follow(ball: Vector3) -> void:
	ball_at = ball


# Advance mechanical work only. Time cannot open a leaf or finish the ride.
func tick(dt: float, ball: Vector3, travel := Vector3.ZERO) -> String:
	_moved = ball - ball_at
	ball_at = ball
	_broom_was = broom
	bite_rise = maxf(0.0, bite_rise - dt)
	age += dt
	idle += dt
	shaken = maxf(0.0, shaken - dt)
	lockout -= dt
	if last_struck >= 0 and ball.distance_to(target(last_struck)) > 6.0:
		last_struck = -1
	if opening >= 0:
		return ""
	var cue := _owed
	_owed = ""
	called_left -= dt
	if called_left <= 0.0:
		called = -1
	if idle + 0.00001 >= (HELP_FIRST if current_floor() == 1 and strikes.is_empty() else HELP_AFTER) and not guided and (current_floor() != 1 or age + dt < next_attack):
		guided = true
		cue = "guide"
	var k := current_floor()
	if k == 2 and not repairs.is_empty():
		fitted += dt
		for j in brood.size():
			var out := Vector3.BACK.rotated(Vector3.UP, (j + 0.5) * TAU / brood.size())
			var goal := target(repairs.front()) + out * lerpf(CREW_FAR, CREW_NEAR, patched())
			brood[j] = brood[j].move_toward(goal.limit_length(BROOM_OUT), dt * (16.0 if shaken > 0.0 else 8.0))
		if fitted + 0.00001 >= mend_time():
			leaves[repairs.pop_front()] = PATCH
			fitted = 0.0
			repaired += 1
			crew_shown = true
			slab_due = true
			cue = "patch"
	if k == 3 and age >= BROOM_START:
		if reversing > 0.0:
			reversing = maxf(0.0, reversing - dt)
		else:
			cue = _sweep(dt, cue)
	if k == 0:
		return _climb(dt, ball, travel)
	if k == 3:
		var far := Vector2(ball.x, ball.z).length()
		var swept_by := far > BROOM_IN and far < BROOM_OUT
		var was := angle_difference(_broom_was, atan2(ball.x - _moved.x, ball.z - _moved.z))
		var now := angle_difference(broom, atan2(ball.x, ball.z))
		if swept_by and was * now < 0.0 and absf(now) < 0.5:
			stray = minf(stray, 0.0)
		var clear := not swept_by or _arm_reaches(ball + travel.limit_length(LEAD_SPEED) * warns.climb) > STRAY_BEFORE_ARM
		return cue if cue != "" else _stray_slab(dt, ball, travel, clear, STRAY_SWEPT if swept_by else STRAY_AFTER)
	if k == 2:
		_roll_drum(dt, ball)
	if bite_left > 0.0:
		bite_left -= dt
		if bite_left < 0.00001:
			bite_left = 0.0
			landed = age
			bite_rise = 1.0
			_owed = cue
			return "bite"
		return cue
	if debris_left > 0.0:
		debris_left -= dt
		if debris_left < 0.00001:
			debris_left = 0.0
			landed = age
			_owed = cue
			return "fall"
		return cue
	# A cue of this tick is still on its way out. Strike on the next one.
	if cue != "":
		return cue
	var strike_time: float = warns["teeth" if k == 2 else "bite"]
	var going := travel.limit_length(LEAD_SPEED)
	var ahead := ball + going * strike_time
	if k == 1:
		_stalk(dt, ahead.limit_length(26.0))
	if age + minf(strike_time, warns.slab) < landed + LANDING_GAP:
		return cue
	if slab_due and age + warns.slab + BLOW_GAP < next_attack:
		slab_due = false
		warn = warns.slab
		debris = (ball + going * warn).limit_length(28.0)
		debris_left = warn
		return "loose"
	if age + 0.00001 >= next_attack:
		warn = strike_time
		if _chained < chain:
			_chained += 1
			next_attack = age + warn + BLOW_GAP + 0.4
		else:
			_chained = 0
			next_attack = age + (BITE_CRACKED if k == 1 and leaves.has(CRACK) else BITE_INTERVAL) * pace
		bites += 1
		bite_left = warn
		if k == 2:
			_aim_lane(ahead.limit_length(28.0))
		return "rattle"
	return cue


func _sweep(dt: float, cue: String) -> String:
	broom += dt * broom_rate()
	for i in LEAVES:
		# What the bar cannot count any more stays where it is.
		if leaves[i] == CRACK and swept < THROWN and absf(angle_difference(broom, i * ARC)) < 0.055:
			leaves[i] = TORN
			brood[i] = Vector3.ZERO
			swept += 1
			_progress()
			cue = "sweep"
			if swept == FIRST_PASS:
				direction = -1.0
				strip_from = broom
				reversing = REVERSE_TIME
				cue = "reverse"
	return cue


# The slab for a ball that stays where no other blow reaches it.
func _stray_slab(dt: float, ball: Vector3, travel: Vector3, astray: bool, after := STRAY_AFTER) -> String:
	if debris_left > 0.0:
		return _drop_slab(dt)
	if not on_deck:
		return ""
	stray += dt
	pushed = pushed.lerp(((travel - travel_was) / dt).limit_length(PUSH_MOST), minf(1.0, dt / PUSH_SEEN))
	travel_was = travel
	if not astray or stray < after or age + warns.climb < landed + LANDING_GAP or (current_floor() == 0 and boarding(ball, travel)):
		return ""
	if current_floor() == 0:
		if age < look_again:
			return ""
		look_again = age + LOOKS_AGAIN
		if not _beside_climb(ball, travel, stray >= after + WAITS_FOR_ROOM):
			return ""
		look_again = -INF
	else:
		warn = warns.climb
		debris = _beside_broom(ball, travel.limit_length(LEAD_SPEED) * warn)
	stray = STRAY_AFTER - STRAY_AGAIN * pace
	debris_left = warn
	return "loose"


func _drop_slab(dt: float) -> String:
	debris_left -= dt
	if debris_left >= 0.00001:
		return ""
	debris_left = 0.0
	landed = age
	return "fall"


# On its way up the low edge of the climb, there within two seconds.
func boarding(ball: Vector3, travel: Vector3) -> bool:
	for i in 6:
		var at := ball + travel * i * 0.4
		var before := wrapf(ramp_angle(at), -PI, PI)
		if absf(Vector2(at.x, at.z).length() - ENTRY) < RAMP_WIDTH * 0.5 and before > -0.35 and before < 0.3:
			return travel.dot(ramp_line.rotated(Vector3.UP, before + PI * 0.5)) > 2.0
	return false


# Which way a ball on the last floor has to go to get before the climb: round the closed foot, else straight.
# In front of its wall that is outward as well.
func way_to_foot(at: Vector3) -> Vector3:
	var angle := ramp_angle(at)
	var far := Vector2(at.x, at.z).length()
	if angle < FOOT_ARC + PROW_ARC + 0.2 and far > ENTRY:
		var round_it := -ramp_line.rotated(Vector3.UP, angle + PI * 0.5)
		return round_it if far > ENTRY + RAMP_WIDTH * 0.5 + 1.0 else (round_it + ramp_line.rotated(Vector3.UP, angle)).normalized()
	if angle < FOOT_ARC + PROW_ARC + 0.2 and far > 12.0:
		return -ramp_line.rotated(Vector3.UP, angle)
	return ((ramp_line.rotated(Vector3.UP, -0.25) * ENTRY - at) * Vector3(1, 0, 1)).normalized()


# Finds where a slab for a ball off the climb comes down, and how long its mark stands: on the ball if it rolls on or lies
# still, beside it if it steers for the climb. False as long as no place does both. `anywhere` asks only for the second, and
# takes the place nearest to the ball.
func _beside_climb(ball: Vector3, travel: Vector3, anywhere: bool) -> bool:
	if aloft:
		return false
	var nearest := INF if anywhere else STILL_UNDER
	var rolling := Vector2(travel.x, travel.z).length() >= ROLLS
	var found := false
	for longer in STRAY_LONGER:
		var seconds: float = warns.climb * longer
		var on: Vector3 = roll_ahead(ball, travel, seconds, INF)[-1]
		var way := roll_ahead(ball, travel, seconds + STEERS_ON, STEERS_AFTER)
		if way.is_empty():
			continue
		var free := way.slice(roundi((STEERS_AFTER if rolling else seconds - STEER_LATE) / ROLL_TICK))
		if rolling:
			free += roll_ahead(ball, Vector3.ZERO, seconds + STEERS_ON, 0.0).slice(roundi(STEERS_AFTER / ROLL_TICK))
		var room_for := CLIMB_REACH + STEER_ROOM
		if free.any(func(spot: Vector3) -> bool: return spot.length() > RIM_FROM):
			room_for += RIM_ROOM
		var away: Vector3 = on - way[-1]
		away = away.normalized() if away.length() > 0.5 else -way_to_foot(on)
		for aside in STRAY_WIDE if anywhere else STRAY_ASIDE:
			for turn in STRAY_TURNS:
				var at := _off_foot((on + away.rotated(Vector3.UP, turn) * aside).limit_length(30.0), ball)
				var room := INF
				for spot in free:
					room = minf(room, at.distance_to(spot))
				var off := at.distance_to(on)
				if room < room_for or off > nearest:
					continue
				debris = at
				warn = seconds
				if not anywhere:
					return true
				nearest = off
				found = true
		if found:
			return true
	return false


# Where a ball is in every ROLL_TICK of these seconds. It rolls on, and `steers` seconds after now it only steers for the climb.
# Empty if it then runs up the rim.
func roll_ahead(ball: Vector3, travel: Vector3, seconds: float, steers: float) -> Array[Vector3]:
	var at := ball * Vector3(1, 0, 1)
	var rolls := travel.limit_length(LEAD_SPEED) * Vector3(1, 0, 1)
	var on := Vector3.ZERO
	if pushed.length() > PUSH_LEAST:
		on = pushed.normalized()
	elif rolls.length() > ROLL_PACE - 1.0:
		on = rolls.normalized()
	var spots: Array[Vector3] = [at]
	for i in roundi(seconds / ROLL_TICK):
		var push: Vector3 = way_to_foot(at) if i * ROLL_TICK >= steers - 0.001 else on
		rolls += push * clampf(ROLL_GRIP * (ROLL_PACE - rolls.dot(push)), -ROLL_DRAG, ROLL_PUSH) * ROLL_TICK
		at += rolls * ROLL_TICK
		if at.length() > RIM:
			var out := at.normalized()
			var against := rolls.dot(out)
			at = out * RIM
			rolls -= out * maxf(0.0, against)
			if against > FLIES and steers < INF:
				return []
		spots.append(at)
	return spots


# The foot stays free. The slab lands before it, or beside it.
func _off_foot(at: Vector3, ball: Vector3) -> Vector3:
	at.y = 0.0
	var far := at.length()
	var before := wrapf(ramp_angle(at), -PI, PI)
	var edge := RAMP_WIDTH * 0.5 + CLIMB_REACH
	if absf(far - ENTRY) >= edge or before < -STRAY_OFF_FOOT or before > FOOT_ARC + PROW_ARC:
		return at
	if wrapf(ramp_angle(ball), -PI, PI) < 0.0:
		return ramp_line.rotated(Vector3.UP, -STRAY_OFF_FOOT) * far
	return ramp_line.rotated(Vector3.UP, before) * (ENTRY + (edge if ball.length() > ENTRY else -edge))


# In how many seconds the arm of the broom comes to this place.
func _arm_reaches(at: Vector3) -> float:
	return reversing + fposmod((atan2(at.x, at.z) - broom) * direction, TAU) / absf(broom_rate())


# Inside or outside of what the broom sweeps, never on its strips. On the ground between, where the ball will be.
func _beside_broom(ball: Vector3, going: Vector3) -> Vector3:
	if ball.length() < BROOM_IN:
		return (ball + going).limit_length(BROOM_IN - CLIMB_REACH - 0.1)
	if ball.length() < BROOM_OUT:
		return (ball + going).limit_length(BROOM_OUT)
	var turn := ball.cross(going).y / ball.length_squared()
	return ball.normalized().rotated(Vector3.UP, turn) * clampf(ball.length(), BROOM_OUT + CLIMB_REACH + 0.1, 32.0)


# Loose slabs come down where the ride is going. Each covers one side of the planks
# and leaves the other open.
func _climb(dt: float, ball: Vector3, travel: Vector3) -> String:
	if debris_left > 0.0:
		return _drop_slab(dt)
	if not riding:
		_on_climb = false
		return _stray_slab(dt, ball, travel, true)
	if _idles(dt):
		return _slab_on_climb(ball, travel)
	if climb_slabs >= CLIMB_SLABS.size() or ride_angle < CLIMB_SLABS[climb_slabs] * RAMP_ARC or age + warns.climb < landed + LANDING_GAP:
		return ""
	warn = warns.climb
	stray = minf(stray, STRAY_AFTER - STRAY_AGAIN * pace)
	climb_slabs += 1
	var speed := Vector2(travel.x, travel.z).length()
	var there := minf(ride_angle + minf(speed, LEAD_SPEED) * warn / radius_at(ride_angle), RAMP_ARC - 0.5)
	var side := signf(Vector2(ball.x, ball.z).length() - radius_at(ride_angle))
	debris = ramp_at(there) + ramp_line.rotated(Vector3.UP, there) * (3.1 if side == 0.0 else side * 3.1)
	debris_left = warn
	return "loose"


# Whether the ball is on the climb without riding it, for long enough that a slab is due: a blow threw it there, or it
# gains no height. The count that began off the climb goes on.
func _idles(dt: float) -> bool:
	if not _on_climb:
		_on_climb = true
		_got_on = ride_angle
		_highest = ride_angle
		_by_blow = age - thrown < THROWN_FOR
	var gains := ride_angle > _highest
	_highest = maxf(_highest, ride_angle)
	if gains and (ride_angle - _got_on) * RAMP_HEIGHT / RAMP_ARC >= (THROWN_UP if _by_blow else RIDE_UP):
		stray = 0.0
	elif _by_blow or not gains:
		stray += dt
	return stray >= STRAY_AFTER and age + warns.climb >= landed + LANDING_GAP


# Beside the ball on the planks, where it will be, and the other side stays open. Never on the low edge.
func _slab_on_climb(ball: Vector3, travel: Vector3) -> String:
	warn = warns.climb
	stray = STRAY_AFTER - STRAY_AGAIN * pace
	var along := travel.limit_length(LEAD_SPEED).dot(ramp_line.rotated(Vector3.UP, ride_angle + PI * 0.5))
	var there := clampf(ride_angle + along * warn / radius_at(ride_angle), STRAY_ON_CLIMB, RAMP_ARC - 0.5)
	var side := signf(Vector2(ball.x, ball.z).length() - radius_at(ride_angle))
	debris = ramp_at(there) + ramp_line.rotated(Vector3.UP, there) * (3.1 if side == 0.0 else side * 3.1)
	debris_left = warn
	return "loose"


# It comes up ahead of the view: a ball let in from a kept run may fly one way and look another.
# The seat is taken once, the moment the ball comes in, and nothing about the ball or the view changes.
# It keeps its distance from where the ball rolls while it comes up, too.
func arrive(ball: Vector3, travel: Vector3, gaze: Vector3) -> void:
	var way := (gaze * Vector3(1, 0, 1)).normalized()
	var there := ball + travel * Vector3(1, 0, 1) * RISE_SECONDS * 1.15
	var least := INF
	for i in SEATS:
		var place := seat_at(i)
		var to := (place - ball) * Vector3(1, 0, 1)
		if place.distance_to(Geometry3D.get_closest_point_to_segment(place, ball, there)) < SEAT_AWAY:
			continue
		var off := absf(to.signed_angle_to(way, Vector3.UP))
		if off < least:
			least = off
			seat = place
	hump = seat.normalized() * 22.0
	next_attack = FIRST_LATEST
	met_at = -1.0
	glimpsed = false
	at_work = false


static func seat_at(i: int) -> Vector3:
	return Vector3(sin(i * TAU / SEATS), 0.0, cos(i * TAU / SEATS)) * ENTRY_RADIUS


# How far it has come up, 0..1.
func risen() -> float:
	return smoothstep(0.0, RISE_SECONDS, age)


# The player has it in the picture. Its first bite follows a while after that, never at once.
# Whoever saw it come up has met it, though a fast ball may have rolled past before it stood.
func meet() -> void:
	glimpsed = glimpsed or risen() > 0.5
	if met_at < 0.0 and glimpsed and age >= RISE_SECONDS:
		met_at = age
		next_attack = minf(FIRST_LATEST, age + FIRST_AFTER)


# It leaves its seat for its first bite, or earlier for whoever cracks its floor. A ball that only
# rolls over a leaf does not call it, and it always comes up whole first.
func _to_work() -> void:
	at_work = at_work or age >= RISE_SECONDS and (age > next_attack - 1.0 or leaves.has(CRACK))


# The drum under the first floor. It locks its jaws a full second ahead.
func _stalk(dt: float, aim: Vector3) -> void:
	_to_work()
	if called >= 0:
		aim = target(called)
	elif leaves.has(CRACK) and age < next_attack - 1.0:
		if leaves[sector(ball_at)] == CRACK:
			aim = target(sector(ball_at))
		elif guided:
			aim = target(leaves.find(CRACK))
	if bite_rise < 0.6:
		hump = hump.move_toward(aim, dt * (34.0 if age > next_attack - 1.0 else (13.0 if guided or called >= 0 else 4.4)))


# It keeps to the far side of the shaft, where the ball looks at it across the
# deck. When the ball comes round the rim it gives way faster than a ball rolls.
func _roll_drum(dt: float, ball: Vector3) -> void:
	if ball.length() < 4.0:
		return
	var here := atan2(hump.x, hump.z)
	var gap := angle_difference(atan2(ball.x, ball.z), here)
	var pace := 0.0 if bite_left > 0.0 else DRUM_PACE
	if absf(gap) < DRUM_SHY and ball.length() > 18.0:
		pace = DRUM_FLEE
	hump = _on_rail(here + signf(gap) * minf(pace * dt, PI - absf(gap)))


func _aim_lane(at: Vector3) -> void:
	lane_from = hump.normalized() * LANE_FROM
	lane_dir = (at - lane_from).normalized() if at.distance_to(lane_from) > 1.0 else -hump.normalized()
	# As far as the ball and a little past it, but not up the opposite bank.
	var across := -2.0 * lane_from.dot(lane_dir)
	lane_length = clampf(at.distance_to(lane_from) + LANE_PAST, 12.0, maxf(12.0, across))


# The arm sweeps a strip between two ticks and the ball rolls through it in the same
# time. Both are laid into the arm's own frame, so nothing slips through between.
func brush_hits(flat: Vector3, travel: Vector3, clearance: float) -> bool:
	if age < BROOM_START or reversing > 0.0:
		return false
	var along := Vector3(sin(broom), 0, cos(broom))
	# Whoever rolls ahead of it as fast as it sweeps there is never caught. Whoever it catches is hit.
	if travel.dot(along.rotated(Vector3.UP, direction * PI * 0.5)) >= absf(broom_rate()) * flat.length():
		return false
	var to := _by_arm(flat, broom)
	var from := _by_arm(flat - _moved, _broom_was) if _moved.length() < 2.0 else to
	var near := Geometry2D.get_closest_points_between_segments(from, to, Vector2(0, BROOM_IN + BROOM_ROUND), Vector2(0, BROOM_OUT - BROOM_ROUND))
	if near[0].distance_to(near[1]) >= BROOM_HALF:
		return false
	if clearance >= 2.0:
		hopped = age
	return age - hopped > HOP_GRACE


# The next strip the arm is about to sweep, once, when it is due to be marked. Else empty.
func next_strip() -> Dictionary:
	if current_floor() != 3 or opening >= 0:
		return {}
	var rate := absf(broom_rate())
	var wait := maxf(0.0, BROOM_START - age) + reversing + absf(strip_from - broom) / rate
	if wait > BROOM_LEAD:
		return {}
	var from := strip_from
	strip_from += direction * ARC
	return {"from": from, "to": strip_from, "warn": wait, "live": ARC / rate}


# Across the arm and along it.
static func _by_arm(at: Vector3, angle: float) -> Vector2:
	return Vector2(at.rotated(Vector3.UP, -angle).x, at.rotated(Vector3.UP, -angle).z)


# A leaf the player should hit next. The drum follows the ball, so an arrow
# above the drum would only point at the player.
func _wanted(i: int) -> bool:
	match current_floor():
		1:
			return leaves[i] == CRACK or (leaves[i] == WHOLE and not leaves.has(CRACK))
		2:
			return (leaves[i] == TORN) == (repairs.size() >= TEARS)
		3:
			return leaves[i] == (TORN if swept >= THROWN else WHOLE)
	return false


# Keeps its leaf until that one is done, so the arrow never flits about.
func guide_at() -> Vector3:
	if guide_leaf < 0 or not _wanted(guide_leaf):
		guide_leaf = next_leaf()
	return target(guide_leaf) if guide_leaf >= 0 else work_at()


# The leaf nearest to the ball that is worth a hit now, or -1.
func next_leaf() -> int:
	var best := -1
	for i in LEAVES:
		if _wanted(i) and (best < 0 or ball_at.distance_to(target(i)) < ball_at.distance_to(target(best))):
			best = i
	return best


func work_at() -> Vector3:
	if current_floor() == 0:
		return ramp_line * ENTRY
	if current_floor() == 2 and not repairs.is_empty():
		return target(repairs.front())
	if current_floor() == 3:
		return Vector3.BACK.rotated(Vector3.UP, broom) * RING
	return hump


func broom_rate() -> float:
	return BROOM_RATE / pace if direction > 0.0 else -BROOM_RATE * 1.15 / pace


# The far end bends away from the rim so the run-out faces the pit.
static func radius_at(angle: float) -> float:
	var turn := clampf((angle - RAMP_ARC + BEND) / BEND, 0.0, 1.0)
	return lerpf(ENTRY, SEAT_RADIUS, turn * turn)


func ramp_at(angle: float) -> Vector3:
	return ramp_line.rotated(Vector3.UP, angle) * radius_at(angle) + Vector3.UP * RAMP_HEIGHT * angle / RAMP_ARC


func ramp_angle(p: Vector3) -> float:
	return fposmod(atan2(p.x, p.z) - atan2(ramp_line.x, ramp_line.z), TAU)


func ramp_height(p: Vector3) -> float:
	var a := ramp_angle(p)
	if absf(Vector2(p.x, p.z).length() - radius_at(a)) > RAMP_WIDTH * 0.5 or a > RAMP_ARC:
		return 0.0
	return RAMP_HEIGHT * a / RAMP_ARC


# How high the ball's floor really is there, with the wall the planks curl up into.
func ramp_surface(p: Vector3) -> float:
	var h := ramp_height(p)
	if h <= 0.0:
		return 0.0
	var a := ramp_angle(p)
	var x := clampf(Vector2(p.x, p.z).length() - radius_at(a) - curl_from(a), 0.0, CURL_RADIUS * 0.985)
	return h + (CURL_RADIUS - sqrt(CURL_RADIUS * CURL_RADIUS - x * x)) * curl_share(a)


static func curl_share(angle: float) -> float:
	return smoothstep(CURL_IN, CURL_FULL, angle)


# How far outside of the middle of the planks the wall begins to rise.
static func curl_from(angle: float) -> float:
	return lerpf(CURL_WIDE, CURL_FROM, smoothstep(0.0, CURL_CLOSED, angle))


# The press slides across the last plank so even a rider on the outer
# rail hits the bolt. Only the seat is fixed. The ride freezes at impact.
func bolt_at(t := 0.0) -> Vector3:
	var seat := ramp_at(RAMP_ARC)
	var line := smoothstep(RAMP_ARC - 0.82, RAMP_ARC - STRIKE_ARC, ride_angle) if riding else 0.0
	var across := lerpf(SEAT_RADIUS, ball_at.length(), line)
	var held := ramp_line.rotated(Vector3.UP, RAMP_ARC - line * STRIKE_ARC * 0.5) * across
	held.y = RAMP_HEIGHT + 1.8
	return held.lerp(seat, smoothstep(0.0, 0.24, t))


func ride(p: Vector3, grounded: bool) -> bool:
	var h := ramp_height(p)
	if h <= 0.0 or p.y < h - 0.2 or p.y > h + RIDE_HEADROOM:
		riding = false
	elif grounded and (h < 2.0 or ramp_angle(p) <= built_angle + LAID_AHEAD * 0.8):
		riding = true
	if riding:
		ride_angle = ramp_angle(p)
		built_angle = maxf(built_angle, ride_angle)
	return riding and ride_angle > RAMP_ARC - STRIKE_ARC
