# smoke: solo timeout=1500s fixed-fps=90
# PLANT --plant-no-peace -> [nobody comes by himself]
# PLANT --plant-no-peace -> [the way is clear]
extends SceneTree

# From the win until the next park nobody comes by himself and no threat sounds, and the machines that are there step out
# of the ball's way and from before the lens, walk off and do not come back. Nobody falls off an edge doing it. Whoever a
# place calls for still comes. The real parks, the real Warden, a crew round the ball before the arches.
# `--rate=60|90|120`, `--stage=5` for one park, `--print` for where everybody stands.
# Evidence limit: the Warden is made to give out and the ball stands or rolls to and fro before the arches.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Director := preload("res://src/world/director.gd")
const T := preload("res://tests/support/t.gd")

const CREW := ["chaser", "line_cutter", "hooker", "ballast_heavy", "kite_drone", "anchor_crew", "line_cutter", "kite_drone", "rogue_tender"]
const AT_M := 9.0
const FIGHTS_S := 2.0
const CALM_S := 14.0
# So long each may take to make up its mind and get out of the way.
const CLEARS_S := 5.0
const CLEAR_M := 10.0
const OFF_M := 35.0
const TAG := "after_win_test"

var t := T.new("crowd_leaves_after_win_test")
var game
var hz := 90
var rises := []
var prints := false


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var stages: Array = [1, 2, 3, 4, 5, 6]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--stage="):
			stages = [int(arg.trim_prefix("--stage="))]
		elif arg == "--print":
			prints = true
	Engine.physics_ticks_per_second = hz
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.events.threat_rose.connect(func(tier: int) -> void: rises.append(tier))
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for stage: int in stages:
		await _park(stage)
	game.free()
	quit(t.verdict())


func _park(stage: int) -> void:
	var label := "stage %d, %d Hz: " % [stage, hz]
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _pass(1.0)
	game.run.set_max_hp(100000.0)
	var warden = game.flow.warden
	if not t.check(label + "a Warden holds the park", is_instance_valid(warden)):
		return
	var spot := _before_the_arches()
	game.player.reset_to(spot, Vector3.ZERO)
	var crew := _crowd(spot)
	await _pass(FIGHTS_S)
	game.player.reset_to(spot, Vector3.ZERO)
	warden.give_out()
	await _pass(0.2)
	if not t.check(label + "the win opens the way out", game.flow.calm(), game.flow.state_name()):
		return
	var director: Director = game.world.director
	# The next step of the threat falls due just after the win.
	director.stage_time = (director.tier() + 1) * Director.TIER_SECONDS - 0.5
	rises.clear()
	var known := {}
	for foe in get_nodes_in_group("enemy"):
		known[foe.get_instance_id()] = true
	var came := {}
	var called := 0
	var stood := {}
	var fell := []
	var gone := 0
	for i in _ticks(CALM_S):
		if T.plant_active("--plant-no-peace"):
			AttackBudget.reset_tree(self)
		if i == _ticks(CALM_S * 0.4):
			director.request_arrivals("line_cutter", 1, Vector2(spot.x, spot.z), Vector2(0, 1), "", TAG)
		await physics_frame
		if i % hz == 0 and game.player.ball_position().distance_to(spot) > 3.0:
			game.player.reset_to(spot, Vector3.ZERO)
		var now := float(i) / hz
		for foe in get_nodes_in_group("enemy"):
			if foe.is_queued_for_deletion() or known.has(foe.get_instance_id()):
				continue
			known[foe.get_instance_id()] = true
			if foe.get_meta("called_by", "") == TAG:
				called += 1
			else:
				came["%s at %.1f s" % [foe.kind, now]] = true
		if now < CLEARS_S:
			continue
		for foe in crew:
			if not is_instance_valid(foe) or foe.is_dead():
				continue
			var off := _off_the_view(foe.global_position)
			if off < CLEAR_M:
				stood[foe.kind] = snappedf(off, 0.1)
	for foe in crew:
		if not is_instance_valid(foe) or foe.is_dead():
			fell.append("one of the crew")
			continue
		var off := Vector2(foe.global_position.x - spot.x, foe.global_position.z - spot.z).length()
		if prints:
			print("STANDS %s%s %.0f m off, tier %d" % [label, foe.kind, off, foe.lod_tier])
		if off >= OFF_M:
			gone += 1
	t.check(label + "still before the arches", game.flow.calm(), game.flow.state_name())
	t.eq(label + "nobody comes by himself", came, {})
	t.eq(label + "no threat sounds", rises, [])
	t.eq(label + "whoever a place calls for comes", called, 1)
	t.eq(label + "the way is clear", stood, {})
	# One slow crew may still be working its way round a wall.
	t.check(label + "and they have walked off", gone >= CREW.size() - 2, "%d of %d" % [gone, CREW.size()])
	t.eq(label + "nobody falls", fell, [])


# How far, seen from above, a spot is from the line between the lens and the ball.
func _off_the_view(at: Vector3) -> float:
	var flat := Vector3(1, 0, 1)
	var lens: Vector3 = game.ctx.camera.cam.global_position * flat
	var ball: Vector3 = game.player.ball_position() * flat
	return Geometry3D.get_closest_point_to_segment(at * flat, lens, ball).distance_to(at * flat)


func _before_the_arches() -> Vector3:
	var slots: Array = game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var way := Vector2(slot.facing.x, slot.facing.y) if slot.facing is Vector2 else Vector2(slot.facing.x, slot.facing.z)
	var at: Vector2 = slot.at - way.normalized() * 30.0
	return game.ctx.terrain.drop_point(at.x, at.y, game.player.tuning.RADIUS + 0.05)


func _crowd(spot: Vector3) -> Array:
	var out := []
	for i in CREW.size():
		var at := spot + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / CREW.size()) * AT_M
		var foe = game.combat.spawn_enemy(CREW[i], game.ctx.terrain.drop_point(at.x, at.z, 1.5))
		if foe != null:
			out.append(foe)
	return out


func _ticks(seconds: float) -> int:
	return roundi(seconds * hz)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame
