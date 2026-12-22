extends Node3D

const ParkMap := preload("res://src/world/park/park_map.gd")

# The pond and tailwater are thin films draped on their rideable basins.
# They feed the same splash and spray as a flood without changing traction.
const FILM_M := 0.12
const TRAIL_M := 19.0
const RING_SECONDS := 0.86
const WASH_M := 2.4
const CREST_M := 1.8

var _bank_visible := false
var _ground: Callable
var _centre: Vector2
var _half_span: Vector2
var _bank_level: float
var _yaw: float
var _decks: Array[Dictionary] = []
var _row_path: NodePath
var _sheets: Array[MeshInstance3D] = []
var _last := Vector3.INF
var _inside := false
var _path := Vector4.ZERO
var _surge := Vector4.ZERO
var _ring := Vector4.ZERO
var _sent_path := Vector4.ZERO
var _sent_surge := Vector4.ZERO
var _sent_ring := Vector4.ZERO


func setup(row: Dictionary, sites, water: ShaderMaterial) -> void:
	_ground = sites.ground
	_centre = Vector2(row.at[0], row.at[1])
	_yaw = deg_to_rad(row.yaw_deg)
	_half_span = water.get_shader_parameter("half_span")
	_bank_level = water.get_shader_parameter("bank_level_m")
	_row_path = NodePath("../ParkRows/Park_" + String(row.id))
	# A deck can mask the wake only where its footprint meets this pool.
	# Test its enclosing circle once, then keep the exact rotated rectangle.
	_decks.clear()
	for deck in sites.rows(["kicker"]):
		var centre := Vector2(deck.at[0], deck.at[1])
		var half := ParkMap.footprint_half_extents(deck)
		if ParkMap.footprint_contains(row, centre, half.length(), Vector2.INF, _half_span):
			var frame := Transform2D(-deg_to_rad(deck.yaw_deg), centre)
			_decks.append({"to_local": frame.inverse(), "half": half, "draped": deck.get("fit") == "drape"})

	visibility_changed.connect(_bank_visibility)
	_bank_visibility()


func _bank_visibility() -> void:
	# During a swap the new park can appear before the old one hides.
	if is_visible_in_tree():
		_publish_bank.call_deferred()
	else:
		_clear_bank()


func _publish_bank() -> void:
	if is_visible_in_tree():
		_bank_visible = true
		RenderingServer.global_shader_parameter_set(&"water_basin", Vector4(_centre.x, _centre.y, _half_span.x, _half_span.y))
		RenderingServer.global_shader_parameter_set(&"water_datum", Vector3(sin(_yaw), cos(_yaw), _bank_level))


func _clear_bank() -> void:
	if _bank_visible:
		_bank_visible = false
		RenderingServer.global_shader_parameter_set(&"water_basin", Vector4.ZERO)
		RenderingServer.global_shader_parameter_set(&"water_datum", Vector3.ZERO)


func _exit_tree() -> void:
	_clear_bank()


# Bind near-bank surfaces once. The shader uses the same pool datum and
# channel frame for wet steel, reflected light and the moving water.
func reflect_on(view: MeshInstance3D, deck := false) -> void:
	if not view.is_inside_tree():
		return
	var box := view.global_transform * view.get_aabb()
	var centre := box.get_center()
	var offset := (Vector2(centre.x, centre.z) - _centre).rotated(_yaw).abs()
	var reach := Vector2(box.size.x, box.size.z).length() * 0.5 + 4.0
	if box.position.y > _bank_level + 8.0 or offset.x > _half_span.x + reach or offset.y > _half_span.y + reach:
		return
	var length_m := view.get_aabb().size.z * 0.5 if deck else 0.0
	view.set_instance_shader_parameter(&"water_bounds", Vector4(_centre.x, _centre.y, _half_span.x, _half_span.y))
	view.set_instance_shader_parameter(&"water_plane", Vector4(sin(_yaw), cos(_yaw), _bank_level, length_m))
	if deck:
		view.set_instance_shader_parameter(&"wash_m", WASH_M)


func clear() -> void:
	_last = Vector3.INF
	_inside = false
	_path = Vector4.ZERO
	_surge = Vector4.ZERO
	_ring = Vector4.ZERO
	_send()


func track(ball: Vector3, delta: float, reduced: bool) -> float:
	var at := Vector2(ball.x, ball.z)
	var offset := (at - _centre).rotated(_yaw) / _half_span
	if offset.abs().x > 1.0 or offset.abs().y > 1.0:
		if _last != Vector3.INF:
			clear()
		return NAN
	if _last != Vector3.INF and _last.distance_squared_to(ball) > 64.0:
		clear()
	var motion := (ball - _last) / delta if _last != Vector3.INF and delta > 0.0 else Vector3.ZERO
	_last = ball
	var surface := _waterline(ball, offset)
	var entering := not _inside and not is_nan(surface)
	_inside = not is_nan(surface)
	var velocity := Vector2(motion.x, motion.z)
	var speed := velocity.length()
	var had_ring := _ring.w > 0.0
	var strength := clampf(maxf(speed, -motion.y) / 15.0, 0.0, 1.0)
	if reduced:
		strength *= 0.3
	if entering and not had_ring and (speed >= 7.0 or motion.y <= -4.0):
		_ring = Vector4(at.x, at.y, 0.6, strength)
	elif _ring.w > 0.0:
		_ring.z += delta * 8.5
		_ring.w = maxf(0.0, _ring.w - delta / RING_SECONDS)
	if _inside and speed >= 3.0:
		var direction := velocity / speed
		var previous := Vector2(_path.z, _path.w)
		if _surge.y > 0.0 and direction.dot(previous) > 0.0:
			direction = previous.lerp(direction, 1.0 - exp(-14.0 * delta)).normalized()
		else:
			_surge.x = 0.0
		_path = Vector4(at.x, at.y, direction.x, direction.y)
		_surge.x = minf(TRAIL_M, _surge.x + delta * speed)
		_surge.y = strength
		_surge.z = 0.0
	elif _surge.y > 0.0:
		_surge.y = maxf(0.0, _surge.y - delta * 1.4)
		_surge.z += delta * 1.6
	elif not had_ring and _ring.w <= 0.0:
		return surface
	_send()
	return surface


func _waterline(ball: Vector3, bend: Vector2) -> float:
	# Follow the mean of the noisy shader shoreline, with a wider exit
	# contour so small ripples never repeatedly trigger the entry sound.
	bend.x -= (0.17 * sin(4.3 * bend.y - 0.46) + 0.12 * bend.y) * (1.0 - bend.x * bend.x)
	bend.y += 0.12 * sin(4.5 * bend.x + 0.57) * (1.0 - bend.y * bend.y)
	var basin := (bend * (Vector2.ONE * 0.77 + bend.abs() * 0.23)).length()
	if basin > (0.88 if _inside else 0.83):
		return NAN
	for deck in _decks:
		var local: Vector2 = deck.to_local * Vector2(ball.x, ball.z)
		var half: Vector2 = deck.half
		if absf(local.x) > half.x or absf(local.y) > half.y:
			continue
		# A draped ramp shares the bed. Keep spray through the crest on
		# the way out, then require the mean foam line to re-enter.
		if not deck.draped or local.y + half.y > WASH_M + (CREST_M if _inside else 0.0):
			return NAN
	var y := (_ground.call(ball.x, ball.z, 0.0) as Vector3).y + FILM_M
	if y > _bank_level + (0.17 if _inside else -0.05) or ball.y - y > (1.6 if _inside else 1.46):
		return NAN
	return y


func _send() -> void:
	var fresh := _sheets.is_empty() or not is_instance_valid(_sheets[0])
	if fresh:
		_sheets.clear()
		var row := get_node_or_null(_row_path)
		if row == null:
			return
		for sheet: MeshInstance3D in row.find_children("*", "MeshInstance3D", true, false):
			_sheets.append(sheet)
	for sheet in _sheets:
		if fresh or _path != _sent_path:
			sheet.set_instance_shader_parameter(&"wake_path", _path)
		if fresh or _surge != _sent_surge:
			sheet.set_instance_shader_parameter(&"wake_force", _surge)
		if fresh or _ring != _sent_ring:
			sheet.set_instance_shader_parameter(&"splash_ring", _ring)
	_sent_path = _path
	_sent_surge = _surge
	_sent_ring = _ring
