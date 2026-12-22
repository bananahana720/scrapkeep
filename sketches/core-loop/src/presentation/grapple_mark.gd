extends Node3D

# Where the hook will land: a small forged-steel ring in two toothed halves. Apart and
# breathing means aim; snapped whole into the wall means it holds; flying apart means let
# go. It keeps its size on screen, and thins rather than cover the ball.

const Tuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

# The ring's radius and bar, then its outer radius closed and with the halves apart.
const RING := 1.7
const BAR := 0.42
const THIN_BAR := 0.2
const STROKE := 1.16
const CLOSED_RADIUS := RING + BAR
const OPEN_RADIUS := CLOSED_RADIUS + STROKE
# Closed width at a middling distance, then the share of the picture's height it stays in.
const WIDTH_M := 0.9
const SHARE := Vector2(0.017, 0.048)
# The ball's gear reaches past its shell; the mark keeps this much of the ball's circle clear.
const BALL_ROOM := 1.2
const BALL_ROOM_BACK := 1.4
const BITE_TIME := 0.1
const THUD_TIME := 0.18
const LEAVE_TIME := 0.16

var spread := 1.0
var thin := false
var _halves: Array[MeshInstance3D] = []
var _full: ArrayMesh
var _fine: ArrayMesh
var _steel: StandardMaterial3D
var _bright: StandardMaterial3D
var _bead: MeshInstance3D
var _glow: MeshInstance3D
var _point := Vector3.ZERO
var _facing := Basis.IDENTITY
var _leave := LEAVE_TIME
var _thud := 0.0
var _clock := 0.0
var _seated := false


func _init() -> void:
	var steel := StandardMaterial3D.new()
	steel.vertex_color_use_as_albedo = true
	steel.metallic = 0.45
	steel.roughness = 0.34
	steel.rim_enabled = true
	steel.rim = 0.6
	_steel = steel
	# The thin form is drawn over whatever is in front of the wall, so it is never lost.
	_bright = steel.duplicate()
	_bright.no_depth_test = true
	_bright.render_priority = 4
	_bright.albedo_color = Color(1.35, 1.35, 1.35)
	_bright.emission_enabled = true
	_bright.emission = Color(0.22, 0.23, 0.24)
	_full = _half_mesh(BAR)
	_fine = _half_mesh(THIN_BAR)
	_halves = [_piece("Starboard", _full, steel), _piece("Port", _full, steel)]
	_halves[1].rotation.z = PI
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Palette.ARC
	lit.emission_enabled = true
	lit.emission = Palette.ARC
	lit.emission_energy_multiplier = FlashGuard.info(1.6)
	lit.render_priority = 5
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


func holding() -> bool:
	return visible and _seated


# `wanted` while there is a mark to show, `holding` once the hook has bitten.
func step(delta: float, wanted: bool, holding: bool, ball: Vector3, still: bool) -> void:
	if wanted:
		_leave = 0.0
	else:
		_leave = LEAVE_TIME if still else minf(LEAVE_TIME, _leave + delta)
	visible = wanted or _leave < LEAVE_TIME
	if not visible:
		spread = 1.0
		thin = false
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
	var breath := 0.0 if still or _seated else 0.1 * sin(_clock * 5.0) * spread
	var sway := 0.0 if still else 0.3 * sin(_clock * 1.9) * spread
	var thud := 1.0 + 0.4 * (_thud / THUD_TIME)
	var basis := _facing * Basis(Vector3.BACK, sway)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var size := WIDTH_M / (2.0 * CLOSED_RADIUS)
	var depth := 0.0
	if cam != null:
		depth = maxf(0.1, (_point - cam.global_position).dot(-cam.global_basis.z))
		var picture := 2.0 * depth * tan(deg_to_rad(cam.fov) * 0.5)
		size = clampf(size, SHARE.x * picture / (2.0 * CLOSED_RADIUS), SHARE.y * picture / (2.0 * OPEN_RADIUS))
	global_transform = Transform3D(basis.scaled(Vector3.ONE * size * thud * maxf(0.05, 1.0 - gone)), _point)
	var rect := _screen_rect(cam, size)
	thin = rect.size != Vector2.ZERO and (_over_ball(cam, ball, rect) or OwnFx.under_warning(rect))
	var apart := (spread + breath + gone * 1.5) * STROKE
	var lift := 0.3 + spread * 0.4 + gone * 2.0
	for index in _halves.size():
		var hand := 1.0 if index == 0 else -1.0
		_halves[index].mesh = _fine if thin else _full
		_halves[index].material_override = _bright if thin else _steel
		_halves[index].position = Vector3(hand * apart, 0.0, lift)
	# The lamp names the exact spot while aiming, and moves to the rim once the hook sits there.
	_bead.position = Vector3(0.0, (1.0 - spread) * RING, lift)
	_bead.scale = Vector3.ONE * (0.6 if thin else 1.0)
	(_bead.material_override as StandardMaterial3D).no_depth_test = thin
	_glow.position = _bead.position
	_glow.visible = not thin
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
	var room := BALL_ROOM_BACK if thin else BALL_ROOM
	return at.distance_to(mark.get_center()) < shell * room + mark.size.x * 0.5


func _piece(label: String, shape: Mesh, finish: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = shape
	part.material_override = finish
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


# The right-hand half of a forged ring, with two teeth that reach in and down into the wall:
# a square bar of one dark steel, a little unevenly hammered, its edges rubbed bright.
static func _half_mesh(bar: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.3, 0.31, 0.34)
	var worn := Color(0.86, 0.87, 0.86)
	# The bar's cross-section: four flats, and between them the four narrow edges.
	var section := PackedVector2Array([
		Vector2(1.0, -0.65), Vector2(1.0, 0.65), Vector2(0.65, 1.0), Vector2(-0.65, 1.0),
		Vector2(-1.0, 0.65), Vector2(-1.0, -0.65), Vector2(-0.65, -1.0), Vector2(0.65, -1.0)])
	var around := 16
	var across := section.size()
	var caps := {}
	for i in around:
		var from := -PI * 0.5 + PI * i / around
		var to := -PI * 0.5 + PI * (i + 1) / around
		var core := Vector3(cos((from + to) * 0.5), sin((from + to) * 0.5), 0.0) * RING
		for j in across:
			var corners: Array[Vector3] = []
			for pair: Vector2 in [Vector2(from, j), Vector2(to, j), Vector2(to, j + 1), Vector2(from, j + 1)]:
				var point := section[int(pair.y) % across]
				var thick := bar * (1.0 + 0.14 * sin(pair.x * 6.0))
				var out := RING + thick * point.x
				corners.append(Vector3(cos(pair.x) * out, sin(pair.x) * out, thick * point.y))
			_face(tool, corners, core, worn if j % 2 == 1 else steel)
			if i == 0:
				caps[[0, j]] = [corners[0], corners[3]]
			if i == around - 1:
				caps[[1, j]] = [corners[1], corners[2]]
	for end in 2:
		var turn := -PI * 0.5 if end == 0 else PI * 0.5
		var hub := Vector3(cos(turn), sin(turn), 0.0) * RING
		var inward := hub + Vector3.RIGHT * 0.5
		for j in across:
			var edge: Array = caps[[end, j]]
			_face(tool, [hub, edge[0], edge[1], hub], inward, steel)
	for lean: float in [PI * 0.25, -PI * 0.25]:
		var out := Vector3(cos(lean), sin(lean), 0.0)
		var side := Vector3(-sin(lean), cos(lean), 0.0)
		var root: Array[Vector3] = []
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			root.append(out * (RING + corner.y * bar) + side * corner.x * bar * 1.4)
		var tip := out * (RING * 0.42) + Vector3.FORWARD * 0.55
		var core := (out * RING + tip) * 0.5
		for index in 4:
			# The point has bitten rock often enough to shine.
			_face(tool, [root[index], root[(index + 1) % 4], tip, tip], core, steel, worn)
	return tool.commit()


# One flat facet facing away from `core`, wound clockwise as seen from outside; its last two
# corners may be a shade of their own.
static func _face(tool: SurfaceTool, corners: Array[Vector3], core: Vector3, color: Color, far := Color.TRANSPARENT) -> void:
	var normal := ((corners[0] + corners[1] + corners[2] + corners[3]) * 0.25 - core).normalized()
	for triangle: Array in [[0, 1, 2], [0, 2, 3]]:
		var order := [triangle[0], triangle[1], triangle[2]]
		if (corners[order[1]] - corners[order[0]]).cross(corners[order[2]] - corners[order[0]]).dot(normal) > 0.0:
			order = [triangle[0], triangle[2], triangle[1]]
		for index: int in order:
			tool.set_normal(normal)
			tool.set_color(far if index >= 2 and far != Color.TRANSPARENT else color)
			tool.add_vertex(corners[index])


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
