extends RefCounted
# What the depth in a wall of bedded rock waits for. One start, one still view, every variant in turns.
# Started by the order "run <this file> [rounds] [frames]" of tools/look_walk.gd. Changes nothing on disk.
# A variant that leaves something out shows a wrong wall. It is there for its time alone.
const FOLDER := "res://assets/shaders/"
const WALL := "res://assets/park/spillway_wall.gdshader"
const CLIFF := "res://assets/park/cliff_rock.gdshader"
# What is changed in the shader: pairs of a text and what stands there instead.
const WALK := "i < count && gap > 0.0"
const TRY := "} else if (gap < 0.0) {"
const LEAN := "vec2 slope = vec2(depth_below(there + vec2(reach, 0.0), site), depth_below(there + vec2(0.0, reach), site)) - here;"
const SUN := "if (up > 0.02 && here > 0.002) {"
const BED := "textureLod(world_bedding, vec2(site.phase - off.y / world_beds.x, 0.25), 0.0).a"
const SCAN := "textureLod(world_ah, vec3(uv, layer), blur).a"
const CHANGES: Dictionary[String, Array] = {
	"depth not in the shader at all": ["#define ROCK_DEPTH", "void depth_shade(float _sun, float _open, inout float _ao, inout float _more) {}"],
	"depth switched off": ["if (share <= 0.0) {", "if (share <= 2.0) {"],
	"no walk into the wall": [WALK, "false"],
	"no second try": [TRY, "} else if (false) {"],
	"no lean of the relief": [LEAN, "vec2 slope = vec2(0.0);"],
	"no look for the sun": [SUN, "if (false) {"],
	"looks: layers not read": [BED, "fract(site.phase - off.y)"],
	"looks: stone from a tiny copy": [SCAN, "textureLod(world_ah, vec3(uv, layer), 7.0).a"],
	"looks: stone not read": [SCAN, "fract(uv.x * 3.0)"],
	"looks: nothing read": [BED, "fract(site.phase - off.y)", SCAN, "fract(uv.x * 3.0)"],
}


static func run(game: Node, _terrain: Variant, words: PackedStringArray) -> String:
	var tree := game.get_tree()
	var rounds := int(words[0]) if words.size() > 0 else 12
	var frames := int(words[1]) if words.size() > 1 else 30
	var variants: Dictionary[String, Callable] = {"as it is": func(_on: bool) -> void: pass}
	var swaps: Dictionary[String, Array] = {}
	for path: String in [WALL, CLIFF]:
		var worn := _worn(tree.root, path)
		if worn.is_empty():
			continue
		var as_is := worn[0].shader
		var whole := _whole(as_is.code)
		for title: String in CHANGES:
			var code := whole
			var change := CHANGES[title]
			for i in range(0, change.size(), 2):
				if not code.contains(change[i]):
					return "failed: %s no longer says '%s', for '%s'" % [path, change[i], title]
				code = code.replace(change[i], change[i + 1])
			var shader := Shader.new()
			shader.code = code
			var rows: Array = swaps.get_or_add(title, [])
			rows.append([worn, as_is, shader])
	if swaps.is_empty():
		return "failed: no wall with depth is in this park"
	for title: String in swaps:
		var rows := swaps[title]
		variants[title] = func(on: bool) -> void:
			for row: Array in rows:
				for mat: ShaderMaterial in row[0]:
					mat.shader = row[2] if on else row[1]
	var was_paused := tree.paused
	var pace := Engine.max_fps
	var in_step := DisplayServer.window_get_vsync_mode()
	tree.paused = true
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	# Some cards offer no clock of their own, as on a Mac. There the time runs from picture to picture.
	for i in 6:
		await RenderingServer.frame_post_draw
	var clock := RenderingServer.viewport_get_measured_render_time_gpu(view) > 0.0
	var took: Dictionary[String, PackedFloat64Array] = {}
	# A new look is first drawn by a slow stand-in until its own shader is ready. Round 0 only waits for that.
	for turn in rounds + 1:
		for title: String in variants:
			var set_up := variants[title]
			set_up.call(true)
			for i in (mini(90, 30 * frames) if turn == 0 else 8):
				await RenderingServer.frame_post_draw
			var times := PackedFloat64Array()
			var last := Time.get_ticks_usec()
			for i in frames:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				var _more := times.append(RenderingServer.viewport_get_measured_render_time_gpu(view) if clock else (now - last) / 1000.0)
				last = now
			times.sort()
			if turn > 0:
				var so_far: PackedFloat64Array = took.get(title, PackedFloat64Array())
				var _one_more := so_far.append(_at(times, 0.5))
				took[title] = so_far
			elif words.size() > 2:
				var _saved := tree.root.get_texture().get_image().save_png("%s/%02d.png" % [words[2], variants.keys().find(title)])
			set_up.call(false)
	RenderingServer.viewport_set_measure_render_time(view, false)
	tree.paused = was_paused
	Engine.max_fps = pace
	DisplayServer.window_set_vsync_mode(in_step)
	var lines := PackedStringArray(["%d rounds of %d frames, %s, by %s" % [rounds, frames, tree.root.size, "the card's clock" if clock else "the time from picture to picture"]])
	for title: String in variants:
		var less := PackedFloat64Array()
		for turn in rounds:
			var _saved_ms := less.append(took["as it is"][turn] - took[title][turn])
		less.sort()
		var whole := took[title].duplicate()
		whole.sort()
		var _line := lines.append("%-38s %7.2f ms   saves %6.2f   middle half %6.2f to %6.2f" % [title, _at(whole, 0.5), _at(less, 0.5), _at(less, 0.25), _at(less, 0.75)])
	return "\n".join(lines)


static func _at(sorted: PackedFloat64Array, part: float) -> float:
	return sorted[floori(sorted.size() * part)]


static func _worn(root: Node, path: String) -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	for view: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var worn: Array[Material] = [view.material_override]
		var mesh: Mesh = null
		if view is MeshInstance3D:
			mesh = (view as MeshInstance3D).mesh
		elif view is MultiMeshInstance3D and (view as MultiMeshInstance3D).multimesh != null:
			mesh = (view as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				worn.append((view as MeshInstance3D).get_active_material(i) if view is MeshInstance3D else mesh.surface_get_material(i))
		for mat: Material in worn:
			var drawn := mat as ShaderMaterial
			if drawn != null and drawn.shader != null and drawn.shader.resource_path == path and drawn not in found:
				found.append(drawn)
	return found


# The shader with the paint of the rock and its depth written into it, where they can be changed.
static func _whole(code: String) -> String:
	for file: String in ["world_surface", "rock_depth", "surface_depth"]:
		var line := '#include "%s%s.gdshaderinc"' % [FOLDER, file]
		code = code.replace(line, FileAccess.get_file_as_string(FOLDER + file + ".gdshaderinc"))
	return code
