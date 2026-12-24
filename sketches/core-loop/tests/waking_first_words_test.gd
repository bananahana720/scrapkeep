extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const Director := preload("res://src/core/line_director.gd")
const T := preload("res://tests/support/t.gd")

# The Waking's first words are heard at the start of its fight: after the ball stands on the floor, soon after, and over
# no warning mark. Three fresh starts with nothing pressed, and one where the ball is thrown at the machine at once.
#
# Evidence limit: the arena is entered as a launch enters it, out of a stage already played. The attacking ball is put on
# its way, not steered. Headless.

const WORLD := 2
const WORDS := "waking.boss_beat.10"
const SOON_S := 12.0
const WAIT_S := 30.0

var _t := T.new("waking_first_words_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	for start in 3:
		await _start("start %d, nothing pressed" % (start + 1), false)
	await _start("an attack at once", true)
	quit(_t.verdict())


func _start(label: String, attacks: bool) -> void:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.victory_lap = false
	Harness.boot(game)
	var heard: Array = []
	var tick := [0]
	game.ctx.lines.director.picked.connect(func(id: String, moment: String):
		if id.begins_with(WORDS):
			heard.append({"id": id, "moment": moment, "tick": tick[0], "warned": WhyCallout.threat_live(self)}))
	game.flow.enter_stage(game.ctx.stages.last_of(WORLD), Vector3.ZERO, false)
	for quiet in int((Director.PLACE_QUIET + 1.0) * Engine.physics_ticks_per_second):
		await physics_frame
	game.run.set_max_hp(100000.0)
	game.flow.enter_boss(Vector3.ZERO)
	var mod = Harness.module(game, WORLD)
	var stood := -1
	while tick[0] < int(WAIT_S * Engine.physics_ticks_per_second) and heard.is_empty():
		await physics_frame
		tick[0] += 1
		if stood < 0 and game.player.state.grounded:
			stood = tick[0]
		if attacks and stood >= 0 and (tick[0] - stood) % (2 * Engine.physics_ticks_per_second) == 0:
			var at: Vector3 = game.player.ball_position()
			var way: Vector3 = (mod.warden.global_position - at) * Vector3(1, 0, 1)
			game.player.reset_to(at, way.normalized() * 30.0)
	var after := float(heard[0].tick - stood) / Engine.physics_ticks_per_second if not heard.is_empty() and stood >= 0 else -1.0
	_t.check("%s: the first words come within %d s of the ball standing" % [label, int(SOON_S)], after >= 0.0 and after <= SOON_S,
		"%.1f s after it stood: %s" % [after, heard])
	_t.check("%s: they are not said over a warning" % label, not heard.is_empty() and not heard[0].warned, str(heard))
	game.free()
	await physics_frame
