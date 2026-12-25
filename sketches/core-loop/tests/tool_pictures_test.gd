extends SceneTree

# Every tool of the three pilots, the pictures the display puts in their place and the pictures beside a key are drawn:
# a name that is not in the list of shapes shows a plain disc. --plant-picture asks for one that does not exist.

const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const IconShapes := preload("res://src/core/icon_shapes.gd")
const Icons := preload("res://src/ui/icons.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ToolMeaning := preload("res://src/ui/instruments/tool_meaning.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const T := preload("res://tests/support/t.gd")

const PILOTS := ["pylon_engineer", "runner_gunner", "remembered_cannon"]

var _t := T.new("tool_pictures_test")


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
	game.flow.press_start()
	game.flow.choose_class(0)
	var disc := IconShapes.shape("disc")
	for id: String in PILOTS:
		var def: Resource = ClassDef.by_id(id)
		game.run.class_def = def
		game.player.fit_class(def)
		await physics_frame
		var tools: Array = game.player.abilities.slots()
		tools.append(AbilitySlots.ultimate_slot(game))
		for record: Dictionary in tools:
			var tool := AbilitySlots.normalized(record, def)
			_drawn("%s's %s" % [id, tool["slot"]], AbilitySlots.sign_of(tool), disc)
	for name: String in [ToolMeaning.SLAM, ToolMeaning.BRAKE, ToolMeaning.GO, ToolMeaning.REEL, ToolMeaning.HOOK, ToolMeaning.ROCKET]:
		_drawn("the display's %s" % name, ToolMeaning.sign_of(name), disc)
	for verb: String in KeyGlyphs.PICTURES:
		_drawn("the key for %s" % verb, Icons.shape(KeyGlyphs.PICTURES[verb]), disc)
	if T.plant_active("--plant-picture"):
		_drawn("a planted name", Icons.shape("reels"), disc)
	quit(_t.verdict())


func _drawn(what: String, picture: Texture2D, disc: Texture2D) -> void:
	_t.check("%s has a picture of its own" % what, picture != null and picture.get_image().get_data() != disc.get_image().get_data(), "")
