extends SceneTree

# PLANT --plant-mind-named -> [MossBubble 3-2 no name card introduces the boss], [MossBubble 3-2 Crown pre-boss intro surfaces Foreman crown line]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const PrologueRows := preload("res://src/core/prologue_rows.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const CALL := "call.spillway.trestle"
const PilotStory := preload("res://src/core/pilot_story.gd")
const Profile := preload("res://src/core/profile.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const MachineNear := preload("res://tests/support/machine_near.gd")

# Longer than a beat of any track (moss_bubble.gd _beat_release_ready).
const A_BEAT_S := 0.5

var _t := T.new("tom_story_breathing_test")
var _game
var _bubble
var _profile_seq := 0


class MockEngine extends RefCounted:
	var clock := 0
	var _blen := 16744 # ~172 BPM at 48kHz
	var _bpm := 172.0

	func beat_len() -> int:
		return _blen

	func bpm() -> float:
		return _bpm


class MockAudio extends RefCounted:
	var engine: MockEngine

	func _init() -> void:
		engine = MockEngine.new()

	func call_in(_kind: String, _speaker: String, _text: String) -> float:
		return 2.0

	func call_end() -> void:
		pass


func _initialize() -> void:
	_run()


func _fresh_profile() -> Profile:
	_profile_seq += 1
	var p := Profile.new("user://tom-story-breathing-%d-%d.json" % [OS.get_process_id(), _profile_seq])
	p.can_save = false
	return p


func _quiet() -> void:
	_game.ctx.screen_busy.fight_over()
	_settle_ball()
	_bubble.stand_down()
	_bubble.hide()
	_bubble._process(LoreRows.CALL_GAP_S + 2.0)


# A held call comes up on the music's next beat, and stepping the bubble by hand does not move the
# music. The first step starts the wait for that beat, the second one outlasts it.
func _step_past_beat(seconds: float) -> void:
	_bubble._process(seconds)
	_bubble._process(A_BEAT_S)


# The zone's hello and the act's opening are heard again, as on a first visit.
func _unplayed(zone: String, act: int) -> void:
	_bubble._zones_played.erase(zone)
	_bubble._acts_played.erase(act)


func _row(id: String) -> Dictionary:
	for r in LoreRows.CALLS + LoreRows.WORLD_CALLS:
		if r["id"] == id:
			return r
	return {}


func _said_call(id: String) -> bool:
	var r := _row(id)
	return _bubble.visible and _bubble.text == "%s: %s" % [LoreRows.SPEAKERS[r["speaker"]], LoreRows.call_text(r, _game.run.run_seed)]


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.world.set_physics_process(false)
	_game.world.activities.set_physics_process(false)
	_game.player.set_physics_process(false)
	_game.camera.set_physics_process(false)
	_bubble = _game.get_node("Workshop").bubble
	# The radio's own manners, without the chooser (line_director_test) deciding who talks next.
	_game.ctx.lines.set_physics_process(false)
	_game.ctx.lines = null
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The pack fights below are the crowd score emitted by hand, which is one only with a machine near.
	MachineNear.stand(_game)
	for i in 4:
		await physics_frame
	# The stage card and the driving lesson hold the screen at a run's start, and lines wait for them.
	_stage_card_gone()
	_bubble._process(0.1)

	_check_w1_no_prologue_prepend()
	_check_yard_pack_fight_breathing_beat()
	_check_urgent_words_immediate()
	_check_stale_combat_drop_trap()
	_check_beat_quantized_release()
	await _check_wire_hint()
	await _check_w2_w3_act_briefings()
	await _check_stage6_foreman_crown_line()

	_game.free()
	quit(_t.verdict())


func _stage_card_gone() -> void:
	ClearScreen.cards(_game)


# The one world call of this park that the radio still carries, not yet heard.
func _radio_call() -> void:
	_bubble._calls_played.erase(CALL)
	_game.events.world_fact.emit("trestle_landed", Vector3.ZERO)


# Nothing new comes up for a ball that is thrown or just hit, and these checks are about lines: the
# ball is at rest, and the screen's own clock has run past any hit from the check before.
func _settle_ball() -> void:
	_game.player.state.grounded = true
	_game.player.state.velocity = Vector3.ZERO
	_game.ctx.screen_busy.step(_game.ctx.screen_busy.HIT_S + 0.1)


func _check_w1_no_prologue_prepend() -> void:
	var first_w1 := "%s: %s" % [PrologueRows.ROWS[0]["speaker"], PrologueRows.ROWS[0]["text"]]
	_t.check("W1 Stage 1 does not prepend PrologueRows", _bubble.text != first_w1 and _bubble._exchange.size() == 3,
		"bubble '%s', len %d" % [_bubble.text, _bubble._exchange.size()])
	_bubble.dismiss_exchange()


func _check_yard_pack_fight_breathing_beat() -> void:
	var events = _game.events
	var busy = _game.ctx.screen_busy
	_quiet()
	events.pressure_changed.emit(0.85)
	_t.check("yard pack fight sets ScreenBusy.fighting()", busy.fighting() and not _bubble._fight(),
		"busy %s, hard_fight %s" % [busy.fighting(), _bubble._fight()])
	_radio_call()
	_t.check("non-urgent call deferred during ScreenBusy.fighting() (0% overlap)",
		not _bubble.visible and _bubble._deferred_call.get("id", "") == CALL,
		"visible %s, deferred %s" % [_bubble.visible, _bubble._deferred_call.get("id", "")])
	_bubble._process(0.5)
	_t.check("still held while yard pack fight continues", not _bubble.visible and not _bubble._deferred_call.is_empty(),
		"visible %s" % _bubble.visible)
	events.pressure_changed.emit(0.05)
	_t.check("pack fight clears ScreenBusy.fighting()", not busy.fighting(), "busy %s" % busy.fighting())
	_bubble._process(0.6)
	_t.check("held during 1.2s post-fight breathing beat (at 0.6s)", not _bubble.visible and not _bubble._deferred_call.is_empty(),
		"visible %s, quiet %.2f" % [_bubble.visible, _bubble._breathe_quiet])
	_step_past_beat(0.7)
	_t.check("deferred call releases after 1.2s breathing beat", _said_call(CALL),
		"bubble '%s'" % _bubble.text)
	events.pressure_changed.emit(0.85)
	_bubble._process(0.1)
	_t.check("trap: active non-urgent call hushes when yard pack fight starts", _bubble._hold <= 0.0,
		"hold %.2f" % _bubble._hold)
	events.pressure_changed.emit(0.05)


func _check_urgent_words_immediate() -> void:
	var events = _game.events
	_quiet()
	events.pressure_changed.emit(0.85)
	_t.check("the screen is open to an urgent word in a yard pack fight", _bubble.open_for_line(true))
	_bubble.say_line("moss", "Seal it. Now.", true)
	_bubble._process(0.1)
	_t.check("an urgent word is NOT hushed by ongoing combat", _bubble.visible and _bubble._hold > 0.0,
		"visible %s, hold %.2f" % [_bubble.visible, _bubble._hold])
	events.pressure_changed.emit(0.05)


func _check_stale_combat_drop_trap() -> void:
	var events = _game.events
	_quiet()
	events.pressure_changed.emit(0.85)
	_radio_call()
	_t.check("trap setup: the call is deferred in combat", _bubble._deferred_call.get("id", "") == CALL,
		"deferred %s" % _bubble._deferred_call.get("id", ""))
	_bubble._process(MossBubble.CALL_DEFER_FRESH_S + 0.2)
	events.pressure_changed.emit(0.05)
	_bubble._process(MossBubble.CALL_BREATHE_S + 0.2)
	var played: bool = _bubble._calls_played.has(CALL)
	_t.check("trap: combat-deferred call expires after 12.0s TTL",
		not _bubble.visible and _bubble._deferred_call.is_empty() and not played,
		"visible %s, played %s" % [_bubble.visible, played])


func _check_beat_quantized_release() -> void:
	var events = _game.events
	_quiet()
	var prev_audio = _game.presentation.audio
	var mock := MockAudio.new()
	mock.engine.clock = 8372 # Mid-beat (phase 0.5 at 172 BPM)
	_game.presentation.audio = mock
	events.pressure_changed.emit(0.85)
	_radio_call()
	events.pressure_changed.emit(0.05)
	_bubble._process(1.22)
	_t.check("Proto S-C waits for next 172 BPM beat when engine is mid-beat",
		not _bubble.visible and _bubble._deferred_call.get("id", "") == CALL,
		"visible %s, beat_wait_from %d" % [_bubble.visible, _bubble._beat_wait_from])
	mock.engine.clock = 16744
	_bubble._process(0.05)
	_t.check("Proto S-C releases cleanly on next 172 BPM beat boundary", _said_call(CALL),
		"bubble '%s'" % _bubble.text)
	_game.presentation.audio = prev_audio


func _check_wire_hint() -> void:
	# The last radio line just ended. A long fight breaks out before the gap elapses.
	_bubble.hush()
	_bubble.hide()
	var events = _game.events
	events.pressure_changed.emit(0.85)
	# A run that would draw the west rim, which lies behind where the crane falls: the radio has to
	# name the room the park opens, and that is the one ahead.
	var usual: int = _game.run.run_seed
	while PilotStory.patch_spot("patch.wire.w1", _game.run.run_seed, "park_dam").site != "west_rim_bench":
		_game.run.run_seed += 1
	events.enemy_killed.emit("rogue_crane", Vector3(0.0, 0.0, 400.0), 0)
	_bubble._process(LoreRows.CALL_GAP_S + 1.0)
	_t.check("The wire clue stays out of combat", not _bubble.visible)
	events.activity_done.emit("hold_the_relay", Vector3.ZERO)
	_game.ctx.screen_busy.fight_over()
	_step_past_beat(MossBubble.CALL_BREATHE_S + 0.1)
	var spot := PilotStory.patch_spot("patch.wire.w1", _game.run.run_seed, "park_dam", 400.0)
	_t.eq("The room lies ahead of where the crane fell", spot.site, "powerhouse")
	_game.run.run_seed = usual
	_t.check("The first quiet beat names this run's wall", _bubble.visible and spot["call"] in _bubble.text, _bubble.text)
	events.world_fact.emit("patch.wire.w1", Vector3.ZERO)
	for frame in ceili((MossBubble.FADE + 0.15) * Engine.physics_ticks_per_second):
		await physics_frame
	_settle_ball()
	_step_past_beat(MossBubble.CALL_BREATHE_S + 0.1)
	_t.check("Opening the wall replaces the directions with the voice inside",
		_bubble.visible and _bubble.caller() == "patch"
		and PilotStory.PATCH_TRAIL["patch.wire.w1"]["call"].has(_bubble.text.trim_prefix("Patch: ")), _bubble.text)
	_quiet()
	events.enemy_killed.emit("rogue_crane", Vector3.ZERO, 0)
	_bubble._process(0.1)
	_t.check("The same rogue never repeats the directions", not _bubble.visible)

	_game.flow.enter_stage(2, Vector3.ZERO, false)
	await physics_frame
	_stage_card_gone()
	_bubble._process(0.1)
	_t.check("The Flume crew is still talking", _bubble.visible and _bubble.caller() != "patch", _bubble.text)
	events.pressure_changed.emit(0.85)
	events.enemy_killed.emit("rogue_crane", Vector3.ZERO, 0)
	_game.ctx.screen_busy.fight_over()
	_step_past_beat(MossBubble.CALL_BREATHE_S + 0.1)
	var flume := PilotStory.patch_spot("patch.wire.w1", _game.run.run_seed, "park_flume")
	_t.check("A route clue takes the next quiet beat without a key press", _bubble.visible and flume.call in _bubble.text, _bubble.text)
	_quiet()


func _check_w2_w3_act_briefings() -> void:
	_quiet()
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	await physics_frame
	_stage_card_gone()
	_bubble._process(0.1)
	var w2_rows := PrologueRows.for_world(2)
	_t.check("Stage 3 first entry opens with PrologueRows.for_world(2)[0]",
		_bubble.visible and _bubble.text == "%s: %s" % [w2_rows[0]["speaker"], w2_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_t.check("Stage 3 exchange bundles 3 act rows before zone exchange",
		_bubble._exchange.size() == w2_rows.size() + 3 and _bubble._exchange[1] == w2_rows[1] and _bubble._exchange[2] == w2_rows[2],
		"exchange size %d" % _bubble._exchange.size())
	_bubble.dismiss_exchange()

	_unplayed("2-1", 2)
	_game.flow.enter_stage(3, Vector3.ZERO, true)
	await physics_frame
	_stage_card_gone()
	_bubble._process(0.1)
	_t.check("Stage 3 retry skips PrologueRows.for_world(2)",
		_bubble.text != "%s: %s" % [w2_rows[0]["speaker"], w2_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_bubble.dismiss_exchange()

	_game.flow.enter_stage(5, Vector3.ZERO, false)
	await physics_frame
	_stage_card_gone()
	_bubble._process(0.1)
	var w3_rows := PrologueRows.for_world(3)
	_t.check("Stage 5 first entry opens with PrologueRows.for_world(3)[0]",
		_bubble.visible and _bubble.text == "%s: %s" % [w3_rows[0]["speaker"], w3_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_t.check("Stage 5 exchange bundles 3 act rows before zone exchange",
		_bubble._exchange.size() == w3_rows.size() + 3 and _bubble._exchange[1] == w3_rows[1] and _bubble._exchange[2] == w3_rows[2],
		"exchange size %d" % _bubble._exchange.size())
	_bubble.dismiss_exchange()

	_unplayed("3-1", 3)
	_game.flow.enter_stage(5, Vector3.ZERO, true)
	await physics_frame
	_stage_card_gone()
	_bubble._process(0.1)
	_t.check("Stage 5 retry skips PrologueRows.for_world(3)",
		_bubble.text != "%s: %s" % [w3_rows[0]["speaker"], w3_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_bubble.dismiss_exchange()


func _check_stage6_foreman_crown_line() -> void:
	_quiet()
	var nominal_seed := -1
	for s in 64:
		_game.run.run_seed = s
		if StageModifier.for_stage(_game.run, _game.ctx.terrain, 6).is_empty():
			nominal_seed = s
			break
	_t.check("found Stage 6 nominal seed", nominal_seed >= 0, "seed %d" % nominal_seed)
	_game.run.run_seed = nominal_seed

	var p_dormant := _fresh_profile()
	p_dormant.set_stat("habit.runs_total", 2.0)
	p_dormant.set_stat("habit.trade_risk", 6.0)
	var dormant_card := StageModifier.card_line(_game.run, _game.ctx.terrain, 6, p_dormant, [])
	_t.check("dormant profile (< 3 runs) gets standard Stage 6 nominal memo",
		dormant_card in StageModifier.NOMINAL, "card '%s'" % dormant_card)

	var p_vet := _fresh_profile()
	p_vet.set_stat("habit.runs_total", 4.0)
	p_vet.set_stat("habit.trade_risk", 6.0)
	var expected_crown := PilotStory.foreman_crown_line(nominal_seed, p_vet, [], _game.run)
	_t.check("veteran profile produces non-empty foreman_crown_line", expected_crown != "", "crown '%s'" % expected_crown)
	var vet_card := StageModifier.card_line(_game.run, _game.ctx.terrain, 6, p_vet, [])
	_t.eq("Stage 6 card_line surfaces foreman_crown_line for >= 3 runs", vet_card, expected_crown)

	var s5_card := StageModifier.card_line(_game.run, _game.ctx.terrain, 5, p_vet, [])
	_t.check("trap: Stage 5 card_line does NOT surface foreman_crown_line", s5_card != expected_crown, "s5 '%s'" % s5_card)

	var prev_profile = _game.ctx.profile
	_game.ctx.profile = p_vet
	_game.flow.enter_stage(6, Vector3.ZERO, false)
	await physics_frame
	_stage_card_gone()
	_bubble._process(0.1)
	_bubble.dismiss_exchange()
	# The Mind has no name card, so its line is written the first time (world23_flourishes_test).
	if T.plant_active("--plant-mind-named"):
		_game.presentation.flourish.play("brindle_arrival")
	_game.events.boss_arena_entered.emit()
	_game.hud.launch_card.hide()
	_bubble._process(0.1)
	_t.check("MossBubble 3-2 no name card introduces the boss", not _game.presentation.introducing(false),
		"beat '%s'" % _game.presentation.flourish.id)
	_t.eq("MossBubble 3-2 Crown pre-boss intro surfaces Foreman crown line",
		_bubble.text, "The Foreman: %s" % expected_crown)
	_t.eq("MossBubble 3-2 Crown intro caller is mind", _bubble.caller(), "mind")
	# Runs that only the scrapbook remembers count too.
	var store := ScrapbookStore.new(_game.storage_dir)
	for i in 3:
		store.save({"run_id": "crown-page-%d" % i, "ended_unix": 100.0 + i})
	var p_pages := _fresh_profile()
	p_pages.set_stat("habit.trade_risk", 6.0)
	var remembered := PilotStory.foreman_crown_line(nominal_seed, p_pages, store.summaries(), _game.run)
	_t.check("three scrapbook pages alone make a veteran", remembered != ""
		and PilotStory.foreman_crown_line(nominal_seed, p_pages, [], _game.run) == "", "crown '%s'" % remembered)
	_game.ctx.profile = p_pages
	_bubble.stand_down()
	_bubble.hide()
	_bubble._intros_played.clear()
	_game.events.boss_arena_entered.emit()
	_game.hud.launch_card.hide()
	_bubble._process(0.1)
	_t.eq("MossBubble 3-2 the scrapbook's veteran hears the Foreman too", _bubble.text, "The Foreman: %s" % remembered)
	_bubble._end_intro()
	_game.ctx.profile = prev_profile
