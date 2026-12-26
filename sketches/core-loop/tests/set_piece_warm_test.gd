extends SceneTree

# Every model a Flume set piece loads is on one of the park's warm lists, so none is read off the disk mid-game.
# (a) the set pieces, built as they are drawn, ask for their models through the one loader;
# (b) each model asked for is on a warm list;
# (c) no set piece loads a model past that loader, where (b) would not see it.
# PLANT --plant-unlisted -> [(b) every one is on a warm list]: (b) a set piece asks for a model no list names

const T := preload("res://tests/support/t.gd")
const ParkAssets := preload("res://src/presentation/park_assets.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const SetPieceModels := preload("res://src/world/set_piece_models.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const DominoRun := preload("res://src/world/domino_run.gd")
const Destructibles := preload("res://src/world/destructibles.gd")

const SET_PIECES := ["res://src/world/flume_chute.gd", "res://src/world/domino_run.gd", "res://src/world/domino_view.gd"]

var t := T.new("set_piece_warm_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = ParkSchema.read_file("res://src/world/park/park_flume.json").data
	var ground := ParkGround.ground("park_flume")
	SetPieceModels.reset_for_tests()
	var dress := func(_kind: String) -> Material: return StandardMaterial3D.new()
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": []}, {"no_visuals": true})
	for row: Dictionary in park.chute_rows:
		var chute := FlumeChute.new()
		root.add_child(chute)
		chute.setup(row, ground, pieces, dress)
	for row: Dictionary in park.domino_rows:
		var run := DominoRun.new()
		root.add_child(run)
		run.setup(null, row, ground, dress)
	if T.plant_active("--plant-unlisted"):
		SetPieceModels.scene("barge")
	var asked := SetPieceModels.asked()
	t.check("(a) the chute and the slabs ask for their models", asked.size() >= 16, "%d models" % asked.size())
	var listed := ParkAssets.paths("park_flume")
	var cold := asked.filter(func(path: String) -> bool: return path not in listed)
	t.eq("(b) every one is on a warm list", cold, [])
	var past := []
	var loads := RegEx.create_from_string("\\b(pre)?load\\([^)]*(\\.glb|MODELS)")
	for script: String in SET_PIECES:
		for found in loads.search_all(FileAccess.get_file_as_string(script)):
			past.append("%s: %s" % [script.get_file(), found.get_string()])
	t.eq("(c) and none is loaded past the loader", past, [])
	quit(t.verdict())
