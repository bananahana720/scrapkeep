extends Node3D

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const STEPS := 6
const PATHS := 3
# The arm that shows the way reaches this far past the ball.
const POINTS_M := 6.5
var _links: Array[MeshInstance3D] = []
var _pool: OmniLight3D
var _carrier := Node3D.new()
var _uplight: OmniLight3D
var _ctx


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
	_pool.light_color = Color("55dfff")
	_pool.omni_range = 3.2
	_pool.omni_attenuation = 0.65
	_pool.shadow_enabled = false
	_carrier.add_child(_pool)
	_carrier.visible = false


func _process(_delta: float) -> void:
	var field = _ctx.root.world.strike_field() if _ctx.flow.in_stage() else null
	var left: float = field.carry.seconds_left() if field != null else 0.0
	var hand = _ctx.flow.warden if field != null and field.relay != null and field.relay.active else null
	_uplight.visible = is_instance_valid(hand)
	if _uplight.visible:
		_uplight.global_position = hand.global_position - Vector3.UP * 4.5
	_carrier.visible = left > 0.0
	if not _carrier.visible:
		return
	var ball: Vector3 = _ctx.player.shown_position()
	_carrier.global_position = ball
	var hot := 1.0 - smoothstep(0.0, 2.0, left)
	_pool.position.y = -0.4
	_pool.light_energy = FlashGuard.spike(1.2, 2.8 + hot)
	var phase := 0.0 if MotionPrefs.reduced_motion else -left * 2.4
	# One arm leans to where the bolt belongs, so the way shows on the ball itself with its goal out of view.
	var goal: Vector3 = _ctx.root.world.strike_target()
	var lean := Vector3(goal.x - ball.x, 0.0, goal.z - ball.z).normalized() if goal.is_finite() else Vector3.ZERO
	for i in PATHS:
		var points := i == 0 and lean != Vector3.ZERO
		var arm := lean if points else Vector3.RIGHT.rotated(Vector3.UP, phase + TAU * i / PATHS)
		var start := arm * 1.15 + Vector3.UP * 0.25
		var end := arm * (POINTS_M if points else 2.35 + hot * 0.7)
		var floor_y: float = _ctx.terrain.height(ball.x + end.x, ball.z + end.z)
		end.y = clampf(floor_y - ball.y + 0.1, -2.3, 0.4)
		var last := start
		for j in STEPS:
			var t := float(j + 1) / STEPS
			var point := start.lerp(end, t)
			if j < STEPS - 1:
				point += arm.cross(Vector3.UP) * (0.19 if j % 2 else -0.19)
				point.y += 0.15 * sin(phase * 2 + j * 4.0)
			var segment := point - last
			var width := (0.11 if points else 0.05) + hot * 0.04
			var axes := Basis.looking_at(segment, arm.cross(Vector3.UP))
			_links[i * STEPS + j].transform = Transform3D(axes.scaled_local(Vector3(width, width, segment.length() + width)), (last + point) * 0.5)
			last = point
