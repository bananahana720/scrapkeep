extends Node3D

# What a slow ball is told about the hits coming at it, beyond the ring: the
# attackers' headlights on the rock the camera faces, an engine climbing from
# where each one is, and the way out drawn as a bright path.

const Indicator := preload("res://src/movement/indicator.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Palette := preload("res://src/core/palette.gd")
const Reach := preload("res://src/combat/reach.gd")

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
# The boost key shows while a press would send the ball this close to the way out, and stays up to the wider angle.
const BOOST_SHOWS := deg_to_rad(45.0)
const BOOST_KEEPS := deg_to_rad(55.0)
# A dark arrowhead with a bright one on it: how much bigger, and its colour.
const ARROW_LAYERS := [[1.45, Color(Palette.CHARCOAL, 0.8)], [1.0, Color(Palette.SAND, 0.95)]]
const ARROW_LIFT := 0.12
# How finely the floor along an arrow is walked, and how far above it a step is still looked for.
const CUT_STEP_M := 0.1
const CUT_OVER_M := 2.5

# Off, the way out runs on up whatever it meets, its arrows turned to the camera. Tests only.
static var cut_arrows := true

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


static func reset_for_tests() -> void:
	cut_arrows = true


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
	_path.material_override = _way_paint()
	add_child(_path)


static func _way_paint() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.no_depth_test = true
	paint.render_priority = 8
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return paint


static func warm_view() -> MeshInstance3D:
	var view := Indicator.warm_view()
	view.material_override = _way_paint()
	return view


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
		_offscreen.clear()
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


# A pair on ground or a wall with this normal: side by side as the view has it. On a wall that runs along the view the
# two lights stand one behind the other.
static func lying_on(normal: Vector3, view: Basis) -> Basis:
	var across := view.x.slide(normal)
	across = (across if across.length() > 0.05 else view.z.slide(normal)).normalized()
	return Basis(across, normal, across.cross(normal))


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
	var basis := lying_on(hit["normal"], cam.global_basis)
	var size := lerpf(LIGHT_SMALL, LIGHT_BIG, near)
	for i in 2:
		var at: Vector3 = hit["position"] + basis.x * (float(i) * 2.0 - 1.0) * (LIGHT_APART + size * 0.3)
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
	var off := BOOST_KEEPS if urgent == "boost" else BOOST_SHOWS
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
		var press: Vector3 = player.boost_heading()
		var out: Vector3 = game.combat.open_way()
		if absf(angle_difference(atan2(out.x, out.z), atan2(press.x, press.z))) <= off:
			urgent = "boost"
		# In a warning the arrow on the floor (way_out_paint.gd) stands there already.
		if game.combat.near_miss.escape().is_empty():
			_draw_arrows(way_out(ground_path(at, LandingBook.exit_yaw())))
		return
	_draw_arrows(_facing_arrows(points))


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


# The way out on the floor from the ball at `from`, ending at the first wall it meets.
func ground_path(from: Vector3, yaw: float) -> PackedVector3Array:
	var heading := Vector3(sin(yaw), 0.0, cos(yaw))
	var space := get_world_3d().direct_space_state
	var points := PackedVector3Array()
	var height := from.y - 0.6
	var last := Vector3(from.x, height, from.z)
	for i in 12:
		var spot := from + heading * (1.2 + PATH_GROUND_M * float(i) / 11.0)
		var level := Vector3(spot.x, last.y, spot.z)
		var ahead := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			last + Vector3.UP * 0.3, level + Vector3.UP * 0.3, WORLD_MASK))
		if cut_arrows and not ahead.is_empty() and (ahead["normal"] as Vector3).y < Reach.WALL_Y:
			break
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(spot.x, height + 2.5, spot.z), Vector3(spot.x, height - 3.0, spot.z), WORLD_MASK))
		if not under.is_empty():
			height = float(under["position"].y) + 0.25
		last = Vector3(spot.x, height, spot.z)
		points.append(last)
	return points


# The arrowheads of a ground path, each [colour, triangle corners]. They lie on the floor: one ends
# where the floor turns steeper than a wall, and one with less than half left is not drawn.
func way_out(points: PackedVector3Array) -> Array:
	if not cut_arrows:
		return _facing_arrows(points)
	var out := []
	var half := PATH_LONG * 0.5
	for mark in _spaced(points):
		var at: Vector3 = mark[0]
		var along := Vector3(mark[1].x, 0.0, mark[1].z).normalized()
		var side := along.cross(Vector3.UP)
		var kept := _gentle(at, along, half * float(ARROW_LAYERS[0][0]))
		if minf(kept.y, half) - maxf(kept.x, -half) < half:
			continue
		for layer in ARROW_LAYERS:
			var corners := PackedVector3Array()
			for corner: Vector2 in _chevron(float(layer[0])):
				corners.append(_on_floor(at + along * clampf(corner.x, kept.x, kept.y), side * corner.y))
			out.append([layer[1], corners])
	return out


# The floor under `point`, NAN where there is none: inside a wall, or over a drop.
func _floor_at(point: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * CUT_OVER_M, point + Vector3.DOWN * 3.0, WORLD_MASK))
	return float(hit["position"].y) if not hit.is_empty() else NAN


# How far back and forward of `at` the floor along `along` stays gentler than a wall.
func _gentle(at: Vector3, along: Vector3, most: float) -> Vector2:
	var ends := Vector2.ZERO
	var start := _floor_at(at)
	if is_nan(start):
		return ends
	for i in 2:
		var way := -1.0 if i == 0 else 1.0
		var floor_y := start
		var done := 0.0
		while done < most - 0.001:
			var next := minf(done + CUT_STEP_M, most)
			var height := _floor_at(at + along * way * next + Vector3.UP * (floor_y - at.y))
			if is_nan(height) or absf(height - floor_y) > (next - done) * Reach.WALL_GRADE:
				break
			floor_y = height
			done = next
		ends[i] = way * done
	return ends


# A corner `aside` of `axis`, on the floor there and no steeper from the arrow's middle than a wall.
func _on_floor(axis: Vector3, aside: Vector3) -> Vector3:
	var middle := _floor_at(axis)
	if is_nan(middle):
		middle = axis.y - 0.25
	var height := _floor_at(axis + aside)
	var rise := aside.length() * Reach.WALL_GRADE
	height = middle if is_nan(height) else clampf(height, middle - rise, middle + rise)
	return Vector3(axis.x + aside.x, height + ARROW_LIFT, axis.z + aside.z)


# Arrowheads turned to the camera, along a path that may run through the air.
func _facing_arrows(points: PackedVector3Array) -> Array:
	var out := []
	var marks := _spaced(points)
	if marks.is_empty():
		return out
	var eye: Vector3 = game.camera.cam.global_position
	for layer in ARROW_LAYERS:
		for mark in marks:
			var along: Vector3 = mark[1]
			var side := along.cross(eye - mark[0]).normalized()
			var corners := PackedVector3Array()
			for corner: Vector2 in _chevron(float(layer[0])):
				corners.append(mark[0] + along * corner.x + side * corner.y)
			out.append([layer[1], corners])
	return out


# An arrowhead's two triangles as (metres along, metres aside), the tip forward.
static func _chevron(scale: float) -> PackedVector2Array:
	var tip := Vector2(PATH_LONG * scale * 0.5, 0.0)
	var tail := -PATH_LONG * scale * 0.5
	var wing := PATH_HALF * scale
	var notch := Vector2(tail + PATH_LONG * 0.35, 0.0)
	return PackedVector2Array([tip, Vector2(tail, wing), notch, tip, notch, Vector2(tail, -wing)])


# Where the arrowheads stand on a path, running the way to go: [place, direction] for each.
func _spaced(points: PackedVector3Array) -> Array:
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
	return marks


func _draw_arrows(arrows: Array) -> void:
	if arrows.is_empty():
		return
	_path_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for arrow in arrows:
		for corner in arrow[1]:
			_path_mesh.surface_set_color(arrow[0])
			_path_mesh.surface_add_vertex(corner)
	_path_mesh.surface_end()
