# smoke: solo fixed-fps=90 timeout=900s (every arch of two parks is really rolled at)
extends SceneTree
# guards: src/world/water_tube.gd _bank _shape

# The ground in front of every arch of a won Pit or Sinkhole is free: a ball that rolls at one with forward held, from
# 20 m or 9 m away and up to 2 m beside its middle, slowly or at a run, is never stopped, held up or pushed aside and
# gets that arch's card. A ball that only creeps through an arch, hands off, from in front or from behind, gets its card
# too and is not stopped for it. Set rolling from behind more softly than a throw (THROWN_MS2: under 1.0 m/s at 60 Hz, 0.7 at 90, 0.5 at 120) it counts as one that only
# the ground rolls back: it gets no card, comes over the line as freely, and the arches stay open for it.
# One park: --place=pit or sinkhole. Another clock: --rate=60 or 120. Other speeds: --speeds=7,10,12.
# Planted: --plant-long-banks, the banks of the Sinkhole's two water tubes reach as far out as they once did, into the
# lanes of its outer arches. --plant-long-ramp, only the ramp of the right one does. --plant-gone, the arches go
# before a ball slower than 1 m/s.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Gates := preload("res://src/build/reward_gates.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := {"pit": 3, "sinkhole": 4}
const BEFORE_M: Array[float] = [20.0, 9.0]
const BESIDE_M: Array[float] = [-2.0, 0.0, 2.0]
## A free lane costs a ball no more than the climb out of the bowl does.
const KEEPS := 0.78
## The bowl itself leads a slow ball up to 2.7 m aside on 20 m.
const ASIDE_M := 3.5
const CREEPS_MPS: Array[float] = [0.3, 0.8]
# A throw, as reward_gates.gd counts it. Written out here, so that a change there shows.
const THROWN_MS2 := 60.0

var t := T.new("arch_lane_test")
var game
var cards: Array = []
var hz := 90
var rolls_mps := PackedFloat64Array([4.0, 14.0])


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var places := PARKS.keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--place="):
			places = [arg.get_slice("=", 1)]
		elif arg.begins_with("--rate="):
			hz = int(arg.get_slice("=", 1))
		elif arg.begins_with("--speeds="):
			rolls_mps = arg.get_slice("=", 1).split_floats(",")
	Engine.physics_ticks_per_second = hz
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
	var ramp_only: bool = T.plant_active("--plant-long-ramp")
	if ramp_only or T.plant_active("--plant-long-banks"):
		for map in game.ctx.terrain.maps:
			for row: Dictionary in (map.contraptions if "contraptions" in map else []):
				if row["id"] == "ring_tube_2" or row["id"] == "ring_tube_3" and not ramp_only:
					row["apron_m"] = 14
					row.erase("bank_road")
	var start_parts: Array = game.run.parts.duplicate()
	for place: String in places:
		for arch in 3:
			for before_m in BEFORE_M:
				for beside_m in BESIDE_M:
					for mps in rolls_mps:
						game.run.parts.assign(start_parts)
						game.build.makers.refresh()
						await _roll(place, arch, before_m, beside_m, mps)
			for back in [false, true]:
				for mps in CREEPS_MPS:
					game.run.parts.assign(start_parts)
					game.build.makers.refresh()
					await _creep(place, arch, back, mps)
	game.free()
	quit(t.verdict())


func _roll(place: String, arch: int, before_m: float, beside_m: float, mps: float) -> void:
	var label := "%s %d Hz arch %d from %.0f m, %.0f m beside its middle, %.0f m/s" % [place, hz, arch, before_m, beside_m, mps]
	var offer := await _stand(place, arch, label, before_m, beside_m)
	if offer.is_empty():
		return
	var player = game.player
	var stage: int = PARKS[place]
	var way: Vector3 = offer["facing"]
	var line: Vector3 = offer["at"]
	var id: String = offer["part_id"]
	var from: Vector3 = player.shown_position()
	player.reset_to(from, way * mps)
	game.camera.snap(way)
	player.source.hold = {"move": Vector2(0.0, 1.0)}
	var least := INF
	var past := -INF
	var at := from
	for i in 8 * hz:
		await physics_frame
		if not cards.is_empty() or game.run.stage != stage:
			break
		at = player.shown_position()
		past = (at - line).dot(way)
		least = minf(least, player.state.velocity.length())
		if past > 3.0:
			break
	player.source.hold = {}
	var told := "%.1f m/s at the slowest, last %.1f m before the line, %.1f m beside the middle" % [least, -past, (at - line).dot(way.cross(Vector3.UP))]
	t.check(label + ": never held up", least >= mps * KEEPS, told)
	var aside: float = (at - from).dot(way.cross(Vector3.UP))
	t.check(label + ": never pushed aside", absf(aside) <= ASIDE_M, "%.1f m" % aside)
	t.check(label + ": it gets that arch's card", cards == [id], "%s of %s, %s" % [cards, id, told])


# A ball just off the arch's line that rolls on by itself, no key held.
func _creep(place: String, arch: int, back: bool, mps: float) -> void:
	var label := "%s %d Hz arch %d, creeps at %.1f m/s from %s" % [place, hz, arch, mps, "behind" if back else "in front"]
	var offer := await _stand(place, arch, label, 9.0, 0.0)
	if offer.is_empty():
		return
	var player = game.player
	var way: Vector3 = offer["facing"] * (-1.0 if back else 1.0)
	var line: Vector3 = offer["at"]
	var id: String = offer["part_id"]
	# Half a second before the line: an arch gives nothing to a ball with the hand off that has not headed for it a moment.
	var from: Vector3 = line - way * mps * 0.5
	player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, player.tuning.RADIUS + 0.02), way * mps)
	# A tick for the arch to see the ball there: what counts is its roll, not how it was put down.
	await physics_frame
	var before := mps
	var given: bool = cards.is_empty()
	var over := false
	var least := INF
	for i in 3 * hz:
		if T.plant_active("--plant-gone") and player.state.velocity.length() < 1.0:
			game.build.gates.close()
		await physics_frame
		if not cards.is_empty():
			break
		before = player.state.velocity.length()
		least = minf(least, before)
		over = over or (player.shown_position() - line).dot(way) > 0.3
	var after: float = player.state.velocity.length()
	var told := "%s of %s, %.2f m/s at the slowest, %.2f m/s before the card and %.2f after, %s" % [cards, id, least, before, after, "it was over the line" if over else "it never came over the line"]
	# It is set rolling from rest within one step.
	if back and mps <= THROWN_MS2 / hz:
		var gates: Gates = game.build.gates
		var ball: PlayerBall = player
		var past := (ball.shown_position() - line).dot(way)
		var _open := t.check(label + ": the ground rolls it back, so no card and the arches stay open", given and cards.is_empty() and gates.is_open(), told)
		var _over := t.check(label + ": it still comes over the line", past > 0.0, "%.2f m past it, %s" % [past, told])
		return
	t.check(label + ": it gets that arch's card", given and cards == [id], told)
	t.check(label + ": it is not stopped for it", after >= before * KEEPS, told)


# The park won, the ball at rest before arch `arch` until it stands open. That arch's offer, {} if it never opens.
func _stand(place: String, arch: int, label: String, before_m: float, beside_m: float) -> Dictionary:
	var player = game.player
	var stage: int = PARKS[place]
	player.source.hold = {}
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 1200:
		if game.run.stage == stage and game.ctx.terrain.is_ready(stage):
			break
		await physics_frame
	await physics_frame
	cards = []
	game.flow.unseal()
	var gates = game.build.gates
	var from: Vector3 = player.shown_position()
	for i in 10 * hz:
		if gates.is_open() and gates.visible and gates.offers.size() == 3:
			var offer: Dictionary = gates.offers[arch]
			var way: Vector3 = offer["facing"]
			from = offer["at"] - way * before_m + way.cross(Vector3.UP) * beside_m
			from = game.ctx.terrain.drop_point(from.x, from.z, player.tuning.RADIUS + 0.05)
			if gates.armed(arch):
				player.reset_to(from)
				return offer
		player.reset_to(from)
		await physics_frame
	t.check(label + ": three arches stand open", false, "%d arches" % gates.offers.size())
	return {}
