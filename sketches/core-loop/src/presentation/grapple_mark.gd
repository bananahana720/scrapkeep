extends Node3D

# Where the hook will land: a cream ring. Only two short brackets of it, wide apart: too far away. Two
# halves with a tooth each, closed to a seam, breathing: in reach. Snapped whole: it holds. Halves
# flying apart: let go. Pieces, teeth and gaps come in twos, never in fours: four of them at right
# angles leave a cross in a white circle.
# Red warnings are drawn above it.
# It keeps its size on screen, and thins rather than cover the ball.

const Tuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")

# The ring's radius and bar, then its outer radius closed and with the halves apart.
const RING := 1.7
const BAR := 0.42
const THIN_BAR := 0.2
const STROKE := 1.16
const CLOSED_RADIUS := RING + BAR
const OPEN_RADIUS := CLOSED_RADIUS + STROKE
# Closed width at a middling distance, then the share of the picture's height it stays in.
const WIDTH_M := 0.9
const SHARE := Vector2(0.026, 0.055)
# The ball's gear reaches past its shell; the mark keeps this much of the ball's circle clear.
const BALL_ROOM := 1.2
const BALL_ROOM_BACK := 1.4
const BITE_TIME := 0.1
const THUD_TIME := 0.18
const LEAVE_TIME := 0.16

# How far apart the two sides stand while nothing is hooked: 1 is where they fly to.
const IN_REACH := 0.2
const TOO_FAR := 0.5
# Half of what a bracket covers of the circle.
const SHORT := 0.5
const BEAD_ENERGY := 1.6

var far := false
var share := SHARE
var width_m := WIDTH_M
var spread := 1.0
var thin := false
var _halves: Array[MeshInstance3D] = []
var _full: ArrayMesh
var _fine: ArrayMesh
var _full_far: ArrayMesh
var _fine_far: ArrayMesh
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
	steel.metallic = 0.0
	steel.roughness = 0.6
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
	_full_far = _half_mesh(BAR, true)
	_fine_far = _half_mesh(THIN_BAR, true)
	_halves = [_piece("Starboard", _full, steel), _piece("Port", _full, steel)]
	_halves[1].rotation.z = PI
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Palette.ARC
	lit.emission_enabled = true
	lit.emission = Palette.ARC
	lit.emission_energy_multiplier = FlashGuard.info(BEAD_ENERGY)
	lit.render_priority = 5
	var bead := SphereMesh.new()
	bead.radius = 0.36
	bead.height = 0.72
	bead.radial_segments = 8
	bead.rings = 4
	_bead = _piece("Light", bead, lit)
	_glow = _piece("Glow", _glow_mesh(), _glow_material())
	visible = false


# Every finish the mark changes between, made ready before the first aim.
func hold_paints() -> void:
	for paint in [_steel, _bright, _glow.material_override, _bead.material_override]:
		PaintKeep.hold(paint)
	PaintKeep.hold(_light_over())


# The lamp's paint while the mark shows through what stands before it.
func _light_over() -> StandardMaterial3D:
	var over := _bead.material_override.duplicate() as StandardMaterial3D
	over.no_depth_test = true
	return over


# Both forms at once, for whoever compiles them before the first aim.
static func warm_view() -> Node3D:
	var mark := new()
	mark._piece("Fine", mark._fine, mark._bright)
	mark._piece("LightOver", mark._bead.mesh, mark._light_over())
	mark.show()
	return mark


# A mark on a machine: larger, seen through whatever it wears, and without the spot lamp.
func on_machine() -> void:
	share = Vector2(0.045, 0.085)
	width_m = 2.4
	_steel = _bright
	_bead.visible = false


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
	var goal := 0.0 if holding and wanted else ((TOO_FAR if far else IN_REACH) if wanted else 1.0)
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
	var size := width_m / (2.0 * CLOSED_RADIUS)
	var depth := 0.0
	if cam != null:
		depth = maxf(0.1, (_point - cam.global_position).dot(-cam.global_basis.z))
		var picture := 2.0 * depth * tan(deg_to_rad(cam.fov) * 0.5)
		size = clampf(size, share.x * picture / (2.0 * CLOSED_RADIUS), share.y * picture / (2.0 * OPEN_RADIUS))
	global_transform = Transform3D(basis.scaled(Vector3.ONE * size * thud * maxf(0.05, 1.0 - gone)), _point)
	var rect := _screen_rect(cam, size)
	thin = rect.size != Vector2.ZERO and (_over_ball(cam, ball, rect) or OwnFx.under_warning(rect))
	var apart := (spread + breath + gone * 1.5) * STROKE
	var lift := 0.3 + spread * 0.4 + gone * 2.0
	for index in _halves.size():
		var hand := 1.0 if index == 0 else -1.0
		if far and not _seated:
			_halves[index].mesh = _fine_far if thin else _full_far
		else:
			_halves[index].mesh = _fine if thin else _full
		_halves[index].material_override = _bright if thin else _steel
		_halves[index].position = Vector3(hand * apart, 0.0, lift)
	# The lamp names the exact spot while aiming, and moves to the rim once the hook sits there.
	_bead.position = Vector3(0.0, (1.0 - spread) * RING, lift)
	_bead.scale = Vector3.ONE * (0.6 if thin else 1.0)
	(_bead.material_override as StandardMaterial3D).no_depth_test = thin
	(_bead.material_override as StandardMaterial3D).emission_energy_multiplier = FlashGuard.info(BEAD_ENERGY)
	_glow.position = _bead.position
	_glow.visible = not thin and _bead.visible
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


# The right-hand half of a hammered ring, with a tooth that reaches in and down into the
# wall: flat facets, a little uneven, paler where the face is worn. Broken, it is a short
# bracket of that half and has no tooth: nothing there can bite.
static func _half_mesh(bar: float, broken := false) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := Palette.LEDGER_CREAM.darkened(0.12)
	if broken:
		_bow(tool, bar, -SHORT, SHORT, 4, paint)
		return tool.commit()
	_bow(tool, bar, -PI * 0.5, PI * 0.5, 8, paint)
	var root: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		root.append(Vector3(RING + corner.y * bar, corner.x * bar * 1.4, 0.0))
	var tip := Vector3(RING * 0.42, 0.0, -0.55)
	var core := (Vector3.RIGHT * RING + tip) * 0.5
	for index in 4:
		var shade := Color(0.78, 0.78, 0.76) if index % 2 == 0 else Color(0.4, 0.41, 0.44)
		_face(tool, [root[index], root[(index + 1) % 4], tip, tip], core, shade)
	return tool.commit()


# A bent bar from one angle to another, closed at both ends.
static func _bow(tool: SurfaceTool, bar: float, first: float, last: float, around: int, paint: Color) -> void:
	var across := 6
	var caps := {}
	for i in around:
		var from := lerpf(first, last, float(i) / around)
		var to := lerpf(first, last, float(i + 1) / around)
		var core := Vector3(cos((from + to) * 0.5), sin((from + to) * 0.5), 0.0) * RING
		for j in across:
			var corners: Array[Vector3] = []
			for pair: Vector2 in [Vector2(from, j), Vector2(to, j), Vector2(to, j + 1), Vector2(from, j + 1)]:
				var round := TAU * pair.y / across
				var thick := bar * (1.0 + 0.14 * sin(pair.x * 6.0))
				var out := RING + thick * cos(round)
				corners.append(Vector3(cos(pair.x) * out, sin(pair.x) * out, thick * sin(round)))
			var wear := 0.5 + 0.5 * sin(i * 2.7 + j * 1.3)
			var color := paint.lerp(Palette.LEDGER_CREAM, wear)
			if wear < 0.04:
				color = Color(0.34, 0.24, 0.18)
			_face(tool, corners, core, color)
			if i == 0:
				caps[[0, j]] = [corners[0], corners[3]]
			if i == around - 1:
				caps[[1, j]] = [corners[1], corners[2]]
	for end in 2:
		var turn := first if end == 0 else last
		var hub := Vector3(cos(turn), sin(turn), 0.0) * RING
		var inward := hub + Vector3(-sin(turn), cos(turn), 0.0) * (0.5 if end == 0 else -0.5)
		for j in across:
			var edge: Array = caps[[end, j]]
			_face(tool, [hub, edge[0], edge[1], hub], inward, Color(0.3, 0.31, 0.33))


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
