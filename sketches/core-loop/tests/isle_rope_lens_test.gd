# smoke: fixed-fps=60
extends SceneTree

# A great rope that the ball only passes opens early before the lens, so it never fills the picture. The one the ball flies at
# stays whole until it is close. How the opening looks is in the shader and has to be looked at.
# PLANT --plant-late-lens -> [a rope the ball passes opens early]
# PLANT --plant-early-lens -> [the rope the ball flies at stays whole until it is close]

const T := preload("res://tests/support/t.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Lash := preload("res://src/combat/island_lash.gd")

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
	lash.free()
	_rope.free()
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
