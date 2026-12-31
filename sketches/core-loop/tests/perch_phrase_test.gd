# smoke: fixed-fps=90
extends SceneTree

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

const RATES := [60, 90, 120]
const RUN := Vector3.FORWARD * 18.0
const FAR_HOME := Vector3(0.0, 128.0, -5000.0)
const FAR_SPIRE := Vector3(5000.0, 128.0, 0.0)
# The ball that gets out of the way: it reacts after this, steers this far aside at this pull, or brakes at that one.
const REACTS_S := 0.25
const ASIDE_M := 8.0
const STEERS := 18.0
const BRAKES := 15.0

var t: T
var spec := {}


# One floor, one hand, one rolling ball and his phrase. `marks` holds every strike as it was marked.
class Yard:
	extends RefCounted
	var arena := Node3D.new()
	var roller := RelayTest.Roller.new()
	var hand := Hand.new()
	var carry := Strike.new()
	var phrase: Phrase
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
		hand._posture.chunks = left
		hz = rate
		phrase = Phrase.new(hand, carry)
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
	_fetching_four()
	_kept_clear()
	_coming_blow()
	_in_the_relay()
	_shot_through_the_field()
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
		if at - last > 2.5:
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
							yard.phrase._loose(what)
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

	func _init(spec: Dictionary, left: int) -> void:
		yard = Yard.new(spec, left)
		yard.roller.at = OPEN
		yard.roller.travel = Vector3.RIGHT * 8.0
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
			relay.step(1.0 / yard.hz, yard.roller.at)

	func take() -> void:
		yard.roller.at = relay.source
		step(1.0 / yard.hz)
		yard.roller.at = OPEN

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
	field.relay.restore()
	yard.close()


# A jar and a strike are in the air when the bolt goes. A rope is hung on the jar, which a headless game does without.
func _ends(how: String) -> void:
	var summit := Summit.new(spec, 4)
	var yard := summit.yard
	summit.step(2.0)
	summit.take()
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
	var landed := summit.relay.phrase.landed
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
		[premise, gone, summit.relay.phrase.landed - landed, yard.signs.size() - marked, summit.relay.phrase.strikes.size(),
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
