extends "res://src/combat/crew_machine.gd"
# A smith's double bellows on a cart. Its lower lung drops and is pushed shut, and every push lifts the upper lung by a
# step, so you see from far off how full it is. The last push fills it: then the upper board falls by its own weight and
# drives the fire out of the basket at its nose, in a fan. Whoever comes down on the full board drives all of it out at
# once, over its crew: that fire is the ball's own and does not burn it.

const SlagTongue := preload("res://src/combat/slag_tongue.gd")
const FIRE := preload("res://assets/shaders/bellows_blast.gdshader")

const HP := 78.0
const WARN := 1.7
const BLOWS_S := 1.0
const RADIUS := 12.0
const HALF_DEG := 17.0
const REACH := 3.0
# From its middle to the fire basket.
const NOSE := 2.2
const BASKET := Vector3(0.0, 1.12, -2.16)
const RUNS_MPS := 24.0
const LEAD := 0.7
const LEAD_MOST := 6.0
const BURN := 14.0
const SHOVE := 4.0
const PACK_BURN := 22.0
const PACK_THROW := 5.0
const SQUEEZED := 2.0
const SQUEEZE_S := 0.45
const SQUEEZE_STUN := 3.0
# Less air than this is not worth a smash.
const FULL_ENOUGH := 0.55

# A stroke of the real ones: the board drops in 0.7 s and is pushed up in 1.6 s, slower and slower.
const STROKE_S := 2.3
const DROPS := 0.3
# The last stroke stands full for the rest of the warning.
const PUSHED := 0.86
const STEP := 0.26
const IDLE_MOST := 0.6
const SINKS := 0.05
# How far each band of a lung turns when it is open, and the lever's way.
const UP := deg_to_rad(8.5)
const DOWN := deg_to_rad(5.5)
const TILT := deg_to_rad(17.0)
const LUNGS := {"Upper": ["UpperFold1", "UpperFold2", "UpperBoard"], "Lower": ["LowerFold1", "LowerFold2", "LowerBoard"]}

var blasts := 0
var squeezed := 0
# How full the upper lung is and how far the lower one hangs open, 0 to 1.
var air := 0.35
var low := 0.0
var _heading := Vector3.FORWARD
var _nose := Vector3.ZERO
var _stroke := 0.0
var _air_was := 0.0
var _low_was := 0.0
var _struck: Dictionary[int, bool] = {}
var _coals_look := ShaderMaterial.new()
var _fire_look := ShaderMaterial.new()
var _fire: MeshInstance3D
var _coals: MeshInstance3D
# The coals lie in the basket, however the cart tips.
var _cart := -1
var _basket := Transform3D.IDENTITY
# Seconds since the fire came out, below 0: there is none. The ball's own fire goes on while the machine is stunned.
var _fire_s := -1.0
var _mine := false


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 6
	weight = 2.4
	walk_speed = 3.6
	keep_near = 7.0
	keep_far = 11.0
	attack_range = 12.5
	warn_seconds = WARN
	live_seconds = BLOWS_S
	rest_seconds = 3.6
	recovery_seconds = 1.8
	interruptible = false


func _build_tool() -> void:
	super()
	_coals = MeshInstance3D.new()
	_coals.mesh = _heap()
	_coals_look.shader = SlagTongue.SHADER
	_coals_look.set_shader_parameter("flow", 0.05)
	_coals.material_override = _coals_look
	_coals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coals.top_level = true
	add_child(_coals)
	_cart = body.skeleton.find_bone("BellowsCart")
	_basket = body.skeleton.get_bone_global_rest(_cart).affine_inverse() * Transform3D(Basis.IDENTITY, BASKET)
	_fire = MeshInstance3D.new()
	_fire.mesh = _fan()
	_fire_look.shader = FIRE
	_fire.material_override = _fire_look
	_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire.top_level = true
	_fire.visible = false
	add_child(_fire)


# Coals, heaped over the rim of the basket so that they show from the ground.
static func _heap() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 2:
		for i in 14:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var out := (ring + corner.x) / 2.0
				var at := Vector2.from_angle(TAU * (i + corner.y) / 14.0) * out
				tool.set_normal(Vector3.UP)
				tool.set_uv(at * 0.7)
				tool.add_vertex(Vector3(at.x * 0.47, 0.24 * (1.0 - out * out), at.y * 0.47))
	return tool.commit()


# A low vault over the fan, one metre of it for each row. It comes down from the basket to the ground.
static func _fan() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := int(RADIUS)
	for i in rows:
		for k in 8:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var out := float(i + corner.x)
				var across := (k + corner.y) / 4.0 - 1.0
				var turned := deg_to_rad(HALF_DEG) * across
				var high := (0.35 + 1.5 * sqrt(out / RADIUS)) * sqrt(maxf(0.0, 1.0 - across * across))
				tool.set_normal(Vector3.UP)
				tool.set_uv(Vector2(across, out))
				var lifted := 1.0 - smoothstep(0.0, 4.0, out)
				tool.add_vertex(Vector3(sin(turned) * out, high + lifted, cos(turned) * out))
	return tool.commit()


func _commit(_to_ball: Vector3) -> Node3D:
	_heading = _aim(LEAD, LEAD_MOST)
	_facing(_heading)
	_nose = global_position + _heading * grown(NOSE)
	_air_was = air
	_low_was = low
	return _seat_strike(Telegraph.wedge(world_root, terrain, Threat.Type.LANE, _nose, _heading, grown(RADIUS), HALF_DEG, REACH))


func _go_live() -> void:
	blasts += 1
	_struck.clear()
	_light(false)


func _light(by_ball: bool) -> void:
	_mine = by_ball
	_fire_s = 0.0
	body.burst("cache_ember", _nose + Vector3.UP * 1.1, 14)


# So far the fire has run.
func front() -> float:
	return minf(grown(RADIUS), _fire_s * RUNS_MPS)


func _live(_delta: float) -> bool:
	var fan := _mark()
	if fan == null:
		return false
	var ball := _real_ball()
	if _player() != null and not _struck.has(0) and _burns(fan, ball):
		_struck[0] = true
		hit_player.emit(BURN, _heading * SHOVE + Vector3.UP * 2.0)
	_burn_crew(fan, 1.0, false)
	return true


func _burns(fan: Mark, at: Vector3) -> bool:
	return fan.contains(at) and ((at - _nose) * Vector3(1.0, 0.0, 1.0)).length() <= front()


func _burn_crew(fan: Mark, times: float, by_ball: bool) -> void:
	for other in _crew_near(_nose + _heading * grown(RADIUS) * 0.5, grown(RADIUS)):
		var id := other.get_instance_id()
		if _struck.has(id) or not fan.contains(other.global_position) or not (by_ball or _burns(fan, other.global_position)):
			continue
		_struck[id] = true
		_hit_crew(other, PACK_BURN * times, _heading + Vector3.UP * 0.3, PACK_THROW * times, by_ball)
		_found("lung_burst", other.global_position)


func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	note_player_bait(kind_hit)
	if kind_hit == "slam" and phase in [Phase.WARN, Phase.LIVE] and air >= FULL_ENOUGH:
		_squeeze()


# All its air at once. The mark is still there and says who stands in the way.
func _squeeze() -> void:
	squeezed += 1
	broken_by = "squeezed"
	_struck.clear()
	_light(true)
	var fan := _mark()
	if fan != null:
		_burn_crew(fan, SQUEEZED, true)
	body.burst("timber_dust", global_position + Vector3.UP * 2.0, 16)
	_found("lung_burst", global_position)
	_stagger()
	stun_left = maxf(stun_left, SQUEEZE_STUN)
	_rest = maxf(_rest, SQUEEZE_STUN)


# 0 to 1 and back in one stroke: down by its weight, then up against the air, slower and slower.
static func _hangs(at: float) -> float:
	if at < DROPS:
		return 0.5 - 0.5 * cos(PI * at / DROPS)
	return pow(1.0 - (at - DROPS) / (1.0 - DROPS), 1.6)


func _pose() -> void:
	match phase:
		Phase.WARN:
			var at := minf(1.0, _warn_progress() / PUSHED)
			low = maxf(_hangs(at), _low_was * (1.0 - at)) if at < DROPS else _hangs(at)
			air = lerpf(_air_was, 1.0, 1.0 - _hangs(at)) if at >= DROPS else _air_was
			_stroke = 0.0
		Phase.LIVE:
			air = 1.0 - pow(clampf(_t / live_seconds, 0.0, 1.0), 1.3)
		_:
			_breathes()
	_turn_lungs()
	_show_fire()


func _breathes() -> void:
	if stunned():
		low = move_toward(low, 1.0, passed / 0.7)
		air = move_toward(air, 0.0, passed / 0.16)
		_stroke = DROPS
		return
	if recovering():
		low = move_toward(low, 0.0, passed)
		air = move_toward(air, 0.0, passed * 2.0)
		_stroke = 0.0
		return
	var before := low
	_stroke = fposmod(_stroke + passed / STROKE_S, 1.0)
	low = _hangs(_stroke)
	air = maxf(0.0, air - SINKS * passed)
	if _stroke >= DROPS and before > low:
		air = maxf(air, minf(IDLE_MOST, air + STEP * (before - low)))


func _turn_lungs() -> void:
	_open("Upper", air, -UP)
	_open("Lower", low, DOWN)
	var swing := asin((1.0 - 2.0 * low) * sin(TILT))
	body.turn_part("Lever", TILT - swing)
	body.turn_part("Link", swing - TILT)


# The fold next to the board that moves opens first and shuts last.
func _open(lung: String, share: float, tall: float) -> void:
	var turned := 0.0
	for i in 3:
		turned += share + share * (1.0 - share) * (i - 1)
		var part: String = LUNGS[lung][i]
		body.turn_part(part, turned * tall)


func _show_fire() -> void:
	var blown := 1.0 if phase == Phase.LIVE or _fire_s >= 0.0 else maxf(_warn_progress(), 0.0) if phase == Phase.WARN else 0.25 * sin(PI * _stroke)
	_coals_look.set_shader_parameter("heat", 0.5 + 0.5 * blown)
	_coals.global_transform = body.skeleton.global_transform * body.skeleton.get_bone_global_pose(_cart) * _basket
	if _fire_s < 0.0:
		return
	_fire_s += passed
	var lasts := SQUEEZE_S if _mine else live_seconds
	if _fire_s >= lasts or (not _mine and phase != Phase.LIVE):
		_put_out()
		return
	_fire.visible = true
	_fire.global_transform = Transform3D(Basis(Vector3.UP, atan2(_heading.x, _heading.z)).scaled(Vector3.ONE * grown(1.0)), Vector3(_nose.x, Telegraph.ground_under(terrain, _nose), _nose.z))
	var scaled := grown(1.0)
	_fire_look.set_shader_parameter("front", front() / scaled)
	_fire_look.set_shader_parameter("tail", maxf(0.0, _fire_s - lasts * 0.7) * RUNS_MPS / scaled)
	_fire_look.set_shader_parameter("strength", 1.0 - 0.5 * _fire_s / lasts)
	_fire_look.set_shader_parameter("mine", float(_mine))


func _put_out() -> void:
	_fire_s = -1.0
	_fire.visible = false


func drop_everything() -> void:
	super()
	_put_out()


func _die() -> void:
	_put_out()
	super()


func _reset_tool_for_pool() -> void:
	air = 0.35
	low = 0.0
	_stroke = 0.0
	_struck.clear()
	_put_out()
