extends RefCounted

const Game := preload("res://src/game.gd")
const Terrain := preload("res://src/world/terrain.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")

# What each group of things adds to one picture. The picture stands still, one group at a time is left out of it, and
# what the engine then counts less is that group's cost: draw calls and triangles after culling and far levels, apart
# for the picture itself and for its shadows. Only the drawing is switched, no node changes and no game code runs.
# Counts are true on every machine, but for one gap: of a batch whose mesh has far levels the engine counts one copy.
# The counting driver sees them all: "card_triangles" is everything it was asked for in one picture, every pass.
# Times mean something only on a graphics card.

const VISIBLE := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
const SHADOW := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
const CANVAS := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS
# Branches that are not props.
const GROUPS := {"FarLand": "terrain", "Flora": "plants", "Cottonwoods": "plants", "GroundScatter": "plants",
	"CombatEffects": "effects", "Vfx": "effects", "GrappleRig": "ball and pilot"}
const HEADINGS := 4
const EASE_TICKS := 45
const CALM := 20
# The times of a picture arrive up to three pictures later. Its counts are there at once.
const SETTLE := 3
# The shadows of some lamps are drawn again only in some pictures, also while the game is held. So a part is counted over
# several pictures and the fewest count; what comes and goes stands in "blinking_triangles" of the whole.
const COUNTED := 4
const ATTEMPTS := 4
const KEYS := ["card_draws", "card_triangles", "draws", "triangles", "shadow_draws", "shadow_triangles", "canvas_draws",
	"gpu_ms", "render_cpu_ms", "frame_ms"]

var report := {}
# Keeps the camera's heading against everything that turns it.
var held := false
var _heading := Vector3.ZERO
var _tree: SceneTree
var _game: Game
var _stage: int
var _frames: int
var _viewport: RID
var _dearest: Array[Dictionary] = []


func _init(tree: SceneTree, game: Game, stage: int, frames: int) -> void:
	_tree = tree
	_game = game
	_stage = stage
	_frames = maxi(frames, 1)
	_viewport = tree.root.get_viewport_rid()
	var _error := tree.physics_frame.connect(_hold)


func _hold() -> void:
	if held and not _tree.paused and _heading != Vector3.ZERO:
		var camera: ChaseCamera = _game.camera
		camera.snap(_heading)


# Looks round at each stop with the game's own camera. Two pictures are taken apart later: the one with the most draw
# calls, where it stays, and the one with the most triangles.
func survey(stops: Dictionary, ahead: Vector3) -> void:
	var views: Array[Dictionary] = []
	for stop: String in stops:
		for turn in HEADINGS:
			var heading := ahead.rotated(Vector3.UP, TAU * turn / HEADINGS)
			await _stand(stops[stop], heading)
			var row := await _count(1)
			row.merge({"stop": stop, "turn": roundi(360.0 / HEADINGS * turn), "at": stops[stop], "heading": heading})
			views.append(row)
	_dearest = [_most(views, "draws"), _most(views, "triangles")]
	if _dearest[0] == _dearest[1]:
		_dearest.pop_back()
	await _stand(_dearest[0].at, _dearest[0].heading)
	report.views = views.map(func(row: Dictionary) -> Dictionary: return _plain(row))


func take_apart() -> void:
	var pictures: Array[Dictionary] = []
	if _dearest.is_empty():
		pictures.append(await _picture())
	for i in _dearest.size():
		if i > 0:
			_tree.paused = false
			await _stand(_dearest[i].at, _dearest[i].heading)
		var row := await _picture()
		row.merge({"stop": _dearest[i].stop, "turn": _dearest[i].turn})
		pictures.append(row)
	report.pictures = pictures


func _picture() -> Dictionary:
	_tree.paused = true
	var eye := _tree.root.get_camera_3d().global_transform
	await _count(CALM)
	var whole := await _count(maxi(_frames, COUNTED))
	var first := whole
	var parts := _parts()
	var rows := {}
	for key: String in parts:
		# Some things live on while the game is held. A part counts only between two whole pictures that agree.
		var views: Array = parts[key]
		var row := {}
		for attempt in ATTEMPTS:
			_show(views, false)
			row = _less(whole, await _count(maxi(_frames, COUNTED)))
			_show(views, true)
			var again := await _count(maxi(_frames, COUNTED))
			row.unsteady = not _agree(whole, again)
			whole = again
			if not row.unsteady:
				break
		row.things = views.size()
		rows[key] = row
	var passes := {"shadows of the sun": await _without(_suns(), "shadow_enabled", false, whole),
		"shadows of lamps": await _without([_tree.root], "positional_shadow_atlas_size", 0, whole)}
	if _frames > 1:
		# What a whole pass takes only shows in milliseconds. Half the width and height is a quarter of the pixels: what
		# that saves hangs on the pixels, and what stays hangs on the triangles and the draw calls.
		var air := _tree.root.find_children("*", "WorldEnvironment", true, false).map(
			func(holder: WorldEnvironment) -> Environment: return holder.environment)
		passes["soft corner shade"] = await _without(air, "ssao_enabled", false, whole)
		passes["glow"] = await _without(air, "glow_enabled", false, whole)
		passes["fog"] = await _without(air, "fog_enabled", false, whole)
		passes["smooth edges"] = await _without([_tree.root], "msaa_3d", Viewport.MSAA_DISABLED, whole)
		passes["three pixels in four"] = await _without([_tree.root], "scaling_3d_scale", 0.5, whole)
	# The same picture again at the end: how far it moved by itself is how far a small cost can be trusted.
	return {"eye": "%.1v" % eye.origin, "looks": "%.2v" % -eye.basis.z, "whole": first, "parts": rows, "passes": passes, "drift": _less(first, await _count(maxi(_frames, COUNTED)))}


func _suns() -> Array:
	return _tree.root.find_children("*", "DirectionalLight3D", true, false).filter(
		func(sun: DirectionalLight3D) -> bool: return sun.shadow_enabled and sun.is_visible_in_tree())


func _without(holders: Array, property: String, off: Variant, whole: Dictionary) -> Dictionary:
	var before := holders.map(func(holder: Object) -> Variant: return holder.get(property))
	for holder: Object in holders:
		holder.set(property, off)
	var row := _less(whole, await _count(maxi(_frames, COUNTED)))
	for i in holders.size():
		var holder: Object = holders[i]
		holder.set(property, before[i])
	return row


func _stand(at: Vector3, heading: Vector3) -> void:
	var ball: PlayerBall = _game.player
	var camera: ChaseCamera = _game.camera
	ball.reset_to(at)
	camera.snap(heading)
	_heading = heading
	for tick in EASE_TICKS:
		await _tree.physics_frame


static func _most(views: Array[Dictionary], what: String) -> Dictionary:
	var most := views[0]
	for row in views:
		if _asks(row, what) > _asks(most, what):
			most = row
	return most


static func _asks(row: Dictionary, what: String) -> int:
	return row["card_" + what] if row["card_" + what] > 0 else row[what] + row["shadow_" + what]


static func _agree(one: Dictionary, other: Dictionary) -> bool:
	return one.draws == other.draws and one.triangles == other.triangles and one.shadow_draws == other.shadow_draws \
			and one.shadow_triangles == other.shadow_triangles and one.card_triangles == other.card_triangles


static func _plain(row: Dictionary) -> Dictionary:
	return {"stop": row.stop, "turn": row.turn}.merged(_less(row, {}))


static func _less(whole: Dictionary, without: Dictionary) -> Dictionary:
	var row := {}
	for key: String in KEYS:
		row[key] = whole[key] - without.get(key, 0)
	return row


func _count(frames: int) -> Dictionary:
	for i in SETTLE if frames > 1 else 1:
		await RenderingServer.frame_post_draw
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var all: Array[float] = []
	var fewest := {}
	var most := 0
	var before := Time.get_ticks_usec()
	var asked := _asked()
	for i in frames:
		await RenderingServer.frame_post_draw
		var seen := _drawn()
		var now := _asked()
		seen.card_draws = now[0] - asked[0]
		seen.card_triangles = now[1] - asked[1]
		asked = now
		most = maxi(most, seen.shadow_triangles)
		for key: String in seen:
			fewest[key] = mini(seen[key], fewest.get(key, seen[key]))
		all.append((Time.get_ticks_usec() - before) / 1000.0)
		before = Time.get_ticks_usec()
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_viewport))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(_viewport))
	return fewest.merged({"blinking_triangles": most - fewest.shadow_triangles, "gpu_ms": _middle(gpu),
		"render_cpu_ms": _middle(cpu), "frame_ms": _middle(all)})


static func _middle(times: Array[float]) -> float:
	times.sort()
	return times[times.size() >> 1]


func _drawn() -> Dictionary:
	return {"draws": _info(VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"triangles": _info(VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_draws": _info(SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_triangles": _info(SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"canvas_draws": _info(CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)}


# Draws and triangles the counting driver was asked for since the start. Nothing without it.
func _asked() -> PackedInt64Array:
	var path := OS.get_environment("COUNT_DRAWN")
	return PackedInt64Array([0, 0]) if path == "" else FileAccess.get_file_as_bytes(path).to_int64_array()


func _info(type: int, what: int) -> int:
	return RenderingServer.viewport_get_render_info(_viewport, type, what)


static func _show(views: Array, on: bool) -> void:
	# Something may leave the game meanwhile.
	for view: GeometryInstance3D in views.filter(is_instance_valid):
		RenderingServer.instance_set_visible(view.get_instance(), on)


func _parts() -> Dictionary:
	var parts := {}
	for view: GeometryInstance3D in _tree.root.find_children("*", "GeometryInstance3D", true, false):
		if not view.is_visible_in_tree():
			continue
		var key := _part_of(view)
		parts[key] = parts.get(key, []) + [view]
	return parts


# "group/part". The part is named after the branch of the tree it hangs on.
func _part_of(view: Node) -> String:
	var line: Array[Node] = [view]
	while line[0].get_parent() != null and line[0].get_parent() != _game and line[0].get_parent() != _tree.root:
		line.push_front(line[0].get_parent())
	if line.any(func(node: Node) -> bool: return node.is_in_group("enemy")):
		return "machines/enemies"
	if line.any(func(node: Node) -> bool: return node.is_in_group("telegraph")):
		return "effects/danger marks"
	if view is GPUParticles3D or view is CPUParticles3D:
		return "effects/particles"
	var terrain: Terrain = _game.ctx.terrain
	var ground: Node = terrain.park_ground(_stage)
	if ground in line:
		return "terrain/%s" % _name_of(line[mini(line.find(ground) + 1, line.size() - 1)])
	var branch := line[0]
	if branch == _game.player or branch == _game.camera:
		return "ball and pilot/ball"
	if branch in [_game.presentation, _game.world, terrain.geometry_root(_stage)] and line.size() > 1:
		branch = line[1]
	var part := _name_of(branch)
	return "%s/%s" % [GROUPS.get(part, "props"), part]


# Names the engine makes up differ from start to start.
static func _name_of(node: Node) -> String:
	var script: Script = node.get_script()
	if not String(node.name).begins_with("@"):
		return String(node.name).rstrip("0123456789_")
	return script.resource_path.get_file().get_basename() if script != null else node.get_class()
