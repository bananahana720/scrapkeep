extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Layout := preload("res://src/world/camp_layout.gd")
const Answers := preload("res://src/presentation/camp_answers.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Contact := preload("res://src/movement/contact.gd")
const T := preload("res://tests/support/t.gd")

# What the ball touches in Camp (camp_answers.gd), with the real ball on the real title's walk:
#   - each of the ten things answers a ram within a tenth of a second with its own sound, and no two share one;
#   - something on it moves, a nudge moves it less and sounds softer, and afterwards everything is back where it was;
#   - the light ones take no speed from a ball that comes fast, and stand solid again behind it;
#   - whoever sits in the ball's way is never touched, sits in their place again afterwards, and never hops onto the
#     road from the start to the gate;
#   - with reduced motion everything moves less; and a part swings the same at 60, 90 and 120 Hz.
# smoke: timeout=240s

const RAM := 14.0
const NUDGE := 2.2
const RUN_M := 3.0
const ANSWER_S := 0.1
const ROAD_M := 6.0

var _t := T.new("camp_answers_test")
var _game
var _hub
var _answers


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_hub = _game.camp_hub
	for id: String in Layout.AWAY:
		_game.ctx.profile.unlock_pilot(id)
	_game.screens.toggle_camp()
	while not _hub.walking:
		await process_frame
	_answers = _hub.root.get_node("Answers")
	await _physics(30)
	var ids: Array = _answers.thing_ids()
	_t.eq("ten things answer", ids.size(), 10)
	var sounds := {}
	for id: String in ids:
		sounds[Answers.ROWS[id]["sound"]] = true
		_t.check("%s: the bank has its sound" % id, SfxBank.TRIM_DB.has(Answers.ROWS[id]["sound"]), Answers.ROWS[id]["sound"])
	_t.eq("each with a sound of its own", sounds.size(), ids.size())
	for id: String in ids:
		await _touch(id)
	await _crew_hops()
	_same_at_any_rate()
	await _leaves_in_mid_swing()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


# From which side a ball can come at it over even ground with nothing in between, in the world.
func _way_to(id: String) -> Array:
	var frame: Transform3D = _answers.frame_of(id)
	var box: AABB = _answers.box_of(id)
	var mid := frame * box.get_center()
	var best := []
	var least := INF
	for k in 24:
		var way := Vector3.BACK.rotated(Vector3.UP, k * TAU / 24.0)
		var local := frame.basis.inverse() * way
		var half := box.size * 0.5
		var deep := minf(half.x / maxf(absf(local.x), 0.001), half.z / maxf(absf(local.z), 0.001))
		var from := mid - way * (deep + Tuning.RADIUS + RUN_M)
		var foot: Vector3 = _hub.to_local_point(from)
		from.y = _hub.land.height(foot.x, foot.z) + Tuning.RADIUS + 0.03
		var cost := absf(from.y - Tuning.RADIUS - (frame * box.position).y)
		# Square on, so that a ram is one.
		cost += 4.0 * (1.0 - maxf(absf(local.x), absf(local.z)))
		var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
		var ball := SphereShape3D.new()
		ball.radius = Tuning.RADIUS * 0.9
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = ball
		room.exclude = [_game.player.body().get_rid()]
		room.transform = Transform3D(Basis.IDENTITY, from + Vector3.UP * 0.3)
		room.motion = way * (RUN_M - 0.5)
		if space.cast_motion(room)[0] < 1.0 or not space.intersect_shape(room, 1).is_empty():
			cost += 50.0
		if cost < least:
			least = cost
			best = [from, way]
	return best


# Rolls the ball at it and says what came of that.
func _roll(id: String, from: Vector3, way: Vector3, speed: float) -> Dictionary:
	var out := {"most": 0.0, "late": INF, "db": -INF, "before": 0.0, "after": 0.0}
	_game.player.reset_to(from, way * speed)
	_game.player.body().global_position = from
	var audio = _game.audio()
	var mark: int = audio.cue_log_total
	var frame: Transform3D = _answers.frame_of(id)
	var box: AABB = _answers.box_of(id)
	var met := -1
	for i in int(2.4 * Engine.physics_ticks_per_second):
		var before: float = _game.player.planar_velocity().length()
		await physics_frame
		var here: Vector3 = frame.affine_inverse() * _game.player.ball_position()
		var far := here.distance_to(here.clamp(box.position, box.end))
		if met < 0 and far <= Tuning.RADIUS + 0.12:
			met = i
			out["before"] = before
		out["most"] = maxf(out["most"], _answers.stir(id))
		for cue: Array in audio.cues_since(mark):
			if cue[0] == Answers.KIND and cue[1] == Answers.ROWS[id]["sound"] and out["late"] == INF:
				out["late"] = (i - met) / float(Engine.physics_ticks_per_second) if met >= 0 else 0.0
				out["db"] = cue[5]
		mark = audio.cue_log_total
		if met >= 0 and i - met == int(0.3 * Engine.physics_ticks_per_second):
			out["after"] = _game.player.planar_velocity().length()
	out["met"] = met >= 0
	return out


func _poses(id: String) -> Array:
	var frame := _answers.frame_of(id) as Transform3D
	var out := [frame]
	for part: String in Answers.ROWS[id]["parts"]:
		if part != "":
			for node: Node3D in _hub.root.find_children(part, "Node3D", true, false):
				out.append(node.global_transform)
	return out


func _touch(id: String) -> void:
	var way := _way_to(id)
	var home := _poses(id)
	var solids: Array = _layers(id)
	var ram: Dictionary = await _roll(id, way[0], way[1], RAM)
	_t.check("%s: a ram is answered at once, by itself" % id, ram["met"] and ram["late"] <= ANSWER_S, str(ram))
	_t.check("%s: and something on it moves" % id, ram["most"] > 0.3, "%.2f" % ram["most"])
	if _answers.makes_way(id):
		_t.check("%s: it takes no speed from the ball" % id, ram["after"] > ram["before"] * 0.93, "%.1f to %.1f m/s" % [ram["before"], ram["after"]])
	_t.check("%s: and gives it none" % id, ram["after"] < ram["before"] * 1.05, "%.1f to %.1f m/s" % [ram["before"], ram["after"]])
	_game.player.reset_to(_hub.spawn_position())
	await _until_still()
	_t.check("%s: it is back as it was, and solid" % id, _same(_poses(id), home) and _layers(id) == solids and not 0 in solids, "%s" % [_layers(id)])
	var nudge: Dictionary = await _roll(id, way[0] + way[1] * (RUN_M - 0.7), way[1], NUDGE)
	# The slab is a ramp as well, so it answers only what the game counts as a knock.
	if Answers.ROWS[id].get("at_hit", false):
		_t.check("%s: rolling onto it is no knock" % id, NUDGE < Contact.BUMP_MIN_SPEED and nudge["late"] == INF and nudge["most"] == 0.0, str(nudge))
	else:
		_t.check("%s: a nudge is answered softer and moves it less" % id, nudge["late"] <= ANSWER_S and nudge["db"] < ram["db"] - 3.0
			and nudge["most"] < ram["most"] * 0.7, "%s after %s" % [nudge, ram])
	MotionPrefs.reduced_motion = true
	_game.player.reset_to(_hub.spawn_position())
	await _until_still()
	MotionPrefs.reduced_motion = false


func _layers(id: String) -> Array:
	return _answers.solids_of(id)


func _same(a: Array, b: Array) -> bool:
	return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return (a[i] as Transform3D).is_equal_approx(b[i]))


func _until_still() -> void:
	for i in 12 * Engine.physics_ticks_per_second:
		if _answers.still():
			return
		await physics_frame


func _crew_hops() -> void:
	for id: String in Layout.AWAY:
		var figure: Node3D = _hub.crew_figure(id)
		_t.check("%s is at home" % id, figure != null and figure.visible)
		if figure == null:
			continue
		var home := figure.position
		var road_a := Layout.START
		var road_b := Layout.spot("gate")
		for k in 8:
			var way := Vector3.BACK.rotated(Vector3.UP, k * TAU / 8.0)
			var from: Vector3 = _hub.HUB_ORIGIN + home - way * 9.0
			from.y = _hub.land.height(home.x - way.x * 9.0, home.z - way.z * 9.0) + Tuning.RADIUS + 0.05
			_game.player.reset_to(from, way * RAM)
			_game.player.body().global_position = from
			var nearest := INF
			var road := INF
			for i in int(1.4 * Engine.physics_ticks_per_second):
				await physics_frame
				var ball: Vector3 = _hub.to_local_point(_game.player.ball_position())
				nearest = minf(nearest, Vector2(ball.x - figure.position.x, ball.z - figure.position.z).length())
				var at := Vector2(figure.position.x, figure.position.z)
				road = minf(road, at.distance_to(Geometry2D.get_closest_point_to_segment(at, road_a, road_b)))
			_t.check("%s hops out of a ball's way from %d degrees" % [id, k * 45], nearest > Tuning.RADIUS + 0.35, "%.2f m" % nearest)
			_t.check("%s stays off the road to the gate, from %d degrees" % [id, k * 45], road > ROAD_M, "%.1f m" % road)
			_game.player.reset_to(_hub.spawn_position())
			await _physics(int(1.6 * Engine.physics_ticks_per_second))
			_t.check("%s sits in place again" % id, figure.position.is_equal_approx(home), "%s, %s" % [figure.position, home])


# The walk ends while things swing, a light one is in the air and somebody is in a hop. In that same frame, without
# another tick, all of it stands as it was built.
func _leaves_in_mid_swing() -> void:
	var lamps: Array = _hub.lamps.lights
	var flames: Node3D = _hub.root.find_child("Flames", true, false)
	_game.player.reset_to(_hub.spawn_position())
	await _until_still()
	await _physics(int(3.0 * Engine.physics_ticks_per_second))
	var ids := ["fire", "generator", "lockers"]
	var home := ids.map(_poses)
	var solids := ids.map(_layers)
	var shell: Node3D = _answers.shell_of("lockers")
	var shut := shell.transform
	var burning := flames.transform
	var steady := lamps.map(func(light: Light3D) -> float: return light.get_meta("energy"))
	var seats := {}
	for id: String in Layout.AWAY:
		seats[id] = _hub.crew_figure(id).position

	for id: String in ["fire", "generator"]:
		var way := _way_to(id)
		await _dash(way[0], way[1], func() -> bool: return _answers.stir(id) > 0.2)
	var at: Vector3 = _hub.HUB_ORIGIN + seats["line_splicer"] + Vector3(0.0, 0.0, 6.0)
	at.y = _hub.land.height(at.x - _hub.HUB_ORIGIN.x, at.z - _hub.HUB_ORIGIN.z) + Tuning.RADIUS + 0.05
	await _dash(at, Vector3.FORWARD, func() -> bool: return _hub.crew_figure("line_splicer").position.distance_to(seats["line_splicer"]) > 0.3)
	var way := _way_to("lockers")
	await _dash(way[0], way[1], func() -> bool: return 0 in _layers("lockers") and not shell.transform.is_equal_approx(shut))
	_t.check("leaving: the fire or the generator is still swinging", not _same(_poses("fire") + _poses("generator"), home[0] + home[1]))
	_t.check("leaving: the lockers are in the air and let the ball through", 0 in _layers("lockers") and not shell.transform.is_equal_approx(shut))
	_t.check("leaving: somebody is off their seat", not _hub.crew_figure("line_splicer").position.is_equal_approx(seats["line_splicer"]))
	_t.check("leaving: the flames are not at rest", not flames.transform.is_equal_approx(burning))

	_hub.leave_walk()
	for k in ids.size():
		_t.check("left: %s stands as it was built" % ids[k], _same(_poses(ids[k]), home[k]))
		_t.check("left: %s is solid" % ids[k], _layers(ids[k]) == solids[k] and not 0 in solids[k], str(_layers(ids[k])))
	_t.check("left: the lockers are down", shell.transform.is_equal_approx(shut))
	_t.check("left: nothing moves", _answers.still())
	_t.check("left: the flames burn as they did", flames.transform.is_equal_approx(burning), "%s, %s" % [flames.transform, burning])
	_t.check("left: the lamps are as bright as they are built", range(lamps.size()).all(func(i: int) -> bool:
		return is_equal_approx((lamps[i] as Light3D).light_energy, steady[i])))
	for id: String in seats:
		_t.check("left: %s sits in place" % id, _hub.crew_figure(id).position.is_equal_approx(seats[id]))


func _dash(from: Vector3, way: Vector3, there: Callable) -> void:
	_game.player.reset_to(from, way * RAM)
	_game.player.body().global_position = from
	for i in int(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		if there.call():
			return


func _same_at_any_rate() -> void:
	var peaks := []
	for hz: int in [60, 90, 120]:
		var swing := Answers.Swing.new()
		swing.node = Node3D.new()
		swing.spec = Answers.ROWS["fire"]["parts"]["Kettle"]
		swing.base = Transform3D.IDENTITY
		swing.kick(1.0, Vector3.BACK)
		for i in hz / 2:
			swing.step(1.0 / hz)
		var full := swing.x
		MotionPrefs.reduced_motion = true
		swing.step(0.0)
		var calm := swing.node.basis.get_euler().length()
		MotionPrefs.reduced_motion = false
		_t.check("%d Hz: reduced motion shows less of it" % hz, calm < absf(full) * 0.5, "%.3f of %.3f" % [calm, full])
		peaks.append(full)
		swing.node.free()
	_t.check("a part swings the same at 60, 90 and 120 Hz", absf(peaks[0] - peaks[1]) < 0.001 and absf(peaks[1] - peaks[2]) < 0.001, str(peaks))
