# smoke: solo fixed-fps=90 timeout=300s
# PLANT --plant-no-reach -> [60 Hz, passes 5 m beside it: the part comes to the ball]
extends SceneTree

# The part of a beaten outpost comes to a ball that rolls past it, as loose scrap does. In a real park, at 60, 90 and
# 120 Hz: rolling past 0, 3 and 5 m beside the flag gets the part once, 9 m beside it leaves it there, and a ball that
# is near when the outpost falls gets it at once. The ball rolls the same way as with no part there.

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

const ROLL_MPS := 25.0
const RUN_UP_M := 12.0
const ROLLS_S := 1.0
const LANES: Array[float] = [0.0, 3.0, 5.0, 9.0]
const REACH_M := 6.0

var _t := T.new("outpost_part_comes_test")
var _c: Continued
var _gained := 0


func _initialize() -> void:
	_c = Continued.new(self, "outpost_part_comes_test")
	_c.table = "park"
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	@warning_ignore("unsafe_method_access")
	_c.game.run.set_max_hp(99999.0)
	@warning_ignore("unsafe_method_access")
	_c.game.events.part_gained.connect(func(_id: String, source: String) -> void: _gained += int(source == "activity_camp"))
	var normal := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for lane in LANES:
			await _passes(hz, lane)
		await _falls_near(hz)
	Engine.physics_ticks_per_second = normal
	_c.close()
	quit(_t.verdict())


# An outpost that stands, and none of its own machines on the way.
func _outpost() -> Variant:
	# Jobs stand only in a park entered live; calm then keeps the ordinary waves away.
	_c.game.ctx.calm = false
	@warning_ignore("unsafe_method_access")
	_c.game.flow.enter_stage(1, Vector3.ZERO, false)
	_c.game.ctx.calm = true
	await _c.built()
	var site: Variant = _c.site("enemy_camp")
	if T.plant_active("--plant-no-reach"):
		@warning_ignore("unsafe_method_access")
		site.rule.erase("comes_m")
	return site


func _break_it(site: Variant) -> void:
	@warning_ignore("unsafe_method_access")
	_c.game.ctx.destructibles.settle_broken(site.camp_piece_id)
	site.camp_broken = true
	await _c.ticks(3)


func _put(at: Vector3, velocity := Vector3.ZERO) -> void:
	@warning_ignore("unsafe_method_access")
	_c.game.player.reset_to(_c.game.ctx.terrain.drop_point(at.x, at.z, 1.05), velocity)


# How near the ball came to `flag` on the way, and how it rolls at the end.
func _roll(at: Vector3, way: Vector3, hz: int, flag: Vector3) -> Dictionary:
	_put(at - way * RUN_UP_M, way * ROLL_MPS)
	var near := INF
	for i in roundi(ROLLS_S * hz):
		await _c.ticks(1)
		@warning_ignore("unsafe_method_access")
		var ball: Vector3 = _c.game.player.ball_position()
		near = minf(near, Vector2(ball.x - flag.x, ball.z - flag.z).length())
	return {"near": near, "velocity": _c.game.player.state.velocity}


func _passes(hz: int, lane: float) -> void:
	var label := "%d Hz, passes %d m beside it" % [hz, lane]
	var site: Variant = await _outpost()
	_put(site.global_position + Vector3.RIGHT * 40.0)
	await _break_it(site)
	if not _t.check("%s: a fallen outpost lays its part" % label, site.pickup != null):
		return
	var flag: Vector3 = site.pickup.global_position
	var way := _free_way(flag, lane)
	var at := flag + way.cross(Vector3.UP) * lane
	_gained = 0
	var with_part := await _roll(at, way, hz, flag)
	@warning_ignore("return_value_discarded")
	_t.near("%s: it did pass there" % label, with_part.near, lane, 0.8)
	var wanted := int(lane <= REACH_M)
	@warning_ignore("return_value_discarded")
	_t.eq("%s: %s" % [label, "the part comes to the ball" if wanted else "the part stays there"], _gained, wanted)
	if wanted == 1 and _gained == 1:
		var bare := await _roll(at, way, hz, flag)
		@warning_ignore("return_value_discarded")
		_t.eq("%s: once" % label, _gained, 1)
		@warning_ignore("return_value_discarded", "unsafe_method_access")
		_t.check("%s: the ball rolls as with no part there" % label, with_part.velocity.distance_to(bare.velocity) < 0.5,
			"%s, %s" % [with_part.velocity, bare.velocity])


func _falls_near(hz: int) -> void:
	var site: Variant = await _outpost()
	_put(site.global_position + Vector3.RIGHT * (REACH_M - 0.5))
	_gained = 0
	await _break_it(site)
	@warning_ignore("return_value_discarded")
	_t.eq("%d Hz, the outpost falls beside the ball: it gets the part" % hz, _gained, 1)


# The straight way past the flag with nothing solid on it, over the most level ground.
func _free_way(flag: Vector3, lane: float) -> Vector3:
	var terrain: Variant = _c.game.ctx.terrain
	var ray := PhysicsRayQueryParameters3D.new()
	@warning_ignore("unsafe_method_access")
	ray.exclude = [_c.game.player.body().get_rid()]
	var best := Vector3.FORWARD
	var least := INF
	for k in 32:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 32.0)
		var side := way.cross(Vector3.UP)
		var most := 0.0
		for d in range(-14, 6, 2):
			@warning_ignore("unsafe_method_access")
			var from: Vector3 = terrain.drop_point(flag.x + side.x * lane + way.x * d, flag.z + side.z * lane + way.z * d, 1.05)
			@warning_ignore("unsafe_method_access")
			most = maxf(most, absf(from.y - 1.05 - terrain.height(flag.x, flag.z)))
			for off: float in [-1.0, 0.0, 1.0]:
				ray.from = from + side * off
				ray.to = ray.from + way * 2.0
				@warning_ignore("unsafe_method_access")
				if not _c.game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					most += 100.0
		if most < least:
			least = most
			best = way
	return best
