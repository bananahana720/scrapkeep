extends Node3D
## A black lake a finger deep with lamps on strings over it, and the same lamps in the water. It is only a picture: the
## ball rolls on the ground below and feels nothing of it. A row in src/core/lake_rows.gd says where:
##   level    height of the surface
##   box      Rect2 of the sheet, which may reach into its banks
##   strings  {way, high, sag, span, every}: a line over the water, metres up, metres it sags, metres from hook to hook
##            and from lamp to lamp
##   posts    places of mooring posts with a low lamp and stones round the foot. Each stands on the waterline, on the
##            way from the middle of the lake through its place

const CaveVault := preload("res://src/presentation/cave_vault.gd")
const Shoreline := preload("res://src/presentation/still_lake_edge.gd")
const Twins := preload("res://src/presentation/still_lake_twins.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const CaveCopy := preload("res://src/presentation/still_lake_cave.gd")
const WATER := preload("res://src/presentation/still_lake_water.gdshader")
const SHORE := preload("res://src/presentation/still_lake_shore.gdshader")
const CABLE := preload("res://assets/materials/dig_mechanical/elastomer.tres")
const LAMP := preload("res://src/presentation/still_lake_lamp.gdshader")
const ROCK := preload("res://src/presentation/still_lake_rock.gdshader")
const EDGE := preload("res://src/presentation/still_lake_edge.gdshader")

const MIRROR_SHARE := 0.5
const NEAR_M := 90.0
# How far past the lake its mirror still shows the cave. Farther rock only stands in the haze.
const CAVE_M := 140.0
# What of the cave stands in the water: its lit air as it is, its rock in a plain dress.
const LIT_AIR := ["SkylightShaft_*", "LightShafts"]
const ROOF := {"BrokenArch": true, "PendantStone": true, "Vault*": false}
# What the haze makes of rock far away, in linear light.
const GLOOM := Color(0.022, 0.0185, 0.018)
const BALL_ASKED_S := 1.8
const BALL_PART_M := 1.0
# The ball stands in the mirror only this close to the water.
const BALL_FAR_M := 25.0
const STANDING_TALL_M := 0.8
const STANDING_WIDE_M := 14.0
# Marks painted on the ground are flatter than this share of their width.
const STANDING_FLAT := 0.2
const STANDING_BATCH_M := 3.0
# What stands in the water is in the mirror while it rises this many of the mirror's pixels, the largest first, until
# STANDING_ROOM surfaces are drawn. A part that is in counts for a little more, so none comes and goes at the border.
const STANDING_PX := 6.0
const STANDING_STAYS := 1.33
const STANDING_ROOM := 12
const STANDING_A_FRAME := 1
const STANDING_ASKED_S := 0.25
const MAP_PER_M := 2.0
const BALL_R := 1.0
const WAY_ROOM := 48
const RING_ROOM := 12
const WAKE_SECONDS := 4.0
const SPLASH_MPS := 5.0
const STRIDE_M := 1.3
const REST_MPS := 0.4
# Below this speed the water calms from the ball outwards, so many metres a second. The stirred water round the ball
# reaches STIR_M. How stirred it is fades in so many seconds, first while the ball rolls on, then while it stands.
const CALM_MPS := 2.5
const CALM_STEP := 3.6
const STIR_M := 18.0
const STIR_FADES := Vector2(2.5, 6.0)
const LAMP_SIZES := [0.7, 1.1, 1.8]
const POST_LAMP_M := 2.1
# The shore is heard at the nearest of its places, one in every square this wide.
const LAP_EVERY_M := 4.0
# Metres a second, metres the swell is long, seconds to die away, how far it swings the lamps above (0 to 1).
const RING_STEP := Vector4(2.4, 0.9, 1.1, 0.0)
const RING_LANDING := Vector4(6.5, 2.6, 1.3, 0.4)

## Where the lamps of the mooring posts hang, just above a rolling ball. The cave's own pool of real lights lights the ground there.
var shore_lamps: Array[Vector3] = []

var _row: Dictionary
var _height: Callable
var _roof: Callable
var _level := 0.0
var _box: Rect2
var _player
var _clock := 0.0
var _way: Array[Vector4] = []
var _rings: Array[Dictionary] = []
var _last := Vector3.INF
var _wet := false
var _rested := false
var _since_step := 0.0
var _stir_at := Vector2.ZERO
var _stirred := 0.0
var _calm_m := 0.0
var _view: SubViewport
var _eye: Camera3D
var _ball_wait := 0.0
var _asked: Array[int] = []
var _rise := {}
var _least_px := STANDING_PX
var _told_quiet := false
var _skins: Array[ShaderMaterial] = []
# True at first, so the shaders are told once that there are none.
var _rings_changed := true
var _standing_wait := 0.0
var _standing_sent := false
var _boxes: Dictionary[int, AABB] = {}
var _sheet: MeshInstance3D
var _shore_task := -1
var _shore_strip := {}
var _laps: PackedVector3Array = []
var _lap: Node3D
var _roof_twins := Node3D.new()
var _ball := Twins.new()
var _standing := Twins.new()
var _still := Twins.new()
var _cave_parts: Array[Dictionary] = []
var _cave_task := -1
var _cave_copy := []


## `height` gives the ground at a Vector2 and `roof` the rock over x, z.
func setup(row: Dictionary, height: Callable, roof: Callable) -> void:
	name = "StillLake"
	_row = row
	_height = height
	_roof = roof
	_level = float(row["level"])
	_box = row["box"]
	process_priority = 1000
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_open_mirror()
	_lay_water()
	_hang_lamps()
	_shore_task = WorkerThreadPool.add_task(Shoreline.read.bind(_height, _box, _level, _shore_strip), false, "still lake shore")


## Puts the cave round the lake into its mirror: the shafts of light and the roof with its lamplight. The holes of the
## shafts stay dark: their lit walls would lie in the water like a torn cloth, while the shafts themselves end softly.
func mirror_cave(scenery: Node3D) -> void:
	for label: String in LIT_AIR:
		for air: GeometryInstance3D in scenery.find_children(label, "GeometryInstance3D", true, false):
			if _stands_near(air):
				_still.add(air)
	for label: String in ROOF:
		for rock: MeshInstance3D in scenery.find_children(label, "MeshInstance3D", true, false):
			if _stands_near(rock):
				_cave_parts.append({"mesh": rock.mesh, "stands": rock.global_transform, "baked": ROOF[label]})


func _stands_near(rock: VisualInstance3D) -> bool:
	var space := rock.global_transform * rock.get_aabb()
	return Rect2(space.position.x, space.position.z, space.size.x, space.size.z).intersects(_box.grow(CAVE_M))


# The cave's rock becomes one mesh, so the mirror draws it in one go. Reading a mesh back makes the graphics card wait,
# so each frame reads one, and a worker joins them.
func _copy_cave() -> void:
	if _cave_task >= 0:
		if WorkerThreadPool.is_task_completed(_cave_task):
			WorkerThreadPool.wait_for_task_completion(_cave_task)
			_cave_task = -1
			_cave_parts.clear()
			_add_rock("Cave", _cave_copy)
			_cave_copy = []
		return
	var next := _cave_parts.find_custom(func(part: Dictionary) -> bool: return part.has("mesh"))
	if next >= 0:
		var mesh: Mesh = _cave_parts[next]["mesh"]
		_cave_parts[next]["surfaces"] = range(mesh.get_surface_count()).map(func(i: int) -> Array: return mesh.surface_get_arrays(i))
		_cave_parts[next].erase("mesh")
	elif not _cave_parts.is_empty():
		_cave_task = WorkerThreadPool.add_task(CaveCopy.join.bind(_cave_parts, _box.get_center(), _box.grow(CAVE_M).size.length() * 0.5, _cave_copy), false, "still lake cave")


func _add_rock(label: String, arrays: Array) -> void:
	if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return
	var rock := ArrayMesh.new()
	rock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var skin := ShaderMaterial.new()
	skin.shader = ROCK
	skin.set_shader_parameter("water_y", _level)
	var twin := MeshInstance3D.new()
	twin.name = label
	twin.mesh = rock
	twin.material_override = skin
	twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_roof_twins.add_child(twin)


func bind(player) -> void:
	_player = player


func _near() -> bool:
	if _player == null or not is_visible_in_tree():
		return false
	var at: Vector3 = _player.shown_position()
	return _box.grow(NEAR_M).has_point(Vector2(at.x, at.z))


func _exit_tree() -> void:
	if _shore_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_shore_task)
		_shore_task = -1
	if _cave_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_cave_task)
		_cave_task = -1


func _process(delta: float) -> void:
	if _shore_task >= 0 and WorkerThreadPool.is_task_completed(_shore_task):
		WorkerThreadPool.wait_for_task_completion(_shore_task)
		_shore_task = -1
		_lay_shore()
	_copy_cave()
	var near := _near()
	var lens := get_viewport().get_camera_3d()
	var seen := near and lens != null and _in_picture(lens)
	if seen:
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	elif _view.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not near:
		return
	_clock += delta
	if _lap != null and lens != null:
		_lap.global_position = _nearest_lap(lens.global_position)
	_follow_ball(delta)
	if seen:
		_follow_eye(lens)
		_ball_wait -= delta
		if _ball_wait <= 0.0:
			_ball_wait = BALL_ASKED_S
			_ball.keep(_ball_parts())
			_still.follow()
		_ball.visible = _box.grow(BALL_FAR_M).has_point(Vector2(_last.x, _last.z))
		if _ball.visible:
			_ball.follow()
		_show_standing(delta)
		_standing.follow()
	_tell()


# The mirror costs nothing while none of the water is in the picture. Like the engine's own test this one may say yes for a
# lake just past the edge, but never no for one in sight.
func _in_picture(lens: Camera3D) -> bool:
	var water := AABB(Vector3(_box.position.x, _level, _box.position.y), Vector3(_box.size.x, 0.1, _box.size.y))
	for side: Plane in lens.get_frustum():
		if side.distance_to(water.get_support(-side.normal)) > 0.0:
			return false
	return true


# The ball's parts come and go with its build, so they are asked again now and then.
func _ball_parts() -> Array:
	return _player.find_children("*", "MeshInstance3D", true, false).filter(mirrors)


# A body that only casts a shadow is not seen, so the water does not show it.
static func mirrors(part: MeshInstance3D) -> bool:
	return part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and part.mesh != null and bool(part.layers & 1) and (part.global_transform * part.get_aabb()).get_longest_axis_size() >= BALL_PART_M


func _follow_ball(delta: float) -> void:
	var at: Vector3 = _player.shown_position()
	var flat := Vector2(at.x, at.z)
	var moved := (at - _last) / delta if _last != Vector3.INF and delta > 0.0 else Vector3.ZERO
	if moved.length() > 200.0:
		moved = Vector3.ZERO
		_way.clear()
	_last = at
	var speed := Vector2(moved.x, moved.z).length()
	var wet := _box.has_point(flat) and at.y - _level < BALL_R + 0.3 and float(_height.call(flat)) < _level
	if wet and not _wet:
		if moved.y < -SPLASH_MPS:
			_ring(flat, clampf(-moved.y / 26.0, 0.15, 0.6), RING_LANDING)
		_way.push_front(Vector4(flat.x, flat.y, _clock, 0.0))
	_wet = wet
	# A ball that stands keeps the moment it came to rest, so its bow wave runs on past it.
	if wet and speed > REST_MPS:
		var gap := maxf(STRIDE_M, speed * WAKE_SECONDS / (WAY_ROOM - 4))
		if _way.size() < 2 or _rested or Vector2(_way[1].x, _way[1].y).distance_to(flat) >= gap:
			_way.push_front(Vector4(flat.x, flat.y, _clock, speed))
		_way[0] = Vector4(flat.x, flat.y, _clock, speed)
	_rested = speed <= REST_MPS
	_stir(wet, speed, delta)
	if wet:
		_stir_at = flat
		_since_step += delta
		if speed > REST_MPS and speed < 7.0 and _since_step > 0.5 and _calm_m == 0.0:
			_since_step = 0.0
			_ring(flat, 0.1 + 0.01 * speed, RING_STEP)
	while not _way.is_empty() and (_way.size() > WAY_ROOM or _clock - _way[-1].z > WAKE_SECONDS + 0.5):
		_way.pop_back()


func _stir(wet: bool, speed: float, delta: float) -> void:
	if wet and speed > CALM_MPS:
		_calm_m = maxf(_calm_m - 30.0 * delta, 0.0)
		_stirred = maxf(_stirred * exp(-delta / STIR_FADES.x), smoothstep(1.0, 9.0, speed))
	elif _stirred > 0.0:
		_calm_m += CALM_STEP * delta
		_stirred *= exp(-delta / STIR_FADES.y)
		if _calm_m > STIR_M:
			_stirred = 0.0
			_calm_m = 0.0


func _ring(at: Vector2, strength: float, kind: Vector4) -> void:
	_rings.append({"at": Vector4(at.x, at.y, _clock, strength), "kind": kind})
	_rings_changed = true
	while _rings.size() > RING_ROOM:
		var small := _rings.find_custom(func(ring: Dictionary) -> bool: return ring["kind"] == RING_STEP)
		_rings.remove_at(maxi(small, 0))


func _tell() -> void:
	if not _rings.is_empty():
		var before := _rings.size()
		_rings = _rings.filter(func(ring: Dictionary) -> bool: return _clock - ring["at"].z < ring["kind"].z * 4.0)
		_rings_changed = _rings_changed or _rings.size() != before
	for skin in _skins:
		skin.set_shader_parameter("clock", _clock)
	var quiet := _way.is_empty() and _rings.is_empty() and _stirred == 0.0
	if quiet and _told_quiet:
		return
	_told_quiet = quiet
	var way := PackedVector4Array(_way)
	way.resize(WAY_ROOM)
	var water: ShaderMaterial = _sheet.material_override
	water.set_shader_parameter("way", way)
	water.set_shader_parameter("way_count", _way.size())
	water.set_shader_parameter("stirred", Vector4(_stir_at.x, _stir_at.y, _stirred, _calm_m))
	# A ring keeps its line from the first to the last, the shader ages it by the clock.
	if not _rings_changed:
		return
	_rings_changed = false
	var rings := PackedVector4Array(_rings.map(func(ring: Dictionary) -> Vector4: return ring["at"]))
	rings.resize(RING_ROOM)
	var kinds := PackedVector4Array(_rings.map(func(ring: Dictionary) -> Vector4: return ring["kind"]))
	kinds.resize(RING_ROOM)
	for skin in _skins:
		skin.set_shader_parameter("rings", rings)
		skin.set_shader_parameter("ring_kind", kinds)
		skin.set_shader_parameter("ring_count", _rings.size())


# A second camera under the surface, looking up. It has a small world of its own with nothing in it but what the water
# shows, because in the park's world it would search the whole park once more for every picture.
func _open_mirror() -> void:
	_view = SubViewport.new()
	_view.name = "Mirror"
	_view.own_world_3d = true
	_view.use_hdr_2d = true
	# The beams of the lamps read how far away the rock behind them is. Smoothed edges mix near and far rock into a
	# place in between, and the beams light it up as a row of dashes.
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.positional_shadow_atlas_size = 0
	_view.gui_disable_input = true
	# A picture that was never drawn holds whatever lay in the graphics card's memory, and the water can be seen from far
	# off before the ball comes near. So it is drawn once, empty, in the colour of the haze.
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_view.size = Vector2i(640, 360)
	add_child(_view)
	_eye = Camera3D.new()
	_eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = GLOOM.linear_to_srgb()
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	air.tonemap_exposure = 0.2
	_eye.environment = air
	_eye.far = 700.0
	_view.add_child(_eye)
	_eye.current = true
	var rooms := {"Roof": _roof_twins, "Ball": _ball, "Standing": _standing, "Still": _still}
	for label: String in rooms:
		rooms[label].name = label
		_view.add_child(rooms[label])


func _follow_eye(lens: Camera3D) -> void:
	# What stands in the water is lit in the mirror as it is above it.
	var day := lens.environment if lens.environment != null else get_world_3d().environment
	var night := _eye.environment
	if day != null and (night.ambient_light_color != day.ambient_light_color or night.ambient_light_energy != day.ambient_light_energy):
		night.ambient_light_color = day.ambient_light_color
		night.ambient_light_energy = day.ambient_light_energy
	var from := lens.get_global_transform_interpolated()
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	var over := Vector3(from.origin.x, 2.0 * _level - from.origin.y, from.origin.z)
	_eye.global_transform = Transform3D(Basis(-flip.call(from.basis.x), flip.call(from.basis.y), flip.call(from.basis.z)), over)
	if _eye.fov != lens.fov:
		_eye.fov = lens.fov
	if _eye.h_offset != -lens.h_offset or _eye.v_offset != lens.v_offset or _eye.near != lens.near:
		_eye.near = lens.near
		_eye.h_offset = -lens.h_offset
		_eye.v_offset = lens.v_offset
		_eye.keep_aspect = lens.keep_aspect
	var size := Vector2i(get_viewport().get_visible_rect().size * MIRROR_SHARE)
	if _view.size != size:
		_view.size = size


# Whatever stands in the water, a wading machine too, stands in the mirror as well, the largest first. A few parts are
# asked each frame, so no frame pays for all of them.
func _show_standing(delta: float) -> void:
	_standing_wait -= delta
	if not _standing_sent and _asked.is_empty() and _standing_wait <= 0.0:
		_standing_wait = STANDING_ASKED_S
		_standing_sent = true
		RenderingServer.call_on_render_thread(_find_standing.bind(_wading_room(), get_world_3d().scenario, _take_standing))
	for i in mini(STANDING_A_FRAME, _asked.size()):
		_ask(_asked.pop_back())


# Only the drawing knows what stands where, so it answers when it gets there, and the game never waits for it.
static func _find_standing(room: AABB, scenario: RID, done: Callable) -> void:
	done.call_deferred(RenderingServer.instances_cull_aabb(room, scenario))


func _take_standing(ids: PackedInt64Array) -> void:
	var batches: Dictionary[int, RID] = {}
	for id in ids:
		var batch := instance_from_id(id) as MultiMeshInstance3D
		if batch != null and batch.multimesh != null:
			batches[id] = batch.multimesh.get_rid()
	RenderingServer.call_on_render_thread(_find_boxes.bind(batches, _take_boxes.bind(ids)))


static func _find_boxes(batches: Dictionary[int, RID], done: Callable) -> void:
	var boxes: Dictionary[int, AABB] = {}
	for id in batches:
		boxes[id] = RenderingServer.multimesh_get_aabb(batches[id])
	done.call_deferred(boxes)


func _take_boxes(boxes: Dictionary[int, AABB], ids: PackedInt64Array) -> void:
	_standing_sent = false
	_boxes = boxes
	_ask_for(ids)


## Weighs these parts in one go: the largest of them stand in the mirror, everything else leaves it.
func mirror_standing(ids: PackedInt64Array) -> void:
	_ask_for(ids)
	while not _asked.is_empty():
		_ask(_asked.pop_back())


func _wading_room() -> AABB:
	return AABB(Vector3(_box.position.x, _level, _box.position.y), Vector3(_box.size.x, 1.0, _box.size.y))


# What has left the water leaves the mirror.
func _ask_for(ids: PackedInt64Array) -> void:
	_least_px = _room_for_px()
	_asked.assign(ids)
	for id: int in _rise.keys():
		if not ids.has(id):
			_standing.drop(id)
			_rise.erase(id)


# The height in pixels above which everything that stands in the water fits into STANDING_ROOM.
func _room_for_px() -> float:
	var all := _rise.values()
	all.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var drawn := 0.0
	for part: Vector2 in all:
		drawn += part.y
		if drawn > STANDING_ROOM:
			return maxf(part.x + 0.01, STANDING_PX)
	return STANDING_PX


func _ask(id: int) -> void:
	var part := instance_from_id(id) as GeometryInstance3D
	if part == null or not part.layers & (1 | CaveVault.ROOFED) or not (part is MeshInstance3D or part is MultiMeshInstance3D) or is_ancestor_of(part) or _player.is_ancestor_of(part):
		return
	var space: AABB = part.global_transform * (_boxes[id] if _boxes.has(id) else part.get_aabb())
	# The engine names some parts wherever they are, the sky above the park among them.
	if not space.intersects(_wading_room()):
		return
	var wide := maxf(space.size.x, space.size.z)
	var single := part is MeshInstance3D and wide < STANDING_WIDE_M and space.size.y > wide * STANDING_FLAT
	if space.end.y < _level + STANDING_TALL_M or space.position.y < _level - 3.0 or not (single or space.size.y < STANDING_BATCH_M):
		return
	var from := _eye.global_position
	var far := maxf(from.distance_to(from.clamp(space.position, space.end)), 1.0)
	var px := (space.end.y - _level) / far * _view.size.y * 0.5 / tan(deg_to_rad(_eye.fov) * 0.5)
	if _standing.has(id):
		px *= STANDING_STAYS
	var mesh: Mesh = part.mesh if part is MeshInstance3D else part.multimesh.mesh
	_rise[id] = Vector2(px, mesh.get_surface_count() if mesh != null else 0)
	if px > _least_px:
		_standing.add(part)
	else:
		_standing.drop(id)


func _lay_water() -> void:
	var skin := ShaderMaterial.new()
	skin.shader = WATER
	skin.render_priority = -1
	skin.set_shader_parameter("mirror", _view.get_texture())
	_skins.append(skin)
	var sheet := PlaneMesh.new()
	sheet.size = _box.size
	_sheet = MeshInstance3D.new()
	_sheet.name = "Water"
	_sheet.mesh = sheet
	_sheet.material_override = skin
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	_sheet.position = Vector3(_box.get_center().x, _level, _box.get_center().y)


func _hang_lamps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ropes := SurfaceTool.new()
	ropes.begin(Mesh.PRIMITIVE_TRIANGLES)
	ropes.set_color(Color(0.05, 0.045, 0.04))
	var hooks: Array[Transform3D] = []
	var notes: Array[Color] = []
	for string: Dictionary in _row["strings"]:
		var hang := _hooks(string, rng)
		for i in hang.size():
			_rope(ropes, [hang[i], Vector3(hang[i].x, float(_roof.call(hang[i].x, hang[i].z)) + 0.5, hang[i].z)])
			if i == 0:
				continue
			var sag := float(string["sag"]) * rng.randf_range(0.7, 1.3)
			var span := PackedVector3Array()
			for k in 11:
				var u := k / 10.0
				span.append(hang[i - 1].lerp(hang[i], u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u))
			_rope(ropes, span)
			var far := hang[i - 1].distance_to(hang[i])
			var along := float(string["every"]) * rng.randf_range(0.2, 0.9)
			while along < far - 0.4:
				var u := along / far
				along += float(string["every"]) * (rng.randf_range(0.35, 0.7) if rng.randf() < 0.4 else rng.randf_range(0.9, 2.1))
				var at := hang[i - 1].lerp(hang[i], u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u)
				var size: float = LAMP_SIZES[mini(rng.randi() % 6, 4) / 2]
				hooks.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), at))
				var dark := rng.randf() < 0.17
				notes.append(Color(rng.randf(), 0.0 if dark else rng.randf_range(0.45, 1.0), rng.randf()))
	_raise_posts(hooks, notes)
	var lines := MeshInstance3D.new()
	lines.name = "Strings"
	lines.mesh = ropes.commit()
	lines.material_override = CABLE
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)
	_still.add(lines)

	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = _lamp_mesh()
	many.instance_count = hooks.size()
	for i in hooks.size():
		many.set_instance_transform(i, hooks[i])
		many.set_instance_custom_data(i, notes[i])
	_lamps(many)
	_map_lamps(hooks, notes)


# One soft warm spot for each burning lamp, seen from straight below.
func _map_lamps(hooks: Array[Transform3D], notes: Array[Color]) -> void:
	var map := Image.create_empty(int(_box.size.x * MAP_PER_M), int(_box.size.y * MAP_PER_M), false, Image.FORMAT_RGBAH)
	for i in hooks.size():
		var at := (Vector2(hooks[i].origin.x, hooks[i].origin.z) - _box.position) * MAP_PER_M
		for y in range(int(at.y) - 2, int(at.y) + 4):
			for x in range(int(at.x) - 2, int(at.x) + 4):
				if x < 0 or y < 0 or x >= map.get_width() or y >= map.get_height():
					continue
				var near := exp(-Vector2(x + 0.5, y + 0.5).distance_squared_to(at) * 0.9) * notes[i].g
				map.set_pixel(x, y, map.get_pixel(x, y) + Color(1.0, 0.45, 0.15) * near * 1.6)
	map.generate_mipmaps()
	var water: ShaderMaterial = _sheet.material_override
	water.set_shader_parameter("lamp_map", ImageTexture.create_from_image(map))
	water.set_shader_parameter("lamp_place", Vector4(_box.position.x, _box.position.y, 1.0 / _box.size.x, 1.0 / _box.size.y))


func _lamps(many: MultiMesh) -> void:
	var skin := ShaderMaterial.new()
	skin.shader = LAMP
	_skins.append(skin)
	var view := MultiMeshInstance3D.new()
	view.name = "Lamps"
	view.multimesh = many
	view.material_override = skin
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	_still.add(view)


# Every post is one leaning timber with an arm, its lamp hanging from the arm, and stones that catch the light.
func _raise_posts(hooks: Array[Transform3D], notes: Array[Color]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var middle := _box.get_center()
	for post: Vector2 in _row.get("posts", []):
		var out := (post - middle).normalized()
		var foot := _waterline(middle, out)
		var base := Vector3(foot.x, _level - 0.3, foot.y)
		var inward := Vector3(-out.x, 0.0, -out.y)
		var side := inward.cross(Vector3.UP)
		var top := base + Vector3.UP * rng.randf_range(3.4, 3.9) + side * rng.randf_range(-0.35, 0.35) + inward * rng.randf_range(-0.1, 0.3)
		var arm := base.lerp(top, 0.82)
		var tip := arm + inward * 0.75 + Vector3.UP * 0.1
		var hook := Vector3(tip.x, minf(tip.y, _level + POST_LAMP_M + 0.45), tip.z)
		st.set_custom(0, Color(hook.x, hook.y - 0.45, hook.z, 1.0))
		st.set_color(Color(0.34, 0.25, 0.17))
		_beam(st, base, top, 0.13)
		_beam(st, arm, tip, 0.06)
		_beam(st, base.lerp(top, 0.5), arm.lerp(tip, 0.7), 0.045)
		for i in 6:
			var turn := rng.randf_range(-1.3, 1.3)
			var reach := rng.randf_range(0.7, 2.6)
			var at := base + (side * sin(turn) - inward * cos(turn) * 0.7) * reach
			at.y = _level - 0.05
			st.set_color(Color(0.30, 0.27, 0.24) * rng.randf_range(0.75, 1.1))
			_stone(st, at, rng.randf_range(0.3, 1.05), rng)
		hooks.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 1.5), hook))
		notes.append(Color(rng.randf(), 0.95, rng.randf()))
		shore_lamps.append(hook + Vector3.DOWN * 0.45 + inward * 0.2)
	st.generate_normals()
	var skin := ShaderMaterial.new()
	skin.shader = SHORE
	skin.set_shader_parameter("level", _level)
	var shore := MeshInstance3D.new()
	shore.name = "Shore"
	shore.mesh = st.commit()
	shore.material_override = skin
	shore.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shore)
	_still.add(shore)


# A strip of wet stone and a thin line of light along the water's edge.
func _lay_shore() -> void:
	var banks := []
	banks.resize(Mesh.ARRAY_MAX)
	banks[Mesh.ARRAY_VERTEX] = _shore_strip["banks"]
	_add_rock("Banks", banks)
	var water: ShaderMaterial = _sheet.material_override
	water.set_shader_parameter("shore_map", ImageTexture.create_from_image(_shore_strip["shore"]))
	water.set_shader_parameter("shore_place", Shoreline.shore_place(_box))
	if _shore_strip["verts"].is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _shore_strip["verts"]
	arrays[Mesh.ARRAY_TEX_UV] = _shore_strip["marks"]
	var strip := ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var skin := ShaderMaterial.new()
	skin.shader = EDGE
	for word: String in ["lamp_map", "lamp_place", "shore_map", "shore_place"]:
		skin.set_shader_parameter(word, water.get_shader_parameter(word))
	var view := MeshInstance3D.new()
	view.name = "Edge"
	view.mesh = strip
	view.material_override = skin
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	var squares := {}
	for at: Vector3 in _shore_strip["verts"]:
		squares[Vector2i((Vector2(at.x, at.z) / LAP_EVERY_M).floor())] = at
	_laps = PackedVector3Array(squares.values())
	_lap = Anchor.make("still_lake")
	add_child(_lap)
	_lap.position = _laps[0]
	_shore_strip = {}


func _nearest_lap(ear: Vector3) -> Vector3:
	var best := _laps[0]
	for at in _laps:
		if at.distance_squared_to(ear) < best.distance_squared_to(ear):
			best = at
	return best


# The last wet place on the way out from the middle.
func _waterline(middle: Vector2, out: Vector2) -> Vector2:
	var wet := middle
	for i in 480:
		var at := middle + out * i * 0.25
		if not _box.has_point(at):
			break
		if float(_height.call(at)) < _level:
			wet = at
	return wet


static func _beam(st: SurfaceTool, from: Vector3, to: Vector3, half: float) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var over := side.cross(along)
	var ring := [side + over, over - side, -side - over, side - over]
	for k in 4:
		var a: Vector3 = ring[k] * half
		var b: Vector3 = ring[(k + 1) % 4] * half
		for corner: Vector3 in [from + a, to + a, to + b, from + a, to + b, from + b]:
			st.add_vertex(corner)
	for corner: int in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(to + ring[corner] * half)


# A boulder: a ball of 8 by 5 pushed in and out, wider than high, its foot in the water.
static func _stone(st: SurfaceTool, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	const ROUND := 8
	const HIGH := 5
	var shape := Vector3(rng.randf_range(0.9, 1.4), rng.randf_range(0.5, 0.85), rng.randf_range(0.8, 1.2)) * size
	var points: Array[PackedVector3Array] = []
	for j in HIGH + 1:
		var ring := PackedVector3Array()
		var lift := PI * (float(j) / HIGH - 0.5)
		var push := rng.randf_range(0.8, 1.15)
		for k in ROUND:
			var swell := push if j in [0, HIGH] else rng.randf_range(0.78, 1.18)
			ring.append(at + Vector3(cos(lift) * cos(TAU * k / ROUND), sin(lift), cos(lift) * sin(TAU * k / ROUND)) * shape * swell)
		points.append(ring)
	for j in HIGH:
		for k in ROUND:
			var n := (k + 1) % ROUND
			for corner: Vector3 in [points[j][k], points[j][n], points[j + 1][n], points[j][k], points[j + 1][n], points[j + 1][k]]:
				st.add_vertex(corner)


# Where a line is tied up, one hook every `span` metres along its way, none of them quite in line.
func _hooks(string: Dictionary, rng: RandomNumberGenerator) -> PackedVector3Array:
	var way: Array = string["way"]
	var hooks := PackedVector3Array()
	var carry := 0.0
	for i in range(1, way.size()):
		var a: Vector2 = way[i - 1]
		var b: Vector2 = way[i]
		var far := a.distance_to(b)
		while carry < far:
			var at := a.lerp(b, carry / far) + Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
			hooks.append(Vector3(at.x, _level + float(string["high"]) + rng.randf_range(-0.7, 0.9), at.y))
			carry += float(string["span"]) * rng.randf_range(0.8, 1.2)
		carry -= far
	return hooks


static func _rope(st: SurfaceTool, points: PackedVector3Array) -> void:
	for i in range(1, points.size()):
		var along := (points[i] - points[i - 1]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var over := side.cross(along)
		for k in 3:
			var edge := []
			for n in [k, k + 1]:
				edge.append((side * cos(TAU * n / 3.0) + over * sin(TAU * n / 3.0)))
			for corner: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_normal(edge[corner[1]])
				st.add_vertex(points[i - 1 + corner[0]] + edge[corner[1]] * 0.022)


# A jar in a wire cage, turned on a lathe. It hangs down from its hook at the origin.
static func _lamp_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := Color(0.06, 0.05, 0.045, 0.0)
	var glass := Color(1.0, 1.0, 1.0, 1.0)
	_lathe(st, [Vector2(0.008, 0.0), Vector2(0.008, -0.12)], iron)
	_lathe(st, [Vector2(0.0, -0.11), Vector2(0.05, -0.13), Vector2(0.085, -0.16), Vector2(0.085, -0.19)], iron)
	_lathe(st, [Vector2(0.075, -0.19), Vector2(0.115, -0.23), Vector2(0.12, -0.36), Vector2(0.10, -0.41)], glass)
	_lathe(st, [Vector2(0.105, -0.41), Vector2(0.105, -0.44), Vector2(0.0, -0.45)], iron)
	return st.commit()


static func _lathe(st: SurfaceTool, profile: Array, paint: Color) -> void:
	const SIDES := 9
	for i in range(1, profile.size()):
		var run: Vector2 = profile[i] - profile[i - 1]
		var lean := Vector2(-run.y, run.x).normalized()
		for k in SIDES:
			for corner: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var p: Vector2 = profile[i - 1 + corner[0]]
				var turn: float = TAU * (k + corner[1]) / SIDES
				st.set_color(paint)
				st.set_normal(Vector3(cos(turn) * lean.x, lean.y, sin(turn) * lean.x))
				st.add_vertex(Vector3(cos(turn) * p.x, p.y, sin(turn) * p.x))
