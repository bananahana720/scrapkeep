extends RefCounted
# What a pixel of the ground waits for. One start, one still view, every variant in turns, ROUNDS times.
# Started by the order "run <this file> [rounds] [frames]" of tools/look_walk.gd. Changes nothing on disk.
const WORLD := "res://assets/shaders/world_surface.gdshaderinc"


static func run(game: Node, _terrain: Variant, words: PackedStringArray) -> String:
	var tree := game.get_tree()
	var rounds := int(words[0]) if words.size() > 0 else 12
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
	var paint := FileAccess.get_file_as_string(WORLD)
	var read_ah := "textureGrad(world_ah, vec3(uv, layer), dx, dy)"
	var read_nr := "textureGrad(world_nr, vec3(uv, layer), dx, dy)"
	if not (paint.contains(read_ah) and paint.contains(read_nr) and as_is.code.contains("#include")):
		return "failed: the ground's paint is not written as this test expects"
	var coarse := paint.replace(read_ah, read_ah.replace("dx, dy", "dx * 64.0, dy * 64.0")).replace(read_nr, read_nr.replace("dx, dy", "dx * 64.0, dy * 64.0"))
	var unread := paint.replace(read_ah, "vec4(0.4, 0.3, 0.2, fract(uv.x))").replace(read_nr, "vec4(0.5, 0.5, 1.0, 0.9)")
	var flat := as_is.code.insert(as_is.code.rfind("}"), "\nALBEDO = vec3(0.4, 0.3, 0.2);\nstone_lean = vec3(0.0);\nstone_rougher = 0.0;\nAO = 1.0;\n")
	var inlined := func(text: String) -> String:
		return as_is.code.insert(as_is.code.find("#include"), text + "\n")
	var suns := tree.root.find_children("*", "DirectionalLight3D", true, false).filter(func(s: DirectionalLight3D) -> bool: return s.is_visible_in_tree())
	var key: Array = suns.filter(func(s: DirectionalLight3D) -> bool: return s.shadow_enabled)
	var fills: Array = suns.filter(func(s: DirectionalLight3D) -> bool: return not s.shadow_enabled)
	if key.is_empty():
		return "failed: no sun with a shadow is in this picture"
	var blends: bool = key[0].directional_shadow_blend_splits
	var blur: float = key[0].shadow_blur
	var quality: int = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")
	var msaa := tree.root.msaa_3d
	var screen_aa := tree.root.screen_space_aa
	var soften := func(how: int) -> void: RenderingServer.directional_soft_shadow_filter_set_quality(how)
	var blend := func(on: bool) -> void:
		for s: DirectionalLight3D in key:
			s.directional_shadow_blend_splits = on
	var wear := func(code: String) -> Callable:
		var shader := Shader.new()
		shader.code = code
		return func(on: bool) -> void: ground.set(&"shader_override", shader if on else as_is)
	var variants: Dictionary[String, Callable] = {
		"as it is": func(_on: bool) -> void: pass,
		"sun: one shadow ring read, not two": func(on: bool) -> void: blend.call(blends and not on),
		"sun: 8 soft reads a ring, not 16": func(on: bool) -> void: soften.call(3 if on else quality),
		"sun: 8 reads in one ring, blur 1.35": func(on: bool) -> void:
			soften.call(3 if on else quality)
			blend.call(blends and not on)
			for s: DirectionalLight3D in key:
				s.shadow_blur = 1.35 if on else blur,
		"sun: one hard read": func(on: bool) -> void:
			soften.call(0 if on else quality)
			blend.call(blends and not on),
		"no sun shadow at all": func(on: bool) -> void:
			for s: DirectionalLight3D in key:
				s.shadow_enabled = not on,
		"no fill lights": func(on: bool) -> void:
			for s: DirectionalLight3D in fills:
				s.visible = not on,
		"ground: scans from a tiny copy": wear.call(inlined.call(coarse)),
		"ground: scans not read": wear.call(inlined.call(unread)),
		"ground: one plain colour": wear.call(flat),
		"edges: 2 samples, not 4": func(on: bool) -> void: tree.root.msaa_3d = Viewport.MSAA_2X if on else msaa,
		"edges: 2 samples and SMAA": func(on: bool) -> void:
			tree.root.msaa_3d = Viewport.MSAA_2X if on else msaa
			tree.root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if on else screen_aa,
		"edges: SMAA alone": func(on: bool) -> void:
			tree.root.msaa_3d = Viewport.MSAA_DISABLED if on else msaa
			tree.root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if on else screen_aa,
		"no smooth edges": func(on: bool) -> void: tree.root.msaa_3d = Viewport.MSAA_DISABLED if on else msaa,
	}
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
	var lines := PackedStringArray(["%d rounds of %d frames, %s, by %s, shadow quality %d, blend %s, %d fill lights" % [rounds, frames, tree.root.size, "the card's clock" if clock else "the time from picture to picture", quality, blends, fills.size()]])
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
