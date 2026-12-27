extends SceneTree
# smoke: fixed-fps=60

const Game := preload("res://src/game.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Rival := preload("res://src/combat/rival.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# The warning lamp of a rogue (combat/rogue_lamp.gd), through each of its attacks and stepped by hand at 60, 90 and
# 120 Hz: dark at rest, full red within 0.15 s of the mark, red until the blow is over, and out again after it. While it
# warns nothing else on the machine gives off red or orange. The glass stands over everything else, and the shape a crowd
# draws carries the lamp too, unlit. The gate crane has acts of its own: rogue_fisher_test.gd.
# --plant-lamp-stays-out keeps the glass dark, --plant-lamp-always-on keeps it red, --plant-red-core lights the core
# while it warns.

const LAMP_WITHIN_S := 0.15
const OUT_WITHIN_S := 0.25

var game
var _fights := false
var _t := T.new("rogue_lamp_test")


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _run() -> void:
	game.ctx.calm = true
	for kind in Rogue.ROWS:
		var rogue = game.ctx.spawner.spawn_enemy(kind, Vector3(0, 40, 0))
		rogue.set_physics_process(false)
		if not rogue is Rival and Rogue.MODELS[kind].has("lamp"):
			_stands_over_all(rogue, kind)
			_shows_from_afar(rogue, kind)
			rogue.live = func(): return _fights
			for hz in [60, 90, 120]:
				for i in rogue.row.attacks.size():
					_warns(rogue, kind, i, hz)
		rogue.finish_attack_cleanup()
		rogue.free()
	game.free()
	quit(_t.verdict())


func _lamp(rogue: Node3D) -> MeshInstance3D:
	return rogue.find_child("WarningLamp", true, false)


# What the glass is told to show: 0 is out, 1 is red.
func _glass(rogue: Node3D) -> float:
	if T.plant_active("--plant-lamp-stays-out"):
		return 0.0
	if T.plant_active("--plant-lamp-always-on"):
		return 1.0
	return float(_lamp(rogue).get_instance_shader_parameter("inst_lamp"))


func _warns(rogue, kind: String, which: int, hz: int) -> void:
	var step := 1.0 / hz
	rogue.state = Rogue.State.STALK
	_fights = false
	for _i in hz / 2:
		rogue.step_sim(step)
	var before := _glass(rogue)
	_fights = true
	rogue.begin_attack_seq(Vector3(0, 0, -10), which)
	var what := "%s %s at %d Hz" % [kind, rogue.attack, hz]
	var ticks := 0
	var dark := 0
	var others := {}
	while rogue.state in [Rogue.State.WIND, Rogue.State.STRIKE] and ticks < hz * 8:
		rogue.step_sim(step)
		ticks += 1
		if not rogue.state in [Rogue.State.WIND, Rogue.State.STRIKE]:
			break
		if T.plant_active("--plant-red-core"):
			(rogue.find_child(String(Rogue.MODELS[kind].prefix) + "Core", true, false) as MeshInstance3D).material_override = Palette.solid(Palette.HAZARD, 1.0)  # gone-name-ok
		if ticks * step > LAMP_WITHIN_S and _glass(rogue) < 1.0:
			dark += 1
		# In the frames of the strike itself the whole machine flashes, as they all do.
		if rogue.strike_flashing():
			continue
		for part: MeshInstance3D in rogue.visual_root().find_children("*", "MeshInstance3D", true, false):
			var paint := part.get_active_material(0) as BaseMaterial3D
			if paint != null and paint.emission_enabled and paint.emission_energy_multiplier > 0.0 and _is_hot(paint.emission):
				others[part.name] = paint.emission.to_html(false)
	_t.check("%s: out before it, and red to the end of the blow" % what, before == 0.0 and dark == 0 and ticks > hz,
		"%.2f before, %d of %d ticks dark" % [before, dark, ticks])
	_t.check("%s: nothing else gives off red or orange" % what, others.is_empty(), str(others))
	for _i in ceili(OUT_WITHIN_S * hz):
		rogue.step_sim(step)
	_t.check("%s: out again after it" % what, rogue.state_name() == "weak" and _glass(rogue) == 0.0, "%s, %.2f" % [rogue.state_name(), _glass(rogue)])


func _is_hot(color: Color) -> bool:
	return color.s > 0.4 and color.v > 0.1 and (color.h < 0.11 or color.h > 0.95)


func _stands_over_all(rogue: Node3D, kind: String) -> void:
	var lamp := _lamp(rogue)
	var top := -INF
	for part: MeshInstance3D in rogue.visual_root().find_children("*", "MeshInstance3D", true, false):
		if part != lamp and part.is_visible_in_tree():
			top = maxf(top, (rogue.global_transform.affine_inverse() * part.global_transform * part.get_aabb()).end.y)
	var glass := AABB()
	for i in lamp.mesh.get_surface_count():
		var paint := lamp.get_surface_override_material(i) as ShaderMaterial
		if lamp.mesh.surface_get_material(i).resource_name == "lamp_glass" and Color(paint.get_shader_parameter("warning")).is_equal_approx(Palette.HAZARD):
			var points: PackedVector3Array = lamp.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			glass = AABB(points[0], Vector3.ZERO)
			for point in points:
				glass = glass.expand(point)
			var bulb: Vector3 = paint.get_shader_parameter("bulb")
			var foot: float = paint.get_shader_parameter("foot")
			_t.check("%s: its bulb sits in the glass" % kind, glass.has_point(bulb) and absf(foot - glass.position.y) < 0.01
				and Vector2(bulb.x - glass.get_center().x, bulb.z - glass.get_center().z).length() < 0.01, "%s in %s" % [bulb, glass])
	_t.check("%s: its glass stands over everything else" % kind, glass.position.y > top and glass.size.y > 0.6,
		"from %.2f m, the rest ends at %.2f m" % [glass.position.y, top])


# The batch of a crowd has the lamp at the same height, in the colours of its paint and with nothing red.
func _shows_from_afar(rogue, kind: String) -> void:
	var mesh := HordeSkin.new().capture(rogue.visual_root())
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var lamp := _lamp(rogue).get_aabb()
	var on_lamp := 0
	var cream := 0
	var red := 0
	for i in points.size():
		if points[i].y < lamp.end.y - 0.97:
			continue
		on_lamp += 1
		var off := colors[i].linear_to_srgb() - (WornPaint.PAINTS[3] as Color)
		cream += int(maxf(absf(off.r), maxf(absf(off.g), absf(off.b))) < 0.03)
		red += int(_is_hot(colors[i].linear_to_srgb()) and colors[i].r > 0.5)
	_t.check("%s: seen from afar it has its lamp, unlit" % kind, on_lamp > 300 and cream > 50 and red == 0, "%d points, %d of cream paint, %d red" % [on_lamp, cream, red])
