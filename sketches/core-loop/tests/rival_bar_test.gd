extends SceneTree

const Game := preload("res://src/game.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")

# A rival's bar (ui/boss_plate.gd) shows what counts in this meeting: full at its start, empty exactly when the
# ball has won it. The gate crane's first meeting ends at half its health, where it leaves, and its second at its
# death. The haul skip and the cable tender do not leave: theirs is empty at their death. One that breaks off
# before it is beaten keeps what is on its bar.
# Plant: bar_fraction() shows health over full health again (the first meeting then ends on a half bar).

var failures := 0
var game
var at := Vector3.ZERO


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	at = game.ctx.terrain.drop_point(0.0, 0.0, 4.8)
	_runs_down("rogue_crane", 1)
	_runs_down("rogue_crane", 2)
	_runs_down("rogue_skip", 1)
	_runs_down("rogue_tender", 1)
	_gets_away()
	print("rival_bar_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


func _gets_away() -> void:
	var rival = game.ctx.spawner.spawn_enemy("rogue_crane", at)
	rival.set_physics_process(false)
	rival.meet(1)
	var plate = BossPlate.new()
	plate.set_process(false)
	root.add_child(plate)
	plate.bind(rival)
	rival.take_damage(rival.max_hp * 0.2)
	var before: float = plate.bar_fraction()
	rival.break_off()
	rival.take_damage(rival.max_hp)
	_check(rival.leaving and before > 0.5 and before < 0.7 and is_equal_approx(plate.bar_fraction(), before),
		"one that gets away keeps what is on its bar (%.2f, then %.2f)" % [before, plate.bar_fraction()])
	plate.free()
	rival.free()


func _runs_down(kind: String, meeting: int) -> void:
	var where := "%s, meeting %d" % [kind, meeting]
	var rival = game.ctx.spawner.spawn_enemy(kind, at)
	rival.set_physics_process(false)
	rival.live = func(): return true
	rival.meet(meeting)
	var plate = BossPlate.new()
	plate.set_process(false)
	root.add_child(plate)
	plate.bind(rival)
	_check(is_equal_approx(plate.bar_fraction(), 1.0), "%s: its bar starts full (%.2f)" % [where, plate.bar_fraction()])
	var half := false
	var early := 0
	var steps := 0
	while not rival.is_dead() and not (rival.get("leaving") == true) and steps < 400:
		rival.take_damage(rival.max_hp / 80.0)
		# At half it turns to its second stage, and takes nothing while it does.
		if rival.state == rival.State.TURN:
			rival.step_sim(1.0 / Engine.physics_ticks_per_second)
		steps += 1
		var over: bool = rival.is_dead() or rival.get("leaving") == true
		early += int(not over and plate.bar_fraction() <= 0.0)
		half = half or (plate.bar_fraction() > 0.45 and plate.bar_fraction() < 0.55)
	var won: bool = rival.is_dead() or rival.get("leaving") == true
	var shown: float = plate.bar_fraction()
	_check(won and half and early == 0, "%s: it runs down through half and is not empty before the end (%d steps early)" % [where, early])
	# A dead one has no plate left to read: its health says it.
	_check(shown <= 0.0 if not rival.is_dead() else rival.hp <= 0.0, "%s: empty when the ball has won it (%.2f, %.0f health left)" % [where, shown, rival.hp])
	plate.free()
	rival.free()
