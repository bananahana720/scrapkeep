extends Node3D

# What a slow ball is told about the hits coming at it, beyond the ring: the
# attackers' headlights on the rock the camera faces, an engine climbing from
# where each one is, and the way out drawn as a bright path.

const LandingBook := preload("res://src/combat/landing_book.gd")
const Palette := preload("res://src/core/palette.gd")

const ENGINE_CUT_S := 0.2
# A screen edge each way, so a light on the rim does not flicker.
const LOST_INSET := 0.04
const FOUND_INSET := 0.14
const LIGHT_PAIRS := 4
const LIGHT_ROW := 0.34
const LIGHT_SPREAD := 0.34
const LIGHT_APART := 0.55
const LIGHT_SMALL := 0.5
const LIGHT_BIG := 1.5
const LIGHT_DEPTH := 1.6
const LIGHT_REACH := 60.0
const LIGHT_COLOR := Color("ffd9a0")
const LIGHT_TEXELS := 64
const PATH_SECONDS := 1.1
const PATH_STEP_S := 0.05
const PATH_GROUND_M := 11.0
const PATH_SPACING := 0.95
const PATH_HALF := 0.42
const PATH_LONG := 0.55
const PATH_RUN_M_PER_S := 3.0
const WORLD_MASK := 1

var game
# The verb whose key prompt should stand out: the way out while hits close.
var urgent := ""
# Spots on the rock now, for checks: attacker id to how sharp (0 to 1).
var lights := {}
var _pairs: Array = []
var _offscreen := {}
var _engines := {}
var _armed := false
var _path: MeshInstance3D
var _path_mesh: ImmediateMesh
var _run := 0.0
var _soft: Array = []
var _sharp: Array = []


func setup(game_ref) -> void:
	game = game_ref
	name = "StopWarning"
	_soft = [_spot(0.0, false), _spot(0.0, true)]
	_sharp = [_spot(0.82, false), _spot(0.82, true)]
	for i in LIGHT_PAIRS:
		var pair: Array = []
		for side in 2:
			var soft := _decal(_soft)
			var sharp := _decal(_sharp)
			pair.append([soft, sharp])
		_pairs.append(pair)
	_path_mesh = ImmediateMesh.new()
	_path = MeshInstance3D.new()
	_path.name = "WayOut"
	_path.mesh = _path_mesh
	_path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.no_depth_test = true
	paint.render_priority = 8
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_path.material_override = paint
	add_child(_path)


# A round spot of light: a soft glow at hardness 0, a hard disc near 1.
# A decal's glow ignores alpha, so the glow texture draws the round shape in its colour.
static func _spot(hardness: float, glow: bool) -> Texture2D:
	var image := Image.create(LIGHT_TEXELS, LIGHT_TEXELS, false, Image.FORMAT_RGBA8)
	for y in LIGHT_TEXELS:
		for x in LIGHT_TEXELS:
			var r := Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * LIGHT_TEXELS * 0.5) / (LIGHT_TEXELS * 0.5)
			var alpha := 1.0 - smoothstep(hardness, 1.0, r)
			image.set_pixel(x, y, Color(alpha, alpha, alpha) if glow else Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)


func _decal(textures: Array) -> Decal:
	var decal := Decal.new()
	decal.texture_albedo = textures[0]
	decal.texture_emission = textures[1]
	decal.modulate = LIGHT_COLOR
	decal.upper_fade = 0.1
	decal.lower_fade = 0.1
	decal.visible = false
	add_child(decal)
	return decal


func _process(delta: float) -> void:
	_run = fmod(_run + delta * PATH_RUN_M_PER_S, PATH_SPACING)
	var live: bool = game != null and game.flow.in_play() and LandingBook.slow()
	var hits: Array = LandingBook.incoming().filter(func(h: Dictionary) -> bool: return h.left <= h.warn) if live else []
	if not live:
		_armed = false
	elif not hits.is_empty():
		_armed = true
	_sound(hits)
	_shine(hits)
	_point_out()


func _exit_tree() -> void:
	_sound([])


# One engine per booked hit, climbing from the attacker and cut just before it
# lands, so the silence is the last beat.
func _sound(hits: Array) -> void:
	var audio = game.audio() if game != null else null
	var wanted := {}
	for hit in hits:
		if hit.left > ENGINE_CUT_S:
			wanted[hit.id] = hit
	for id in _engines.keys():
		if not wanted.has(id):
			if audio != null:
				audio.rev_stop(id)
			_engines.erase(id)
	for id in wanted:
		if not _engines.has(id) and audio != null:
			_engines[id] = true
			audio.rev_start(id, wanted[id].from, wanted[id].left - ENGINE_CUT_S)


func _unseen(cam: Camera3D, id: int, point: Vector3) -> bool:
	var view := get_viewport().get_visible_rect()
	var was: bool = _offscreen.get(id, false)
	var inset: float = FOUND_INSET if was else LOST_INSET
	var box := view.grow(-view.size.y * inset)
	var unseen := cam.is_position_behind(point) or not box.has_point(cam.unproject_position(point))
	_offscreen[id] = unseen
	return unseen


# Two headlights on whatever the camera looks at, shifted toward the attacker's
# side: they grow and sharpen as the hit comes.
func _shine(hits: Array) -> void:
	lights = {}
	var used := 0
	var cam: Camera3D = game.camera.cam if not hits.is_empty() else null
	for hit in hits:
		if used >= _pairs.size() or not _unseen(cam, hit.id, hit.from):
			continue
		var near := 1.0 - clampf(hit.left / maxf(hit.warn, 0.001), 0.0, 1.0)
		if _place_pair(_pairs[used], cam, hit.from, near):
			lights[hit.id] = near
			used += 1
	for i in range(used, _pairs.size()):
		for side in _pairs[i]:
			for decal in side:
				decal.visible = false


func _place_pair(pair: Array, cam: Camera3D, from: Vector3, near: float) -> bool:
	var view := get_viewport().get_visible_rect().size
	var forward := -cam.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var to: Vector3 = from - game.player.shown_position()
	to.y = 0.0
	var turn := forward.signed_angle_to(to.normalized(), Vector3.UP)
	var aim := Vector2(view.x * (0.5 - LIGHT_SPREAD * sin(turn)), view.y * LIGHT_ROW)
	var origin := cam.project_ray_origin(aim)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + cam.project_ray_normal(aim) * LIGHT_REACH, WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var normal: Vector3 = hit["normal"]
	var across := cam.global_basis.x - normal * cam.global_basis.x.dot(normal)
	across = across.normalized() if across.length() > 0.05 else Vector3.RIGHT
	var size := lerpf(LIGHT_SMALL, LIGHT_BIG, near)
	var basis := Basis(across, normal, across.cross(normal))
	for i in 2:
		var at: Vector3 = hit["position"] + across * (float(i) * 2.0 - 1.0) * (LIGHT_APART + size * 0.3)
		for layer in 2:
			var decal: Decal = pair[i][layer]
			var share := near if layer == 1 else 1.0 - near
			decal.visible = share > 0.02
			decal.size = Vector3(size, LIGHT_DEPTH, size)
			decal.global_transform = Transform3D(basis, at)
			decal.albedo_mix = 0.85 * share
			decal.emission_energy = (1.2 + 2.0 * near) * share
	return true


# The way out, once a first hit is coming: the launch path off a mount, or a
# boost's run through the gap on the ground.
func _point_out() -> void:
	_path_mesh.clear_surfaces()
	urgent = ""
	if not _armed or not LandingBook.stopped():
		return
	var points := PackedVector3Array()
	var player = game.player
	var at: Vector3 = player.shown_position()
	if player.kit.mounted:
		var aim: Dictionary = player.kit.slingshot_aim
		if aim.is_empty():
			return
		urgent = "jump"
		points = _launch_path(at, aim["dir"] * float(aim["speed"]))
	elif LandingBook.exit_open():
		urgent = "boost"
		points = _ground_path(at, LandingBook.exit_yaw())
	_draw_path(points)


func _launch_path(from: Vector3, velocity: Vector3) -> PackedVector3Array:
	var gravity := Vector3.DOWN * float(game.player.tuning.f("gravity"))
	var points := PackedVector3Array([from])
	var space := get_world_3d().direct_space_state
	var t := PATH_STEP_S
	while t <= PATH_SECONDS:
		var next := from + velocity * t + gravity * 0.5 * t * t
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(points[points.size() - 1], next, WORLD_MASK))
		if not hit.is_empty() and t > PATH_STEP_S * 3.0:
			points.append(hit["position"])
			break
		points.append(next)
		t += PATH_STEP_S
	return points


func _ground_path(from: Vector3, yaw: float) -> PackedVector3Array:
	var heading := Vector3(sin(yaw), 0.0, cos(yaw))
	var space := get_world_3d().direct_space_state
	var points := PackedVector3Array()
	var height := from.y - 0.6
	for i in 12:
		var spot := from + heading * (1.2 + PATH_GROUND_M * float(i) / 11.0)
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(spot.x, height + 2.5, spot.z), Vector3(spot.x, height - 3.0, spot.z), WORLD_MASK))
		if not under.is_empty():
			height = float(under["position"].y) + 0.25
		points.append(Vector3(spot.x, height, spot.z))
	return points


# Arrowheads along the path, running the way to go: a dark one under a bright one.
func _draw_path(points: PackedVector3Array) -> void:
	if points.size() < 2:
		return
	var eye: Vector3 = game.camera.cam.global_position
	var marks: Array = []
	var next := PATH_SPACING * 0.5 + _run
	var walked := 0.0
	for i in points.size() - 1:
		var leg := points[i + 1] - points[i]
		var length := leg.length()
		while length > 0.001 and next <= walked + length:
			marks.append([points[i] + leg * ((next - walked) / length), leg / length])
			next += PATH_SPACING
		walked += length
	if marks.is_empty():
		return
	_path_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in [[1.45, Color(Palette.CHARCOAL, 0.8)], [1.0, Color(Palette.SAND, 0.95)]]:
		for mark in marks:
			var along: Vector3 = mark[1]
			var side := along.cross(eye - mark[0]).normalized() * PATH_HALF * float(layer[0])
			var tip: Vector3 = mark[0] + along * PATH_LONG * float(layer[0]) * 0.5
			var tail: Vector3 = mark[0] - along * PATH_LONG * float(layer[0]) * 0.5
			var notch: Vector3 = tail + along * PATH_LONG * 0.35
			for corner in [tip, tail + side, notch, tip, notch, tail - side]:
				_path_mesh.surface_set_color(layer[1])
				_path_mesh.surface_add_vertex(corner)
	_path_mesh.surface_end()
