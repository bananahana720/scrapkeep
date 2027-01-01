# smoke: fixed-fps=90
extends SceneTree
# PLANT --plant-calls-in-flight -> [no call begins while the hand flies]
# PLANT --plant-behind-post -> [the post with the bolt never hides the jar]
# PLANT --plant-first-place -> [between the real posts every call hangs its jar]
# PLANT --plant-calls-anyway -> [a jar that is called hangs, however near the end of the way]
# PLANT --plant-forgets -> [the hand that gets up under a call still calls its jar]

# What the hand calls down on the summit, on a flat floor with a ball that rolls straight: the same phrase for the same
# pieces, every strike warned and escapable, the bolt's places kept clear, the jar, and nothing left behind.

const T := preload("res://tests/support/t.gd")
const RelayTest := preload("res://tests/perch_relay_test.gd")
const Hand := preload("res://src/combat/warden.gd")
const Relay := preload("res://src/world/events/perch_relay.gd")
const Phrase := preload("res://src/world/events/perch_phrase.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const Mind := preload("res://src/combat/warden_mind.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Gestures := preload("res://src/presentation/mind_gestures.gd")
const StrikeField := preload("res://src/world/events/strike_field.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const RATES := [60, 90, 120]
const RUN := Vector3.FORWARD * 18.0
const FAR_HOME := Vector3(0.0, 128.0, -5000.0)
const FAR_SPIRE := Vector3(5000.0, 128.0, 0.0)
# The ball that gets out of the way: it reacts after this, steers this far aside at this pull, or brakes at that one.
const REACTS_S := 0.25
const ASIDE_M := 8.0
const STEERS := 18.0
const BRAKES := 15.0
# The ball that leaves the strikes round a hand that gets up: from rest, straight on.
const STARTS := 17.0

var t: T
var spec := {}


# The real hand, with pieces already knocked off it.
class LessHand extends "res://src/combat/warden.gd":
	func leave(chunks: int) -> void:
		_posture.chunks = chunks


# The real phrase, which the check can make call one kind of strike by hand.
class CalledPhrase extends "res://src/world/events/perch_phrase.gd":
	func call_now(what: int) -> void:
		_loose(what)
	func carry(home: Vector3, spire: Vector3, post := Vector3.INF) -> void:
		super(home, spire, Vector3.INF if T.plant_active("--plant-behind-post") else post)
	func _in_sight(ball: Vector3, run: Vector3) -> Vector3:
		return _keep_off[2] if T.plant_active("--plant-first-place") else super(ball, run)
	func _has_room(ball: Vector3) -> bool:
		return T.plant_active("--plant-calls-anyway") or super(ball)
	func shut(at: Vector3) -> void:
		super(at)
		if T.plant_active("--plant-forgets"):
			_calls = []


# Planted fault: a hand that never says it is in flight.
class BlindMind extends "res://src/combat/warden_mind.gd":
	func flying() -> bool:
		return false


# One floor, one hand, one rolling ball and his phrase. `marks` holds every strike as it was marked.
class Yard:
	extends RefCounted
	var arena := Node3D.new()
	var roller := RelayTest.Roller.new()
	var hand := LessHand.new()
	var carry := Strike.new()
	var phrase: CalledPhrase
	var hz: int
	var clock := 0.0
	var what := 0
	var signs: Array[Dictionary] = []
	var marks: Array[Dictionary] = []
	var lands: Array[Dictionary] = []
	var feeds: Array[Array] = []
	var hurts := [0]
	var _seen := {}

	func _init(spec: Dictionary, left: int, rate := 90, run := RUN) -> void:
		(Engine.get_main_loop() as SceneTree).root.add_child(arena)
		arena.add_child(roller)
		roller.at = Vector3(0.0, 129.0, 0.0)
		roller.travel = run
		arena.add_child(hand)
		hand.setup(roller, RelayTest.Ground.new(), arena, func() -> bool: return true, 1.0, spec.duplicate(true))
		hand.set_physics_process(false)
		hand.set_process(false)
		hand.leave(left)
		hz = rate
		phrase = CalledPhrase.new(hand, carry)
		var _a := phrase.called.connect(func(called: int, _since: float) -> void:
			what = called
			signs.append({"what": called, "at": clock}))
		var _b := phrase.struck.connect(func(at: Vector3) -> void: lands.append({"at": at, "clock": clock}))
		var _c := phrase.fed.connect(func(from: Vector3, to: Vector3) -> void: feeds.append([from, to]))
		var _d := hand.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: hurts[0] += 1)

	# Returns the strikes this tick marked.
	func tick() -> Array[Dictionary]:
		clock += 1.0 / hz
		roller.at += roller.travel / hz
		phrase.step(1.0 / hz)
		var fresh: Array[Dictionary] = []
		for strike: Dictionary in phrase.strikes:
			var ring: Telegraph = strike["ring"]
			if not _seen.has(ring.get_instance_id()):
				_seen[ring.get_instance_id()] = true
				var mark := {"what": what, "clock": clock, "at": strike["at"], "ball": roller.at, "ring": ring, "hung": strike["jar"] != null}
				marks.append(mark)
				fresh.append(mark)
		return fresh

	func play(seconds: float) -> void:
		for i: int in roundi(seconds * hz):
			var _fresh := tick()

	func until_hung(age: float) -> Dictionary:
		for i: int in 8 * hz:
			var _fresh := tick()
			var hung := phrase.hanging()
			if not hung.is_empty() and float(hung["age"]) >= age:
				return hung
		return {}

	func close() -> void:
		phrase.clear()
		# Its listeners hold this yard, and the yard holds it.
		for told: Signal in [phrase.called, phrase.struck, phrase.fed]:
			for link: Dictionary in told.get_connections():
				var listener: Callable = link["callable"]
				told.disconnect(listener)
		arena.free()


func _initialize() -> void:
	t = T.new("perch_phrase_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var warden_spec: Dictionary = park["landmark"]["warden"]
	spec = warden_spec.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	for left: int in [4, 3, 2, 1]:
		_phrases(left)
		_ways_out(left)
		_jar(left)
		_gets_up_under_a_call(left)
	_jar_past_the_post()
	_jar_between_the_posts()
	_jar_near_the_end()
	_fetching_four()
	_kept_clear()
	_coming_blow()
	_in_the_relay()
	_shot_through_the_field()
	for hz: int in RATES:
		for left: int in [4, 3, 2, 1]:
			_waits_for_post(left, hz, true)
			if left < 4:
				_waits_for_post(left, hz, false)
		_rammed(hz)
		_gets_up(hz)
	_gets_up_at_every_delivery()
	_hops_bring_none()
	_ground_weapons()
	for how: String in ["delivered", "touched", "lost", "won"]:
		await _ends(how)
	_gestures()
	quit(t.verdict())


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# Two rounds of what is called: each strike's call, its time from the start and where it lies from the ball.
func _said(left: int, hz: int, carrying: bool) -> Array[Array]:
	var yard := Yard.new(spec, left, hz)
	if carrying:
		yard.phrase.carry(FAR_HOME, FAR_SPIRE)
	else:
		var _calls := yard.phrase.fetch(Vector3(0, 128, 5000), FAR_HOME, FAR_SPIRE)
	yard.play(20.0)
	var out: Array[Array] = []
	for mark: Dictionary in yard.marks:
		var fell_at: Vector3 = mark["at"]
		var ball_at: Vector3 = mark["ball"]
		var from := fell_at - ball_at
		out.append([mark["what"], mark["clock"], Vector2(snappedf(from.x, 0.5), snappedf(from.z, 0.5)), mark["hung"]])
	yard.close()
	return out


# The first round ends where the quiet begins.
static func _rounds(said: Array[Array]) -> Array[Array]:
	var out: Array[Array] = []
	var last := -INF
	var began := 0.0
	for row: Array in said:
		var at: float = row[1]
		if at - last > 2.0:
			out.append([])
			began = at
		out[-1].append([row[0], at - began, row[2], row[3]])
		last = at
	return out


static func _alike(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i: int in a.size():
		if a[i][0] != b[i][0] or a[i][2] != b[i][2] or a[i][3] != b[i][3] or absf(float(a[i][1]) - float(b[i][1])) > 0.05:
			return false
	return true


func _phrases(left: int) -> void:
	for carrying: bool in [true, false]:
		if left == 4 and not carrying:
			continue
		var label := "carried" if carrying else "fetched"
		var first: Array = []
		var same := true
		var detail := ""
		for hz: int in [90, 60, 120]:
			var rounds := _rounds(_said(left, hz, carrying))
			if rounds.size() < 2:
				same = false
				detail = "%d rounds at %d" % [rounds.size(), hz]
				break
			if first.is_empty():
				first = rounds[0]
			for round_: int in 2:
				if not _alike(rounds[round_], first):
					same = false
					detail = "%d Hz round %d: %s for %s" % [hz, round_, rounds[round_], first]
		var _a := t.check("%d left, %s: the same phrase twice and at 60, 90 and 120 Hz" % [left, label], same, detail)
		if carrying:
			var opens: bool = not first.is_empty() and first[0][0] == Phrase.JAR and first[0][3]
			var _b := t.check("%d left: the first call on a ball with the bolt is the jar" % left, opens, str(first))


# Where the ball is after `after` seconds if it does this.
static func _goes(ball: Vector3, run: Vector3, does: String, after: float) -> Vector3:
	var at := ball + run * after
	var reacting := maxf(0.0, after - REACTS_S)
	var ahead := run.normalized()
	if does == "brake":
		at -= ahead * 0.5 * BRAKES * reacting * reacting
	elif does != "roll":
		var side := ahead.cross(Vector3.UP) * (1.0 if does == "left" else -1.0)
		at += side * minf(ASIDE_M, 0.5 * STEERS * reacting * reacting)
	return at


# Whether none of these fresh marks lands on a ball that does this from now on.
func _clear_of(yard: Yard, fresh: Array[Dictionary], does: String) -> bool:
	for mark: Dictionary in fresh:
		var ring: Telegraph = mark["ring"]
		var warn := HungLoad.WARN if mark["hung"] else Phrase.WARN
		if ring.contains(_goes(yard.roller.at, yard.roller.travel, does, ceilf(warn * yard.hz - 0.001) / yard.hz)):
			return false
	return true


func _ways_out(left: int) -> void:
	var ways := {Phrase.POINT: ["left", "right"], Phrase.GATE: ["roll"], Phrase.SWEEP: ["brake"], Phrase.JAR: ["roll", "left", "right"]}
	for hz: int in RATES:
		var shortest := INF
		var latest_sign := INF
		var unsigned: Array[String] = []
		var shut: Array[String] = []
		var idle: Array[String] = []
		var struck := 0
		var hit := 0
		var hurt := 0
		for speed: float in ([8.0, 18.0, 30.0] if hz == 90 else [18.0]):
			var yard := Yard.new(spec, left, hz, Vector3.FORWARD * speed)
			yard.phrase.carry(FAR_HOME, FAR_SPIRE)
			var born := {}
			var landed := 0
			for i: int in 14 * hz:
				var fresh := yard.tick()
				while landed < yard.lands.size():
					var land: Dictionary = yard.lands[landed]
					landed += 1
					shortest = minf(shortest, float(land["clock"]) - float(born.get(land["at"], INF)))
				if fresh.is_empty():
					continue
				var what: int = fresh[0]["what"]
				var said: Dictionary = yard.signs[-1] if not yard.signs.is_empty() else {}
				if said.get("what", 0) != what:
					unsigned.append("call %d at %.2f" % [what, yard.clock])
				else:
					latest_sign = minf(latest_sign, yard.clock - float(said["at"]))
				var on_the_line := false
				for mark: Dictionary in fresh:
					born[mark["at"]] = mark["clock"]
					var ring: Telegraph = mark["ring"]
					var lands_in := Phrase.WARN if not mark["hung"] else HungLoad.WARN
					on_the_line = on_the_line or ring.contains(_goes(yard.roller.at, yard.roller.travel, "roll", lands_in))
				if (what == Phrase.POINT or what == Phrase.SWEEP) and not on_the_line:
					idle.append("call %d at %.0f m/s" % [what, speed])
				var tries: Array = ways[what]
				if not tries.any(func(does: String) -> bool: return _clear_of(yard, fresh, does)):
					shut.append("call %d at %.0f m/s, %.2f s" % [what, speed, yard.clock])
			struck += yard.marks.size()
			hit += yard.phrase.hits
			hurt += int(yard.hurts[0])
			yard.close()
		var _a := t.check("%d left, %d Hz: every strike is marked a second or more before it lands" % [left, hz],
			struck > 0 and shortest >= 0.999 and shortest < INF, "shortest %.3f s of %d" % [shortest, struck])
		var _b := t.check("%d left, %d Hz: the hand's sign comes a quarter second or more before its marks" % [left, hz],
			unsigned.is_empty() and latest_sign >= 0.25 and latest_sign < INF, "%.3f s, unsigned %s" % [latest_sign, unsigned])
		var _c := t.eq("%d left, %d Hz: every call leaves its way out" % [left, hz], shut, [])
		var _d := t.check("%d left, %d Hz: a ball that does nothing is hit by every point and sweep" % [left, hz],
			idle.is_empty() and hit > 0 and hurt == hit, "%s, %d hits, %d felt" % [idle, hit, hurt])


# The bolt is taken in passing: the ball runs at the post, a little beside it or straight, and the lens behind it follows.
func _jar_past_the_post() -> void:
	for heading: float in [0.0, 0.5, -0.5, 1.6]:
		for aside: float in [0.0, 3.0]:
			var yard := Yard.new(spec, 4)
			var _taken := yard.carry.take()
			var run := Vector3.FORWARD.rotated(Vector3.UP, heading)
			yard.roller.travel = run * 20.0
			var post := yard.roller.at + run * 9.0 + run.cross(Vector3.UP) * aside
			yard.phrase.carry(FAR_HOME, FAR_SPIRE, post)
			var hung := yard.until_hung(0.0)
			var nearest := INF
			if not hung.is_empty():
				var jar: Vector3 = hung["at"]
				for i: int in 12:
					var lens := yard.roller.at + run * (20.0 * i * 0.15 - 10.0)
					if lens.slide(Vector3.UP).distance_to(post.slide(Vector3.UP)) < 4.0:
						continue
					var past := Geometry3D.get_closest_point_to_segment(post, Vector3(lens.x, post.y, lens.z), Vector3(jar.x, post.y, jar.z))
					nearest = minf(nearest, past.distance_to(post))
			var _a := t.check("the post with the bolt never hides the jar", nearest > 1.8 and nearest < INF, "heading %.1f, %.0f m aside: %.1f m" % [heading, aside, nearest])
			yard.close()


# Between the real posts, taken at any heading: the hand that calls its jar hangs one, away from the spire.
func _jar_between_the_posts() -> void:
	var post := Vector3(39.0, 128.0, 447.5)
	var home := Vector3(-39.0, 128.0, 447.5)
	var spire := Vector3(0.0, 128.0, 470.0)
	var lost: Array[float] = []
	for i: int in 9:
		var heading := deg_to_rad(-80.0 + 20.0 * i)
		var yard := Yard.new(spec, 4)
		var _taken := yard.carry.take()
		var run := Vector3.LEFT.rotated(Vector3.UP, heading)
		yard.roller.travel = run * 20.0
		yard.roller.at = post - run * 4.0
		yard.phrase.carry(home, spire, post)
		if yard.until_hung(0.0).is_empty():
			lost.append(rad_to_deg(heading))
		yard.close()
	var _a := t.eq("between the real posts every call hangs its jar", lost, [])


# So near the place that waits for the bolt that a jar has no room beside the way: none is called.
func _jar_near_the_end() -> void:
	var empty := []
	var called := 0
	for far: float in [4.0, 8.0, 12.0, 16.0, 20.0, 25.0, 60.0]:
		var yard := Yard.new(spec, 4, 90, Vector3.FORWARD * 2.0)
		yard.phrase.carry(yard.roller.at + Vector3.FORWARD * far, FAR_SPIRE)
		yard.play(1.0)
		var jars := yard.signs.filter(func(told: Dictionary) -> bool: return told["what"] == Phrase.JAR).size()
		var hung := yard.marks.filter(func(mark: Dictionary) -> bool: return mark["hung"]).size()
		called += jars
		if jars != hung:
			empty.append([far, jars, hung])
		yard.close()
	var _a := t.check("a jar that is called hangs, however near the end of the way", empty.is_empty() and called > 0, "%s, %d called" % [empty, called])


func _jar(left: int) -> void:
	var yard := Yard.new(spec, left)
	var _taken := yard.carry.take()
	var _burnt := yard.carry.tick_fuse(3.0)
	yard.phrase.carry(FAR_HOME, FAR_SPIRE)
	var hung := yard.until_hung(1.0)
	if not t.check("%d left: a jar hangs" % left, not hung.is_empty()):
		yard.close()
		return
	var at: Vector3 = hung["at"]
	var along := Vector3(0.0, 0.0, 20.0)
	for off: Vector3 in [Vector3.RIGHT * 6.0, Vector3.DOWN * 6.0]:
		yard.phrase.shot("", at + off + along, at + off - along)
	var _a := t.eq("%d left: a shot six metres off the jar does nothing" % left,
		[yard.phrase.jars_shot, yard.phrase.hanging().is_empty(), yard.feeds.size()], [0, false, 0])
	yard.phrase.shot("", at + along, at - along)
	var landed := yard.phrase.landed
	var marked := yard.marks.size()
	var full := yard.carry.seconds_left()
	yard.play(8.0)
	var _b := t.eq("%d left: a shot past the jar ends the phrase" % left,
		[yard.phrase.jars_shot, yard.phrase.landed - landed, yard.marks.size() - marked, yard.phrase.calling()], [1, 0, 0, false])
	var fed_from: Vector3 = yard.feeds[0][0] if yard.feeds.size() == 1 else Vector3.INF
	var fed_right := fed_from.distance_to(at) < 0.01
	var _c := t.check("%d left: and the bolt burns afresh, fed from the jar" % left, full == Strike.FUSE_S and fed_right,
		"%.2f s, %s" % [full, yard.feeds])
	yard.close()


# The hand gets up while the ball has the bolt already: its call goes on, and the bolt's place stays free.
func _gets_up_under_a_call(left: int) -> void:
	var yard := Yard.new(spec, left)
	yard.phrase.carry(FAR_HOME, FAR_SPIRE)
	yard.play(0.3)
	yard.phrase.shut(yard.roller.at)
	var round_him := yard.phrase.strikes.size()
	var hung := yard.until_hung(1.0)
	var _a := t.check("%d left: the hand that gets up under a call still calls its jar" % left, round_him == 3 and not hung.is_empty(),
		"%d strikes round it, jar %s" % [round_him, hung])
	yard.phrase.clear()
	yard.phrase.carry(yard.roller.at, FAR_SPIRE)
	yard.phrase.shut(yard.roller.at)
	var _b := t.eq("%d left: and strikes nothing where the bolt goes" % left, yard.phrase.strikes.size(), 0)
	yard.close()


func _fetching_four() -> void:
	var yard := Yard.new(spec, 4)
	var calls := yard.phrase.fetch(Vector3(0, 128, 5000), FAR_HOME, FAR_SPIRE)
	yard.play(8.0)
	var _a := t.eq("with four pieces nothing falls while the bolt is fetched", [calls, yard.marks.size(), yard.signs.size()], [false, 0, 0])
	yard.close()


# Every call loosed with its aim on, beside and just outside each place to keep.
func _kept_clear() -> void:
	var source := Vector3(0, 128, 0)
	var home := Vector3(120, 128, 0)
	var spire := Vector3(0, 128, 120)
	var places: Array[Vector3] = [source, home, spire]
	for carrying: bool in [true, false]:
		var yard := Yard.new(spec, 3)
		var kept: Array[Vector3] = [home, spire]
		var room: Array[float] = [Phrase.HOME_M, Phrase.SPIRE_M]
		var nearest: Array[float] = [INF, INF]
		if carrying:
			yard.phrase.carry(home, spire)
		else:
			kept = places
			room = [Phrase.HOME_M, Phrase.HOME_M, Phrase.SPIRE_M]
			nearest = [INF, INF, INF]
			var _calls := yard.phrase.fetch(source, home, spire)
		for place: Vector3 in places:
			for heading: int in 2:
				yard.roller.travel = RUN.rotated(Vector3.UP, heading * PI * 0.75)
				for out: float in [0.0, 9.5, 18.0, 20.0, 23.0]:
					for turn: int in 8:
						var aim := place + Vector3.RIGHT.rotated(Vector3.UP, turn * PI * 0.25) * out
						for what: int in [Phrase.POINT, Phrase.GATE, Phrase.SWEEP, Phrase.JAR]:
							yard.roller.at = aim - yard.roller.travel * (0.0 if what == Phrase.JAR else Phrase.WARN) + Vector3.UP
							yard.phrase.call_now(what)
							for strike: Dictionary in yard.phrase.strikes:
								for k: int in kept.size():
									nearest[k] = minf(nearest[k], _flat(strike["at"]).distance_to(_flat(kept[k])))
							yard.phrase.clear()
		var clear := true
		var reached := true
		for k: int in kept.size():
			clear = clear and nearest[k] >= room[k] - 0.001
			reached = reached and nearest[k] < room[k] + 4.0
		var _a := t.check("nothing lands near the bolt's places or the spire, %s" % ("carried" if carrying else "fetched"),
			clear and reached, "nearest %s, room %s" % [nearest, room])
		yard.close()


# At every tick of a straight run: the soonest strike that will hit is the one named, and none while nothing comes near.
func _coming_blow() -> void:
	var hidden: Array[String] = []
	var false_alarms: Array[String] = []
	var named_ticks := 0
	var wrong := 0
	for speed: float in [8.0, 14.0, 18.0, 30.0]:
		for left: int in [4, 3, 2, 1]:
			var yard := Yard.new(spec, left, 90, Vector3.FORWARD * speed)
			if left == 4 and speed == 8.0:
				var _a := t.check("before he calls, no blow is coming", yard.phrase.coming_blow().is_empty())
			yard.phrase.carry(FAR_HOME, FAR_SPIRE)
			var shares := {}
			for i: int in 12 * yard.hz:
				var _fresh := yard.tick()
				var soonest := INF
				var hits := Vector3.INF
				var near := false
				for strike: Dictionary in yard.phrase.strikes:
					var remains: float = float(strike["warn"]) - float(strike["age"])
					var at: Vector3 = strike["at"]
					var miss := (yard.roller.at + yard.roller.travel * remains - at).slide(Vector3.UP).length()
					near = near or miss < Phrase.RADIUS + Phrase.COMES_NEAR + 0.6
					if miss < Phrase.RADIUS - 0.6 and remains < soonest:
						soonest = remains
						hits = at
				var coming := yard.phrase.coming_blow()
				var named: Vector3 = coming.get("at", Vector3.INF)
				if not near and not coming.is_empty():
					false_alarms.append("%.0f m/s %.2f s" % [speed, yard.clock])
				if hits != Vector3.INF:
					named_ticks += 1
					var share: float = coming.get("share", -1.0)
					if named.distance_to(hits) > 0.1 or share < float(shares.get(hits, 0.0)) or share > 1.0:
						wrong += 1
						if hidden.size() < 3:
							hidden.append("%d left, %.0f m/s, %.2f s: hit at %s, named %s" % [left, speed, yard.clock, hits, named])
					if named.distance_to(hits) <= 0.1:
						shares[hits] = share
			yard.close()
	var _b := t.check("coming_blow names the strike that will hit, its share rising", named_ticks > 0 and wrong == 0,
		"%d of %d ticks wrong: %s" % [wrong, named_ticks, hidden])
	var _c := t.eq("and is empty while no strike comes near", false_alarms.size(), 0)


# The real relay on the summit with a hand that has hopped once and left the bolt.
class Summit:
	extends RefCounted
	const CENTER := Vector3(0, 128, 470)
	# A place far from every post.
	const OPEN := Vector3(0, 129, 360)
	var yard: Yard
	var relay := Relay.new()
	var mind: Mind
	var now := 32.5
	var _put := Vector3.ZERO

	func _init(spec: Dictionary, left: int, rate := 90) -> void:
		yard = Yard.new(spec, left, rate)
		yard.roller.at = OPEN
		yard.roller.travel = Vector3.RIGHT * 8.0
		if T.plant_active("--plant-calls-in-flight"):
			var blind := BlindMind.new()
			blind.install(yard.hand)
			yard.hand.mount_driver = blind
		mind = yard.hand.mount_driver
		yard.arena.add_child(relay)
		_put = mind.mount_offset(yard.hand, 30.0)
		relay.start(yard.hand, yard.carry, RelayTest.Bowl.new(), null)
		_put = mind.mount_offset(yard.hand, now)
		var _a := relay.phrase.called.connect(func(called: int, _since: float) -> void:
			yard.signs.append({"what": called, "at": now}))

	# The ball stays where it is put.
	func step(seconds: float) -> void:
		for i: int in roundi(seconds * yard.hz):
			now += 1.0 / yard.hz
			_put = mind.mount_offset(yard.hand, now)
			yard.hand.global_position = yard.hand.home + _put
			relay.step(1.0 / yard.hz, yard.roller.at)

	# The ball stays where it is until the hand is on a post, for at most eight seconds.
	func sits() -> void:
		for i: int in 8 * yard.hz:
			if mind.phase == "perched":
				return
			step(1.0 / yard.hz)

	func take() -> void:
		yard.roller.at = relay.source
		step(1.0 / yard.hz)
		yard.roller.at = OPEN

	# The ball brings the bolt home at this run, this far from the middle of the post, and rolls out of the story.
	func deliver(run := Vector3.ZERO, off := Vector3.ZERO) -> bool:
		yard.roller.travel = run
		yard.roller.at = relay.destination + off + Vector3.UP
		step(1.0 / yard.hz)
		yard.roller.travel = Vector3.ZERO
		yard.roller.at = OPEN
		return yard.carry.seconds_left() == 0.0 and mind.phase == "knocked"

	# Falls to the floor. Where it lies.
	func fall() -> Vector3:
		for i: int in 3 * yard.hz:
			if mind.phase != "knocked":
				break
			step(1.0 / yard.hz)
		return yard.hand.global_position

	# Every strike marked in the next `seconds`, or only the first that come.
	func marked(seconds: float, first := false) -> Array[Dictionary]:
		var seen := {}
		for strike: Dictionary in relay.phrase.strikes:
			var old: Telegraph = strike["ring"]
			seen[old.get_instance_id()] = true
		var out: Array[Dictionary] = []
		for i: int in roundi(seconds * yard.hz):
			step(1.0 / yard.hz)
			for strike: Dictionary in relay.phrase.strikes:
				var ring: Telegraph = strike["ring"]
				if not seen.has(ring.get_instance_id()):
					seen[ring.get_instance_id()] = true
					out.append({"at": strike["at"]})
			if first and not out.is_empty():
				break
		return out

	func close() -> void:
		relay.phrase.clear()
		yard.close()


func _in_the_relay() -> void:
	var four := Summit.new(spec, 4)
	four.step(2.0)
	four.yard.roller.at = four.relay.source + Vector3(0, 1, -30)
	four.step(4.0)
	var _a := t.eq("on the summit too four pieces bring nothing on a ball that fetches",
		[four.relay.phrase.strikes.size(), four.yard.signs.size()], [0, 0])
	var allowed := four.mind.charge_allowed(four.yard.hand)
	four.take()
	four.step(0.2)
	var _b := t.eq("the first call on the ball that takes the bolt is the jar",
		[four.yard.signs[0]["what"] if not four.yard.signs.is_empty() else 0, four.mind.sign_shown], [Phrase.JAR, Phrase.JAR])
	var age := four.mind.sign_age
	four.step(0.5)
	var _c := t.near("his body is told how long ago he began", four.mind.sign_age - age, 0.5, 0.02)
	var _d := t.eq("while he calls he starts no strike of his own", [allowed, four.mind.charge_allowed(four.yard.hand)], [true, false])
	var coming := four.relay.phrase.coming_blow()
	four.yard.roller.travel = Vector3.ZERO
	four.step(0.5)
	four.yard.roller.at = four.relay.phrase.hanging().get("at", Vector3.ZERO)
	var blow := four.yard.hand.coming_blow()
	var _e := t.check("the hand passes on what was called, for the mark at the edge",
		not blow.is_empty() and blow == four.relay.phrase.coming_blow(), "%s, earlier %s" % [blow, coming])
	four.close()
	for left: int in [3, 2, 1]:
		var summit := Summit.new(spec, left)
		summit.step(2.0)
		var source := summit.relay.source
		var home := summit.relay.destination
		var near_bolt := INF
		var near_home := INF
		var near_spire := INF
		var fetched := 0
		var carried := 0
		# Round the bolt without taking it, then round the post with it on the ball, rolling in so the aims cross it.
		for carrying: bool in [false, true]:
			if carrying:
				summit.take()
			var round_of := home if carrying else source
			for i: int in 8 * summit.yard.hz:
				var angle := i * 0.011
				var out := Vector3(cos(angle), 0.0, sin(angle))
				summit.yard.roller.travel = -out * 18.0
				summit.yard.roller.at = round_of + out * (38.0 + 16.0 * sin(i * 0.05)) + Vector3.UP
				summit.step(1.0 / summit.yard.hz)
				for strike: Dictionary in summit.relay.phrase.strikes:
					var at := _flat(strike["at"])
					near_home = minf(near_home, at.distance_to(_flat(home)))
					near_spire = minf(near_spire, at.distance_to(_flat(Summit.CENTER)))
					if carrying:
						carried += 1
					else:
						fetched += 1
						near_bolt = minf(near_bolt, at.distance_to(_flat(source)))
		var _f := t.check("%d left on the summit: strikes fall while fetching and carrying, none on the bolt, post or spire" % left,
			fetched > 0 and carried > 0 and near_bolt >= Phrase.HOME_M and near_home >= Phrase.HOME_M and near_spire >= Phrase.SPIRE_M,
			"%d and %d, nearest %.1f %.1f %.1f" % [fetched, carried, near_bolt, near_home, near_spire])
		summit.close()


# What a fetch and the carry after it bring once the hand has been struck like this while it fell or lay. `who` is the
# hand or another body, `when` "falls", "lies" or "stands".
func _after_blow(hz: int, kind: String, on_hand: bool, when: String) -> Dictionary:
	var summit := Summit.new(spec, 4, hz)
	var yard := summit.yard
	var other := Node3D.new()
	yard.arena.add_child(other)
	var body: Node3D = yard.hand if on_hand else other
	summit.step(2.0)
	summit.take()
	if when == "stands":
		summit.relay.rammed(body, kind, 30.0)
	var down := summit.deliver()
	if when == "falls":
		summit.step(0.4)
		summit.relay.rammed(body, kind, 30.0)
	var _lay := summit.fall()
	if when == "lies":
		summit.step(0.2)
		summit.relay.rammed(body, kind, 30.0)
	# It climbs back, hops on, and the ball comes for the next bolt without taking it.
	summit.step(8.0)
	var source := summit.relay.source
	var out := {"premise": down and source.is_finite() and yard.hand.chunks_left() == 3}
	yard.roller.at = source + Vector3(0.0, 1.0, -30.0)
	var before := yard.signs.size()
	summit.step(5.0)
	out["fetched"] = yard.signs.size() - before
	before = yard.signs.size()
	summit.take()
	summit.step(3.5)
	var calls: Array[int] = []
	for row: Dictionary in yard.signs.slice(before):
		calls.append(row["what"])
	out["carried"] = calls.slice(0, 3)
	# That bolt burns out, and the next fetch is as ever.
	var _burnt := yard.carry.tick_fuse(Strike.FUSE_S + 1.0)
	summit.relay.expire()
	yard.roller.at = summit.relay.source + Vector3(0.0, 1.0, -30.0)
	before = yard.signs.size()
	summit.step(5.0)
	out["again"] = yard.signs.size() - before
	summit.close()
	return out


func _rammed(hz: int) -> void:
	var whole: Array[int] = [Phrase.JAR, Phrase.POINT, Phrase.GATE]
	for when: String in ["falls", "lies"]:
		var got := _after_blow(hz, "ram", true, when)
		var _a := t.eq("%d Hz: a ram while the hand %s silences the fetch, and the next carry is whole" % [hz, when],
			[got["premise"], got["fetched"], got["carried"]], [true, 0, whole])
		var _b := t.check("%d Hz: after that bolt it calls on a fetch again (rammed as it %s)" % [hz, when], int(got["again"]) > 0, str(got))
	for row: Array in [["a ram on the standing hand", "ram", true, "stands"], ["a shot on the falling hand", "shot", true, "falls"],
			["a ram on another enemy while it falls", "ram", false, "falls"]]:
		var got := _after_blow(hz, row[1], row[2], row[3])
		var fetched: int = got["fetched"]
		var _c := t.check("%d Hz: %s silences nothing" % [hz, row[0]], got["premise"] and fetched > 0 and got["carried"] == whole, str(got))


# The strikes round the hand as it gets up: once, with no bolt out, on a ball that stays and not on one that leaves.
func _gets_up(hz: int) -> void:
	for stays: bool in [true, false]:
		var summit := Summit.new(spec, 4, hz)
		var yard := summit.yard
		summit.step(2.0)
		summit.take()
		# A delivery that leaves room for all three, clear of the post and the spire.
		var down := summit.deliver(Vector3.RIGHT * 30.0, Vector3.LEFT * 10.0)
		var lay := summit.fall()
		var marks := summit.marked(Mind.LIE_SECONDS + 0.8, true)
		var mid := Vector3(lay.x, 129.0, lay.z)
		var behind := 0
		var sides := 0
		for mark: Dictionary in marks:
			var from: Vector3 = mark["at"]
			from = (from - mid).slide(Vector3.UP)
			# The ball rests as they are marked, so straight on is the phrase's own: forward.
			behind += int(absf(from.length() - Phrase.BEHIND) < 0.1 and from.z > 0.0)
			sides += int(absf(from.length() - Phrase.ROUND_HIM) < 0.1 and absf(absf(from.x) - Phrase.ROUND_HIM * sin(PI / 3.0)) < 0.1)
		var hurt: int = yard.hurts[0]
		var landed := summit.relay.phrase.landed
		var bolt_out := [false]
		var _heard := summit.relay.phrase.struck.connect(func(_at: Vector3) -> void:
			bolt_out[0] = bolt_out[0] or summit.relay.destination.is_finite())
		for i: int in 2 * hz:
			var since := maxf(0.0, float(i + 1) / hz - REACTS_S)
			yard.roller.travel = Vector3.ZERO
			yard.roller.at = mid if stays else mid + Vector3.FORWARD * 0.5 * STARTS * since * since
			summit.step(1.0 / hz)
		var more := summit.marked(2.0).size()
		if stays:
			var _a := t.eq("%d Hz: as the hand gets up, one strike behind and two to the sides, once" % hz,
				[down, marks.size(), behind, sides, more], [true, 3, 1, 2, 0])
			var _b := t.eq("%d Hz: all three land while no bolt is out" % hz, [summit.relay.phrase.landed - landed, bolt_out[0]], [3, false])
			var _c := t.check("%d Hz: a ball that stays in the middle is hit" % hz, int(yard.hurts[0]) > hurt,
				"%d marks, %d hits" % [marks.size(), int(yard.hurts[0]) - hurt])
		else:
			var _d := t.check("%d Hz: one that starts from rest and goes straight on is not" % hz,
				marks.size() == 3 and int(yard.hurts[0]) == hurt, "%d marks, %d hits" % [marks.size(), int(yard.hurts[0]) - hurt])
		summit.close()


# However the ball comes to the post, all three come.
func _gets_up_at_every_delivery() -> void:
	var short: Array[String] = []
	var tried := 0
	for left: int in [4, 3, 2]:
		for speed: float in [2.0, 18.0, 30.0]:
			for heading: int in 4:
				var summit := Summit.new(spec, left)
				summit.step(2.0)
				summit.take()
				var run := Vector3.RIGHT.rotated(Vector3.UP, heading * PI * 0.5)
				var down := summit.deliver(run * speed, -run * 10.0)
				var lay := summit.fall()
				var count := summit.marked(Mind.LIE_SECONDS + 0.8).size()
				tried += 1
				if not down or count != 3:
					short.append("%d left, %.0f m/s, heading %d: %d, lay %.0f m from the spire" % [left, speed, heading, count,
						_flat(lay).distance_to(_flat(Summit.CENTER))])
				summit.close()
	var _a := t.check("all three come at every delivery", short.is_empty(), "%d of %d short: %s" % [short.size(), tried, short])


func _hops_bring_none() -> void:
	var summit := Summit.new(spec, 3)
	var hops := [0]
	var _a := summit.mind.took_off.connect(func(_from: int, _to: int) -> void: hops[0] += 1)
	var marks := summit.marked(30.0).size()
	var _b := t.check("a hand that hops and flies brings no strikes", int(hops[0]) >= 2 and marks == 0, "%d hops, %d marks" % [hops[0], marks])
	summit.close()


# The ball takes the bolt, or comes for it, while the hand is in flight: nothing is called or marked until it sits, and
# then the phrase starts from its first call, each with its full notice.
func _waits_for_post(left: int, hz: int, carrying: bool) -> void:
	var summit := Summit.new(spec, left, hz)
	var yard := summit.yard
	summit.step(0.2)
	# Read off the phase, which the planted fault leaves true.
	var flew := summit.mind.phase != "perched"
	if carrying:
		summit.take()
	else:
		yard.roller.travel = Vector3.ZERO
		yard.roller.at = summit.relay.source + Vector3(0.0, 1.0, -30.0)
	var calls: Array = (Phrase.CARRY if carrying else Phrase.FETCH)[left]
	var want: Array[int] = []
	for row: Array in calls:
		var what: int = row[1]
		want.append(what)
	var seen := {}
	var signed: Array[float] = []
	var marked: Array[float] = []
	var in_flight := 0
	var waited := 0.0
	var sat := INF
	var told := yard.signs.size()
	for i: int in 12 * hz:
		summit.step(1.0 / hz)
		var flies := summit.mind.phase != "perched"
		if flies:
			waited += 1.0 / hz
		elif sat == INF:
			sat = summit.now
		var fresh := false
		for strike: Dictionary in summit.relay.phrase.strikes:
			var ring: Telegraph = strike["ring"]
			if not seen.has(ring.get_instance_id()):
				seen[ring.get_instance_id()] = true
				fresh = true
		if fresh:
			marked.append(summit.now)
			in_flight += int(flies)
		while told < yard.signs.size():
			signed.append(float(yard.signs[told]["at"]))
			in_flight += int(flies)
			told += 1
		if marked.size() >= want.size():
			break
	var said: Array[int] = []
	for row: Dictionary in yard.signs.slice(yard.signs.size() - signed.size()):
		var what: int = row["what"]
		said.append(what)
	var notices: Array[float] = []
	var short := marked.size() != want.size() or signed.size() < want.size()
	for k: int in mini(marked.size(), signed.size()):
		var notice := marked[k] - signed[k]
		notices.append(snappedf(notice, 0.001))
		short = short or absf(notice - Phrase.TELL_S) > 1.5 / hz
	var label := "%d left, %d Hz, %s in flight" % [left, hz, "the bolt taken" if carrying else "a fetch"]
	var _a := t.check("%s: no call begins while the hand flies" % label, flew and waited > 0.5 and in_flight == 0,
		"flew %.2f s more, %d calls or marks in flight" % [waited, in_flight])
	var _b := t.check("%s: once it sits the phrase begins at once, in order, each with its full notice" % label,
		not signed.is_empty() and signed[0] >= sat - 0.001 and signed[0] - sat <= 2.0 / hz + 0.001
		and said.slice(0, want.size()) == want and not short,
		"sat %.3f, first sign %.3f, said %s of %s, notice %s" % [sat, signed[0] if not signed.is_empty() else -1.0, said, want, notices])
	summit.close()


# A shot along the ground ends under the jar, and these weapons tear it down from there.
func _ground_weapons() -> void:
	for weapon: String in [Weapons.CANNON_LANE, Weapons.STICKY_CHARGE]:
		var summit := Summit.new(spec, 4)
		summit.step(2.0)
		summit.take()
		summit.sits()
		summit.step(1.3)
		var phrase := summit.relay.phrase
		var at: Vector3 = phrase.hanging().get("at", Vector3.ZERO)
		var under := Vector3(at.x, 129.0, at.z)
		var along := Vector3(0.0, 0.0, 20.0)
		phrase.shot("", under + along, under - along)
		phrase.shot(weapon, under + Vector3.RIGHT * 6.0 + along, under + Vector3.RIGHT * 6.0 - along)
		var spared := phrase.jars_shot
		phrase.shot(weapon, under + along, under - along)
		var _a := t.check("%s passing under the jar breaks it, not six metres aside nor another weapon" % weapon,
			at.y > 135.0 and spared == 0 and phrase.jars_shot == 1, "jar at %.1f, %d then %d" % [at.y, spared, phrase.jars_shot])
		summit.close()


# The player's real shots reach the jar through the field that sets the relay up.
func _shot_through_the_field() -> void:
	var yard := Yard.new(spec, 4)
	var world := RelayTest.Summit.new()
	world.flow.warden = yard.hand
	yard.arena.add_child(world.flow.beacon)
	world.player = yard.roller
	yard.arena.add_child(world.events)
	var field := StrikeField.new()
	yard.arena.add_child(field)
	field.setup(world, [])
	var _taken := field.carry.take()
	world.events.warden_engaged.emit(6)
	var phrase: Phrase = field.relay.phrase
	var bolts: Array[Vector3] = []
	var _a := field.relay.bolt.connect(func(_from: Vector3, to: Vector3) -> void: bolts.append(to))
	phrase.carry(FAR_HOME, FAR_SPIRE)
	for i: int in 2 * yard.hz:
		phrase.step(1.0 / yard.hz)
	var at: Vector3 = phrase.hanging().get("at", Vector3.ZERO)
	var _burnt := field.carry.tick_fuse(3.0)
	world.events.shot_fired.emit("", at + Vector3(0, 0, 20), at - Vector3(0, 0, 20))
	var _b := t.eq("a player's shot through the field breaks the jar and the arc is drawn",
		[phrase.jars_shot, field.carry.seconds_left(), bolts], [1, Strike.FUSE_S, [yard.roller.at]])
	var _down := hand_down(yard, field)
	world.events.enemy_struck.emit(yard.hand, "ram", 30.0)
	var _c := t.check("a ram on the falling hand reaches the relay through the field", phrase.dazed)
	field.relay.restore()
	yard.close()


# A delivery by touch, which leaves the hand falling.
static func hand_down(yard: Yard, field: StrikeField) -> bool:
	var mind: Mind = yard.hand.mount_driver
	var _offset := mind.mount_offset(yard.hand, 40.0)
	var _taken := field.carry.take()
	field.relay.touch_hand(yard.roller.at)
	return mind.phase == "knocked"


# A jar and a strike are in the air when the bolt goes. A rope is hung on the jar, which a headless game does without.
func _ends(how: String) -> void:
	var summit := Summit.new(spec, 4)
	var yard := summit.yard
	summit.step(2.0)
	summit.take()
	summit.sits()
	summit.step(1.9)
	var nodes: Array[Node] = []
	var rope := Node3D.new()
	rope.name = "Rope"
	var rings := 0
	for strike: Dictionary in summit.relay.phrase.strikes:
		nodes.append(strike["ring"])
		rings += 1
		if strike["jar"] != null:
			var jar: Node3D = strike["jar"]
			jar.add_child(rope)
			nodes.append(jar)
	var premise := rings >= 2 and rope.get_parent() != null
	var in_air: Array[Vector3] = []
	for strike: Dictionary in summit.relay.phrase.strikes:
		in_air.append(strike["at"])
	var still := [0]
	var _b := summit.relay.phrase.struck.connect(func(at: Vector3) -> void: still[0] += int(at in in_air))
	var marked := yard.signs.size()
	if how == "delivered":
		yard.roller.at = summit.relay.destination
		summit.step(1.0 / yard.hz)
	elif how == "touched":
		summit.relay.touch_hand(yard.roller.at)
	elif how == "lost":
		var _out := yard.carry.tick_fuse(Strike.FUSE_S + 1.0)
		summit.relay.expire()
	else:
		summit.relay.won()
	yard.roller.at = Summit.OPEN
	var gone := how == "won" or yard.carry.seconds_left() == 0.0
	var passed := 0.0
	while passed < HungLoad.WHIP_S + 0.4:
		await process_frame
		passed += root.get_process_delta_time()
		summit.step(1.0 / yard.hz)
	summit.step(3.0)
	var left_over := nodes.filter(func(node: Variant) -> bool: return is_instance_valid(node)).size()
	var _a := t.eq("bolt %s: nothing still lands, and no ring, jar or rope is left" % how,
		[premise, gone, still[0], yard.signs.size() - marked, summit.relay.phrase.strikes.size(),
			left_over, is_instance_valid(rope)], [true, true, 0, 0, 0, 0, false])
	summit.close()


func _gestures() -> void:
	var calls: Array[int] = [Phrase.POINT, Phrase.GATE, Phrase.SWEEP, Phrase.JAR]
	var probes: Array[Vector3] = [Gestures.RIM, Gestures.RIM + Vector3(0, 2, -2)]
	for what: int in calls:
		var still := true
		for age: float in [-0.5, 0.0, Gestures.SECONDS, Gestures.SECONDS + 1.0]:
			still = still and Gestures.body(what, age).is_equal_approx(Transform3D.IDENTITY)
		var turned := 0.0
		var moved := 0.0
		# Every phase of a 60 Hz frame, from before the move to after it.
		for i: int in range(-10, roundi((Gestures.SECONDS + 0.1) * 600.0)):
			var was := Gestures.body(what, i / 600.0)
			var now := Gestures.body(what, i / 600.0 + 1.0 / 60.0)
			turned = maxf(turned, was.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion()))
			for probe: Vector3 in probes:
				moved = maxf(moved, (was * probe).distance_to(now * probe))
		var _a := t.check("call %d: the body is at rest before and after, and never jumps in a frame" % what,
			still and turned < 0.6 and moved < 1.5, "rest %s, %.2f rad, %.2f m" % [still, turned, moved])
	var close_pairs: Array[String] = []
	var snapped_at := Gestures.SNAP_S + Gestures.SNAPPED_S
	for i: int in calls.size():
		for j: int in range(i + 1, calls.size()):
			var a := Gestures.body(calls[i], snapped_at)
			var b := Gestures.body(calls[j], snapped_at)
			var angle := a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())
			var apart := (a * Gestures.RIM).distance_to(b * Gestures.RIM)
			if angle < 0.25 and apart < 0.6:
				close_pairs.append("%d and %d: %.2f rad, %.2f m" % [calls[i], calls[j], angle, apart])
	var _b := t.eq("the four calls differ clearly at the snap", close_pairs, [])
