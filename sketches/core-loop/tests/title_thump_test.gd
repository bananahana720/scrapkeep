extends SceneTree

const TitleStage := preload("res://src/presentation/title_stage.gd")
const Audio := preload("res://src/presentation/audio.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const T := preload("res://tests/support/t.gd")

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Harmony := preload("res://src/presentation/harmony.gd")

class Host:
	extends Node
	var audio


# A bar clock the test sets: the sounding grid's seconds since its last bar line.
class BarClock:
	extends RefCounted
	var at := INF

	func bar_since_s() -> float:
		return at


class FakeCtx:
	extends RefCounted
	var events: Node
	var player = null
	var run = RefCounted.new()
	var flow = null
	var spawner = null
	var calm = false

# A recorded title pack's bar at 127.5 BPM, four beats.
const PACK_BAR := 4.0 * 60.0 / 127.5
const FRAME := 1.0 / 60.0

var _t


func _initialize() -> void:
	_t = T.new("title_thump_test")
	# Reduced motion is process-wide and a test earlier in the warm batch may leave it on.
	HighdraftFx.preferred = false
	var host := Host.new()
	var stage = TitleStage.new()
	host.add_child(stage)
	stage.active = true
	stage._flow_state = "title"
	_without_the_call(host, stage)
	_on_the_bar(host, stage)
	_live_idle(host, stage)
	host.free()
	quit(_t.verdict())


func _without_the_call(host: Host, stage) -> void:
	host.audio = null
	_t.eq("no audio, no thump", stage.thump(), 0.0)
	host.audio = RefCounted.new()
	_t.eq("an audio without bar_since_s holds the poster still", stage.thump(), 0.0)


# One bar of frames through a 127.5 BPM grid: the thump rises on the bar line and is gone by mid-bar.
func _on_the_bar(host: Host, stage) -> void:
	var clock := BarClock.new()
	host.audio = clock
	var peak := 0.0
	var first := INF
	var start := PACK_BAR * 0.5
	var at := start
	while at < start + PACK_BAR:
		clock.at = fmod(at, PACK_BAR)
		var k: float = stage.thump()
		if k > 0.0 and first == INF:
			first = at
		peak = maxf(peak, k)
		at += FRAME
	_t.check("from mid-bar, the thump rises on the next bar line", absf(first - PACK_BAR) < FRAME * 1.5 and peak > 0.8,
		"first %.3f s (bar line %.3f s), peak %.2f" % [first, PACK_BAR, peak])
	clock.at = PACK_BAR * 0.5
	_t.eq("and is gone by mid-bar", stage.thump(), 0.0)
	clock.at = INF
	_t.eq("no music sounding, no thump", stage.thump(), 0.0)
	clock.at = 0.0
	stage._flow_state = "class_select"
	_t.eq("pilot select holds the poster still", stage.thump(), 0.0)
	stage._flow_state = "title"
	HighdraftFx.preferred = true
	_t.eq("reduced motion holds the poster still", stage.thump(), 0.0)
	HighdraftFx.preferred = false
	_t.check("on the bar line, a full thump", stage.thump() > 0.99)


func _live_idle(host: Host, stage) -> void:
	var events := GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = events
	var audio := Audio.new()
	audio.setup(ctx)
	audio.sound_ready = true
	var engine: MusicEngine = audio.engine
	engine.schedule_restart(0, MusicEngine.PLAY, 0)
	engine.render(1)
	events.flow_changed.emit("title")
	audio._flush_flow()
	engine.render(engine.bar_len() * 2)
	_t.check("the title's music plays in IDLE", engine.mode == MusicEngine.IDLE, "mode %d" % engine.mode)
	host.audio = audio
	var peak := 0.0
	var block := maxi(1, engine.bar_len() / 64)
	for i in 66:
		engine.render(block)
		peak = maxf(peak, stage.thump())
	_t.check("the live title thumps within one bar in IDLE", peak > 0.5, "peak %.2f" % peak)
	_recorded_grid(audio, stage)
	host.audio = null
	audio.free()
	events.free()

# The recorded menu at 127 BPM and the procedural band at 172 BPM share a playback head.
func _recorded_grid(audio: Node, stage: Node) -> void:
	var tape := Ace.new("")
	tape.mode = "menu"
	tape.section = "calm"
	tape.origin = 347
	tape.grid_beat = 20833
	tape.grid_bar = tape.grid_beat * 4
	audio.ace = tape
	audio.engine.grid = tape
	audio.live_output = false
	for tick in [0, 1, 2, 3, 4, 7, 8]:
		tape.clock = tape.origin + tick * tape.grid_beat
		audio.engine.clock = tape.clock
		_t.eq("the poster pulses only on recorded downbeats at beat %d" % tick, stage.thump() > 0.99, tick % 4 == 0)
	audio.muted = true
	_t.eq("the poster rests with the music muted", stage.thump(), 0.0)
	audio.muted = false
	audio.volumes["Music"] = 0.0
	_t.eq("the poster rests at zero music volume", stage.thump(), 0.0)
	audio.volumes["Music"] = 0.8
	audio.engine.mode = MusicEngine.PLAY
	for lead in [-1900, 0, 2311, 6650]:
		tape.clock = tape.origin + tape.grid_bar * 2 + lead
		audio.engine.clock = tape.clock
		_t.near("the recorded beat is the contact reference at %d frames" % lead, audio.beat_offset_s(), float(lead) / Harmony.RATE, 0.00001)
	# An odd beat length cannot be divided into equal integer eighths.
	for parts in [2, 4]:
		var base := tape.origin + 257 * tape.grid_beat
		for i in parts:
			var line: int = base + i * tape.grid_beat / parts
			for at in [line - 1, line]:
				tape.clock = at
				audio.engine.clock = at
				_t.eq("division %d/%d stays in sync after 257 beats at %d" % [i, parts, at], audio.next_grid(parts), line)
	audio.engine.grid = null
	audio.ace = null
