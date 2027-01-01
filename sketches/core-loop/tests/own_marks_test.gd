extends SceneTree

# The player's own marks (movement/indicator.gd) in a real game: thin lines on the ground, no fill, and the ball spared.
# The cut round the ball is done by the shader from two numbers, so the test holds those numbers to the ball as it
# rolls; that the pixels stay the same is checked on a drawn picture. `--plant-blind-marks` takes the ball away from
# the painter, `--plant-flat-lane` takes the ground away, `--plant-no-head` draws the kick as a plain cone,
# `--plant-bare-line` leaves the dark edge away: each must turn its check red.

const Player := preload("res://src/movement/player_ball.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")

# Two edges and two ends of a lane 26 m long and 2 m wide, in lines a tenth of a metre wide, and its ticks.
const THIN := 9.0

var _t := T.new("own_marks_test")
var _game
var _player
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id("remembered_cannon")
	_game.run.class_def = def
	_player.fit_class(def)
	await _ticks(60)
	if T.plant_active("--plant-blind-marks"):
		_player.indicator.ball_at = Callable()
	if T.plant_active("--plant-flat-lane"):
		_player.indicator.ground_at = Callable()
	_material()
	await _lane_held()
	_far_shapes()
	_more_places()
	_arrow_head()
	_dark_edge()
	_game.free()
	quit(_t.verdict())


func _material() -> void:
	var code: String = Indicator.OwnMark.code
	_t.check("what stands in front hides a mark", not code.contains("depth_test_disabled"))


# What is on the screen now: the painter's one mesh.
func _mesh() -> ImmediateMesh:
	return _player.indicator.get_child(0).mesh


# Every three are a triangle. Mesh.get_faces() would keep answering with the first picture.
func _corners() -> PackedVector3Array:
	return _mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


# Cannon's lane while fire is held, with the ball rolling.
func _lane_held() -> void:
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _ticks(30)
	_source.press = {"fire_pressed": true}
	_source.hold = {"move": Vector2(0.0, 1.0), "fire_held": true}
	var ind = _player.indicator
	var off_ball := 0.0
	var spared := true
	var seen := 0
	for i in 20:
		await process_frame
		await physics_frame
		if not ind.shapes.has("cannon_paint"):
			continue
		seen += 1
		ind._process(0.0)
		var mat := _mesh().surface_get_material(0) as ShaderMaterial
		var hull = mat.get_shader_parameter("hull") if mat != null and mat.shader == Indicator.OwnMark else null
		if hull == null or float(hull) < 1.5:
			spared = false
			continue
		off_ball = maxf(off_ball, _player.shown_position().distance_to(mat.get_shader_parameter("ball")))
	_t.check("the lane is drawn while fire is held", seen > 10, "%d of 20" % seen)
	_t.check("the cut stays on the ball as it rolls", spared and off_ball < 0.01, "%.3f m off" % off_ball)
	var lane: Dictionary = ind.shapes["cannon_paint"]
	ind.clear("cannon_bracket_l")
	ind.clear("cannon_bracket_r")
	ind._process(0.0)
	var corners: PackedVector3Array = _corners()
	var area := 0.0
	var worst := 0.0
	var along := (lane["to"] - lane["from"] as Vector3).normalized()
	var far := 0.0
	for i in range(0, corners.size(), 3):
		area += (corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).length() * 0.5
	for v in corners:
		far = maxf(far, (v - lane["from"]).dot(along))
		worst = maxf(worst, absf(v.y - _game.combat.floor_at(v + Vector3.UP).y))
	_t.check("the lane is lines, not a sheet", area > 1.0 and area < THIN, "%.1f m2 for %.0f m2 of lane" % [area, lane["from"].distance_to(lane["to"]) * lane["width"]])
	_t.check("the lines lie on the ground", worst < 0.6, "%.2f m off" % worst)
	var painted: Dictionary = _game.combat.last_cannon_paint.duplicate()
	_source.hold = {}
	_source.press = {"fire_released": true}
	await _ticks(2)
	var shot: Dictionary = _game.combat.last_shot
	var length := Vector2(shot["to"].x - lane["from"].x, shot["to"].z - lane["from"].z).length() if String(shot.get("weapon_id", "")) == "cannon_lane" else 0.0
	_t.check("the lines end where the shot ends", absf(far - float(painted["ahead"])) < 0.6 and absf(length - float(painted["ahead"])) < 1.0,
		"drawn to %.1f m, painted %.1f m, fired %.1f m" % [far, painted["ahead"], length])


# A mark in the air stays there, whatever the ground does.
func _far_shapes() -> void:
	var ind = _player.indicator
	ind.clear_all()
	var high: Vector3 = _player.ball_position() + Vector3.UP * 12.0
	ind.set_shape("high", {"kind": "line", "from": high, "to": high + Vector3.RIGHT * 8.0, "width": 1.0, "color": Color.WHITE})
	ind._process(0.0)
	var low := INF
	for v in _corners():
		low = minf(low, v.y)
	_t.check("a line high in the air is not pulled to the ground", low > high.y - 0.2, "%.2f m under it" % (high.y - low))


# One blow that lands in several places has the whole ring at each of them.
func _more_places() -> void:
	var ind: Indicator = _player.indicator
	var player: Player = _player
	var high: Vector3 = player.ball_position() + Vector3.UP * 12.0
	var places: Array[Vector3] = [high, high + Vector3.RIGHT * 10.0, high + Vector3.LEFT * 10.0]
	ind.clear_all()
	ind.set_shape("three", {"kind": "ring", "centre": places[0], "also": places.slice(1), "radius": 3.0, "color": Color.WHITE})
	ind._process(0.0)
	var corners := _corners()
	var drawn := places.map(func(at: Vector3) -> int: return Array(corners).filter(func(v: Vector3) -> bool: return v.distance_to(at) < 4.0).size())
	@warning_ignore("return_value_discarded")
	_t.check("each place of one blow has its own ring", drawn[0] > 0 and drawn.count(drawn[0]) == places.size(), str(drawn))


# The way a kick or a slingshot goes ends in an arrow head that reads from above and from the side, and starts clear of
# the ball.
func _arrow_head() -> void:
	var ind = _player.indicator
	for dir in [Vector3(1.0, 0.0, 0.0), Vector3(0.6, 0.8, 0.0)]:
		ind.clear_all()
		var ball: Vector3 = _player.ball_position()
		var side: Vector3 = dir.cross(Vector3.UP).normalized()
		ind.set_shape("kick", {"kind": "cone", "apex": ball, "dir": dir, "length": 5.0, "half_angle": 0.25, "clear": 1.0,
			"aim": not T.plant_active("--plant-no-head"), "color": Color.WHITE})
		ind._process(0.0)
		var near := INF
		var far := 0.0
		var wide := [Vector2.ZERO, Vector2.ZERO]
		for v in _corners():
			var off: Vector3 = v - ball - Vector3.UP * Indicator.LIFT
			var along := off.dot(dir)
			near = minf(near, along)
			far = maxf(far, along)
			var at_head := int(along > 5.0 - Indicator.HEAD.x - 0.05)
			wide[at_head] = (wide[at_head] as Vector2).max(Vector2(absf(off.dot(side)), absf(off.dot(side.cross(dir)))))
		var line: Vector2 = wide[0]
		var head: Vector2 = wide[1]
		_t.check("the arrow's head is wider than its line from above and from the side", minf(head.x, head.y) > maxf(line.x, line.y) * 3.0,
			"line %s, head %s m" % [line, head])
		_t.check("the arrow starts outside the ball and ends at its tip", near >= Indicator.HULL - 0.01 and absf(far - 5.0) < 0.01, "%.2f to %.2f m" % [near, far])


# On a pale floor a line wears a thin dark edge outside its colour.
func _dark_edge() -> void:
	var ind = _player.indicator
	var wide := {}
	for edged in [false, true]:
		ind.clear_all()
		ind.lie_on("park_pit" if edged and not T.plant_active("--plant-bare-line") else "park_dam")
		var high: Vector3 = _player.ball_position() + Vector3.UP * 12.0
		ind.set_shape("edge", {"kind": "line", "from": high, "to": high + Vector3.RIGHT * 8.0, "width": 0.0, "color": Color.WHITE})
		ind._process(0.0)
		var dark := 0.0
		var bright := 0.0
		var tones: PackedColorArray = _mesh().surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var corners := _corners()
		for i in corners.size():
			var off := absf(corners[i].z - high.z)
			if tones[i].r < 0.5:
				dark = maxf(dark, off)
			else:
				bright = maxf(bright, off)
		wide[edged] = Vector2(bright, dark)
	_t.check("a line on other floors has no dark edge", is_zero_approx(wide[false].y), str(wide[false]))
	_t.check("on a pale floor the edge stands out beside the colour", wide[true].y > wide[true].x + 0.03 and wide[true].y < wide[true].x + 0.08, str(wide[true]))
