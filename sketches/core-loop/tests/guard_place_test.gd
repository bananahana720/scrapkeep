extends SceneTree
# smoke: solo timeout=240s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const GuardRows := preload("res://src/world/guard_rows.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")

# Every post in guard_rows.gd on the real ground of its park, next to the rack that park really hangs.
# (a) the row names a machine the spawner makes and a part, or the missing half;
# (b) the post is level, free ground;
# (c) from the edge of the guard's fight to the nearest hanging part is at least CLEAR_M: whoever fights the
#     guard rams no part by accident, and a ball at the rack leaves the guard asleep.
# (d) from FAR_M away and in a crowd the guard sleeps at its post and is still drawn with its part, not as the
#     crowd's stand-in, which wears nothing; asleep it still turns to the ball, so from the rack and from FAR_M beyond
#     the post the part's right is the player's right, as on the ball: never a mirror image;
# (e) a ball that stops BEFORE_M short of the post on the way from the rack wakes it; whoever aims at the part has the
#     real hook on it for HOOK_S, while the guard lives and keeps the part.
# Planted: a post CLEAR_M nearer than allowed is refused; a guard that no longer stands out is swapped.

const CLEAR_M := 12.0
const LEVEL_M := 1.0
const FEET_M := 2.5
const ROOM := Vector3(5.0, 4.0, 5.0)
const BUY_S := 3.0
const BEFORE_M := 25.0
const MEET_S := 10.0
const HOOK_S := 3.0
const FAR_M := 150.0
# Enough machines that the crowd's stand-ins are used at all.
const CROWD := 12
const RIGHT_WAY := 0.8

var _t := T.new("guard_place_test")
var _game


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	# Without a picture machines stand stiff, and a guard would not turn to the ball.
	EnemyMotion.headless_idle = true
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var seen := 0
	for stage in range(1, ParkDefs.COUNT + 1):
		var park = _game.ctx.terrain.map_for(stage)
		if park == null or not "park" in park:
			continue
		var rows := GuardRows.of(String(park.park["map"]))
		if rows.is_empty():
			continue
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		await _ticks(60)
		for row: Dictionary in rows:
			seen += 1
			await _post(row, park)
	_t.eq("every row stands in a park that is played", seen, GuardRows.ROWS.values().reduce(func(sum, rows): return sum + rows.size(), 0))
	_game.free()
	EnemyMotion.headless_idle = false
	quit(_t.verdict())


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _post(row: Dictionary, park) -> void:
	var id := String(row["id"])
	var at := Vector2(row["at"][0], row["at"][1])
	_t.check(id + " wears a part", row["wears"] == Hunts.MISSING_HALF or Parts.has(String(row["wears"])), String(row["wears"]))
	var ground := _ground(at)
	var tilt := 0.0
	for turn in 8:
		tilt = maxf(tilt, absf(_ground(at + Vector2.from_angle(TAU * turn / 8.0) * FEET_M).y - ground.y))
	_t.check(id + " stands level", tilt <= LEVEL_M, "%.2f m" % tilt)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = ROOM
	query.collision_mask = 1
	query.transform.origin = ground + Vector3.UP * (LEVEL_M + ROOM.y * 0.5)
	_t.check(id + " has room to stand", root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty())

	var racks = _game.build.racks
	var road: Array = park.ring_spots.filter(func(spot): return spot["kind"] == HookRacks.LINE_SPOT)
	var road_at: Vector2 = road[0]["at"]
	_game.run.start_pick = {}
	_game.player.reset_to(_ground(road_at) + Vector3.UP * 1.05)
	await _ticks(30)
	var rack = racks.racks.filter(func(hung): return hung.kind == HookRacks.Ware.Kind.PART)
	if not _t.check("the park's rack hangs", rack.size() == 1, "%d" % racks.racks.size()):
		return
	var gap := _gap(rack[0], at)
	_t.check(id + " fights clear of the hanging parts", gap >= CLEAR_M, "%.1f m from the edge of the fight to the nearest part" % gap)
	var near: Vector3 = rack[0].hooks[0].at()
	var toward := (at - Vector2(near.x, near.z)).normalized()
	_t.check("planted: a post nearer is refused", _gap(rack[0], at - toward * (gap - CLEAR_M + 1.0)) < CLEAR_M)

	# A ball that rolls up to each hook and waits there wakes nobody.
	var guard = root.find_child("Guard_" + id, true, false)
	if not _t.check(id + " stands in the park", guard != null and guard.state == PartGuard.WORN and guard.guard != null):
		return
	for hook: HookRacks.Hook in rack[0].hooks:
		var stand: Vector3 = hook.at()
		_game.player.reset_to(_ground(Vector2(stand.x, stand.z)) + Vector3.UP * 1.05)
		await _ticks(roundi(BUY_S * Engine.physics_ticks_per_second / rack[0].hooks.size()))
		_t.check(id + " sleeps while somebody buys " + hook.ware.word(), not guard.guard.bounty_woken)

	_t.check(id + " shows the part the right way round to a ball at the rack", _right_way_round(guard) > RIGHT_WAY, "%.2f" % _right_way_round(guard))

	# Far away, with a crowd round the post.
	var away := toward * FAR_M
	var crowd := _crowd(at - away * 0.1)
	_game.player.reset_to(_ground(at + away) + Vector3.UP * 1.05)
	await _ticks(180)
	var model: Node3D = guard.guard.crowd_model_root()
	_t.check(id + " is drawn with its part from far away", guard.part_id != "" and model.is_visible_in_tree() and not guard.guard.is_proxy_rendered())
	_t.check(id + " shows the part the right way round to a ball far beyond it", _right_way_round(guard) > RIGHT_WAY, "%.2f" % _right_way_round(guard))
	var left := Vector2(guard.guard.global_position.x, guard.guard.global_position.z).distance_to(at)
	_t.check(id + " sleeps at its post in a crowd", left < 1.0 and not guard.guard.bounty_woken, "%.1f m from it" % left)
	for machine in crowd:
		if is_instance_valid(machine):
			machine.queue_free()

	var stop := _ground(at - toward * BEFORE_M) + Vector3.UP * 1.05
	var marked := 0
	for i in roundi(MEET_S * Engine.physics_ticks_per_second):
		_game.player.reset_to(stop)
		var part: Node3D = guard.guard.crowd_model_root().get_node("WornPart")
		var look: Vector3 = part.global_position - _game.camera.aim_origin()
		_game.camera.yaw = atan2(-look.x, -look.z)
		_game.camera.pitch = atan2(look.y, Vector2(look.x, look.z).length())
		await physics_frame
		marked += int(_game.player.hook_marks() == part)
	var hook_s := float(marked) / Engine.physics_ticks_per_second
	_t.check(id + " can be hooked by a ball that stops for it", guard.guard.bounty_woken and hook_s >= HOOK_S, "%.1f s of %.0f s" % [hook_s, MEET_S])
	_t.check(id + " still lives and wears the part", guard.state == PartGuard.WORN and not guard.guard.is_dead(), str(guard.guard.global_position.round()))

	_crowd(at - away * 0.1)
	guard.guard.stand_out(false)
	_game.player.reset_to(_ground(at + away) + Vector3.UP * 1.05)
	await _ticks(90)
	_t.check("planted: a machine that does not stand out is swapped", not model.is_visible_in_tree())


# 1 when the part's right is the right of whoever looks at it from the ball, -1 for a mirror image.
func _right_way_round(guard) -> float:
	var part: Node3D = guard.guard.crowd_model_root().get_node("WornPart")
	var to_part: Vector3 = part.global_position - _game.player.shown_position()
	return part.global_basis.x.normalized().dot(to_part.cross(Vector3.UP).normalized())


func _crowd(at: Vector2) -> Array:
	return range(CROWD).map(func(i: int): return _game.ctx.spawner.spawn_enemy("chaser", _ground(at + Vector2(3.0 * i, 0.0)) + Vector3.UP))


func _ground(at: Vector2) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.y, 0.0)


func _gap(rack, post: Vector2) -> float:
	var nearest := INF
	for hook in rack.hooks:
		var part: Vector3 = hook.at()
		nearest = minf(nearest, Vector2(part.x, part.z).distance_to(post) - HookRacks.PART_REACH)
	return nearest - maxf(PartGuard.POST_WAKE_M, PartGuard.POST_LEASH_M)
