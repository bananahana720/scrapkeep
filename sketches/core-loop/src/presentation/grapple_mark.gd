extends Node3D

# Where the hook will land: a small forged-steel ring with four claws. Claws apart and
# hovering means aim; driven into the wall means it holds; lifting away means let go. It
# keeps its size on screen and shrinks to a thin rim rather than cover the ball.

const Tuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

# Outer radius of the clamped mark, and with the claws apart, in mesh units.
const CLOSED_RADIUS := 2.45
const STROKE := 1.16
const OPEN_RADIUS := CLOSED_RADIUS + STROKE
# Clamped width at a middling distance, then the share of the picture's height it stays in.
const WIDTH_M := 1.1
const SHARE := Vector2(0.017, 0.046)
# The ball's gear reaches past its shell; the mark keeps this much of the ball's circle clear.
const BALL_ROOM := 1.2
const BALL_ROOM_BACK := 1.4
const BITE_TIME := 0.1
const THUD_TIME := 0.18
const LEAVE_TIME := 0.16

var spread := 1.0
var _claws: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _rim: MeshInstance3D
var _bead: MeshInstance3D
var _glow: MeshInstance3D
var _point := Vector3.ZERO
var _facing := Basis.IDENTITY
var _leave := LEAVE_TIME
var _thud := 0.0
var _clock := 0.0
var _thin := false
var _seated := false


func _init() -> void:
	var steel := StandardMaterial3D.new()
	steel.vertex_color_use_as_albedo = true
	steel.metallic = 0.7
	steel.roughness = 0.38
	steel.rim_enabled = true
	steel.rim = 0.45
	_ring = _piece("Ring", _ring_mesh(2.0, 0.34, 14, 6), steel)
	var claw := _claw_pair_mesh()
	_claws = [_piece("Starboard", claw, steel), _piece("Port", claw, steel)]
	_claws[1].rotation.z = PI
	_rim = _piece("Rim", _ring_mesh(2.0, 0.13, 20, 4), steel)
	_rim.visible = false
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Palette.ARC
	lit.emission_enabled = true
	lit.emission = Palette.ARC
	lit.emission_energy_multiplier = FlashGuard.info(1.6)
	var bead := SphereMesh.new()
	bead.radius = 0.36
	bead.height = 0.72
	bead.radial_segments = 8
	bead.rings = 4
	_bead = _piece("Light", bead, lit)
	_glow = _piece("Glow", _glow_mesh(), _glow_material())
	visible = false


# Where the hook would bite, and the wall's outward normal.
func seat(point: Vector3, normal: Vector3) -> void:
	_point = point
	_facing = Basis.looking_at(-normal, Vector3.UP if absf(normal.y) < 0.99 else Vector3.FORWARD)


# `wanted` while there is a mark to show, `holding` once the hook has bitten.
func step(delta: float, wanted: bool, holding: bool, ball: Vector3, still: bool) -> void:
	if wanted:
		_leave = 0.0
	else:
		_leave = LEAVE_TIME if still else minf(LEAVE_TIME, _leave + delta)
	visible = wanted or _leave < LEAVE_TIME
	if not visible:
		spread = 1.0
		_seated = false
		return
	_clock += delta
	if holding and not _seated:
		_thud = 0.0 if still else THUD_TIME
	_seated = holding
	var goal := 0.0 if holding and wanted else 1.0
	spread = goal if still else move_toward(spread, goal, delta / BITE_TIME)
	_thud = maxf(0.0, _thud - delta)
	_pose(ball, still)


func _pose(ball: Vector3, still: bool) -> void:
	var gone := _leave / LEAVE_TIME
	var breath := 0.0 if still or _seated else 0.09 * sin(_clock * 5.0) * spread
	var turn := 0.0 if still else spread * (0.5 + 0.35 * sin(_clock * 1.7))
	var thud := 1.0 + 0.4 * (_thud / THUD_TIME)
	var basis := _facing * Basis(Vector3.BACK, turn)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var size := WIDTH_M / (2.0 * CLOSED_RADIUS)
	var depth := 0.0
	if cam != null:
		depth = maxf(0.1, (_point - cam.global_position).dot(-cam.global_basis.z))
		var picture := 2.0 * depth * tan(deg_to_rad(cam.fov) * 0.5)
		size = clampf(size, SHARE.x * picture / (2.0 * CLOSED_RADIUS), SHARE.y * picture / (2.0 * OPEN_RADIUS))
	global_transform = Transform3D(basis.scaled(Vector3.ONE * size * thud * maxf(0.05, 1.0 - gone)), _point)
	var apart := (spread + breath) * STROKE
	var lift := 0.3 + spread * 0.5 + gone * 2.0
	_ring.position.z = lift
	_rim.position.z = lift
	for index in _claws.size():
		var hand := 1.0 if index == 0 else -1.0
		_claws[index].position = Vector3(hand * apart, 0.0, lift - 0.3)
	_bead.position = Vector3(0.0, 2.0, lift + 0.25)
	_glow.position = _bead.position
	var rect := _screen_rect(cam, size)
	_thin = rect.size != Vector2.ZERO and (_over_ball(cam, ball, rect) or OwnFx.under_warning(rect))
	for part in [_ring, _bead, _glow, _claws[0], _claws[1]]:
		part.visible = not _thin
	_rim.visible = _thin
	var lamp := OwnFx.lamp(FlashGuard.info(0.55), depth) if cam != null else 0.0
	(_glow.material_override as StandardMaterial3D).albedo_color.a = lamp * (1.0 - gone)


func _screen_rect(cam: Camera3D, size: float) -> Rect2:
	if cam == null or cam.is_position_behind(_point):
		return Rect2()
	var at := cam.unproject_position(_point)
	var reach := at.distance_to(cam.unproject_position(_point + cam.global_basis.y * OPEN_RADIUS * size))
	return Rect2(at, Vector2.ZERO).grow(reach)


# Wider on the way out than on the way in, so the mark never flickers on the ball's edge.
func _over_ball(cam: Camera3D, ball: Vector3, mark: Rect2) -> bool:
	if cam.is_position_behind(ball):
		return false
	var at := cam.unproject_position(ball)
	var shell := at.distance_to(cam.unproject_position(ball + cam.global_basis.y * Tuning.RADIUS))
	var room := BALL_ROOM_BACK if _thin else BALL_ROOM
	return at.distance_to(mark.get_center()) < shell * room + mark.size.x * 0.5


func _piece(label: String, shape: Mesh, finish: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = shape
	part.material_override = finish
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


# A hammered ring: flat facets, a little uneven, paler on the worn outer face.
static func _ring_mesh(radius: float, bar: float, around: int, across: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.44, 0.45, 0.47)
	for i in around:
		var from := TAU * i / around
		var to := TAU * (i + 1) / around
		var core := Vector3(cos((from + to) * 0.5), sin((from + to) * 0.5), 0.0) * radius
		for j in across:
			var corners: Array[Vector3] = []
			for pair: Vector2 in [Vector2(from, j), Vector2(to, j), Vector2(to, j + 1), Vector2(from, j + 1)]:
				var round := TAU * pair.y / across
				var thick := bar * (1.0 + 0.16 * sin(pair.x * 5.0))
				var out := radius + thick * cos(round)
				corners.append(Vector3(cos(pair.x) * out, sin(pair.x) * out, thick * sin(round)))
			var wear := 0.5 + 0.5 * sin(i * 2.7 + j * 1.3)
			var color := steel.lerp(Color(0.72, 0.72, 0.7), wear * 0.6)
			if wear < 0.2:
				color = Color(0.3, 0.21, 0.16)
			_face(tool, corners, core, color)
	return tool.commit()


# Two claws on the right-hand side: an arm off the ring that hooks down into the wall.
static func _claw_pair_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Distance out from the centre, height off the wall, half width.
	var path := [Vector3(1.9, 0.45, 0.34), Vector3(2.35, 0.5, 0.3), Vector3(2.45, 0.05, 0.26),
		Vector3(2.15, -0.4, 0.13), Vector3(1.75, -0.6, 0.02)]
	for lean: float in [PI * 0.25, -PI * 0.25]:
		var out := Vector3(cos(lean), sin(lean), 0.0)
		var side := Vector3(-sin(lean), cos(lean), 0.0)
		var last: Array[Vector3] = []
		for index in path.size():
			var step: Vector3 = path[index]
			var middle := out * step.x + Vector3.BACK * step.y
			var next: Array[Vector3] = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				next.append(middle + side * corner.x * step.z + out * corner.y * step.z * 0.6)
			if index > 0:
				var before: Vector3 = path[index - 1]
				var core := (middle + out * before.x + Vector3.BACK * before.y) * 0.5
				for edge in 4:
					var color := Color(0.58, 0.59, 0.6) if edge == 2 else Color(0.34, 0.35, 0.37)
					var quad: Array[Vector3] = [last[edge], next[edge], next[(edge + 1) % 4], last[(edge + 1) % 4]]
					_face(tool, quad, core, color.lerp(Color(0.8, 0.8, 0.78), index / 6.0))
			last = next
	return tool.commit()


# One flat facet facing away from `core`, wound clockwise as seen from outside.
static func _face(tool: SurfaceTool, corners: Array[Vector3], core: Vector3, color: Color) -> void:
	var normal := ((corners[0] + corners[1] + corners[2] + corners[3]) * 0.25 - core).normalized()
	for triangle: Array in [[0, 1, 2], [0, 2, 3]]:
		var a := corners[triangle[0]]
		var b := corners[triangle[1]]
		var c := corners[triangle[2]]
		if (b - a).cross(c - a).dot(normal) > 0.0:
			var swap := b
			b = c
			c = swap
		for vertex: Vector3 in [a, b, c]:
			tool.set_normal(normal)
			tool.set_color(color)
			tool.add_vertex(vertex)


static func _glow_mesh() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	return quad


static func _glow_material() -> StandardMaterial3D:
	var fade := Gradient.new()
	fade.set_color(0, Color(Color.WHITE, 1.0))
	fade.set_color(1, Color(Color.WHITE, 0.0))
	fade.add_point(0.4, Color(Color.WHITE, 0.3))
	var light := GradientTexture2D.new()
	light.gradient = fade
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5, 0.5)
	light.fill_to = Vector2(0.5, 0.0)
	light.width = 32
	light.height = 32
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = light
	material.albedo_color = Color(Palette.ARC, 0.0)
	return material
