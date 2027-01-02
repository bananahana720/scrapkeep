# old map: only the rig's other start has one; this tool starts in the park (_boot_park)
extends "res://tools/look_walk.gd"

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "integer_division")

# What the lens draws though nobody can see it:
#   node scripts/look-walk.mjs <new folder> --stage=1 --census=4 [--overdraw] [--cover] [--at=...]
# At every stop of the walk, and at that many turns, it compares four lists: what the park shows, what lies in the
# lens's frustum, what leaves at least one pixel, and what the engine says it drew. census.json holds them.
# The pixel test paints each part in a colour of its own, solid parts first. Parts that let light through are painted
# after them, so one behind another counts as unseen: read those rows as "at most".
# --cover counts each view once more without what stands behind rock (rock_cover.gd) and names every part that had a
# pixel before and is gone then, with its pixels: "lost" has to stay empty but for specks.
# The park is built without drawing, and only the counted pictures are drawn. That is what makes it bearable without a
# graphics card.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const STEP := 4
const SIDE := 64
const STILL := 12
const SHIFT := 20011
# The engine goes on drawing a part for some pictures after it is hidden.
const PATIENCE := 14
const FULL := Vector2i(1920, 1080)
const SMALL := Vector2i(320, 180)
const PICTURE := Vector2i(960, 540)

var around := 4
var overdraw := false
var cover := false


func _tool_tag() -> String:
	return "unseen_census"


func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--census="):
			around = maxi(1, arg.get_slice("=", 1).to_int())
		elif arg == "--overdraw":
			overdraw = true
		elif arg == "--cover":
			cover = true
	super()


func _start() -> bool:
	seed(1)
	if not await _boot_park():
		return false
	if stage != 1:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain: RefCounted = game.ctx.terrain
	for i in WAIT_TICKS:
		if terrain.is_ready(stage) and terrain.rows_ready(stage):
			break
		await process_frame
	if not terrain.rows_ready(stage):
		_fail("the park never finished loading")
		return false
	terrain.finish_scatter(stage)
	game.presentation.park_props.finish()
	if is_instance_valid(game.ctx.destructibles):
		game.ctx.destructibles.finish_build()
	# The warm-up draws everything that may come later once, out of sight. It is no part of the park.
	var warm: Node = game.get_node_or_null("BakeWarm")
	if warm != null:
		warm.free()
	await _frames(SETTLE)
	return true


func _run() -> void:
	var began := Time.get_ticks_msec()
	if not await _start():
		return
	print("unseen_census: the park stands after %d s" % ((Time.get_ticks_msec() - began) / 1000))
	root.msaa_3d = Viewport.MSAA_DISABLED
	root.set_meta(&"fine", root.mesh_lod_threshold)
	var poses := []
	var parts := {}
	var spots := _spots(Parks.of(stage).map, game.ctx.terrain)
	for stop in spots.size():
		for turn in around:
			var spot := spots[stop]
			var point := Vector3(spot.x, game.ctx.terrain.height(spot.x, spot.z) + 0.95, spot.z)
			_go_on()
			await _place(point, Vector3.BACK.rotated(Vector3.UP, deg_to_rad(spot.y + 360.0 * turn / around)), STILL, -0.2)
			_hide_overlay()
			var pose := {"stop": stop, "turn": turn, "at": [point.x, point.y, point.z], "heading": spot.y}
			paused = true
			root.use_occlusion_culling = false
			_resize(self, SMALL)
			pose.merge(await _drawn(self))
			if overdraw:
				_resize(self, PICTURE)
				await _picture(self, out.path_join("plain-%02d-%d.png" % [stop, turn]))
				root.debug_draw = Viewport.DEBUG_DRAW_OVERDRAW
				await _picture(self, out.path_join("overdraw-%02d-%d.png" % [stop, turn]))
				root.debug_draw = Viewport.DEBUG_DRAW_DISABLED
			_resize(self, FULL)
			var seen := {}
			pose.merge(await _look(self, parts, seen))
			if cover:
				pose.cover = await _covered(seen)
			paused = false
			poses.append(pose)
			print("unseen_census: %s" % JSON.stringify(pose))
	var rows := parts.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.unseen_tris > b.unseen_tris)
	_write_json(out.path_join("census.json"), {"stage": stage, "drawn_by": DrawnBy.words(), "poses": poses, "parts": rows})
	print("look_walk: %d stops, %s" % [poses.size(), out])
	if stay > 0.0:
		await _serve(game.ctx.terrain)
	game.queue_free()
	await _frames(4)
	quit()


# The same view with the hiding on.
func _covered(seen: Dictionary) -> Dictionary:
	var lights := find_children_of(Light3D)
	var still := {}
	_resize(self, SMALL)
	for light: Light3D in lights:
		light.visible = false
	var sums := {}
	for on: bool in [false, true]:
		root.use_occlusion_culling = on
		await _draw(PATIENCE)
		sums["on" if on else "off"] = (await _drawn(self)).lens
	_resize(self, FULL)
	await _look(self, {}, still)
	root.use_occlusion_culling = false
	# Water, smoke and the ground keep their own colours, and a speck of them can look like a part's. Under other colours
	# it looks like another part's.
	var again := {}
	await _look(self, {}, again, SHIFT)
	for light: Light3D in lights:
		light.visible = true
	sums.lost = {}
	for key: String in seen:
		if not still.has(key) and again.has(key):
			sums.lost[key] = seen[key]
	return sums


func find_children_of(kind: Variant) -> Array:
	return root.find_children("*", "", true, false).filter(func(node: Node) -> bool: return is_instance_of(node, kind) and node.visible)


# The engine picks the step of detail by the width of the picture, so a small one would get coarser ones.
static func _resize(tree: SceneTree, size: Vector2i) -> void:
	tree.root.size = size
	tree.root.content_scale_size = size
	tree.root.mesh_lod_threshold = tree.root.get_meta(&"fine") * size.x / FULL.x


# Draws this many pictures; between them nothing is drawn.
static func _draw(pictures: int) -> void:
	RenderingServer.render_loop_enabled = true
	for i in pictures:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false


static func _picture(tree: SceneTree, path: String) -> void:
	await _draw(2)
	tree.root.get_texture().get_image().save_png(path)


static func _drawn(tree: SceneTree) -> Dictionary:
	await _draw(2)
	var sums := {}
	var view := tree.root.get_viewport_rid()
	for row: Array in [["lens", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE], ["shadow", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]]:
		sums[row[0]] = {
			"objects": RenderingServer.viewport_get_render_info(view, row[1], RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			"triangles": RenderingServer.viewport_get_render_info(view, row[1], RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			"draws": RenderingServer.viewport_get_render_info(view, row[1], RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)}
	return sums


static func _look(tree: SceneTree, parts: Dictionary, found := {}, shift := 0) -> Dictionary:
	var lens := tree.root.get_camera_3d()
	var planes := lens.get_frustum()
	var eye := lens.global_position
	var near := 2.0 * tan(deg_to_rad(lens.fov) * 0.5) * tree.root.size.x / tree.root.size.y
	var limit := tree.root.mesh_lod_threshold / tree.root.size.x
	var shown: Array[GeometryInstance3D] = []
	var solid := {}
	var hidden_total := 0
	for view: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		if not view.is_visible_in_tree() or view.get_viewport() != tree.root or view.layers & lens.cull_mask == 0:
			continue
		if view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or view.transparency >= 1.0:
			continue
		var mesh := mesh_of(view)
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var box := world_box(view)
		var away := _gap(box, eye)
		var far := eye.distance_to(box.get_center())
		if view.visibility_range_end > 0.0 and far > view.visibility_range_end + view.visibility_range_end_margin:
			continue
		if far < view.visibility_range_begin - view.visibility_range_begin_margin:
			continue
		var tris := triangles(mesh, away * near, _scale(view), limit)
		var copies := [1, 1]
		if view is MultiMeshInstance3D:
			copies = _copies(view, mesh, planes)
		var key := String(tree.root.get_path_to(view))
		if not parts.has(key):
			parts[key] = {"path": key, "group": _group(view), "size": [snappedf(box.size.x, 0.1), snappedf(box.size.y, 0.1), snappedf(box.size.z, 0.1)],
				"solid": is_solid(view, mesh), "surfaces": mesh.get_surface_count(), "shadow": view.cast_shadow != 0,
				"drawn": 0, "unseen": 0, "drawn_tris": 0, "unseen_tris": 0, "copies": copies[0], "copies_outside_tris": 0}
		if not inside(box, planes):
			hidden_total += 1
			continue
		var row: Dictionary = parts[key]
		row.drawn += 1
		row.drawn_tris += tris * copies[0]
		row.copies_outside_tris += tris * (copies[0] - copies[1])
		view.set_meta(&"census", tris * copies[0])
		view.set_meta(&"census_key", key)
		solid[view] = row.solid
		shown.append(view)
	var seen := await _pixels(tree, shown, solid, lens, shift)
	var sums := {"in_frustum": shown.size(), "outside": hidden_total, "unseen": 0, "counted_tris": 0, "unseen_tris": 0, "unseen_draws": 0, "counted_draws": 0}
	for view in shown:
		if not is_instance_valid(view):
			continue
		var row: Dictionary = parts[view.get_meta(&"census_key")]
		var tris: int = view.get_meta(&"census")
		view.remove_meta(&"census")
		sums.counted_tris += tris
		sums.counted_draws += row.surfaces
		if seen.has(view):
			found[view.get_meta(&"census_key")] = seen[view]
		else:
			row.unseen += 1
			row.unseen_tris += tris
			sums.unseen += 1
			sums.unseen_tris += tris
			sums.unseen_draws += row.surfaces
	return sums


# Every view that leaves a pixel, out of `shown`.
static func _pixels(tree: SceneTree, shown: Array[GeometryInstance3D], solid: Dictionary, lens: Camera3D, shift: int) -> Dictionary:
	var was := {"aa": tree.root.screen_space_aa, "env": lens.environment, "attributes": lens.attributes}
	var lights := tree.root.find_children("*", "Light3D", true, false).filter(func(light: Light3D) -> bool: return light.visible)
	for light: Light3D in lights:
		light.visible = false
	var plain := Environment.new()
	plain.background_mode = Environment.BG_COLOR
	plain.background_color = Color.BLACK
	tree.root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	lens.environment = plain
	lens.attributes = null
	var dressed := {}
	var at := {}
	var black := _paint(Color.BLACK)
	for i in shown.size():
		var view := shown[i]
		at[i + 1 + shift] = view
		dressed[view] = [view.material_override, view.material_overlay, view.transparency, view.visible]
		view.material_override = _paint(_colour(i + 1 + shift))
		view.material_overlay = null
		view.transparency = 0.0
	var found := {}
	# A glassy part has no children of its own that are solid, or they would go with it: it moves to an empty layer.
	var layers := {}
	for view in shown:
		if not solid[view]:
			layers[view] = view.layers
			PictureLayers.put(view, 1 << 19)
	lens.cull_mask &= ~(1 << 19)
	await _read(tree, at, found)
	for view: GeometryInstance3D in solid:
		if is_instance_valid(view) and solid[view]:
			view.material_override = black
	for view: GeometryInstance3D in layers:
		if is_instance_valid(view):
			PictureLayers.put(view, layers[view])
	await _read(tree, at, found)
	for view: GeometryInstance3D in dressed:
		if not is_instance_valid(view):
			continue
		view.material_override = dressed[view][0]
		view.material_overlay = dressed[view][1]
		view.transparency = dressed[view][2]
	lens.cull_mask |= 1 << 19
	for light: Light3D in lights:
		light.visible = true
	tree.root.screen_space_aa = was.aa
	lens.environment = was.env
	lens.attributes = was.attributes
	return found


static func _read(tree: SceneTree, at: Dictionary, found: Dictionary) -> void:
	await _draw(2)
	var picture := tree.root.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	var data := picture.get_data()
	var last := -1
	var since := 0
	data.append_array([255, 255, 255])
	for i in range(0, data.size(), 3):
		var id := ((data[i] + 2) / STEP) + ((data[i + 1] + 2) / STEP) * SIDE + ((data[i + 2] + 2) / STEP) * SIDE * SIDE
		if id != last:
			if at.has(last):
				found[at[last]] = int(found.get(at[last], 0)) + (i - since) / 3
			last = id
			since = i


static func _colour(id: int) -> Color:
	return Color8((id % SIDE) * STEP, (id / SIDE % SIDE) * STEP, (id / SIDE / SIDE) * STEP)


static func _paint(colour: Color) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.cull_mode = BaseMaterial3D.CULL_DISABLED
	made.disable_fog = true
	made.albedo_color = colour
	return made


static func mesh_of(view: GeometryInstance3D) -> Mesh:
	if view is MeshInstance3D:
		return view.mesh
	if view is MultiMeshInstance3D and view.multimesh != null:
		return view.multimesh.mesh
	return null


static func world_box(view: GeometryInstance3D) -> AABB:
	var box := view.get_aabb()
	if view.custom_aabb.has_volume():
		box = view.custom_aabb
	return (view.global_transform * box).grow(view.extra_cull_margin)


static func inside(box: AABB, planes: Array[Plane]) -> bool:
	for plane in planes:
		if plane.is_point_over(box.get_support(-plane.normal)):
			return false
	return true


static func _gap(box: AABB, eye: Vector3) -> float:
	return eye.distance_to(eye.clamp(box.position, box.end))


static func _scale(view: GeometryInstance3D) -> float:
	var size := view.global_basis.get_scale()
	return maxf(size.x, maxf(size.y, size.z))


# The engine's own rule: the coarsest step whose longest error stays under `limit` of the picture.
static func triangles(mesh: Mesh, away: float, size: float, limit: float) -> int:
	var total := 0
	for i in mesh.get_surface_count():
		var steps := _steps(mesh, i)
		var count: int = steps[0]
		for j in range(1, steps.size(), 2):
			if away <= 0.0 or steps[j] * size / away > limit:
				break
			count = steps[j + 1]
		total += count
	return total


static func _steps(mesh: Mesh, surface: int) -> Array:
	var key := StringName("census_%d" % surface)
	if mesh.has_meta(key):
		return mesh.get_meta(key)
	var row := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var corners: int = row.get("index_count", 0)
	if corners == 0:
		corners = row.get("vertex_count", 0)
	var steps := [corners / 3]
	for step: Dictionary in row.get("lods", []):
		var wide: int = 2 if int(row.vertex_count) <= 65536 else 4
		steps.append_array([step.edge_length, step.index_data.size() / wide / 3])
	mesh.set_meta(key, steps)
	return steps


# How many copies there are, and how many of them reach into the picture.
static func _copies(view: MultiMeshInstance3D, mesh: Mesh, planes: Array[Plane]) -> Array:
	var many := view.multimesh
	var count := many.visible_instance_count if many.visible_instance_count >= 0 else many.instance_count
	var box := mesh.get_aabb()
	var within := 0
	for i in count:
		if inside(view.global_transform * many.get_instance_transform(i) * box, planes):
			within += 1
	return [count, within]


static func is_solid(view: GeometryInstance3D, mesh: Mesh) -> bool:
	for i in mesh.get_surface_count():
		var paint: Material = view.material_override
		if paint == null and view is MeshInstance3D:
			paint = view.get_active_material(i)
		if paint == null:
			paint = mesh.surface_get_material(i)
		if paint is BaseMaterial3D and paint.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return false
		if paint is ShaderMaterial and paint.shader != null and _lets_through(paint.shader):
			return false
	return true


static func _lets_through(shader: Shader) -> bool:
	if not shader.has_meta(&"census_through"):
		shader.set_meta(&"census_through", RegEx.create_from_string("(?m)^[^/]*\\bALPHA\\b\\s*[*]?=").search(shader.code) != null)
	return shader.get_meta(&"census_through")


static func _group(view: Node) -> String:
	var names := PackedStringArray()
	var at := view
	while at != null and names.size() < 4 and at.name != &"root":
		names.insert(0, RegEx.create_from_string("[-_]?\\d+").sub(String(at.name), "#", true))
		at = at.get_parent()
	return "/".join(names)
