extends SceneTree

const BossPlate := preload("res://src/ui/boss_plate.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# Every Warden a player meets introduces itself with a card, and the card's name is the one its plate
# shows through the fight. Each park stage places its real Warden with its real driver.
# Evidence limit: names and wiring, not how the card looks.
#
# PLANT --plant-fixed-card-name -> [stage 6: the card's name is the plate's]

const SETTLE_FRAMES := 12

var _t := T.new("warden_card_name_test")
var _game
var _stage := 0
var _frames := 0
var _ids := {}


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_frames += 1
	if _stage == 0:
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.flow.press_start()
		_game.flow.choose_class(0)
		# A calm test game places no Warden of its own accord.
		_game.flow.force_warden = true
		_enter()
		return false
	if _frames < SETTLE_FRAMES:
		return false
	_check()
	if _stage < _game.ctx.stages.DEFS.size():
		_enter()
		return false
	_t.eq("every Warden has a card of its own", _ids.size(), _game.ctx.stages.DEFS.size())
	var code: int = _t.verdict()
	_game.free()
	quit(code)
	return true


func _enter() -> void:
	_stage += 1
	_frames = 0
	_game.flow.enter_stage(_stage, Vector3.ZERO, false)


func _check() -> void:
	var flourish = _game.presentation.flourish
	ClearScreen.now(_game)
	flourish.stop_all()
	var warden = _game.flow.warden
	if not _t.check("stage %d places its Warden" % _stage, is_instance_valid(warden)):
		return
	_game.events.warden_sighted.emit(_stage)
	var words := []
	for node in flourish.live_nodes():
		words.append_array(node.find_children("*", "Label", true, false).map(func(label): return label.text))
	if T.plant_active("--plant-fixed-card-name") and _stage == 6:
		words[0] = "MIND WARDEN"
	var plate := BossPlate.new()
	plate.bind(warden)
	_t.check("stage %d: one card with a name and one line" % _stage, words.size() == 2 and words.all(func(w): return w != ""), str(words))
	_t.eq("stage %d: the card's name is the plate's" % _stage, words[0] if not words.is_empty() else "", plate.plate_name().to_upper())
	plate.free()
	_ids[flourish.id] = true
	flourish.stop_all()
