extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const Ctx := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunState := preload("res://src/core/run_state.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# A rescue whose completion plays a story sting plays the rescue fanfare ducked under it, in every
# world: the fanfare fires first, so the audio director opens the duck from the quest itself.
#   sting  completing each quest on its world's first stage of a real game starts a story sting
#          (Rivet in World 1, Kest's dig in World 2, Tally's isles in World 3), and the night-shift
#          salvage cage starts none
#   level  on a fresh director each, the fanfare of a quest with a sting logs STORY_DUCK_DB below
#          the plain fanfare, and the fanfare of a quest with none logs at the plain level
# No clock runs: every rescue is one emitted fact and the cue log read after it.

# Every quest a rescue_completed carries, with the world it completes in. kest and tally are the
# pilots' own names, which their flourish rows also answer to.
const QUESTS := {"rivet": 1, "dig": 2, "kest": 2, "isles": 3, "tally": 3, ShiftVariants.NIGHT_SHIFT_CAGE_QUEST: 1}
const WANT_STING := ["rivet", "dig", "kest", "isles", "tally"]

var _t := T.new("rescue_sting_duck_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	var stings := await _stings()
	var plain := _fanfare_db("")
	_t.check("10 a plain fanfare logs its level", not is_nan(plain), str(plain))
	for quest in QUESTS:
		var level := _fanfare_db(quest)
		var stung: bool = stings.get(quest, false)
		var want := plain + (Audio.STORY_DUCK_DB if stung else 0.0)
		_t.near("11 %s (World %d, %s) logs its fanfare at %.2f dB" % [quest, QUESTS[quest], "sting" if stung else "no sting", want],
			level, want, 0.01)
	quit(_t.verdict())


# Which quests start a story sting when completed on their world's first stage of a real game.
func _stings() -> Dictionary:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	var audio = game.presentation.audio
	var player = game.presentation.flourish
	audio.set_process(false)
	audio.bake_now()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	var out := {}
	for quest in QUESTS:
		player.stop_all()
		game.ctx.run.stage = game.ctx.stages.first_of(QUESTS[quest])
		var mark: int = audio.cue_log_total
		game.events.rescue_completed.emit(quest)
		var hits: Array = audio.cues_since(mark).filter(func(entry): return entry[0] == Audio.STORY_KIND)
		out[quest] = not hits.is_empty()
		_t.eq("01 %s completed in World %d starts %s" % [quest, QUESTS[quest], "a story sting" if quest in WANT_STING else "no story sting"],
			hits.size(), 1 if quest in WANT_STING else 0)
	player.stop_all()
	game.free()
	for i in 2:
		await process_frame
	return out


# The level a fresh director logs the rescue fanfare at: for quest's completion, or played plain
# when quest is "". NAN when it logs none.
func _fanfare_db(quest: String) -> float:
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := Ctx.new()
	ctx.events = events
	ctx.run = RunState.new(events)
	ctx.tuning = Tuning.new()
	ctx.stages = StageDefs
	ctx.flow = Flow.new()
	var audio := Audio.new()
	root.add_child(audio)
	audio.setup(ctx)
	audio.set_process(false)
	audio.sound_ready = true
	if quest == "":
		audio.play("rescue_completed")
	else:
		events.rescue_completed.emit(quest)
	var heard: Array = audio.cue_log.filter(func(entry): return entry[0] == "rescue_completed" and entry[2] == "now")
	var level := float(heard[0][5]) if heard.size() == 1 else NAN
	audio.free()
	events.free()
	ctx.flow.free()
	return level
