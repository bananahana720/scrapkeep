# smoke: solo fixed-fps=90 timeout=900s (every arch of two parks is really rolled at)
extends SceneTree

# The ground in front of every arch of a won Pit or Sinkhole is free: a ball that rolls at one with forward held, from
# 20 m or 9 m away and up to 2 m beside its middle, slowly or at a run, is never stopped or held up and gets that arch's
# card. One park: --place=pit or sinkhole. Another clock: --rate=60 or 120.
# Planted: --plant-long-banks, the banks of the Sinkhole's two water tubes reach as far out as they once did, into the
# lanes of its outer arches.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := {"pit": 3, "sinkhole": 4}
const BEFORE_M: Array[float] = [20.0, 9.0]
const BESIDE_M: Array[float] = [-2.0, 0.0, 2.0]
const ROLLS_MPS: Array[float] = [4.0, 14.0]
## A free lane costs a ball no more than the climb out of the bowl does.
const KEEPS := 0.78

var t := T.new("arch_lane_test")
var game
var cards: Array = []
var hz := 90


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
	if T.plant_active("--plant-long-banks"):
		for map in game.ctx.terrain.maps:
			for row: Dictionary in (map.contraptions if "contraptions" in map else []):
				if row["id"] in ["ring_tube_2", "ring_tube_3"]:
					row["apron_m"] = 14
					row.erase("bank_road")
	var start_parts: Array = game.run.parts.duplicate()
	for place: String in places:
		for arch in 3:
			for before_m in BEFORE_M:
				for beside_m in BESIDE_M:
					for mps in ROLLS_MPS:
						game.run.parts.assign(start_parts)
						game.build.makers.refresh()
						await _roll(place, arch, before_m, beside_m, mps)
	game.free()
	quit(t.verdict())


func _roll(place: String, arch: int, before_m: float, beside_m: float, mps: float) -> void:
	var player = game.player
	var stage: int = PARKS[place]
	var label := "%s %d Hz arch %d from %.0f m, %.0f m beside its middle, %.0f m/s" % [place, hz, arch, before_m, beside_m, mps]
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
	var way := Vector3.ZERO
	var id := ""
	var line := Vector3.ZERO
	for i in 10 * hz:
		if gates.is_open() and gates.visible and gates.offers.size() == 3:
			var offer: Dictionary = gates.offers[arch]
			way = offer["facing"]
			line = offer["at"]
			id = offer["part_id"]
			from = line - way * before_m + way.cross(Vector3.UP) * beside_m
			from = game.ctx.terrain.drop_point(from.x, from.z, player.tuning.RADIUS + 0.05)
			if gates.armed(arch):
				break
		player.reset_to(from)
		await physics_frame
	if not t.check(label + ": three arches stand open", id != "" and gates.armed(arch), "%d arches" % gates.offers.size()):
		return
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
	t.check(label + ": it gets that arch's card", cards == [id], "%s of %s, %s" % [cards, id, told])
