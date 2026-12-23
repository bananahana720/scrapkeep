extends SceneTree

# Draws a body across the end of its ink line's fade and counts dark points outside the body: a corner of the line that
# is thrown away in the wrong place stretches a black bar over the picture. Needs a display (gamescope --backend headless).
#   godot --resolution 960x540 --disable-vsync --path sketches/core-loop --script res://tools/ink_fade_check.gd -- [--out=/abs/folder]
# FADE   one line for each role and distance: dark points outside with the line as it is, and with a planted fixed spot.
# NEAR   a pilot's shell with its window at 6 m, the line as it is against the planted one: points that differ (0 = the same).
# COST   time of the graphics card for 40 enemies beyond the fade and across it, as is and planted in turns.
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")

const GOOD := "POSITION.z = -2.0 * POSITION.w;"
const PLANTED := "POSITION = vec4(2.0, 2.0, 2.0, 1.0);"
const BODIES := {"warden": "res://assets/models/warden_mind.glb", "enemy": "res://assets/models/world_one/enemy_chaser.glb",
	"boss": "res://assets/models/bosses/brindle_admiral.glb"}
const DARK := 0.35
const FRAMES := 18
const BLOCKS := 24

var _lens := Camera3D.new()
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ink_fade_check: needs a display")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color.WHITE
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	root.add_child(sky)
	_lens.far = 1000.0
	_lens.fov = 60.0
	root.add_child(_lens)
	_lens.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var bad := 0
	for role: String in BODIES:
		bad += await _fade(role, _body(role), InkOutline.fade_range(role).y)
	var hook := HeroAssets.new()
	hook.ctx = {"tuning": Look.new()}
	root.add_child(hook)
	var ball := Node3D.new()
	root.add_child(ball)
	hook.fit_shell_into(ball, HeroAssets.SHELLS.keys()[0], "", 1, {})
	bad += await _fade("pilot", ball, InkOutline.fade_range("pilot").y)
	bad += await _near(ball)
	ball.free()
	await _cost()
	print("ink_fade_check: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(0 if bad == 0 else 1)


func _body(role: String) -> Node3D:
	var body := (load(BODIES[role]) as PackedScene).instantiate() as Node3D
	root.add_child(body)
	BakeLook.dress(body)
	InkOutline.apply(body, role)
	return body


func _box(body: Node3D) -> AABB:
	var box := AABB()
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if view.mesh != null and view.is_visible_in_tree():
			var part: AABB = view.global_transform * view.get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
	return box


# Every ink shader a body draws with.
func _inks(body: Node) -> Array[Shader]:
	var out: Array[Shader] = []
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i)
			while mat != null:
				if mat.has_meta("ink_role") and not (mat as ShaderMaterial).shader in out:
					out.append((mat as ShaderMaterial).shader)
				mat = mat.next_pass
	return out


func _plant(shaders: Array[Shader], on: bool) -> void:
	for shader in shaders:
		shader.code = _with(shader.code, on)


func _with(code: String, planted: bool) -> String:
	var head := code.get_slice("else if (w <= 0.0) {", 0)
	var tail := code.substr(head.length())
	return head + (tail.replace(GOOD, PLANTED) if planted else tail.replace(PLANTED, GOOD))


func _shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _look(box: AABB, away: float) -> void:
	_lens.global_position = box.get_center() + Vector3(0.45, 0.2, 1.0).normalized() * away
	_lens.look_at(box.get_center())


func _outside(img: Image, box: AABB) -> int:
	# The lens answers in the window's own units, which the project may stretch: bring them to the picture's points.
	var unit := Vector2(img.get_size()) / root.get_visible_rect().size
	var own := Rect2(_lens.unproject_position(box.get_center()) * unit, Vector2.ZERO)
	for i in 8:
		own = own.expand(_lens.unproject_position(box.get_endpoint(i)) * unit)
	own = own.grow(6.0)
	var dark := 0
	for y in img.get_height():
		for x in img.get_width():
			if not own.has_point(Vector2(x, y)) and img.get_pixel(x, y).get_luminance() < DARK:
				dark += 1
	return dark


func _fade(role: String, body: Node3D, edge: float) -> int:
	var box := _box(body)
	var half := box.size.length() * 0.5
	var shaders := _inks(body)
	var bad := 0
	var seen := 0
	for step: float in [-2.0, -0.6, -0.3, 0.0, 0.3, 0.6, 2.0]:
		_look(box, edge + step * half)
		var as_is := await _shot()
		var outside := _outside(as_is, box)
		_plant(shaders, true)
		var planted := await _shot()
		var stray := _outside(planted, box)
		_plant(shaders, false)
		print("FADE %s at %.1f m (end %.0f, half a body %.1f): outside %d, planted %d" % [role, edge + step * half, edge, half, outside, stray])
		if _out != "" and stray > 0:
			as_is.save_png(_out.path_join("%s_%+.1f_as_is.png" % [role, step]))
			planted.save_png(_out.path_join("%s_%+.1f_planted.png" % [role, step]))
		bad += int(outside > 0)
		seen += stray
	if seen == 0:
		print("FADE %s: the planted spot never showed, so this body proves nothing" % role)
		bad += 1
	if role != "pilot":
		body.free()
	return bad


func _near(ball: Node3D) -> int:
	_look(_box(ball), 6.0)
	var shaders := _inks(ball)
	var as_is := await _shot()
	var again := await _shot()
	_plant(shaders, true)
	var planted := await _shot()
	_plant(shaders, false)
	var differ := _differ(as_is, planted)
	print("NEAR pilot: %d ink shaders, %d points differ, %d between two pictures of the same" % [shaders.size(), differ, _differ(as_is, again)])
	if _out != "":
		as_is.save_png(_out.path_join("near_as_is.png"))
		planted.save_png(_out.path_join("near_planted.png"))
	return int(differ > _differ(as_is, again) or shaders.size() < 2)


func _differ(a: Image, b: Image) -> int:
	var count := 0
	for y in a.get_height():
		for x in a.get_width():
			count += int(a.get_pixel(x, y) != b.get_pixel(x, y))
	return count


func _cost() -> void:
	var crowd := Node3D.new()
	root.add_child(crowd)
	for i in 40:
		var body := _body("enemy")
		body.reparent(crowd)
		body.position = Vector3((i % 10 - 4.5) * 8.0, 0.0, -(i / 10) * 8.0)
	# Two ready shaders change places every few frames, so that other work on the same card falls on both alike.
	var pairs := []
	for shader in _inks(crowd):
		var planted := Shader.new()
		planted.code = _with(shader.code, true)
		pairs.append([shader, planted, _wearing(crowd, shader)])
	for place: Array in [["beyond", 160.0], ["across", 133.0]]:
		_lens.global_position = Vector3(0, 6, place[1])
		_lens.rotation = Vector3.ZERO
		var medians := [[], []]
		for block in BLOCKS:
			for side: int in [[0, 1], [1, 0]][block % 2]:
				for pair: Array in pairs:
					for mat: ShaderMaterial in pair[2]:
						mat.shader = pair[side]
				var times := []
				for i in FRAMES:
					await RenderingServer.frame_post_draw
					if i >= FRAMES / 3:
						times.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
				medians[side].append(_middle(times))
		var gaps := range(BLOCKS).map(func(i): return medians[0][i] - medians[1][i])
		print("COST 40 enemies %s the fade: as is %.3f ms, planted %.3f ms, middle of the %d differences %+.3f ms" % [
			place[0], _middle(medians[0]), _middle(medians[1]), BLOCKS, _middle(gaps)])
		for pair: Array in pairs:
			for mat: ShaderMaterial in pair[2]:
				mat.shader = pair[0]
	crowd.free()


func _middle(values: Array) -> float:
	var row := values.duplicate()
	row.sort()
	return row[row.size() / 2]


func _wearing(body: Node, shader: Shader) -> Array:
	var out := []
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i)
			while mat != null:
				if mat is ShaderMaterial and (mat as ShaderMaterial).shader == shader and not mat in out:
					out.append(mat)
				mat = mat.next_pass
	return out


# The one look option the shell asks for: the pilot seen through the window.
class Look:
	func option(_key: String):
		return "cutaway"
