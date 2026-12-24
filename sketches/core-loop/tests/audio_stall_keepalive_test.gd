# smoke: solo fixed-fps=60
extends SceneTree

const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const Audio := preload("res://src/presentation/audio.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")


class FakeCtx:
	extends RefCounted
	var events: Node
	var player = null
	var run: RefCounted
	var flow = null
	var spawner = null
	var calm := false


var _t := T.new("audio_stall_keepalive_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _verify_live_audio_refills_during_render_draw_stall()
	quit(_t.verdict())


func _spin_until(cond: Callable, max_chunks := 8000) -> void:
	var acc := 0
	for _chunk in max_chunks:
		if bool(cond.call()):
			break
		for i in 150000:
			acc = (acc + i) & 0x7fffffff
	if acc < 0:
		print(acc)


func _verify_live_audio_refills_during_render_draw_stall() -> void:
	Audio.reset_for_tests()
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := FakeCtx.new()
	ctx.events = events
	ctx.run = RunState.new(events, 1)
	var audio := Audio.new()
	audio.bakes_ahead = false
	audio.setup(ctx)
	audio.live_output = true
	root.add_child(audio)
	audio.bake_now()
	events.flow_changed.emit("stage")
	events.stage_entered.emit(1, false)
	var music_player := audio.get_node("MusicStream") as AudioStreamPlayer
	var stinger_player := audio.get_node("StingerStream") as AudioStreamPlayer
	var music_pb := music_player.get_stream_playback() as AudioStreamGeneratorPlayback
	var stinger_pb := stinger_player.get_stream_playback() as AudioStreamGeneratorPlayback

	# The generator rounds the requested bar up to a larger ring. Measure an empty one.
	var empty_ring := music_player.stream.instantiate_playback() as AudioStreamGeneratorPlayback
	var capacity := empty_ring.get_frames_available()

	for _i in 12:
		await process_frame
	_t.eq("Stage music lead stays at QUEUE_TARGET after stage warm pumps finish",
		audio.music_lead_frames(), AceSequencer.QUEUE_TARGET)
	_spin_until(func(): return (capacity - music_pb.get_frames_available()) <= Audio.STALL_LEAD_FRAMES - 4096)

	var draw_skips0 := music_pb.get_skips()
	var draw_stinger_skips0 := stinger_pb.get_skips()
	audio.begin_render_draw_window()
	var draw_clock0: int = audio.engine.clock
	_spin_until(func(): return int(audio.engine.clock) > draw_clock0)
	audio.end_render_draw_window()
	var draw_skips1 := music_pb.get_skips()
	var draw_stinger_skips1 := stinger_pb.get_skips()
	var draw_clock1: int = audio.engine.clock
	var queued_after := capacity - music_pb.get_frames_available()
	_t.eq("Live music ring records zero skips across a render draw stall", draw_skips1, draw_skips0)
	_t.eq("Live stinger ring records zero skips across a render draw stall", draw_stinger_skips1, draw_stinger_skips0)
	_t.check("Keepalive thread advances music clock while main thread is parked in render draw",
		draw_clock1 > draw_clock0,
		"clock %d -> %d, queued %d" % [draw_clock0, draw_clock1, queued_after])

	_spin_until(func(): return (capacity - music_pb.get_frames_available()) <= Audio.STALL_LEAD_FRAMES - 4096)
	# The build tops up only this long after the last pump, and a busy machine can drain the ring in one gulp sooner.
	ChildRuns.elapse_wall(ceili(Audio.NODE_ADD_STALL_USEC / 1000.0) + 1)
	var post_draw_clock := int(audio.engine.clock)
	var build_holder := Node3D.new()
	root.add_child(build_holder)
	for _n in 16:
		build_holder.add_child(Node3D.new())
	_t.eq("Live music ring records zero skips across a synchronous scene build", music_pb.get_skips(), draw_skips1)
	_t.check("Synchronous scene build tops up the ring on node additions",
		int(audio.engine.clock) > post_draw_clock,
		"clock %d -> %d" % [post_draw_clock, int(audio.engine.clock)])
	root.remove_child(build_holder)
	build_holder.free()

	events.flow_changed.emit("title")
	_t.eq("Late flow change adopts menu lead immediately", audio.music_lead_frames(), Harmony.BAR)
	audio.begin_render_draw_window()
	audio.end_render_draw_window()
	for _i in 10:
		await process_frame
	_t.eq("Menu flow flushes cleanly to title track", audio.engine.track, "title")

	root.remove_child(audio)
	root.remove_child(events)
	_spin_until(func(): return false, 2400)
	audio.free()
	events.free()
	Audio.reset_for_tests()
