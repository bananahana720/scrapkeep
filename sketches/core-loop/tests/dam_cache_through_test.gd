extends SceneTree
# Through-opening cracked cache contract on park_dam (both incline_cache and rim_cache have "through": true):
# - For each through cache (incline_cache, rim_cache):
#   * Front and back walls both drop in the exact same tick, and CacheShell's "Open" blend shape matches.
#   * Side walls remain solid as a short lane.
#   * No entrance post stands less than 6 m from the middle line (width 12.6 -> +/-6.3 m).
#   * A blazing ball rolling straight through (middle, +/-2 m, and +/-4 m off-centre starting 22 m before
#     the front, passing the entrance posts at 12 m) collects the prize, exits behind, and keeps >= 85% of
#     the same-line already-open control speed 1.0 s after breaking.
# - Plain example (b): on a freshly built stage (ctx.given reset), rim_cache with "through" erased from its
#   rule keeps its back wall solid and drawn after a real blazing break.
# - A restored done site (via ctx.given + stage reload) stands open at both ends.
# PLANT --plant-solid-back -> [incline_cache: back wall drops in the same tick as the front wall]
# PLANT --plant-solid-back -> [rim_cache: back wall drops in the same tick as the front wall]
# PLANT --plant-plain-keeps-through -> [plain cache: front wall drops while back wall stays solid and drawn]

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
	# Only the cache's own direct-child side-wall bodies (activities.gd:1555-1556), not interior terrain blocks.
	var count := 0
	for child: Node in s.get_children():
		if child is StaticBody3D and child != s.wall and child != s.back_wall:
			var body := child as StaticBody3D
			if body.visible and body.position.y > -100.0:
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


func _post_positions(site) -> Dictionary:
	# Entrance posts are drawn-only markers (activities.gd:1456-1470, no StaticBody3D); Godot auto-renames the second
	# "PocketPost" sibling to @MeshInstance3D@<N>, so read direct children of Interior_<id> past the terrain blocks.
	var posts: Array[Vector3] = []
	var solid := false
	var interior_root: Node = site.get_node_or_null("Interior_" + String(site.interior.id))
	if interior_root != null:
		var skip: int = site.interior.terrain.size()
		for i in range(skip, interior_root.get_child_count()):
			var child: Node = interior_root.get_child(i)
			if child is Node3D:
				posts.append((child as Node3D).global_position)
				if not child.find_children("*", "StaticBody3D", true, false).is_empty():
					solid = true
	return {"posts": posts, "solid": solid}


func _ram_cache(site, speed: float, watch_after_s := 0.0, trigger_tick := -1, lane_offset := 0.0) -> Dictionary:
	var terrain = _game.ctx.terrain
	var hz := Engine.physics_ticks_per_second
	var into: Vector3 = -site.global_basis.z
	into.y = 0.0
	into = into.normalized()
	var side: Vector3 = site.global_basis.x
	side.y = 0.0
	side = side.normalized()
	var post_info := _post_positions(site)
	var posts: Array = post_info["posts"]
	var start_xz: Vector3 = site.global_position - into * 22.0 + side * lane_offset
	var start := Vector3(start_xz.x, terrain.height(start_xz.x, start_xz.z) + Tuning.RADIUS + 0.1, start_xz.z)
	_game.player.reset_to(start, into * speed)
	_game.camera.snap(into)
	var break_tick := -1
	var v_break := -1.0
	var v_after := -1.0
	var end_pos := Vector3.ZERO
	var same_tick_state := {}
	var touched_post := false
	var after_ticks := int(watch_after_s * hz)
	for tick in int(4.0 * hz):
		_src.hold = {"move": _world_to_stick(into), "shift_held": true}
		await physics_frame
		var pos: Vector3 = _game.player.ball_position()
		for pp in posts:
			if Vector2(pos.x - pp.x, pos.z - pp.z).length() <= Tuning.RADIUS + 0.32 and absf(pos.y - pp.y) <= 2.5:
				touched_post = true
		var spd: float = _game.player.planar_velocity().length()
		var hit_now: bool = (trigger_tick < 0 and break_tick < 0 and site.done) or (trigger_tick >= 0 and tick == trigger_tick)
		if hit_now:
			break_tick = tick
			v_break = spd
			end_pos = pos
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
			end_pos = pos
			break
	_src.hold = {}
	return {
		"break_tick": break_tick, "v_break": v_break, "v_after": v_after, "end_pos": end_pos,
		"into": into, "same": same_tick_state, "touched_post": touched_post,
		"posts_solid": bool(post_info["solid"]), "post_count": posts.size(),
	}


func _check_offset_lanes(row_id: String, blaze: float) -> void:
	for offset in [-2.0, 2.0, -4.0, 4.0]:
		_game.ctx.given.begin()
		await _reset_stage()
		var site = _find_site(row_id)
		if site == null:
			if absf(offset) <= 2.5:
				_t.check("%s lane %+.0f m: site exists" % [row_id, offset], false)
			continue
		var run_res := await _ram_cache(site, blaze, 1.0, -1, offset)
		var ctrl_tick := int(run_res["break_tick"]) if int(run_res["break_tick"]) >= 0 else int(0.8 * Engine.physics_ticks_per_second)
		var ctrl_res := await _ram_cache(site, blaze, 1.0, ctrl_tick, offset)
		var st: Dictionary = run_res["same"]
		var front_broke: bool = int(run_res["break_tick"]) >= 0 and not bool(st.get("wall_vis", true)) and float(st.get("wall_y", 0.0)) < -100.0
		var back_broke: bool = int(run_res["break_tick"]) >= 0 and not bool(st.get("back_vis", true)) and float(st.get("back_y", 0.0)) < -100.0 and int(st.get("back_layer", 1)) == 0
		var v_with: float = float(run_res["v_after"])
		var v_ctrl: float = float(ctrl_res["v_after"])
		var ratio: float = (v_with / v_ctrl) if v_ctrl > 0.0 else 0.0
		var back_pos: Vector3 = site.to_global(Vector3(0.0, 0.0, -8.5))
		var into: Vector3 = run_res["into"]
		var past_back: float = ((run_res["end_pos"] as Vector3) - back_pos).dot(into)
		var detail := "post_touched=%s posts_solid=%s(%d) front_broke=%s back_broke=%s v_with=%.2f v_ctrl=%.2f ratio=%.3f past_back=%.1f" % [
			"yes" if bool(run_res["touched_post"]) else "no",
			"yes" if bool(run_res["posts_solid"]) else "no",
			int(run_res["post_count"]),
			"yes" if front_broke else "no",
			"yes" if back_broke else "no",
			v_with, v_ctrl, ratio, past_back]
		_t.check("%s lane %+.0f m clears drawn posts and goes through" % [row_id, offset],
			front_broke and back_broke and past_back > 10.0 and ratio >= 0.85, detail)


func _check_through_cache(row_id: String, blaze: float) -> void:
	var site = _find_site(row_id)
	if not _t.check("%s exists on park_dam" % row_id, site != null):
		return
	_t.check("%s carries through=true" % row_id, bool(site.rule.get("through", false)))
	var post_info := _post_positions(site)
	var posts: Array = post_info["posts"]
	var min_post_x := INF
	var left_ok := false
	var right_ok := false
	for pp in posts:
		var lx: float = site.to_local(pp).x
		min_post_x = minf(min_post_x, absf(lx))
		if lx <= -6.0:
			left_ok = true
		if lx >= 6.0:
			right_ok = true
	_t.check("%s: no entrance post stands less than 6 m from the middle line" % row_id,
		posts.size() == 2 and left_ok and right_ok and min_post_x >= 6.0,
		"posts=%d min_abs_x=%.2f left=%s right=%s" % [posts.size(), min_post_x, str(left_ok), str(right_ok)])
	_t.check("before break: %s front, back and shell are shut" % row_id,
		site.wall.visible and site.back_wall.visible and site.back_wall.position.y > -100.0
		and is_equal_approx(_open_shape(site), 0.0),
		"open=%.2f back_y=%.1f" % [_open_shape(site), site.back_wall.position.y])

	var run_res := await _ram_cache(site, blaze, 1.0)
	var ctrl_res := await _ram_cache(site, blaze, 1.0, int(run_res["break_tick"]))
	var st: Dictionary = run_res["same"]
	if T.plant_active("--plant-solid-back"):
		st["back_vis"] = true
		st["back_y"] = 0.0
		st["back_layer"] = 1
	_t.check("%s: front wall drops immediately" % row_id,
		run_res["break_tick"] >= 0 and not bool(st.get("wall_vis", true)) and float(st.get("wall_y", 0.0)) < -100.0)
	_t.check("%s: back wall drops in the same tick as the front wall" % row_id,
		run_res["break_tick"] >= 0 and not bool(st.get("back_vis", true))
		and float(st.get("back_y", 0.0)) < -100.0 and int(st.get("back_layer", 1)) == 0,
		str(st))
	_t.check("%s: drawn CacheShell Open blend shape matches open solid" % row_id,
		is_equal_approx(float(st.get("open", -1.0)), 1.0), "open=%.2f" % float(st.get("open", -1.0)))
	_t.eq("%s: side walls remain solid as a short lane" % row_id, _visible_side_walls(site), 2)
	var v_break: float = run_res["v_break"]
	var v_after: float = run_res["v_after"]
	var v_ctrl: float = ctrl_res["v_after"]
	var ratio: float = (v_after / v_ctrl) if v_ctrl > 0.0 else 0.0
	var back_pos: Vector3 = site.to_global(Vector3(0.0, 0.0, -8.5))
	var into: Vector3 = run_res["into"]
	var past_back: float = ((run_res["end_pos"] as Vector3) - back_pos).dot(into)
	_t.check("blazing roll breaks %s and keeps >= 85%% of open-lane control speed 1.0 s later" % row_id,
		run_res["break_tick"] >= 0 and ratio >= 0.85 and past_back > 10.0,
		"post_touched=%s posts_solid=%s(%d) v_break=%.2f v_after=%.2f v_ctrl=%.2f ratio_vs_ctrl=%.3f past_back=%.1f" % [
			"yes" if bool(run_res["touched_post"]) else "no",
			"yes" if bool(run_res["posts_solid"]) else "no",
			int(run_res["post_count"]),
			v_break, v_after, v_ctrl, ratio, past_back])
	_t.check("blazing roll collects the %s prize while rolling through" % row_id,
		site.pickup_taken, "pickup_taken=%s" % site.pickup_taken)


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

	var blaze: float = _game.ctx.tuning.tier_cruise() * SpeedTier.MULTIPLES[SpeedTier.BLAZING] + 2.0

	# (a) Both incline_cache and rim_cache stand with "through": true on park_dam.
	await _check_through_cache("incline_cache", blaze)
	await _check_offset_lanes("incline_cache", blaze)
	_game.ctx.given.begin()
	await _reset_stage()
	await _check_through_cache("rim_cache", blaze)
	await _check_offset_lanes("rim_cache", blaze)

	# (b) Plain example: on a freshly built stage (ctx.given reset), strip "through" and verify
	#     the back wall stays solid and drawn after a real blazing break.
	_game.ctx.given.begin()
	await _reset_stage()
	var plain_site = _find_site("rim_cache")
	if _t.check("fresh plain example site exists on park_dam", plain_site != null):
		if not T.plant_active("--plant-plain-keeps-through"):
			plain_site.rule = plain_site.rule.duplicate(true)
			plain_site.rule.erase("through")
		var plain_res := await _ram_cache(plain_site, blaze, 0.0)
		var pst: Dictionary = plain_res["same"]
		_t.check("plain cache: front wall drops while back wall stays solid and drawn",
			plain_res["break_tick"] >= 0 and not bool(pst.get("wall_vis", true))
			and bool(pst.get("back_vis", false)) and float(pst.get("back_y", -999.0)) > -100.0
			and is_equal_approx(float(pst.get("open", -1.0)), 0.0),
			str(pst))

	# Restored already-done site (via real ctx.given + stage reload) stands open at both ends.
	_game.ctx.given.begin()
	await _reset_stage()
	var through_site = _find_site("incline_cache")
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
