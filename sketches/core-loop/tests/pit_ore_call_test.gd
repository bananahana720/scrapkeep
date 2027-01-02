extends SceneTree

# The Pit's falling ore with a flat yard and a ball that rolls straight: the roof calls the same phrase every time, the
# second call hangs a load that can be shot and lets its rope go, a slam keeps the beat, and an opening Warden leaves his way free.

const T := preload("res://tests/support/t.gd")
const Ore := preload("res://src/combat/pit_ore_fall.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const WardenBody := preload("res://src/combat/warden.gd")
const WardenSwarm := preload("res://src/combat/warden_swarm.gd")
const PitFight := preload("res://src/combat/pit_fight.gd")

const RATES := [60, 90, 120]
const RUN := Vector3.FORWARD * 18.0
# The phrases that are left: pieces left, phase.
const LEFTS := [[3, Hoist.Phase.SWARM], [2, Hoist.Phase.SWARM], [1, Hoist.Phase.PROP]]


class Flat:
	extends RefCounted

	func height(_x: float, _z: float) -> float:
		return 0.0


class Rig:
	extends Node3D
	var ground := Flat.new()
	# A ramp covers everything to the right of this line.
	var ramp_from := INF

	func make_load(hung := false) -> Node3D:
		var rock := Node3D.new()
		add_child(rock)
		if hung:
			var rope := Node3D.new()
			rope.name = "Rope"
			rock.add_child(rope)
		return rock

	func shatter_rock(rock: Node3D) -> void:
		rock.visible = false

	func beside_ramps(at: Vector3, room: float) -> Vector3:
		return Vector3(minf(at.x, ramp_from - room), at.y, at.z)


class Ball:
	extends RefCounted
	var at := Vector3(0.0, 1.0, 0.0)
	var run := RUN

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return run


class Warden:
	extends RefCounted
	var target := Ball.new()
	# Far down the run, where the ball is going.
	var global_position := Vector3.FORWARD * 2000.0
	var fleet: Object = null
	var kind := ""
	var open := false

	func staggered() -> bool:
		return open

	func deal_big_hit(_push: Vector3) -> bool:
		return true


# One yard, one ball, one roof. `calls` holds every tick that marked something: when, the places and the marks.
class Yard:
	extends RefCounted
	var floor_node := Node3D.new()
	var rig := Rig.new()
	var warden := Warden.new()
	var ore: Ore
	var phase: int
	var hz: int
	var clock := 0.0
	var run_up := false
	# Above 0 the Warden stays this far down the run from the ball.
	var keeps_m := 0.0
	var calls: Array[Dictionary] = []
	var born: Dictionary[Telegraph, float] = {}
	var lived: Array[float] = []

	func _init(left: int, in_phase: int, rate := 90) -> void:
		(Engine.get_main_loop() as SceneTree).root.add_child(floor_node)
		floor_node.add_child(rig)
		phase = in_phase
		hz = rate
		ore = Ore.new(rig, warden)
		ore.pieces = left
		# A slam before the first call brings it at once, so no run waits for it.
		ore.shake()

	func marks() -> Array[Telegraph]:
		var out: Array[Telegraph] = []
		for node: Node in floor_node.get_children():
			if not node is Telegraph:
				continue
			if node.is_queued_for_deletion():
				# No frame runs while a yard plays, so gone marks are taken out here and slow nothing down.
				floor_node.remove_child(node)
			else:
				out.append(node as Telegraph)
		return out

	func tick() -> void:
		clock += 1.0 / hz
		warden.target.at += warden.target.run / hz
		if keeps_m > 0.0:
			warden.global_position = warden.target.at + RUN.normalized() * keeps_m
		ore.step(1.0 / hz, true, phase, run_up)
		var fresh: Array[Telegraph] = []
		var standing := marks()
		for ring: Telegraph in standing:
			if not born.has(ring):
				born[ring] = clock
				fresh.append(ring)
		for ring: Telegraph in born.keys():
			if not ring in standing:
				lived.append(clock - born[ring])
				var _gone := born.erase(ring)
		if fresh.is_empty():
			return
		var places := PackedStringArray()
		for ring: Telegraph in fresh:
			var across := ring.center.x - warden.target.at.x
			var side := "left" if across < 0.0 else "right"
			var _full := places.append("ahead" if absf(across) < 1.0 else side)
		places.sort()
		calls.append({"at": clock, "places": "+".join(places), "rings": fresh, "ball": warden.target.at, "hung": not ore.hanging().is_empty()})

	func play(seconds: float) -> void:
		for i: int in roundi(seconds * hz):
			tick()

	func until(count: int) -> void:
		for i: int in 20 * hz:
			if calls.size() >= count:
				return
			tick()

	# Calls less than two seconds apart are one phrase.
	func phrases() -> Array[Array]:
		var out: Array[Array] = []
		var last := -INF
		for entry: Dictionary in calls:
			var at: float = entry["at"]
			if at - last > 2.0:
				out.append([])
			out[-1].append(entry)
			last = at
		return out

	func close() -> void:
		floor_node.free()


func _initialize() -> void:
	var t := T.new("pit_ore_call_test")
	# The roof asks the tree for the marks that lie, so wait until there is one.
	await process_frame
	for row: Array in LEFTS:
		_phrase(t, row[0], row[1])
	_hung_load(t)
	_on_the_rope(t)
	_slam(t)
	_beside_the_way_to_him(t)
	_always_hangs(t)
	await _way_out(t)
	_weapons(t)
	_slam_after_a_shot(t)
	_quiet_is_never_empty(t)
	_lone_load_off_the_ramp(t)
	_no_lone_load_out_of_place(t)
	_shut_again(t)
	_shut_while_the_roof_rests(t)
	_hit_before_near(t)
	_coming_blow(t)
	_edge_of_the_picture(t)
	_guard(t)
	await _rope(t)
	quit(t.verdict())


func _places(phrase: Array) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in phrase:
		var places: String = entry["places"]
		out.append(places)
	return out


# How many of these marks cover any of these points.
func _covering(rings: Array[Telegraph], points: Array[Vector3]) -> int:
	var count := 0
	for ring: Telegraph in rings:
		for point: Vector3 in points:
			if ring.contains(point):
				count += 1
				break
	return count


func _along(from: Vector3, metres: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for m: int in metres + 1:
		out.append(from + RUN.normalized() * m)
	return out


func _phrase(t: T, left: int, phase: int) -> void:
	var said: Array[Array] = []
	var shortest := INF
	var closed: Array[String] = []
	for hz: int in [60, 90, 120]:
		var yard := Yard.new(left, phase, hz)
		yard.play(14.0)
		var three: Array[Array] = []
		for phrase: Array in yard.phrases().slice(0, 2):
			three.append(_places(phrase))
		said.append(three)
		for seconds: float in yard.lived:
			shortest = minf(shortest, seconds + 1.0 / hz)
		for entry: Dictionary in yard.calls:
			var ball: Vector3 = entry["ball"]
			var aim := ball + RUN * 1.2
			var rings: Array[Telegraph] = entry["rings"]
			var free: Array[float] = []
			for x: float in [-10.5, 0.0, 10.5]:
				if _covering(rings, [aim + Vector3.RIGHT * x]) == 0:
					free.append(x)
			var places: String = entry["places"]
			if free.is_empty() or (places == "left+right" and not 0.0 in free):
				closed.append(places)
		yard.close()
	var first := said[0]
	var same := false
	if first.size() == 2:
		var opening: Array = first[0]
		same = opening.size() > 1 and first[1] == opening
	for other: Array in said:
		same = same and other == first
	var _a := t.check("with %d left the roof calls the same phrase every time, in every run and at 60, 90 and 120 Hz" % left, same, str(said))
	var _b := t.check("with %d left every rock is marked a second or more before it lands" % left, shortest >= 0.999 and shortest < INF, "shortest %.3f s" % shortest)
	var _c := t.eq("with %d left every call leaves a place in reach clear, and a gate the straight line" % left, closed, [])


func _hung_load(t: T) -> void:
	for row: Array in LEFTS:
		var left: int = row[0]
		var other := Yard.new(left, row[1])
		other.play(15.0)
		var phrase := other.phrases()[0]
		var _a := t.eq("with %d left the second call hangs the load" % left, [phrase[0]["hung"], phrase[1]["hung"]], [false, true])
		other.close()
	var usual := Yard.new(2, Hoist.Phase.SWARM)
	usual.play(20.0)
	var phrases := usual.phrases()
	var began: float = phrases[1][0]["at"]
	var ended: float = phrases[0][-1]["at"]
	var pause := began - ended
	usual.close()
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(2)
	yard.play(0.7)
	var hung := yard.ore.hanging()
	var at: Vector3 = hung.get("at", Vector3.ZERO)
	if not t.check("a hanging load says where it is", at.y > 3.0, str(hung)):
		yard.close()
		return
	yard.ore.shot("", at + Vector3(6.0, 0.0, 20.0), at + Vector3(6.0, 0.0, -20.0))
	var _b := t.eq("a shot six metres past the load does nothing", [yard.ore.shot_down, yard.ore.hanging().is_empty()], [0, false])
	# A shot into the ground at the rim of its ring, well under the load.
	var rim := Vector3(at.x + 4.5, 0.0, at.z)
	for hung_ring: Telegraph in yard.marks():
		if Vector2(hung_ring.center.x - at.x, hung_ring.center.z - at.z).length() < 3.0:
			rim = hung_ring.center + Vector3.RIGHT * 4.5
	yard.ore.shot("rapid_laser", rim + Vector3(20.0, 1.0, 0.0), rim)
	var _f := t.eq("nor does a laser shot that lands inside its ring, far under it", [yard.ore.shot_down, yard.ore.hanging().is_empty()], [0, false])
	var before := yard.marks().size()
	var down := yard.ore.landed
	yard.ore.shot("", at + Vector3(0.0, 0.0, 20.0), at + Vector3(0.0, 0.0, -20.0))
	var shot_at := yard.clock
	var others := yard.marks().size()
	var _c := t.eq("a shot through it breaks it up", [yard.ore.shot_down, yard.ore.hanging().is_empty(), before - others], [1, true, 1])
	yard.play(2.0)
	var _d := t.eq("and it never lands", yard.ore.landed - down, others)
	# The load that hangs alone in the quiet is the third call, the next phrase the fourth.
	yard.until(4)
	var next: float = yard.calls[-1]["at"]
	var silent := next - shot_at
	var _e := t.check("and the phrase stops for longer than the usual pause", yard.calls.size() == 4 and silent > pause + 1.0, "quiet %.2f s, usual %.2f s" % [silent, pause])
	yard.close()


func _slam(t: T) -> void:
	var sizes: Dictionary[int, int] = {3: 3, 2: 4, 1: 5}
	for row: Array in LEFTS:
		var left: int = row[0]
		var beats: Array[Array] = []
		for slams: bool in [false, true]:
			var yard := Yard.new(left, row[1])
			yard.until(1)
			for k: int in range(1, sizes[left]):
				if slams:
					yard.ore.shake()
				yard.until(k + 1)
			var beat: Array[Array] = []
			for entry: Dictionary in yard.calls:
				var at: float = entry["at"]
				beat.append([snappedf(at, 0.001), entry["places"]])
			beats.append(beat)
			yard.close()
		var _a := t.eq("with %d left a slam in the middle of a phrase keeps its beat" % left, beats[1], beats[0])


func _guard(t: T) -> void:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(1)
	var ball := yard.warden.target.at
	yard.warden.global_position = ball + RUN.normalized() * 40.0
	var stood := _covering(yard.marks(), _along(ball, 40))
	yard.warden.open = true
	yard.ore.step(0.001, true, yard.phase)
	var still := _covering(yard.marks(), _along(ball, 40))
	var _a := t.check("when the Warden opens, the marks on the way to him go", stood > 0 and still == 0, "%d before, %d after" % [stood, still])
	yard.close()


# Frames until this much of the game's own time has passed: the rope's tween runs on it.
func _frames(seconds: float) -> void:
	var passed := 0.0
	# Run fast, so the wait costs little of the test's own time.
	Engine.time_scale = 8.0
	while passed < seconds:
		await process_frame
		passed += root.get_process_delta_time()


# The whole time on the rope: no jump in its height, and long enough where a shot can reach it.
func _on_the_rope(t: T) -> void:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(2)
	var ropes := yard.rig.find_children("Rope", "Node3D", true, false)
	var rope: Node3D = ropes[0] as Node3D if ropes.size() == 1 else null
	var last: Vector3 = yard.ore.hanging().get("at", Vector3.ZERO)
	var jump := 0.0
	var held := 0.0
	for i: int in 3 * yard.hz:
		yard.tick()
		var hung := yard.ore.hanging()
		if hung.is_empty():
			break
		var now: Vector3 = hung["at"]
		jump = maxf(jump, absf(now.y - last.y))
		last = now
		if rope != null and rope.get_parent() != yard.rig and now.y > 7.0 and now.y < 13.0:
			held += 1.0 / yard.hz
	var _a := t.check("a hanging load's height never jumps in one tick", last.y > 0.0 and jump <= 8.0, "%.2f m" % jump)
	var _b := t.check("it stays on its rope within reach for a second or more", held >= 1.0, "%.2f s" % held)
	yard.close()
	Engine.time_scale = 1.0


# Once the bucket is shot its rope goes up and away.
func _rope(t: T) -> void:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(2)
	yard.play(0.7)
	var last: Vector3 = yard.ore.hanging().get("at", Vector3.ZERO)
	# The frame after a long stretch of work is a long one: let it pass before the tween starts.
	await process_frame
	await process_frame
	var ropes := yard.rig.find_children("Rope", "Node3D", true, false)
	yard.ore.shot("", last + Vector3(0.0, 0.0, 20.0), last + Vector3(0.0, 0.0, -20.0))
	var rope: Node3D = ropes[0] as Node3D if ropes.size() == 1 else null
	var left_behind := rope != null and rope.get_parent() == yard.rig
	var from := rope.global_position.y if rope != null else 0.0
	await _frames(0.5)
	var rose := rope.global_position.y - from if is_instance_valid(rope) else 0.0
	await _frames(1.0)
	var gone := not is_instance_valid(rope)
	var _b := t.check("a shot bucket leaves its rope, which goes up and is gone within 1.5 s",
		left_behind and rose > 0.5 and gone, "left %s, rose %.2f m, gone %s" % [left_behind, rose, gone])
	yard.close()


func _beside_the_way_to_him(t: T) -> void:
	for metres: int in [20, 40, 80, 200]:
		var yard := Yard.new(2, Hoist.Phase.SWARM)
		yard.keeps_m = metres
		yard.until(2)
		var entry := yard.calls[1]
		var rings: Array[Telegraph] = entry["rings"]
		var ball: Vector3 = entry["ball"]
		var along := (rings[0].center - ball).dot(RUN.normalized())
		var hit := _covering(rings, _along(ball, metres))
		var _a := t.check("with him %d m off the hung load's mark is beside the way to him, 14 to 28 m along it" % metres,
			entry["hung"] and rings.size() == 1 and hit == 0 and along >= 13.8 and along <= 28.2, "%.1f m along, %d on the way" % [along, hit])
		yard.close()


# Where the roof says the next blow comes, INF while it says none. A share outside 0 to 1 counts as none.
func _warned(coming: Dictionary) -> Vector3:
	var share: float = coming.get("share", -1.0)
	var at: Vector3 = coming.get("at", Vector3.INF)
	return at if share >= 0.0 and share <= 1.0 else Vector3.INF


func _coming_blow(t: T) -> void:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	var _a := t.check("before the roof calls, no blow is coming", yard.ore.coming_blow().is_empty())
	yard.until(1)
	var ahead := Vector3.INF
	var rings: Array[Telegraph] = yard.calls[0]["rings"]
	for ring: Telegraph in rings:
		if absf(ring.center.x - yard.warden.target.at.x) < 1.0:
			ahead = ring.center
	var early: float = yard.ore.coming_blow().get("share", -1.0)
	yard.play(0.3)
	var coming := yard.ore.coming_blow()
	var later: float = coming.get("share", -1.0)
	var named := _warned(coming)
	var _b := t.check("the load ahead of a rolling ball is named, and its share rises",
		named.distance_to(ahead) < 0.5 and early >= 0.0 and later > early, "%s for %s, %.2f then %.2f" % [named, ahead, early, later])
	yard.warden.target.at.x += 40.0
	var aside := yard.ore.coming_blow()
	yard.warden.target.at.x -= 40.0
	var _c := t.check("a ball that will miss every load is warned of none", aside.is_empty(), str(aside))
	var hit := yard.ore.hits
	yard.play(1.0)
	var _d := t.check("and once that load has landed on it, none, though the hung one is still up",
		yard.ore.hits == hit + 1 and not yard.ore.hanging().is_empty() and yard.ore.coming_blow().is_empty(),
		"%d hits, %s" % [yard.ore.hits - hit, yard.ore.coming_blow()])
	yard.close()


class Flow:
	extends RefCounted
	var warden: WardenBody

	func state_name() -> String:
		return "fight"

	func in_play() -> bool:
		return true


class Context:
	extends RefCounted
	var boss: Object = null


class Lens:
	extends RefCounted
	var cam := Camera3D.new()


class Player:
	extends RefCounted
	var ball: Ball

	func shown_position() -> Vector3:
		return ball.at

	func planar_velocity() -> Vector3:
		return RUN


class Game:
	extends RefCounted
	var ctx := Context.new()
	var flow := Flow.new()
	var camera := Lens.new()
	var player := Player.new()


func _blows(marks: Array[Dictionary]) -> Array[Dictionary]:
	return marks.filter(func(mark: Dictionary) -> bool: return mark.get("head", "") == EdgeMarkers.BLOW)


# The real marker code, Warden, his Pit driver and the roof, with only the game round them a stand-in.
func _edge_of_the_picture(t: T) -> void:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(1)
	var driver := WardenSwarm.new()
	driver.pit = PitFight.new()
	driver.pit.ore = yard.ore
	var warden := WardenBody.new()
	warden.mount_driver = driver
	var game := Game.new()
	game.flow.warden = warden
	game.player.ball = yard.warden.target
	var markers := EdgeMarkers.new()
	markers.game = game
	markers.engaged = true
	# The lens looks back up the run, so the load ahead of the ball is behind it.
	var cam := game.camera.cam
	yard.floor_node.add_child(cam)
	cam.global_position = yard.warden.target.at + Vector3.UP * 5.0
	cam.rotation.y = PI
	var said := _warned(warden.coming_blow())
	var _a := t.check("the Warden hands on the roof's next blow", said != Vector3.INF and said == _warned(yard.ore.coming_blow()), str(said))
	var drawn := _blows(markers.markers(Vector2(1152.0, 648.0)))
	var _b := t.check("and in the Pit, no boss arena, one arrow at the edge of the picture warns of it", drawn.size() == 1, str(drawn))
	markers.free()
	warden.free()
	yard.close()


# Whatever the pieces left, the pace, where he stands and which way the ball rolls, the second call hangs a bucket.
func _always_hangs(t: T) -> void:
	var missing: Array[String] = []
	var crowded: Array[String] = []
	var in_the_way: Array[String] = []
	var runs := 0
	for row: Array in LEFTS:
		var left: int = row[0]
		for speed: float in [3.0, 12.0, 18.0, 24.0, 28.0]:
			for metres: float in [15.0, 20.0, 25.0, 30.0, 40.0]:
				for degrees: float in [0.0, 45.0, 90.0, 180.0]:
					var yard := Yard.new(left, row[1])
					var ball := yard.warden.target
					ball.run = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(degrees)) * speed
					# Two long steps: the first call, then the second.
					for delta: float in [1.0, 0.8 if left == 1 else 0.9]:
						ball.at += ball.run * delta
						yard.warden.global_position = ball.at + Vector3.FORWARD * metres
						if delta < 1.0:
							_stand_and_hang(yard, delta, metres, "%d left, %d m/s, %d m, %d deg" % [left, speed, metres, degrees], missing, crowded, in_the_way)
						else:
							yard.ore.step(delta, true, yard.phase)
					runs += 1
					yard.close()
	var _a := t.check("the second call always hangs a bucket", missing.is_empty() and runs == 300, "%d of %d without: %s" % [missing.size(), runs, str(missing.slice(0, 3))])
	var _b := t.check("and its mark never overlaps one that stands", crowded.is_empty(), "%d: %s" % [crowded.size(), str(crowded.slice(0, 3))])
	var _c := t.check("and never lies on the straight way to him", in_the_way.is_empty(), "%d: %s" % [in_the_way.size(), str(in_the_way.slice(0, 3))])


func _stand_and_hang(yard: Yard, delta: float, metres: float, row: String, missing: Array[String], crowded: Array[String], in_the_way: Array[String]) -> void:
	var stood := yard.marks()
	yard.ore.step(delta, true, yard.phase)
	var hung: Array[Telegraph] = []
	for ring: Telegraph in yard.marks():
		if not ring in stood:
			hung.append(ring)
	if hung.size() != 1 or yard.ore.hanging().is_empty():
		missing.append(row)
		return
	var at := hung[0].center
	for ring: Telegraph in stood:
		if Vector2(ring.center.x - at.x, ring.center.z - at.z).length() < 2.0 * Ore.RADIUS - 0.01:
			crowded.append(row)
	var ball := yard.warden.target.at
	var nearest := Geometry3D.get_closest_point_to_segment(at, ball, ball + Vector3.FORWARD * metres)
	if Vector2(nearest.x - at.x, nearest.z - at.z).length() <= Ore.RADIUS:
		in_the_way.append(row)


# Where a ball that steers with `push` is after `seconds`.
func _rolled(ball: Ball, push: Vector3, seconds: float) -> Vector3:
	return ball.at + ball.run * seconds + push * 0.5 * seconds * seconds


# A ball that sees a mark 0.25 s after it shows and steers with 17 m/s2 gets out from under every one. It rolls its own
# way, seeded, until a mark asks for another.
func _way_out(t: T) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var pushes: Array[Vector3] = [Vector3.ZERO]
	for k: int in 16:
		pushes.append(Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0) * 17.0)
	var landed := 0
	var hits := 0
	for row: Array in LEFTS:
		var yard := Yard.new(row[0], row[1], 20)
		var ball := yard.warden.target
		var seen: Dictionary[Telegraph, float] = {}
		var wish := Vector3.FORWARD * 18.0
		var ticks := 0
		while yard.ore.landed < 100 and ticks < 6000:
			ticks += 1
			if ticks % 40 == 1:
				wish = Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU) * dice.randf_range(3.0, 28.0)
			var known: Array[Telegraph] = []
			for ring: Telegraph in yard.marks():
				var age: float = seen.get(ring, 0.0)
				seen[ring] = age + 1.0 / yard.hz
				if age >= 0.25 and ring.remaining_warn() > 0.0:
					known.append(ring)
			var push := (wish - ball.run).limit_length(17.0)
			if not known.is_empty():
				var best := -INF
				var wanted := push
				for one: Vector3 in [wanted] + pushes:
					var room := INF
					for ring: Telegraph in known:
						var at := _rolled(ball, one, ring.remaining_warn())
						room = minf(room, Vector2(at.x - ring.center.x, at.z - ring.center.z).length() - Ore.RADIUS)
					# Any way with half a metre to spare will do, the ball's own first.
					if minf(room, 0.5) > best:
						best = minf(room, 0.5)
						push = one
			ball.at = _rolled(ball, push, 1.0 / yard.hz)
			ball.run += push / yard.hz
			# The tick moves the ball by its speed; it has moved already.
			ball.at -= ball.run / yard.hz
			yard.tick()
			if ticks % 60 == 0:
				await process_frame
		landed += yard.ore.landed
		hits += yard.ore.hits
		yard.close()
	var _a := t.check("a ball that sees a mark late and steers can always get out from under", landed >= 300 and hits == 0, "%d hits in %d landings" % [hits, landed])


func _hung_yard() -> Yard:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(2)
	yard.play(0.7)
	return yard


# A lane along the ground, `aside` metres beside the point under the bucket.
func _lane(yard: Yard, weapon: String, aside: float) -> int:
	var at: Vector3 = yard.ore.hanging().get("at", Vector3.ZERO)
	var under := Vector3(at.x + aside, 0.5, at.z)
	yard.ore.shot(weapon, under + Vector3.BACK * 20.0, under + Vector3.FORWARD * 20.0)
	return yard.ore.shot_down


func _weapons(t: T) -> void:
	for weapon: String in ["cannon_lane", "sticky_charge"]:
		var lanes := _hung_yard()
		var wide := _lane(lanes, weapon, 6.0)
		var under := _lane(lanes, weapon, 2.5)
		var _a := t.eq("%s along the ground breaks the bucket it passes under, not one 6 m aside" % weapon, [wide, under], [0, 1])
		lanes.close()
	var yard := _hung_yard()
	var _b := t.eq("a laser along the ground under it does nothing", _lane(yard, "rapid_laser", 0.0), 0)
	yard.close()


func _slam_after_a_shot(t: T) -> void:
	var quiet: Array[float] = []
	var after := 0.0
	for slams: bool in [false, true]:
		var yard := _hung_yard()
		var _down := _lane(yard, "cannon_lane", 0.0)
		var shot_at := yard.clock
		if slams:
			yard.ore.shake()
		yard.play(2.0)
		if slams:
			yard.ore.shake()
		yard.until(4)
		var next: float = yard.calls[-1]["at"]
		quiet.append(snappedf(next - shot_at, 0.001))
		if slams:
			# The phrase that follows, its four calls, and a slam in the quiet after it.
			yard.until(7)
			yard.play(1.5)
			var slammed := yard.clock
			yard.ore.shake()
			yard.until(8)
			var soon: float = yard.calls[-1]["at"]
			after = soon - slammed
		yard.close()
	var _a := t.check("a slam does not shorten the quiet a shot has earned", quiet[1] == quiet[0] and quiet[0] > 6.0, "%s s" % str(quiet))
	var _b := t.check("and still shortens the quiet after the next phrase", after > 0.9 and after < 1.1, "%.2f s after the slam" % after)


# Between two rocks of the first piece, and in the quiet a shot has earned, one load hangs alone beside the way to him.
func _quiet_is_never_empty(t: T) -> void:
	var earned: float = Ore.GAP[Hoist.Phase.SWARM] + Ore.EARNED
	for row: Array in [[4, Hoist.Phase.SKIP]] + LEFTS:
		var left: int = row[0]
		var first_piece := left == 4
		for shoots: bool in [false, true]:
			var yard := Yard.new(left, row[1])
			yard.keeps_m = 40.0
			yard.until(1 if first_piece else 2)
			var since := yard.clock
			if not first_piece:
				var _down := _lane(yard, "cannon_lane", 0.0)
			var quiet: float = Ore.GAP[Hoist.Phase.SKIP] if first_piece else earned
			var before := yard.calls.size()
			yard.until(before + 1)
			var lone := yard.calls[-1]
			var rings: Array[Telegraph] = lone["rings"]
			var ball: Vector3 = lone["ball"]
			var at: float = lone["at"]
			var _a := t.check("with %d left one load hangs alone in the quiet, beside the way to him" % left,
				lone["hung"] and yard.marks().size() == 1 and _covering(rings, _along(ball, 40)) == 0 and at - since < quiet - 1.0,
				"%d marks, %.2f s into %.1f s" % [yard.marks().size(), at - since, quiet])
			if shoots:
				since = yard.clock
				quiet = earned
				var _shot := _lane(yard, "cannon_lane", 0.0)
				yard.until(before + 2)
				var _b := t.check("with %d left, once it is shot another hangs in the new quiet" % left, yard.calls[-1]["hung"] and yard.marks().size() == 1)
			yard.until(before + (3 if shoots else 2))
			var next: float = yard.calls[-1]["at"]
			var _c := t.check("with %d left the next rocks wait for the whole quiet, %s" % [left, "from that shot on" if shoots else "the load left alone"],
				not yard.calls[-1]["hung"] and absf(next - since - quiet) < 0.05, "%.2f s of %.1f s" % [next - since, quiet])
			yard.close()


# The best place for it, on the right of the way, lies on a ramp here.
func _lone_load_off_the_ramp(t: T) -> void:
	var yard := Yard.new(4, Hoist.Phase.SKIP)
	yard.rig.ramp_from = 5.0
	yard.until(2)
	var lone := yard.calls[-1]
	var _a := t.eq("while the first piece stands the lone load hangs on the side without a ramp", [lone["hung"], lone["places"]], [true, "left"])
	yard.close()


# An opening takes the quiet's lone load with it, none hangs while he is open, and never two at once.
func _no_lone_load_out_of_place(t: T) -> void:
	var yard := Yard.new(4, Hoist.Phase.SKIP)
	yard.until(1)
	yard.warden.open = true
	yard.play(0.5)
	yard.warden.open = false
	yard.phase = Hoist.Phase.SWARM
	yard.play(2.0)
	var _a := t.eq("a first piece that breaks while a lone load is due hangs none as he shuts", yard.calls.filter(func(entry: Dictionary) -> bool: return entry["hung"]).size(), 0)
	yard.close()
	var open := Yard.new(2, Hoist.Phase.SWARM)
	open.warden.open = true
	open.run_up = true
	open.play(6.0)
	var _b := t.eq("none hangs while he is open and the ball is far out", open.calls.size(), 0)
	open.close()
	var out := Yard.new(2, Hoist.Phase.SWARM)
	out.until(2)
	out.run_up = true
	out.play(2.0)
	var _c := t.eq("a ball that rolls out in mid-phrase meets no second load beside the first", out.calls.size(), 2)
	out.close()


# He opens in the second piece's fight and shuts again with the ball at rest in the middle of the deck.
func _shut_yard() -> Yard:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(1)
	yard.warden.open = true
	yard.play(3.0)
	yard.warden.global_position = Vector3.ZERO
	yard.warden.target.at = Vector3(0.0, 1.0, 0.0)
	yard.warden.target.run = Vector3.ZERO
	yard.warden.open = false
	return yard


func _shut_again(t: T) -> void:
	for rolls: bool in [false, true]:
		var yard := _shut_yard()
		var there := yard.marks()
		var before := yard.ore.hits
		var ball := yard.warden.target
		yard.tick()
		var round_him: Array[Telegraph] = []
		var near := 0
		for ring: Telegraph in yard.marks():
			if not ring in there:
				round_him.append(ring)
				near += int(Vector2(ring.center.x, ring.center.z).length() < 10.0)
		if not rolls:
			var _a := t.check("when he shuts again three loads are marked round him", round_him.size() == 3 and near == 3, "%d marks" % round_him.size())
			var _b := t.eq("and the way straight on is free from 3 m on", _covering(round_him, _along(Vector3(0.0, 1.0, -3.0), 27)), 0)
		for i: int in 2 * yard.hz:
			if rolls and i >= roundi(yard.hz * 0.25):
				ball.run += Vector3.FORWARD * 17.0 / yard.hz
			yard.tick()
		var hits := yard.ore.hits - before
		if rolls:
			var _c := t.check("a ball that rolls straight on from rest, a quarter second late, is not hit", hits == 0 and ball.at.z < -20.0, "%d hits, %.1f m" % [hits, -ball.at.z])
		else:
			var _d := t.check("and a ball that stays in the middle is hit", hits >= 1, "%d hits" % hits)
		yard.close()


func _shut_while_the_roof_rests(t: T) -> void:
	var yard := Yard.new(3, Hoist.Phase.SWARM)
	yard.until(1)
	yard.warden.open = true
	yard.play(3.0)
	yard.ore.step(0.1, false, yard.phase)
	yard.warden.open = false
	yard.ore.step(0.1, false, yard.phase)
	var there := yard.marks()
	yard.tick()
	var fresh := 0
	for ring: Telegraph in yard.marks():
		fresh += int(not ring in there)
	var _a := t.eq("if he shuts while the roof rests, nothing comes down round him when it wakes", fresh, 0)
	yard.close()


# The load ahead of call one lands sooner and only comes near; the hung one of call two lands on the ball.
func _hit_before_near(t: T) -> void:
	var yard := Yard.new(2, Hoist.Phase.SWARM)
	yard.until(1)
	var first: Array[Telegraph] = yard.calls[0]["rings"]
	var ahead := first[0].center
	for ring: Telegraph in first:
		if absf(ring.center.x - yard.warden.target.at.x) < 1.0:
			ahead = ring.center
	yard.until(2)
	var second: Array[Telegraph] = yard.calls[1]["rings"]
	var hung := second[0].center
	var soon := 1.2 - (float(yard.calls[1]["at"]) - float(yard.calls[0]["at"]))
	var late := 2.2
	var ball := yard.warden.target
	# Past the first 6.5 m short of its middle, well clear of the one beside it, then on into the hung one.
	var passing := ahead + Vector3(0.0, 1.0, 6.5)
	ball.run = (hung + Vector3.UP - passing) / (late - soon)
	ball.at = passing - ball.run * soon
	var named := _warned(yard.ore.coming_blow())
	var _a := t.check("a load that will hit is named before a sooner one that only comes near",
		soon > 0.0 and named.distance_to(hung) < 0.5, "named %s, hit %s, near %s in %.2f s" % [named, hung, ahead, soon])
	yard.close()
