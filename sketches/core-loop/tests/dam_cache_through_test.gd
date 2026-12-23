extends SceneTree
# Through-opening cracked cache contract on park_dam (incline_cache has "through": true; rim_cache does not):
# - Front and back walls both drop in the exact same tick, and CacheShell's "Open" blend shape matches.
# - Side walls remain solid as a short lane.
# - A cache without "through" keeps its back wall solid and drawn.
# - A restored done site (_stand_over) stands open at both ends.
# - A blazing ball rolling straight through keeps >= 85% speed 1.0 s after breaking and collects the prize.
# PLANT --plant-solid-back -> [through cache: back wall drops in the same tick as the front wall]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("dam_cache_through_test")
var _game
var _src := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _find_site(row_id: String):
	for s in _game.world.activities.sites:
		if is_instance_valid(s) and String(s.row_id) == row_id:
			return s
	return null


func _open_shape(s) -> float:
	if s.shell == null:
		return -1.0
	var idx: int = s.shell.find_blend_shape_by_name("Open")
	return s.shell.get_blend_shape_value(idx) if idx >= 0 else -1.0


func _visible_side_walls(s) -> int:
	var count := 0
	for body: StaticBody3D in s.find_children("*", "StaticBody3D", true, false):
		if body != s.wall and body != s.back_wall and body.visible and body.position.y > -100.0:
			count += 1
	return count


func _reset_stage() -> void:
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame


func _world_to_stick(wish: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var rgt := Vector3(cos(yaw), 0.0, -sin(yaw))
	return Vector2(wish.dot(rgt), wish.dot(fwd)).normalized()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _reset_stage()

	var through_site = _find_site("incline_cache")
	var plain_site = _find_site("rim_cache")
	if not _t.check("both incline_cache and rim_cache exist on park_dam", through_site != null and plain_site != null):
		_game.free()
		quit(_t.verdict())
		return

	# 1. Before breaking: both walls solid and drawn, Open blend shape == 0.0.
	_t.check("incline_cache carries through=true and rim_cache does not",
		bool(through_site.rule.get("through", false)) and not bool(plain_site.rule.get("through", false)))
	_t.check("before break: incline_cache front, back and shell are shut",
		through_site.wall.visible and through_site.back_wall.visible and through_site.back_wall.position.y > -100.0
		and is_equal_approx(_open_shape(through_site), 0.0),
		"open=%.2f back_y=%.1f" % [_open_shape(through_site), through_site.back_wall.position.y])

	# 2. Same-tick break check (zero awaits between _break_wall and assertions).
	var back_pos_before: Vector3 = through_site.back_wall.position
	var back_layer_before: int = through_site.back_wall.collision_layer
	_game.world.activities._break_wall(through_site)
	if T.plant_active("--plant-solid-back"):
		through_site.back_wall.position = back_pos_before
		through_site.back_wall.visible = true
		through_site.back_wall.collision_layer = back_layer_before
	_t.check("through cache: front wall drops immediately",
		not through_site.wall.visible and through_site.wall.position.y < -100.0)
	_t.check("through cache: back wall drops in the same tick as the front wall",
		not through_site.back_wall.visible and through_site.back_wall.position.y < -100.0 and through_site.back_wall.collision_layer == 0,
		"vis=%s y=%.1f layer=%d" % [through_site.back_wall.visible, through_site.back_wall.position.y, through_site.back_wall.collision_layer])
	_t.check("through cache: drawn CacheShell Open blend shape matches open solid",
		is_equal_approx(_open_shape(through_site), 1.0), "open=%.2f" % _open_shape(through_site))
	_t.eq("through cache: side walls remain solid as a short lane", _visible_side_walls(through_site), 2)

	# 3. Cache without "through" keeps its back wall solid and drawn.
	_game.world.activities._break_wall(plain_site)
	_t.check("plain cache: front wall drops while back wall stays solid and drawn",
		not plain_site.wall.visible and plain_site.back_wall.visible and plain_site.back_wall.position.y > -100.0
		and is_equal_approx(_open_shape(plain_site), 0.0),
		"front_vis=%s back_vis=%s open=%.2f" % [plain_site.wall.visible, plain_site.back_wall.visible, _open_shape(plain_site)])

	# 4. Restored already-done site stands open at both ends.
	await _reset_stage()
	through_site = _find_site("incline_cache")
	_game.world.activities._stand_over(through_site, {"won": true, "paid": true})
	_t.check("restored through cache stands open at both ends (solid and drawn)",
		not through_site.wall.visible and not through_site.back_wall.visible
		and through_site.back_wall.position.y < -100.0 and through_site.back_wall.collision_layer == 0
		and is_equal_approx(_open_shape(through_site), 1.0),
		"front=%s back=%s open=%.2f" % [through_site.wall.visible, through_site.back_wall.visible, _open_shape(through_site)])

	# 5. Blazing roll-through keeps >= 85% speed 1.0 s after break and collects the prize.
	await _reset_stage()
	through_site = _find_site("incline_cache")
	var terrain = _game.ctx.terrain
	var hz := Engine.physics_ticks_per_second
	var into: Vector3 = -through_site.global_basis.z
	into.y = 0.0
	into = into.normalized()
	var start_xz: Vector3 = through_site.global_position - into * 22.0
	var start := Vector3(start_xz.x, terrain.height(start_xz.x, start_xz.z) + Tuning.RADIUS + 0.1, start_xz.z)
	var blaze: float = _game.ctx.tuning.tier_cruise() * SpeedTier.MULTIPLES[SpeedTier.BLAZING] + 2.0
	_game.player.reset_to(start, into * blaze)
	_game.camera.snap(into)
	var break_tick := -1
	var v_break := -1.0
	var v_after := -1.0
	for tick in int(4.0 * hz):
		_src.hold = {"move": _world_to_stick(into), "shift_held": true}
		await physics_frame
		var spd: float = _game.player.planar_velocity().length()
		if break_tick < 0 and through_site.done:
			break_tick = tick
			v_break = spd
		elif break_tick >= 0 and tick == break_tick + hz:
			v_after = spd
			break
	_src.hold = {}
	var ratio: float = (v_after / v_break) if v_break > 0.0 else 0.0
	var back_z: float = through_site.to_global(Vector3(0.0, 0.0, -8.5)).z
	_t.check("blazing roll breaks incline_cache and keeps >= 85%% speed 1.0 s later",
		break_tick >= 0 and ratio >= 0.85 and _game.player.ball_position().z > back_z + 10.0,
		"v_break=%.2f v_after=%.2f ratio=%.3f end_z=%.1f back_z=%.1f" % [v_break, v_after, ratio, _game.player.ball_position().z, back_z])
	_t.check("blazing roll collects the cache prize while rolling through",
		through_site.pickup_taken, "pickup_taken=%s" % through_site.pickup_taken)

	_game.free()
	quit(_t.verdict())
