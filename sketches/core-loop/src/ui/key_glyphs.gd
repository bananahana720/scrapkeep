extends Control

const AbilityState := preload("res://src/core/ability_state.gd")
const CrowdPace := preload("res://src/core/crowd_pace.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Bindings := preload("res://src/core/bindings.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Icons := preload("res://src/ui/icons.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const KeyRoom := preload("res://src/ui/key_room.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Augments := preload("res://src/movement/augments.gd")
const PigRun := preload("res://src/world/pig_run.gd")
const BoostLock := preload("res://src/world/boost_lock.gd")
# Done once, the boost key is not said again at the next hump.
const BOOST_REST := 20.0

const PROMPT_VERBS := ["winch", "interact", "jump", "harpoon", "boost", "ultimate"]
const BALL_VERBS := ["boost", "interact", "jump", LUNCH, VENT]
# At the foot of the picture, in its middle: nothing lies over the fight.
const FOOT_VERBS := ["ultimate", "recall", "bail"]
# These have one place only, and wait while a find is to be read there. A way out never waits.
const LEAVES_FINDS := ["ultimate", SHOOT]
# The line's keys go above or below a find's words, as far as this from what they name. With no room there
# they stay on the words. Only danger takes the hook its key.
const LINE_KEYS := ["harpoon", "winch"]
const LINE_REACH := 96.0
const ULTIMATE_EXITS := {
	"windup": {"verb": "recall", "word": "CANCEL"},
	"flight": {"verb": "bail", "word": "HOLD TO END"},
}
const LETGO := "letgo"
# The second lunch: once a run, when health first runs low. One press eats it while this is shown.
const LUNCH := "lunch"
# The winch on a line to a thing pulls as long as its key is held. A tap has not learned that.
const WINCH_HELD_S := 0.5
const LETGO_WORD := "LET GO"
# The shell is at full heat and will go off. The brake cools it on the ground and the same key slams it empty in the air, but
# either takes up to three seconds. So this key stands from the first moment of the fuse, alone, with the flame that marks the
# loss if nothing is done. Down a steep slope the brake may still be too weak.
const VENT := "vent"
const VENT_WORD := "COOL THE BALL"
# The hook's key on a thing that only a held pull opens (Warden.held_pull). The ring round it is that pull: it fills while the
# key is down, runs empty when the hook came off too soon and closes when it is done. Before the hook is in there is the key
# alone. After two pulls it stays away, unless the fight still asks for one. While a pull would do nothing the ring is empty and
# grey and the key is dim, and the word asks to wait only where waiting helps.
const PULL := "pull"
const PULL_WORD := "HOLD"
const PULL_WAIT := "WAIT"
const PULL_DIM := 0.4
# A dark wheel cannot be aimed at, so there the mark comes with the look this near to its edge, in degrees, and goes beyond the
# second one.
const PULL_LOOK_IN := 7.0
const PULL_LOOK_OUT := 10.0
# Where the word would be, an arrow that turns round points to the side the ball has to swing to. It changes sides only once the
# way back lies this far over to the other one.
const TURN_SIZE := Vector2(46.0, 34.0)
const TURN_OVER := 0.25
const PULL_LEARNED := 2
const PULL_R := 39.0
const PULL_RING := 9.0
# The key in the ring is drawn this much larger than its measures below say.
const PULL_ZOOM := 1.3
const PULL_DASHES := 12
# About two pixels of the ring each.
const PULL_STEPS := 120.0
const PULL_KEY_H := 24.0
const PULL_DONE_S := 0.6
const PULL_LOST_S := 0.9
const PULL_EMPTIES_S := 0.4
# It stands at the thing while that is this far inside the picture, and beside the ball while not.
const PULL_ENTERS := 90.0
const PULL_LEAVES := 40.0
# The key and a picture say what a press does. Only a way out keeps its word: it is read once, in a hurry.
const WORDED := [LETGO, PULL, "recall", "bail", VENT]
const PICTURES := {LETGO: "arrow", "ultimate": "star", "recall": "star", "bail": "star", LUNCH: "plus", "boost": "ball", VENT: "fire"}
# The boost key stands at the foot of a hump that throws the ball, for one who rolls up to it.
const HUMP_FROM := 50.0
const HUMP_CONE := 0.5
# The trigger, on the first machine far enough away that rolling is the slower answer. Once.
const SHOOT := "fire"
const SHOOT_FROM := 25.0
const SHOOT_TO := 70.0
const SHOOT_CONE := 0.9
const LOOK_PERIOD := 0.25
const QUIET_LOOK_S := 0.033
# With a crowd about, and with a horde.
const CROWD_LOOK_S := 0.033
const HORDE_LOOK_S := 0.064
const READ_AS := {"interact": "mount", "go": "boost", "bite": "hook"}
const ULTIMATE_WORD := "ULTIMATE"
const MAX_PROMPTS := 1
const RETIRE_AFTER := {"harpoon": 3, "winch": 3, "smash": 5, "boost": 3, "interact": 3, "jump": 3, "letgo": 3, "ultimate": 3, "fire": 1}
const LINE_STAND := 1.5
const RELEASE_GAIN := 0.8
const FAIL_RETURN := 3.0
const IDLE_RETURN := 90.0
const URGENT_SCALE := 2.0
const KEY_H := 28.0
const TRACK_H := 4.0
const PLATE_PAD := 8.0
# A key goes round the ball where this picture shows it, so the camera has to be in its place first.
const AFTER_LENS := 120
const BALL_OFFSET := Vector2(52.0, -34.0)
# The visible cage extends past the collider, especially during a bank or a landing.
const CAGE_RADIUS := Tuning.RADIUS * 1.32
# Beside the ring on the thing, not on it.
const THING_OFFSET := Vector2(78.0, 0.0)
# The held pull's plate keeps clear of the white ring on the place it belongs to.
const PULL_OFFSET := Vector2(108.0, 0.0)
const STACK := 44.0
const WORD_SIZE := UiTokens.BODY
# How long a new move's key stands at a time, and how long it leaves the screen alone after that.
const LESSON_SHOWN := 6.0
const LESSON_REST := 25.0
const ATTACK_PAUSE := 0.6
# How long no other key has asked for the place before the big tool's comes up.
const ULT_WAIT := 1.0

var game
var profile
var shown: Array = []
var _forced := {}
var _ult_wait := 0.0
var _unused := {}
var _revived := {}
var _first := {}
var _free := {}
var _letgo_latch := 0
var _stood := 0.0
var _winch_held := false
var _winch_s := 0.0
var _release_cued := false
var _line := ""
var _points := {}
var _vault := Vector3.INF
var _placed: Array = []
var _labels: Array[Node2D] = []
var _left_of_anchor := {}
var _place := {}
var _covered := {}
var _lessons := {}
var _was_drawn := {}
var _boost_rest := 0.0
var _prey: Node3D
var _hump := Vector3.INF
var _face := Vector3.INF
var _pull := {}
var _pull_of: Node3D
var _pull_at := Vector3.INF
var _pull_ring := 0.0
var _pull_done := 0.0
var _pull_lost := 0.0
var _pull_seen := false
var _pull_near := false
var _pull_turn := 0.0
var _look_left := 0.0


func setup(game_ref, profile_ref) -> void:
	game = game_ref
	profile = profile_ref
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = AFTER_LENS
	for i in MAX_PROMPTS:
		var label := Node2D.new()
		label.draw.connect(_draw_hint.bind(label, i))
		add_child(label)
		_labels.append(label)
	new_run()
	game.events.run_started.connect(func(_class_id: String): new_run())
	game.events.line_state_changed.connect(_on_line_state)
	game.events.verb_failed.connect(func(verb: String, reason: String, _at: Vector3): returned(verb, reason))
	game.events.boosted.connect(func(_direction: Vector3): record_use("boost"))
	game.events.sprint_started.connect(func(_direction: Vector3): record_use("boost"))
	game.events.blink_used.connect(func(_from: Vector3, _to: Vector3): record_use("boost"))
	game.events.shot_fired.connect(func(_weapon: String, _from: Vector3, _to: Vector3): record_use(SHOOT))
	game.events.mounted.connect(func(_at: Vector3, _banked: float): record_use("interact"))
	game.events.dismounted.connect(func(velocity: Vector3):
		if velocity.length() > 0.1:
			record_use("jump"))
	if game.events.has_signal("ultimate_started"):
		game.events.ultimate_started.connect(func(_id: String, _path: String, _from: Vector3, _to: Vector3, _seconds: float):
			record_use("ultimate"))


func new_run() -> void:
	_ult_wait = 0.0
	_left_of_anchor.clear()
	_place.clear()
	_covered.clear()
	_lessons.clear()
	_escape = ""
	_escaped.clear()
	_placed.clear()
	_laid.clear()
	for label in _labels:
		label.hide()
	for verb in PROMPT_VERBS:
		_forced[verb] = 0.0
		_unused[verb] = 0.0
		_revived[verb] = false
		_first[verb] = not retired(verb)
		_free[verb] = 0.0
	_stood = 0.0
	_winch_held = false
	_winch_s = 0.0
	_release_cued = false
	_letgo_latch = 0
	_boost_rest = 0.0
	_prey = null
	_forget_pull(null)
	shown = []
	_was_drawn = {}


func _on_line_state(state: String, _target, _at: Vector3, _cause: String) -> void:
	match state:
		"latched_world":
			if not game.flow.in_play():
				return
			var pending: Array[String] = []
			@warning_ignore("unsafe_method_access")
			if profile.uses("harpoon") < _use_cap("harpoon"):
				pending.append("harpoon")
			@warning_ignore("unsafe_method_access")
			var track_letgo: bool = profile.uses(LETGO) < _use_cap(LETGO)
			if track_letgo:
				pending.append(LETGO)
			_record_profile_uses(pending)
			@warning_ignore("unsafe_method_access")
			_letgo_latch = profile.uses(LETGO) if track_letgo else 0
			_reset_use_state("harpoon")
		"latched_body":
			record_use("harpoon")
		"smash_committed":
			record_use("smash")


static func verb_of_use(use: String) -> String:
	return "winch" if use == "smash" else use


static func _use_cap(use: String) -> int:
	# ULTIMATE_EXITS checks uses("ultimate") <= RETIRE_AFTER["ultimate"], so one extra count retires it cleanly.
	return int(RETIRE_AFTER.get(use, 1)) + (1 if use == "ultimate" else 0)


func _record_profile_uses(actions: Array[String]) -> void:
	if actions.is_empty():
		return
	@warning_ignore("unsafe_method_access")
	if actions.size() > 1 and profile.has_method("add_uses"):
		@warning_ignore("unsafe_method_access")
		profile.add_uses(actions)
		return
	for action: String in actions:
		@warning_ignore("unsafe_method_access")
		profile.add_use(action)


func _reset_use_state(use: String) -> void:
	var verb := verb_of_use(use)
	_unused[verb] = 0.0
	_revived[verb] = false
	_first[verb] = false
	_free[verb] = 0.0
	if verb == "winch":
		_stood = 0.0
	if verb == "boost":
		_boost_rest = BOOST_REST
	if _lessons.has(use):
		_take_down(use)


func record_use(use: String) -> void:
	if not game.flow.in_play():
		return
	if use == SHOOT:
		if not retired(SHOOT):
			profile.add_use(SHOOT)
		return
	@warning_ignore("unsafe_method_access")
	if profile.uses(use) < _use_cap(use):
		profile.add_use(use)
	_reset_use_state(use)


# Shows the key of a new move beside the ball: the player's own key for `action`, with the picture
# `icon` (icons.gd). It stands LESSON_SHOWN at a time, behind every other key, waits while a boss's
# bar, a card or a voice line is up, and is gone for good after record_use(id). With `at` it stands on the
# thing the move works on, without a picture.
# Another action is the next step of the same move and gets the whole time again. "pressing": the moment is over in a
# second or two, so the key waits for no bar, no voice line and no other key.
func teach(id: String, action: String, icon := "", at := Vector3.INF, pressing := false) -> void:
	if profile.uses(id) > 0:
		return
	if not _lessons.has(id) or _lessons[id].action != action:
		_lessons[id] = {"action": action, "left": LESSON_SHOWN, "rest": 0.0}
	_lessons[id].merge({"icon": icon, "at": at, "held": false, "pressing": pressing}, true)


# Something else comes first: the key goes at once and keeps the time it has left until teach() is called again.
func hold(id: String) -> void:
	if _lessons.has(id):
		_lessons[id].held = true
	_take_down(id)


# The moment for the move is over. Returns how long ago its key had stood there for its whole time, INF when it had not.
func forget(id: String) -> float:
	hold(id)
	var rest: float = _lessons[id].rest if _lessons.has(id) else 0.0
	_lessons.erase(id)
	return LESSON_REST - rest if rest > 0.0 else INF


func _take_down(id: String) -> void:
	shown = shown.filter(func(prompt: Dictionary) -> bool: return prompt["verb"] != id)


func lesson_now(delta: float, view: Dictionary, alone: bool) -> String:
	for id: String in _lessons.keys():
		if profile.uses(id) > 0:
			_lessons.erase(id)
	for id: String in _lessons:
		_lessons[id].rest = maxf(0.0, _lessons[id].rest - delta)
	if view.get("learning_drive", false):
		return ""
	var waits: bool = not alone or view.get("hushed", false)
	for id: String in _lessons:
		var lesson: Dictionary = _lessons[id]
		if lesson.rest > 0.0 or lesson.held or (waits and not lesson.pressing):
			continue
		if not _covered.has(id):
			lesson.left -= delta
		if lesson.left <= 0.0:
			lesson.left = LESSON_SHOWN
			lesson.rest = LESSON_REST
			continue
		return id
	return ""


func returned(verb: String, reason := "") -> void:
	if verb in PROMPT_VERBS:
		_forced[verb] = FAIL_RETURN
	if verb == "winch" and reason != "unstaggered":
		_stood = 0.0


func use_key(verb: String, line: String) -> String:
	return "smash" if verb == "winch" and line == "body" else verb


func retired(verb: String, line := "") -> bool:
	var use := use_key(verb, line)
	return profile.uses(use) >= RETIRE_AFTER[use]


func icon_of(verb: String, line: String) -> String:
	if verb == "winch" and line == "world":
		return Icons.REEL
	return Bindings.icon(verb)


func word_for(verb: String, line: String, state := "") -> String:
	if verb == "harpoon" and profile.uses("harpoon") == 0:
		return EventKinds.LINE_ROWS["locked"]["word"]
	if verb == "winch" and line == "body" and profile.uses("smash") == 0:
		return EventKinds.LINE_ROWS["latched_body"]["word"]
	if verb == "ultimate" and profile.uses("ultimate") < RETIRE_AFTER["ultimate"]:
		return ULTIMATE_WORD
	return reading_word(verb, state)


static func reading_word(verb: String, state: String) -> String:
	var reading := Bindings.reading(verb, state)
	if reading == "":
		reading = Bindings.reading(verb, "any")
	return String(READ_AS.get(reading, reading)).to_upper()


static func ultimate_ready(player) -> bool:
	var abilities = player.get("abilities")
	return abilities != null and abilities.has_method("ultimate") and bool(abilities.ultimate()["works"])


static func view_of(player) -> Dictionary:
	var kit = player.kit
	var special = player.abilities.gauge(AbilityState.SPECIAL)
	var ready := {}
	for verb in PROMPT_VERBS:
		ready[verb] = player.verb_ready(verb) if not verb in FOOT_VERBS else false
	ready["interact"] = player.mount_ready()
	ready["ultimate"] = ultimate_ready(player)
	var jump_possible: bool = ready["jump"]
	ready["jump"] = ready["jump"] and kit.mounted
	return {
		"ready": ready,
		"jump_possible": jump_possible,
		"line": "" if not kit.hooked else ("body" if kit.on_body else "world"),
		"charging": (special != null and special.charging) or kit.slingshot.charging,
		"mounted": kit.mounted,
		"airborne": not player.state.grounded,
		"winching": kit.winching,
		"swing_gain": player.swing_gain() if kit.winching else 0.0,
		"points": {"harpoon": hook_mark(kit.aim), "winch": _ring_on(kit.anchor_body, kit.anchor) if kit.on_body else player.shown_position(), "boost": player.shown_position(),
			"interact": player.shown_position(), "jump": player.shown_position()},
	}


# Where the hook's own mark stands: on a machine its middle, not the spot the aim happens to touch.
static func hook_mark(aim: Dictionary) -> Vector3:
	return _ring_on(aim.get("body"), aim.get("socket", aim.get("point", Vector3.INF)))


static func _ring_on(body, else_at: Vector3) -> Vector3:
	# A piece of the park wears no ring, and its origin can lie at its foot, far below what the aim touches.
	if not is_instance_valid(body) or not body is Node3D or Augments.anchor_line(body):
		return else_at
	var thing: Node3D = body
	return else_at if thing.is_in_group(Augments.WORLD_ANCHOR_GROUP) else thing.get_global_transform_interpolated().origin


func _state_of(verb: String, view: Dictionary) -> String:
	if verb == "winch":
		return Bindings.ball_state(view["line"], false, false, false)
	return Bindings.ball_state("", view["charging"], view["mounted"], view["airborne"])


func _word_state(verb: String, view: Dictionary) -> String:
	return "mounted" if verb == "jump" and view["mounted"] else _state_of(verb, view)


func step(delta: float, view: Dictionary) -> void:
	for verb in PROMPT_VERBS:
		_unused[verb] += delta
		if _unused[verb] >= IDLE_RETURN:
			_revived[verb] = true
	_vault = vault_anchor()
	var ready: Dictionary = view["ready"].duplicate()
	for verb in PROMPT_VERBS:
		if not ready.has(verb):
			ready[verb] = false
	# In a Warden's fight no key asks for a mount.
	if view.get("fight", false):
		ready["interact"] = false
		if profile.uses("ultimate") == 0:
			ready["ultimate"] = false
	_boost_rest = maxf(0.0, _boost_rest - delta)
	# A cache that opens only for a boost: its key goes first and is never left out, there is no other way in.
	var lock: Vector3 = view.get("boost_lock", Vector3.INF)
	_hump = lock if lock.is_finite() else view.get("hump", Vector3.INF)
	_face = view.get("face", Vector3.INF)
	if not _hump.is_finite() or view["line"] != "" or (not lock.is_finite() and (
		(_boost_rest > 0.0 and _forced["boost"] <= 0.0) or view.get("learning_drive", false))):
		ready["boost"] = false
	# Under a boss's bar a first Shift reads as holding on against its wave, so it is not first met there.
	if view.get("hushed", false) and profile.uses("boost") == 0:
		ready["boost"] = false
	# Keep the first steer legible. A deliberate attempt, a mount or a live
	# line still gets its own prompt, and hidden hints keep their first turn.
	if view.get("learning_drive", false) and view["line"] == "" and not view["mounted"]:
		for verb in ["harpoon", "interact"]:
			if _forced[verb] <= 0.0:
				ready[verb] = false
	urgent = game.hud.stop_warning.urgent if game.hud.stop_warning != null else ""
	_escape_rest = 0.0 if urgent != "" else _escape_rest + delta
	if _escape_rest > ATTACK_PAUSE:
		_escape = ""
		_escaped.clear()
	if urgent != "" and view["ready"].get(urgent, false):
		ready[urgent] = true
		_revived[urgent] = true
	var vault_open: bool = _vault != Vector3.INF and view.get("jump_possible", true)
	var vault_only: bool = vault_open and not ready["jump"]
	if vault_open:
		ready["jump"] = true
	for verb in PROMPT_VERBS:
		if ready[verb] and not (verb == "jump" and vault_only):
			_forced[verb] = maxf(0.0, _forced[verb] - delta)
	var line: String = view["line"]
	var pulled := _winch_s
	_winch_s = _winch_s + delta if view["winching"] else 0.0
	if _winch_s >= WINCH_HELD_S and pulled < WINCH_HELD_S:
		record_use("winch")
	_winch_held = view["winching"]
	_release_cued = _winch_held and (_release_cued or float(view.get("swing_gain", 0.0)) >= RELEASE_GAIN)
	if line == "" or view["winching"]:
		_stood = 0.0
	else:
		_stood += delta
	_points = view["points"].duplicate()
	if _vault != Vector3.INF:
		_points["jump"] = _vault
	if _hump.is_finite():
		_points["boost"] = _hump
	if _face.is_finite():
		_points["interact"] = _face
	_line = line
	var teach_pull: bool = line == "world" and ready["winch"] and not _release_cued and (
		_winch_held or (profile.uses("winch") == 0 and _stood < LINE_STAND))
	var candidates: Array = []
	for verb in PROMPT_VERBS:
		if not ready[verb] or (verb == "winch" and line != "body" and _stood < LINE_STAND and not teach_pull):
			continue
		if _first[verb] or _forced[verb] > 0.0 or _revived[verb] or not retired(verb, line) or (verb == "jump" and vault_open) or (verb == "boost" and lock.is_finite()):
			var word := word_for(verb, line, _word_state(verb, view))
			assert(word != "", "the %s prompt has no word (a key and an icon alone read as nothing)" % verb)
			candidates.append({"verb": verb, "state": _state_of(verb, view), "word": word})
	if line == "world" and not teach_pull and _letgo_latch >= 1 and _letgo_latch <= RETIRE_AFTER[LETGO]:
		candidates.append({"verb": LETGO, "state": _state_of("winch", view), "word": LETGO_WORD})
	if view.has("prey") and not retired(SHOOT) and not view.get("learning_drive", false):
		_points[SHOOT] = view["prey"]
		candidates.append({"verb": SHOOT, "state": _state_of(SHOOT, view), "word": ""})
	var lunch_asks: bool = view.get("lunch", false)
	if lunch_asks:
		_points[LUNCH] = _points["boost"]
		candidates = [{"verb": LUNCH, "state": _state_of(LUNCH, view), "word": ""}]
	var pull: Dictionary = view.get("pull", {})
	if not pull.is_empty() and urgent == "" and (pull["on"] or not lunch_asks):
		_points[PULL] = pull["at"]
		candidates = [{"verb": PULL, "state": "", "word": pull["word"]}]
	var lesson := lesson_now(delta, view, candidates.is_empty())
	if lesson != "":
		_points[lesson] = _lessons[lesson].at if _lessons[lesson].at.is_finite() else _points["boost"]
		if _lessons[lesson].pressing and urgent == "":
			candidates.clear()
		candidates.append({"verb": lesson, "state": "", "word": ""})
	if lock.is_finite() and ready["boost"] and urgent == "":
		candidates = candidates.filter(func(prompt): return prompt["verb"] == "boost")
	if not view.get("too_hot", false):
		# The next fuse looks for the best place again.
		var _had_place := _place.erase(VENT)
	# Only a pull that is under way goes first: a Warden that merely offers one costs nothing, the shell does.
	if view.get("too_hot", false) and urgent == "" and not pull.get("on", false):
		_points[VENT] = _points["boost"]
		candidates = [{"verb": VENT, "state": "", "word": VENT_WORD}]
	if candidates.size() > 1:
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ra: int = Bindings.STATES.find(a["state"])
			var rb: int = Bindings.STATES.find(b["state"])
			if ra != rb:
				return ra < rb
			return _order(a["verb"]) < _order(b["verb"]))
	# The aim sweeps over things the hook can take. The big tool's key waits until it has settled, or the two take turns.
	var others := candidates.any(func(prompt): return prompt["verb"] != "ultimate")
	_ult_wait = ULT_WAIT if others else maxf(0.0, _ult_wait - delta)
	if _ult_wait > 0.0:
		candidates = candidates.filter(func(prompt): return prompt["verb"] != "ultimate")
	shown = candidates.slice(0, MAX_PROMPTS)
	for prompt in shown:
		var verb: String = prompt["verb"]
		if verb in PROMPT_VERBS and not _covered.has(verb) and not (verb == "jump" and vault_only) and (_first[verb] or _revived[verb]):
			_free[verb] += delta
			if _free[verb] >= FAIL_RETURN:
				_first[verb] = false
				_revived[verb] = false
				_free[verb] = 0.0
				_unused[verb] = 0.0
	var drawn_now := {}
	for prompt in shown:
		var verb: String = prompt["verb"]
		if _seen(prompt):
			drawn_now[verb] = true
			if not _was_drawn.has(verb):
				game.events.prompt_shown.emit(verb)
	_was_drawn = drawn_now


static func fight_live(flow) -> bool:
	return (flow.engaged() and flow.sealed) or flow.state_name() == "boss"


func vault_anchor() -> Vector3:
	if not is_inside_tree():
		return Vector3.INF
	var enemies: Array = game.combat.spatial_hash.query_radius(game.player.shown_position(), 22.0) \
		if game != null and game.get("combat") != null and game.combat.spatial_hash.size() > game.combat.HORDE_NEAR_CAP \
		else get_tree().get_nodes_in_group("enemy")
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.get("kind") == "deflector" and enemy.has_method("vault_anchor"):
			var at: Vector3 = enemy.vault_anchor()
			if at != Vector3.INF:
				return at
	return Vector3.INF


# A key on the thing it works on needs no picture either: the thing says the rest.
func on_thing(verb: String) -> bool:
	if _lessons.has(verb):
		return _lessons[verb].at.is_finite()
	match verb:
		"harpoon", SHOOT: return true
		PULL: return _pull_seen
		"winch": return _line == "body"
		"jump": return _vault != Vector3.INF
		"boost": return _hump.is_finite()
		"interact": return _face.is_finite()
	return false


func _far_machine(delta: float) -> Vector3:
	if retired(SHOOT):
		return Vector3.INF
	var cam: Camera3D = game.camera.cam
	var ball: Vector3 = game.player.shown_position()
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = LOOK_PERIOD
		_prey = null
		var nearest := SHOOT_TO
		for enemy in get_tree().get_nodes_in_group("enemy"):
			var far: float = enemy.global_position.distance_to(ball) if enemy is Node3D else INF
			if far >= SHOOT_FROM and far < nearest and cam.global_position.direction_to(enemy.global_position).dot(-cam.global_basis.z) > SHOOT_CONE:
				nearest = far
				_prey = enemy
	# Between two looks the machine can have left the world.
	return _prey.global_position if is_instance_valid(_prey) and _prey.is_inside_tree() else Vector3.INF


# The hook's key stays on a target the aim has just slipped off, as long as a press there still takes it.
func _hold_hook(view: Dictionary) -> void:
	if view["ready"]["harpoon"] or not _was_drawn.has("harpoon") or not game.player is PlayerBall:
		return
	var ball: PlayerBall = game.player
	var aim := ball.hook_slipped()
	if not aim.is_empty():
		view["ready"]["harpoon"] = true
		view["points"]["harpoon"] = hook_mark(aim)


# With an empty or jammed tool in hand a press does nothing, and no key asks for one.
func _trigger_works() -> bool:
	if not game.player is PlayerBall:
		return true
	var ball: PlayerBall = game.player
	var tools: AbilityState = ball.abilities
	return tools.ready(tools.selected)


func _forget_pull(of: Node3D) -> void:
	_pull_of = of
	_pull = {}
	_pull_at = Vector3.INF
	_pull_ring = 0.0
	_pull_done = 0.0
	_pull_lost = 0.0
	_pull_seen = false
	_pull_near = false
	_pull_turn = 0.0


# The held pull the Warden asks for now, as step() takes it. Empty: no mark.
func _read_pull(delta: float) -> Dictionary:
	var warden = game.flow.warden if game.flow.engaged() else null
	if not is_instance_valid(warden) or not warden.has_method("held_pull"):
		_forget_pull(null)
		return {}
	if warden != _pull_of:
		_forget_pull(warden)
	var before := _pull
	_pull = warden.held_pull()
	if _pull.is_empty():
		return {}
	_pull_done = maxf(0.0, _pull_done - delta)
	_pull_lost = maxf(0.0, _pull_lost - delta)
	if _pull["times"] > before.get("times", _pull["times"]):
		_pull_done = PULL_DONE_S
	elif before.get("on", false) and not _pull["on"]:
		_pull_lost = PULL_LOST_S
	if _pull["on"]:
		_pull_lost = 0.0
	var works: bool = _pull["on"] and not _pull["dark"]
	_pull_ring = 1.0 if _pull_done > 0.0 else (_pull["share"] if works else move_toward(_pull_ring, 0.0, delta / PULL_EMPTIES_S))
	if _pull["there"]:
		_pull_at = _ring_on(warden, warden.global_position)
	var cam: Camera3D = game.camera.cam
	var room := cam.get_viewport().get_visible_rect().grow(-(PULL_LEAVES if _pull_seen else PULL_ENTERS))
	_pull_seen = _pull_at.is_finite() and not cam.is_position_behind(_pull_at) and room.has_point(cam.unproject_position(_pull_at))
	# Before the hook is in, the key stands there only while a press would take that place, or while it is dark and looked at.
	_pull_near = _pull["there"] and (is_same(game.player.hook_marks(), warden) or (_pull["dark"] and _looked_at(warden)))
	var over: float = _pull["turn"].dot(cam.global_basis.x)
	if _pull["turn"] == Vector3.ZERO:
		_pull_turn = 0.0
	elif _pull_turn == 0.0 or over * _pull_turn < -TURN_OVER:
		_pull_turn = 1.0 if over >= 0.0 else -1.0
	if _pull_done <= 0.0 and _pull_turn == 0.0 and ((_pull["times"] >= PULL_LEARNED and not _pull["asks"]) or not (_pull["on"] or _pull_lost > 0.0 or (_pull_near and _pull_seen))):
		return {}
	var word := ""
	if _pull_done <= 0.0 and (_pull["asks"] or _pull["times"] == 0):
		word = LETGO_WORD if _pull["let_go"] else PULL_WORD
		if _pull["dark"]:
			word = PULL_WAIT if _pull["comes_back"] else ""
	return {"on": _pull["on"], "at": _pull_at, "word": word}


func _looked_at(warden: Node3D) -> bool:
	var kit = game.player.kit
	var to: Vector3 = warden.global_position - kit.look_from
	var beside: float = kit.look.angle_to(to) - atan(warden.radius / maxf(to.length(), 0.1))
	return beside < deg_to_rad(PULL_LOOK_OUT if _pull_near else PULL_LOOK_IN)


func _hump_ahead() -> Vector3:
	var ball: Vector3 = game.player.shown_position()
	var way: Vector3 = game.player.planar_velocity()
	for run in get_tree().get_nodes_in_group(PigRun.HUMP_GROUP):
		var at: Vector3 = run.sign_place()
		if at.distance_to(ball) <= HUMP_FROM and run.before_hump(ball) and (way.length() < 1.0 or way.normalized().dot(ball.direction_to(at)) > HUMP_CONE):
			return at
	return Vector3.INF


func _lock_ahead() -> Vector3:
	for lock in get_tree().get_nodes_in_group(BoostLock.GROUP):
		if lock.asks(game.player.shown_position(), game.player.planar_velocity()):
			return lock.sign_place()
	return Vector3.INF


# The mark of a held pull as it stands on the screen: how full its ring is, and whether it is grey, closed, asks for the
# release or says that a pull does nothing now. "turn": 1 or -1 while its arrow points right or left. Empty: there is none.
func pull_mark() -> Dictionary:
	if not visible or not shown.any(func(prompt): return prompt["verb"] == PULL and _seen(prompt)):
		return {}
	return _pull_face()


func _pull_face() -> Dictionary:
	return {"ring": _pull_ring, "done": _pull_done > 0.0, "lost": _pull_done <= 0.0 and not _pull.get("on", false),
			"let_go": _pull_done <= 0.0 and _pull.get("let_go", false), "dark": _pull_done <= 0.0 and _pull.get("dark", false),
			"turn": _pull_turn if _pull_done <= 0.0 else 0.0}


func prompt_point(verb: String) -> Vector3:
	return _points.get("winch" if verb == LETGO else verb, Vector3.INF)


static func _order(verb: String) -> int:
	var at := PROMPT_VERBS.find(verb)
	return at if at >= 0 else PROMPT_VERBS.size()


func _glyph(verb: String) -> String:
	return Glyphs.of_step(_lessons[verb].action) if _lessons.has(verb) else glyph_of(verb)


static func glyph_of(verb: String) -> String:
	match verb:
		LETGO, PULL: return Glyphs.of("harpoon")
		"recall": return Glyphs.of("ultimate")
		"bail": return Glyphs.of("jump")
		LUNCH: return Glyphs.consumable()
		VENT: return Glyphs.of("haul")
	return Glyphs.of(verb)


func _drawn(prompt: Dictionary) -> bool:
	if prompt["verb"] in FOOT_VERBS:
		return true
	# One key at a time: a sign on a thing goes first, unless a hit is closing.
	var hud = game.get("hud")
	if not calls_first() and hud != null and hud.has_method("key_sign_up") and hud.key_sign_up():
		return false
	if prompt["verb"] == PULL and not _pull_seen:
		return true
	var world := prompt_point(prompt["verb"])
	if world == Vector3.INF:
		return false
	var camera = game.get("camera")
	if camera == null:
		return true
	var cam: Camera3D = camera.cam
	return not cam.is_position_behind(world) and cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(world))


# With a machine in every place it could take, a key is not there.
func _seen(prompt: Dictionary) -> bool:
	return _drawn(prompt) and not _covered.has(prompt["verb"])


# A closing hit, or the way out of an ultimate: this key goes before every other.
func calls_first() -> bool:
	return shown.any(func(prompt): return prompt["verb"] == urgent or prompt["verb"] in FOOT_VERBS)


# The shell is about to go off: the player has only the fuse's time, and reads one key.
func cooling() -> bool:
	return visible and shown.any(func(prompt: Dictionary) -> bool: return prompt["verb"] == VENT)


func shown_glyphs() -> Array[String]:
	var out: Array[String] = []
	if not visible:
		return out
	for prompt in shown:
		if _seen(prompt):
			out.append(_glyph(prompt["verb"]))
	return out


func shown_prompts() -> Array[String]:
	var out: Array[String] = []
	for prompt in shown:
		out.append(prompt["verb"])
	return out


func shown_verbs() -> Array[String]:
	var out: Array[String] = []
	for prompt in shown:
		if prompt["verb"] in PROMPT_VERBS:
			out.append(prompt["verb"])
	return out


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if not visible:
		return out
	for prompt in shown:
		if not _seen(prompt):
			continue
		out.append_array(Keycap.words(_glyph(prompt["verb"])))
		if prompt["word"] != "" and prompt["verb"] in WORDED:
			out.append(prompt["word"])
	return out


func word_colors() -> Array[Color]:
	if not visible or drawn_words().is_empty():
		return []
	return [Palette.LEDGER_CREAM]


func word_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not visible or shown.is_empty():
		return out
	var placed := _placed if not _placed.is_empty() or _as_laid() else _placements()
	for item in placed:
		out.append(item["rect"])
	return out


# Where the key stood when it was last drawn.
func last_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for item in _placed if visible else []:
		out.append(item["rect"])
	return out


static func _bounds(item: Dictionary) -> Rect2:
	var at: Vector2 = item["at"]
	if item["verb"] == PULL:
		var round_it := Rect2(at, Vector2.ZERO).grow(PULL_R + PULL_RING * 0.5)
		if item["word"] != "":
			round_it.size.x += 5.0 + UiDraw.width(item["word"], WORD_SIZE)
		elif item["face"]["turn"] != 0.0:
			round_it.size.x += 7.0 + TURN_SIZE.x
		return round_it
	var size := Keycap.size_of(item["glyph"], KEY_H)
	var left := at - size * 0.5
	if PICTURES.has(item["verb"]) or item["icon"] != "":
		size.x += 5.0 + KEY_H * 0.9
	if item["word"] != "":
		size.x += 5.0 + UiDraw.width(item["word"], WORD_SIZE)
	if item.get("hold", false):
		size.y += TRACK_H + 5.0
	return Rect2(left, size)


# The same as it is drawn: the key against a closing hit is twice the size.
func _room(item: Dictionary) -> Rect2:
	var box := _bounds(item)
	if item["verb"] != urgent:
		return box
	return Rect2(item["at"] + (box.position - item["at"]) * URGENT_SCALE, box.size * URGENT_SCALE)


# These stand on a machine on purpose.
func _on_machine(verb: String) -> bool:
	return on_thing(verb) and verb not in ["boost", "interact"]


# The free side of the ball, else under it. False: a machine in every place, and nothing that has to be
# seen now.
func _off_machines(item: Dictionary, cam: Camera3D, ball: Vector3, area: Rect2, sight: Rect2, left_side: bool, left: float, right: float, taken: Array[Rect2]) -> bool:
	var verb: String = item.verb
	var waited := _covered.erase(verb)
	if _on_machine(verb) or verb in FOOT_VERBS:
		if verb in LINE_KEYS:
			item.rect = _beside_finds(verb, item.rect, area, sight)
		if verb in LEAVES_FINDS and KeyRoom.blocked(item.rect.grow(KeyRoom.ROOM if waited else 0.0), _find_words()):
			_covered[verb] = true
			return false
		if verb not in [PULL, urgent] and _under_red(item.rect, waited):
			_covered[verb] = true
			return false
		return true
	var rect: Rect2 = item.rect
	var places: Array[Rect2] = [rect]
	var names := ["left" if left_side else "right"]
	var across := right if left_side else left
	if across >= area.position.x and across + rect.size.x <= area.end.x:
		places.append(Rect2(Vector2(across, rect.position.y), rect.size))
		names.append("right" if left_side else "left")
	var under := Rect2(Vector2(sight.get_center().x - rect.size.x * 0.5, sight.end.y), rect.size)
	if area.encloses(under):
		places.append(under)
		names.append("under")
	if verb == urgent:
		if names.back() != "under":
			places.append(under)
			names.append("under")
		var never := _never(cam, ball)
		_escape = _escape_place(places, names, taken, never, area.end.y)
		item.rect = _off_spikes(places, names, taken, never, area)
		return true
	var kept := names.find(_place.get(verb, ""))
	var spot := _hot_place(places, kept, taken, cam, ball) if verb == VENT else KeyRoom.pick(places, kept, taken)
	if spot < 0:
		_place.erase(verb)
		_covered[verb] = true
		return false
	_place[verb] = names[spot]
	item.rect = places[spot]
	return true


# The shell goes off in a crowd as well, and the player has only the fuse's time to read this one. So it stands still: a machine
# that passes behind it does not move it, and it would rather lie across one than be missing. Only the ball, a mark, a word, a
# gauge or the machine about to strike sends it away, to a free place or the one that covers least.
func _hot_place(places: Array[Rect2], kept: int, taken: Array[Rect2], cam: Camera3D, ball: Vector3) -> int:
	var never := _never(cam, ball)
	@warning_ignore("unsafe_method_access")
	never.append_array(game.hud.first_steps.last_rects())
	never.append_array(_find_words())
	never.append_array(_tools())
	if kept >= 0 and not KeyRoom.blocked(places[kept], never):
		return kept
	var spot := KeyRoom.pick(places, -1, taken + never)
	if spot < 0:
		spot = KeyRoom.least(places, taken, never)
	return -1 if KeyRoom.blocked(places[spot], never) else spot


func _beside_finds(verb: String, rect: Rect2, area: Rect2, sight: Rect2) -> Rect2:
	var words := _find_words() + _reds()
	var places: Array[Rect2] = [rect]
	var names := ["own"]
	for way: String in ["below", "above"]:
		var place := KeyRoom.past(rect, words, way == "below")
		if area.encloses(place) and not place.intersects(sight) and absf(place.position.y - rect.position.y) <= LINE_REACH:
			places.append(place)
			names.append(way)
	var spot := maxi(KeyRoom.pick(places, names.find(_place.get(verb, "")), words), 0)
	_place[verb] = names[spot]
	return places[spot]


# The escape key keeps its place through an attack. Only the ball, the red mark or the machine about to
# strike send it away, and each machine once: after that the key goes lower on the side where it is.
func _escape_place(places: Array[Rect2], names: Array, taken: Array[Rect2], never: Array[Rect2], floor_y: float) -> String:
	if _escape == "":
		var spot := KeyRoom.pick(places, -1, taken)
		return names[spot if spot >= 0 else KeyRoom.least(places, taken, never)]
	var kept := names.find(_escape)
	var striker := LandingBook.next_striker()
	var whose := striker.get_instance_id() if striker != null else 0
	if kept >= 0 and (_escaped.has(whose) or not KeyRoom.blocked(places[kept], never)):
		return _escape
	_escaped[whose] = true
	if not KeyRoom.blocked(KeyRoom.lowered(places.back(), never, floor_y), never):
		return "under"
	return names[KeyRoom.least(places, taken, never)]


# The place the escape key has, off the red spikes: they show a machine the player has not seen. It takes another place only
# when a spike lies on the one it has, and keeps that. With none free it goes past the spike, on one side for as long as it has to.
func _off_spikes(places: Array[Rect2], names: Array, taken: Array[Rect2], never: Array[Rect2], area: Rect2) -> Rect2:
	var spikes := _spikes()
	var low: Array[Rect2] = []
	for place in places:
		low.append(KeyRoom.lowered(place, never, area.end.y))
	var own := low[names.find(_escape)]
	if not KeyRoom.blocked(own, spikes):
		_past_spike = 0.0
		return own
	var all := never + spikes
	var spot := KeyRoom.least(low, taken, all)
	if not KeyRoom.blocked(low[spot], all):
		_escape = names[spot]
		_past_spike = 0.0
		return low[spot]
	var sides: Array[float] = [_past_spike, -_past_spike]
	if _past_spike == 0.0:
		var right_px := _past(own, own.position.x, all, 1.0) - own.position.x
		var left_px := own.position.x - _past(own, own.position.x, all, -1.0)
		var first := 1.0 if right_px <= left_px else -1.0
		sides = [first, -first]
	for side in sides:
		var aside := Rect2(Vector2(_past(own, own.position.x, all, side), own.position.y), own.size)
		if area.encloses(aside):
			_past_spike = side
			return aside
	return own


# With the air the plate of the big key takes round it.
func _spikes() -> Array[Rect2]:
	var out: Array[Rect2] = []
	@warning_ignore("unsafe_method_access")
	var rooms: Array[Rect2] = game.hud.stop_ring.rooms()
	for room in rooms:
		out.append(room.grow((PLATE_PAD + InstrumentKit.TAG_ROOM) * URGENT_SCALE))
	return out


func _under_red(rect: Rect2, waited: bool) -> bool:
	return KeyRoom.blocked(rect.grow(KeyRoom.ROOM if waited else 0.0), _reds())


# Nothing red is ever under a key: not the marks, and not the spikes for the machines the player has not seen.
func _reds() -> Array[Rect2]:
	@warning_ignore("unsafe_method_access")
	var rooms: Array[Rect2] = game.hud.stop_ring.rooms()
	return _red_marks() + rooms


func _machines(cam: Camera3D, ball: Vector3) -> Array[Rect2]:
	if not is_inside_tree():
		return []
	var out := KeyRoom.machines(cam, ball, get_tree().get_nodes_in_group("enemy"))
	out.append_array(game.hud.first_steps.last_rects())
	out.append_array(_red_marks())
	out.append_array(_spikes())
	out.append_array(_find_words())
	out.append_array(_tools())
	return out


# The player chooses by a find's own words: no key lies on them.
func _find_words() -> Array[Rect2]:
	var none: Array[Rect2] = []
	return game.build.gates.keep_clear_rects() if is_inside_tree() else none


func _red_marks() -> Array[Rect2]:
	var out: Array[Rect2] = [game.hud.danger_mark.rect(), game.hud.hurt_mark.rect()]
	return out.filter(func(rect: Rect2): return rect.has_area())


# The instruments a mark gives way to.
func _tools() -> Array[Rect2]:
	var out: Array[Rect2] = game.hud.gauge_rects()
	if game.hud.boss_bar_up():
		out.append(game.hud.boss_plate.get_global_rect())
	return out


# What even the key against a closing hit never lies across.
func _never(cam: Camera3D, ball: Vector3) -> Array[Rect2]:
	var out := _red_marks()
	var centre := cam.unproject_position(ball)
	out.append(Rect2(centre, Vector2.ZERO).grow(centre.distance_to(cam.unproject_position(ball + cam.global_basis.x * CAGE_RADIUS))))
	var striker := LandingBook.next_striker()
	if striker != null:
		out.append(KeyRoom.box_of(cam, striker))
	return out


func _clear_sight(cam: Camera3D, ball: Vector3, placed: Array) -> void:
	var area := cam.get_viewport().get_visible_rect().grow(-UiTokens.GAP_M)
	var clear: Array[Rect2] = [Rect2(area.get_center(), Vector2.ZERO).grow(AimReticle.meter_radius() + AimReticle.METER_WIDTH + UiTokens.GAP_L)]
	if not cam.is_position_behind(ball):
		var centre := cam.unproject_position(ball)
		var rim := cam.unproject_position(ball + cam.global_basis.x * CAGE_RADIUS)
		clear.append(Rect2(centre, Vector2.ZERO).grow(centre.distance_to(rim) + UiTokens.GAP_L))
	var sight: Rect2 = clear[0].merge(clear[-1])
	var previous := Rect2()
	var taken := _machines(cam, ball)
	for item in placed:
		var wanted := _room(item)
		var rect := wanted
		if previous.has_area() and rect.grow(UiTokens.GAP_S).intersects(previous):
			rect.position.y = previous.position.y + (-STACK if rect.position.y < previous.position.y else STACK)
		rect.position.y = clampf(rect.position.y, area.position.y, area.end.y - rect.size.y)
		var verb: String = item.verb
		var left_side: bool = _left_of_anchor.get(verb, false)
		var right := rect.position.x
		var left: float = item.anchor_x - (wanted.end.x - item.anchor_x)
		var beside := _on_machine(verb)
		var nearer := 0.0
		if beside:
			# It belongs to its mark, so it goes round the ball and the aim one by one, on the shorter way.
			var kept := clear.duplicate()
			if verb == PULL:
				kept.append_array(_red_marks())
				kept.append_array(_tools())
				for i in kept.size():
					kept[i] = kept[i].grow(PLATE_PAD + InstrumentKit.TAG_ROOM)
			var free_right := _past(rect, right, kept, 1.0)
			var free_left := _past(rect, left, kept, -1.0)
			nearer = (free_right - right) - (left - free_left)
			right = free_right
			left = free_left
		elif rect.position.y < sight.end.y and rect.end.y > sight.position.y:
			if rect.intersects(sight):
				right = sight.end.x
			if left + rect.size.x > sight.position.x and left < sight.end.x:
				left = sight.position.x - rect.size.x
		if right + rect.size.x > area.end.x and left >= area.position.x:
			left_side = true
		elif left < area.position.x or (nearer < -STACK if beside else right + rect.size.x <= area.end.x - STACK):
			left_side = false
		elif beside and nearer > STACK:
			left_side = true
		_left_of_anchor[verb] = left_side
		rect.position.x = clampf(left if left_side else right, area.position.x, area.end.x - rect.size.x)
		if verb in FOOT_VERBS:
			rect.position.x = item.anchor_x - rect.size.x * 0.5
		if (beside or verb in FOOT_VERBS) and verb != PULL:
			rect.position.y = maxf(KeyRoom.above(rect, _tools()).position.y, area.position.y)
		if previous.has_area() and rect.grow(UiTokens.GAP_XS).intersects(previous):
			var below := previous.position.y + STACK
			rect.position.y = below if below + rect.size.y <= area.end.y else previous.position.y - STACK
		item["rect"] = rect
		item["off"] = not _off_machines(item, cam, ball, area, sight, left_side, left, right, taken)
		item.at += item.rect.position - wanted.position
		previous = item.rect


# How far to the side a key goes until it lies on none of these.
static func _past(rect: Rect2, x: float, boxes: Array[Rect2], way: float) -> float:
	for i in boxes.size():
		for box in boxes:
			if Rect2(Vector2(x, rect.position.y), rect.size).intersects(box):
				x = box.end.x if way > 0.0 else box.position.x - rect.size.x
	return x


# The verb a closing hit makes urgent: its key is drawn double size.
var urgent := ""
# Where that key stands, the machines that have sent it away, and how long no hit has been closing.
var _escape := ""
var _escaped := {}
# On which side of a red spike it stands while there is no other place for it, 1 or -1.
var _past_spike := 0.0
var _escape_rest := 0.0
var _phys_accum := 0.0


func _physics_process(delta: float) -> void:
	if game == null:
		return
	if not visible or not game.flow.in_play():
		shown = []
		_was_drawn.clear()
		_covered.clear()
		_phys_accum = 0.0
		return
	if game.player.in_set_piece():
		shown.clear()
		_was_drawn.clear()
		var phase: String = game.combat.ultimate.phase()
		if phase in ULTIMATE_EXITS and profile.uses("ultimate") <= RETIRE_AFTER["ultimate"]:
			shown.append(ULTIMATE_EXITS[phase])
		return
	var about: int = game.combat.spatial_hash.size() if game.get("combat") != null else 0
	if about > CrowdPace.FROM:
		_phys_accum += delta
		if _phys_accum < (HORDE_LOOK_S if about > CrowdPace.HORDE_FROM else CROWD_LOOK_S):
			return
		delta = _phys_accum
		_phys_accum = 0.0
	elif shown.is_empty() and _pull.is_empty():
		# With no key on the screen it is enough to look every QUIET_LOOK_S.
		_phys_accum += delta
		if _phys_accum < QUIET_LOOK_S:
			return
		delta = _phys_accum
		_phys_accum = 0.0
	else:
		delta += _phys_accum
		_phys_accum = 0.0
	var view := view_of(game.player)
	_hold_hook(view)
	view["fight"] = fight_live(game.flow)
	var busy = game.ctx.get("screen_busy")
	view["hushed"] = game.hud.boss_bar_up() or busy != null and busy.showing() != ""
	var prey := _far_machine(delta)
	if prey.is_finite() and _trigger_works():
		view["prey"] = prey
	view["hump"] = _hump_ahead()
	view["boost_lock"] = _lock_ahead()
	view["pull"] = _read_pull(delta)
	if view["ready"]["interact"]:
		view["face"] = game.player.mount_spot()
	var lunch = game.ctx.get("lunch")
	if lunch != null:
		view["lunch"] = lunch.asks()
	@warning_ignore("unsafe_method_access")
	view["too_hot"] = game.player.wants_vent()
	view["learning_drive"] = "roll" in game.hud.first_steps.shown_ids()
	step(delta, view)


func _placements() -> Array:
	var out := []
	if game == null or not game.flow.in_play():
		return out
	var cam: Camera3D = game.camera.cam
	var stacked := 0
	var ball: Vector3 = game.player.shown_position()
	for prompt in shown:
		if not _drawn(prompt):
			continue
		if prompt["verb"] in FOOT_VERBS:
			var gap := (cam.get_viewport().get_visible_rect().size * Vector2(0.5, 1.0)).round()
			out.append({"verb": prompt["verb"], "at": gap, "anchor_x": gap.x, "word": prompt["word"] if prompt["verb"] in WORDED else "", "glyph": _glyph(prompt["verb"]), "hold": holds(prompt["verb"]), "icon": ""})
			continue
		var verb: String = prompt.verb
		var by_ball := (_lessons.has(verb) and not on_thing(verb)) or (verb in BALL_VERBS and not on_thing(verb)) \
			or (_line == "world" and verb in ["winch", LETGO]) or (verb == PULL and not _pull_seen)
		var at := cam.unproject_position(ball if by_ball else prompt_point(verb)).round()
		var anchor_x := at.x
		if by_ball:
			at += BALL_OFFSET + Vector2(0.0, STACK * stacked)
			stacked += 1
		else:
			at += PULL_OFFSET if verb == PULL else THING_OFFSET
		var alone := on_thing(verb)
		out.append({"verb": verb, "at": at, "anchor_x": anchor_x, "word": prompt["word"] if verb in WORDED else "",
			"glyph": _glyph(verb), "hold": holds(verb), "face": _drawn_face() if verb == PULL else {}, "icon": "" if alone or PICTURES.has(verb) else (_lessons[verb].icon if _lessons.has(verb) else icon_of(verb, _line))})
	if not out.is_empty():
		_clear_sight(cam, ball, out)
	return out.filter(func(item: Dictionary): return not item.get("off", false))


var _kg_last_pframe := -1
var _kg_skip_streak := 0
# What the last layout was made for, the keys it left out as well.
var _laid: Array[String] = []


func _as_laid() -> bool:
	if _laid.is_empty() or shown.size() != _laid.size():
		return false
	for i in shown.size():
		if shown[i]["verb"] != _laid[i]:
			return false
	return true


func _process(_delta: float) -> void:
	if shown.is_empty() and _placed.is_empty():
		return
	var pf := Engine.get_physics_frames()
	var phys_ticks := pf - _kg_last_pframe
	var ran_phys := phys_ticks != 0
	_kg_last_pframe = pf
	var horde_on: bool = game != null and game.get("combat") != null and game.combat.spatial_hash.size() > 24
	var skip_cap := 2 if phys_ticks >= 2 else 1
	if horde_on and ran_phys and _kg_skip_streak < skip_cap and _as_laid():
		_kg_skip_streak += 1
		return
	_kg_skip_streak = 0
	var previous := _placed
	_placed = _placements()
	_laid.assign(shown.map(func(prompt: Dictionary) -> String: return prompt["verb"]))
	for i in _labels.size():
		var label := _labels[i]
		label.visible = i < _placed.size()
		if not label.visible:
			continue
		var item: Dictionary = _placed[i]
		label.position = item.at
		label.scale = Vector2.ONE * (URGENT_SCALE if item.verb == urgent else 1.0)
		if i >= previous.size() or item.glyph != previous[i].glyph or item.word != previous[i].word \
				or item.icon != previous[i].icon or item.verb != previous[i].verb \
				or (item.face != previous[i].face if item.verb == PULL else item.get("hold", false)):
			label.queue_redraw()


# What the mark's drawing shows. The ring grows in steps too small to see, so that it is drawn again only when it changes.
func _drawn_face() -> Dictionary:
	var face := _pull_face()
	face["ring"] = ceilf(_pull_ring * PULL_STEPS) / PULL_STEPS
	return face


# The track under a key says: hold it.
func holds(verb: String) -> bool:
	return verb in [PULL, "bail", "sail"] or (verb == "winch" and _line == "world")


func _held_share(verb: String) -> float:
	if verb == "bail":
		@warning_ignore("unsafe_method_access")
		return game.combat.ultimate.end_share()
	if verb == "sail":
		@warning_ignore("unsafe_method_access")
		return game.hud.first_steps.sail_share()
	return minf(_winch_s / WINCH_HELD_S, 1.0)


func _draw_key(canvas: Node2D, at: Vector2, glyph: String) -> Rect2:
	var cream := Palette.LEDGER_CREAM
	return Keycap.draw(canvas, at, glyph, cream if Keycap.is_mouse(glyph) else UiTokens.INK, KEY_H, cream, cream.darkened(0.35))


func _draw_hint(canvas: Node2D, index: int) -> void:
	if index >= _placed.size():
		return
	var placed: Dictionary = _placed[index]
	if placed.verb == PULL:
		_draw_pull(canvas, placed)
		return
	# One plate: the key in cream enamel. Beside the ball also the picture of what it does.
	var cream := Palette.LEDGER_CREAM
	var bounds := _bounds(placed)
	bounds.position -= placed.at
	InstrumentKit.tag(canvas, bounds.grow_individual(PLATE_PAD + InstrumentKit.TAG_ROOM, PLATE_PAD, PLATE_PAD + InstrumentKit.TAG_ROOM, PLATE_PAD))
	var cap := _draw_key(canvas, Vector2.ZERO, placed.glyph)
	var edge := cap.end.x + 5.0
	if PICTURES.has(placed.verb) or placed.icon != "":
		var box := Rect2(Vector2(edge, -KEY_H * 0.45), Vector2(KEY_H * 0.9, KEY_H * 0.9))
		if placed.verb == VENT:
			FoeShapes.draw_on(canvas, PICTURES[VENT], box.get_center(), box.size.x)
		elif PICTURES.has(placed.verb):
			canvas.draw_texture_rect(Icons.shape(PICTURES[placed.verb]), box, false, cream)
		else:
			canvas.draw_texture_rect(Icons.texture(placed.icon), box, false, Icons.tint(placed.icon, cream))
		edge = box.end.x + 5.0
	if placed.get("hold", false):
		InstrumentKit.track(canvas, Rect2(bounds.position.x, bounds.end.y - TRACK_H, bounds.size.x, TRACK_H), _held_share(placed.verb))
	if placed.word != "":
		UiDraw.text(canvas, edge, 0.0, placed.word, WORD_SIZE, cream)


static func _dashes() -> PackedVector2Array:
	var out := PackedVector2Array()
	var part := TAU / PULL_DASHES / 4.0
	for i in PULL_DASHES:
		for j in 2:
			var a := (i * 4 + 1 + j) * part - PI * 0.5
			out.append(Vector2.from_angle(a) * PULL_R)
			out.append(Vector2.from_angle(a + part) * PULL_R)
	return out


# An open ring of dashes is not done, a closed one is. The arrow says what the finger does: it presses the key down onto its
# bar and keeps it there, or lets it up.
func _draw_pull(canvas: Node2D, placed: Dictionary) -> void:
	var cream := Palette.LEDGER_CREAM
	var bounds := _bounds(placed)
	bounds.position -= placed.at
	InstrumentKit.tag(canvas, bounds.grow_individual(PLATE_PAD + InstrumentKit.TAG_ROOM, PLATE_PAD, PLATE_PAD + InstrumentKit.TAG_ROOM, PLATE_PAD))
	var mark: Dictionary = placed.face
	var ring: float = mark["ring"]
	var dark: bool = mark["dark"]
	# Before the hook is in, the wheel wears the only ring, and a dark wheel has none.
	if not mark["lost"] or ring > 0.0 or dark:
		canvas.draw_multiline(_dashes(), EventKinds.line_color("dry_fire") if dark else Color(cream, 0.6), 3.0, true)
	var key_color := Color(cream, PULL_DIM) if dark else cream
	if ring > 0.0:
		canvas.draw_arc(Vector2.ZERO, PULL_R, -PI * 0.5, -PI * 0.5 + TAU * ring, maxi(4, ceili(32.0 * ring)),
				EventKinds.line_color("dry_fire") if dark or mark["lost"] else EventKinds.role_color("amber"), PULL_RING, true)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * PULL_ZOOM)
	if mark["done"]:
		canvas.draw_polyline(PackedVector2Array([Vector2(-12.0, 1.0), Vector2(-4.0, 9.0), Vector2(12.0, -9.0)]), cream, 5.0, true)
	else:
		var up: bool = mark["let_go"]
		var fit := minf(1.0, 34.0 / Keycap.size_of(placed.glyph, PULL_KEY_H).x)
		canvas.draw_set_transform(Vector2(0.0, 1.0 if up else 5.0) * PULL_ZOOM, 0.0, Vector2.ONE * fit * PULL_ZOOM)
		Keycap.draw(canvas, Vector2.ZERO, placed.glyph, key_color if Keycap.is_mouse(placed.glyph) else UiTokens.INK, PULL_KEY_H, key_color, Color(cream.darkened(0.35), key_color.a))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * PULL_ZOOM)
		canvas.draw_line(Vector2(-11.0, 19.0), Vector2(11.0, 19.0), key_color, 3.0)
		var root := -13.0 if up else -20.0
		var point := -20.0 if up else -10.0
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-7.0, root), Vector2(7.0, root), Vector2(0.0, point)]), key_color)
	canvas.draw_set_transform(Vector2.ZERO)
	if placed.word != "":
		UiDraw.text(canvas, PULL_R + PULL_RING * 0.5 + 5.0, 0.0, placed.word, WORD_SIZE, cream)
	elif mark["turn"] != 0.0:
		_draw_turn(canvas, Rect2(Vector2(PULL_R + PULL_RING * 0.5 + 7.0, -TURN_SIZE.y * 0.5), TURN_SIZE), mark["turn"])


# Out on one side, round, and back past where it began: turn round and swing this way.
func _draw_turn(canvas: Node2D, box: Rect2, side: float) -> void:
	canvas.draw_set_transform(box.get_center(), 0.0, Vector2(side, 1.0))
	var half := box.size * 0.5
	var bend := half.y * 0.55
	var line := PackedVector2Array([Vector2(half.x * 0.35, -bend)])
	for i in 9:
		var a := -PI * 0.5 - PI * i / 8.0
		line.append(Vector2(-half.x + bend + 4.0, 0.0) + Vector2(cos(a), sin(a)) * bend)
	line.append(Vector2(half.x - 15.0, bend))
	var head := PackedVector2Array([Vector2(half.x - 16.0, bend - 12.0), Vector2(half.x, bend), Vector2(half.x - 16.0, bend + 12.0)])
	var edge := head.duplicate()
	edge.append(head[0])
	canvas.draw_polyline(line, UiTokens.INK, 10.0, true)
	canvas.draw_polyline(edge, UiTokens.INK, 5.0, true)
	canvas.draw_polyline(line, Palette.LEDGER_CREAM, 5.5, true)
	canvas.draw_colored_polygon(head, Palette.LEDGER_CREAM)
	canvas.draw_set_transform(Vector2.ZERO)
