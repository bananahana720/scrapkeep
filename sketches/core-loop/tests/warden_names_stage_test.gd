extends SceneTree

const BossPlate := preload("res://src/ui/boss_plate.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# The Warden's name through the real wiring (alpha_defs.gd warden_variant -> fleet.dress ->
# warden.gd variant -> the plate): the flow spawns each world 1 stage's Warden and the plate bound
# to it reads the dam's as "Gate Warden" and the flume's as "Pump Warden".
# Evidence limit: names and wiring, not how the plate looks.

var _game
var _t := T.new("warden_names_stage_test")
var _started := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null or _started:
		return false
	_started = true
	_game.player.source = Intent.Scripted.new()
	_run()
	return false


func _run() -> void:
	await physics_frame
	Harness.start_run(_game)
	for want in [{"stage": 1, "variant": "", "name": "Gate Warden"}, {"stage": 2, "variant": "meltdown", "name": "Pump Warden"}]:
		_game.flow.enter_stage(int(want.stage), Vector3(0.0, 0.0, 16.0), false)
		await physics_frame
		await physics_frame
		var warden = _game.flow.warden
		_t.check("stage %d spawns its Warden" % want.stage, is_instance_valid(warden), "warden %s" % [warden])
		if not is_instance_valid(warden):
			continue
		_t.eq("stage %d's def sets variant '%s'" % [want.stage, want.variant], [String(_game.flow.stage_def().get("warden_variant", "?")), warden.variant], [want.variant, want.variant])
		var plate := BossPlate.new()
		plate.bind(warden)
		_t.eq("stage %d's plate reads %s" % [want.stage, want.name], plate.plate_name(), want.name)
		plate.free()
	_game.free()
	await _run_named_by_its_place()
	var code: int = _t.verdict()
	_game.free()
	quit(code)


# The top yard's Warden has the body of the Crown's and a name of its own in its row. No reveal card calls it otherwise.
func _run_named_by_its_place() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "beyond"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	Harness.start_run(_game)
	_game.flow.force_warden = true
	_game.flow.enter_stage(8, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var warden = _game.flow.warden
	if not _t.check("stage 8 spawns its Warden", is_instance_valid(warden), "warden %s" % [warden]):
		return
	if T.plant_active("--plant-family-name"):
		warden.remove_meta("plate_name")
	var plate := BossPlate.new()
	plate.bind(warden)
	_t.eq("stage 8's plate reads the name in its row", plate.plate_name(), "Track Warden")
	plate.free()
	_game.presentation.flourish.stop_all()
	_game.events.warden_sighted.emit(8)
	var words := []
	for node in _game.presentation.flourish.live_nodes():
		words.append_array(node.find_children("*", "Label", true, false).map(func(label): return label.text))
	_t.check("no card names another Warden", not words.any(func(word: String): return "CROWN" in word), str(words))
	_game.events.posture_changed.emit(warden, 1.0, true)
	var staggers: Array = _game.run_moments.build_page(false, {"kind": "finale", "t": 999.0, "stage": 8, "world": 4, "facts": {}}).panels.filter(func(panel): return panel.kind == "boss_stagger")
	_t.check("the page after the run calls it the same", staggers.size() == 1 and "Track Warden" in str(staggers[0]), str(staggers))
