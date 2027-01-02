extends SceneTree
# guards: src/ui/hud.gd needed_more _offer_toast _step_toast
# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)

# A pilot's first words, in a real start through the menu and the launch take, in the parks a player gets, with a
# ball that never stops. Sable starts from an empty save. The others join later, so their save has one run in it.
# Bare invocation dispatches all 17 pilot/part shares in parallel via ChildRuns. Pass --share=<id>, --only=<pilot>, or --part=<list> to run one in-process.
#   --only=sable   plays one of them
#   --part=ride    plays only that part, or several: --part=told,crew. PARTS has them all: the plain ride below, the find's
#                  card of a part that is told of or of one picked up (found), the crew's line behind it, a fight that begins
#                  under the words (attack) or before them (fight), a scene that takes them down, and a first run lost
#                  before them (early) or under them
#   --words=owed   with told or found, only the ride with the first words still to come, --words=heard only the one in which
#                  they were heard, --words=same only the one in which they and the find fall due in the same frame
#   - A find made in a fight shows its card after it. With the first words still owed it comes behind them by itself, once,
#     for its full time, and at most 6 seconds later than for a player who has heard them, whose card comes in the first calm. A
#     part really picked up counts as waiting only once that calm is there: a line begun before it is read first.
#     The same for one made in the very frame in which the words go up: they stand to the end, and the card follows.
#   - Nobody else's line has that right. With the first words owed but still resting, a crew that has waited long enough
#     to go before them has its line after the find's card.
#   - A plain ride, with the park's own machines and nothing staged: the stick is held forward from the drop. The first
#     words are up by second 25 in a new game and by second 40 for the others, or 5 seconds after the fight on then or just before.
#   - Once they are up they stay for their whole time, though a fight begins 0.3 s later, a Warden is sighted whose
#     crew has something to say, messages come in, of which the needed one then waits, and a warning asks for the
#     screen on every frame.
#   - With a fight on from the start they wait for it, and come in the calm after it. That is played round one spot with
#     no other machine about: the way down the park ends at its edge, where the test's own machine has no ground.
#     A find's card that has only asked for the screen comes after them.
#   - A save whose first run ended after 5 seconds, or under the first line, hears that line in the next.
#   - They are said once. Only when a scene that wants everybody quiet took them down do they come again.
#
# PLANT --only=sable --part=attack --plant-like-any-line -> [Sable: the line stands to the end, whatever begins]
# PLANT --only=sable --part=fight --plant-no-fight -> [Sable waits while the fight is on]
# PLANT --only=sable --part=told --plant-find-lost -> [Sable: the find's card comes behind the first words]
# PLANT --only=sable --part=told --plant-find-cut -> [Sable: and has its full time]
# PLANT --only=sable --part=crew --plant-anybody-first -> [Sable: a crew's line waits behind the find, though the first words are owed]
# PLANT --plant-old-rest -> [Sable: the first words of a plain ride are up in time]
# PLANT --plant-old-rest -> [Rivet: the first words of a plain ride are up in time]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CodexBanner := preload("res://src/presentation/codex_banner.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const Palette := preload("res://src/core/palette.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const GameFixture := preload("res://tests/support/game_fixture.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")

const STEP := 1.0 / 30.0
const SLOW := 6.0
const PUSH := 12.0
const PILOTS := ["Sable", "Rivet", "Cannon"]
const PARTS := ["open", "ride", "told", "found", "crew", "attack", "fight", "scene", "early", "under"]
const CHILD_LIMIT_S := 300.0
const SHARES := [
	{"id": "plain", "pilots": ["Sable", "Rivet", "Cannon"], "parts": ["open", "ride"]},
	{"id": "sable_words", "pilots": ["Sable"], "parts": ["attack"]},
	{"id": "sable_again", "pilots": ["Sable"], "parts": ["scene", "early", "under"]},
	{"id": "sable_fight", "pilots": ["Sable"], "parts": ["fight"]},
	{"id": "sable_told", "pilots": ["Sable"], "parts": ["told"]},
	{"id": "sable_found", "pilots": ["Sable"], "parts": ["found"]},
	{"id": "sable_crew", "pilots": ["Sable"], "parts": ["crew"]},
	{"id": "rivet_words", "pilots": ["Rivet"], "parts": ["attack", "early"]},
	{"id": "rivet_fight", "pilots": ["Rivet"], "parts": ["fight"]},
	{"id": "rivet_told", "pilots": ["Rivet"], "parts": ["told"]},
	{"id": "rivet_found", "pilots": ["Rivet"], "parts": ["found"]},
	{"id": "rivet_crew", "pilots": ["Rivet"], "parts": ["crew"]},
	{"id": "cannon_words", "pilots": ["Cannon"], "parts": ["attack", "early"]},
	{"id": "cannon_fight", "pilots": ["Cannon"], "parts": ["fight"]},
	{"id": "cannon_told", "pilots": ["Cannon"], "parts": ["told"]},
	{"id": "cannon_found", "pilots": ["Cannon"], "parts": ["found"]},
	{"id": "cannon_crew", "pilots": ["Cannon"], "parts": ["crew"]},
]
const LOST_AFTER_S := 150.0
const FIGHT_AFTER_S := 0.3
const FIGHT_S := 75.0
const CALM_WITHIN_S := 20.0
const LANDED_S := 3.0
const ROUND_M := 25.0
const AGAIN_S := 45.0
const FRAME_S := 0.05
# Only an exchange of blows is a fight to the cards and the pilot.
const BLOW_EVERY_S := 0.1
const RIDE_WITHIN_S := {"Sable": 25.0}
const RIDE_AT_LATEST_S := 40.0
const AFTER_FIGHT_S := 5.0
const RIDE_LOST_S := 150.0
const STUCK_S := 1.0
const FIND_FIGHT_S := 20.0
const FIND_WATCHED_S := 18.0
const FIND_GONE_S := 2.0
const FIND_LATER_S := 6.0
const FOUND_PART := "load_dividend"
# The crew's line and the first words in the ride in which both wait: the crew's patience with the opening ends just
# before the fight does, and its line then waits longer than the card needs. The rest outlasts the crew's own gap and the
# calm a card asks for, and there is time for all three.
const CREW_FIGHT_S := 36.0
const CREW_REST_S := 20.0
const CREW_FROM_S := 10.0
const REST_FROM_S := 10.0
const CREW_WATCHED_S := 60.0
const CREW_MOMENT := "crew_brought_down"
var FIND_FULL_S := {"told": CodexBanner.IN_TIME + CodexBanner.HOLD + CodexBanner.OUT_TIME, "found": _shown_for(EventKinds.reward_row("reveal"))}
const MESSAGE := "A message in the meantime"
const LESSER := "A lesser message"
const FIND := "find:test"
# No warning waits longer than this behind the words.
const DANGER_WITHIN_S := 8.0

@warning_ignore("unsafe_cast")
var _t := T.new((get_script() as Script).resource_path.get_file().get_basename())
var _game
var _bubble
var _clock := 0.0
var _picked: Array = []
var _fighting := false
# The messages still due when the line has gone.
var _messages: Array[String] = []
var _machine: Node3D
var _blow_at := -INF
# The spot the ball is kept round, once there is one.
var _home := Vector3.INF
# A find's card asks for the screen on every frame, and keeps it once it has it.
var _find_asks := false


func _initialize() -> void:
	if T.plant_active("--plant-anybody-first"):
		var script: GDScript = MossBubble
		var rule := "(urgent or not _card_waiting()) and "
		_t.check("the plant finds its place", script.source_code.contains(rule))
		script.source_code = script.source_code.replace(rule, "")
		script.reload()
	Engine.max_physics_steps_per_frame = 1
	_run.call_deferred()


# A new save, this pilot chosen with the keyboard, and the ball in the park.
func _start(index: int) -> void:
	_game = await GameFixture.spawn(self, {
		"table": Game.LAUNCH_TABLE,
		"settle_frames": 5,
		"calm": true,
		"bot_driven": false,
	})
	var def = _game.flow.classes[index]
	if not def.starter:
		var memory := LineMemory.blank()
		memory.runs = 1
		memory.pilot_runs = {"sable": 1}
		_game.ctx.profile.set_memory(memory)
		_game.ctx.profile.add_stat("deaths", 1)
		_game.ctx.profile.unlock_pilot(def.id)
	_game.launch_take.force_live = true
	_bubble = _game.get_node("Workshop").bubble
	_picked = []
	_fighting = false
	_home = Vector3.INF
	_game.ctx.lines.director.picked.connect(func(id: String, moment: String):
		if moment == "opening":
			_picked.append({"at": _clock, "id": id}))
	await _launch(index)


# From the title into a run, through the menu.
func _launch(index: int) -> void:
	var take = _game.launch_take
	_game.flow.show_title()
	await process_frame
	await process_frame
	_game.flow.press_start()
	await process_frame
	await process_frame
	var def = _game.flow.classes[index]
	_game.screen_key(KEY_1 + _game.flow.roster().find(def))
	take.set_process(false)
	while take.phase in [LaunchTake.WIND, LaunchTake.COVER]:
		take.advance(STEP)
		await process_frame
	_game.player.source = Intent.Scripted.new()
	while take.busy():
		take.advance(STEP)
		await process_frame
	if _game.run.class_def != def:
		_t.check("%s is the pilot of this run" % def.display_name, false)
	_clock = 0.0


func _end() -> void:
	await GameFixture.teardown(self, _game)


func _fight(on: bool) -> void:
	_fighting = on
	if on:
		var ball: Vector3 = _game.player.shown_position()
		_machine = _game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(20.0, 2.0, 0.0))
		_blow_at = -INF
	elif is_instance_valid(_machine):
		@warning_ignore("unsafe_method_access")
		_game.events.enemy_struck.emit(_machine, "shot", 0.0)
		_machine.remove_from_group("enemy")
		_machine.queue_free()


# One frame of play: the ball is pushed on whenever it slows, round in a wide turn.
func _play_frame() -> void:
	var ball = _game.player
	if ball.state.velocity.length() < SLOW:
		ball.set_velocity_now(Vector3(cos(_clock * 0.5), 0.0, sin(_clock * 0.5)) * PUSH)
	if _home.is_finite():
		_stay_round_home()
	_game.events.pressure_changed.emit(0.85 if _fighting else 0.0)
	if _find_asks and _game.ctx.screen_busy.may_show(FIND):
		_game.ctx.screen_busy.claim(FIND, ScreenBusy.Rank.FIND)
	if _fighting and is_instance_valid(_machine):
		_machine.global_position = ball.shown_position() + Vector3(20.0, 2.0, 0.0)
		if _clock - _blow_at >= BLOW_EVERY_S:
			_blow_at = _clock
			@warning_ignore("unsafe_method_access")
			_game.events.enemy_struck.emit(_machine, "shot", 0.0)
	await process_frame
	_clock += _game.get_process_delta_time()


func _stay_round_home() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _machine and enemy != _game.flow.warden:
			enemy.remove_from_group("enemy")
			enemy.queue_free()
	var ball = _game.player
	if ball.shown_position().distance_to(_home) > ROUND_M:
		ball.reset_to(_home, ball.state.velocity.limit_length(PUSH))


func _until_opening(within: float) -> bool:
	var until := _clock + within
	var before := _picked.size()
	while _clock < until and _picked.size() == before:
		await _play_frame()
	return _picked.size() > before


func _words() -> String:
	for row in LineRows.ROWS:
		if row.id == _picked.back().id:
			return row.text
	return ""


# How long the line that has just gone up stays, and its shortest whole time.
func _stands(disturbed: bool) -> Array:
	var words := _words()
	var from := _clock
	var whole: float = MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * _bubble.text.split(" ").size()
	if T.plant_active("--plant-like-any-line"):
		_bubble.say_line("moss", words)
	while _bubble.still_up(words) and _clock < from + 20.0:
		if disturbed and not _fighting and _clock - from >= FIGHT_AFTER_S:
			_fight(true)
			_game.events.warden_sighted.emit(_game.run.stage)
			_game.hud.toast(LESSER, Palette.SAND, "diamond", 2)
			_game.hud.toast(MESSAGE)
			_game.hud.toast(LESSER, Palette.SAND, "diamond", 2)
		if _fighting:
			_game.ctx.screen_busy.claim("test:warning", ScreenBusy.Rank.BOSS)
		await _play_frame()
	_game.ctx.screen_busy.done("test:warning")
	_messages = _game.hud.toast_texts()
	return [_clock - from, whole]


func _find_share(share_id: String) -> Dictionary:
	for entry: Dictionary in SHARES:
		if String(entry["id"]) == share_id:
			return entry
	return {}


func _run_all_shares() -> void:
	var jobs: Array[Dictionary] = []
	for entry: Dictionary in SHARES:
		jobs.append({
			"script": "res://tests/opening_line_test.gd",
			"fps": 60,
			"args": ["--share=" + String(entry["id"])],
		})
	var results := ChildRuns.run(jobs, CHILD_LIMIT_S, 0)
	for i in SHARES.size():
		var share_id := String(SHARES[i]["id"])
		var res: Dictionary = results[i]
		var info := ChildRuns.summary(res)
		var errors: Array = info["errors"]
		var passed: bool = int(res["code"]) == 0 and not bool(res["timed_out"]) and errors.is_empty() and String(info["verdict"]).ends_with(": PASS")
		var note := "code=%d timed_out=%s verdict=%s errors=%s" % [int(res["code"]), str(res["timed_out"]), String(info["verdict"]), str(info["errors"])]
		@warning_ignore("return_value_discarded")
		_t.check("share %s passes cleanly" % share_id, passed, note)
		if not passed:
			var checks: Array = info["checks"]
			for line: String in checks:
				if line.ends_with("FAIL"):
					print("  %s: %s" % [share_id, line])
	quit(_t.verdict())


func _run() -> void:
	var parts: Array = ["open", "ride"]
	var who: Array = PILOTS
	var words := ""
	var share_id := ""
	var filtered := false
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--share="):
			share_id = word.trim_prefix("--share=")
			filtered = true
		elif word.begins_with("--part="):
			parts = Array(word.trim_prefix("--part=").split(","))
			filtered = true
		elif word.begins_with("--only="):
			who = [word.trim_prefix("--only=").capitalize()]
			filtered = true
		elif word.begins_with("--words="):
			words = word.trim_prefix("--words=")
			filtered = true
		elif word.begins_with("--plant"):
			filtered = true
	if not filtered:
		_run_all_shares()
		return
	if share_id != "":
		var share := _find_share(share_id)
		@warning_ignore("return_value_discarded")
		_t.check("fixture: known share", not share.is_empty(), share_id)
		if share.is_empty():
			quit(_t.verdict())
			return
		parts = Array(share["parts"])
		who = Array(share["pilots"])
	@warning_ignore("return_value_discarded")
	_t.check("fixture: known parts", not parts.is_empty() and parts.all(func(part: String) -> bool: return part in PARTS), str(parts))
	if "open" in parts:
		await _before_any_ride()
	var classes := ClassDef.all()
	var played := 0
	for i in classes.size():
		var pilot: String = classes[i].display_name
		if pilot in who:
			played += 1
			for part: String in parts:
				await _play_part(part, i, pilot, words)
	@warning_ignore("return_value_discarded")
	_t.eq("fixture: every pilot asked for has played", played, who.size())
	quit(_t.verdict())


func _play_part(part: String, index: int, who: String, words: String) -> void:
	match part:
		"ride":
			await _plain_ride(index, who)
		"told", "found":
			await _find_behind_the_words(index, who, part, words)
		"crew":
			await _crew_behind_the_find(index, who)
		"attack":
			await _under_attack(index, who)
		"fight":
			await _after_the_fight(index, who)
		"scene":
			await _after_a_scene(index)
		"early":
			await _lost_early(index, who, false)
		"under":
			await _lost_early(index, who, true)


func _before_any_ride() -> void:
	_game = await GameFixture.spawn(self, {"table": "park", "settle_frames": 0})
	var open: Array = []
	for def in _game.flow.classes:
		if _game.pilot_unlocked(def):
			open.append(def.display_name)
	await _end()
	var longest := 0.0
	for row in LineRows.ROWS:
		if row.moment == "opening":
			longest = maxf(longest, MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * row.text.split(" ").size() + MossBubble.FADE)
	_t.check("the longest first line is gone before a warning or a Warden's name has waited too long",
		longest < minf(DANGER_WITHIN_S, FlourishPlayer.QUEUE_WAIT), "%.2f s" % longest)
	_t.eq("an empty save opens one pilot", open, ["Sable"])


# Nothing is staged: the park's own machines, the stick held forward, and a turn only where the ball stands still.
func _plain_ride(index: int, who: String) -> void:
	await _start(index)
	_game.ctx.calm = false
	var told: Array[String] = []
	@warning_ignore("return_value_discarded")
	_bubble.said.connect(func(mood: String): told.append("%.1f %s up (%s)" % [_clock, mood, _bubble.text]))
	var due: float = RIDE_WITHIN_S.get(who, RIDE_AT_LATEST_S)
	var fighting := false
	var stuck := 0.0
	while _picked.is_empty() and _clock <= due and _clock < RIDE_LOST_S and _game.flow.in_play():
		var speed: float = _game.player.planar_velocity().length()
		stuck = stuck + _game.get_process_delta_time() if speed < SLOW else 0.0
		var turning := stuck > STUCK_S and fmod(stuck, 2.0 * STUCK_S) > STUCK_S
		_game.player.source.hold = {"move": Vector2(1.0, 0.0) if turning else Vector2(0.0, 1.0)}
		# A full rest, begun anew for as long as the hello stands.
		if T.plant_active("--plant-old-rest") and _bubble.greeting():
			_game.ctx.lines.director.spoke()
		await process_frame
		_clock += _game.get_process_delta_time()
		if _bubble.in_combat() != fighting:
			fighting = not fighting
			told.append("%.1f fight %s, %.0f m/s" % [_clock, "on" if fighting else "over", speed])
		# Words never come in a fight: one that ends just before the limit leaves them its AFTER_FIGHT_S too.
		if fighting:
			due = maxf(due, _clock + AFTER_FIGHT_S)
	_t.check("%s: the first words of a plain ride are up in time" % who, not _picked.is_empty(),
		"at %.1f s, due by %.1f, %s" % [_clock, due, ", ".join(told)])
	await _end()


func _find_behind_the_words(index: int, who: String, kind: String, words: String) -> void:
	if words in ["", "same"]:
		var same := await _find_after_a_fight(index, kind, false, true)
		var told := "%s, words %s, card %s" % [kind, same.words, same.card]
		print("FIND %s, due together: %s" % [who, told])
		_t.check("%s: a find made as the first words go up has its card behind them, both for their full time" % who,
			same.words.size() == 1 and same.words[0][1] - same.words[0][0] >= same.whole - 3.0 * FRAME_S and same.card.size() == 1
			and same.card[0][0] >= same.words[0][1] - FRAME_S and _full_time(kind, same.card[0]), told)
	if words in ["", "owed"]:
		var owed := await _find_after_a_fight(index, kind, false)
		var told := "%s, words %s, card %s" % [kind, owed.words, owed.card]
		print("FIND %s, words owed: %s" % [who, told])
		if _t.check("%s: the find's card comes behind the first words" % who, owed.words.size() == 1 and owed.card.size() == 1
				and owed.card[0][0] >= owed.words[0][1] - FRAME_S, told):
			_t.check("%s: and has its full time" % who, _full_time(kind, owed.card[0]), told)
			_t.check("%s: and is not long after them" % who, owed.card[0][0] <= WhyCallout.CALM_SECONDS + FIND_LATER_S, told)
	if words in ["", "heard"]:
		var heard := await _find_after_a_fight(index, kind, true)
		print("FIND %s, words heard: %s, card %s" % [who, kind, heard.card])
		var told := "%s, card %s, another's line %s" % [kind, heard.card, heard.other]
		# Behind another's line only if that began before the card could have come.
		var calm := WhyCallout.CALM_SECONDS + 3.0 * FRAME_S
		_t.check("%s: for a player who has heard them the card comes in the first calm, for its full time" % who, heard.card.size() == 1
			and _full_time(kind, heard.card[0]) and (heard.card[0][0] <= calm or kind == "found" and not heard.other.is_empty()
			and heard.other[0] < WhyCallout.CALM_SECONDS and heard.card[0][0] - heard.other[1] <= 3.0 * FRAME_S), told)


static func _shown_for(row: Dictionary) -> float:
	return row["in_s"] + row["hold_s"] + row["out_s"]


func _full_time(kind: String, card: Array) -> bool:
	return card[1] - card[0] >= FIND_FULL_S[kind] - 3.0 * FRAME_S


# A part is found in the last second of a fight, or in the frame in which the first words go up after it. When the words and its card are up, from and to, in seconds after it.
func _find_after_a_fight(index: int, kind: String, heard: bool, as_they_go_up := false) -> Dictionary:
	await _start(index)
	if heard:
		ClearScreen.openings_heard(_game)
	_fight(true)
	while _clock < LANDED_S:
		await _play_frame()
	_home = _game.player.shown_position()
	while _clock < FIND_FIGHT_S - 1.0:
		await _play_frame()
	var banner = _game.presentation.banner
	var finds = _game.presentation.ceremony
	# This card counts real time, and the ride is played frame by frame.
	banner.now_ms = func() -> int: return int(_clock * 1000.0)
	var find := func():
		if kind == "found":
			_game.run.add_part(FOUND_PART, "cache")
		else:
			banner.show_discovery("Magnet Spool", "part", "", "Found", "part:magnet_spool", "part_gained")
	if as_they_go_up:
		_bubble.said.connect(func(_mood: String): find.call(), CONNECT_ONE_SHOT)
	else:
		find.call()
	while _clock < FIND_FIGHT_S:
		await _play_frame()
	_fight(false)
	var from := _clock
	var out := {"words": [], "card": [], "whole": 0.0, "other": []}
	var until := from + FIND_WATCHED_S
	while _clock < until:
		await _play_frame()
		if T.plant_active("--plant-find-lost") and not heard and _bubble.showing():
			banner.dismiss()
			finds.set_process(false)
		if T.plant_active("--plant-find-cut") and not heard and not out.card.is_empty() and _clock - from > out.card[0][0] + 1.0:
			banner.dismiss()
			finds.view.card = {}
		var shown: bool = finds.view.card.get("part", "") == FOUND_PART if kind == "found" else banner.showing()
		for each in [["words", not _picked.is_empty() and _bubble.still_up(_words())], ["card", shown]]:
			var spans: Array = out[each[0]]
			if each[1] and (spans.is_empty() or spans.back().size() == 3):
				spans.append([snappedf(_clock - from, 0.01), 0.0])
			elif not each[1] and not spans.is_empty() and spans.back().size() == 2:
				spans.back().append("gone")
				if each[0] == "card":
					until = _clock + FIND_GONE_S
			if each[1]:
				spans.back()[1] = snappedf(_clock - from, 0.01)
		if _picked.is_empty() and _bubble.visible and out.card.is_empty():
			if out.other.is_empty():
				out.other = [snappedf(_clock - from, 0.01), 0.0]
			out.other[1] = snappedf(_clock - from, 0.01)
		if not _picked.is_empty() and out.whole == 0.0:
			out.whole = MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * _bubble.text.split(" ").size()
	await _end()
	return out


# A crew's word has waited through a long fight for the opening, which rests after somebody else's line when the fight
# ends. A find's card that asks for the screen came in with the last blow.
func _crew_behind_the_find(index: int, who: String) -> void:
	await _start(index)
	var lines = _game.ctx.lines
	var order: Array = []
	lines.director.picked.connect(func(id: String, moment: String): order.append([moment, snappedf(_clock, 0.01), id]))
	_fight(true)
	while _clock < LANDED_S:
		await _play_frame()
	_home = _game.player.shown_position()
	while _clock < CREW_FROM_S:
		await _play_frame()
	lines.notice(CREW_MOMENT)
	while _clock < REST_FROM_S + CREW_FIGHT_S:
		await _play_frame()
	lines.director.spoke(1, CREW_REST_S)
	while _clock < REST_FROM_S + CREW_FIGHT_S + CREW_REST_S * 0.5:
		await _play_frame()
	var banner = _game.presentation.banner
	banner.now_ms = func() -> int: return int(_clock * 1000.0)
	banner.show_discovery("Magnet Spool", "part", "", "Found", "part:magnet_spool", "part_gained")
	_fight(false)
	order.clear()
	var from := _clock
	var card_at := INF
	while _clock < from + CREW_WATCHED_S:
		await _play_frame()
		if card_at == INF and banner.showing():
			card_at = _clock
		# All three have come: what follows is not judged.
		if card_at < INF and [CREW_MOMENT, "opening"].all(func(moment: String) -> bool: return order.any(func(said: Array) -> bool: return said[0] == moment)):
			break
	var crew := order.filter(func(said): return said[0] == CREW_MOMENT)
	var told := "%s, fight over at %.2f, card at %.2f" % [order.map(func(said): return said.slice(0, 2)), from, card_at]
	print("CREW %s: %s" % [who, told])
	_t.check("%s: a crew's line waits behind the find, though the first words are owed" % who,
		card_at < INF and crew.size() == 1 and crew[0][1] > card_at, told)
	_t.check("%s: and the first words come too" % who, order.any(func(said): return said[0] == "opening"), told)
	await _end()


func _under_attack(index: int, who: String) -> void:
	await _start(index)
	var came := await _until_opening(LOST_AFTER_S)
	_t.check("%s speaks in a new game" % who, came)
	if came:
		var at := _clock
		var up: Array = await _stands(true)
		_t.check("%s: the line stands to the end, whatever begins" % who, _fighting and up[0] >= up[1] - FRAME_S, "%.2f s of %.2f, begun at %.1f s" % [up[0], up[1], at])
		_t.check("%s: and a message that came meanwhile comes after it" % who, MESSAGE in _messages, str(_messages))
		_fight(false)
		var first: String = _picked[0].id
		var until := _clock + AGAIN_S
		while _clock < until:
			await _play_frame()
		_t.eq("%s: and is said once" % who, _picked.filter(func(pick): return pick.id == first).size(), 1)
	await _end()


func _after_the_fight(index: int, who: String) -> void:
	await _start(index)
	_fight(not T.plant_active("--plant-no-fight"))
	while _clock < LANDED_S:
		await _play_frame()
	_home = _game.player.shown_position()
	while _clock < FIGHT_S:
		await _play_frame()
	_t.eq("%s waits while the fight is on" % who, _picked, [])
	_t.check("%s: and the machine was there all the while" % who, T.plant_active("--plant-no-fight") or _machine.is_in_group("enemy"))
	_fight(false)
	var from := _clock
	_find_asks = true
	var came := await _until_opening(CALM_WITHIN_S)
	_find_asks = false
	_t.check("%s speaks in the calm after it, before a find that waits" % who, came, "%.1f s after it" % (_clock - from))
	_game.ctx.screen_busy.done(FIND)
	if came:
		var up: Array = await _stands(true)
		_t.check("%s: and that line stands to the end too" % who, up[0] >= up[1] - FRAME_S, "%.2f s of %.2f" % up)
	await _end()


func _after_a_scene(index: int) -> void:
	await _start(index)
	if await _until_opening(LOST_AFTER_S):
		for i in 20:
			await _play_frame()
		_game.ctx.lines.hush(3.0)
		await _play_frame()
		_t.check("a scene has the quiet it asks for", not _bubble.still_up(_words()))
		var came := await _until_opening(CALM_WITHIN_S)
		_t.check("and the line it took down is said after it", came and _picked[0].id == _picked[1].id, str(_picked))
	await _end()


# The ball is lost after 5 seconds, or when the first line has been up for most of its time, and the player starts again.
func _lost_early(index: int, who: String, under_the_line: bool) -> void:
	await _start(index)
	var until := 5.0
	if under_the_line:
		await _until_opening(LOST_AFTER_S)
		until = _clock + 0.8 * (MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * _words().split(" ").size())
	while _clock < until:
		await _play_frame()
	var ended := "%s, first run lost %s" % [who, "under the line" if under_the_line else "after 5 seconds"]
	_t.eq("%s: said by then" % ended, _picked.size(), 1 if under_the_line else 0)
	_game.run.damage(1.0e9, "test")
	while _game.flow.in_play():
		await _play_frame()
	await _launch(index)
	var came := await _until_opening(LOST_AFTER_S)
	_t.check("%s: the next run has it" % ended, came and _picked[0].id == _picked.back().id and _game.ctx.profile.stat("deaths") >= 1,
		"%s, deaths %s" % [_picked, _game.ctx.profile.stat("deaths")])
	if came:
		var up: Array = await _stands(true)
		_t.check("%s: and it stands to the end there" % ended, up[0] >= up[1] - FRAME_S, "%.2f s of %.2f" % up)
	await _end()
