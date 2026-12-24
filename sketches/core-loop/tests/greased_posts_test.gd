extends SceneTree

# A crew that knows the hook smears the posts beside its home: seen from afar, never all of them, never in the first
# park. The hook bites a smeared post, and the ball keeps its speed when the line slides off.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rows := preload("res://src/combat/habit_rows.gd")
const T := preload("res://tests/support/t.gd")
const TICK_RATES := [60, 90, 120]

var t := T.new("greased_posts_test")
var game
var _pack := 7000


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _hooked_fight() -> void:
	_pack += 1
	var habits = game.ctx.spawner.fleet.habits
	for i in 3:
		habits.fell(_pack, "ram", true)
	habits.tick(Rows.COUNT.quiet_s + 0.1)


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _frames(3)
	var greased = game.world.greased_posts
	var habits = game.ctx.spawner.fleet.habits
	for i in 4:
		_hooked_fight()
	await _frames(3)
	t.eq("they try it", habits.step_of(Rows.HOOK), Rows.TRIES)
	t.eq("the first park stays clean", greased.shown(), 0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(5)
	t.eq("they still know it in the second park", habits.step_of(Rows.HOOK), Rows.TRIES)
	t.eq("one post is smeared there", greased.shown(), 1)
	_hooked_fight()
	var post: Vector3 = greased.places()[0] if greased.shown() > 0 else Vector3.ZERO
	game.player.reset_to(post + Vector3(40.0, 5.0, 0.0))
	await _frames(3)
	t.eq("nothing changes beside the ball", greased.shown(), 1)
	game.player.reset_to(post + Vector3(200.0, 60.0, 0.0))
	await _frames(3)
	t.eq("two are smeared once it is away", greased.shown(), 2)
	var clean := 0
	for field in game.ctx.terrain.park_rows(2).anchor_fields().values():
		for at: Vector2 in field:
			var there := Vector3(at.x, game.ctx.terrain.height(at.x, at.y) + 33.0, at.y)
			if there.distance_to(post) - 33.0 < greased.REACH_M and not greased.greased_at(there):
				clean += 1
	t.check("and one near there stays clean", clean >= 1, str(clean))
	t.check("the foot of a smeared post is clean", not greased.greased_at(post + Vector3.UP * 10.0))
	await _line(post, "known", false)
	_hooked_fight()
	t.eq("the grease has a hole", habits.step_of(Rows.HOOK), Rows.HOLE)
	for hz in TICK_RATES:
		Engine.physics_ticks_per_second = hz
		await _line(post, "hole at %d Hz" % hz, true)
	Engine.physics_ticks_per_second = 90
	_hooked_fight()
	game.player.reset_to(post + Vector3(200.0, 60.0, 0.0))
	await _frames(3)
	t.eq("forgotten, and wiped once it is away", greased.shown(), 0)
	game.queue_free()
	await process_frame
	quit(t.verdict())


# A line to the smeared band. In the last step it slides off soon; the ball goes on with the speed it had.
func _line(post: Vector3, label: String, slides: bool) -> void:
	var player = game.player
	player.reset_to(post + Vector3(-25.0, 37.0, 6.0), Vector3(20.0, 0.0, 0.0))
	await _frames(2)
	player.grapple_to(post + Vector3(-2.0, 33.0, 0.0), Vector3.LEFT)
	t.check("%s: the hook bites" % label, player.kit.hooked)
	var held := 0.0
	var before := 0.0
	var after := 0.0
	while held < 0.8:
		before = player.state.velocity.length()
		await physics_frame
		held += 1.0 / Engine.physics_ticks_per_second
		if not player.kit.hooked:
			after = player.state.velocity.length()
			break
	t.eq("%s: it slides off" % label, not player.kit.hooked, slides)
	if slides:
		t.check("%s: after a third of a second" % label, held > 0.3 and held < 0.42, str(held))
		t.check("%s: and takes no speed" % label, after >= before - 0.5, str([before, after]))
	player.release_grapple()
	await _frames(2)
