extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

# Carry a queued Warden release into Brindle, then check the live melody
# through three phases and a retry. The stub supplies the untracked Oggs.

const MANIFEST := "res://assets/music_ace/anthem_brindle/manifest.json"
# Made with: ffmpeg -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=2" -ac 2 -c:a libvorbis -q:a 0 tone.ogg
const TONE := "res://tests/fixtures/ace_stub/tone.ogg"

var t := T.new("ace_arena_release_test")


func _initialize() -> void:
	_run.call_deferred()


func _stub_pack() -> String:
	var dir := ProjectSettings.globalize_path("user://ace_stub/anthem_brindle")
	DirAccess.make_dir_recursive_absolute(dir)
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var tone := FileAccess.get_file_as_bytes(TONE)
	for clip in manifest["clips"].values():
		for stem in clip["files"]:
			var out := FileAccess.open(dir.path_join(String(clip["files"][stem])), FileAccess.WRITE)
			out.store_buffer(tone)
	var path := dir.path_join("manifest.json")
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(manifest))
	return path


# Pumps the real mix (synth band and the live ACE band) so commits are sent and run.
func _pump(audio, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio._pump(mini(4096, until - audio.engine.clock))


# The calm arena (threat 0, no approach or chain): the melody stem still sits at or above the
# band engine's boss floor, as the synth band's melodic layers do (music_brindle_release_test).
func _melody_up(audio, ace, label: String) -> void:
	var engine = audio.engine
	var floor_now: float = engine._floor()
	t.check("%s: the installed boss band is playing" % label,
		audio.ace == ace and ace.active() and ace.mode == "warden" and not ace.voices.is_empty())
	t.check("%s: calm arena (control)" % label, ace.pressure == 0.0 and engine.track in ["brindle"],
		"pressure=%.2f track=%s section=%s" % [ace.pressure, engine.track, engine.section])
	t.check("%s: melody stem at the boss floor" % label, floor_now > 0.0 and ace.parameter_gain("other") >= floor_now - 1e-6,
		"other_gain=%.2f band floor=%.2f released=%s" % [ace.parameter_gain("other"), floor_now, ace.parameter_released])


func _queued_release(ace) -> bool:
	return ace.actions.any(func(a): return a["type"] == "parameters" and a["released"])


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	var audio = game.presentation.audio
	# Supply the pack before the first flow flush can cache a missing-stem fallback.
	var manifest := _stub_pack()
	audio.ace_manifest = manifest
	await process_frame
	audio.bake_now()
	audio.set_process(false)
	var engine = audio.engine
	game.ctx.calm = true
	Harness.start_run(game)
	audio._flush_flow()
	game.flow.enter_stage(2, Vector3.ZERO, false)
	audio._flush_flow()
	game.run.mass = 100.0

	var stub: Ace = audio.ace
	if not t.check("stub stem pack loads", stub != null and stub.ready() and audio.ace_manifest == manifest, audio.ace_missing):
		game.queue_free()
		await process_frame
		quit(t.verdict())
		return
	t.check("stub plays as the live ACE band", stub.parameter_enabled and stub.active())

	var phrase: int = engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	_pump(audio, phrase + 1)
	game.flow._unseal()
	audio._flush_flow()
	_pump(audio, phrase + 1)
	t.check("flume Warden break releases the stems (control)", stub.parameter_released and stub.parameter_gain("other") == 0.0,
		"released=%s other=%.2f" % [stub.parameter_released, stub.parameter_gain("other")])
	# A Warden-break commit still in the queue when the run reaches the arena.
	stub.commit_parameters(engine.clock + phrase, stub.parameters, true, false, "")
	t.check("a release commit is queued (control)", _queued_release(stub))

	game.flow.enter_boss(Vector3.ZERO)
	game.boss.set_physics_process(false)
	t.check("arena entry clears the stems' release at once", not stub.parameter_released, "released=%s" % stub.parameter_released)
	t.check("arena entry voids the queued release", not _queued_release(stub))
	t.check("arena entry clears the engine's committed release", not engine.parameter_committed_released)
	_pump(audio, phrase * 2)
	t.check("stems stay open past the queued commit", not stub.parameter_released and stub.parameter_layer_log.all(func(e): return e["at"] < engine.clock - phrase * 2 or not e["released"]))
	_melody_up(audio, stub, "phase 1")
	for phase in [2, 3]:
		game.boss.jump_to_phase(phase)
		audio._flush_flow()
		_pump(audio, phrase * 2)
		_melody_up(audio, stub, "phase %d" % phase)
	# Brindle's own pack, when it loads after the arena opens, is primed from the engine.
	audio._prime_band_parameters()
	t.check("a newly primed ACE band starts open", not stub.parameter_released)

	# A retry clears it again, from any later release.
	stub.parameter_released = true
	stub.commit_parameters(stub.clock + phrase, stub.parameters, true, false, "")
	game.flow._retry_arena()
	t.check("arena retry clears the stems' release and voids the queued one", not stub.parameter_released and not _queued_release(stub))
	audio._flush_flow()
	_pump(audio, phrase * 2)
	_melody_up(audio, stub, "after retry")

	game.queue_free()
	await process_frame
	quit(t.verdict())
