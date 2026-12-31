# smoke: timeout=300s
# PLANT --plant-no-win -> [out at once: the win is counted once and the way leads into the next world], [what the win brings is the same for whoever stays and whoever goes]
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const RunStore := preload("res://src/core/run_store.gd")
const Achievements := preload("res://src/core/achievements.gd")
const T := preload("res://tests/support/t.gd")

# A win over the Waking counts the same for a player who rolls out as soon as the hall lets go as
# for one who stays to the last word: the win is told once, the run is saved behind it, the same marks and
# finds are earned, the trophy comes, and the next world opens. Both play a game of their own with a save
# of their own. The one who stays presses a pad's confirm button in the middle of the scene: it ends nothing.
# --plant-no-win lets the quick one out before the win was counted.
#
# Evidence limit: the ball is placed at the bolt and in the way out. No human play.

const DIR := "user://waking_quick_exit_test/"
const LONGEST := 25.0

var t := T.new("waking_quick_exit_test")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_run.call_deferred()


func _run() -> void:
	var quick: Dictionary = await _win("quick", true)
	var slow: Dictionary = await _win("slow", false)
	for told: Array in [["out at once", quick], ["to the last word", slow]]:
		var books: Dictionary = told[1]
		t.check("%s: the win is counted once and the way leads into the next world" % told[0],
			books.wins == 1 and books.state == "stage" and books.next and books.worlds == [3], str(books))
		t.check("%s: the run on disk stands behind the win" % told[0], books.saved_stage == books.stage and not books.marked, str(books))
	t.check("the quick one was out as soon as the blow had been seen and the other stayed for the whole scene", quick.seconds >= 2.95 and quick.seconds < 3.5 and slow.seconds > 9.0,
		"%.1f s, %.1f s" % [quick.seconds, slow.seconds])
	t.check("a pad's confirm button ends nothing for whoever stays", slow.pressed)
	for books: Dictionary in [quick, slow]:
		for own in ["seconds", "pressed"]:
			books.erase(own)
	t.check("what the win brings is the same for whoever stays and whoever goes", quick == slow and "waking_stilled" in quick.marks and not quick.finds.is_empty(),
		"\n quick %s\n slow  %s" % [quick, slow])
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	quit(t.verdict())


func _win(name: String, quick: bool) -> Dictionary:
	var game = Game.new()
	game.test_mode = true
	game.run_store_path = DIR + name + ".json"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	var count: RefCounted = Harness.counter(game)
	var worlds := []
	Harness.boot(game)
	Harness.enter_world(game, 2)
	game.events.world_entered.connect(func(world: int): worlds.append(world))
	var boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	for i in 30:
		await physics_frame
	boss.seat_bolt()
	var seconds := 0.0
	var pressed := false
	while seconds < LONGEST and game.flow.state_name() in ["boss", "victory"]:
		if quick and T.plant_active("--plant-no-win"):
			game.flow.enter_stage(game.run.stage + 1, Vector3.ZERO, false)
		elif quick and boss.way_out_at().is_finite():
			var way: Vector3 = ((boss.way_out_at() - boss.arena_center()) * Vector3(1, 0, 1)).normalized()
			game.player.reset_to(boss.arena_center() + way * 29.4 + Vector3.UP * 1.2, way * 24.0)
		elif not quick and not pressed and seconds > 4.0:
			pressed = true
			for down in [true, false]:
				var press := InputEventJoypadButton.new()
				press.button_index = JOY_BUTTON_A
				press.pressed = down
				Input.parse_input_event(press)
		await physics_frame
		seconds += 1.0 / Engine.physics_ticks_per_second
	for i in 10:
		await physics_frame
	var doc: Dictionary = RunStore.new(game.run_store_path).load()
	var marks: Array = Achievements.ROWS.keys().filter(func(id): return game.ctx.profile.earned(id))
	var finds: Array = game.codex.discovered_this_run().duplicate()
	finds.sort()
	var out := {"seconds": seconds, "pressed": pressed and seconds > 9.0, "wins": count.defeated, "state": game.flow.state_name(), "stage": game.run.stage,
		"next": game.run.stage == game.ctx.stages.last_of(2) + 1, "worlds": worlds, "saved_stage": int(doc.get("stage", doc.get("run", {}).get("stage", -1))),
		"marked": doc.has("boss_won"), "marks": marks, "finds": finds, "parts": Array(game.run.parts), "cogs": game.run.cogs,
		"trophy": game.presentation.ceremony.presented.map(func(item): return item[0]).has("drill_crown")}
	game.free()
	await process_frame
	return out
