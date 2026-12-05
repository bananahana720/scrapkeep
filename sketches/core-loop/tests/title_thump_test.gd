extends SceneTree

const TitleStage := preload("res://src/presentation/title_stage.gd")
const Audio := preload("res://src/presentation/audio.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const T := preload("res://tests/support/t.gd")
const Comfort := preload("res://src/core/comfort.gd")

class Host:
	extends Node
	var audio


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

const PACK_BAR := 4.0 * 60.0 / 127.5
const FRAME := 1.0 / 60.0

var _t


func _initialize() -> void:
	_t = T.new("title_thump_test")
	Comfort.reduced_motion = false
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
	Comfort.reduced_motion = true
	_t.eq("reduced motion holds the poster still", stage.thump(), 0.0)
	Comfort.reduced_motion = false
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
	if not audio.has_method("bar_since_s"):
		_t.eq("without audio.bar_since_s() the title holds still", stage.thump(), 0.0)
		_t.skip("the live title thumps within one bar in IDLE", "audio.gd has no bar_since_s() yet (the Sound thread's file)")
	else:
		var peak := 0.0
		var block := maxi(1, engine.bar_len() / 64)
		for i in 66:
			engine.render(block)
			peak = maxf(peak, stage.thump())
		_t.check("the live title thumps within one bar in IDLE", peak > 0.5, "peak %.2f" % peak)
	host.audio = null
	audio.free()
	events.free()
