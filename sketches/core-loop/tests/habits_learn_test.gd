extends SceneTree

# The machines learn a pilot's favourite act fight by fight, and forget it again.
const Game := preload("res://src/game.gd")
const Habits := preload("res://src/combat/habits.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rows := preload("res://src/combat/habit_rows.gd")
const Events := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")
const TICK_RATES := [60, 90, 120]

var t := T.new("habits_learn_test")
var said := []
var _pack := 0


func _initialize() -> void:
	_run.call_deferred()


func _fresh(world := 1, park := 2) -> Habits:
	said.clear()
	var events := Events.new()
	root.add_child(events)
	events.habit_stepped.connect(func(act: String, step: int, at: int): said.append([act, step, at]))
	var habits := Habits.new()
	habits.bind(events)
	habits.enter(world, park)
	return habits


# `blows` are [source, by hook]. Quiet follows, and with it the end of the fight.
func _fight(habits: Habits, blows: Array, hz := 90) -> void:
	_pack += 1
	for blow in blows:
		habits.fell(_pack, blow[0], blow[1])
	for i in int(ceilf((Rows.COUNT.quiet_s + 0.1) * hz)):
		habits.tick(1.0 / hz)


func _run() -> void:
	var hooked := [["ram", true], ["slam", true], ["ram", false]]
	var rammed := [["ram", false], ["ram", false], ["slam", true]]
	for hz in TICK_RATES:
		var habits := _fresh()
		var steps := []
		for i in 7:
			_fight(habits, hooked, hz)
			steps.append(habits.step_of(Rows.HOOK))
		t.eq("%d Hz: three fights, then a step a fight, then gone" % hz, steps, [0, 0, 1, 2, 3, 4, 0])
	var known := _fresh()
	for i in 4:
		_fight(known, hooked)
	t.eq("one post at the second step", known.prepares(Rows.HOOK), 1)
	_fight(known, rammed)
	t.eq("another act, and it is forgotten", known.step_of(Rows.HOOK), 0)
	t.eq("nothing is prepared then", known.prepares(Rows.HOOK), 0)
	t.eq("each step was told once", said, [["hook", 1, 2], ["hook", 2, 2], ["hook", 0, 2]])
	for i in 4:
		_fight(known, hooked)
	t.eq("two fights do not count after that", known.step_of(Rows.HOOK), 0)
	_fight(known, hooked)
	t.eq("then they notice again", known.step_of(Rows.HOOK), 1)
	known.enter(1, 3)
	t.eq("the next park of this world still knows", known.step_of(Rows.HOOK), 1)
	known.enter(2, 1)
	t.eq("a new world does not", known.step_of(Rows.HOOK), 0)

	var small := _fresh()
	for i in 6:
		_fight(small, [["ram", true], ["ram", true]])
	t.eq("two machines are no fight", small.step_of(Rows.HOOK), 0)
	for i in 6:
		_fight(small, rammed)
	t.eq("an act this world does not learn stays unknown", [small.step_of(Rows.RAM), said], [0, []])
	for i in 6:
		_fight(small, hooked if i % 2 == 0 else rammed)
	t.eq("mixed fights teach nothing", small.step_of(Rows.HOOK), 0)

	var early := _fresh(1, 1)
	for i in 4:
		_fight(early, hooked)
	t.eq("the first park teaches them", early.step_of(Rows.HOOK), 2)
	t.eq("and nothing is prepared in it", early.prepares(Rows.HOOK), 0)
	_pack += 1
	for blow in hooked:
		early.fell(_pack, blow[0], blow[1])
	early.enter(1, 2)
	t.eq("a fight cut short by the way out still counts", early.step_of(Rows.HOOK), 3)
	t.eq("two posts at the third step", early.prepares(Rows.HOOK), 2)
	early.reset("x")
	t.eq("a new run knows nothing", early.step_of(Rows.HOOK), 0)
	await _in_the_game()
	quit(t.verdict())


# The real way: machines of one pack fall in the game, by blows with their real names.
func _in_the_game() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 3:
		await physics_frame
	var habits: Habits = game.ctx.spawner.fleet.habits
	var noticed := false
	var told := []
	game.ctx.events.habit_stepped.connect(func(act: String, step: int, _park: int): told.append([act, step]))
	for hooked in [true, true, true, false]:
		_pack += 1
		for i in 3:
			var ball: Vector3 = game.player.ball_position()
			var enemy: Node3D = game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(30.0 + 4.0 * i, 1.0, 0.0))
			enemy.set_meta("pack_seq", 5000 + _pack)
			await physics_frame
			if hooked:
				game.player.smash_landing = enemy
			game.ctx.spawner.strike(enemy, "ram", 900.0)
			game.player.smash_landing = null
			t.check("the blow finishes it", not is_instance_valid(enemy) or enemy.is_dead())
			await physics_frame
		habits.tick(Rows.COUNT.quiet_s + 0.1)
		noticed = noticed or habits.step_of(Rows.HOOK) == Rows.NOTICED
	t.check("three hooked packs in the game and they notice", noticed)
	t.eq("a rammed pack and they forget", habits.step_of(Rows.HOOK), 0)
	t.eq("because that ram had a name", told.back(), [Rows.HOOK, 0])
	game.queue_free()
	await process_frame
