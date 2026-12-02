extends SceneTree

# Track 2 (Non-Combat Breathing-Beat Bark Scheduler & Unwired Canonical Act/Foreman Lore):
# Verifies Proto S-C (12.0s hold during _fight()/ScreenBusy.fighting(), immediate urgent low_hull,
# 1.2s post-fight calm + 129/172 BPM beat-quantized release with 1.2s headless fallback),
# PrologueRows.for_world(2/3) act-entry briefings on first non-retry Stage 3/5 entry,
# and PilotStory.foreman_crown_line on Stage 6 (stage_modifier.gd:card_line + MossBubble 3-2 intro).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const PrologueRows := preload("res://src/core/prologue_rows.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Profile := preload("res://src/core/profile.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")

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
	_bubble.hush()
	_bubble._clear_line()
	_bubble._deferred_call = {}
	_bubble._deferred_fresh = 0.0
	_bubble._beat_wait_from = -1
	_bubble._process(LoreRows.CALL_GAP_S + 2.0)


func _row(id: String) -> Dictionary:
	for r in LoreRows.CALLS:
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
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 4:
		await physics_frame
	_game.presentation.flourish.stop_all()
	_bubble._process(0.1)

	_check_w1_no_prologue_prepend()
	_check_yard_pack_fight_breathing_beat()
	_check_urgent_low_hull_immediate()
	_check_stale_combat_drop_trap()
	_check_beat_quantized_release()
	await _check_w2_w3_act_briefings()
	await _check_stage6_foreman_crown_line()

	_game.free()
	quit(_t.verdict())


func _check_w1_no_prologue_prepend() -> void:
	# Planted control: Stage 1 (World 1) must NOT prepend PrologueRows.for_world(1) to the 1-1 exchange.
	var first_w1 := "%s: %s" % [PrologueRows.ROWS[0]["speaker"], PrologueRows.ROWS[0]["text"]]
	_t.check("W1 Stage 1 does not prepend PrologueRows", _bubble.text != first_w1 and _bubble._exchange.size() == 3,
		"bubble '%s', len %d" % [_bubble.text, _bubble._exchange.size()])
	_bubble.dismiss_exchange()


func _check_yard_pack_fight_breathing_beat() -> void:
	var events = _game.events
	var busy = _game.ctx.screen_busy
	_quiet()
	# Start a yard pack fight via pressure_changed (ScreenBusy.fighting() == true, _fight() == false).
	events.pressure_changed.emit(0.85)
	_t.check("yard pack fight sets ScreenBusy.fighting()", busy.fighting() and not _bubble._fight(),
		"busy %s, hard_fight %s" % [busy.fighting(), _bubble._fight()])
	# Non-urgent call arrives during pack fight -> deferred, 0% overlap.
	events.evolution_fired.emit("hot_rivets")
	_t.check("non-urgent call deferred during ScreenBusy.fighting() (0% overlap)",
		not _bubble.visible and _bubble._deferred_call.get("id", "") == "call.spillway.evolved",
		"visible %s, deferred %s" % [_bubble.visible, _bubble._deferred_call.get("id", "")])
	_bubble._process(0.5)
	_t.check("still held while yard pack fight continues", not _bubble.visible and not _bubble._deferred_call.is_empty(),
		"visible %s" % _bubble.visible)
	# Combat clears.
	events.pressure_changed.emit(0.05)
	_t.check("pack fight clears ScreenBusy.fighting()", not busy.fighting(), "busy %s" % busy.fighting())
	# Step 0.6s (< 1.2s breathing beat): must STILL wait.
	_bubble._process(0.6)
	_t.check("held during 1.2s post-fight breathing beat (at 0.6s)", not _bubble.visible and not _bubble._deferred_call.is_empty(),
		"visible %s, quiet %.2f" % [_bubble.visible, _bubble._breathe_quiet])
	# Step another 0.7s (total 1.3s >= 1.2s): releases cleanly in headless fallback.
	_bubble._process(0.7)
	_t.check("deferred call releases after 1.2s breathing beat", _said_call("call.spillway.evolved"),
		"bubble '%s'" % _bubble.text)
	# Planted trap: a non-urgent call currently showing is hushed when a yard pack fight starts.
	events.pressure_changed.emit(0.85)
	_bubble._process(0.1)
	_t.check("trap: active non-urgent call hushes when yard pack fight starts", _bubble._hold <= 0.0,
		"hold %.2f" % _bubble._hold)
	events.pressure_changed.emit(0.05)


func _check_urgent_low_hull_immediate() -> void:
	var events = _game.events
	_quiet()
	events.pressure_changed.emit(0.85)
	var prev_hp: float = _game.run.hp
	_game.run.hp = _game.run.max_hp * 0.2
	events.player_hit.emit(1.0, "test")
	_t.check("urgent low_hull call fires immediately during yard pack fight", _said_call("call.spillway.low_hull"),
		"bubble '%s'" % _bubble.text)
	_bubble._process(0.1)
	_t.check("urgent low_hull call is NOT hushed by ongoing combat", _bubble.visible and _bubble._hold > 0.0,
		"visible %s, hold %.2f" % [_bubble.visible, _bubble._hold])
	_game.run.hp = prev_hp
	events.pressure_changed.emit(0.05)


func _check_stale_combat_drop_trap() -> void:
	var events = _game.events
	_quiet()
	events.pressure_changed.emit(0.85)
	events.activity_done.emit("enemy_camp", Vector3.ZERO)
	_t.check("trap setup: camp call deferred in combat", _bubble._deferred_call.get("id", "") == "call.spillway.camp",
		"deferred %s" % _bubble._deferred_call.get("id", ""))
	# Combat lasts longer than CALL_DEFER_FRESH_S (12.0s) -> stale drop.
	_bubble._process(MossBubble.CALL_DEFER_FRESH_S + 0.2)
	events.pressure_changed.emit(0.05)
	_bubble._process(MossBubble.CALL_BREATHE_S + 0.2)
	_t.check("trap: combat-deferred call expires after 12.0s TTL",
		not _bubble.visible and _bubble._deferred_call.is_empty() and not _bubble._calls_played.has("call.spillway.camp"),
		"visible %s, played %s" % [_bubble.visible, _bubble._calls_played.has("call.spillway.camp")])


func _check_beat_quantized_release() -> void:
	var events = _game.events
	_quiet()
	var prev_audio = _game.presentation.audio
	var mock := MockAudio.new()
	mock.engine.clock = 8372 # Mid-beat (phase 0.5 at 172 BPM)
	_game.presentation.audio = mock
	events.pressure_changed.emit(0.85)
	events.activity_done.emit("hold_the_relay", Vector3.ZERO)
	events.pressure_changed.emit(0.05)
	# Step 1.22s: past 1.2s calm, but engine is mid-beat (phase 0.5 > BEAT_PHASE_TOL) -> waits for beat!
	_bubble._process(1.22)
	_t.check("Proto S-C waits for next 172 BPM beat when engine is mid-beat",
		not _bubble.visible and _bubble._deferred_call.get("id", "") == "call.spillway.relay",
		"visible %s, beat_wait_from %d" % [_bubble.visible, _bubble._beat_wait_from])
	# Advance engine clock to the next beat boundary -> releases on beat!
	mock.engine.clock = 16744
	_bubble._process(0.05)
	_t.check("Proto S-C releases cleanly on next 172 BPM beat boundary", _said_call("call.spillway.relay"),
		"bubble '%s'" % _bubble.text)
	_game.presentation.audio = prev_audio


func _check_w2_w3_act_briefings() -> void:
	_quiet()
	# First non-retry Stage 3 entry (World 2): PrologueRows.for_world(2) precedes 2-1 zone exchange.
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	await physics_frame
	_game.presentation.flourish.stop_all()
	_bubble._process(0.1)
	var w2_rows := PrologueRows.for_world(2)
	_t.check("Stage 3 first entry opens with PrologueRows.for_world(2)[0]",
		_bubble.visible and _bubble.text == "%s: %s" % [w2_rows[0]["speaker"], w2_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_t.check("Stage 3 exchange bundles 3 act rows before zone exchange",
		_bubble._exchange.size() == w2_rows.size() + 3 and _bubble._exchange[1] == w2_rows[1] and _bubble._exchange[2] == w2_rows[2],
		"exchange size %d" % _bubble._exchange.size())
	_bubble.dismiss_exchange()

	# Retry on Stage 3 (even if _zones_played/_acts_played cleared) skips act briefing.
	_bubble._zones_played.erase("2-1")
	_bubble._acts_played.erase(2)
	_game.flow.enter_stage(3, Vector3.ZERO, true)
	await physics_frame
	_game.presentation.flourish.stop_all()
	_bubble._process(0.1)
	_t.check("Stage 3 retry skips PrologueRows.for_world(2)",
		_bubble.text != "%s: %s" % [w2_rows[0]["speaker"], w2_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_bubble.dismiss_exchange()

	# First non-retry Stage 5 entry (World 3): PrologueRows.for_world(3) precedes 3-1 zone exchange.
	_game.flow.enter_stage(5, Vector3.ZERO, false)
	await physics_frame
	_game.presentation.flourish.stop_all()
	_bubble._process(0.1)
	var w3_rows := PrologueRows.for_world(3)
	_t.check("Stage 5 first entry opens with PrologueRows.for_world(3)[0]",
		_bubble.visible and _bubble.text == "%s: %s" % [w3_rows[0]["speaker"], w3_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_t.check("Stage 5 exchange bundles 3 act rows before zone exchange",
		_bubble._exchange.size() == w3_rows.size() + 3 and _bubble._exchange[1] == w3_rows[1] and _bubble._exchange[2] == w3_rows[2],
		"exchange size %d" % _bubble._exchange.size())
	_bubble.dismiss_exchange()

	# Retry on Stage 5 skips act briefing.
	_bubble._zones_played.erase("3-1")
	_bubble._acts_played.erase(3)
	_game.flow.enter_stage(5, Vector3.ZERO, true)
	await physics_frame
	_game.presentation.flourish.stop_all()
	_bubble._process(0.1)
	_t.check("Stage 5 retry skips PrologueRows.for_world(3)",
		_bubble.text != "%s: %s" % [w3_rows[0]["speaker"], w3_rows[0]["text"]],
		"bubble '%s'" % _bubble.text)
	_bubble.dismiss_exchange()


func _check_stage6_foreman_crown_line() -> void:
	_quiet()
	# Find a seed where Stage 6 has no rolled stage modifier so card_line uses nominal/adaptive memo.
	var nominal_seed := -1
	for s in 64:
		_game.run.run_seed = s
		if StageModifier.for_stage(_game.run, _game.ctx.terrain, 6).is_empty():
			nominal_seed = s
			break
	_t.check("found Stage 6 nominal seed", nominal_seed >= 0, "seed %d" % nominal_seed)
	_game.run.run_seed = nominal_seed

	# Dormant profile (< 3 runs): card_line does NOT emit crown_line.
	var p_dormant := _fresh_profile()
	p_dormant.set_stat("habit.runs_total", 2.0)
	p_dormant.set_stat("habit.trade_risk", 6.0)
	var dormant_card := StageModifier.card_line(_game.run, _game.ctx.terrain, 6, p_dormant, [])
	_t.check("dormant profile (< 3 runs) gets standard Stage 6 nominal memo",
		dormant_card in StageModifier.NOMINAL, "card '%s'" % dormant_card)

	# Veteran profile (>= 3 runs, chronic_gambler): Stage 6 card_line surfaces foreman_crown_line!
	var p_vet := _fresh_profile()
	p_vet.set_stat("habit.runs_total", 4.0)
	p_vet.set_stat("habit.trade_risk", 6.0)
	var expected_crown := PilotStory.foreman_crown_line(nominal_seed, p_vet, [], _game.run)
	_t.check("veteran profile produces non-empty foreman_crown_line", expected_crown != "", "crown '%s'" % expected_crown)
	var vet_card := StageModifier.card_line(_game.run, _game.ctx.terrain, 6, p_vet, [])
	_t.eq("Stage 6 card_line surfaces foreman_crown_line for >= 3 runs", vet_card, expected_crown)

	# Planted trap: Stage 5 does NOT surface foreman_crown_line in card_line.
	var s5_card := StageModifier.card_line(_game.run, _game.ctx.terrain, 5, p_vet, [])
	_t.check("trap: Stage 5 card_line does NOT surface foreman_crown_line", s5_card != expected_crown, "s5 '%s'" % s5_card)

	# Crown pre-boss intro via MossBubble ("3-2", false) surfaces foreman_crown_line with "mind" caller.
	var prev_profile = _game.ctx.profile
	_game.ctx.profile = p_vet
	_game.flow.enter_stage(6, Vector3.ZERO, false)
	await physics_frame
	_game.presentation.flourish.stop_all()
	_bubble.dismiss_exchange()
	_bubble._intros_played.clear()
	_game.events.boss_arena_entered.emit()
	_bubble._process(0.1)
	_t.eq("MossBubble 3-2 Crown pre-boss intro surfaces Foreman crown line",
		_bubble.text, "The Foreman: %s" % expected_crown)
	_t.eq("MossBubble 3-2 Crown intro caller is mind", _bubble.caller(), "mind")
	_bubble._end_intro()
	_game.ctx.profile = prev_profile
