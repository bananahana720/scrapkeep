extends SceneTree

const Game := preload("res://src/game.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# The Warden owns its pivot through the home release even on a flat modifier or remix.
# The Oggs are gitignored, so a cloud checkout plays the stub tone tree: this proves which pack
# and section play, never how they sound.

const FIGHT_S := 8.0
const AFTER_BREAK_S := 32.0
const FRAME := 735

var t := T.new("warden_keeps_flat_run_loop_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	await _plain()
	for run in [["a par-time run", "modifier-par"], ["a keeper's gamble", "modifier-curse"], ["a remix stage", "secret-dig-dub"]]:
		await _flat_run(run[0], run[1])
	quit(t.verdict())


func _plain() -> void:
	var label := "a plain run"
	var game := _boot({})
	var heard := await _journey(game, 1)
	print("JOURNEY %s: %s" % [label, heard.text])
	t.check("%s: the stage band pivots into its fight sections" % label, heard.fight_sections.size() > 0, heard.text)
	t.check("%s: the band holds its breath at the Warden's break" % label, heard.breath, heard.text)
	game.queue_free()
	await process_frame


func _flat_run(label: String, loop: String) -> void:
	var game := _boot({"par": true} if loop == "modifier-par" else {})
	var stage := 1
	if loop == "modifier-curse":
		game.run.add_curse("keeper", 1, "custom")
		game.build.sync_curses()
		stage = 2
	elif loop == "secret-dig-dub":
		game.presentation.audio.set_remixes({"2-2": loop})
		stage = _stage_in(game, "2-2")
	var heard := await _journey(game, stage)
	print("JOURNEY %s: %s" % [label, heard.text])
	var pack := loop.replace("_", "-")
	t.check("%s: the run's flat loop plays before the Warden" % label, heard.before == pack and heard.flat_before, heard.text)
	t.check("%s: the stage takes over on the next bar" % label, heard.on_bar and heard.sectioned and not heard.fight_sections.is_empty(), heard.text)
	t.check("%s: the break plays through home before the loop returns" % label,
		heard.breath and heard.restored and heard.after == pack, heard.text)
	game.queue_free()
	await process_frame


func _boot(modifiers: Dictionary) -> Game:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.build.set_modifiers(modifiers)
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	return game


# Plays the stage, engages its Warden, then breaks it, and reports what the band played.
func _journey(game: Game, stage: int) -> Dictionary:
	var audio = game.presentation.audio
	if stage != 1:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		game.player.set_frozen(true)
		audio.advance_music(0)
	_pump(audio, roundi(44100.0 * 3.0))
	var heard := {"before": String(audio.music_state()["pack"]), "flat_before": audio.ace_playing() and audio.ace.flat,
		"packs": [], "fight_sections": [], "breath": false, "text": ""}
	var steps: Array[String] = ["%s (%s)" % [heard.before, "flat" if heard.flat_before else "sectioned"], "engage"]
	var bar: int = audio.engine.next_bar()
	game.events.warden_engaged.emit(stage)
	audio.advance_music(0)
	var band = audio.ace
	heard.on_bar = band.pending.get("at", -1) == bar
	heard.sectioned = not band.flat and band.clips.size() == 8 and audio.ace_manifest == Rows.resolve(stage, "", game.ctx.stages).ace_manifest
	var engaged: int = audio.engine.clock
	_record(audio, FIGHT_S, heard, steps, false, engaged)
	steps.append("break at %.2f s" % ((audio.engine.clock - engaged) / 44100.0))
	game.events.beacon_unsealed.emit(stage)
	audio.advance_music(0)
	_record(audio, AFTER_BREAK_S, heard, steps, true, engaged)
	heard.after = audio.music_state().pack
	heard.restored = band.events_log.any(func(event): return event[0] == "release" and event[2] == "home" and audio.ace.origin in [event[1], event[1] + band.grid_bar])
	heard.text = " > ".join(steps)
	return heard


# Notes each change of pack, mode or section, timed in seconds from the engage.
func _record(audio, seconds: float, heard: Dictionary, steps: Array[String], after_break: bool, engaged: int) -> void:
	var until: int = audio.engine.clock + roundi(44100.0 * seconds)
	var last := ""
	while audio.engine.clock < until:
		audio.advance_music(FRAME)
		var ace = audio.ace
		var pack := String(audio.music_state()["pack"])
		var now := "%s %s/%s" % [pack, ace.mode, ace.section]
		if now != last:
			last = now
			steps.append("%s at %.2f s" % [now, (audio.engine.clock - engaged) / 44100.0])
		if not after_break and pack != "" and not pack in heard.packs:
			heard.packs.append(pack)
		if not after_break and ace.mode == "warden" and ace.section not in ["", "calm", "travel", "pivot"] and not ace.section in heard.fight_sections:
			heard.fight_sections.append(ace.section)
		if after_break and ace.section == "break":
			heard.breath = true


func _stage_in(game: Game, zone: String) -> int:
	for stage in range(1, 40):
		if "%d-%d" % [game.ctx.stages.world_of(stage), game.ctx.stages.local(stage)] == zone:
			return stage
	return -1


func _pump(audio, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(FRAME, until - audio.engine.clock))
