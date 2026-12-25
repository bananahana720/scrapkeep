extends Node3D

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const STEPS := 6
const PATHS := 3
# The links of the one arm: its steps and two barbs. As many glowing hulls follow after the links of the paths.
const ARM := STEPS + 2
# The arm that shows the way reaches this far from the ball: far from its goal, and close to it.
const POINTS_M := 12.0
const POINTS_NEAR_M := 16.0
# It rises from the top of the ball to this height over the ball's middle: straight ahead the ball would hide it.
const POINTS_FROM_Y := 0.95
const POINTS_TO_Y := 2.3
# A bright thread in a wide glow the ball can be seen through.
const POINTS_WIDE_M := 0.17
const POINTS_GLOW := 3.2
const GLOW := Color(0.16, 0.55, 0.7)
# Towards the eye it stays short, thin and low: raised it would lie across the ball.
const BACK_M := 4.5
const BACK_FROM_Y := -0.1
const BACK_TO_Y := -0.75
const BACK_WIDE := 0.55
const FAR_M := 70.0
const NEAR_M := 15.0
const BARB_M := 2.6
# While the ball is shown the way out of a blow the arm does not point: one arrow asks for a direction. It goes at once,
# comes back when no way out was shown for this long, and then takes this long to its full reach.
const YIELDS_S := 0.6
const GROWS_S := 0.25
const JUMPS_PER_S := 14.0
# A lost bolt: the arm breaks off where the ball was, its pieces fly on and fall.
const TEAR_S := 0.55
const TEAR_OUT := 11.0
const TEAR_UP := 7.0
const TEAR_FALL := 26.0
const TEAR_SPIN := 9.0
const TEAR_LIGHT := 14.0
const TEAR_LIGHT_M := 16.0
const LIGHT_M := 3.2
# Closer to the lens than FULL_M a piece gets thinner, at GONE_M it is gone: flat and bright, one would fill the picture.
const LENS_FULL_M := 8.0
const LENS_GONE_M := 2.0
# Off, a piece is as thick before the lens as far from it. Tests only.
static var minds_lens := true
# Off, the arm points on while a way out is shown. Tests only.
var listens := true
var _links: Array[MeshInstance3D] = []
var _pool: OmniLight3D
var _carrier := Node3D.new()
var _uplight: OmniLight3D
var _ctx
var _burnt := 0
var _torn := 0.0
var _yields := 0.0
var _grown := 1.0
var _broke: Array[Transform3D] = []


static func reset_for_tests() -> void:
	minds_lens = true


func setup(ctx, lamp: OmniLight3D, uplight: OmniLight3D) -> void:
	_ctx = ctx
	_pool = lamp
	add_child(_carrier)
	_uplight = uplight
	_uplight.light_color = Color("75e6ff")
	_uplight.light_energy = 7.0
	_uplight.omni_range = 23.0
	_uplight.omni_attenuation = 0.55
	_uplight.visible = false
	add_child(_uplight)
	# Keep the same unshaded material and mesh on every link from stage load.
	var mesh := BoxMesh.new()
	mesh.material = Palette.unshaded(Color("9af7ff"))
	for i in PATHS * STEPS:
		var link := MeshInstance3D.new()
		link.mesh = mesh
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_carrier.add_child(link)
		_links.append(link)
	var glow: StandardMaterial3D = mesh.material.duplicate()
	glow.albedo_color = GLOW
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for i in ARM:
		var halo := MeshInstance3D.new()
		halo.mesh = mesh
		halo.material_override = glow
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_carrier.add_child(halo)
		_links.append(halo)
	_pool.light_color = Color("55dfff")
	_pool.omni_range = LIGHT_M
	_pool.omni_attenuation = 0.65
	_pool.shadow_enabled = false
	_carrier.add_child(_pool)
	_carrier.visible = false


func _process(delta: float) -> void:
	var field = _ctx.root.world.strike_field() if _ctx.flow.in_stage() else null
	var left: float = field.carry.seconds_left() if field != null else 0.0
	var hand = _ctx.flow.warden if field != null and field.relay != null and field.relay.active else null
	_uplight.visible = is_instance_valid(hand)
	if _uplight.visible:
		_uplight.global_position = hand.global_position - Vector3.UP * 4.5
	var burnt: int = field.carry.burnt_out if field != null else 0
	if burnt > _burnt and _carrier.visible:
		_torn = TEAR_S
		_broke.assign(_links.map(func(link): return link.transform))
	_burnt = burnt
	if left > 0.0:
		_torn = 0.0
	_carrier.visible = left > 0.0 or _torn > 0.0
	if _torn > 0.0:
		_torn -= delta
		_tear(1.0 - maxf(_torn, 0.0) / TEAR_S)
		_thin_at_lens()
	if left <= 0.0:
		return
	_pool.omni_range = LIGHT_M
	var ball: Vector3 = _ctx.player.shown_position()
	_carrier.global_position = ball
	var hot := 1.0 - smoothstep(0.0, 2.0, left)
	_pool.position.y = -0.4
	_pool.light_energy = FlashGuard.spike(1.2, 2.8 + hot)
	var phase := 0.0 if MotionPrefs.reduced_motion else -left * 2.4
	_yields = YIELDS_S if listens and _ctx.root.hud.shows_way_out() else maxf(0.0, _yields - delta)
	_grown = 0.0 if _yields > 0.0 else minf(1.0, _grown + delta / GROWS_S)
	var goal: Vector3 = _ctx.root.world.strike_target()
	if goal.is_finite() and _grown > 0.0:
		_point_to(goal, ball, left, hot)
		_thin_at_lens()
		return
	for i in ARM:
		_links[PATHS * STEPS + i].visible = false
	for i in PATHS:
		var arm := Vector3.RIGHT.rotated(Vector3.UP, phase + TAU * i / PATHS)
		_arc(i * STEPS, STEPS, arm, 1.15, 2.35 + hot * 0.7, ball, 0.19, 0.05 + hot * 0.04, phase)
	_thin_at_lens()


# Thinned and not made see-through: that would draw it in grains or change its paint.
func _thin_at_lens() -> void:
	var eye := get_viewport().get_camera_3d()
	if eye == null or not minds_lens:
		return
	var lens := _carrier.global_transform.affine_inverse() * eye.global_position
	for link in _links:
		if not link.visible:
			continue
		var half := link.basis.z * 0.5
		var near := Geometry3D.get_closest_point_to_segment(lens, link.position - half, link.position + half)
		var share := smoothstep(LENS_GONE_M, LENS_FULL_M, near.distance_to(lens))
		link.visible = share > 0.0
		if share > 0.0 and share < 1.0:
			link.basis = link.basis.scaled_local(Vector3(share, share, 1.0))


# One flash that only fades, held down by the flash guard, and the pieces of the arm on their way.
func _tear(share: float) -> void:
	var age := share * TEAR_S
	_pool.omni_range = TEAR_LIGHT_M
	_pool.light_energy = FlashGuard.spike(1.2, TEAR_LIGHT) * pow(1.0 - share, 2.0)
	for i in _links.size():
		var stood := _broke[i]
		var out := Vector3(stood.origin.x, 0.0, stood.origin.z).normalized()
		var turn := Basis(Vector3.UP.rotated(Vector3.RIGHT, i * 1.7), age * TEAR_SPIN) if not MotionPrefs.reduced_motion else Basis.IDENTITY
		var at := stood.origin + out * TEAR_OUT * age + Vector3.UP * (TEAR_UP * age - TEAR_FALL * 0.5 * age * age)
		_links[i].transform = Transform3D((turn * stood.basis) * Basis.from_scale(Vector3.ONE * maxf(1.0 - share, 0.01)), at)


# With a goal there is one thick arm and no other: it reaches for the place the bolt belongs to, ends in an arrow
# head and jumps longer and wilder the nearer the place is.
func _point_to(goal: Vector3, ball: Vector3, left: float, hot: float) -> void:
	var way := Vector3(goal.x - ball.x, 0.0, goal.z - ball.z)
	var near := 1.0 - smoothstep(NEAR_M, FAR_M, way.length())
	var arm := way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	var eye := get_viewport().get_camera_3d()
	var sight := -eye.global_basis.z if eye != null else arm
	var ahead := smoothstep(-0.3, 0.8, arm.dot(Vector3(sight.x, 0.0, sight.z).normalized()))
	var reach := lerpf(BACK_M, lerpf(POINTS_M, POINTS_NEAR_M, near), ahead) * lerpf(0.4, 1.0, _grown)
	var flip := -1.0 if not MotionPrefs.reduced_motion and int(left * lerpf(JUMPS_PER_S * 0.5, JUMPS_PER_S, near)) % 2 else 1.0
	var width := (POINTS_WIDE_M + hot * 0.04) * lerpf(BACK_WIDE, 1.0, ahead)
	var tip := _bolt(0, STEPS, arm * lerpf(1.15, 0.7, ahead) + Vector3.UP * lerpf(BACK_FROM_Y, POINTS_FROM_Y, ahead),
			arm * reach + Vector3.UP * lerpf(BACK_TO_Y, POINTS_TO_Y, ahead), arm, flip * lerpf(0.25, 0.5, near) * lerpf(BACK_WIDE, 1.0, ahead), width, 0.0)
	for side in 2:
		var barb := -arm.rotated(Vector3.UP, 0.62 if side == 0 else -0.62) * BARB_M * lerpf(BACK_WIDE, 1.0, ahead) * _grown
		_lay(STEPS + side, tip, tip + barb, width, arm)
	for i in ARM:
		var hull := _links[PATHS * STEPS + i]
		hull.visible = true
		hull.transform = _links[i].transform.scaled_local(Vector3(POINTS_GLOW, POINTS_GLOW, 1.0))
	for i in range(ARM, PATHS * STEPS):
		_links[i].visible = false


# A jagged arc from the ball outwards, bent down onto the ground. Returns its tip.
func _arc(first: int, steps: int, arm: Vector3, from_m: float, to_m: float, ball: Vector3, jag: float, width: float, phase: float) -> Vector3:
	var start := arm * from_m + Vector3.UP * 0.25
	var end := arm * to_m
	var floor_y: float = _ctx.terrain.height(ball.x + end.x, ball.z + end.z)
	end.y = clampf(floor_y - ball.y + 0.1, -2.3, 0.4)
	return _bolt(first, steps, start, end, arm, jag, width, phase)


func _bolt(first: int, steps: int, start: Vector3, end: Vector3, arm: Vector3, jag: float, width: float, phase: float) -> Vector3:
	var last := start
	for j in steps:
		var point := start.lerp(end, float(j + 1) / steps)
		if j < steps - 1:
			point += arm.cross(Vector3.UP) * (jag if j % 2 else -jag)
			point.y += 0.15 * sin(phase * 2 + j * 4.0)
		_lay(first + j, last, point, width, arm)
		last = point
	return end


func _lay(link: int, from: Vector3, to: Vector3, width: float, arm: Vector3) -> void:
	var segment := to - from
	var axes := Basis.looking_at(segment, arm.cross(Vector3.UP) if absf(segment.normalized().dot(arm.cross(Vector3.UP))) < 0.9 else Vector3.UP)
	_links[link].visible = true
	_links[link].transform = Transform3D(axes.scaled_local(Vector3(width, width, segment.length() + width)), (from + to) * 0.5)
