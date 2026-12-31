extends RefCounted

const Bindings := preload("res://src/core/bindings.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const GameEvents := preload("res://src/core/game_events.gd")

# The prompt rules of design-v3/LEGIBILITY.md section 5 over a scripted view of the ball: a
# prompt shows only on a tick its verb is ready, one at a time and the higher ball state first,
# it retires after three successes (five for the smash), returns after a failed press, after 90 s
# unused, that return lasting 3 s of ready ticks. On the thing it works on (the hook spot, the hooked
# machine, a far machine for the trigger) it is a key and no word. The haul prompt
# wears the reel on a world line and the smash glyph on a body, E and the slingshot come through
# the same table. LET GO (the RMB keycap, a fling arrow and the words) rides a line standing on the
# world for the first three world latches of a profile only, counts toward the one-prompt limit and
# sorts below the Z winch prompt. These are rule checks over a scripted view; the link from the player's
# verb_ready to the view is checked in harpoon_canon_test.

const DT := 1.0 / 60.0


class StubFlow:
	extends RefCounted

	var playing := true

	func in_play() -> bool:
		return playing


class StubHud:
	extends RefCounted

	var stop_warning = null


class StubUltimate:
	extends RefCounted

	var current := "windup"

	func phase() -> String:
		return current


class StubCombat:
	extends RefCounted

	var ultimate := StubUltimate.new()


class StubPlayer:
	extends RefCounted

	var set_piece := false

	func in_set_piece() -> bool:
		return set_piece


class StubGame:
	extends RefCounted

	var events
	var flow := StubFlow.new()
	var hud := StubHud.new()
	var player := StubPlayer.new()
	var combat := StubCombat.new()


class CountingProfile:
	extends UiProfile

	var saves := 0

	func save() -> void:
		saves += 1
		super.save()


class StubProfile:
	extends RefCounted

	var counts := {}

	func uses(action: String) -> int:
		return int(counts.get(action, 0))

	func add_use(action: String) -> int:
		counts[action] = uses(action) + 1
		return counts[action]


func run(t) -> void:
	var dir := "user://c1-prompts-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var game := StubGame.new()
	game.events = GameEvents.new()
	var profile := UiProfile.new(dir)
	var glyphs := KeyGlyphs.new()
	glyphs.setup(game, profile)

	_q_is_no_zero(t)
	_only_when_ready(t, glyphs)
	_one_at_a_time(t, glyphs)
	_retire_and_return(t, glyphs, profile)
	_smash_retires_at_five(t, glyphs, profile)
	_words(t, glyphs, profile, game)
	_haul_waits(t, glyphs)
	_returns_count_ready_ticks(t, glyphs, profile)
	_icons_and_ball_verbs(t, glyphs)
	_let_go(t, glyphs, profile, game)
	_second_lunch(t, glyphs, profile)
	_too_hot(t, glyphs, profile)
	_retired_stops_writing(t, dir)

	for verb in KeyGlyphs.PICTURES:
		@warning_ignore("unsafe_method_access")
		t.check("the picture beside the %s key is a drawn shape, not the dot of an unknown name" % verb, (FoeShapes.PICTURES if verb == KeyGlyphs.VENT else Icons.SHAPES).has(KeyGlyphs.PICTURES[verb]))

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


# At the size of a sign the family's own Q was read as a zero: its tail has to stand clear of the ring.
static func _q_is_no_zero(t) -> void:
	for height: float in [Keycap.MIN_H, 24.0, 28.0, 32.0]:
		var letter := Keycap.font_size(height)
		var tail := Keycap.q_tail(Vector2.ZERO, letter)
		var ring := Vector2(UiFonts.width("0", letter) * 0.5, letter * 0.36)
		t.check("the Q's tail starts inside its ring, %d px" % height, absf(tail[0].x) < ring.x and tail[0].y < ring.y)
		t.check("the Q's tail ends 2 px outside it and still on the cap, %d px" % height,
			tail[1].x > ring.x + 2.0 and tail[1].x < height * 0.5 - 2.0 and tail[1].y < height * 0.5 - 2.0, "%s ring %s" % [tail, ring])


static func _only_when_ready(t, glyphs) -> void:
	glyphs.new_run()
	glyphs.step(DT, _view([]))
	t.eq("nothing ready, nothing drawn", glyphs.shown_verbs(), [])
	glyphs.step(DT, _view(["boost"]))
	t.eq("a ready verb is drawn", glyphs.shown_verbs(), ["boost"])
	glyphs.step(DT, _view([]))
	t.eq("the prompt goes the tick the press would fail", glyphs.shown_verbs(), [])
	glyphs.step(DT, _view(["harpoon"]))
	t.eq("a ready harpoon is drawn", glyphs.shown_verbs(), ["harpoon"])
	glyphs.step(DT, _view(["boost"]))
	t.eq("only the ready verb is drawn", glyphs.shown_verbs(), ["boost"])


static func _one_at_a_time(t, glyphs) -> void:
	glyphs.new_run()
	glyphs.step(2.0, _view(["winch", "harpoon", "boost"], "body"))
	t.eq("three ready: one drawn, the line on the body", glyphs.shown_verbs(), ["winch"])
	t.eq("it is in the highest state", glyphs.shown[0]["state"], "line_body")
	glyphs.new_run()
	glyphs.step(2.0, _view(["winch", "harpoon", "boost"], "world"))
	t.eq("three ready on a world line: the line still wins", glyphs.shown_verbs(), ["winch"])
	t.eq("it is in the world-line state", glyphs.shown[0]["state"], "line_world")
	glyphs.new_run()
	glyphs.step(DT, _view(["harpoon", "boost"], "", true))
	t.eq("two ready in the air: the hook", glyphs.shown_verbs(), ["harpoon"])
	# The aim sweeps past one hook place after another: the big tool's key does not come up in between.
	glyphs.new_run()
	var seen := {}
	for i in 240:
		glyphs.step(DT, _view(["ultimate", "harpoon"] if i % 24 < 12 else ["ultimate"]))
		for verb in glyphs.shown_verbs():
			seen[verb] = true
	t.eq("a hook place that comes and goes: one key, not two in turn", seen.keys(), ["harpoon"])
	for i in 70:
		glyphs.step(DT, _view(["ultimate"]))
	t.eq("once the aim has settled the big tool's key is there", glyphs.shown_verbs(), ["ultimate"])


static func _retire_and_return(t, glyphs, profile) -> void:
	_fresh(glyphs, profile)
	for i in 3:
		glyphs.record_use("boost")
	glyphs.step(DT, _view(["boost"]))
	t.eq("three successes retire it", glyphs.shown_verbs(), [])
	glyphs.returned("boost")
	glyphs.step(DT, _view(["boost"]))
	t.eq("a failed press brings it back", glyphs.shown_verbs(), ["boost"])
	for i in 170:
		glyphs.step(DT, _view(["boost"]))
	t.eq("it is still there 2.8 s after the failure", glyphs.shown_verbs(), ["boost"])
	for i in 20:
		glyphs.step(DT, _view(["boost"]))
	t.eq("it is gone 3.2 s after the failure", glyphs.shown_verbs(), [])
	glyphs.record_use("boost")
	for i in 88:
		glyphs.step(1.0, _view([]))
	glyphs.step(DT, _view(["boost"]))
	t.eq("it stays retired just short of 90 s unused", glyphs.shown_verbs(), [])
	glyphs.step(2.0, _view(["boost"]))
	t.eq("90 s unused brings it back", glyphs.shown_verbs(), ["boost"])
	glyphs.step(1.0, _view(["boost"]))
	glyphs.step(DT, _view(["boost"]))
	t.eq("the 90 s return retires again after 3 s of ready ticks", glyphs.shown_verbs(), [])
	glyphs.record_use("boost")
	glyphs.step(DT, _view(["boost"]))
	t.eq("a success clears the return", glyphs.shown_verbs(), [])
	glyphs.new_run()
	glyphs.step(DT, _view(["boost"]))
	t.eq("a new run does not teach it again", glyphs.shown_verbs(), [])


static func _smash_retires_at_five(t, glyphs, profile) -> void:
	_fresh(glyphs, profile)
	glyphs.step(3.0, _view(["winch"], "body"))
	glyphs.step(DT, _view([]))
	for i in 4:
		profile.add_use("smash")
	glyphs.step(2.0, _view(["winch"], "body"))
	t.eq("four smashes do not retire the smash prompt", glyphs.shown_verbs(), ["winch"])
	glyphs.step(DT, _view([]))
	profile.add_use("smash")
	glyphs.step(2.0, _view(["winch"], "body"))
	t.eq("five smashes do", glyphs.shown_verbs(), [])
	_fresh(glyphs, profile)
	glyphs.step(3.0, _view(["winch"], "world"))
	glyphs.step(DT, _view([]))
	for i in 3:
		profile.add_use("winch")
	glyphs.step(2.0, _view(["winch"], "world"))
	t.eq("three winches retire the world-line prompt", glyphs.shown_verbs(), [])


static func _words(t, glyphs, profile, game) -> void:
	_fresh(glyphs, profile)
	glyphs.step(DT, _view(["harpoon"]))
	t.eq("the hook's key stands at the hook spot without a word", [glyphs.shown_verbs(), Array(glyphs.drawn_words())], [["harpoon"], []])
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	t.eq("a bite counts a success on the profile", profile.uses("harpoon"), 1)
	for i in 2:
		game.events.line_state_changed.emit("latched_body", null, Vector3.ZERO, "")
	glyphs.step(DT, _view(["harpoon"]))
	t.eq("three bites take the key away", glyphs.shown_verbs(), [])

	_fresh(glyphs, profile)
	glyphs.step(DT, _view(["winch"], "body"))
	t.eq("the smash key stands at the hooked machine from the bite, without a word", [glyphs.shown_verbs(), "SMASH" in glyphs.drawn_words()], [["winch"], false])
	game.events.line_state_changed.emit("smash_committed", null, Vector3.ZERO, "")
	t.eq("a committed smash counts a smash on the profile", profile.uses("smash"), 1)

	_fresh(glyphs, profile)
	var far := _view([])
	far["prey"] = Vector3.ONE
	glyphs.step(DT, far)
	t.eq("a machine far ahead wears the trigger, without a word", [glyphs.shown_prompts(), glyphs.shown_glyphs(), Array(glyphs.drawn_words())], [["fire"], ["key_lmb"], []])
	far["ready"]["harpoon"] = true
	glyphs.step(DT, far)
	t.eq("the hook goes before the trigger", glyphs.shown_prompts(), ["harpoon"])
	far["ready"]["harpoon"] = false
	game.events.shot_fired.emit("bolt", Vector3.ZERO, Vector3.ONE)
	glyphs.step(DT, far)
	t.eq("one shot and it never comes back", glyphs.shown_prompts(), [])

	_fresh(glyphs, profile)
	var hump := _view(["boost"])
	hump["hump"] = Vector3.INF
	glyphs.step(DT, hump)
	t.eq("a rolling ball is shown no boost key", glyphs.shown_verbs(), [])
	hump["hump"] = Vector3(7.0, 1.6, -5.0)
	glyphs.step(DT, hump)
	t.eq("at the foot of a hump it is, on the hump and without a word", [glyphs.shown_verbs(), glyphs.prompt_point("boost"), glyphs.on_thing("boost")],
		[["boost"], Vector3(7.0, 1.6, -5.0), true])
	hump["hump"] = Vector3.INF
	glyphs.step(DT, hump)
	t.eq("past the hump it goes, and does not move to the ball", glyphs.shown_verbs(), [])
	hump["hump"] = Vector3(7.0, 1.6, -5.0)
	glyphs.step(DT, hump)
	game.events.boosted.emit(Vector3.FORWARD)
	glyphs.step(DT, hump)
	t.eq("it goes the moment the ball has boosted", glyphs.shown_verbs(), [])
	glyphs.step(KeyGlyphs.BOOST_REST - 1.0, hump)
	t.eq("and stays away at the humps right after", glyphs.shown_verbs(), [])
	glyphs.step(1.0, hump)
	t.eq("a later hump may say it again until it has been done three times", glyphs.shown_verbs(), ["boost"])
	var wall := _view(["interact"])
	wall["face"] = Vector3(3.0, 2.0, 0.0)
	glyphs.step(DT, wall)
	t.eq("the mount key stands on the wall it grips", [glyphs.shown_verbs(), glyphs.prompt_point("interact"), glyphs.on_thing("interact")],
		[["interact"], Vector3(3.0, 2.0, 0.0), true])

	# E and Space say what the key does where the ball is, before and after the prompt first retires (PF-03).
	_fresh(glyphs, profile)
	t.eq("E says MOUNT off the pylon", glyphs.word_for("interact", "", Bindings.ball_state("", false, false, false)), "MOUNT")
	t.eq("Space says JUMP on the ground", glyphs.word_for("jump", "", Bindings.ball_state("", false, false, false)), "JUMP")
	t.eq("DOUBLE JUMP in the air", glyphs.word_for("jump", "", Bindings.ball_state("", false, false, true)), "DOUBLE JUMP")
	t.eq("and SLINGSHOT on the pylon", glyphs.word_for("jump", "", Bindings.ball_state("", false, true, false)), "SLINGSHOT")
	t.eq("SLINGSHOT still while it charges there", glyphs.word_for("jump", "", glyphs._word_state("jump", {"charging": true, "mounted": true, "airborne": false, "line": ""})), "SLINGSHOT")
	for i in KeyGlyphs.RETIRE_AFTER["interact"]:
		profile.add_use("interact")
	t.eq("E still reads MOUNT after its prompt first retires", glyphs.word_for("interact", "", Bindings.ball_state("", false, false, false)), "MOUNT")
	t.eq("and Space keeps its own count", glyphs.word_for("jump", "", Bindings.ball_state("", false, false, false)), "JUMP")


# The last seconds before the shell goes off: its key alone, and only then.
static func _too_hot(t: Variant, glyphs: Variant, profile: Variant) -> void:
	_fresh(glyphs, profile)
	var hot := _view(["harpoon", "jump"])
	hot["too_hot"] = true
	@warning_ignore("unsafe_method_access")
	glyphs.step(DT, hot)
	@warning_ignore("unsafe_method_access")
	t.eq("a shell about to go off asks for the brake alone", [glyphs.shown_prompts(), KeyGlyphs.glyph_of(KeyGlyphs.VENT)], [[KeyGlyphs.VENT], KeyGlyphs.glyph_of("haul")])
	hot["pull"] = {"on": true, "at": Vector3.ZERO, "word": KeyGlyphs.PULL_WORD}
	@warning_ignore("unsafe_method_access")
	glyphs.step(DT, hot)
	@warning_ignore("unsafe_method_access")
	t.eq("a held pull goes first", glyphs.shown_prompts(), [KeyGlyphs.PULL])
	hot["pull"]["on"] = false
	@warning_ignore("unsafe_method_access")
	glyphs.step(DT, hot)
	@warning_ignore("unsafe_method_access")
	t.eq("a pull that is only offered does not hide it", glyphs.shown_prompts(), [KeyGlyphs.VENT])
	hot["pull"] = {}
	hot["too_hot"] = false
	@warning_ignore("unsafe_method_access")
	glyphs.step(DT, hot)
	@warning_ignore("unsafe_method_access")
	t.check("cooled, it goes", not KeyGlyphs.VENT in glyphs.shown_prompts() and not glyphs.shown_prompts().is_empty(), str(glyphs.shown_prompts()))


# Low health is the one moment its key goes before every other, and it goes when the tin is empty.
static func _second_lunch(t, glyphs, profile) -> void:
	_fresh(glyphs, profile)
	var hungry := _view(["harpoon"])
	hungry["lunch"] = false
	glyphs.step(DT, hungry)
	t.eq("a tin that does not ask shows no key", glyphs.shown_prompts(), ["harpoon"])
	hungry["lunch"] = true
	glyphs.step(DT, hungry)
	t.eq("low health brings the lunch key before the hook, without a word", [glyphs.shown_prompts(), Array(glyphs.drawn_words()).has("LUNCH")], [[KeyGlyphs.LUNCH], false])
	hungry["lunch"] = false
	glyphs.step(DT, hungry)
	t.eq("the tin asks no longer, it goes", glyphs.shown_prompts(), ["harpoon"])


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


# A return counts down only on ticks the verb is ready; the first-availability and 90 s returns
# last at most 3 s of ready ticks, so a ready-almost-always verb does not sit on screen.
static func _returns_count_ready_ticks(t, glyphs, profile) -> void:
	_fresh(glyphs, profile)
	for i in 3:
		profile.add_use("boost")
	glyphs.step(3.0, _view(["boost"]))
	glyphs.returned("boost")
	for i in 600:
		glyphs.step(DT, _view([]))
	glyphs.step(DT, _view(["boost"]))
	t.eq("a failed press is still owed after 10 s of the verb not being ready", glyphs.shown_verbs(), ["boost"])
	for i in 170:
		glyphs.step(DT, _view(["boost"]))
	t.eq("it is still shown 2.8 s of ready ticks after the failure", glyphs.shown_verbs(), ["boost"])
	for i in 20:
		glyphs.step(DT, _view(["boost"]))
	t.eq("it is gone after 3 s of ready ticks", glyphs.shown_verbs(), [])
	_fresh(glyphs, profile)
	for i in 3:
		profile.add_use("boost")
	for i in 100:
		glyphs.step(DT, _view([]))
	for i in 170:
		glyphs.step(DT, _view(["boost"]))
	t.eq("the first return is spent on ready ticks only: shown 2.8 s in", glyphs.shown_verbs(), ["boost"])
	for i in 20:
		glyphs.step(DT, _view(["boost"]))
	t.eq("the first return retires at 3 s of ready ticks, not 3 s of the clock", glyphs.shown_verbs(), [])
	t.eq("a ready prompt of a verb used and retired stays gone for good", glyphs.retired("boost"), true)


static func _icons_and_ball_verbs(t, glyphs) -> void:
	t.eq("the haul prompt wears the reel on a world line", glyphs.icon_of("winch", "world"), Icons.REEL)
	t.eq("the haul prompt wears the reel on a body too", glyphs.icon_of("winch", "body"), Icons.REEL)
	t.eq("the mount prompt keeps its turret icon", glyphs.icon_of("interact", ""), "ab_sable_mount")
	t.eq("the slingshot prompt keeps its launch icon", glyphs.icon_of("jump", ""), "ab_sable_vault")
	t.check("the reel glyph draws, apart from the smash glyph", Icons.glyph_of(Icons.REEL) == "reel" and Icons.glyph_of(Icons.REEL) != Icons.glyph_of("ab_sable_smash"),
		"reel is %s, smash is %s" % [Icons.glyph_of(Icons.REEL), Icons.glyph_of("ab_sable_smash")])
	glyphs.new_run()
	glyphs.step(DT, _view(["interact", "harpoon", "boost"]))
	t.eq("E at the face goes before the harpoon and the boost", glyphs.shown_verbs(), ["interact"])
	glyphs.new_run()
	glyphs.step(DT, _view(["jump"]))
	t.eq("a ready slingshot is drawn", glyphs.shown_verbs(), ["jump"])


static func _let_go(t, glyphs, profile, game) -> void:
	_fresh(glyphs, profile)
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(DT, _view(["winch"], "world", true))
	t.eq("a first swing shows the winch as soon as the hook catches", glyphs.shown_prompts(), ["winch"])
	t.eq("a first swing names the bound reel key", glyphs.shown_glyphs(), ["key_z"])
	var pull := _view(["winch"], "world", true, true)
	pull.swing_gain = 0.0
	glyphs.step(DT, pull)
	t.eq("pulling straight at the hook keeps the winch cue", glyphs.shown_prompts(), ["winch"])
	pull.swing_gain = 1.0
	glyphs.step(DT, pull)
	t.eq("the powered swing replaces the winch cue with the release", glyphs.shown_prompts(), ["letgo"])
	pull.swing_gain = 0.6
	glyphs.step(DT, pull)
	t.eq("the cue stays up as the ball swings past", glyphs.shown_prompts(), ["letgo"])
	_fresh(glyphs, profile)
	var shown_on := []
	for latch in 4:
		game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
		glyphs.step(DT, _view([], "world"))
		shown_on.append("letgo" in glyphs.shown_prompts())
		glyphs.step(DT, _view([]))
	t.eq("LET GO shows on the first three world latches and not the fourth", shown_on, [true, true, true, false])
	_fresh(glyphs, profile)
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(DT, _view([], "world"))
	t.eq("LET GO is the RMB prompt with its words", [glyphs.shown_glyphs(), Array(glyphs.drawn_words())], [["key_rmb"], ["LET GO"]])
	glyphs.step(DT, _view([]))
	t.eq("it goes the tick the line lets go", glyphs.shown_prompts(), [])
	t.eq("LET GO is a prompt and no verb: the verbs list leaves it out", glyphs.shown_verbs(), [])
	game.events.line_state_changed.emit("latched_body", null, Vector3.ZERO, "")
	glyphs.step(DT, _view([], "body"))
	t.check("a line on a body never shows it", not "letgo" in glyphs.shown_prompts(), "shown %s" % [glyphs.shown_prompts()])
	_fresh(glyphs, profile)
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(2.0, _view(["winch", "harpoon", "boost"], "world"))
	t.eq("the winch prompt goes before LET GO", glyphs.shown_prompts(), ["winch"])
	t.eq("the bar is told its glyph", glyphs.shown_glyphs(), ["key_z"])


@warning_ignore_start("return_value_discarded", "unsafe_property_access", "unsafe_method_access", "untyped_declaration", "unsafe_call_argument")
static func _retired_stops_writing(t, dir: String) -> void:
	var sub := dir.path_join("retired-io")
	DirAccess.make_dir_recursive_absolute(sub)
	var game := StubGame.new()
	game.events = GameEvents.new()
	var profile := CountingProfile.new(sub)
	var glyphs := KeyGlyphs.new()
	glyphs.setup(game, profile)

	# First 3 world latches coalesce harpoon + letgo into 1 save each; latches 4+ write 0 times and do not stick LET GO on.
	var latch_saves: Array[int] = []
	var letgo_shown: Array[bool] = []
	for i in 5:
		var before := profile.saves
		game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
		latch_saves.append(profile.saves - before)
		glyphs.step(DT, _view([], "world"))
		letgo_shown.append("letgo" in glyphs.shown_prompts())
		glyphs.step(DT, _view([]))
	t.eq("latched_world coalesces to 1 save for uses 1..3 and 0 for uses 4+", latch_saves, [1, 1, 1, 0, 0])
	t.eq("LET GO still shows only on latches 1..3 after capping", letgo_shown, [true, true, true, false, false])
	t.eq("capped harpoon and letgo stay at retirement threshold", [profile.uses("harpoon"), profile.uses("letgo")], [3, 3])
	glyphs.new_run()
	var before_restart := profile.saves
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(DT, _view([], "world"))
	t.eq("after new_run a retired world latch does not write or show LET GO", [profile.saves - before_restart, "letgo" in glyphs.shown_prompts()], [0, false])

	# Asymmetric counts: retired harpoon with fresh letgo still records letgo once and shows LET GO.
	_fresh(glyphs, profile)
	profile.saves = 0
	for i in 3:
		game.events.line_state_changed.emit("latched_body", null, Vector3.ZERO, "")
	var before_asym := profile.saves
	game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(DT, _view([], "world"))
	t.eq("retired harpoon + fresh letgo writes once and shows LET GO",
		[profile.saves - before_asym, profile.uses("harpoon"), profile.uses("letgo"), "letgo" in glyphs.shown_prompts()],
		[1, 3, 1, true])

	# Retired actions skip disk writes while keeping in-memory return resets intact.
	_fresh(glyphs, profile)
	profile.saves = 0
	for i in 3:
		glyphs.record_use("boost")
	t.eq("three boosts persist three times", profile.saves, 3)
	glyphs.step(KeyGlyphs.IDLE_RETURN, _view([]))
	glyphs.step(DT, _view(["boost"]))
	t.eq("idle return still brings boost back", glyphs.shown_verbs(), ["boost"])
	var before_retired_boost := profile.saves
	glyphs.record_use("boost")
	glyphs.step(DT, _view(["boost"]))
	t.eq("retired boost writes 0 times and still clears idle return", [profile.saves - before_retired_boost, profile.uses("boost"), glyphs.shown_verbs()], [0, 3, []])

	# Smash caps at 5; custom lesson IDs outside RETIRE_AFTER cap at 1 without crashing.
	_fresh(glyphs, profile)
	profile.saves = 0
	for i in 8:
		game.events.line_state_changed.emit("smash_committed", null, Vector3.ZERO, "")
	t.eq("smash writes 5 times then stops", [profile.saves, profile.uses("smash")], [5, 5])
	var before_custom := profile.saves
	glyphs.teach("turn_custom_move", "cl_boost")
	glyphs.record_use("turn_custom_move")
	glyphs.record_use("turn_custom_move")
	t.eq("custom lesson ID writes once and stops", [profile.saves - before_custom, profile.uses("turn_custom_move")], [1, 1])

	# Ultimate persists up to RETIRE_AFTER + 1 (4) so ULTIMATE_EXITS retires on use #4 and stops writing on use #5+.
	_fresh(glyphs, profile)
	profile.saves = 0
	game.player.set_piece = true
	var ult_saves: Array[int] = []
	var ult_exits: Array[bool] = []
	for i in 5:
		var before := profile.saves
		game.events.ultimate_started.emit("u", "p", Vector3.ZERO, Vector3.ONE, 1.0)
		ult_saves.append(profile.saves - before)
		glyphs.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		ult_exits.append("recall" in glyphs.shown_prompts())
	game.player.set_piece = false
	t.eq("ultimate writes 4 times then stops on use 5", ult_saves, [1, 1, 1, 1, 0])
	t.eq("ULTIMATE_EXITS shows on uses 1..3 and retires on uses 4+", ult_exits, [true, true, true, false, false])
	t.eq("ultimate count caps at 4", profile.uses("ultimate"), 4)

	# Fake profile stub without add_uses falls back cleanly to add_use.
	var stub_game := StubGame.new()
	stub_game.events = GameEvents.new()
	var stub := StubProfile.new()
	var stub_glyphs := KeyGlyphs.new()
	stub_glyphs.setup(stub_game, stub)
	var stub_letgo: Array[bool] = []
	for i in 4:
		stub_game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
		stub_glyphs.step(DT, _view([], "world"))
		stub_letgo.append("letgo" in stub_glyphs.shown_prompts())
		stub_glyphs.step(DT, _view([]))
	t.eq("stub profile without add_uses handles latched_world", [stub.uses("harpoon"), stub.uses("letgo"), stub_letgo], [3, 3, [true, true, true, false]])

	stub_glyphs.free()
	stub_game.events.free()
	glyphs.free()
	game.events.free()
	for file in DirAccess.get_files_at(sub):
		DirAccess.remove_absolute(sub.path_join(file))
	DirAccess.remove_absolute(sub)
@warning_ignore_restore("return_value_discarded", "unsafe_property_access", "unsafe_method_access", "untyped_declaration", "unsafe_call_argument")
