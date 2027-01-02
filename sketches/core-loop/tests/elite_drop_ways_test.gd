# smoke: solo timeout=300s fixed-fps=15
# slow: every light machine's trick is waited for beside a drop, from three sides and at four speeds.
extends "res://tests/elite_ways_out_test.gd"

# guards: src/combat/elite_affixes.gd laid
# guards: src/combat/sight.gd room_past
# guards: src/combat/near_miss.gd room_past
# guards: src/combat/way_out.gd room_past
# PLANT --plant-short-look -> [a drop: no ball that follows the arrow is hit]
#
# `--stage=` plays another park.
# A drop lies DROP_M from the ball. The mark of an elite's trick leaves the way out that the arrow over the ball shows: a
# ball that follows it from SEEN_S on, from its brakes or while it rolls away from the machine, is not hit and does not fall.

const DROP_M := 4.0
const CLEAR_M := 13.0
const FALL_M := 4.0
const AFTER_S := 1.0
const DROP_STAGE := 5
const DROPS := 1
# Speeds at the drop, or along it, always away from the machine.
const DROP_ROLLS: Array[float] = [0.0, 2.5, 4.0, 6.0]

var caught: Array[String] = []
var cases := 0
var sank := 0.0


func _initialize() -> void:
	t = T.new("elite_drop_ways_test")
	PlantLines.lay({"--plant-short-look": ["res://src/combat/elite_affixes.gd", "if room.is_valid() else INF", "if false else INF"]})
	super()


# Out of the mark this pilot brakes, as anybody would by a drop.
func _steer(arrow: Vector3, _went: Vector3) -> void:
	game.player.source.hold = {"brake_held": true} if arrow == Vector3.ZERO else {"move": Vector2(arrow.x, -arrow.z)}


func _after() -> void:
	game.player.source.hold = {"brake_held": true}
	for frame in int(AFTER_S * Engine.physics_ticks_per_second):
		await physics_frame
	@warning_ignore("unsafe_method_access")
	sank = ball.y - game.player.ball_position().y


func _judge(_said: String, id: String, rolls: float, age: int, stood: bool, _others: Array, hits: Array, start: Vector3, end: Vector3, _kind: String) -> void:
	cases += 1
	if age == 0 or not stood or not hits.is_empty() or sank > FALL_M:
		caught.append(id)
		print("CASE %s at %s, machine from %s, %d m/s: %d ticks, on the mark %s, hits %s, sank %.1f, it went %s" % [id, ball.snappedf(0.1), (-back).snappedf(0.1), absf(rolls), age, stood, hits, sank, (end - start).snappedf(0.1)])


# Each light machine's trick by a real drop: the machine stands on the land side, and to both sides along the edge.
func _cases() -> void:
	_clear()
	var stage := DROP_STAGE
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--stage="):
			stage = int(word.trim_prefix("--stage="))
	@warning_ignore("unsafe_method_access")
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for frame in 10:
		await physics_frame
	game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	# Only the fight is asked here; the rest of the park would take most of the time.
	for part: Node in [game.world, game.presentation, game.hud]:
		part.process_mode = Node.PROCESS_MODE_DISABLED
	var places := _edges(stage)
	@warning_ignore("return_value_discarded")
	t.check("the park has a place by a drop", places.size() == DROPS, str(places))
	for place: Array in places:
		ball = place[0]
		var over: Vector3 = place[1]
		for turn: float in [0.0, PI * 0.5, -PI * 0.5]:
			back = over.rotated(Vector3.UP, turn)
			for id: String in Affixes.ROWS:
				if not id in Affixes.IDS and (Affixes.row(id).has("lean") or Affixes.row(id).has("aside")):
					for speed: float in DROP_ROLLS:
						if T.plant_active("--plant-short-look") and not caught.is_empty():
							break
						await _case(id, "hooker", "a drop", -speed)
	@warning_ignore("return_value_discarded")
	t.check("a drop: no ball that follows the arrow is hit", cases > 0 and caught.is_empty(), "%d of %d" % [caught.size(), cases])


# The ball's places, each with the level way to its drop.
func _edges(stage: int) -> Array[Array]:
	@warning_ignore("unsafe_method_access")
	var start: Vector3 = game.ctx.terrain.spawn_point(stage)
	var out: Array[Array] = []
	var spots: Array[Vector2] = []
	for x in range(-160, 161, 4):
		for z in range(-160, 161, 4):
			spots.append(Vector2(x, z))
	# The nearest to where the ball comes in, so well inside the park.
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
	for spot in spots:
		@warning_ignore("unsafe_method_access")
		var at: Vector3 = game.ctx.terrain.drop_point(start.x + spot.x, start.z + spot.y, 0.0)
		if out.any(func(p: Array) -> bool: return at.distance_to(p[0]) < CLEAR_M * 2.0) or _ground(at, Vector3.UP, 0.0) < 0.0:
			continue
		for i in 8:
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / 8.0)
			if absf(_ground(at, way, DROP_M + 4.0) - DROP_M) < 0.6 \
					and [PI * 0.5, PI, -PI * 0.5].all(func(turn: float) -> bool: return _ground(at, way.rotated(Vector3.UP, turn), CLEAR_M) == CLEAR_M):
				out.append([at + Vector3.UP * 1.05, way])
				break
		if out.size() == DROPS:
			return out
	return out


# Metres of near level, open ground from `at` along `way`, up to `most`. Below zero where a wall ends it or none is there.
func _ground(at: Vector3, way: Vector3, most: float) -> float:
	var space := root.world_3d.direct_space_state
	var foot := at
	var metres := 0.0
	while true:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 1.2, foot + Vector3.DOWN * FALL_M, 1))
		if hit.is_empty():
			return metres - 0.5 if metres > 0.0 else -1.0
		var floor_at: Vector3 = hit["position"]
		foot.y = floor_at.y
		if absf(foot.y - at.y) > 1.5:
			return -1.0
		if metres >= most:
			return most
		var next := foot + way * 0.5
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.8, next + Vector3.UP * 0.8, 1)).is_empty():
			return -1.0
		foot = next
		metres += 0.5
	return -1.0
