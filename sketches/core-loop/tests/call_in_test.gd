extends SceneTree
# guards: src/ui/moss_bubble.gd _tick_call _on_run_started open_for_line
# smoke: timeout=180s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")

# The two world calls the radio still says: a fallen trestle, and the Mind's word on a habit, which
# belongs to the last world and stays up in a fight.
const TRESTLE := "call.spillway.trestle"
const ADAPTED := "call.highdraft.adapted"
# The longest wait for the music's beat (moss_bubble.gd counts at least 120 beats a minute), and what a few slow
# frames may add or take.
const BEAT_S := 0.5
const FRAMES_S := 0.3

# Call-ins (design-v3/STORY-MAP.md, "Call-ins"): a named caller says one line because of what
# the player just did, and a late reaction is dropped.
# 1. A cause on the bus brings its caller's line up, named, once the stage's hello is out of the way.
# 2. A second cause inside the gap is dropped, not queued; after the gap the next one speaks.
# 3. A call is said once a run.
# 4. A call that cannot come up (a paused screen holds it) goes stale and is dropped.
# 5. The radio says nothing of a low hull: that word is the chooser's (line_director_test).
# 6. A pilot's line is said by a freed pilot who has met the one flying, once a run.
# 7. A call never talks over a fight, save one marked to stay up in it: with the boss up nothing is
#    caused, and a call that is up gives way.
# 8. A Warden's fall is not the radio's to call any more.
# 9. A new run can say them again.
# 10. A comic beat with words up (a flourish's card, caption or panel) has the screen: the call
#     waits for it.
# 11. The stage's hello waits for a call that is up.
# 12. The killing hit calls nobody, and a call that is up does not follow the run off the field.
# 13. A caller's voice goes with a line that is cut short (a fight, another line taking the
#     bubble) and is left alone when the line runs out its time.
# 14. A hit is an exchange of blows (screen_busy.gd LULL_S): the call waits until that is over, takes the
#     breath a line waits for after a fight, and then speaks on the next beat of the music.
#
# PLANT --plant-no-card -> [nobody speaks under the Warden's name card]
# PLANT --plant-no-hit-hold -> [a call right after a hit waits]
# PLANT --plant-hit-again -> [and speaks once the fight is over]

const ClearScreen := preload("res://tests/support/clear_screen.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("call_in_test")
var _game
var _bubble


func _initialize() -> void:
	_run()


func _row(id: String) -> Dictionary:
	for row in LoreRows.CALLS + LoreRows.WORLD_CALLS:
		if row["id"] == id:
			return row
	return {}


func _said(id: String) -> bool:
	var row := _row(id)
	return _bubble.visible and _bubble.text == "%s: %s" % [LoreRows.SPEAKERS[row["speaker"]], LoreRows.call_text(row, _game.run.run_seed)]


# A stand-in for the sound's two calls, with their rule (one caller at a time; ending is nothing
# when nobody talks). No frame passes while it stands in, so a booked caller is still talking until
# stopped. The sound itself is audio_call_in_test's.
class Voice:
	extends RefCounted
	var booked := 0
	var stopped := 0
	var talking := false

	func call_in(_kind: String, _speaker: String, text: String) -> float:
		if talking or text == "":
			return 0.0
		talking = true
		booked += 1
		return 2.0

	func call_end() -> void:
		if talking:
			talking = false
			stopped += 1


func _trestle() -> void:
	_game.events.world_fact.emit("trestle_landed", Vector3.ZERO)


func _adapted() -> void:
	var stage: int = _game.run.stage
	_game.run.stage = 5
	_game.events.mind_adapted.emit("ram", "")
	_game.run.stage = stage


# A new run, so that what has been said may be said again.
func _new_run() -> void:
	_game.events.run_started.emit(_game.run.class_id())
	_bubble.dismiss_exchange()


# The line on screen is read and gone, the gap since the last call has passed, and so has the
# screen's own second after a hit. The ball is at rest: nothing new comes up for one in the air.
func _quiet() -> void:
	_game.player.state.grounded = true
	_game.player.state.velocity = Vector3.ZERO
	_game.ctx.screen_busy.step(_game.ctx.screen_busy.HIT_S + 0.1)
	_bubble.hush()
	_bubble._clear_line()
	_bubble._process(LoreRows.CALL_GAP_S + 1.0)


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.world.set_physics_process(false)
	_game.world.activities.set_physics_process(false)
	# Nothing new comes up for a ball in the air, so this one is at rest.
	_game.player.set_physics_process(false)
	_bubble = _game.get_node("Workshop").bubble
	# The radio's own manners, without the chooser (line_director_test) deciding who talks next.
	_game.ctx.lines.set_physics_process(false)
	_game.ctx.lines = null
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 4:
		await physics_frame
	_game.player.state.grounded = true
	_game.player.state.velocity = Vector3.ZERO
	# Held still, or it rolls down a real park's slope and rams a machine: that is a new fight.
	_game.player.active_body().freeze = true
	await _check()
	_game.free()
	quit(_t.verdict())


func _check() -> void:
	var events = _game.events
	var at := Vector3.ZERO
	# A run opens with a comic beat's card (check 10), the stage's name and the driving lesson: they
	# have been read. The hello waited for them too (bubble_gives_way_test) and takes the bubble now.
	ClearScreen.cards(_game)
	_bubble._process(0.1)
	# 1. The stage's hello has the bubble: a cause now waits for it, and speaks when it is gone.
	_trestle()
	_t.check("a call waits for the stage's hello", _bubble.visible and not _said(TRESTLE) and not _bubble._call.is_empty(),
		"bubble '%s'" % _bubble.text)
	_bubble.dismiss_exchange()
	_bubble._process(0.1)
	_t.check("a fallen trestle brings the flume crew's line", _said(TRESTLE) and _bubble.text.begins_with("Flume crew: "),
		"bubble '%s'" % _bubble.text)
	_t.check("the line stays up long enough to read", _bubble._hold >= 1.6 + 0.3 * 8.0, "hold %.2f s" % _bubble._hold)
	# 2. Inside the gap a cause is dropped; it does not come up late.
	_bubble.hush()
	_bubble._clear_line()
	_adapted()
	_bubble._process(0.1)
	_t.check("a cause inside the gap is dropped", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	_quiet()
	_adapted()
	_t.check("after the gap the Mind's line speaks", _said(ADAPTED), "bubble '%s'" % _bubble.text)
	# 3. Once a run.
	_quiet()
	_trestle()
	_t.check("a call is said once a run", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	# 4. Held by a paused screen, it goes stale.
	_new_run()
	_quiet()
	paused = true
	_trestle()
	_t.check("a paused screen holds the call", not _bubble.visible and _bubble._call.get("id", "") == TRESTLE, "waiting %s" % [_bubble._call.get("id", "")])
	_bubble._process(LoreRows.CALL_FRESH_S + 0.1)
	paused = false
	_bubble._process(0.1)
	_t.check("a stale call is dropped, not played late", not _bubble.visible and _bubble._call.is_empty()
		and not _bubble._calls_played.has(TRESTLE), "bubble '%s'" % _bubble.text)
	# 5. Low hull.
	_quiet()
	var hp: float = _game.run.hp
	_game.run.hp = _game.run.max_hp * 0.2
	events.player_hit.emit(1.0, "test")
	_game.run.hp = hp
	_t.check("a hit on a low hull brings no radio word", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	# 14. The second after a hit, in the game's own frames.
	_quiet()
	await _check_after_hit()
	# 6. A freed pilot who has met the one flying.
	_quiet()
	_game.codex.mark_known("pair.rivet_sable.1")
	events.drop_landed.emit(3)
	_t.check("a pilot still in the cage says nothing", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	_game.ctx.profile.unlock_pilot("runner_gunner")
	events.drop_landed.emit(2)
	_t.check("a small drop calls nobody", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	var caller: Dictionary = _bubble.call_caused("drop_landed", [3])
	var flying: String = _game.run.class_id()
	_t.check("a big drop is answered by the friend who is not flying", caller.get("pilot", "") == "runner_gunner" and flying != "runner_gunner"
		and _bubble.visible and _bubble.text.begins_with("Rivet: "), "caller %s, bubble '%s'" % [caller.get("pilot", ""), _bubble.text])
	_quiet()
	events.drop_landed.emit(3)
	_t.check("one answer a run: the next big drop calls nobody", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	# 7. Never over a fight.
	_new_run()
	_quiet()
	var state: int = _game.flow.state
	_game.flow.state = _game.flow.BOSS
	_game.flow.boss_active = true
	_trestle()
	_t.check("with the boss up a cause calls nobody", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	_game.flow.boss_active = false
	_game.flow.state = state
	# The cause heard during the fight is kept: it speaks once the fight is behind, on a beat. Stepped
	# like a game, because one long step that misses the beat is longer than the call is kept.
	for step in 100:
		_bubble._process(0.03)
	_t.check("the cause kept through the fight speaks once it is over", _said(TRESTLE), "bubble '%s'" % _bubble.text)
	_game.flow.state = _game.flow.BOSS
	_game.flow.boss_active = true
	_bubble._process(0.1)
	_t.check("a call that is up gives way when the fight goes live", _bubble._hold <= 0.0, "hold %.2f s" % _bubble._hold)
	_quiet()
	_adapted()
	_bubble._process(0.1)
	_t.check("the Mind's word goes up and stays up in the fight", _said(ADAPTED) and _bubble._hold > 0.0,
		"bubble '%s', hold %.2f" % [_bubble.text, _bubble._hold])
	_game.flow.boss_active = false
	_game.flow.state = state
	# 8. The Warden's fall.
	_quiet()
	events.beacon_unsealed.emit(1)
	_t.check("a Warden's fall brings no radio word", not _bubble.visible and _bubble._call.is_empty(), "bubble '%s'" % _bubble.text)
	# 11. The hello waits for the call that is up, then takes the bubble.
	_new_run()
	_quiet()
	_trestle()
	_bubble._zones_played.clear()
	_bubble._begin_exchange(_game.run.stage)
	_t.check("the stage's hello waits for a call that is up", _said(TRESTLE) and _bubble._hello_due == _game.run.stage,
		"bubble '%s', hello due %d" % [_bubble.text, _bubble._hello_due])
	_bubble.hush()
	_bubble._clear_line()
	_bubble._process(0.1)
	_t.check("and comes up when the call has gone", _bubble.visible and not _bubble._exchange.is_empty() and _bubble._hello_due == 0,
		"bubble '%s'" % _bubble.text)
	_bubble.dismiss_exchange()
	# 10. A comic beat's words.
	_new_run()
	_quiet()
	var beat = _game.presentation.flourish
	_t.check("a comic beat with a card is up", beat.play("spillway_clear") and _game.presentation.reading())
	_trestle()
	_t.check("a call waits for a comic beat's words", not _bubble.visible and _bubble._call.get("id", "") == TRESTLE,
		"bubble '%s', waiting %s" % [_bubble.text, _bubble._call.get("id", "")])
	beat.stop_all()
	_bubble._process(0.1)
	_t.check("and speaks when the beat has gone", _said(TRESTLE), "bubble '%s'" % _bubble.text)
	# 9. A new run.
	events.run_started.emit(flying)
	_bubble.dismiss_exchange()
	_quiet()
	_trestle()
	_bubble._process(0.1)
	_t.check("a new run can say them again", _said(TRESTLE), "bubble '%s'" % _bubble.text)
	# 13. The voice and the card.
	var sound = _game.presentation.audio
	var voice := Voice.new()
	_game.presentation.audio = voice
	_quiet()
	events.run_started.emit(flying)
	_bubble.dismiss_exchange()
	_trestle()
	_bubble._process(0.1)
	_t.check("the trestle call books its caller's voice", _said(TRESTLE) and voice.booked == 1 and voice.talking,
		"bubble '%s', booked %d" % [_bubble.text, voice.booked])
	_bubble._hold = 0.01
	_bubble._process(0.1)
	_t.check("a line that runs out its time leaves the voice alone", _bubble._hold <= 0.0 and voice.stopped == 0 and voice.talking,
		"hold %.2f, stopped %d" % [_bubble._hold, voice.stopped])
	_bubble._clear_line()
	_t.check("a line taken down stops its caller", voice.stopped == 1 and not voice.talking, "stopped %d" % voice.stopped)
	_bubble._process(LoreRows.CALL_GAP_S + 1.0)
	_adapted()
	_t.check("the Mind's call is up and its caller talks", _said(ADAPTED) and voice.booked == 2, "bubble '%s', booked %d" % [_bubble.text, voice.booked])
	_bubble._clear_line()
	_new_run()
	_quiet()
	_trestle()
	_game.flow.state = _game.flow.BOSS
	_game.flow.boss_active = true
	_bubble._process(0.1)
	_t.check("a fight going live stops the caller with the card", _bubble._hold <= 0.0 and voice.stopped == 3 and not voice.talking,
		"hold %.2f, stopped %d" % [_bubble._hold, voice.stopped])
	_game.flow.boss_active = false
	_game.flow.state = state
	_bubble._clear_line()
	_new_run()
	_quiet()
	_trestle()
	_t.check("a call is up again and its caller talks", _said(TRESTLE) and voice.booked == 4, "bubble '%s', booked %d" % [_bubble.text, voice.booked])
	# Another line takes the bubble (a bark from the shop): the caller stops, and the bark books nobody.
	_bubble.bark({"line_id": "test", "text": "Not for sale.", "root": ""}, "shop_refused")
	_t.check("a bark that takes the bubble stops the caller under it", _bubble.text == "Not for sale." and voice.stopped == 4 and voice.booked == 4 and not voice.talking,
		"bubble '%s', stopped %d, booked %d" % [_bubble.text, voice.stopped, voice.booked])
	_bubble._zones_played.clear()
	_bubble._begin_exchange(_game.run.stage)
	_t.check("the stage's hello takes the bubble and its first speaker talks", not _bubble._exchange.is_empty() and voice.stopped == 4 and voice.booked == 5,
		"stopped %d, booked %d, bubble '%s'" % [voice.stopped, voice.booked, _bubble.text])
	var lines: int = _bubble._exchange.size()
	_bubble._advance_exchange()
	_t.check("the hello's next line stops the speaker before it, and its own speaker talks", lines > 1 and voice.stopped == 5 and voice.booked == 6,
		"lines %d, stopped %d, booked %d" % [lines, voice.stopped, voice.booked])
	# The Warden's intro is the site crew's line: the fight going live takes it and its voice down.
	_bubble.dismiss_exchange()
	_bubble._intros_played.clear()
	var booked := voice.booked
	var cut := voice.stopped
	var flourish = _game.presentation.flourish
	_game.presentation.audio = sound
	if not T.plant_active("--plant-no-card"):
		flourish.play("gate_warden_reveal")
	_game.presentation.audio = voice
	events.warden_sighted.emit(_game.run.stage)
	_bubble._process(0.1)
	_t.check("nobody speaks under the Warden's name card", voice.booked == booked and not _bubble.visible, "bubble '%s', booked %d (was %d)" % [_bubble.text, voice.booked, booked])
	flourish.stop_all()
	_bubble._process(0.1)
	_t.check("the Warden's intro books the site crew's voice", _bubble._intro_showing and voice.booked == booked + 1 and voice.talking,
		"bubble '%s', booked %d (was %d)" % [_bubble.text, voice.booked, booked])
	cut = voice.stopped
	events.warden_engaged.emit(_game.run.stage)
	_t.check("the Warden waking stops the intro's voice", not _bubble._intro_showing and voice.stopped == cut + 1 and not voice.talking,
		"stopped %d (was %d)" % [voice.stopped, cut])
	_bubble.dismiss_exchange()
	var stopped := voice.stopped
	events.run_started.emit(flying)
	_bubble.dismiss_exchange()
	_quiet()
	_trestle()
	_bubble._process(0.1)
	_t.check("a call is up for the run's end, its caller talking", _said(TRESTLE) and voice.talking, "bubble '%s'" % _bubble.text)
	stopped = voice.stopped
	# 12. The run ends under a call: it goes with the field.
	_game.run.damage(1.0e9, "test")
	_t.check("a call does not follow the run onto its end screen", not _game.flow.in_play() and _bubble._hold <= 0.0 and _bubble._call.is_empty(),
		"flow %s, hold %.2f" % [_game.flow.state_name(), _bubble._hold])
	_t.check("and its caller stops with it", voice.stopped == stopped + 1 and not voice.talking, "stopped %d (was %d)" % [voice.stopped, stopped])
	_game.presentation.audio = sound


func _check_after_hit() -> void:
	var busy = _game.ctx.screen_busy
	# The radio has said the trestle before: a new run, with its cards read.
	_new_run()
	ClearScreen.cards(_game)
	_quiet()
	_game.events.player_hit.emit(1.0, "test")
	_trestle()
	if T.plant_active("--plant-no-hit-hold"):
		busy.step(busy.HIT_S)
	var calm: float = busy.LULL_S + _bubble.CALL_BREATHE_S
	var latest := calm + BEAT_S + FRAMES_S
	var early := false
	var waited := 0.0
	while not _said(TRESTLE) and waited < latest + 1.0:
		if T.plant_active("--plant-hit-again"):
			_game.events.player_hit.emit(1.0, "test")
		await process_frame
		waited += root.get_process_delta_time()
		early = early or _bubble.visible and waited < calm - FRAMES_S
	_t.check("a call right after a hit waits", not early and waited >= calm - FRAMES_S, "up after %.2f s" % waited)
	_t.check("and speaks once the fight is over", _said(TRESTLE) and waited < latest,
		"after %.2f s, bubble '%s'" % [waited, _bubble.text])
