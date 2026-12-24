extends SceneTree

# PLANT --plant-old-lines -> [with an empty log the ride shows no lines]
# PLANT --plant-talk -> [and no pilot speaks in it]

# The lines of the ride (world/victory_lap.gd): shown for the third world, none for one with an empty "ending_log".

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const T := preload("res://tests/support/t.gd")
const SECONDS := 60
const AFTER_S := 1.5
var t := T.new("untold_lap_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	Harness.boot(game)
	await physics_frame
	var told := _said(game, 6)
	t.check("for the third world the ride shows its lines", told.size() >= 6 and told.has(VictoryLap.CRASH) and told.has(VictoryLap.BANNER), str(told))
	t.check("and a pilot may speak in it", not game.ctx.lines.hushed())
	var untold := _said(game, 6 if T.plant_active("--plant-old-lines") else 8)
	t.check("with an empty log the ride shows no lines", untold.is_empty(), str(untold))
	if T.plant_active("--plant-talk"):
		await _wait(AFTER_S)
	t.check("and no pilot speaks in it", game.ctx.lines.hushed())
	await _wait(AFTER_S)
	t.check("soon after it they may again", not game.ctx.lines.hushed())
	game.free()
	quit(t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Everything the ride wrote on the screen in its first minute and on the way out.
func _said(game: Game, stage: int) -> Array:
	game.run.stage = stage
	var lap: Node3D = VictoryLap.new()
	root.add_child(lap)
	lap.build(game.ctx)
	lap.begin(Vector3.ZERO)
	var out := {}
	var look := func() -> void:
		for label: Label in lap.find_children("*", "Label", true, false):
			if label.text != "":
				out[label.text] = true
	look.call()
	for i in SECONDS:
		lap.clock = float(i) + 0.7
		lap.step(0.0)
		look.call()
	lap.leave()
	look.call()
	lap.free()
	return out.keys()
