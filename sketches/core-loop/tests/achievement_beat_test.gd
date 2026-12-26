# PLANT --plant-missing-card -> [all the missing crew checked]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")

# ST5-3: every achievement row that unlocks a pilot carries a beat line of at most
# BEAT_WORDS words, validate refuses a pilot row without one or with one past the cap, the
# earned toast carries the story, and the locked card keeps it a surprise.
# 2026-10-10 (w13 B5 fix round, re-pin): a beat-less row with a delivered cosmetic reward
# toasts its name then "New look: <item>" (CUSTOMIZE section 4); validate now gets the real
# cosmetic ids, and the beat checks filter on validate's beat messages only, so a reward id
# that happens to contain "beat" (trail_any_downbeat) is not counted as a beat problem.

var _t := preload("res://tests/support/t.gd").new("achievement_beat_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var pilots := 0
	# 2026-10-17 (crown authored pass): a pilot's "or" rule row (Tally's isles_rescued) opens that pilot too, so it
	# carries a beat like a pilot reward row; 7 rows with Patch's patch_spliced promoted.
	var or_rows := ClassDef.all().filter(func(d): return d.unlock.has("or")).map(func(d): return ClassDef.unlock_row(String(d.unlock["or"])))
	for id in Achievements.ids():
		var row: Dictionary = Achievements.row(id)
		if not row.get("reward", {}).has("pilot") and not or_rows.has(id):
			_t.check("%s has no beat" % id, not row.has("beat"), str(row.get("beat", "")))
			continue
		pilots += 1
		var beat := Achievements.beat_of(id)
		var words := beat.split(" ", false).size()
		_t.check("%s beat within cap" % id, beat != "" and words <= Achievements.BEAT_WORDS, "%d words: %s" % [words, beat])
		_t.eq("%s toast second line" % id, Achievements.toast_text(id), "%s\n%s" % [row["name"], beat])
	_t.eq("pilot unlock rows", pilots, 7)
	_t.eq("a row without a beat toasts its name first", Achievements.toast_text("kills_100").split("\n")[0], "Hundred Down")
	_t.eq("a delivered cosmetic reward toasts New look", Achievements.toast_text("kills_100"), "Hundred Down\nNew look: %s" % Cosmetics.row("paint_rivet_forge")["name"])
	# The pending id is read at runtime, as achievement_rows_case does for PENDING_PILOTS.
	var pending: Array = Cosmetics.PENDING_ART.filter(func(id): return Achievements.for_cosmetic(id) != "")
	if pending.is_empty():
		var rewarded: Array = Achievements.ROWS.keys().filter(func(a): return Achievements.beat_of(a) == "" and String(Achievements.reward_of(a).get("cosmetic", "")) != "")
		var silent: Array = rewarded.filter(func(a): return not Achievements.toast_text(a).contains("\nNew look: "))
		# A look for a pilot who has no body yet is not named: nobody could wear it.
		var unworn: Array = rewarded.filter(func(a): return ClassDef.waits_for_body(String(Cosmetics.row(Achievements.reward_of(a)["cosmetic"]).get("pilot", ""))))
		_t.check("with no pending art, every cosmetic-reward toast names its look, but for a pilot without a body",
			rewarded.size() > unworn.size() and silent == unworn, "silent %s, want %s" % [silent, unworn])
	else:
		_t.eq("a pending cosmetic reward toasts its name only", Achievements.toast_text(Achievements.for_cosmetic(pending[0])), Achievements.row(Achievements.for_cosmetic(pending[0]))["name"])
	var felt := Achievements.for_cosmetic("shell_sable_felt")
	_t.eq("a delivered shell reward toasts New look", Achievements.toast_text(felt), "%s\nNew look: %s" % [Achievements.row(felt)["name"], Cosmetics.row("shell_sable_felt")["name"]])

	var signals := Achievements.bus_signals()
	var ids: Array = []
	for def in ClassDef.all():
		ids.append(def.id)
	var bare: Dictionary = Achievements.row("brindle_routed").duplicate(true)
	bare.erase("beat")
	var long: Dictionary = Achievements.row("brindle_routed").duplicate(true)
	long["beat"] = "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen"
	var cosmetics := Cosmetics.ids()
	var beat_problem := func(p): return p.contains(": beat ") or p.contains("beat line")
	_t.check("validate refuses a pilot row with no beat", not Achievements.validate({"x": bare}, signals, ids, cosmetics).filter(beat_problem).is_empty(), "")
	_t.check("validate refuses a beat past the cap", not Achievements.validate({"x": long}, signals, ids, cosmetics).filter(beat_problem).is_empty(), "")
	var table_beat := Achievements.validate(Achievements.ROWS, signals, ids, cosmetics).filter(beat_problem)
	_t.check("the table validates", table_beat.is_empty(), "%s" % [table_beat])

	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _frames(3)
	_game.flow.press_start()
	await _frames(2)
	var checked := 0
	for card in _game.screens.class_cards():
		if not card.locked or card.def.starter or ("--plant-missing-card" in OS.get_cmdline_user_args() and checked > 0):
			continue
		var id := Achievements.for_pilot(card.def.id)
		checked += 1
		var beat := Achievements.beat_of(id)
		_t.check("%s gives the clue without the outcome" % card.def.display_name,
			card.hint_text.begins_with(String(card.def.unlock["label"])) and not card.hint_text.contains(beat), card.hint_text)
		_game.events.achievement_earned.emit(id)
		_t.check("%s earns the story on the HUD" % card.def.display_name,
			_game.hud.ach_waiting().has(Achievements.toast_text(id)) and Achievements.toast_text(id).ends_with("\n" + beat), beat)
	_t.eq("all the missing crew checked", checked, ClassDef.all().filter(func(def): return def.body_ready).size() - 1)
	_game.free()
	quit(_t.verdict())
