# smoke: timeout=240s (the live Mind, headless)
extends SceneTree
# guards: src/boss/mind.gd _step_clock _step_foot _on_weight_fell
# guards: src/boss/mind_clock_hand.gd _skin surface

# A ball that rolls at the open Mind hits it, and the hand that has just come down on it never stands in its way.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const ROLL := 14.0
const CYCLES := 6

var t := T.new("mind_roll_in_test")
var game
var mind


func _initialize() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.boot(game)
	Harness.enter_world(game, 3)
	mind = Harness.module(game, 3)
	game.run.set_max_hp(100000.0)
	t.check("a roll at 8 m/s counts", await _roll_in(5.5, 0.0, 8.0))
	t.check("a nudge at 4 m/s does not", not await _roll_in(4.6, 0.0, 4.0))
	for from in [9.0, 13.0, 18.0, 24.0]:
		for off in [0.0, 1.5]:
			t.check("from %d m, %.1f m off the hand's line, the ball gets in" % [from, off], await _roll_in(from, off, ROLL))
	await _left_alone(CYCLES)
	game.queue_free()
	await process_frame
	quit(t.verdict())


# The ball is put on the hand's line, `off` metres to one side, and rolls at the Mind as the hand comes down.
func _roll_in(from: float, off: float, speed: float) -> bool:
	while mind.phase != 1 or not mind.beat.running or mind.beat.count() != 3:
		await physics_frame
	while mind.beat.count() != 4:
		await physics_frame
	mind.guard.start_piece()
	var hub: Vector3 = mind.room.global_position + Vector3.UP
	var at: Vector3 = hub + mind.hand.heading * from + mind.hand.heading.cross(Vector3.UP) * off
	var way := (hub - at).normalized()
	var player = game.player
	player.reset_to(at, way * speed)
	while mind.guard_open() and mind.guard.blows == 0:
		var look: Basis = game.camera.yaw_basis()
		way = (hub - player.ball_position()).normalized()
		player.source.hold = {"move": Vector2(way.dot(look.x), way.dot(-look.z))} if speed >= ROLL else {}
		await physics_frame
	player.source.hold = {}
	var struck: bool = mind.guard.blows > 0
	mind.guard.start_piece()
	player.reset_to(hub + mind.hand.heading * 20.0, Vector3.ZERO)
	return struck


# A player who lands nothing is given a longer opening. The hand still lifts with the guard, so it is never swung over
# the floor while a ball can touch it.
func _left_alone(cycles: int) -> void:
	var hand = mind.hand
	var way: Vector3 = hand.heading
	var turned := 0.0
	var late := 0
	var longest := 0
	var open := 0
	var wound := 0
	var count: int = mind.beat.count()
	while wound < cycles:
		await physics_frame
		turned = maxf(turned, hand.heading.angle_to(way)) if hand.solid() else turned
		way = hand.heading
		late += 1 if hand.lying() and not mind.guard_open() else 0
		open = open + 1 if mind.guard_open() else 0
		longest = maxi(longest, open)
		wound += 1 if mind.beat.count() == 0 and count != 0 else 0
		count = mind.beat.count()
	var usual: float = mind.OPEN_COUNTS[0] * mind.beat.seconds
	t.check("a player who lands nothing gets a longer opening", longest / 90.0 > usual + 0.5, "%.1f s, usually %.1f s" % [longest / 90.0, usual])
	t.check("the hand never turns while a ball can touch it", turned < 0.01, "%.0f degrees" % rad_to_deg(turned))
	t.check("the hand lifts when the guard shuts", late <= cycles, "%d ticks late" % late)
