extends SceneTree
# smoke: timeout=600s fixed-fps=90 --table=park (the real parks, every pilot, 60, 90 and 120 Hz)

# A cache has walls and no roof, so a ball that flies off a slope can land in it. Nobody is locked in:
# - Every pilot, at rest inside each cache of the Dam and pushing at its front, rolls out. A cache open at both
#   ends lets the ball out at the back as well.
# - The ball gets out with the part still sealed in: the walls are back where they stood, solid and drawn.
# - A ball that rests in an opening or at its corner, half beside it, is not pushed: no wall rises into it.
# - A ball that flies in over the front of a cache open at both ends leaves it at the back and keeps its speed.
# - The walls are heard: a latch and a grind as they go down, one clunk as they close.
# - Every cache of the other five parks lets a ball out too.
# With --plant-shut the walls never sink, and every pilot is locked in.
# PLANT --plant-shut -> [pylon_engineer, 90 Hz, rim_cache, front: the ball rolls out]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Activities := preload("res://src/world/activities.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const GATE_SOUNDS := [Activities.GATE_CLUNK, Activities.GATE_GRIND]
const GATE_PITCHES := [Activities.GATE_DOWN_PITCH, Activities.GATE_SHUT_PITCH]
const REST_S := 0.5
const OUT_S := 3.0
const SHUT_S := 1.0
const DOOR_S := 1.2
const DOOR_SLACK := 0.05
const FLY_MS := 28.0
const FLY_KEEPS := 0.95

var _t := T.new("cache_way_out_test")
var _game
var _src := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before := Engine.physics_ticks_per_second
	var pilots: Array = ClassDef.all()
	_t.check("there are pilots to try", pilots.size() >= 7, str(pilots.size()))
	for i in pilots.size():
		await _start(pilots[i].id)
		await _stage(1)
		var caches := _caches()
		var rows := caches.map(func(s): return s.row_id)
		_t.check("%s: the Dam's two caches stand" % pilots[i].id, "rim_cache" in rows and "incline_cache" in rows, str(rows))
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			for s in caches:
				var who := "%s, %d Hz, %s" % [pilots[i].id, hz, s.row_id]
				await _leave(who + ", front", s, 1.0)
				# Which pilot rests there makes no difference.
				if i == 0:
					await _rest_at_door(who + ", front", s, [Vector2(0.0, 0.7), Vector2(-6.3, 1.03), Vector2(-6.05, 1.03), Vector2(6.05, 1.03), Vector2(6.3, 1.03)])
				if bool(s.rule.get("through", false)):
					await _leave(who + ", back", s, -1.0)
					if i == 0:
						await _rest_at_door(who + ", back", s, [Vector2(0.0, -9.2), Vector2(-7.6, -10.03), Vector2(-6.3, -10.03), Vector2(6.3, -10.03), Vector2(7.6, -10.03)])
					await _fly_through(who, s)
		Engine.physics_ticks_per_second = before
		if i == 0:
			for stage in range(2, ParkDefs.PARKS.size() + 1):
				await _stage(stage)
				for s in _caches():
					await _leave("%s, %s" % [ParkDefs.PARKS[stage - 1]["map"], s.row_id], s, 1.0)
		_game.free()
		await process_frame
	quit(_t.verdict())


func _start(pilot: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(_game.flow.classes.find_custom(func(def): return def.id == pilot))


func _stage(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var waited := 0
	while waited < 900 and not (waited > 2 and _game.world.activities.is_built()):
		await physics_frame
		waited += 1
	_game.world.activities.set_physics_process(not T.plant_active("--plant-shut"))


func _caches() -> Array:
	return _game.world.activities.sites.filter(func(s): return is_instance_valid(s) and s.back_wall != null and not s.done)


# From rest in the middle of the cache, held against its front (`way` 1) or its back (-1).
func _leave(what: String, s, way: float) -> void:
	var shut := _walls(s)
	var out: Vector3 = (s.global_basis.z * way).normalized()
	var middle: Vector3 = s.to_global(Vector3(2.5, 0.0, -4.0))
	_game.player.reset_to(_game.ctx.terrain.drop_point(middle.x, middle.z, Tuning.RADIUS + 0.05))
	_game.camera.snap(out)
	_src.hold = {}
	var audio = _game.presentation.audio
	var mark: int = audio.cue_log_total
	await _ticks(REST_S)
	var opening := _gate_cues(audio, mark)
	mark = audio.cue_log_total
	var took := -1.0
	for i in int(OUT_S * Engine.physics_ticks_per_second):
		_src.hold = {"move": _stick(out)}
		await physics_frame
		var z: float = s.to_local(_game.player.shown_position()).z
		if (z > 2.5 and way > 0.0) or (z < -10.5 and way < 0.0):
			took = float(i + 1) / Engine.physics_ticks_per_second
			break
	_t.check(what + ": the ball rolls out", took > 0.0, "%.2f s, at %s" % [took, s.to_local(_game.player.shown_position())])
	_src.hold = {}
	# Well clear of the opening: a rock before it may hold the ball in the doorway.
	var clear: Vector3 = s.global_position + out * 14.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(clear.x, clear.z, Tuning.RADIUS + 0.05))
	await _ticks(SHUT_S)
	var closing := _gate_cues(audio, mark)
	_t.check(what + ": the walls latch and grind down, and clunk shut", opening == GATE_SOUNDS and closing == [Activities.GATE_CLUNK],
		"opening %s, closing %s" % [opening, closing])
	_t.check(what + ": the part is still sealed in", not s.done and s.pickup == null and _walls(s) == shut, "%s, was %s" % [_walls(s), shut])


# At rest in an opening and at its corners, after the ball has set the walls down from inside, for DOOR_S.
func _rest_at_door(what: String, s, spots: Array) -> void:
	for spot: Vector2 in spots:
		_src.hold = {}
		var z := spot.y
		var middle: Vector3 = s.to_global(Vector3(0.0, 0.0, -4.0))
		_game.player.reset_to(_game.ctx.terrain.drop_point(middle.x, middle.z, Tuning.RADIUS + 0.05))
		await _ticks(0.3)
		var place: Vector3 = s.to_global(Vector3(spot.x, 0.0, z))
		_game.player.reset_to(_game.ctx.terrain.drop_point(place.x, place.z, Tuning.RADIUS))
		var body: StaticBody3D = s.wall if z > 0.0 else s.back_wall
		var face := 0.5 if z > 0.0 else -9.0
		var wide := Activities.WALL_HALF_W + (0.0 if z > 0.0 else 1.0)
		var nearest := INF
		for i in int(DOOR_S * Engine.physics_ticks_per_second):
			await physics_frame
			if body.collision_layer != 0:
				var ball: Vector3 = s.to_local(_game.player.ball_position())
				var gap := Vector2(maxf(0.0, absf(ball.x) - wide), maxf(0.0, (ball.z - face) * signf(z)))
				nearest = minf(nearest, gap.length())
		var rest: Vector3 = _game.player.ball_position()
		var moved := Vector2(rest.x - place.x, rest.z - place.z).length()
		_t.check("%s: no wall rises into a ball at rest at %s" % [what, spot], nearest > Tuning.RADIUS - DOOR_SLACK, "%.2f m to the wall" % nearest)
		# The rim cache stands on level ground: nothing else moves the ball there.
		if s.row_id == "rim_cache":
			_t.check("%s: the ball at rest at %s has not moved" % [what, spot], moved < DOOR_SLACK, "%.2f m" % moved)
	var clear: Vector3 = s.global_position + s.global_basis.z * 14.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(clear.x, clear.z, Tuning.RADIUS + 0.05))
	await _ticks(SHUT_S)


# Over the front wall at the speed of the slope, falling: the back wall must be gone before the ball meets it.
func _fly_through(what: String, s) -> void:
	var into: Vector3 = -s.global_basis.z.normalized()
	_src.hold = {}
	_game.player.reset_to(s.to_global(Vector3(0.0, 7.6, -0.6)), into * FLY_MS + Vector3.DOWN * 6.0)
	_game.camera.snap(into)
	var slowest := INF
	var past := false
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		var local: Vector3 = s.to_local(_game.player.shown_position())
		slowest = minf(slowest, _game.player.state.velocity.dot(into))
		if local.z < -10.5:
			past = true
			break
	_t.check(what + ": a ball that flies in keeps its speed out of the back", past and slowest >= FLY_MS * FLY_KEEPS and not s.done,
		"past %s, slowest %.1f of %.1f m/s" % [past, slowest, FLY_MS])
	await _ticks(SHUT_S)


# Where both walls stand, whether they are solid, and how far the drawn back wall has sunk.
func _walls(s) -> Array:
	var open: int = s.shell.find_blend_shape_by_name("Open") if s.shell != null else -1
	return [snappedf(s.wall.position.y, 0.001), s.wall.collision_layer, s.wall.visible,
		snappedf(s.back_wall.position.y, 0.001), s.back_wall.collision_layer, s.back_wall.visible,
		s.shell.get_blend_shape_value(open) if open >= 0 else 0.0]


# The gate's own cues since `mark`, told by their pitch from the same metal sound of a ride on the slope.
func _gate_cues(audio, mark: int) -> Array:
	return audio.cues_since(mark).filter(func(cue): return cue[0] == "world_fact" and cue[1] in GATE_SOUNDS and cue[4] in GATE_PITCHES).map(func(cue): return cue[1])


func _ticks(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _stick(wish: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	return Vector2(wish.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), wish.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).normalized()
