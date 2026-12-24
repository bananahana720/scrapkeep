extends SceneTree

# smoke: fixed-fps=60
# Every lane the player aims from the ball leaves the ball free (movement/indicator.gd): no bar across its end, no line
# within the reach of its tools, at 60, 90 and 120 Hz and while the ball rolls. It still ends where the move ends and is
# as wide. A strip that lies elsewhere keeps both ends. `--plant-closed` takes the open end away from every lane and must
# turn the checks red.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const Torch := preload("res://src/combat/actives/cutting_torch.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const PILOTS := {"line_reel": "line_splicer", "line_drive": "runner_gunner", "claw_drag": "tarn", "detonation_line": "demolitions_caster",
	"cannon_lane_charge": "remembered_cannon"}

var _t := T.new("own_lanes_test")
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


func _be(id: String) -> void:
	var def: Resource = ClassDef.by_id(id)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.abilities.refill()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(60)
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _aimed("%d Hz" % hz)
	Engine.physics_ticks_per_second = usual
	_elsewhere()
	_game.free()
	quit(_t.verdict())


# What each pilot's line move draws, from the move's own geometry, with the ball rolling.
func _aimed(at: String) -> void:
	_source.hold = {"move": Vector2(0.0, 1.0)}
	for skill in ["line_reel", "line_drive", "claw_drag", "detonation_line", "cannon_lane_charge"]:
		_be(PILOTS[skill])
		await _ticks(12)
		var row: Dictionary = _game.combat.line_skill_row(skill)
		_judge("%s, %s" % [at, skill], _game.combat.line_geometry(1.0) if row.is_empty() else row["geometry"].call(1.0))
	_source.press = {"fire_pressed": true}
	_source.hold = {"move": Vector2(0.0, 1.0), "fire_held": true}
	await _ticks(20)
	_judge("%s, Cannon's shot" % at, _player.indicator.shapes.get("cannon_paint", {}))
	_source.hold = {}
	_source.press = {"fire_released": true}
	await _ticks(4)
	var ball: Vector3 = _player.ball_position()
	_judge("%s, torch" % at, {"kind": "line", "from": ball, "to": ball + Vector3.FORWARD * Torch.REACH, "width": Torch.WIDTH, "fill": 0.0, "open": "from"})


func _drawn(shape: Dictionary) -> PackedVector3Array:
	var ind = _player.indicator
	ind.clear_all()
	ind.set_shape("probe", shape)
	ind._process(0.0)
	return ind.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _judge(name: String, shape: Dictionary) -> void:
	if shape.is_empty():
		_t.check(name + ": is drawn", false)
		return
	shape = shape.duplicate()
	if T.plant_active("--plant-closed"):
		shape.erase("open")
	var from: Vector3 = shape["from"]
	var to: Vector3 = shape["to"]
	var dir := from.direction_to(to)
	var side := Vector3(dir.x, 0.0, dir.z).cross(Vector3.UP).normalized()
	var ball: Vector3 = _player.shown_position()
	var near := INF
	var far := 0.0
	var wide := 0.0
	for v in _drawn(shape):
		if v.is_equal_approx(from + Vector3.UP * Indicator.LIFT):
			continue
		near = minf(near, v.distance_to(ball))
		far = maxf(far, (v - from).dot(dir))
		wide = maxf(wide, absf((v - from).dot(side)))
	_t.check(name + ": no line within the ball's tools", near > Indicator.TOOLS - Indicator.EDGE - Indicator.LIFT, "%.2f m" % near)
	# The ticks stand outside the side lines. A lane drawn in towards the ball stops short of the ball's tools.
	var short := Indicator.TOOLS if String(shape.get("open", "")) == "to" else 0.0
	_t.check(name + ": it ends where the move ends and is as wide", far > from.distance_to(to) - short - 0.3 and far < from.distance_to(to) + 0.3 and wide > float(shape["width"]) * 0.5 - 0.15 and wide < float(shape["width"]) * 0.5 + Indicator.TICK_LEN + 0.15,
		"%.1f of %.1f m, half width %.2f of %.2f" % [far, from.distance_to(to), wide, float(shape["width"]) * 0.5])


# The ends of a strip that lies between two other points say where it stops.
func _elsewhere() -> void:
	var at: Vector3 = _player.ball_position() + Vector3(20.0, 60.0, 0.0)
	_t.check("a strip elsewhere keeps both ends", _bar(at, 0.0) and _bar(at, 8.0))


func _bar(at: Vector3, along: float) -> bool:
	var corners := _drawn({"kind": "line", "from": at, "to": at + Vector3.FORWARD * 8.0, "width": 3.0, "color": Color.WHITE})
	for i in range(0, corners.size(), 3):
		var left := INF
		var right := -INF
		var flat := true
		for v in [corners[i], corners[i + 1], corners[i + 2]]:
			left = minf(left, v.x - at.x)
			right = maxf(right, v.x - at.x)
			flat = flat and absf(at.z - v.z - along) < 0.2
		if flat and right - left > 2.5:
			return true
	return false
