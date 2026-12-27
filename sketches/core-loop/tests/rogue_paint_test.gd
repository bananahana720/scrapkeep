extends SceneTree
# smoke: fixed-fps=60

const Game := preload("res://src/game.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Rival := preload("res://src/combat/rival.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# A rogue wears its real paint from the start: a hit lights it up, and one second later every part of it has the colours
# it had before the first hit.
# --plant-old-glow gives its hull a glow of its own, which the first hit puts out for good.

const AFTER_S := 1.0

var game
var _t := T.new("rogue_paint_test")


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
		rogue.live = func(): return false
		if T.plant_active("--plant-old-glow"):
			var hull := rogue.find_child(String(Rogue.MODELS[kind].prefix) + "Hull", true, false) as MeshInstance3D  # gone-name-ok
			EnemyModelKit.enamel_trim(hull.material_override, Palette.TURQUOISE)
		_wait(rogue)
		var before := _colours(rogue)
		rogue.flash()
		var lit := _changed(before, _colours(rogue))
		_wait(rogue)
		var after := _changed(before, _colours(rogue))
		_t.check("%s: a hit lights it up, unless it loses a piece instead" % kind, lit.is_empty() == (rogue is Rival), "%d of %d surfaces" % [lit.size(), before.size()])
		_t.check("%s: same colours before the first hit and after it" % kind, before.size() > 2 and after.is_empty(), "\n".join(after))
		rogue.finish_attack_cleanup()
		rogue.free()
	game.free()
	quit(_t.verdict())


func _wait(rogue) -> void:
	for i in roundi(AFTER_S * 60.0):
		rogue.step_sim(1.0 / 60.0)


# Paint and light of every surface it shows, and the cream that lies over it, by the path of the part.
func _colours(rogue) -> Dictionary:
	var found := {}
	for part: MeshInstance3D in rogue.visual_root().find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as BaseMaterial3D
			if paint != null:
				var light := paint.emission * paint.emission_energy_multiplier if paint.emission_enabled else Color.BLACK
				found["%s %d" % [rogue.get_path_to(part), i]] = [paint.albedo_color, Color(light, 1.0), _cream_over(part)]
	return found


# A big body keeps its own paint under a hit and wears the cream as a layer round the place struck.
func _cream_over(part: MeshInstance3D) -> Color:
	var layer := part.material_overlay as ShaderMaterial
	if layer == null:
		return Color.BLACK
	var spot: Vector4 = layer.get_shader_parameter("spot")
	var box := part.global_transform * part.get_aabb()
	var there := Vector3(spot.x, spot.y, spot.z)
	var reaches := there.distance_to(there.clamp(box.position, box.end)) < spot.w
	return (layer.get_shader_parameter("cream") as Color) * float(layer.get_shader_parameter("weight")) if reaches else Color.BLACK


func _changed(before: Dictionary, now: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in before:
		if not now.has(key) or not before[key][0].is_equal_approx(now[key][0]) or not before[key][1].is_equal_approx(now[key][1]) \
				or not before[key][2].is_equal_approx(now[key][2]):
			out.append("%s: %s, then %s" % [key, before[key], now.get(key)])
	return out
