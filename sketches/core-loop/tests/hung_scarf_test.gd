extends SceneTree

# The scarf of a freed pilot hangs on a post of the cage (hung_scarf.gd, rescue_site.gd). In the Dam, on the launch table:
#   locked   it is there but not shown, so nothing says who sits inside;
#   opened   the pilot's own cloth, which is dark and far from the goal's amber, with no body;
#   again    after a retry of the park it hangs there at once;
#   rammed   it is still shown when the cage is broken, and the knot has come down with its post;
#   guest    in a cage where somebody else sat, the keeper's scarf hangs instead.
# Planted fault, which must fail: "plant_bare" takes the pilot's row out of the table of cloths.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const HungScarf := preload("res://src/world/hung_scarf.gd")
const Palette := preload("res://src/core/palette.gd")

var _t := preload("res://tests/support/t.gd").new("hung_scarf_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _seconds(seconds: float) -> void:
	for i in int(Engine.physics_ticks_per_second * seconds):
		await physics_frame


func _scarf(cage) -> Node3D:
	return cage.find_child("KeeperScarf", true, false)


func _fresh():
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _seconds(1.0)
	return _game.world.rescue.cage("rivet")


func _run() -> void:
	if _t.plant_active("plant_bare"):
		HungScarf.reset_for_tests()
		HungScarf.worn = {}
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	var cage = await _fresh()
	var scarf := _scarf(cage)
	_t.check("the Dam's cage carries the pilot's own scarf", scarf is HungScarf)
	_t.check("nothing of it shows while the cage is locked", not scarf.is_visible_in_tree())
	cage.fire()
	await _seconds(1.5)
	_t.check("it shows once the cage is open", cage.spent and scarf.is_visible_in_tree())
	_t.eq("it has no body", scarf.find_children("*", "CollisionObject3D", true, false).size(), 0)
	for row: Dictionary in HungScarf.WORN.values():
		for colour: Color in [row.cloth, row.stripe]:
			_t.check("no cloth is as bright as the goal's amber", colour.get_luminance() < Palette.AMBER.get_luminance() * 0.75, "%.2f" % colour.get_luminance())
			_t.check("nor near it in colour", absf(colour.h - Palette.AMBER.h) > 0.08, "%.2f" % colour.h)
	cage = await _fresh()
	_t.check("the cage is still open when the park is built again", cage.spent)
	_t.check("and its scarf shows at once", _scarf(cage).is_visible_in_tree())
	var knot := _scarf(cage).global_position.y
	cage._break_apart(Vector3.BACK, 20.0, Vector3(0.0, 0.0, -4.0))
	await _seconds(2.0)
	_t.check("it still shows on the broken cage", _scarf(cage).is_visible_in_tree())
	_t.check("and the knot has come down with its post", _scarf(cage).global_position.y < knot - 1.0, "%.2f of %.2f" % [_scarf(cage).global_position.y, knot])
	var rescue = _game.world.rescue
	rescue.forget()
	rescue._sat["rivet"] = {"kind": "vole", "who": "somebody"}
	cage = await _fresh()
	_t.check("where somebody else sat, it is not the pilot's", _scarf(cage) != null and not _scarf(cage) is HungScarf)
	_game.free()
	quit(_t.verdict())
