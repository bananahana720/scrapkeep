# smoke: solo fixed-fps=60 timeout=900s (paths at three clocks, then the Pit and the Sinkhole are really rolled)
extends SceneTree

# The gates in a map's slots are one row. A ball that crosses it on the way out anywhere between the outer gates gets one
# card: the nearer gate's, and past the last post still that gate's. From behind an arch itself gives one, and the rest of
# the row only to a ball steered to a gate. Past the row's ends it gets none, and to and fro is still one card.
# The gate that will count stands lit about a second before the line, and the light does not flicker between two.
# Alone it gives the path for rows of three spacings, then rolls 24 balls over the whole width of the Pit's and the
# Sinkhole's row. The other parks: --place=dam, or all. One clock: --rate=90. The given paths alone: --paths
# Planted: --plant-open-gaps, the slots say "open_gaps" as if the row had none closed.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const ROLLED_RATES: Array[int] = [60, 90]
const IDS := ["impact_driver", "rivet_plating", "pylon_capacitor"]
const ON := Vector3.FORWARD
const SPACINGS: Array[float] = [14.0, 16.0, 20.0]
const SPEEDS: Array[float] = [14.0, 25.0]
## What the row reaches past the middle of its outer gates.
const END_M := RewardGates.REACH_END_M
const PARKS := {"dam": 1, "flume": 2, "pit": 3, "sinkhole": 4, "islands": 5, "crown": 6}
const ACROSS := 12
const ROLL_MPS := 14.0
## How far before the line a ball starts. Where the ground throws the first off its place in the row, the next is tried.
const BEFORE_M: Array[float] = [9.0, 5.0, 3.0]
## So close to the middle of a gap or to the row's end either answer is right.
const EITHER_M := 0.8
## Rough ground beside a row slows a ball down: this long it may take to the line.
const ROLLS_S := 5

var t := T.new("gate_row_test")
var holder: Node3D
var game
var hz := 60
var cards: Array = []


class Ground:
	var gate_slots: Array = []

	func map():
		return self

	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, 0.0, z)


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	holder = Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	var places := ["pit", "sinkhole"]
	var rates := ROLLED_RATES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--place="):
			places = PARKS.keys() if arg.ends_with("=all") else [arg.get_slice("=", 1)]
		elif arg.begins_with("--rate="):
			rates = [int(arg.get_slice("=", 1))]
	for rate in RATES:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _paths()
	holder.free()
	if not "--paths" in OS.get_cmdline_user_args():
		await _roll_parks(places, rates)
	quit(t.verdict())


func _paths() -> void:
	for apart in SPACINGS:
		var end := apart + END_M
		for mps in SPEEDS:
			for back in [false, true]:
				for k in 13:
					var x := lerpf(-end - 3.0, end + 3.0, k / 12.0) + 0.3
					await _straight(apart, mps, back, x)
		_painted(apart)
	# Along the middle of a gap and half a metre to either side of it: one gate stands lit all the way.
	var sway := []
	for k in 12:
		sway.append([0.1, Vector3(5.0 * (1.0 if k % 2 == 0 else -1.0), 0.0, -14.0)])
	var got := await _path(16.0, Vector3(-8.25, 0.0, 16.0), sway)
	t.check("%d Hz swaying in the middle of a gap: one card, and it is the gate's that stood lit" % hz, got.cards.size() == 1 and got.lit.size() == 1 and got.lit[0] >= 0 and got.cards == [IDS[got.lit[0]]], str(got))
	got = await _path(16.0, Vector3(-8.5, 0.0, 14.0), [[0.7, ON * 14.0], [1.0, Vector3(16.0, 0.0, -14.0)]])
	t.check("%d Hz steering over to the next gate in time: its card, and the light goes over once" % hz, got.cards == [IDS[1]] and got.lit == [0, 1], str(got))
	got = await _path(16.0, Vector3(8.5, 0.0, 6.0), [[0.6, ON * 14.0], [0.6, -ON * 14.0], [0.6, ON * 14.0], [0.6, -ON * 14.0]])
	t.check("%d Hz to and fro over the line: one card" % hz, got.cards.size() == 1, str(got))
	got = await _path(16.0, Vector3(-8.5, 0.0, 14.0), [[0.7, ON * 14.0], [2.0, Vector3(-28.0, 0.0, -4.0)]])
	t.check("%d Hz turning off past the row's end: no card, and the light goes out" % hz, got.cards.is_empty() and got.lit == [0, -1], str(got))
	got = await _path(16.0, Vector3(-8.5, 0.0, 14.0), [[0.1, ON * 4000.0], [1.0, Vector3.ZERO]])
	t.check("%d Hz set down behind the row: no card" % hz, got.cards.is_empty(), str(got))
	# Back through a gap at x -7 (gates at -16, 0 and 16) and past the last post at x 25: only steered to a gate.
	for way: Array in [[-7.0, Vector3(0.8, 0.0, 0.6), [IDS[1]]], [-7.0, Vector3(-0.8, 0.0, 0.6), [IDS[1]]], [-7.0, -ON, []],
		[25.0, Vector3(-0.8, 0.0, 0.6), [IDS[2]]], [25.0, Vector3(0.8, 0.0, 0.6), []], [30.0, Vector3(-0.8, 0.0, 0.6), []]]:
		got = await _path(16.0, Vector3(way[0], 0.0, -14.0), [[1.5, -ON * 14.0]], true, way[1])
		t.eq("%d Hz back across the line at %.0f with the stick held %.1v" % [hz, way[0], way[1]], got.cards, way[2])
	got = await _path(16.0, Vector3(-7.0, 0.0, 9.0), [[3.0, ON * 14.0]], false)
	t.check("%d Hz through a gap while the gates are shut: the nearer gate's card once it is up" % hz, got.cards == [IDS[1]], str(got))


# The arms on the ground reach as far as a gate takes a ball, and nobody can touch them.
func _painted(apart: float) -> void:
	var gates := _row(apart)
	var solid := []
	var reach := []
	for gate: Node3D in gates.find_children("Arms", "MeshInstance3D", true, false):
		var box: AABB = gate.global_transform * (gate as MeshInstance3D).get_aabb()
		reach.append_array([snappedf(box.position.x, 0.1), snappedf(box.end.x, 0.1)])
		solid.append_array(gate.find_children("*", "CollisionObject3D", true, false))
	reach.sort()
	t.eq("%d Hz %.0f m apart: the painted arms reach from one gate's to the next, and to the row's ends" % [hz, apart], [reach, solid],
		[[-apart - END_M, -apart * 0.5, -apart * 0.5, apart * 0.5, apart * 0.5, apart + END_M], []])
	gates.free()


func _straight(apart: float, mps: float, back: bool, x: float) -> void:
	var way := -ON if back else ON
	var got := await _path(apart, Vector3(x, 0.0, 0.0) - way * mps * 1.5, [[1.7, way * mps]])
	var near := _nearest([-apart, 0.0, apart], x)
	# Back through the row only an arch itself takes the ball: whoever rolls back through a gap has chosen nothing.
	var inside := absf(x - [-apart, 0.0, apart][near]) <= RewardGates.REACH if back else absf(x) <= apart + END_M
	var label := "%d Hz %.0f m apart, %.0f m/s %s, %.1f m across" % [hz, apart, mps, "from behind" if back else "from the front", x]
	t.eq(label, got.cards, [IDS[near]] if inside else [])
	if inside:
		t.check(label + ": that gate alone was lit, about a second before", got.lit == [near] and absf(got.lit_s - 1.0) < 0.1, "%s, %.2f s" % [got.lit, got.lit_s])
	else:
		t.eq(label + ": no light", got.lit, [])


static func _nearest(middles: Array, x: float) -> int:
	var best := 0
	for i in middles.size():
		if absf(x - middles[i]) < absf(x - middles[best]):
			best = i
	return best


func _row(apart: float) -> RewardGates:
	var gates := RewardGates.new()
	holder.add_child(gates)
	var ground := Ground.new()
	for x: float in [-apart, 0.0, apart]:
		ground.gate_slots.append({"at": Vector2(x, 0.0), "facing": ON, "open_gaps": T.plant_active("--plant-open-gaps")})
	gates.setup(ground)
	gates.open(IDS, Vector3(0.0, 0.0, 20.0), ON)
	return gates


# Gives open gates a ball's path, legs of [seconds, velocity]. Returns the cards, the gates lit one after the other
# (-1: the light went out before a card) and how long before the line the first one was.
# `held` is the stick, as a way over the ground.
func _path(apart: float, from: Vector3, legs: Array, up := true, held := Vector3.ZERO) -> Dictionary:
	var gates := _row(apart)
	gates.steers = func() -> Vector3: return held
	var got := {"cards": [], "lit": [], "lit_s": -1.0}
	gates.chosen.connect(func(id: String) -> void: got.cards.append(id))
	gates.step(from)
	for i in ceili(RewardGates.READY_S * hz) + 2 if up else 0:
		await physics_frame
		gates.step(from)
	var ball := from
	var last := -1
	for leg: Array in legs:
		for i in roundi(leg[0] * hz):
			await physics_frame
			ball += (leg[1] as Vector3) / hz
			gates.step(ball)
			if gates.is_open() and gates.lit() != last:
				last = gates.lit()
				got.lit.append(last)
				if got.lit_s < 0.0:
					got.lit_s = absf(ball.z) / absf((leg[1] as Vector3).z)
	gates.free()
	return got


func _roll_parks(places: Array, rates: Array) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.events.reward_chosen.connect(func(id: String) -> void: cards.append(id))
	var start_parts: Array = game.run.parts.duplicate()
	for place: String in places:
		for rate: int in rates:
			hz = rate
			Engine.physics_ticks_per_second = hz
			var crossed := 0
			for back in [false, true]:
				for k in ACROSS + 2:
					game.run.parts.assign(start_parts)
					game.build.makers.refresh()
					for before_m in BEFORE_M:
						if await _roll(place, back, k - 1, before_m):
							crossed += 1 if k > 0 and k <= ACROSS else 0
							break
						t.check("%s %d Hz %s, step %d: a start is found from which it crosses the row" % [place, hz, "from behind" if back else "from the front", k - 1],
							before_m != BEFORE_M[-1] or k == 0 or k > ACROSS, "beyond the row's ends the ground may let none through")
			t.eq("%s %d Hz: balls that crossed the row" % [place, hz], crossed, 2 * ACROSS)
	game.free()


# Rolls one ball at the row, `k` of ACROSS steps along it; the steps before the first and after the last pass its ends.
# Where it cut the line is measured, as the ground may turn it. False: the ground threw it out of the row, or it never
# got to the line.
func _roll(place: String, back: bool, k: int, before_m: float) -> bool:
	var player = game.player
	var stage: int = PARKS[place]
	var label := "%s %d Hz %s, step %d" % [place, hz, "from behind" if back else "from the front", k]
	player.source.hold = {}
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 1200:
		if game.run.stage == stage and game.ctx.terrain.is_ready(stage):
			break
		await physics_frame
	await physics_frame
	if T.plant_active("--plant-open-gaps"):
		game.ctx.terrain.map().gate_slots[0]["open_gaps"] = true
	var one_way: bool = game.ctx.terrain.map().gate_slots[0].get("one_way", false)
	cards = []
	game.flow.unseal()
	var gates = game.build.gates
	var from := Vector3.ZERO
	var facing := ON
	var middles: Array = []
	var ids: Array = []
	var side := Vector3.RIGHT
	var origin := Vector3.ZERO
	for i in 10 * hz:
		if gates.is_open() and gates.visible and ids.is_empty():
			facing = gates.offers[0]["facing"]
			side = facing.cross(Vector3.UP).normalized()
			origin = gates.offers[0]["at"]
			for offer: Dictionary in gates.offers:
				middles.append((offer["at"] - origin).dot(side))
				ids.append(offer["part_id"])
			var low: float = middles.min() - END_M
			var wide: float = middles.max() + END_M - low
			var x := low + wide * (k + 0.5) / ACROSS + (0.0 if k >= 0 and k < ACROSS else 3.0 * signf(k))
			from = origin + side * x + facing * before_m * (1.0 if back else -1.0)
			from = game.ctx.terrain.drop_point(from.x, from.z, player.tuning.RADIUS + 0.05)
		if not ids.is_empty():
			player.reset_to(from)
			if range(ids.size()).all(func(j: int) -> bool: return gates.armed(j)):
				break
		await physics_frame
	if not t.check(label + ": the gates stand open", not ids.is_empty() and gates.is_open()):
		return true
	var way := -facing if back else facing
	player.reset_to(from, way * ROLL_MPS)
	game.camera.snap(way)
	player.source.hold = {"move": Vector2(0.0, 1.0)}
	var cut := INF
	var lit := -1
	var at: Vector3 = player.shown_position()
	for i in ROLLS_S * hz:
		lit = gates.lit() if gates.is_open() else lit
		await physics_frame
		var now: Vector3 = player.shown_position()
		var was_m := (at - origin).dot(way)
		var now_m := (now - origin).dot(way)
		if was_m < 0.0 and now_m >= 0.0:
			cut = (at.lerp(now, was_m / (was_m - now_m)) - origin).dot(side)
			break
		at = now
	for i in 6:
		await physics_frame
	player.source.hold = {}
	var out: float = maxf(middles.min() - END_M - cut, cut - middles.max() - END_M)
	var near := _nearest(middles, cut)
	print("ROLL %s from %.0f m: cut the line at %.1f of %s, card %s, lit %d, at %s" % [label, before_m, cut, middles, cards, lit, player.shown_position()])
	if not is_finite(cut) or out > EITHER_M or (back and one_way):
		t.eq(label + ": no card", cards, [])
		return is_finite(cut) and (out <= EITHER_M or k < 0 or k >= ACROSS)
	if back:
		var aside: float = absf(cut - middles[near]) - RewardGates.REACH
		if absf(aside) < EITHER_M:
			t.check(label + ": at the arch's very edge, at most one card", cards.size() <= 1, str(cards))
			return true
		if aside > 0.0:
			t.eq(label + ": rolls back through a gap, no card", cards, [])
			return true
	if out > -0.2:
		t.check(label + ": at the row's very end, at most one card", cards.size() <= 1, str(cards))
		return true
	var rest: Array = middles.duplicate()
	rest.remove_at(near)
	var next := _nearest(rest, cut)
	var close: bool = not rest.is_empty() and absf(cut - rest[next]) - absf(cut - middles[near]) < 2.0 * EITHER_M
	t.check(label + ": one card, the nearer gate's", cards == [ids[near]] or (close and cards.size() == 1), "%s of %s" % [cards, ids])
	t.check(label + ": that gate stood lit", lit >= 0 and cards == [ids[lit]], str(lit))
	return true
