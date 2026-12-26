extends SceneTree
# smoke: solo timeout=600s
# A crew machine on a hillside: what the ball meets leans with what is drawn, fits as well as on the flat, never throws
# the ball off the slope, and never goes over into a ball that rests beside it.
# PLANT --plant-upright-solid -> [drill_crew fits on a slope of 30 as on the flat]
# PLANT --plant-stomp-downhill -> [90 Hz a ball that rolls downhill into a mag_trapper stays low]
# PLANT --plant-lean-into-ball -> [90 Hz a mag_trapper that goes over leaves the ball beside it alone]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Fit := preload("res://tests/enemy_contact_fit_test.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := ["hooker", "mag_trapper", "ramp_flipper", "drill_crew", "lamp_swarm", "lobber", "foreman", "chaser"]
const ROLLS := ["mag_trapper", "ramp_flipper", "drill_crew", "lamp_swarm"]
const RESTS := ["mag_trapper", "ramp_flipper", "hooker"]
const SLOPES := [20.0, 30.0]
# How much worse than on the flat a machine may fit on a slope.
const WORSE_MAX := 0.15
# On the flat a ball hops up to a metre over a machine that it hits head-on at 26 m/s.
const HOP_MAX := 1.6
# At 60 Hz a ball at 26 m/s is pushed this far in for one step before the solver has it out again.
const DEEP_MAX := 0.15
const NUDGE_MAX := 0.05
const FLOOR_Y := 250.0
const SOLID := 1 << 27
const DRAWN := 1 << 28
const START := 12.0

var _t := T.new("solid_on_slope_test")
var _game
var _measure := Fit.new()
var _floor: StaticBody3D
var _up := Vector3.UP


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(5)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.force_warden = false
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 6000:
		if _game.ctx.terrain.is_ready(1) and _game.flow.state_name() == "stage":
			break
		await process_frame
	_game.run.set_max_hp(999999.0)
	_game.ctx.calm = true
	_game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	EnemyClips.headless = true
	var flat := {}
	_lay_floor(0.0)
	for kind: String in KINDS:
		flat[kind] = await _apart(kind)
	for slope: float in SLOPES:
		_lay_floor(slope)
		for kind: String in KINDS:
			var got := await _apart(kind)
			_t.check("%s fits on a slope of %d as on the flat" % [kind, slope],
				got.x <= flat[kind].x + WORSE_MAX and got.y <= flat[kind].y + WORSE_MAX,
				"drawn past solid %.2f m, solid past drawn %.2f, on the flat %.2f and %.2f" % [got.x, got.y, flat[kind].x, flat[kind].y])
	var hz_before := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_lay_floor(30.0)
		for kind: String in ROLLS:
			await _rolls_downhill(kind, hz)
		_lay_floor(0.0)
		for kind: String in RESTS:
			await _goes_over(kind, hz)
	Engine.physics_ticks_per_second = hz_before
	EnemyClips.headless = false
	_measure.free()
	_game.free()
	quit(_t.verdict())


func _lay_floor(degrees: float) -> void:
	if _floor != null:
		_floor.free()
	_up = Vector3.UP.rotated(Vector3.FORWARD, deg_to_rad(degrees))
	_floor = StaticBody3D.new()
	_floor.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 4.0, 160.0)
	shape.shape = box
	_floor.add_child(shape)
	root.add_child(_floor)
	_floor.global_transform = Transform3D(Basis(Vector3.FORWARD, deg_to_rad(degrees)), Vector3.UP * FLOOR_Y - _up * 2.0)


func _stand(kind: String, facing: float) -> CharacterBody3D:
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(kind), Vector3.UP * (FLOOR_Y + 6.0))
	enemy.hp = 1000000.0
	if "attack_range" in enemy:
		enemy.attack_range = 0.0
	if "walk_speed" in enemy:
		enemy.walk_speed = 0.0
	enemy.global_position = Vector3.UP * (FLOOR_Y + enemy.half_height + 0.5)
	enemy.rotation.y = facing
	return enemy


func _under(enemy: Node3D) -> Vector3:
	var at := enemy.global_position - Vector3.UP * FLOOR_Y
	return enemy.global_position - Vector3.UP * (at.dot(_up) / _up.y)


# x: how far the drawing reaches past the solid where a rolling ball meets it, y: the solid past the drawing.
func _apart(kind: String) -> Vector2:
	_game.player.reset_to(Vector3(-60.0, FLOOR_Y + 60.0, 0.0))
	var enemy: CharacterBody3D = _stand(kind, 0.7)
	for i in 150:
		await physics_frame
	enemy.set_physics_process(false)
	enemy.machine.set_physics_process(false)
	if T.plant_active("--plant-upright-solid"):
		Footprint.lean(enemy, Transform3D.IDENTITY)
	enemy.collision_layer = SOLID
	var drawn := StaticBody3D.new()
	drawn.collision_layer = DRAWN
	var shape := CollisionShape3D.new()
	var triangles := ConcavePolygonShape3D.new()
	triangles.backface_collision = true
	triangles.set_faces(_measure.faces_of(enemy))
	shape.shape = triangles
	drawn.add_child(shape)
	root.add_child(drawn)
	await physics_frame
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	var out := Vector2.ZERO
	for side in 16:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / 16.0).slide(_up).normalized()
		query.motion = -way * START
		query.transform = Transform3D(Basis.IDENTITY, _under(enemy) + _up * (Tuning.RADIUS + 0.03) + way * START)
		var reach := []
		for mask in [DRAWN, SOLID]:
			query.collision_mask = mask
			reach.append(START * (1.0 - root.world_3d.direct_space_state.cast_motion(query)[1]))
		out = out.max(Vector2(reach[0] - reach[1], reach[1] - reach[0]))
	drawn.free()
	enemy.free()
	return out


func _rolls_downhill(kind: String, hz: int) -> void:
	var down := (Vector3.DOWN).slide(_up).normalized()
	var top := 0.0
	var deep := 0.0
	var met := 0
	for speed: float in [14.0, 26.0]:
		var enemy: CharacterBody3D = _stand(kind, 0.4)
		_game.player.reset_to(Vector3.UP * FLOOR_Y - down * 50.0 + _up * Tuning.RADIUS)
		for i in hz / 2:
			await physics_frame
		var at: Vector3 = enemy.global_position
		_game.player.reset_to(_under(enemy) - down * 9.0 + _up * (Tuning.RADIUS + 0.02), down * speed)
		if hz == 90 and T.plant_active("--plant-stomp-downhill"):
			_game.player.state.jumped()
		var touched := false
		for i in hz:
			await physics_frame
			if hz == 90 and T.plant_active("--plant-stomp-downhill"):
				_game.player.state.jumped()
			touched = touched or _game.player.body().touching(enemy)
			var ball: Vector3 = _game.player.ball_position()
			if ball.distance_to(at) < 9.0:
				var over := (ball - Vector3.UP * FLOOR_Y).dot(_up) - Tuning.RADIUS
				top = maxf(top, over)
				deep = minf(deep, over)
		met += int(touched)
		enemy.free()
	_t.check("%d Hz a ball that rolls downhill into a %s stays low" % [hz, kind], met > 0 and top <= HOP_MAX and deep > -DEEP_MAX,
		"%d of 2 met, %.2f m over the slope, %.2f m into it" % [met, top, -deep])


# It stands on the flat, still leaning from the hill it came down, and rights itself with a ball at rest beside it.
func _goes_over(kind: String, hz: int) -> void:
	var pushed := 0.0
	var waited := 0
	var stuck := 0
	for side in 4:
		var enemy: CharacterBody3D = _stand(kind, 0.0)
		_game.player.reset_to(Vector3(-60.0, FLOOR_Y + Tuning.RADIUS, 0.0))
		for i in hz / 2:
			await physics_frame
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * (side + 0.5) / 4.0)
		var hull: Shape3D = (enemy.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).shape
		# Away from the ball, so that it comes back over toward it.
		var tilt := Vector3.UP.slerp(-way, 1.0 / 3.0).normalized()
		enemy.stands_up = tilt
		Footprint.lean(enemy, Footprint.lean_on(enemy.global_basis.orthonormalized().inverse() * tilt, hull, -enemy.half_height / enemy.body_size))
		var reach := 0.0
		while reach < 12.0 and Footprint.solid_gap(enemy, _under(enemy) + way * reach + Vector3.UP * Tuning.RADIUS) < Tuning.RADIUS + 0.04:
			reach += 0.02
		var rests := _under(enemy) + way * reach + Vector3.UP * (Tuning.RADIUS + 0.005)
		_game.player.reset_to(rests)
		if hz == 90 and T.plant_active("--plant-lean-into-ball"):
			enemy.stands_up = Vector3.UP
			Footprint.lean(enemy, Transform3D.IDENTITY)
		for i in hz / 2:
			await physics_frame
			pushed = maxf(pushed, ((_game.player.ball_position() - rests) * Vector3(1.0, 0.0, 1.0)).length())
		waited += int(enemy.stands_up.y < 0.999)
		_game.player.reset_to(Vector3(-60.0, FLOOR_Y + Tuning.RADIUS, 0.0))
		for i in hz / 2:
			await physics_frame
		stuck += int(enemy.stands_up.y < 0.9999)
		enemy.free()
	_t.check("%d Hz a %s that goes over leaves the ball beside it alone" % [hz, kind], pushed <= NUDGE_MAX and waited > 0,
		"the ball was pushed %.2f m, %d of 4 waited for it" % [pushed, waited])
	_t.check("%d Hz a %s stands up again when the ball is gone" % [hz, kind], stuck == 0, "%d of 4 still lean" % stuck)
