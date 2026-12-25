extends SceneTree

# The scarf of a freed pilot goes up on a mast beside the cage (scarf_mast.gd, rescue_site.gd). On the launch table:
#   none     while the cage is locked, nothing stands there that would say who sits in it;
#   opened   one mast, in the pilot's own colour, high enough to be seen from afar, with no body, and outside the ball's way in;
#   again    after a retry of the park it stands there at once, and only once;
# Planted fault, which must fail: "plant_bare" takes the place out of the cage's row.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ScarfMast := preload("res://src/world/scarf_mast.gd")

const SEEN_OVER_M := 13.0

var _t := preload("res://tests/support/t.gd").new("scarf_mast_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _seconds(seconds: float) -> void:
	for i in int(Engine.physics_ticks_per_second * seconds):
		await physics_frame


func _masts() -> Array:
	return root.find_children("*", "", true, false).filter(func(node: Node): return node is ScarfMast and not node.is_queued_for_deletion())


func _fresh():
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _seconds(1.0)
	return _game.world.rescue.cage("rivet")


func _run() -> void:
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
	_t.check("the Dam's cage has a place for a mast", cage.spec.has("mast"))
	_t.eq("no scarf while the cage is locked", _masts().size(), 0)
	if _t.plant_active("plant_bare"):
		cage.spec.erase("mast")
	cage.fire()
	await _seconds(1.5)
	_t.eq("one mast once it is open", _masts().size(), 1)
	for mast in _masts():
		_t.check("it is up", mast.scale.is_equal_approx(Vector3.ONE) and mast.is_visible_in_tree(), str(mast.scale))
		var scarf := mast.get_node("Scarf") as MeshInstance3D
		_t.check("seen from afar", scarf.global_position.y - _game.ctx.terrain.height(mast.global_position.x, mast.global_position.z) > SEEN_OVER_M)
		_t.eq("in the pilot's colour", scarf.material_override.get_shader_parameter("band"), ClassDef.by_id(cage.spec["pilot"]).color)
		_t.eq("with no body", mast.find_children("*", "CollisionObject3D", true, false).size(), 0)
		var way: Vector3 = cage.global_basis.z
		var off: Vector3 = mast.global_position - cage.global_position
		_t.check("and not in the ball's way in", off.dot(way) < 0.0 or off.cross(way.normalized()).length() > 3.0, str(off))
	cage = await _fresh()
	_t.check("the cage is still open when the park is built again", cage.spent)
	_t.eq("and the scarf stands there at once, once", _masts().size(), 1)
	_game.free()
	quit(_t.verdict())
