extends SceneTree
# Reduced motion takes the swing out of his cranes and nothing else. A stolen load still hangs where the
# hook takes it from the floor, and every sweep and every lift is announced as early, by the same mark and
# the same call, as with full motion.
# PLANT --plant-dead-load -> [90 Hz with reduced motion the hook takes the hanging load]
# PLANT --plant-late-call -> [90 Hz with reduced motion each crane is announced as early]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Augments := preload("res://src/movement/augments.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const T := preload("res://tests/support/t.gd")
const WATCH_S := 30.0

var _t := T.new("brindle_calm_lift_test")
var _game
var _boss
var _calls := []
var _now := 0.0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	_game.events.boss_attack_telegraphed.connect(func(id, warn): _calls.append([_now, String(id), warn]))
	var was: bool = MotionPrefs.reduced_motion
	for hz: int in [60, 90, 120]:
		MotionPrefs.reduced_motion = false
		var full := _announced(hz)
		MotionPrefs.reduced_motion = true
		var calm := _announced(hz)
		if hz == 90 and T.plant_active("--plant-late-call"):
			calm[0] -= 0.4
		_t.check("%d Hz with reduced motion each crane is announced as early" % hz,
			full.size() >= 3 and calm.size() == full.size() and range(full.size()).all(func(i): return calm[i] >= full[i] - 1.5 / hz) and calm.min() >= Rules.CRANE_WARN - 1.5 / hz,
			"seconds from mark and call to the strike, full %s, reduced %s" % [full, calm])
		for reduced in [false, true]:
			MotionPrefs.reduced_motion = reduced
			var took: Array = await _hook(hz)
			_t.check("%d Hz with %s motion the hook takes the hanging load" % [hz, "reduced" if reduced else "full"], took[0], took[1])
	MotionPrefs.reduced_motion = was
	_game.free()
	quit(_t.verdict())


# Seconds between the moment a crane is both marked and called, and its strike.
func _announced(hz: int) -> Array:
	_enter()
	_calls.clear()
	var dt := 1.0 / hz
	var shown := {}
	var out := []
	for i in roundi(WATCH_S * hz):
		_now = i * dt
		_game.run.heal(1000.0)
		_boss.advance(dt)
		for h in _boss.active_hazards():
			if not h.attack_id.begins_with("crane"):
				continue
			var id: int = h.get_instance_id()
			if not shown.has(id):
				var called := _calls.filter(func(c): return c[1].begins_with("crane") and absf(c[0] - _now) < 1.5 * dt)
				shown[id] = _now if h.visible and not called.is_empty() else INF
			if h.is_live() and shown[id] >= 0.0:
				out.append(snappedf(_now - shown[id], 0.01))
				shown[id] = -1.0
	return out


func _enter() -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)


# A ball on the floor, a load on the port magnet, the crosshair on the load.
func _hook(hz: int) -> Array:
	_enter()
	var spot: Vector3 = _boss.arena.point_at(0.4, 22.0, 1.05)
	Harness.put_ball(_game, spot)
	var load = _boss.works.loads[0]
	_boss.works.lift(0, spot, _game.run)
	for i in 5 * hz:
		_boss.advance(1.0 / hz)
		if i % 10 == 0:
			await physics_frame
		if load.droppable():
			break
	if hz == 90 and MotionPrefs.reduced_motion and T.plant_active("--plant-dead-load"):
		load.collision_layer = 0
	var at: Vector3 = load.global_position
	var ball: Vector3 = at + (_boss.arena.global_position - at).slide(Vector3.UP).normalized().rotated(Vector3.UP, 1.2) * 14.0
	ball.y = _boss.arena.ground(ball) + 1.05
	Harness.put_ball(_game, ball)
	await physics_frame
	at = load.global_position
	var eye: Vector3 = ball + (ball - at).slide(Vector3.UP).normalized() * 8.0 + Vector3.UP * 3.0
	_game.player.kit.lock_body = null
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var aim := Harpoon.target(_game.player.kit, _game.tuning, space, [_boss.ship.hull], eye, eye.direction_to(at), ball)
	return [load.droppable() and aim.get("body") == load and aim.state != Augments.AIM_NONE,
		"load hangs %s, %.1f m over the floor, %.1f m away, aim %s" % [load.droppable(), at.y - _boss.arena.ground(at), at.distance_to(ball), aim.get("state")]]
