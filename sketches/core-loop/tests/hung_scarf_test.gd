extends SceneTree

# The scarf of a freed pilot hangs on a post of the cage (hung_scarf.gd, rescue_site.gd). In the Dam, on the launch table:
#   locked   it is there but not shown, so nothing says who sits inside;
#   opened   the pilot's own cloth, which is dark and far from the goal's amber, with no body;
#   again    after a retry of the park it hangs there at once;
#   rammed   it is still shown when the cage is broken, and the knot has come down with its post;
#   nobody's a pilot without a cloth of its own leaves the keeper's scarf.
# Planted fault, which must fail: "plant_bare" takes the pilot's row out of the table of cloths.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const HungScarf := preload("res://src/world/hung_scarf.gd")
const Palette := preload("res://src/core/palette.gd")
const Flow := preload("res://src/core/flow.gd")
const Rescue := preload("res://src/world/rescue_site.gd")

const T := preload("res://tests/support/t.gd")

var _t := T.new("hung_scarf_test")
var _game: Game


func _initialize() -> void:
	_run.call_deferred()


func _seconds(seconds: float) -> void:
	for i in int(Engine.physics_ticks_per_second * seconds):
		await physics_frame


func _scarf(cage: Rescue.Cage) -> Node3D:
	return cage.find_child("KeeperScarf", true, false)


func _fresh() -> Rescue.Cage:
	var flow: Flow = _game.flow
	flow.enter_stage(1, Vector3.ZERO, false)
	await _seconds(1.0)
	var rescue: Object = _game.world.rescue
	return rescue.call(&"cage", "rivet")


# The keeper's own scarf, which hangs on every other cage, is orange wool in its vertex colours, with no mint.
func _keepers(scarf: Node3D) -> void:
	var mint := 0
	var orange := 0
	for view: MeshInstance3D in scarf.find_children("*", "MeshInstance3D", true, false):
		for s in view.mesh.get_surface_count():
			var material := view.get_active_material(s) as BaseMaterial3D
			var _c1 := _t.check("the keeper's scarf draws its vertex colours", material != null and material.vertex_color_use_as_albedo)
			var colours: PackedColorArray = view.mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
			for c in colours:
				var srgb := c.linear_to_srgb()
				var hue := srgb.h * 360.0
				mint += 1 if hue > 120.0 and hue < 200.0 and srgb.s > 0.2 else 0
				orange += 1 if hue >= 10.0 and hue <= 40.0 and srgb.s > 0.4 else 0
	var _c2 := _t.check("no mint in it", mint == 0, "%d mint vertices" % mint)
	var _c3 := _t.check("it is orange wool", orange > 0, "%d orange vertices" % orange)


func _run() -> void:
	if T.plant_active("plant_bare"):
		HungScarf.reset_for_tests()
		HungScarf.worn = {}
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	_game.ctx.calm = true
	HungScarf.worn = {}
	var cage := await _fresh()
	var _c1 := _t.check("a pilot without a cloth of its own leaves the keeper's", _scarf(cage) != null and not _scarf(cage) is HungScarf)
	_keepers(_scarf(cage))
	HungScarf.reset_for_tests()
	cage = await _fresh()
	var scarf := _scarf(cage)
	var _c2 := _t.check("the Dam's cage carries the pilot's own scarf", scarf is HungScarf)
	var _c3 := _t.check("nothing of it shows while the cage is locked", not scarf.is_visible_in_tree())
	var _fired := cage.fire()
	await _seconds(1.5)
	var _c4 := _t.check("it shows once the cage is open", cage.spent and scarf.is_visible_in_tree())
	var _c11 := _t.eq("it has no body", scarf.find_children("*", "CollisionObject3D", true, false).size(), 0)
	for row: Dictionary in HungScarf.WORN.values():
		for colour: Color in [row.cloth, row.stripe]:
			var _c5 := _t.check("no cloth is as bright as the goal's amber", colour.get_luminance() < Palette.AMBER.get_luminance() * 0.75, "%.2f" % colour.get_luminance())
			var _c6 := _t.check("nor near it in colour", absf(colour.h - Palette.AMBER.h) > 0.08, "%.2f" % colour.h)
	cage = await _fresh()
	var _c7 := _t.check("the cage is still open when the park is built again", cage.spent)
	var _c8 := _t.check("and its scarf shows at once", _scarf(cage).is_visible_in_tree())
	var knot := _scarf(cage).global_position.y
	var rescue: Object = _game.world.rescue
	rescue.call(&"note_wreck", "rivet", Vector3.BACK)
	cage = await _fresh()
	var _c9 := _t.check("it still shows on the broken cage", _scarf(cage).is_visible_in_tree())
	var _c10 := _t.check("and the knot has come down with its post", _scarf(cage).global_position.y < knot - 1.0, "%.2f of %.2f" % [_scarf(cage).global_position.y, knot])
	_game.free()
	quit(_t.verdict())
