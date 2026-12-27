# smoke: timeout=120s fixed-fps=60
extends SceneTree

# A Warden or a boss is solid however fast it moves (up to SolidWatch.MOST_MPS), the ball's own hit on it counts, and
# its touch gives the ball no more than SolidWatch.THROWS_MPS. A chaser with the hull of a block and the name of a Warden is driven at the ball
# in the air and along the ground, at 60, 90 and 120 Hz.
# --plant=small: it counts as a small machine and lets the ball pass.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const T := preload("res://tests/support/t.gd")

const OPEN := Vector3(60.0, 0.0, 40.0)
const HIGH := 30.0
const HALF := 3.0
const START_M := 4.0
const LASTS_S := 0.5
const INSIDE_M := 0.4
# At this pace the two close in by more than the ball's radius in one tick, and the solver needs some to part them.
const STANDS_S := 0.05
const PACES := [20.0, 37.0, 52.0]
const THROW := 24.0
# What the fall and the slope add to the ball in a tick, or to its way in LASTS_S.
const FALL_MPS := 1.0


var t := T.new("big_touch_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		for pace in PACES:
			for row in [["at a still ball", Vector3.RIGHT, Vector3.ZERO, false, false], ["at a ball thrown at it", Vector3.RIGHT, Vector3.LEFT * THROW, false, true],
					["after a ball that flees", Vector3.RIGHT, Vector3.RIGHT * 10.0, false, false], ["at a ball that crosses", Vector3.RIGHT, Vector3.BACK * 10.0, false, false],
					["from below", Vector3.UP, Vector3.UP * 5.0, false, false], ["from above at a falling ball", Vector3.DOWN, Vector3.UP * 5.0, false, false],
					["along the ground", Vector3.RIGHT, Vector3.ZERO, true, false]]:
				var got := await _drive(row[1] * pace, row[2], row[3], hz)
				var label := "%d Hz, %.0f m/s %s: " % [hz, pace, row[0]]
				t.check(label + "it meets the ball and stays solid", got.met and not got.lent, str(got))
				t.check(label + "the ball does not stand inside", got.stands <= STANDS_S, "%.3f s, %.2f m" % [got.stands, got.deep])
				t.check(label + "no throw", got.gains < SolidWatch.THROWS_MPS + FALL_MPS, "%.1f m/s" % got.gains)
				# A ball that comes at it, sideways too, strikes it once. One that is only pushed strikes nothing.
				t.check(label + "the ball's own hit counts once, a push is none", got.hits.size() == int(row[4]), str(got.hits))
	Engine.physics_ticks_per_second = original
	game.free()
	quit(t.verdict())


func _drive(moves: Vector3, ball: Vector3, ground: bool, hz: int) -> Dictionary:
	var home: Vector3 = game.ctx.terrain.spawn_point(1) + OPEN
	var spot: Vector3 = game.ctx.terrain.drop_point(home.x, home.z, 1.0) + (Vector3.ZERO if ground else Vector3.UP * HIGH)
	game.player.reset_to(spot)
	for i in hz if ground else 2:
		await physics_frame
	spot = game.player.ball_position() if ground else spot
	var block = game.combat.spawn_enemy("chaser", spot + Vector3.BACK * 30.0)
	block.set_physics_process(false)
	block.set_process(false)
	block.hp = 1.0e7
	block.weight = 1000.0
	if not T.plant_active("--plant=small"):
		block.kind = "warden"
	for part in block.find_children("*", "CollisionShape3D", true, false):
		part.disabled = true
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3.ONE * HALF * 2.0
	block.add_child(shape)
	var way := moves.normalized()
	# The ground is sloped: a block that sits a little higher stays clear of it.
	var at := spot - way * (START_M + HALF) + (Vector3.UP * (HALF - 0.4) if ground else Vector3.ZERO)
	block.global_transform = Transform3D(Basis.IDENTITY, at)
	if not ground:
		game.player.reset_to(spot, ball)
	var radius: float = game.player.tuning.RADIUS
	var hits := []
	var told := func(_enemy: Node3D, how: String, _force: float): hits.append(how)
	game.player.struck.connect(told)
	await physics_frame
	var out := {"met": false, "lent": false, "deep": 0.0, "stands": 0.0, "gains": 0.0, "hits": hits}
	var run := 0
	var came: float = game.player.state.velocity.length()
	for i in roundi(LASTS_S * hz):
		at += moves / hz
		block.global_position = at
		await physics_frame
		var now: Vector3 = game.player.body().global_position
		var from: Vector3 = now - block.global_position
		var gap := from - from.clamp(-Vector3.ONE * HALF, Vector3.ONE * HALF)
		out.deep = maxf(out.deep, radius - gap.length())
		run = run + 1 if radius - gap.length() > INSIDE_M else 0
		out.stands = maxf(out.stands, float(run) / hz)
		out.met = out.met or game.player.body().touching(block)
		out.lent = out.lent or game.player.exceptions.lent(block)
		var fell: float = 0.0 if ground else game.player.tuning.f("gravity") * float(i + 1) / hz
		out.gains = maxf(out.gains, game.player.state.velocity.length() - came - fell)
	game.player.struck.disconnect(told)
	block.free()
	return out
