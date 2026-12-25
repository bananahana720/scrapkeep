# smoke: fixed-fps=60
extends SceneTree

# A great rope that the ball only passes thins as one piece before the lens, so it never fills the picture. The one the ball
# flies at stays whole until it is struck, and a parted one gives way by lengths. What thins has no grain and no holes, and
# thins evenly for the eye: drawn, this is measured on the picture.
# PLANT --plant-late-lens -> [a rope the ball passes thins as one piece]
# PLANT --plant-early-lens -> [the rope the ball flies at stays whole until it is struck]
# PLANT --plant-no-melt -> [a rope by the lens melts instead of ending in a cut]
# PLANT --plant-all-melt -> [a rope far from the lens is drawn once]
# PLANT --plant-by-lengths -> [every length of it is seen alike]
# PLANT --plant-uneven -> [it thins evenly before a bright sky]
# PLANT --plant-tells-all -> [a rope at rest tells its paints nothing new]

const T := preload("res://tests/support/t.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Lash := preload("res://src/combat/island_lash.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const FOOT := Vector3(0.0, 0.0, 0.0)
# So many times brighter than white is the sky round the sun.
const SKY := 3.0
const HEAD := Vector3(0.0, 150.0, 200.0)

var t := T.new("isle_rope_lens_test")
var _rope: Rope
var _eye: Camera3D
var _sky: Environment


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	_eye = Camera3D.new()
	root.add_child(_eye)
	_eye.make_current()
	_rope = Rope.new()
	root.add_child(_rope)
	_rope.build(FOOT, HEAD, true)
	var middle := FOOT.lerp(HEAD, 0.5)
	var out := Rope.ORBIT_AND_STRAND_M
	var along := (HEAD - FOOT).normalized()
	# The ball lies before the lens, and the rope beside both.
	var at_it := [middle + Vector3.RIGHT * (out + 14.0), Vector3.LEFT]
	var past_it := [middle + Vector3.RIGHT * (out + 6.0), along]
	_eye.position = middle + Vector3.RIGHT * (out + 22.0)
	t.check("at rest it is whole from close by", _rope.seen() == 1.0 and _lens(_rope).is_equal_approx(Rope.LENS_HOLDS))
	_fly(at_it, 1.0)
	t.check("the rope the ball flies at stays whole until it is struck", _rope.seen() == 1.0, str(_rope.seen()))
	_eye.position = past_it[0] - along * 8.0
	var most := 0.0
	for k in 60:
		var was := _rope.seen()
		_fly(past_it, 1.0 / 60.0)
		most = maxf(most, was - _rope.seen())
	t.check("a rope the ball passes thins as one piece", is_equal_approx(_rope.seen(), Rope.LEFT), str(_rope.seen()))
	t.check("it thins without a jump", most < 0.2, str(most))
	t.check("the lens leaves its lengths alone meanwhile", _lens(_rope).is_equal_approx(Rope.LENS_HOLDS), str(_lens(_rope)))
	# A way between the two bounds keeps what holds.
	var edge := [middle + Vector3.RIGHT * (out + (Rope.STRUCK_WITHIN_M.x + Rope.STRUCK_WITHIN_M.y) * 0.5), along]
	var before := _rope.seen()
	_fly(edge, 1.0)
	t.check("along the edge a passed rope stays thin", is_equal_approx(_rope.seen(), before), str(_rope.seen()))
	_fly(at_it, 1.0)
	before = _rope.seen()
	_fly(edge, 1.0)
	t.check("along the edge a struck rope stays whole", is_equal_approx(_rope.seen(), before), str(_rope.seen()))
	_eye.position = middle + Vector3.LEFT * (out + 60.0)
	_fly(at_it, 1.0)
	t.check("a rope that hides the ball is thin", is_equal_approx(_rope.seen(), Rope.LEFT), str(_rope.seen()))
	_eye.position = middle + Vector3.RIGHT * (out + 60.0)
	_fly(past_it, 1.0)
	t.check("a passed rope far from the lens is whole", _rope.seen() == 1.0, str(_rope.seen()))
	_check_quiet()
	_rope.part(middle)
	_eye.position = past_it[0] - along * 8.0
	_fly(at_it, 1.0)
	t.check("a parted rope gives way early, by lengths", _lens(_rope).is_equal_approx(Rope.LENS_PARTED) and _rope.seen() == 1.0, "%s %s" % [_lens(_rope), _rope.seen()])
	var lash := Lash.new()
	root.add_child(lash)
	lash.advance(1.0)
	t.check("the thin loose end keeps its own distances", _lens(lash).is_equal_approx(Lash.LENS_M), str(_lens(lash)))
	t.check("the thin loose end melts too", lash.material_overlay != null)
	lash.free()
	_rope.free()
	_eye.free()
	await _check_melts()
	quit(t.verdict())


# A rope that holds still and is not to be cut has nothing to say to its paints from one tick to the next.
func _check_quiet() -> void:
	_rope.advance(1.0 / 60.0)
	# A value the rope did not send stays, because the rope sends only what has changed.
	var paint := _rope.material_override as ShaderMaterial
	var was := {}
	for row: Dictionary in paint.shader.get_shader_uniform_list():
		if row.type == TYPE_FLOAT:
			was[row.name] = paint.get_shader_parameter(row.name)
			paint.set_shader_parameter(row.name, -7.0)
	paint.set_shader_parameter("pull", Vector4.ONE)
	if T.plant_active("--plant-tells-all"):
		_rope.beckon(true)
	_rope.advance(1.0 / 60.0)
	var kept: bool = was.keys().all(func(what: String) -> bool: return paint.get_shader_parameter(what) == -7.0)
	t.check("a rope at rest tells its paints nothing new", kept and paint.get_shader_parameter("pull") == Vector4.ONE)
	_rope.beckon(false)
	for what: String in was:
		paint.set_shader_parameter(what, was[what])
	paint.set_shader_parameter("pull", Vector4.ZERO)


# To all the paints it wears.
func _tell(what: StringName, value: Variant) -> void:
	var paint := _rope.material_overlay as ShaderMaterial
	(_rope.material_override as ShaderMaterial).set_shader_parameter(what, value)
	while paint != null:
		paint.set_shader_parameter(what, value)
		paint = paint.next_pass as ShaderMaterial


func _fly(way: Array, seconds: float) -> void:
	if T.plant_active("--plant-late-lens"):
		way = [FOOT.lerp(HEAD, 0.5) + Vector3.RIGHT * 50.0, Vector3.LEFT]
	elif T.plant_active("--plant-early-lens"):
		way = [Vector3.RIGHT * 900.0, Vector3.RIGHT]
	_rope.heed(way[0], way[1])
	_rope.advance(seconds)


func _lens(rope: Rope) -> Vector2:
	return (rope.material_override as ShaderMaterial).get_shader_parameter("lens")


func _check_melts() -> void:
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	_rope = Rope.new()
	root.add_child(_rope)
	_rope.build(FOOT, HEAD, true)
	var middle := FOOT.lerp(HEAD, 0.5)
	var along := (HEAD - FOOT).normalized()
	lens.look_at_from_position(middle + Vector3.RIGHT * 400.0, middle)
	if T.plant_active("--plant-all-melt"):
		lens.position = middle + Vector3.RIGHT * 40.0
	_rope.advance(0.1)
	await _pictures()
	t.check("a rope far from the lens is drawn once", _rope.material_overlay == null)
	var compiled := _compiled()
	lens.look_at_from_position(middle + Vector3.RIGHT * 22.0 - along * 10.0, middle + along * 25.0)
	_fly([middle + Vector3(Rope.ORBIT_AND_STRAND_M + 6.0, 0.0, -40.0), along], 1.0)
	await _pictures()
	if T.plant_active("--plant-no-melt"):
		_rope.material_overlay = null
	var depth := _rope.material_overlay as ShaderMaterial
	t.check("a rope by the lens melts instead of ending in a cut", depth != null and depth.next_pass is ShaderMaterial)
	if depth == null:
		return
	var colour := depth.next_pass as ShaderMaterial
	t.check("the ball's glass comes first, then its depth, then its colour", 0 < depth.render_priority and depth.render_priority < colour.render_priority)
	var whole := _rope.material_override as ShaderMaterial
	for row: Dictionary in whole.shader.get_shader_uniform_list():
		for paint: ShaderMaterial in [depth, colour]:
			if paint.get_shader_parameter(row.name) != whole.get_shader_parameter(row.name):
				t.check("what melts stands where the rope stands", false, row.name)
	if not AppShell.headless():
		t.eq("nothing is compiled when the lens comes near", _compiled() - compiled, 0)
		var grain := _grain(await _shot("rope_melts"))
		t.check("it melts without grain", grain < 0.0005, "%.4f of the picture" % grain)
		await _check_alike()
		await _check_even(lens, middle)
	_rope.free()
	lens.free()


# Before black and before white the difference is what shines through, whatever light falls on the rope. Along the rope it is
# either nothing of the rope or the one share of it.
func _check_alike() -> void:
	if T.plant_active("--plant-by-lengths"):
		_tell("all_seen", 1.0)
		_tell("lens", Rope.LENS_PARTED)
	var dark := await _before(Color.BLACK, "rope_dark")
	var light := await _before(Color.WHITE, "rope_light")
	var rope := 0
	var other := 0
	for y in range(0, dark.get_height(), 3):
		for x in range(0, dark.get_width(), 3):
			var seen := 1.0 - light.get_pixel(x, y).srgb_to_linear().g + dark.get_pixel(x, y).srgb_to_linear().g
			rope += int(seen > 0.02)
			other += int(seen > 0.02 and absf(seen - Rope.LEFT) > 0.04)
	t.check("every length of it is seen alike", rope > 10000 and other < 0.03 * rope, "%d of %d places are seen otherwise" % [other, rope])


# How the picture brightens while it thins before a sky much brighter than hemp.
func _check_even(lens: Camera3D, middle: Vector3) -> void:
	_fly([middle + Vector3.RIGHT * (Rope.ORBIT_AND_STRAND_M + 14.0), Vector3.LEFT], 1.0)
	var levels: Array[float] = []
	for k in roundi(Rope.THINS_S * 60.0) + 1:
		if T.plant_active("--plant-uneven"):
			_tell("all_seen", lerpf(1.0, Rope.LEFT, _rope.gives()))
		levels.append(_level(await _before(Color.WHITE, "even_%02d" % k, SKY), lens.unproject_position(middle)))
		_fly([middle + Vector3.RIGHT * (Rope.ORBIT_AND_STRAND_M + 6.0), (HEAD - FOOT).normalized()], 1.0 / 60.0)
	var most := 0.0
	for k in levels.size() - 1:
		most = maxf(most, (levels[k + 1] - levels[k]) / (levels[-1] - levels[0]))
	t.check("it thins evenly before a bright sky", levels[-1] - levels[0] > 0.3 and most < 0.2, "%.2f of the change in one picture: %s" % [most, levels.map(func(v: float) -> float: return snappedf(v, 0.01))])


static func _level(shot: Image, at: Vector2) -> float:
	var sum := 0.0
	for y in range(-20, 20):
		for x in range(-20, 20):
			sum += shot.get_pixelv(Vector2i(at) + Vector2i(x, y)).get_luminance()
	return sum / 1600.0


func _before(colour: Color, tag: String, bright := 1.0) -> Image:
	if _sky == null:
		_sky = Environment.new()
		_sky.background_mode = Environment.BG_COLOR
		_sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_sky.ambient_light_color = Color.WHITE
		_sky.ambient_light_energy = 0.25
		_sky.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		root.get_camera_3d().environment = _sky
	# The game's own tone curve, where the sky is brighter than white.
	_sky.tonemap_mode = Environment.TONE_MAPPER_AGX if bright > 1.0 else Environment.TONE_MAPPER_LINEAR
	_sky.background_color = colour
	_sky.background_energy_multiplier = bright
	await process_frame
	await process_frame
	return await _shot(tag)


func _pictures() -> void:
	for k in 4:
		await process_frame


func _compiled() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))


func _shot(tag: String) -> Image:
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var out := OS.get_environment("OUT_DIR")
	if out != "":
		shot.save_jpg(out.path_join(tag + ".jpg"), 0.93)
	return shot


# How much of the picture is lone dots: lighter or darker than all four places beside them.
static func _grain(shot: Image) -> float:
	var dots := 0
	var size := shot.get_size()
	for y in range(1, size.y - 1):
		for x in range(1, size.x - 1):
			var here := shot.get_pixel(x, y).get_luminance()
			var off := [shot.get_pixel(x - 1, y), shot.get_pixel(x + 1, y), shot.get_pixel(x, y - 1), shot.get_pixel(x, y + 1)].map(func(c: Color) -> float: return here - c.get_luminance())
			dots += int(off.min() > 0.04 or off.max() < -0.04)
	return dots / float(size.x * size.y)
