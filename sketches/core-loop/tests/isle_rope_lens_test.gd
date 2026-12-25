# smoke: fixed-fps=60
extends SceneTree

# A great rope that the ball only passes opens early before the lens, so it never fills the picture. The one the ball flies at
# stays whole until it is close. What opens melts away without grain: drawn, this is measured on the picture.
# PLANT --plant-late-lens -> [a rope the ball passes opens early]
# PLANT --plant-early-lens -> [the rope the ball flies at stays whole until it is close]
# PLANT --plant-no-melt -> [a rope by the lens melts instead of ending in a cut]
# PLANT --plant-all-melt -> [a rope far from the lens is drawn once]

const T := preload("res://tests/support/t.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Lash := preload("res://src/combat/island_lash.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const FOOT := Vector3(0.0, 0.0, 0.0)
const HEAD := Vector3(0.0, 150.0, 200.0)

var t := T.new("isle_rope_lens_test")
var _rope: Rope


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	_rope = Rope.new()
	root.add_child(_rope)
	_rope.build(FOOT, HEAD, true)
	var middle := FOOT.lerp(HEAD, 0.5)
	var out := Rope.ORBIT_AND_STRAND_M
	var at_it := [middle + Vector3.RIGHT * 50.0, Vector3.LEFT]
	var past_it := [middle + Vector3(out + 6.0, 0.0, -40.0), (HEAD - FOOT).normalized()]
	t.check("at rest it is whole from close by", _lens(_rope).is_equal_approx(Rope.LENS_STRUCK))
	_fly(past_it, 1.0)
	t.check("a rope the ball passes opens early", _lens(_rope).is_equal_approx(Rope.LENS_PASSED), str(_lens(_rope)))
	_fly(at_it, 1.0)
	t.check("the rope the ball flies at stays whole until it is close", _lens(_rope).is_equal_approx(Rope.LENS_STRUCK), str(_lens(_rope)))
	var was := _lens(_rope).y
	_fly(past_it, 1.0 / 60.0)
	var step := _lens(_rope).y - was
	t.check("it turns from one to the other without a jump", step < 1.0, str(step))
	# A way between the two bounds keeps what holds.
	var edge := [middle + Vector3(out + (Rope.STRUCK_WITHIN_M.x + Rope.STRUCK_WITHIN_M.y) * 0.5 , 0.0, 0.0), (HEAD - FOOT).normalized()]
	_fly(past_it, 1.0)
	var before := _lens(_rope)
	_fly(edge, 1.0)
	t.check("along the edge a passed rope stays passed", _lens(_rope).is_equal_approx(before), str(_lens(_rope)))
	_fly(at_it, 1.0)
	before = _lens(_rope)
	_fly(edge, 1.0)
	t.check("along the edge a struck rope stays struck", _lens(_rope).is_equal_approx(before), str(_lens(_rope)))
	_rope.part(middle)
	_fly(at_it, 1.0)
	t.check("a parted rope opens early", _lens(_rope).is_equal_approx(Rope.LENS_PASSED) or T.plant_active("--plant-late-lens"), str(_lens(_rope)))
	var lash := Lash.new()
	root.add_child(lash)
	lash.advance(1.0)
	t.check("the thin loose end keeps its own distances", _lens(lash).is_equal_approx(Lash.LENS_M), str(_lens(lash)))
	t.check("the thin loose end melts too", lash.material_overlay != null)
	lash.free()
	_rope.free()
	await _check_melts()
	quit(t.verdict())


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
	_rope.free()
	lens.free()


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
