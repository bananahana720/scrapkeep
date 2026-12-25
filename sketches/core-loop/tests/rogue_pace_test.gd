extends SceneTree
# smoke: fixed-fps=60 timeout=240s

# However a rogue is held back, wedged or set down again, the ball never meets it faster than a solid may be.
#   - a haul skip that is held back on its charge goes on at the pace of the charge
#   - a wall or a floor that comes up inside it pushes it out no faster than the charge
#   - one that fell through the world is set down again, and is solid for the ball only once it stands

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const KINDS := ["rogue_skip", "rogue_tender", "rogue_crane"]
const OPEN_GROUND := Vector2(0.0, 456.0)
const AWAY_M := 30.0
const HELD := 0.35
const WEDGED_M := 1.2
const FELL_M := 34.0

var t := T.new("rogue_pace_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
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
	game.run.set_max_hp(1.0e6)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(1) and game.ctx.terrain.is_ready(1) and game.flow.in_play():
			break
	Engine.max_physics_steps_per_frame = 8
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		var free := await _charge(false)
		var held := await _charge(true)
		t.check("%d Hz: its charge goes its way" % hz, free.far > 15.0, "%.1f m" % free.far)
		t.check("%d Hz: held back, it never makes up for it at one stroke" % hz, held.peak <= SolidWatch.LIMIT_MPS and held.far > 5.0,
			"%.0f m/s at the most, %.1f m" % [held.peak, held.far])
		for kind in KINDS:
			for how in ["wall", "floor"]:
				var pushed := await _wedged(kind, how)
				# The crane leaps out, and the ball passes through a body in the air.
				t.check("%d Hz, %s: a %s inside it pushes it out slowly" % [hz, kind, how], pushed.peak <= SolidWatch.LIMIT_MPS and pushed.far > 0.3,
					"%.0f m/s at the most, %.1f m" % [pushed.peak, pushed.far])
			var fell := await _falls(kind)
			t.check("%d Hz, %s: set down again, it is no solid for the ball while it is moved" % [hz, kind], fell.back and fell.bare == 0,
				"%.0f m/s, %d ticks" % [fell.peak, fell.bare])
			t.check("%d Hz, %s: then it is solid again" % [hz, kind], fell.solid)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _speed(rogue: Node3D) -> float:
	return (PhysicsServer3D.body_get_state(rogue.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY) as Vector3).length()


func _rogue(kind: String) -> Node3D:
	var ground: Vector3 = game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, 0.0)
	var rogue: Node3D = game.ctx.spawner.spawn_enemy(kind, ground + Vector3.UP * 5.0)
	rogue.global_position = ground + Vector3.UP * (rogue.half_height + 0.1)
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y + AWAY_M, Tuning.RADIUS + 0.05))
	for i in 10:
		await physics_frame
	return rogue


func _wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20.0, 16.0, 1.0)
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = at
	return wall


func _charge(held: bool) -> Dictionary:
	var rogue := await _rogue("rogue_skip")
	rogue.begin_attack_seq(Vector3.BACK * AWAY_M, 0)
	var out := {"peak": 0.0, "far": 0.0}
	var stood := rogue.global_position
	var struck := 0
	var wall: StaticBody3D = _wall(stood + Vector3.BACK * (rogue.radius + 1.5)) if held else null
	for i in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		if rogue.state != rogue.State.STRIKE:
			if struck > 0:
				break
			stood = rogue.global_position
			continue
		struck += 1
		if wall != null and struck >= HELD * Engine.physics_ticks_per_second:
			wall.free()
			wall = null
		out.peak = maxf(out.peak, _speed(rogue))
		out.far = maxf(out.far, rogue.global_position.distance_to(stood))
	rogue.free()
	return out


# Something solid that is suddenly there, well inside it.
func _wedged(kind: String, how: String) -> Dictionary:
	var rogue := await _rogue(kind)
	var out := {"peak": 0.0, "far": 0.0}
	var stood := rogue.global_position
	var solid := _wall(stood + Vector3.RIGHT * (rogue.radius + 0.5 - WEDGED_M)) if how == "wall" else _wall(stood)
	if how == "wall":
		solid.rotation.y = PI * 0.5
	else:
		solid.rotation.x = PI * 0.5
		solid.global_position.y = stood.y - rogue.half_height - 0.1 - 0.5 + WEDGED_M
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if not game.player.exceptions.holding(rogue):
			out.peak = maxf(out.peak, _speed(rogue))
		out.far = maxf(out.far, rogue.global_position.distance_to(stood))
	solid.free()
	rogue.free()
	return out


# The ball lies where it comes up again.
func _falls(kind: String) -> Dictionary:
	var rogue := await _rogue(kind)
	# Where it stands, not where it is by chance: the crane may be in the middle of a leap.
	var stood := Vector3(OPEN_GROUND.x, game.ctx.terrain.height(OPEN_GROUND.x, OPEN_GROUND.y) + rogue.half_height, OPEN_GROUND.y)
	var out := {"peak": 0.0, "bare": 0, "back": false, "solid": false}
	# The way down is the test's own doing.
	rogue.set_physics_process(false)
	rogue.global_position = stood + Vector3.DOWN * FELL_M
	for i in 3:
		await physics_frame
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x + rogue.radius + Tuning.RADIUS + 0.3, OPEN_GROUND.y, Tuning.RADIUS + 0.05))
	await physics_frame
	rogue.set_physics_process(true)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		var speed := _speed(rogue)
		out.peak = maxf(out.peak, speed)
		out.back = out.back or rogue.global_position.y > stood.y - 2.0
		out.bare += int(speed > SolidWatch.LIMIT_MPS and not game.player.exceptions.holding(rogue))
	out.solid = not game.player.exceptions.holding(rogue)
	rogue.free()
	return out
