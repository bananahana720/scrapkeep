# smoke: solo (the ball's place is read tick by tick)
extends SceneTree

# What of the Flume's trough has landed whole, in the running game with the real ball.
# (a) A ball that rolls into a half that has just landed, while the rest of its span still falls,
#     finds it seen and solid, or gone and not solid.
#     At 60, 90 and 120 steps a second; `-- hz=60` takes one of them.
# (c) Heard by a ball that fell into the canyon at the broken bridge: the near half groans from its own place, and a
#     second later or more it falls and booms where it lands, each once. At the same rates.
#     Seen by it without turning the camera: chips come off the beams above, 4 to 18 m ahead, from the groan until the
#     landing, and then the dust rolls past it from the side of the fall and is gone.
# (b) The hoops of a half of the bridge that went to pieces early go with it and never come back.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SEED := 31
const RATES: Array[int] = [60, 90, 120]
const ROLLS_MPS := 20.0
const FROM_M := 18.0
const AFTER_S := 1.5
const FALL_S := 8.0
# So near its middle line the ball is at the wood of its walls.
const NEAR_M := 10.5
# Out of the way of everything that falls.
const AWAY := Vector3(230.0, 1.05, 480.0)
const AWAY_TICKS := 12
const BELOW_M := 34.0
const BEFORE_M := 45.0
const HEARS_S := 12.0
const CHIPS_M := Vector2(4.0, 18.0)

var _game
var _course
var _t := preload("res://tests/support/t.gd").new("trough_landed_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	var rate := Engine.physics_ticks_per_second
	var rates: Array[int] = RATES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			rates = [int(arg.trim_prefix("hz="))]
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		await _build()
		var met := 0
		for i: int in _course.trough.break_span - 1:
			met += int(await _roll_into(i, (i + 1) % 2))
		_t.check("(a) %d Hz: the ball met halves that lay whole" % hz, met >= 2, "%d" % met)
		await _build()
		await _heard_below(hz)
	Engine.physics_ticks_per_second = rate
	await _build()
	for title: String in ["FarHalf", "NearHalf"]:
		await _early(title)
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _build() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, _course != null)
	for i in 4:
		await physics_frame
	_course = _game.world.activities.site("surge_run").course
	while not _course.ready_to_ride():
		await physics_frame


# The ball out of the way, and the lens with it: a half does not stay whole over either.
func _go_away() -> void:
	_game.player.reset_to(AWAY, Vector3.ZERO)
	_game.camera.snap(Vector3.FORWARD)
	for tick in AWAY_TICKS:
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame


# Whether this half lay whole and the ball came to it while its span still fell.
func _roll_into(i: int, half: int) -> bool:
	var node: Node3D = _course.get_node("Span%d/Half%d" % [i + 1, half + 1])
	var wall: CollisionShape3D = _course.get_node("Span%d/Wreck%d" % [i + 1, half + 1]).get_child(0)
	var middle: Node3D = _course.get_node("Span%d/Middle" % (i + 1))
	await _go_away()
	_course.bring_down(i)
	for tick in int(FALL_S * Engine.physics_ticks_per_second):
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame
		if not wall.disabled or not node.visible:
			break
	if wall.disabled:
		return false
	var reach: Vector2 = _course.trough.spans[i]
	var share := (reach.y - reach.x) * 0.2
	var d := reach.x + share if half == 0 else reach.y - share
	var aim := Vector3(node.global_position.x, 0.0, node.global_position.z)
	var way: Vector3 = _course.trough.line.side(d)
	way = Vector3(way.x, 0.0, way.z).normalized()
	var from := aim - way * FROM_M
	_game.player.reset_to(Vector3(from.x, _game.ctx.terrain.height(from.x, from.z) + 1.05, from.z), way * ROLLS_MPS)
	var met := false
	var unseen := 0
	for tick in int(AFTER_S * Engine.physics_ticks_per_second):
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		met = met or middle.visible and absf((ball - aim).dot(way)) < NEAR_M
		unseen += int(node.visible == wall.disabled)
	_t.check("(a) %d Hz, span %d half %d: seen and solid, or gone and not solid" % [Engine.physics_ticks_per_second, i, half], unseen == 0, "%d ticks apart, visible %s, solid %s" % [unseen, node.visible, not wall.disabled])
	return met


func _heard_below(hz: int) -> void:
	var trough = _course.trough
	var near: Vector2 = trough.spans[trough.break_span - 1]
	var heard := []
	var clock := [0.0]
	var hear := func(kind: String, at: Vector3) -> void: heard.append([kind, clock[0], at])
	_game.ctx.events.world_fact.connect(hear)
	# In at the mouth, as a ride starts, and then on to where the bridge breaks ahead.
	var into: float = trough.mouth_m - 4.0
	_game.player.reset_to(trough.line.at(into) + Vector3.UP * 1.5, trough.line.tangent(into) * ROLLS_MPS)
	while _course.model.phase != _course.model.RUNNING and clock[0] < HEARS_S:
		await physics_frame
		clock[0] += 1.0 / hz
	var before: float = near.x - BEFORE_M
	while _course.model.fallen[trough.break_span] == 0 and clock[0] < 2.0 * HEARS_S:
		_game.player.reset_to(trough.line.at(before) + Vector3.UP * 1.05, Vector3.ZERO)
		await physics_frame
		clock[0] += 1.0 / hz
	_t.check("(c) %d Hz: the far half breaks in front of the ball" % hz, _course.model.fallen[trough.break_span] == 1, "after %.2f s" % clock[0])
	var below: float = trough.ground_line.locate(trough.line.at(near.y)).x + BELOW_M
	var spot: Vector3 = trough.ground_line.at(below)
	spot.y = _game.ctx.terrain.height(spot.x, spot.z) + 1.05
	_game.player.reset_to(spot, Vector3.ZERO)
	_game.camera.snap(trough.ground_line.tangent(below))
	heard.clear()
	var down := INF
	var solid_s := INF
	var wreck: CollisionShape3D = _course.get_node("Bridge/NearHalfWreck").get_child(0)
	var until: float = clock[0] + HEARS_S
	var signs = _course.get_node("Flood/BridgeSigns")
	var flat := func(v: Vector3) -> Vector3: return Vector3(v.x, 0.0, v.z)
	var fall_side: Vector3 = flat.call(trough.line.at((near.x + near.y) * 0.5) - spot).normalized()
	var chips := {"first": INF, "last": -INF, "odd": 0, "seen": 0}
	var dust := {"first": INF, "last": -INF, "from": -INF, "to": INF, "on_ball": 0}
	while clock[0] < until:
		_game.player.reset_to(spot, Vector3.ZERO)
		await physics_frame
		clock[0] += 1.0 / hz
		if down == INF and _course.model.on_ground_line:
			down = clock[0]
		if solid_s == INF and not wreck.disabled:
			solid_s = clock[0]
		for from: Vector3 in signs.trickles():
			chips.first = minf(chips.first, clock[0])
			chips.last = maxf(chips.last, clock[0])
			var off: float = flat.call(from - spot).length()
			chips.odd += int(off < CHIPS_M.x or off > CHIPS_M.y or from.y < spot.y + 4.0)
			chips.seen += int(_game.camera.cam.is_position_in_frustum(Vector3(from.x, spot.y + 2.0, from.z)))
		for at: Vector3 in signs.clouds():
			dust.first = minf(dust.first, clock[0])
			dust.last = maxf(dust.last, clock[0])
			var gap: float = flat.call(at - spot).dot(fall_side)
			dust.from = maxf(dust.from, gap)
			dust.to = minf(dust.to, gap)
			dust.on_ball += int(flat.call(at - spot).length() < 8.0)
	_game.ctx.events.world_fact.disconnect(hear)
	var middle: Vector3 = trough.line.at((near.x + near.y) * 0.5)
	var groans := heard.filter(func(one: Array) -> bool: return one[0] == "trestle_groan" and one[2].distance_to(middle) < 1.0)
	var booms := heard.filter(func(one: Array) -> bool: return one[0] == "trestle_landed" and Vector2(one[2].x - middle.x, one[2].z - middle.z).length() < near.y - near.x)
	var said := "down %.2f, solid %.2f, heard %s" % [down, solid_s, heard.map(func(one: Array) -> String: return "%s %.2f" % [one[0], one[1]])]
	_t.check("(c) %d Hz: the near half groans once, from its own place, when the ball is down" % hz, groans.size() == 1 and down < INF and groans[0][1] >= down + 0.45, said.left(700))
	_t.check("(c) %d Hz: it booms once where it lands, as it lands, and lower than it stood" % hz,
		groans.size() == 1 and booms.size() == 1 and booms[0][1] >= groans[0][1] + 1.0 and absf(booms[0][1] - solid_s) < 0.05 and booms[0][2].y < middle.y - 3.0, said.left(700))
	var groan_s: float = groans[0][1] if groans.size() == 1 else INF
	_t.check("(c) %d Hz: chips fall ahead in the picture from the groan until it lands" % hz, absf(chips.first - groan_s) < 0.1 and absf(chips.last - solid_s) < 0.1 and chips.odd == 0 and chips.seen > 0, "groan %.2f, solid %.2f, %s" % [groan_s, solid_s, chips])
	_t.check("(c) %d Hz: the dust of the landing comes from the side of the fall, goes past the ball and is gone" % hz,
		absf(dust.first - solid_s) < 0.1 and dust.from > 15.0 and dust.to < -15.0 and dust.on_ball == 0 and dust.last < solid_s + 5.0 and signs.get_children().all(func(a: Node3D) -> bool: return not a.visible), "solid %.2f, %s" % [solid_s, dust])


func _early(title: String) -> void:
	var bridge: Node3D = _course.get_node("Bridge")
	var node: Node3D = bridge.get_node(title)
	var piece := 1 if title == "FarHalf" else 0
	var span: int = _course.trough.break_span - 1 + piece
	var reach: Vector2 = _course.trough.spans[span]
	var inside: Vector3 = _course.trough.line.at((reach.x + reach.y) * 0.5)
	_course.bring_down(span)
	for tick in Engine.physics_ticks_per_second:
		_game.player.reset_to(inside, Vector3.ZERO)
		await physics_frame
		if not node.visible:
			break
	var hoops := bridge.get_children().filter(func(child: Node) -> bool: return child.get_meta("piece", -1) == piece)
	var hidden := hoops.filter(func(hoop: Node3D) -> bool: return not hoop.visible)
	var back := {}
	for tick in 2 * Engine.physics_ticks_per_second:
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame
		for hoop: Node3D in hidden:
			if hoop.visible:
				back[hoop.get_index()] = true
	_t.check("(b) %s: it went to pieces with hoops still on it" % title, not node.visible and not hidden.is_empty(), "%d of %d" % [hidden.size(), hoops.size()])
	_t.check("(b) %s: they never come back" % title, back.is_empty(), "%d came back" % back.size())
