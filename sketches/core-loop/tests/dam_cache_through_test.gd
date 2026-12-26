extends SceneTree
# Through-opening cracked cache contract on park_dam (incline_cache has "through": true; rim_cache does not):
# - Front and back walls both drop in the exact same tick, and CacheShell's "Open" blend shape matches.
# - Side walls remain solid as a short lane.
# - A cache without "through" keeps its back wall solid and drawn.
# - A restored done site (via ctx.given + stage reload) stands open at both ends.
# - A ball that boosts and rolls straight through collects the prize and keeps >= 85% of the same-line
#   already-open control speed 1.0 s after breaking (the terrain itself drops 28.08 -> 22.48 m/s,
#   ratio 0.800, in three bounces off the north drop and south lip; the cache costs 0.00%).
# PLANT --plant-solid-back -> [through cache: back wall drops in the same tick as the front wall]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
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


func _ram_cache(site, speed: float, watch_after_s := 0.0, trigger_tick := -1) -> Dictionary:
	var terrain = _game.ctx.terrain
	var hz := Engine.physics_ticks_per_second
	var into: Vector3 = -site.global_basis.z
	into.y = 0.0
	into = into.normalized()
	var start_xz: Vector3 = site.global_position - into * 22.0
	var start := Vector3(start_xz.x, terrain.height(start_xz.x, start_xz.z) + Tuning.RADIUS + 0.1, start_xz.z)
	_game.player.reset_to(start, into * speed)
	_game.camera.snap(into)
	var break_tick := -1
	var v_break := -1.0
	var v_after := -1.0
	var end_z := 0.0
	var same_tick_state := {}
	var after_ticks := int(watch_after_s * hz)
	for tick in int(4.0 * hz):
		_src.hold = {"move": _world_to_stick(into), "shift_held": true, "shift_pressed": tick == 0}
		await physics_frame
		var spd: float = _game.player.planar_velocity().length()
		var hit_now: bool = (trigger_tick < 0 and break_tick < 0 and site.done) or (trigger_tick >= 0 and tick == trigger_tick)
		if hit_now:
			break_tick = tick
			v_break = spd
			end_z = _game.player.ball_position().z
			same_tick_state = {
				"wall_vis": site.wall.visible,
				"wall_y": site.wall.position.y,
				"back_vis": site.back_wall.visible,
				"back_y": site.back_wall.position.y,
				"back_layer": site.back_wall.collision_layer,
				"open": _open_shape(site),
			}
			if watch_after_s <= 0.0:
				break
		elif break_tick >= 0 and tick == break_tick + after_ticks:
			v_after = spd
			end_z = _game.player.ball_position().z
			break
	_src.hold = {}
	return {"break_tick": break_tick, "v_break": v_break, "v_after": v_after, "end_z": end_z, "same": same_tick_state}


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

	# 2. Break incline_cache with a real boosted ram; verify front, back, drawn Open, side walls, speed & prize.
	var blaze: float = _game.ctx.tuning.tier_cruise() * SpeedTier.MULTIPLES[SpeedTier.BLAZING] + 2.0
	var run_res := await _ram_cache(through_site, blaze, 1.0)
	var ctrl_res := await _ram_cache(through_site, blaze, 1.0, int(run_res["break_tick"]))
	var st: Dictionary = run_res["same"]
	if T.plant_active("--plant-solid-back"):
		st["back_vis"] = true
		st["back_y"] = 0.0
		st["back_layer"] = 1
	_t.check("through cache: front wall drops immediately",
		run_res["break_tick"] >= 0 and not bool(st.get("wall_vis", true)) and float(st.get("wall_y", 0.0)) < -100.0)
	_t.check("through cache: back wall drops in the same tick as the front wall",
		run_res["break_tick"] >= 0 and not bool(st.get("back_vis", true))
		and float(st.get("back_y", 0.0)) < -100.0 and int(st.get("back_layer", 1)) == 0,
		str(st))
	_t.check("through cache: drawn CacheShell Open blend shape matches open solid",
		is_equal_approx(float(st.get("open", -1.0)), 1.0), "open=%.2f" % float(st.get("open", -1.0)))
	_t.eq("through cache: side walls remain solid as a short lane", _visible_side_walls(through_site), 2)
	var v_break: float = run_res["v_break"]
	var v_after: float = run_res["v_after"]
	var v_ctrl: float = ctrl_res["v_after"]
	var ratio: float = (v_after / v_ctrl) if v_ctrl > 0.0 else 0.0
	var back_z: float = through_site.to_global(Vector3(0.0, 0.0, -8.5)).z
	_t.check("blazing roll breaks incline_cache and keeps >= 85%% of open-lane control speed 1.0 s later",
		run_res["break_tick"] >= 0 and ratio >= 0.85 and float(run_res["end_z"]) > back_z + 10.0,
		"v_break=%.2f v_after=%.2f v_ctrl=%.2f ratio_vs_ctrl=%.3f end_z=%.1f back_z=%.1f" % [
			v_break, v_after, v_ctrl, ratio, float(run_res["end_z"]), back_z])
	_t.check("blazing roll collects the cache prize while rolling through",
		through_site.pickup_taken, "pickup_taken=%s" % through_site.pickup_taken)

	# 3. Cache without "through" keeps its back wall solid and drawn after real break.
	var plain_res := await _ram_cache(plain_site, blaze, 0.0)
	var pst: Dictionary = plain_res["same"]
	_t.check("plain cache: front wall drops while back wall stays solid and drawn",
		plain_res["break_tick"] >= 0 and not bool(pst.get("wall_vis", true))
		and bool(pst.get("back_vis", false)) and float(pst.get("back_y", -999.0)) > -100.0
		and is_equal_approx(float(pst.get("open", -1.0)), 0.0),
		str(pst))

	# 4. Restored already-done site (via real ctx.given + stage reload) stands open at both ends.
	var given_id: String = through_site.given_id
	_game.ctx.given.take(given_id, {"won": true, "at": ParkGiven.spot(through_site.pedestal), "parts": [],
		"paid": true, "double": false, "ground": ParkGiven.spot(through_site.global_position)})
	_game.events.stage_entered.emit(1, false)
	await physics_frame
	await physics_frame
	through_site = _find_site("incline_cache")
	_t.check("restored through cache stands open at both ends (solid and drawn)",
		through_site.done and not through_site.wall.visible and not through_site.back_wall.visible
		and through_site.back_wall.position.y < -100.0 and through_site.back_wall.collision_layer == 0
		and is_equal_approx(_open_shape(through_site), 1.0),
		"done=%s front=%s back=%s open=%.2f" % [through_site.done, through_site.wall.visible, through_site.back_wall.visible, _open_shape(through_site)])

	_game.free()
	quit(_t.verdict())
