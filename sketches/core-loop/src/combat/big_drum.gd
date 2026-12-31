extends "res://src/combat/crew_machine.gd"
# The drum of a procession, on its cart. Its skin throws back whatever comes at it, always and whichever way it faces:
# to the sky on the road, to the ball when it stands up. Standing, it is struck from behind, and that beat pushes away all
# that is before it. A jump right after the skin has thrown the ball takes the throw along, and every such hit booms
# through its crew. From the side and from behind it is a cart like any other.

const Augments := preload("res://src/movement/augments.gd")
const PowderKeg := preload("res://src/combat/powder_keg.gd")
const SKIN := preload("res://assets/shaders/drum_skin.gdshader")

const HP := 84.0
const WARN := 1.2
const STANDS_S := 2.6
const BEAT_LENGTH := 13.0
const BEAT_WIDTH := 4.4
const BEAT_REACH := 3.2
const BEAT_DAMAGE := 8.0
const BEAT_SHOVE := 15.0
const PACK_DAMAGE := 14.0
const PACK_THROW := 11.0

# The skin: where it is, and what it does.
const AXLE := 1.74
const HALF := 0.74
const SKIN_RADIUS := 1.24
const KEEPS := 0.9
const LEAST_THROW := 13.0
const LEAST_CLOSING := 3.0
# So long the ball is in the skin, and so deep at most. A trampoline takes a third of a second for a person, down a bit
# faster than up, and what it throws leaves when it is flat again. The ball is faster, so this is shorter.
const PRESS_S := 0.13
const DEEPEST := 0.34
# A throw is over before the next one counts.
const AGAIN_S := 0.35
const JUMP_S := 0.45
const LIFT := 0.35
# A ball so near, or there within so many seconds, may meet the skin before a machine far down a crowd has its next turn.
const WAKES_M := 8.0
const WAKES_S := 0.35
const BOOM_RADIUS := 9.0
const BOOM_DAMAGE := 16.0
const BOOM_THROW := 7.0

# Skin to the sky, less than flat: from the ground its edge shows.
const LIES := deg_to_rad(68.0)
# In the warning: up it goes, the mallets go back, and they fall in the last part.
const UP_BY := 0.48
const BACK_FROM := 0.30
const FALLS_AT := 0.90
const DRAWN := deg_to_rad(-34.0)
const HITS := deg_to_rad(29.0)
const RESTS := deg_to_rad(-10.0)
const TIPS_BACK := 1.6
# How the skin swings after a blow. A real one swings 40 times a second, too fast to draw, and is still in a second.
const SKIN_HZ := 8.0
const SKIN_STILLS := 5.0
const STEP := 0.008

var beats := 0
var thrown := 0
var vaults := 0
# 0: skin to the front, LIES: to the sky.
var tipped := LIES
var bulge := 0.0
var _swings := 0.0
var _mallets := RESTS
var _heading := Vector3.FORWARD
var _again := 0.0
var _jump_left := 0.0
var _throw := Vector3.ZERO
# Seconds since the skin caught the ball, below 0: it has none.
var _held_s := -1.0
var _pushed := 0.0
var _along := Vector3.ZERO
# Asked for while the skin still holds the ball: it is taken as the skin lets go.
var _jump_asked := false
var _was_tipped := LIES
var _skin: MeshInstance3D
var _look := ShaderMaterial.new()
var _bone := -1
var _seat := Transform3D.IDENTITY


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 6
	weight = 2.4
	walk_speed = 3.8
	keep_near = 6.0
	keep_far = 11.0
	attack_range = 12.0
	warn_seconds = WARN
	live_seconds = STANDS_S
	rest_seconds = 2.8
	recovery_seconds = 0.8


func _build_tool() -> void:
	super()
	_bone = body.skeleton.find_bone("Drum")
	_seat = body.skeleton.get_bone_global_rest(_bone).affine_inverse() * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, AXLE, -HALF + 0.015))
	_skin = MeshInstance3D.new()
	_skin.mesh = _disc()
	_look.shader = SKIN
	_skin.material_override = _look
	_skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin.top_level = true
	add_child(_skin)


static func _disc() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 5:
		for i in 28:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var at := Vector2.from_angle(TAU * (i + corner.y) / 28.0) * (ring + corner.x) / 5.0
				tool.set_normal(Vector3.BACK)
				tool.set_uv(at)
				tool.add_vertex(Vector3(at.x, at.y, 0.0) * (SKIN_RADIUS - 0.03))
	return tool.commit()


func _commit(to_ball: Vector3) -> Node3D:
	_heading = to_ball.normalized() if to_ball.length() > 0.5 else global_basis.orthonormalized().z
	_facing(_heading)
	_was_tipped = tipped
	var from := global_position + _heading * grown(HALF)
	return _seat_strike(Telegraph.lane(world_root, terrain, Threat.Type.LANE, from, _heading, grown(BEAT_LENGTH), grown(BEAT_WIDTH), BEAT_REACH))


func _go_live() -> void:
	beats += 1
	_look.set_shader_parameter("struck", Vector2.ZERO)
	_kick(0.30)
	body.burst("timber_dust", _middle() + _heading, 12)
	var lane := _mark()
	if lane == null:
		return
	if _player() != null and lane.contains(_real_ball()):
		hit_player.emit(BEAT_DAMAGE, _heading * BEAT_SHOVE + Vector3.UP * 3.0)
	for other in _crew_near(global_position + _heading * grown(BEAT_LENGTH) * 0.5, grown(BEAT_LENGTH)):
		if lane.contains(other.global_position):
			_hit_crew(other, PACK_DAMAGE, _heading + Vector3.UP * 0.3, PACK_THROW)
	# The beat is over. What still stands there is the skin, and that is no danger.
	_clear_telegraph()


func _live(_delta: float) -> bool:
	return true


# The way the skin faces, and its middle.
func _faces() -> Vector3:
	return global_basis.orthonormalized() * Vector3(0.0, sin(tipped), cos(tipped))


func _middle() -> Vector3:
	return global_position + Vector3.UP * (grown(AXLE) - half_height * global_basis.y.length()) + _faces() * grown(HALF)


func _step_counter(delta: float, tick_dt: float) -> void:
	super(delta, tick_dt)
	_again = maxf(0.0, _again - delta)
	_jump_left = maxf(0.0, _jump_left - delta)
	if _player() == null:
		return
	if _held_s >= 0.0:
		_hold_ball(delta)
	elif not _dead and not stunned() and _again <= 0.0:
		_take_ball()


func _needs_active_physics() -> bool:
	if super() or _held_s >= 0.0:
		return true
	var player: Object = _player()
	if player == null:
		return false
	var speed: Vector3 = player.get("state").velocity
	return _real_ball().distance_to(global_position) < WAKES_M + speed.length() * WAKES_S


# The skin meets the ball a step before the barrel would.
func _take_ball() -> void:
	var player: Object = _player()
	var speed: Vector3 = player.get("state").velocity
	var way := _faces()
	var into := -speed.dot(way)
	if into < LEAST_CLOSING:
		return
	var from := _real_ball() - _middle()
	var off := from.dot(way)
	var dt := get_physics_process_delta_time()
	if off < 0.2 or off > Tuning.RADIUS + 0.1 + into * dt * 1.5 or (from - way * off).length() > grown(SKIN_RADIUS) + 0.25:
		return
	if not player.call(&"crowd_control", String(row["mechanic"])):
		return
	thrown += 1
	_along = speed + way * into
	_throw = _along + way * maxf(LEAST_THROW, into * KEEPS)
	_pushed = clampf(into / 24.0, 0.4, 1.0)
	_held_s = 0.0
	_jump_asked = false
	_listen(true)
	# Where on the skin, seen from before it: left and right are the drum's own.
	var spot := (from - way * off) / grown(SKIN_RADIUS)
	var right := global_basis.orthonormalized().x
	_look.set_shader_parameter("struck", Vector2(spot.dot(right), spot.dot(way.cross(right))).limit_length(0.6))
	# The stand takes the same push the other way.
	var _rocks := body.answer("brace")
	_boom(_pushed)


# In, and out again. It leaves when the skin is flat, with all of the throw.
func _hold_ball(delta: float) -> void:
	_held_s += delta
	var player: Object = _player()
	if _held_s < PRESS_S and not _dead:
		var deep := grown(DEEPEST) * _pushed
		bulge = -DEEPEST * _pushed * sin(PI * _held_s / PRESS_S)
		_swings = 0.0
		player.call(&"set_velocity_now", _along - _faces() * deep * PI / PRESS_S * cos(PI * _held_s / PRESS_S))
		return
	_let_go()
	_again = AGAIN_S
	_jump_left = JUMP_S
	_swings = DEEPEST * _pushed * TAU * SKIN_HZ
	if _jump_asked:
		_on_jumped(false)


func _let_go() -> void:
	_held_s = -1.0
	var player: Object = _player()
	player.call(&"set_velocity_now", _throw)


# Every hit of the ball on the skin goes through the crew round it, louder the faster it came.
func _boom(loud: float) -> void:
	var crews: Node = fleet
	var combat: Node = crews.get("combat") if crews != null else null
	var effects: Node = combat.get("effects") if combat != null else null
	if effects != null:
		effects.call(&"ring", global_position, grown(BOOM_RADIUS), PowderKeg.MINE)
	body.burst("timber_dust", _middle(), roundi(14.0 * loud))
	for other in _crew_near(global_position, grown(BOOM_RADIUS)):
		var off := (other.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
		_hit_crew(other, BOOM_DAMAGE * loud, off.normalized() + Vector3.UP * 0.3, BOOM_THROW * loud, true)


func _listen(on: bool) -> void:
	if holds == null or not is_instance_valid(holds) or holds.ctx == null:
		return
	var jumped: Signal = holds.ctx.events.jumped
	if on and not jumped.is_connected(_on_jumped):
		var _joined := jumped.connect(_on_jumped)
	elif not on and jumped.is_connected(_on_jumped):
		jumped.disconnect(_on_jumped)


func _on_jumped(_air: bool) -> void:
	if _dead:
		return
	if _held_s >= 0.0:
		_jump_asked = true
		return
	if _jump_left <= 0.0:
		return
	_jump_left = 0.0
	var player: Object = _player()
	var flat := _throw * Vector3(1.0, 0.0, 1.0)
	var way := (flat.normalized() + Vector3.UP * LIFT).normalized() if flat.length() > 2.0 else Vector3.UP
	var fast := Augments.vault_exit(_throw.length(), _jump_speed(player))
	player.call(&"end_smash")
	player.call(&"set_velocity_now", way * fast)
	vaults += 1
	var hold_book: Object = holds
	var _given: Variant = hold_book.call(&"gift_refund")
	_discover("drum_vault", player.call(&"ball_position"))


func _jump_speed(player: Object) -> float:
	var tuning: Object = player.get("tuning")
	return tuning.call(&"f", "jump_speed")


func _kick(depth: float) -> void:
	bulge = depth
	_swings = 0.0


func _pose() -> void:
	match phase:
		Phase.WARN:
			var at := clampf(_warn_progress(), 0.0, 1.0)
			tipped = lerpf(_was_tipped, 0.0, _heaves(minf(1.0, at / UP_BY)))
			if at < FALLS_AT:
				_mallets = lerpf(RESTS, DRAWN, smoothstep(BACK_FROM, 0.72, at))
			else:
				_mallets = lerpf(DRAWN, HITS, pow((at - FALLS_AT) / (1.0 - FALLS_AT), 2.0))
		Phase.LIVE:
			tipped = 0.0
			_mallets = lerpf(HITS, RESTS, smoothstep(0.03, 0.45, _t))
		_:
			tipped = move_toward(tipped, LIES, passed * TIPS_BACK * clampf((LIES - tipped) * 4.0, 0.25, 1.0))
			_mallets = move_toward(_mallets, RESTS, passed * 1.5)
	var left := passed if _held_s < 0.0 else 0.0
	while left > 0.0:
		var dt := minf(left, STEP)
		left -= dt
		_swings -= (TAU * SKIN_HZ) ** 2 * bulge * dt
		_swings *= exp(-2.0 * SKIN_STILLS * dt)
		bulge += _swings * dt
	body.turn_part("Drum", tipped)
	body.turn_part("MalletL", _mallets)
	body.turn_part("MalletR", _mallets)
	_look.set_shader_parameter("bulge", bulge)
	_look.set_shader_parameter("ready", _jump_left / JUMP_S)
	_skin.visible = body.is_visible_in_tree()
	_skin.global_transform = body.skeleton.global_transform * body.skeleton.get_bone_global_pose(_bone) * _seat


# Heavy to start, then it swings past upright and comes back.
static func _heaves(at: float) -> float:
	if at < 0.7:
		return 1.08 * pow(sin(PI * 0.5 * at / 0.7), 2.0)
	return 1.0 + 0.08 * cos(PI * (at - 0.7) / 0.3 * 0.5) * (1.0 - (at - 0.7) / 0.3)


# A drum that breaks under the ball still gives it back what it brought.
func _die() -> void:
	if _held_s >= 0.0 and _player() != null:
		_let_go()
	_listen(false)
	_skin.visible = false
	super()


func _exit_tree() -> void:
	_listen(false)
	super()


func _reset_tool_for_pool() -> void:
	_listen(false)
	tipped = LIES
	bulge = 0.0
	_swings = 0.0
	_mallets = RESTS
	_again = 0.0
	_jump_left = 0.0
	_held_s = -1.0
