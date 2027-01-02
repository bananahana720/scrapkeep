extends SceneTree
# guards: src/combat/pit_hoist_rig.gd _ready_loose

# What flies off the hoist in the Warden's fight wears its paint from the start: paint that is made as it breaks stops
# the picture while the graphics driver reads it.
#   ready   splinters, props, planks, bent plates and bits of ore fly, and no paint is made for them
#   unseen  what stands for them until then is hidden
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration", "unsafe_cast")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const PARK := 3

var _t := T.new("pit_loose_ready_test")


# Enough for every way that a load's stones turn to come up.
const LOADS := 120


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(PARK, Vector3.ZERO, false)
	await physics_frame
	var rig := Rig.new()
	root.add_child(rig)
	var at: Vector3 = game.world.terrain.drop_point(0.0, 255.0, 0.0)
	rig.build(at, [0.0, 180.0], game.world.terrain, Hoist.new())
	var twins := rig.get_children().filter(func(one: Node) -> bool: return one is MeshInstance3D and not one.visible)
	_t.check("what stands for them is there and hidden", twins.size() >= 5, str(twins.size()))
	var made := LoosePaint.made()
	rig.puff(at)
	rig.shatter_rock(rig.make_load(true))
	rig.shatter_rock(rig.make_load(false))
	# Its stones lie another way each time.
	for i: int in LOADS:
		rig.make_load(false).free()
		if i % 14 == 0:
			rig.make_rock(1.0).free()
	rig.show_event({"kind": Hoist.CHIPPED, "left": Hoist.PROP_CHIPS - 1})
	rig.break_deck()
	var flying := get_nodes_in_group(LoosePaint.PIECES).filter(func(one: Node) -> bool: return rig.is_ancestor_of(one))
	_t.check("all of it flies", flying.size() > 25, str(flying.size()))
	_t.eq("no paint is made as it breaks", LoosePaint.made(), made)
	quit(_t.verdict())
