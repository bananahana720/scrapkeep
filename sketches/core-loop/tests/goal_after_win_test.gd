# smoke: solo timeout=900s fixed-fps=90
# PLANT --plant-no-win -> [the way out is open and that machine lives on] [the lamp hangs at the arches]
extends SceneTree

# Once the Warden has fallen the amber lamp shows the way to the arches (ui/edge_markers.gd), also while one of the big
# machines that roam is still alive with its own fight. Before the win that fight has the lamp to itself. The real
# islands and the real summit, the ball turned to every side.
# `--rate=60|90|120`, `--stage=5` for one park. Evidence limit: the Warden is made to give out, not beaten by rams.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const ROAMER := "rogue_skip"
const FIGHTS_S := 12.0
const HANGS_S := 1.5
const TURNS := 8
const FAR_M := 90.0

var t := T.new("goal_after_win_test")
var game
var hz := 90


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var stages: Array = [5, 6]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--stage="):
			stages = [int(arg.trim_prefix("--stage="))]
	Engine.physics_ticks_per_second = hz
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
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
	await _stand(Vector3.INF, 1.0)
	game.run.set_max_hp(100000.0)
	var warden = game.flow.warden
	if not t.check(label + "a Warden holds the park", is_instance_valid(warden)):
		return
	var spot := _before_the_arches()
	# What World does when the ball comes near the machine's place.
	game.world.rogue = game.combat.spawn_enemy(ROAMER, game.ctx.terrain.drop_point(spot.x + 14.0, spot.z, 1.5))
	var marks = game.hud.edge_markers
	for i in _ticks(FIGHTS_S):
		if marks.fighting():
			break
		await _stand(spot, 1.0 / hz)
	t.check(label + "before the win a fight has the lamp", marks.fighting() and not _shows_arches(marks))
	if not T.plant_active("--plant-no-win"):
		warden.give_out()
	await _stand(spot, 1.0)
	# After a win only a machine that the player hits still has its bar and its mark.
	game.combat.strike(game.world.rogue, "ram", 1.0)
	await _stand(spot, 0.2)
	t.check(label + "the way out is open and that machine lives on", game.flow.state_name() == "gates" and is_instance_valid(marks.foe) and marks.foe == game.world.rogue, game.flow.state_name())
	var dark := []
	for k in TURNS:
		game.camera.snap(Vector3.FORWARD.rotated(Vector3.UP, TAU * k / TURNS))
		await _stand(spot, HANGS_S)
		if not _shows_arches(marks):
			dark.append(k)
	t.eq(label + "the lamp hangs at the arches, whichever way the ball looks", dark, [])


func _shows_arches(marks) -> bool:
	var arches: Array = marks.targets().filter(func(target: Dictionary) -> bool: return target.kind == "reward_offered")
	return not arches.is_empty() and marks.markers(marks.size).any(func(mark: Dictionary) -> bool:
		return mark.has("lamp") or not mark.has("head") and mark.get("icon", "") == arches[0].icon)


func _before_the_arches() -> Vector3:
	var slots: Array = game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var way := Vector2(slot.facing.x, slot.facing.y) if slot.facing is Vector2 else Vector2(slot.facing.x, slot.facing.z)
	var at: Vector2 = slot.at - way.normalized() * FAR_M
	return game.ctx.terrain.drop_point(at.x, at.y, game.player.tuning.RADIUS + 0.05)


func _stand(spot: Vector3, seconds: float) -> void:
	for i in _ticks(seconds):
		if spot.is_finite():
			game.player.reset_to(spot, Vector3.ZERO)
		await physics_frame


func _ticks(seconds: float) -> int:
	return roundi(seconds * hz)
