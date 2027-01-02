extends RefCounted
# Which sums of the ground's paint are dear. One start, one still view, every variant in turns, ROUNDS times.
# Started by the order "run <this file> [rounds] [frames] [folder for pictures]" of tools/look_walk.gd. Changes nothing on disk.
const PATCH := "res://assets/shaders/world_patch.gdshaderinc"
const CELLS := 512


static func run(game: Node, _terrain: Variant, words: PackedStringArray) -> String:
	var tree := game.get_tree()
	var rounds := int(words[0]) if words.size() > 0 else 24
	var frames := int(words[1]) if words.size() > 1 else 30
	var ground: Object = null
	for node in tree.root.find_children("*", "", true, false):
		if node.is_class("Terrain3D") and (node as Node3D).is_visible_in_tree():
			var paint_of: Object = node.get(&"material")
			if paint_of.get(&"shader_override_enabled"):
				ground = paint_of
	if ground == null:
		return "failed: no painted ground is in this picture"
	var as_is: Shader = ground.get(&"shader_override")
	var patch := FileAccess.get_file_as_string(PATCH)
	var from := patch.find("float world_patch(vec2 p)")
	var to := patch.find("#endif", from)
	if from < 0 or to < 0 or not as_is.code.contains("#include"):
		return "failed: the ground's paint is not written as this test expects"
	var patched := func(body: String) -> String:
		return patch.substr(0, from) + body + "\n" + patch.substr(to)
	var fetched: String = patched.call("""uniform sampler2D patch_cells : filter_linear, repeat_enable;
float world_patch(vec2 p) {
	vec2 cell = floor(p);
	return textureLod(patch_cells, (cell + 0.5 + smoothstep(vec2(0.0), vec2(1.0), p - cell)) / %d.0, 0.0).r;
}
""" % CELLS)
	var still: String = patched.call("float world_patch(vec2 p) {\n\treturn 0.5;\n}\n")
	var inlined := func(text: String) -> String:
		return as_is.code.insert(as_is.code.find("#include"), text + "\n")
	var cells := ImageTexture.create_from_image(grain())
	var wear := func(code: String) -> Callable:
		var shader := Shader.new()
		shader.code = code
		return func(on: bool) -> void:
			ground.set(&"shader_override", shader if on else as_is)
			var paint: RID = ground.call(&"get_material_rid")
			RenderingServer.material_set_param(paint, &"patch_cells", cells.get_rid())
	var variants: Dictionary[String, Callable] = {
		"as it is": func(_on: bool) -> void: pass,
		"as it is, once more": func(_on: bool) -> void: pass,
		"soft patches read from a small picture": wear.call(inlined.call(fetched)),
		"soft patches left out": wear.call(inlined.call(still)),
	}
	var was_paused := tree.paused
	var pace := Engine.max_fps
	var in_step := DisplayServer.window_get_vsync_mode()
	tree.paused = true
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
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
				var _more := times.append((now - last) / 1000.0)
				last = now
			times.sort()
			if turn > 0:
				var so_far: PackedFloat64Array = took.get(title, PackedFloat64Array())
				var _one_more := so_far.append(times[floori(times.size() * 0.5)])
				took[title] = so_far
			elif words.size() > 2:
				var _saved := tree.root.get_texture().get_image().save_png("%s/%02d.png" % [words[2], variants.keys().find(title)])
			set_up.call(false)
	tree.paused = was_paused
	Engine.max_fps = pace
	DisplayServer.window_set_vsync_mode(in_step)
	var lines := PackedStringArray(["%d rounds of %d frames, %s, by the time from picture to picture" % [rounds, frames, tree.root.size]])
	for title: String in variants:
		var less := PackedFloat64Array()
		for turn in rounds:
			var _saved_ms := less.append(took["as it is"][turn] - took[title][turn])
		less.sort()
		var whole := took[title].duplicate()
		whole.sort()
		var _line := lines.append("%-40s %7.2f ms   saves %6.2f   middle half %6.2f to %6.2f" % [title, whole[floori(rounds * 0.5)], less[floori(rounds * 0.5)], less[floori(rounds * 0.25)], less[floori(rounds * 0.75)]])
	return "\n".join(lines)


# world_grain() of every cell from -CELLS / 2 up to CELLS / 2, so that near the middle of a park the patches stay where they are.
static func grain() -> Image:
	var picture := Image.create(CELLS, CELLS, false, Image.FORMAT_RF)
	for y in CELLS:
		for x in CELLS:
			var cell := Vector2(x if x < CELLS / 2 else x - CELLS, y if y < CELLS / 2 else y - CELLS)
			var v := Vector3(fposmod(cell.x * 0.1031, 1.0), fposmod(cell.y * 0.1030, 1.0), fposmod(cell.x * 0.0973, 1.0))
			var more := v.dot(Vector3(v.y, v.z, v.x) + Vector3.ONE * 33.33)
			v += Vector3.ONE * more
			picture.set_pixel(x, y, Color(fposmod((v.x + v.y) * v.z, 1.0), 0.0, 0.0))
	picture.convert(Image.FORMAT_R8)
	return picture
