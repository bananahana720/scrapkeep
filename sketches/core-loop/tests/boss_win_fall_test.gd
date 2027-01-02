# smoke: solo
extends SceneTree
# guards: src/core/flow.gd physics_step
# A ball that goes over the edge after the last blow comes back, as it does in the fight. The win used to
# leave it to fall: hundreds of metres under Brindle's bowl, past the last scene and the gates.
#
# Evidence limit: the ball is placed just outside the edge, and the last blow is dealt by the harness.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Boss := preload("res://src/boss/boss.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")
# One run of all of it takes eight minutes. The names of the files, and who each of them beats at which tick rate.
const SHARES := {
	"boss_win_fall_test": ["Brindle 60"],
	"boss_win_fall_90_test": ["Brindle 90"],
	"boss_win_fall_120_test": ["Brindle 120", "the ending 120"],
	"boss_win_fall_waking_test": ["the Waking 60", "the Waking 90", "the Waking 120"],
	"boss_win_fall_mind_test": ["the Mind 60", "the Mind 90", "the Mind 120"],
	"boss_win_fall_ending_test": ["the ending 60", "the ending 90"],
}
const ENDING := "the ending"
const RATES: Array[int] = [60, 90, 120]

# How far out of the middle the ball goes over: past the bowl's wall, off the pad, between the hall's wall and its limit.
const OUT := {1: 70.0, 2: 40.0, 3: 48.0}
const NAMES := {1: "Brindle", 2: "the Waking", 3: "the Mind"}
# One tick of falling fast, and no more.
const SLACK := 3.0
const LIMIT := 20.0

var _t := T.new(Shares.suite(self))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var file := Shares.suite(self)
	if file == "boss_win_fall_test":
		var parts := []
		for who: String in NAMES.values() + [ENDING]:
			for hz in RATES:
				parts.append("%s %d" % [who, hz])
		Shares.check_whole(_t, SHARES, parts)
	for part: String in SHARES[file]:
		var hz := int(part.get_slice(" ", part.get_slice_count(" ") - 1))
		var who := part.trim_suffix(" %d" % hz)
		Engine.physics_ticks_per_second = hz
		if who == ENDING:
			await _ending(hz)
		else:
			await _go_over(NAMES.find_key(who), hz)
	quit(_t.verdict())


func _go_over(world: int, hz: int) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.start_run(game)
	if world == 1:
		Harness.enter(game, Vector3(18.0, 0.0, 0.0))
	else:
		ModuleHarness.enter_world(game, world)
	for tick in 10:
		await physics_frame
	var boss = game.ctx.boss
	var middle: Vector3 = boss.arena.global_position if world == 1 else boss.pad.global_position
	var tag := "%d Hz, %s: " % [hz, NAMES[world]]
	if world == 1:
		Harness.defeat(game)
	else:
		boss.warden.died.emit(boss.warden.global_position, 0)
	_t.eq(tag + "the fight is won", game.flow.state_name(), "victory")
	var net: float = boss.floor_y()
	Harness.put_ball(game, Vector3(middle.x + OUT[world], net + 12.0, middle.z))
	var lowest := INF
	var back := false
	# Two gates may hold the win open until the player picks one or their time is up.
	var held: bool = boss.has_method("choice_open") and boss.choice_open()
	var left := LIMIT + (Boss.CHOICE_LIMIT_S if held else 0.0)
	while left > 0.0:
		await physics_frame
		left -= 1.0 / hz
		if game.flow.state_name() != "victory":
			break
		var ball: Vector3 = game.player.shown_position()
		lowest = minf(lowest, ball.y - net)
		back = Vector2(ball.x - middle.x, ball.z - middle.z).length() < OUT[world] - 5.0 and ball.y > net
	_t.check(tag + "the ball does not fall away", lowest > -SLACK, "%.1f m under the net" % -lowest)
	_t.check(tag + "it plays the win on the floor", back)
	_t.check(tag + "the win ends", left > 0.0)
	game.free()
	await physics_frame


# Once the ending has taken the hall down there is no floor to go back to, and the ball waits where it is.
func _ending(hz: int) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	for tick in hz / 3:
		await physics_frame
	game.events.boss_defeated.emit()
	for tick in int(LIMIT * hz):
		if is_instance_valid(game.flow.lap):
			break
		await physics_frame
	var tag := "%d Hz, the ending: " % hz
	_t.check(tag + "it begins", is_instance_valid(game.flow.lap) and game.flow.state_name() == "victory", game.flow.state_name())
	var under: Vector3 = game.player.shown_position() + Vector3.DOWN * 400.0
	game.player.reset_to(under, Vector3.ZERO)
	for tick in 5:
		await physics_frame
	var ball: Vector3 = game.player.shown_position()
	_t.check(tag + "the ball is not put back into a hall that is gone", game.flow.state_name() == "victory" and ball.distance_to(under) < SLACK, "%.1f m away" % ball.distance_to(under))
	game.free()
	await physics_frame
