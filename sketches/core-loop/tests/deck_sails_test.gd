extends SceneTree

# The sails on the high decks: rolled up until the mountain comes down, then open for the rest of the run, saved with it.

const T := preload("res://tests/support/t.gd")
const DeckSails := preload("res://src/presentation/deck_sails.gd")
const RunState := preload("res://src/core/run_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Events := preload("res://src/core/game_events.gd")

var t := T.new("deck_sails_test")


func _initialize() -> void:
	_run.call_deferred()


func _sails(events, run) -> DeckSails:
	var sails := DeckSails.new()
	root.add_child(sails)
	for at in [Vector3(0, 0, 170), Vector3(0, 0, -400)]:
		sails.hang(at, Vector2.RIGHT, StandardMaterial3D.new())
	sails.watch(events, run)
	return sails


func _run() -> void:
	var events := Events.new()
	root.add_child(events)
	var run := RunState.new(events, 7)
	run.begin(ClassDef.by_id("runner_gunner"))
	run.enter_stage(5)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var old: Dictionary = JSON.parse_string(JSON.stringify(run.to_entrance_doc()))
	t.check("a run without open sails writes nothing new", not old.has("sails_out"))
	var sails := _sails(events, run)
	t.eq("rolled up at first", sails.open_share(), 0.0)
	events.world_fact.emit("wall_crumbled", Vector3.ZERO)
	for tick in 30:
		await process_frame
	t.eq("nothing else opens them", sails.open_share(), 0.0)
	run.sails_out = not T.plant_active("--plant-forget")
	events.world_fact.emit(DeckSails.FACT, Vector3(0, 52, 600))
	for tick in 1200:
		await process_frame
		if sails.open_share() >= 1.0:
			break
	t.eq("the freed wind opens all of them", sails.open_share(), 1.0)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(run.to_entrance_doc()))
	var again := RunState.new(events, 7)
	t.check("the save loads", again.from_entrance_doc(saved), RunState.validate_entrance_doc(saved))
	t.eq("a loaded run finds them open", _sails(events, again).open_share(), 1.0)
	t.check("a save from before this field loads", again.from_entrance_doc(old), RunState.validate_entrance_doc(old))
	sails.watch(events, again)
	t.eq("and finds them rolled up", sails.open_share(), 0.0)
	run.begin(ClassDef.by_id("runner_gunner"))
	t.check("a new run starts with rolled sails", not run.sails_out)
	quit(t.verdict())
