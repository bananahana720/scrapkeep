extends SceneTree
# smoke: fixed-fps=60

const Game := preload("res://src/game.gd")
const Roster := preload("res://src/combat/roster.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# An enemy wears its real paint from the start: a hit may light it up, and one second later every part of it has the
# colours it had before the first hit.
# --plant-old-glow gives every painted part a glow of its own, which the first hit puts out for good on what it lights up.

const AFTER_S := 1.0
# These wear the one paint a hit lights up. The machines are drawn by a shader of their own.
const LIGHTS_UP := ["deflector", "bola_thrower"]

var game
var _t := T.new("enemy_paint_test")


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _run() -> void:
	game.ctx.calm = true
	var painted := 0
	for kind: String in Roster.ROWS:
		var unit = game.ctx.spawner.spawn_enemy(kind, Vector3(0, 40, 0))
		unit.set_physics_process(false)
		if T.plant_active("--plant-old-glow"):
			for paint: StandardMaterial3D in _paints(unit).values():
				EnemyModelKit.enamel_trim(paint, Palette.TURQUOISE)
		_wait(unit)
		var before := _colours(unit)
		unit.flash()
		var lit := _changed(before, _colours(unit))
		_wait(unit)
		var after := _changed(before, _colours(unit))
		painted += int(not before.is_empty())
		if kind in LIGHTS_UP:
			_t.check("%s: a hit lights it up" % kind, not lit.is_empty(), "%d of %d surfaces" % [lit.size(), before.size()])
		_t.check("%s: same colours before the first hit and after it" % kind, after.is_empty(), "\n".join(after))
		unit.free()
	_t.check("enough of them wear a paint that can be read here", painted >= 10, str(painted))
	game.free()
	quit(_t.verdict())


func _wait(unit) -> void:
	for i in roundi(AFTER_S * 60.0):
		unit.show_light(1.0 / 60.0)


# The paint of every surface it shows, by the path of the part.
func _paints(unit) -> Dictionary:
	var found := {}
	for part: MeshInstance3D in unit.visual_root().find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as StandardMaterial3D
			if paint != null:
				found["%s %d" % [unit.get_path_to(part), i]] = paint
	return found


func _colours(unit) -> Dictionary:
	var found := {}
	var paints := _paints(unit)
	for key: String in paints:
		var paint: StandardMaterial3D = paints[key]
		var light := paint.emission * paint.emission_energy_multiplier if paint.emission_enabled else Color.BLACK
		found[key] = [paint.albedo_color, Color(light, 1.0)]
	return found


func _changed(before: Dictionary, now: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in before:
		if not now.has(key) or not before[key][0].is_equal_approx(now[key][0]) or not before[key][1].is_equal_approx(now[key][1]):
			out.append("%s: %s, then %s" % [key, before[key], now.get(key)])
	return out
