extends SceneTree

const T := preload("res://tests/support/t.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")

# The facts of a run (run_facts.gd): set, asked, and kept by the run's save.
#
#   --plant-facts-unsaved   the save drops them

var _t := T.new("run_facts_test")


func _initialize() -> void:
	var events := GameEvents.new()
	var run := RunState.new(events)
	run.begin(ClassDef.by_id("pylon_engineer"))
	var bare: Dictionary = run.to_entrance_doc()
	_t.check("nothing has happened in a fresh run", not RunFacts.happened(run, "water_on") and RunFacts.of(run).is_empty())

	RunFacts.note(run, "water_on", true, "park_dam")
	RunFacts.note(run, "rival_1", "spared")
	RunFacts.add(run, "freed", "kest")
	RunFacts.add(run, "freed", "kest")
	RunFacts.bump(run, "kindness")
	RunFacts.bump(run, "kindness")
	var doc: Dictionary = JSON.parse_string(JSON.stringify(run.to_entrance_doc()))
	if T.plant_active("--plant-facts-unsaved"):
		doc.erase(RunFacts.KEY)
	var back := RunState.new(events)
	_t.check("a run with facts loads", back.from_entrance_doc(doc))
	for need in ["water_on", "rival_1=spared", "freed", "freed=kest", "freed>=1", "kindness=2", "kindness>=2"]:
		_t.check("after a save: %s" % need, RunFacts.happened(back, need), str(RunFacts.of(back)))
	for need in ["hoist_on", "rival_1=finished", "freed=rivet", "freed>=2", "kindness>=3"]:
		_t.check("never happened: %s" % need, not RunFacts.happened(back, need))
	RunFacts.note(back, "brindle_hooked")
	RunFacts.note(back, "bell_rung", false)
	for need in ["brindle_hooked", "brindle_hooked=true", "brindle_hooked=1", "bell_rung=0", "bell_rung=false"]:
		_t.check("one of two answers: %s" % need, RunFacts.happened(back, need))
	for need in ["brindle_hooked=0", "brindle_hooked=false", "bell_rung", "bell_rung=true", "hoist_on=true", "hoist_on=1",
			"hoist_on=0", "hoist_on=false"]:
		_t.check("and not the other: %s" % need, not RunFacts.happened(back, need))
	_t.eq("and where", RunFacts.places(back).get("water_on", []), ["park_dam"])

	var old := RunState.new(events)
	_t.check("a run saved before there were facts loads", old.from_entrance_doc(bare))
	_t.check("with none", not RunFacts.happened(old, "water_on"))
	events.free()
	quit(_t.verdict())
