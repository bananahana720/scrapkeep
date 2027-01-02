extends RefCounted

const Preset := preload("res://src/presentation/graphics_preset.gd")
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
# Cheaper ways to draw the whole picture. With "looks" in the target file each is timed in turns with what the game does.
const LOOKS := {
	"edges: off": {"msaa": Viewport.MSAA_DISABLED},
	"edges: 2 samples": {"msaa": Viewport.MSAA_2X},
	"edges: 2 samples and SMAA": {"msaa": Viewport.MSAA_2X, "screen_aa": Viewport.SCREEN_SPACE_AA_SMAA},
	"edges: SMAA alone": {"msaa": Viewport.MSAA_DISABLED, "screen_aa": Viewport.SCREEN_SPACE_AA_SMAA},
	"edges: FXAA alone": {"msaa": Viewport.MSAA_DISABLED, "screen_aa": Viewport.SCREEN_SPACE_AA_FXAA},
	"corner shade: off": {"ssao": false},
	"corner shade: low": {"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_LOW},
	"corner shade: very low": {"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW},
	"corner shade: low, one blur": {"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_LOW, "ssao_blur": 1},
	"sun shadows: off": {"sun": false},
	"sun shadows: medium edge": {"filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM},
	"sun shadows: low edge": {"filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW},
	"sun shadows: very low edge": {"filter": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW},
	"sun shadows: no blend": {"blend": false},
	# What each saves beside the others: they share work.
	"SMAA and low edge": {"msaa": Viewport.MSAA_DISABLED, "screen_aa": Viewport.SCREEN_SPACE_AA_SMAA, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW},
	"SMAA and no corner shade": {"msaa": Viewport.MSAA_DISABLED, "screen_aa": Viewport.SCREEN_SPACE_AA_SMAA, "ssao": false},
	"SMAA, low edge, no corner shade": {"msaa": Viewport.MSAA_DISABLED, "screen_aa": Viewport.SCREEN_SPACE_AA_SMAA, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssao": false},
}
const ROUNDS := 7
const FILTER := "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"
# A new edge for the sun's shadow throws away every finished drawing program, and a stand-in draws until the new ones are
# there. The engine only tells when it asks for one, so a look is timed once it has asked for none for this long.
const QUIET_MS := 1500
const QUIET_WITHIN_MS := 15000
const ASKED := [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
# What films() draws. "true" has more samples and four times the pixels: the picture every look tries to reach.
const FILMED := {
	"today": [],
	"true": [],
	"smaa": ["edges: SMAA alone"],
	"fxaa": ["edges: FXAA alone"],
	"lowsun": ["sun shadows: low edge"],
	"nocorner": ["corner shade: off"],
	"all": ["SMAA, low edge, no corner shade"],
}
const FILM_PICTURES := 8
const FILM_SPEED := 25.0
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
var _shining: Array = []
var _filter: int = ProjectSettings.get_setting(FILTER)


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


# The picture stands still. Each look is drawn in turns with today's, so what slows the whole computer slows both.
func compare() -> void:
	_tree.paused = true
	var _whole := await _count(CALM)
	var rows := {}
	for look: String in LOOKS:
		var old: Array[float] = []
		var new: Array[float] = []
		var saved: Array[float] = []
		var late := 0
		for turn in ROUNDS:
			# What slows down or speeds up all the while falls on both alike.
			for mine: bool in [false, true] if turn % 2 == 0 else [true, false]:
				var quiet := await _settle(_wear(LOOKS[look] if mine else {}))
				var asked := _asked()
				(new if mine else old).append(_time_of(await _count(_frames)))
				late += int(not quiet or _asked() != asked)
			saved.append(old[-1] - new[-1])
		rows[look] = {"old_ms": old, "new_ms": new, "saved_ms": _middle(saved), "saved_least_ms": saved[1], "saved_most_ms": saved[-2], "late": late}
		# What is known stays in the log if the run ends early.
		print("look %s: %s" % [look, JSON.stringify(rows[look])])
	var _quiet := await _settle(_wear({}))
	report.looks = rows


# The world stands still and the camera rolls past it at the speed of play, four ways, the same way for each look.
func films(folder: String) -> void:
	_tree.paused = true
	var eye := _tree.root.get_camera_3d()
	eye.top_level = true
	var home := eye.global_transform
	for look: String in FILMED:
		var worn := {}
		for part: String in FILMED[look]:
			worn.merge(LOOKS[part])
		if not await _settle(_wear(worn)):
			push_warning("frame_cost: %s was filmed with unfinished programs" % look)
		_tree.root.scaling_3d_scale = 2.0 if look == "true" else 1.0
		for way in HEADINGS:
			var turned := home.rotated_local(home.basis.inverse() * Vector3.UP, TAU * way / HEADINGS)
			var ahead := (-turned.basis.z * Vector3(1, 0, 1)).normalized() * FILM_SPEED / 60.0
			for picture in FILM_PICTURES:
				eye.global_transform = turned.translated(ahead * picture)
				for i in SETTLE if picture == 0 else 1:
					await RenderingServer.frame_post_draw
				var file := folder.path_join("film-%s-%d-%d.jpg" % [look, way, picture])
				if _tree.root.get_texture().get_image().save_jpg(file, 0.97) != OK:
					push_warning("frame_cost: %s was not kept" % file)
	var _quiet := await _settle(_wear({}))
	_tree.root.scaling_3d_scale = 1.0
	print("films are in %s, the camera rolled %.1f m each way" % [folder, eye.global_position.distance_to(home.origin)])
	eye.global_transform = home


# Without a clock for the graphics card the whole picture's time has to do.
static func _time_of(row: Dictionary) -> float:
	return row.gpu_ms + row.render_cpu_ms if row.gpu_ms > 0.0 else row.frame_ms


static func _asked() -> int:
	return ASKED.reduce(func(sum: int, what: RenderingServer.RenderingInfo) -> int: return sum + RenderingServer.get_rendering_info(what), 0)


# Waits until the picture is drawn with finished programs. Without new ones a few pictures are enough. False when the
# engine never stopped asking.
func _settle(anew: bool) -> bool:
	var asked := _asked()
	for i in SETTLE:
		await RenderingServer.frame_post_draw
	if not anew and _asked() == asked:
		return true
	var begun := Time.get_ticks_msec()
	var last := begun
	while Time.get_ticks_msec() - last < QUIET_MS and Time.get_ticks_msec() - begun < QUIET_WITHIN_MS:
		await RenderingServer.frame_post_draw
		if _asked() != asked:
			asked = _asked()
			last = Time.get_ticks_msec()
	return Time.get_ticks_msec() - last >= QUIET_MS


# What is not named is as the game's high setting has it. True when all programs are made anew.
func _wear(look: Dictionary) -> bool:
	var high: Dictionary = Preset.HIGH
	_tree.root.msaa_3d = look.get("msaa", high.msaa)
	_tree.root.screen_space_aa = look.get("screen_aa", Viewport.SCREEN_SPACE_AA_DISABLED)
	for holder: WorldEnvironment in _tree.root.find_children("*", "WorldEnvironment", true, false):
		holder.environment.ssao_enabled = look.get("ssao", high.ssao)
	RenderingServer.environment_set_ssao_quality(look.get("ssao_quality", high.ssao_quality), true, 0.5, look.get("ssao_blur", 2), 50.0, 300.0)
	var filter: int = look.get("filter", ProjectSettings.get_setting(FILTER))
	var anew := filter != _filter
	if anew:
		_filter = filter
		RenderingServer.directional_soft_shadow_filter_set_quality(filter)
	if _shining.is_empty():
		_shining = _suns()
	for sun: DirectionalLight3D in _shining:
		sun.shadow_enabled = look.get("sun", true)
		sun.directional_shadow_blend_splits = look.get("blend", true)
	return anew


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
	var asked := _counted()
	for i in frames:
		await RenderingServer.frame_post_draw
		var seen := _drawn()
		var now := _counted()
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
func _counted() -> PackedInt64Array:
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
