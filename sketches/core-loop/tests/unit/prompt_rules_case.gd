extends RefCounted

const Bindings := preload("res://src/core/bindings.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const KeyTurns := preload("res://src/ui/key_turns.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const GameEvents := preload("res://src/core/game_events.gd")

# What the keys beside the ball say and in which order, over a scripted view of the ball: a key shows only on a tick
# its verb is ready, one at a time, the target before the rope before the button. How long and how often one stands is
# checked in key_turns_test. On the thing it works on (the hook spot, the hooked machine, a far machine for the
# trigger) it is a key and no word. The haul key wears the reel on a world line and the smash glyph on a body. LET GO
# (the RMB keycap, a fling arrow and the words) belongs to a line on the world and comes after the winch's key. The link
# from the player's verb_ready to the view is checked in harpoon_canon_test.

const DT := 1.0 / 60.0
# Long enough for a key to come.
const COMES := KeyTurns.APPEARS_S + 0.01


class StubFlow:
	extends RefCounted

	var playing := true

	func in_play() -> bool:
		return playing


class StubHud:
	extends RefCounted

	var stop_warning = null


class StubGame:
	extends RefCounted

	var events
	var flow := StubFlow.new()
	var hud := StubHud.new()


func run(t) -> void:
	var dir := "user://c1-prompts-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var game := StubGame.new()
	game.events = GameEvents.new()
	for signal_name in ["lunch_wanted", "lunch_eaten"]:
		if not game.events.has_signal(signal_name):
			game.events.add_user_signal(signal_name)
	var profile := UiProfile.new(dir)
	var glyphs := KeyGlyphs.new()
	glyphs.setup(game, profile)

	_only_when_ready(t, glyphs)
	_one_at_a_time(t, glyphs)
	_known_from_earlier_runs(t, glyphs, profile)
	_words(t, glyphs, profile, game)
	_haul_waits(t, glyphs)
	_icons_and_ball_verbs(t, glyphs)
	_let_go(t, glyphs, profile, game)
	_second_lunch(t, glyphs, profile, game)

	glyphs.free()
	game.events.free()
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


static func _view(ready: Array, line := "", airborne := false, winching := false) -> Dictionary:
	var flags := {}
	for verb in KeyGlyphs.PROMPT_VERBS:
		flags[verb] = verb in ready
	return {"ready": flags, "line": line, "charging": false, "mounted": false, "airborne": airborne, "winching": winching, "hump": Vector3.ONE,
		"points": {"harpoon": Vector3.ONE, "winch": Vector3.ONE, "boost": Vector3.ONE}}


static func _fresh(glyphs, profile) -> void:
	profile.glyph_uses = {}
	DirAccess.remove_absolute(profile.path)
	glyphs.new_run()


static func _only_when_ready(t, glyphs) -> void:
	glyphs.new_run()
	glyphs.step(COMES, _view([]))
	t.eq("nothing ready, nothing drawn", glyphs.shown_verbs(), [])
	glyphs.step(COMES, _view(["boost"]))
	t.eq("a ready verb is drawn", glyphs.shown_verbs(), ["boost"])
	glyphs.step(DT, _view([]))
	t.eq("the prompt goes the tick the press would fail", glyphs.shown_verbs(), [])
	glyphs.step(COMES, _view(["harpoon"]))
	t.eq("a ready harpoon is drawn", glyphs.shown_verbs(), ["harpoon"])
	glyphs.step(COMES, _view(["boost"]))
	t.eq("only the ready verb is drawn", glyphs.shown_verbs(), ["boost"])


static func _one_at_a_time(t, glyphs) -> void:
	glyphs.new_run()
	glyphs.step(2.0, _view(["winch", "boost"], "body"))
	t.eq("two ready: one drawn, the line on the body", glyphs.shown_verbs(), ["winch"])
	t.eq("it is in the highest state", glyphs.shown[0]["state"], "line_body")
	glyphs.new_run()
	glyphs.step(2.0, _view(["winch", "boost"], "world"))
	t.eq("two ready on a world line: the line still wins", glyphs.shown_verbs(), ["winch"])
	t.eq("it is in the world-line state", glyphs.shown[0]["state"], "line_world")
	glyphs.new_run()
	glyphs.step(COMES, _view(["harpoon", "boost"], "", true))
	t.eq("two ready in the air: the hook", glyphs.shown_verbs(), ["harpoon"])


static func _known_from_earlier_runs(t, glyphs, profile) -> void:
	for uses in [["winch", "world"], ["smash", "body"]]:
		_fresh(glyphs, profile)
		glyphs.step(2.0, _view(["winch"], uses[1]))
		t.eq("%s: a new player sees the key" % uses[0], glyphs.shown_verbs(), ["winch"])
		for i in KeyTurns.LEARNED:
			profile.add_use(uses[0])
		glyphs.new_run()
		glyphs.step(2.0, _view(["winch"], uses[1]))
		t.eq("%s: one who did it in earlier runs does not" % uses[0], glyphs.shown_verbs(), [])
	_fresh(glyphs, profile)


static func _words(t, glyphs, profile, game) -> void:
	_fresh(glyphs, profile)
	glyphs.step(COMES, _view(["harpoon"]))
	t.eq("the hook's key stands at the hook spot without a word", [glyphs.shown_verbs(), Array(glyphs.drawn_words())], [["harpoon"], []])
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	t.eq("a bite counts a success on the profile", profile.uses("harpoon"), 1)
	glyphs.step(COMES, _view(["harpoon"]))
	t.eq("and takes the key away", glyphs.shown_verbs(), [])

	_fresh(glyphs, profile)
	glyphs.step(COMES, _view(["winch"], "body"))
	t.eq("the smash key stands at the hooked machine from the bite, without a word", [glyphs.shown_verbs(), "SMASH" in glyphs.drawn_words()], [["winch"], false])
	game.events.line_state_changed.emit("smash_committed", null, Vector3.ZERO, "")
	t.eq("a committed smash counts a smash on the profile", profile.uses("smash"), 1)

	_fresh(glyphs, profile)
	var far := _view([])
	far["prey"] = Vector3.ONE
	glyphs.step(COMES, far)
	t.eq("a machine far ahead wears the trigger, without a word", [glyphs.shown_prompts(), glyphs.shown_glyphs(), Array(glyphs.drawn_words())], [["fire"], ["key_lmb"], []])
	far["ready"]["harpoon"] = true
	glyphs.step(COMES, far)
	t.eq("the hook goes before the trigger", glyphs.shown_prompts(), ["harpoon"])
	far["ready"]["harpoon"] = false
	game.events.shot_fired.emit("bolt", Vector3.ZERO, Vector3.ONE)
	glyphs.new_run()
	glyphs.step(COMES, far)
	t.eq("after one shot the player knows it", glyphs.shown_prompts(), [])

	_fresh(glyphs, profile)
	var hump := _view(["boost"])
	hump["hump"] = Vector3.INF
	glyphs.step(COMES, hump)
	t.eq("a rolling ball is shown no boost key", glyphs.shown_verbs(), [])
	hump["hump"] = Vector3(7.0, 1.6, -5.0)
	glyphs.step(COMES, hump)
	t.eq("at the foot of a hump it is, on the hump and without a word", [glyphs.shown_verbs(), glyphs.prompt_point("boost"), glyphs.on_thing("boost")],
		[["boost"], Vector3(7.0, 1.6, -5.0), true])
	hump["hump"] = Vector3.INF
	glyphs.step(COMES, hump)
	t.eq("past the hump it goes, and does not move to the ball", glyphs.shown_verbs(), [])
	hump["hump"] = Vector3(7.0, 1.6, -5.0)
	glyphs.step(COMES, hump)
	game.events.boosted.emit(Vector3.FORWARD)
	glyphs.step(COMES, hump)
	t.eq("it goes the moment the ball has boosted", glyphs.shown_verbs(), [])
	glyphs.step(KeyGlyphs.BOOST_REST - 1.0, hump)
	t.eq("and stays away at the humps right after", glyphs.shown_verbs(), [])
	glyphs.step(1.0, hump)
	t.eq("a later hump may say it again until it has been done three times", glyphs.shown_verbs(), ["boost"])
	var wall := _view(["interact"])
	wall["face"] = Vector3(3.0, 2.0, 0.0)
	glyphs.step(COMES, wall)
	t.eq("the mount key stands on the wall it grips", [glyphs.shown_verbs(), glyphs.prompt_point("interact"), glyphs.on_thing("interact")],
		[["interact"], Vector3(3.0, 2.0, 0.0), true])

	# E and Space say what the key does where the ball is, whether the player knows it or not.
	_fresh(glyphs, profile)
	t.eq("E says MOUNT off the pylon", glyphs.word_for("interact", "", Bindings.ball_state("", false, false, false)), "MOUNT")
	t.eq("Space says JUMP on the ground", glyphs.word_for("jump", "", Bindings.ball_state("", false, false, false)), "JUMP")
	t.eq("DOUBLE JUMP in the air", glyphs.word_for("jump", "", Bindings.ball_state("", false, false, true)), "DOUBLE JUMP")
	t.eq("and SLINGSHOT on the pylon", glyphs.word_for("jump", "", Bindings.ball_state("", false, true, false)), "SLINGSHOT")
	t.eq("SLINGSHOT still while it charges there", glyphs.word_for("jump", "", glyphs._word_state("jump", {"charging": true, "mounted": true, "airborne": false, "line": ""})), "SLINGSHOT")
	for i in KeyTurns.LEARNED:
		profile.add_use("interact")
	t.eq("E still reads MOUNT for one who knows it", glyphs.word_for("interact", "", Bindings.ball_state("", false, false, false)), "MOUNT")
	t.eq("and Space keeps its own count", glyphs.word_for("jump", "", Bindings.ball_state("", false, false, false)), "JUMP")


# Low health is the one moment its key goes before every other, and it goes when the tin is empty.
static func _second_lunch(t, glyphs, profile, game) -> void:
	_fresh(glyphs, profile)
	var hungry := _view(["harpoon"])
	hungry["lunch"] = true
	glyphs.step(COMES, hungry)
	t.eq("a full tin alone asks for nothing", glyphs.shown_prompts(), ["harpoon"])
	game.events.emit_signal("lunch_wanted")
	glyphs.step(COMES, hungry)
	t.eq("low health brings the lunch key before the hook, without a word", [glyphs.shown_prompts(), Array(glyphs.drawn_words()).has("LUNCH")], [[KeyGlyphs.LUNCH], false])
	hungry["lunch"] = false
	glyphs.step(COMES, hungry)
	t.check("not while holding the key would do nothing", not KeyGlyphs.LUNCH in glyphs.shown_prompts())
	hungry["lunch"] = true
	game.events.emit_signal("lunch_eaten")
	glyphs.step(COMES, hungry)
	t.check("eaten, it goes", not KeyGlyphs.LUNCH in glyphs.shown_prompts())


static func _haul_waits(t, glyphs) -> void:
	glyphs.new_run()
	glyphs.record_use("winch")
	glyphs.step(1.0, _view(["winch"], "world"))
	t.eq("the reel prompt waits for a line on the world to stand 1.5 s", glyphs.shown_verbs(), [])
	glyphs.step(0.6, _view(["winch"], "world"))
	t.eq("it shows once the line has stood 1.5 s", glyphs.shown_verbs(), ["winch"])
	glyphs.new_run()
	glyphs.step(1.0, _view(["winch"], "world"))
	glyphs.step(DT, _view(["winch"], "world", false, true))
	glyphs.step(1.0, _view(["winch"], "world"))
	t.eq("a Z press restarts the wait", glyphs.shown_verbs(), [])


static func _icons_and_ball_verbs(t, glyphs) -> void:
	t.eq("the haul prompt wears the reel on a world line", glyphs.icon_of("winch", "world"), Icons.REEL)
	t.eq("the haul prompt wears the smash glyph on a body", glyphs.icon_of("winch", "body"), "ab_sable_smash")
	t.eq("the mount prompt keeps its turret icon", glyphs.icon_of("interact", ""), "ab_sable_mount")
	t.eq("the slingshot prompt keeps its launch icon", glyphs.icon_of("jump", ""), "ab_sable_vault")
	t.check("the reel glyph draws, apart from the smash glyph", Icons.glyph_of(Icons.REEL) == "reel" and Icons.glyph_of(Icons.REEL) != Icons.glyph_of("ab_sable_smash"),
		"reel is %s, smash is %s" % [Icons.glyph_of(Icons.REEL), Icons.glyph_of("ab_sable_smash")])
	glyphs.new_run()
	glyphs.step(COMES, _view(["interact", "harpoon", "boost"]))
	t.eq("the hook's target goes before E at the face and the boost", glyphs.shown_verbs(), ["harpoon"])
	glyphs.new_run()
	glyphs.step(COMES, _view(["jump"]))
	t.eq("a ready slingshot is drawn", glyphs.shown_verbs(), ["jump"])


static func _let_go(t, glyphs, profile, game) -> void:
	_fresh(glyphs, profile)
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(COMES, _view(["winch"], "world", true))
	t.eq("a first swing shows the winch as soon as the hook catches", glyphs.shown_prompts(), ["winch"])
	t.eq("a first swing names the bound reel key", glyphs.shown_glyphs(), ["key_z"])
	var pull := _view(["winch"], "world", true, true)
	pull.swing_gain = 0.0
	glyphs.step(COMES, pull)
	t.eq("pulling straight at the hook keeps the winch cue", glyphs.shown_prompts(), ["winch"])
	pull.swing_gain = 1.0
	glyphs.step(COMES, pull)
	t.eq("the powered swing replaces the winch cue with the release", glyphs.shown_prompts(), ["letgo"])
	pull.swing_gain = 0.6
	glyphs.step(COMES, pull)
	t.eq("the cue stays up as the ball swings past", glyphs.shown_prompts(), ["letgo"])
	_fresh(glyphs, profile)
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	t.eq("a line on the world counts for LET GO", profile.uses(KeyGlyphs.LETGO), 1)
	_fresh(glyphs, profile)
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(COMES, _view([], "world"))
	t.eq("LET GO is the RMB prompt with its words", [glyphs.shown_glyphs(), Array(glyphs.drawn_words())], [["key_rmb"], ["LET GO"]])
	glyphs.step(COMES, _view([]))
	t.eq("it goes the tick the line lets go", glyphs.shown_prompts(), [])
	t.eq("LET GO is a prompt and no verb: the verbs list leaves it out", glyphs.shown_verbs(), [])
	game.events.line_state_changed.emit("latched_body", null, Vector3.ZERO, "")
	glyphs.step(COMES, _view([], "body"))
	t.check("a line on a body never shows it", not "letgo" in glyphs.shown_prompts(), "shown %s" % [glyphs.shown_prompts()])
	_fresh(glyphs, profile)
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(2.0, _view(["winch", "boost"], "world"))
	t.eq("the winch prompt goes before LET GO", glyphs.shown_prompts(), ["winch"])
	t.eq("the bar is told its glyph", glyphs.shown_glyphs(), ["key_z"])
