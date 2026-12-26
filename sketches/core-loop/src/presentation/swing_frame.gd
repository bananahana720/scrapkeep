extends Node3D

# One of the Pit's swing frames (its timber: swing_gantry.gd). The beam is solid, the posts have no body: at the first
# touch what the ball meets of a post flies apart, whatever the speed, and the ball rolls on as if nothing had been there.
# On one post the frame leans over the gap. Without both the beam comes down and breaks up on the ground, but never while
# somebody hangs from it. A stage entered again has every frame standing.

const SwingGantry := preload("res://src/presentation/swing_gantry.gd")

const SIDES := [-1.0, 1.0]
const LEAN := deg_to_rad(3.0)
const LEAN_S := 0.6
const GRAVITY := 26.0
const FALL_TURN := 0.22
# The middle of the beam lies this far over the ground when it breaks up.
const LANDS_M := 1.2
const FLY_S := 3.0
# The lowest timber goes ahead of the ball, the higher ones are left behind.
const AHEAD := Vector2(1.3, 0.35)
const ASIDE_MPS := 6.0
const UP_MPS := Vector2(4.0, 9.0)
const SPIN := Vector2(1.5, 6.0)
# A timber that meets the ground jumps up once more or twice, and sinks away at the end.
const LIES_M := 0.45
const BOUNCE := 0.35
const SLIDE := 0.6
const SINK_S := 0.6
const ROPE_NEAR_M := 3.0
# A hook right over a post holds the beam, so what breaks of the post ends this far below it.
const GRIP_M := 0.7
# Only a ball this near takes the timbers along.
const MET_M := 6.0

enum { STANDS, LEANS, FALLS, DOWN }

var state := STANDS

var _ctx
var _looks: Dictionary
var _body: StaticBody3D
var _whole: Node3D
# What is left once a post is hit. The beam and the upper posts lean and fall together, the lower posts stand by themselves.
var _up: Node3D
var _beam: Node3D
var _high: Array[Node3D] = []
var _low: Array[Node3D] = []
var _home: Transform3D
var _bare := 0.0
var _t := 0.0
var _logs: Array[Dictionary] = []
var _flown := 0.0
var _rng := RandomNumberGenerator.new()


## `looks` is SwingGantry.pieces(), `lamp` what hangs from the beam, `body` the beam's own solid.
func setup(looks: Dictionary, lamp: Node3D, body: StaticBody3D) -> void:
	_looks = looks
	_body = body
	_home = transform
	_whole = _part(looks.whole, self)
	_whole.name = "Timber"
	_up = Node3D.new()
	add_child(_up)
	_beam = _part(looks.top, _up)
	for side: float in SIDES:
		_high.append(_part(looks.high, _up, side * looks.half))
		_low.append(_part(looks.low, self, side * looks.half))
	if lamp != null:
		_up.add_child(lamp)
	_raise()


## Stands the posts among the stage's breakables.
func stand(ctx) -> void:
	_ctx = ctx
	_raise()
	var join: float = SwingGantry.JOIN_M
	for i in 2:
		_breakable(i, false, 0.0, join)
		_breakable(i, true, join, _looks.high_m - SwingGantry.BUNDLE - GRIP_M)


func post_id(side: int, high: bool) -> String:
	return "%s_%s_%s" % [name, "right" if side == 1 else "left", "high" if high else "low"]


## Everything of the frame that is drawn now.
func shown() -> Array[Node3D]:
	var parts: Array[Node3D] = [_whole]
	parts.append_array(_up.get_children())
	parts.append_array(_low)
	parts.append_array(_logs.map(func(log: Dictionary) -> Node3D: return log.view))
	return parts.filter(func(part: Node3D) -> bool: return part.is_visible_in_tree())


func _breakable(side: int, high: bool, from: float, to: float) -> void:
	var wide := SwingGantry.BUNDLE * 2.0
	_ctx.destructibles.add_piece({"id": post_id(side, high), "tier": 1, "family": "timber", "dust_kind": "timber", "drawn": false,
		"at": _home * Vector3(SIDES[side] * _looks.half, (from + to) * 0.5, 0.0), "size": Vector3(wide, to - from, wide),
		"yaw_deg": rad_to_deg(_home.basis.get_euler().y), "passable": true, "scrap_reward": 0, "on_break": _on_break.bind(side, high)})


func _raise() -> void:
	state = STANDS
	_clear_logs()
	_up.transform = Transform3D.IDENTITY
	_show_parts(false)
	if _body != null:
		_body.collision_layer = 1
		_body.transform = _home
	set_physics_process(false)
	set_process(false)


func _show_parts(broken: bool) -> void:
	_whole.visible = not broken
	_beam.visible = broken
	_up.visible = true
	for i in 2:
		_high[i].visible = broken and _stands(i, true)
		_low[i].visible = broken and _stands(i, false)


func _stands(side: int, high: bool) -> bool:
	return _ctx != null and _ctx.destructibles.state_of(post_id(side, high)) == "intact"


func _on_break(_id: String, _at: Vector3, side: int, high: bool) -> void:
	_show_parts(true)
	var foot := Vector3(SIDES[side] * _looks.half, 0.0, 0.0)
	var going: Vector3 = _ctx.player.state.velocity
	going.y = 0.0
	var off: Vector3 = _ctx.player.shown_position() - _home * foot
	if Vector2(off.x, off.z).length() > MET_M:
		going = Vector3.ZERO
	if high:
		_throw(_looks.high_logs, _up.global_transform * Transform3D(Basis.IDENTITY, foot), going)
	else:
		_throw(_looks.low_logs, global_transform * Transform3D(Basis.IDENTITY, foot), going)
	if state == STANDS:
		_lean(SIDES[side])
	set_physics_process(true)


# Over the gap, about the foot of the other post. The solid goes at once, what is drawn follows.
func _lean(gap: float) -> void:
	state = LEANS
	_bare = gap
	_t = 0.0
	if _body != null:
		_body.transform = _home * _leant(1.0)


func _leant(share: float) -> Transform3D:
	var foot := Vector3(-_bare * _looks.half, 0.0, 0.0)
	return Transform3D(Basis.IDENTITY, foot) * Transform3D(Basis(Vector3.BACK, -_bare * LEAN * share), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -foot)


func _physics_process(delta: float) -> void:
	_t += delta
	if state == LEANS:
		_up.transform = _leant(smoothstep(0.0, 1.0, minf(1.0, _t / LEAN_S)))
		if not range(2).any(func(i: int) -> bool: return _stands(i, false) and _stands(i, true)) and not _hung_from():
			state = FALLS
			_t = 0.0
			_body_away()
	elif state == FALLS:
		var from := _leant(1.0)
		var middle := from * Vector3(0.0, _looks.high_m, 0.0)
		var turned := Basis(Vector3.BACK, -_bare * FALL_TURN * _t) * from.basis
		middle.y -= 0.5 * GRAVITY * _t * _t
		_up.transform = Transform3D(turned, middle - turned * Vector3(0.0, _looks.high_m, 0.0))
		if middle.y <= _looks.high_m - SwingGantry.JOIN_M:
			_drop_posts()
		if middle.y <= LANDS_M:
			_land()


func _body_away() -> void:
	if _body != null:
		_body.collision_layer = 0


func _hung_from() -> bool:
	var kit = _ctx.player.kit
	if not kit.hooked:
		return false
	var at := (_home * _leant(1.0)).affine_inverse() * (kit.anchor as Vector3)
	return absf(at.x) < _looks.reach + ROPE_NEAR_M and absf(at.y - _looks.high_m) < ROPE_NEAR_M and absf(at.z) < ROPE_NEAR_M


# What still hangs of the posts meets the ground long before the beam does.
func _drop_posts() -> void:
	for i in 2:
		if _stands(i, true):
			_ctx.destructibles.settle_broken(post_id(i, true))
			_high[i].hide()
			_throw(_looks.high_logs, _high[i].global_transform, Vector3.ZERO)


func _land() -> void:
	state = DOWN
	set_physics_process(false)
	_throw(_looks.beam_logs, _up.global_transform, Vector3.ZERO)
	var middle := _up.global_transform * Vector3(0.0, _looks.high_m, 0.0)
	_up.hide()
	# One more breakable that breaks at once, for the sound, the dust and the splinters.
	var id := name + "_beam"
	_ctx.destructibles.add_piece({"id": id, "tier": 1, "family": "timber", "dust_kind": "timber", "drawn": false, "at": middle,
		"size": Vector3(_looks.reach * 2.0, LANDS_M * 2.0, 2.0), "yaw_deg": rad_to_deg(_home.basis.get_euler().y), "passable": true, "scrap_reward": 0})
	_ctx.destructibles.hit_piece(id, "fall", 0.0, middle, Vector3.DOWN, 20.0, true)


func _throw(places: Array, from: Transform3D, going: Vector3) -> void:
	if not is_processing():
		_clear_logs()
	_flown = 0.0
	var aside := going.cross(Vector3.UP).normalized() if going.length() > 0.1 else from.basis.z
	for i in places.size():
		var view := _part(_looks.log, self)
		view.top_level = true
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.global_transform = from * (places[i] as Transform3D)
		var high := float(i) / maxi(1, places.size() - 1)
		var side := 1.0 if i % 2 == 0 else -1.0
		_logs.append({"view": view, "speed": going * lerpf(AHEAD.x, AHEAD.y, high) + aside * side * ASIDE_MPS * _rng.randf_range(0.4, 1.2) + Vector3.UP * lerpf(UP_MPS.y, UP_MPS.x, high),
			"axis": (aside + Vector3(_rng.randf_range(-0.7, 0.7), side * 0.4, _rng.randf_range(-0.7, 0.7))).normalized(),
			"spin": _rng.randf_range(SPIN.x, SPIN.y)})
	set_process(true)


func _process(delta: float) -> void:
	_flown += delta
	for log: Dictionary in _logs:
		log.speed.y -= GRAVITY * delta
		log.view.global_position += log.speed * delta
		log.view.global_rotate(log.axis, log.spin * delta)
		var at: Vector3 = log.view.global_position
		var ground: float = _ctx.terrain.floor_height(at.x, at.z) + LIES_M
		if _flown < FLY_S - SINK_S and at.y < ground and log.speed.y < 0.0:
			log.view.global_position.y = ground
			log.speed = Vector3(log.speed.x * SLIDE, -log.speed.y * BOUNCE, log.speed.z * SLIDE)
			log.spin *= BOUNCE
	if _flown > FLY_S:
		_clear_logs()
		set_process(false)


func _clear_logs() -> void:
	for log: Dictionary in _logs:
		log.view.queue_free()
	_logs.clear()


func _part(mesh: Mesh, under: Node3D, x := 0.0) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position.x = x
	SwingGantry.open(view, _looks.paints)
	under.add_child(view)
	return view
