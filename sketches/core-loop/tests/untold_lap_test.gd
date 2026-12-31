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
	t.check("and a pilot may speak in it", not _hushed(game))
	var untold := _said(game, 6 if T.plant_active("--plant-old-lines") else 8)
	t.check("with an empty log the ride shows no lines", untold.is_empty(), str(untold))
	if T.plant_active("--plant-talk"):
		await _wait(AFTER_S)
	var _r1 := t.check("and no pilot speaks in it", _hushed(game))
	await _wait(AFTER_S)
	var _r2 := t.check("soon after it they may again", not _hushed(game))
	game.free()
	quit(t.verdict())


func _hushed(game: Game) -> bool:
	var lines: Node = game.ctx.lines
	return lines.call("hushed")


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# The last line can be read, and is gone before the picture is dark.
func _line_goes_first(lap: Node3D) -> void:
	var last := lap.find_children("*", "Label", true, false).filter(func(l: Label): return l.text == VictoryLap.CRASH)
	if last.is_empty():
		return
	var line: Label = last[0]
	var dark: ColorRect = lap.find_children("*", "ColorRect", true, false).front()
	var tick := 1.0 / Engine.physics_ticks_per_second
	var read_s := 0.0
	var over_black := 0.0
	while not lap.step(tick):
		if line.modulate.a >= 0.99:
			read_s += tick
		if dark.color.a >= 0.9:
			over_black = maxf(over_black, line.modulate.a)
	var _r3 := t.check("the last line stands for a second and is gone before the picture is dark", read_s >= 1.0 and over_black <= 0.0,
		"stands %.2f s, %.2f of it over the dark" % [read_s, over_black])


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
	_line_goes_first(lap)
	lap.free()
	return out.keys()
