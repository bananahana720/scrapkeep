# smoke: solo (a fresh process loads the game in steps)
extends SceneTree

# PLANT --plant-early -> [it says 1 only when the park stands]

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const FRAMES_MAX := 6000
# A launch takes two seconds.
const LAUNCH_TICKS := 120

var t := T.new("first_park_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for row: Array in [
		["still loading", 0.5, false, false, false, &"coming"],
		["loaded, but the ground is not there", 1.0, false, false, false, &"coming"],
		["standing", 1.0, true, false, false, &"ready"],
		["standing on a first start, shaders still missing", 1.0, true, true, false, &"launch_anyway"],
		["nothing moved for too long", 0.5, false, false, Game.park_gives_up(Game.PARK_PATIENCE_MS, 0), &"launch_anyway"],
		["one long standing frame", 0.5, false, false, Game.park_gives_up(Game.PARK_FRAME_MS, 130000), &"coming"],
		["nothing moved for too long at three frames a second", 0.5, false, false, Game.park_gives_up(54000, Game.PARK_FREE_MS), &"launch_anyway"],
		["nothing moved for too long on a first start", 0.5, false, true, Game.park_gives_up(Game.PARK_PATIENCE_MS, 0), &"launch_anyway"],
	]:
		var answer: Dictionary = Game.park_answer(row[1], row[2], row[3], row[4])
		t.eq(row[0], answer.state, row[5])
		t.check(row[0] + ": 1 only with ready", (answer.share == 1.0) == (row[5] == &"ready"), str(answer))

	var game = load("res://main.tscn").instantiate()
	game.staged_boot_override = true
	game.storage_dir = "user://first-park-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(game.storage_dir)
	game.set_meta(&"intro_hold", true)
	root.add_child(game)
	await game.prepare()
	var last := 0.0
	var steps := 0
	var back := false
	var early := false
	var frames := 0
	while last < 1.0 and frames < FRAMES_MAX:
		await process_frame
		frames += 1
		var share: float = game.first_park().share
		if T.plant_active("--plant-early") and share > 0.5:
			share = 1.0
		back = back or share < last
		early = early or (share == 1.0 and not (game.gameplay_ready() and game.ctx.terrain.is_ready(1)))
		steps += int(share > last)
		last = share
	t.check("it says 1 in the end", last == 1.0, "%.2f after %d frames" % [last, frames])
	t.check("it says 1 only when the park stands", not early)
	t.check("it never goes back, and tells the way there", not back and steps > 5, "%d steps" % steps)
	if early:
		quit(t.verdict())
		return

	game.request_play("pilot")
	while game.flow.state_name() != "class_select" and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	game.pick_pilot(0)
	var ticks := 0
	while not (game.flow.in_stage() and not game.player.frozen() and not paused) and ticks < LAUNCH_TICKS:
		await physics_frame
		ticks += 1
	t.check("a launch after it hands over the ball", ticks < LAUNCH_TICKS, "%d ticks" % ticks)
	t.eq("and it still says 1", game.first_park().state, &"ready")
	game.free()
	quit(t.verdict())
