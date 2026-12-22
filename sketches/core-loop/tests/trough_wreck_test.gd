# smoke: solo (the ball's speed is read tick by tick)
extends SceneTree

# Every half of the Flume's trough comes down in the running game with the real ball under it.
# (a) on a ball at rest it goes to pieces: nothing of it is solid;
# (b) so it does on a ball that comes across its landing place at 25 m/s, and takes no speed from it;
# (c) its staves fly clear of the ball;
# (d) it does not come down through the camera either;
# (e) a half with nobody under it stays whole and solid, unless it would lie across the way down.
# `-- spans=0-3` drops only these, so that several runs can share the work. (e) goes with the last span.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SEED := 31
const FAST_MPS := 25.0
const LEAD_S := 0.3
const FALL_S := 8.0
const AFTER_S := 0.4
# A blow, and not the ground: a ball loses this much in one step.
const HIT_MPS := 4.0
const HIGH_M := 16.0
const ALONE_S := 6.0
const CLEAR_M := 1.4
# Out of the way of everything that falls.
const AWAY := Vector3(230.0, 1.05, 480.0)

var _game
var _course
var _t := preload("res://tests/support/t.gd").new("trough_wreck_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await _boot()
	for first_fast: bool in [false, true]:
		await _build()
		for i: int in _which():
			await _come_down(i, first_fast)
	if _which().has(_course.trough.spans.size() - 1):
		await _build()
		await _alone()
	await _leave()


func _leave() -> void:
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _boot() -> void:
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


func _which() -> Array:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("spans="):
			var ends := arg.trim_prefix("spans=").split("-")
			return range(int(ends[0]), int(ends[-1]) + 1)
	return range(_course.trough.spans.size())


func _build() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, _course != null)
	for i in 4:
		await physics_frame
	_course = _game.world.activities.site("surge_run").course
	while not _course.ready_to_ride():
		await physics_frame


# What falls, and the body that takes its place.
func _pieces(i: int, half: int) -> Array:
	var breaks: int = _course.trough.break_span
	if i == breaks or i == breaks - 1:
		var title: String = "FarHalf" if i == breaks else "NearHalf"
		return [_course.get_node("Bridge/" + title), _course.get_node("Bridge/%sWreck" % title)]
	var span: Node = _course.get_node("Span%d" % (i + 1))
	return [span.get_node("Half%d" % (half + 1)), span.get_node("Wreck%d" % (half + 1))]


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + 1.05, at.z)


func _solid(wreck: Node) -> bool:
	return not (wreck.get_child(0) as CollisionShape3D).disabled


func _is_bridge(i: int) -> bool:
	return i == _course.trough.break_span or i == _course.trough.break_span - 1


# The place on the trough over the middle of this half.
func _middle(i: int, half: int) -> float:
	var reach: Vector2 = _course.trough.spans[i]
	var share := (reach.y - reach.x) * 0.2
	return (reach.x + reach.y) * 0.5 if _is_bridge(i) else (reach.x + share if half == 0 else reach.y - share)


# One span, and the ball under its first half and then under its second one, which lands a moment later.
func _come_down(i: int, first_fast: bool) -> void:
	_drop(i)
	for half in 1 if _is_bridge(i) else 2:
		# It was down before the ball could be under it, so it comes down once more.
		if not _pieces(i, half)[0].visible:
			await _build()
			_drop(i)
		await _under(i, half, first_fast == (half == 0))
		# The next one is on its way while this one still lands, unless it stands so low that it would be down too soon.
		if half == 0 and i + 1 < _course.trough.spans.size() and _pieces(i + 1, 0)[0].position.y - _pieces(i + 1, 0)[1].position.y > HIGH_M:
			_drop(i + 1)


func _drop(i: int) -> void:
	if _course.model.fallen[i] == 0:
		_course.model.fallen[i] = 1
		_course._drop(i)


func _under(i: int, half: int, fast: bool) -> void:
	var node: Node3D = _pieces(i, half)[0]
	var wreck: Node3D = _pieces(i, half)[1]
	var d := _middle(i, half)
	var way: Vector3 = _course.trough.line.side(d) * (FAST_MPS if fast else 0.0)
	var spot := _on_ground(_course.trough.line.at(d))
	var hz := Engine.physics_ticks_per_second
	var before := node.position.y
	var let_go := false
	var landed := -1
	var speed := way.length()
	var struck := []
	var nearest := INF
	var last: bool = half == 1 or _is_bridge(i)
	var over := INF
	var through := 0
	for tick in int(FALL_S * hz):
		if not let_go:
			var falls := (before - node.position.y) * hz
			before = node.position.y
			var left := (node.position.y - wreck.position.y) / falls if falls > 1.0 else FALL_S
			let_go = left < LEAD_S
			_game.player.reset_to(_on_ground(spot - way * minf(left, LEAD_S)), way)
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var lens := _lens_over(i, half, node)
		through += int(node.visible and over < 0.0 and lens >= 0.0 and lens < INF)
		over = lens
		if let_go:
			var now := Vector2(_game.player.state.velocity.x, _game.player.state.velocity.z).length()
			if speed - now > HIT_MPS:
				struck.append_array(_beside(ball))
			speed = now
		if landed < 0 and (not node.visible or node.transform.is_equal_approx(wreck.transform)):
			landed = tick
		if landed >= 0:
			for p: Vector3 in _staves():
				nearest = minf(nearest, p.distance_to(ball))
			if not last or tick > landed + AFTER_S * hz:
				break
	var name := "span %d half %d, %s: " % [i, half, "25 m/s" if fast else "at rest"]
	_t.check(name + "it has gone to pieces", landed >= 0 and not node.visible and not _solid(wreck), "solid %s" % _solid(wreck))
	_t.check(name + "no piece of the trough stops the ball", struck.is_empty(), str(struck))
	_t.check(name + "its staves fly clear of it", _staves().size() > 30 and nearest > CLEAR_M, "%d, %.1f m" % [_staves().size(), nearest])
	_t.check(name + "it does not come down through the camera", through == 0, "%d times" % through)


# How far the camera is over the floor of this piece, negative under it. INF beside it.
func _lens_over(i: int, half: int, node: Node3D) -> float:
	var reach: Vector2 = _course.trough.spans[i]
	var stands := _middle(i, half)
	if _is_bridge(i):
		stands = reach.y if i == _course.trough.break_span else reach.x
	var at: Vector3 = _course.trough.line.locate(_course.trough.line.at(stands) + node.transform.affine_inverse() * _game.ctx.camera.global_position)
	return at.z if absf(at.x - _middle(i, half)) < (reach.y - reach.x) * 0.2 and absf(at.y) < _course.trough.half_width(at.x) else INF


func _alone() -> void:
	_game.player.reset_to(AWAY, Vector3.ZERO)
	for i in _course.trough.spans.size() - _course.trough.held_spans:
		_drop(i)
	for tick in int(ALONE_S * Engine.physics_ticks_per_second):
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame
	var whole := 0
	var odd := []
	for i in _course.trough.spans.size() - _course.trough.held_spans:
		for half in 1 if _is_bridge(i) else 2:
			var pieces := _pieces(i, half)
			whole += int(_solid(pieces[1]))
			if pieces[0].visible != _solid(pieces[1]) or _is_bridge(i) and not pieces[0].visible:
				odd.append([i, half])
	_t.check("(e) with nobody under it what is whole is solid, and what is gone is not", odd.is_empty() and whole >= 4 and _staves().is_empty(), "%d whole, %s" % [whole, odd])


# What of the trough stands at this place.
func _beside(spot: Vector3) -> Array:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = 2.5
	query.transform.origin = spot
	return _game.get_world_3d().direct_space_state.intersect_shape(query).filter(func(hit: Dictionary) -> bool: return _course.is_ancestor_of(hit.collider)).map(func(hit: Dictionary) -> String: return hit.collider.name)


func _staves() -> PackedVector3Array:
	return _course.get_node("Burst").staves() if _course.has_node("Burst") else PackedVector3Array()
