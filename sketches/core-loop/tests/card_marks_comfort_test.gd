# smoke: fixed-fps=60
extends SceneTree

const Game := preload("res://src/game.gd")
const GrappleMark := preload("res://src/presentation/grapple_mark.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const T := preload("res://tests/support/t.gd")

# Less motion and fewer flashes, changed in mid-run, reach the marks already in the world: the
# hook's aim lamp, a crew sign's lantern and the stir of its pennant.

var _t := T.new("card_marks_comfort_test")
var _game
var _mark
var _sign


func _initialize() -> void:
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _read() -> Dictionary:
	_mark.step(1.0 / 60.0, true, false, Vector3.ZERO, false)
	var cloth := _sign.find_child("Cloth", true, false) as MeshInstance3D
	var lamp := _sign.find_child("Lamp", true, false) as MeshInstance3D
	return {
		"aim lamp": (_mark.get_node("Light").material_override as StandardMaterial3D).emission_energy_multiplier,
		"sign lantern": (lamp.material_override as StandardMaterial3D).emission_energy_multiplier,
		"pennant stir": float((cloth.material_override as ShaderMaterial).get_shader_parameter("stir")),
	}


func _calm(on: bool) -> void:
	_game.set_reduce_flashes(on)
	_game.set_reduced_motion(on)


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await process_frame
	_calm(false)
	_mark = GrappleMark.new()
	_game.add_child(_mark)
	_sign = CrewSign.make("none", Color.WHITE, CrewSign.WIDTH_M, CrewSign.CENTRE_M, {"sign": "pennant"})
	_game.add_child(_sign)
	var full := _read()
	_calm(true)
	var calm := _read()
	for part: String in full:
		_t.check("turned on in mid-run, the %s is softer" % part, calm[part] < full[part], "%.2f, was %.2f" % [calm[part], full[part]])
	_calm(false)
	var back := _read()
	for part: String in full:
		_t.check("turned off again, the %s is as before" % part, is_equal_approx(back[part], full[part]), "%.2f, was %.2f" % [back[part], full[part]])
	_calm(true)
	var late = CrewSign.make("none", Color.WHITE, CrewSign.WIDTH_M, CrewSign.CENTRE_M, {"sign": "pennant"})
	_sign.queue_free()
	_sign = late
	_game.add_child(_sign)
	_calm(false)
	var after := _read()
	_t.check("a sign raised while calm follows the change back", is_equal_approx(after["pennant stir"], full["pennant stir"]) \
		and is_equal_approx(after["sign lantern"], full["sign lantern"]), "%s" % [after])
	quit(_t.verdict())
