extends SceneTree

const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")

# The prompts are a game-level wiring check (the rules themselves are tests/unit/prompt_rules_case.gd):
#   - a fresh profile shows the hook's key at the hook spot on a tick the harpoon is ready, with no word;
#   - three bites later it is gone, while a verb never used still shows;
#   - a committed smash counts a smash and a boost counts a boost, a drop off the pylon counts nothing;
#   - a new profile read from the same file keeps the count, so a restart remembers.

var _game
var _failures := 0
var _wait := 0
var _started := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	if not _started:
		_started = true
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	_wait += 1
	if _wait < 3:
		return false
	# Ensure HUD play-piece visibility catches up to flow.in_play() when choose_class()
	# causes consecutive physics ticks before the next frame's _process().
	_game.hud._process(0.016)
	var glyphs = _game.hud.key_glyphs
	var ready := {"harpoon": true, "haul": false, "boost": true, "interact": false, "jump": false}
	# Re-pinned 2026-10-10 (wave 13 unit B2): the prompts' words count only for a prompt the screen
	# draws (key_glyphs.drawn_words, so the HUD word budget matches the picture), so the anchors sit
	# 5 m ahead of the camera, in view. Was Vector3.ONE, which the drop's camera does not see.
	var cam: Camera3D = _game.camera.cam
	var ahead: Vector3 = cam.global_position - cam.global_transform.basis.z * 5.0
	var view := {"ready": ready, "line": "", "charging": false, "mounted": false, "airborne": false, "winching": false,
		"points": {"harpoon": ahead, "haul": ahead, "boost": ahead, "interact": ahead, "jump": ahead}}
	var driving: Dictionary = view.duplicate(true)
	driving.ready.interact = true
	driving.learning_drive = true
	var first: Dictionary = _game.hud.before_marks()
	_game.run.cogs += 5
	_game.hud._process(0.016)
	_game.hud._process(0.016)
	var counted: Dictionary = _game.hud.before_marks()
	_report("marks make way for the ball, then the gauge and the tools", first.over[0] == _game.hud.ball_rect() and first.corner.size() == 2, str(first))
	var behind: Vector3 = _game.player.shown_position() + cam.global_basis.z * 9.0
	_game.hud.hurt_mark.take({"source": "chaser", "hull": 30.0, "side": behind, "marked": true})
	var arc: Rect2 = _game.hud.hurt_mark.whole_rect()
	_report("and for the badge of a hit with its whole arc", arc.has_area() and _game.hud.before_marks().over[1] == arc, "%s, before the marks %s" % [arc, _game.hud.before_marks().over])
	_game.hud.hurt_mark.clear()
	_report("and for the count of cogs while it is there", counted.corner.size() == 3 and counted.corner[2].has_area(), str(counted))
	glyphs.new_run()
	glyphs.step(0.25, driving)
	_report("drive gets the ball before hook or mount", glyphs.shown_verbs().is_empty(), str(glyphs.shown_verbs()))
	driving.learning_drive = false
	glyphs.step(0.25, driving)
	_report("a target's key goes before the mount's", glyphs.shown_verbs() == ["harpoon"], str(glyphs.shown_verbs()))
	driving.ready.harpoon = false
	glyphs.new_run()
	glyphs.step(0.25, driving)
	_report("mount gets its turn", glyphs.shown_verbs() == ["interact"], str(glyphs.shown_verbs()))
	glyphs._process(0.016)
	var keys: Array[Rect2] = glyphs.last_rects()
	var before: Array = _game.hud.before_marks().over
	_report("and marks make way for its key", keys.size() == 1 and keys[0].has_area() and before.has(keys[0]), "key %s, before the marks %s" % [keys, before])
	driving.face = Vector3.INF
	glyphs.step(0.25, driving)
	_report("no mount key where the ball only rolls on a bank", not "interact" in glyphs.shown_verbs(), str(glyphs.shown_verbs()))
	driving.erase("face")
	driving.fight = true
	glyphs.step(0.25, driving)
	_report("no mount key while a Warden's fight runs", not "interact" in glyphs.shown_verbs(), str(glyphs.shown_verbs()))
	driving.fight = false
	driving.ready.interact = false
	driving.ready.harpoon = true
	glyphs.new_run()
	glyphs.step(0.25, driving)
	_report("then the hook", glyphs.shown_verbs() == ["harpoon"], str(glyphs.shown_verbs()))
	glyphs.new_run()
	glyphs.step(0.25, view)
	var fresh: Array = glyphs.shown_verbs()
	var words: Array = Array(glyphs.drawn_words())
	for i in 3:
		_game.events.line_state_changed.emit("latched_world", null, Vector3.ZERO, "")
	glyphs.step(0.25, {"ready": {"harpoon": false, "haul": false, "boost": false, "interact": false, "jump": false}, "line": "", "charging": false, "mounted": false,
		"airborne": false, "winching": false, "points": view["points"]})
	glyphs.step(0.25, view.merged({"hump": ahead}))
	var after: Array = glyphs.shown_verbs()
	_report("the hook's key goes once the player knows it", fresh == ["harpoon"] and not "HOOK" in words and after == ["boost"] and glyphs.known("harpoon"),
		"fresh profile shows %s with %s; after 3 bites it shows %s" % [fresh, words, after])

	# The boost key belongs to a hump: a ball rolling anywhere else is never told about Shift.
	glyphs.new_run()
	for i in 60:
		glyphs.step(0.5, view)
	_report("no boost key away from a hump, however long it rolls", not "boost" in glyphs.shown_verbs(), str(glyphs.shown_verbs()))
	var at_hump: Dictionary = view.duplicate()
	at_hump["hump"] = ahead
	glyphs.step(0.25, at_hump)
	_report("the hump brings it", "boost" in glyphs.shown_verbs(), str(glyphs.shown_verbs()))
	for focus in [{"learning_drive": true}, {"line": "world"}, {"line": "body"}]:
		glyphs.step(0.25, at_hump.merged(focus, true))
		_report("boost yields while steering is new or the cable is taut", not "boost" in glyphs.shown_verbs(), str(focus))
	glyphs.step(0.25, at_hump)
	_report("boost returns on release", "boost" in glyphs.shown_verbs(), str(glyphs.shown_verbs()))
	_report("(premise) its key is drawn", glyphs.shown_glyphs().size() == 1, str(glyphs.shown_glyphs()))
	var door := WorldPrompt.new()
	door.keycap = "key_e"
	_game.hud.prompt_rects[door] = Rect2(0.0, 0.0, 10.0, 10.0)
	_report("a key on a door is the only key", glyphs.shown_glyphs().is_empty(), str(glyphs.shown_glyphs()))
	glyphs.urgent = "boost"
	_report("unless a hit is closing", glyphs.shown_glyphs().size() == 1, str(glyphs.shown_glyphs()))
	glyphs.urgent = ""
	_game.hud.prompt_rects.erase(door)
	door.free()
	glyphs.new_run()

	_game.events.line_state_changed.emit("smash_committed", null, Vector3.ZERO, "")
	_game.events.boosted.emit(Vector3.ZERO)
	_game.events.mounted.emit(Vector3.ZERO, 5.0)
	_game.events.dismounted.emit(Vector3(0.0, 4.0, 9.0))
	_game.events.dismounted.emit(Vector3.ZERO)
	var profile = _game.hud.profile
	_report("successes are counted per verb", profile.uses("smash") == 1 and profile.uses("boost") == 1 and profile.uses("interact") == 1 and profile.uses("jump") == 1,
		"smash %d, boost %d, interact %d, slingshot (jump) %d" % [profile.uses("smash"), profile.uses("boost"), profile.uses("interact"), profile.uses("jump")])

	var reread := UiProfile.new(_game.storage_dir)
	_report("persisted", reread.uses("harpoon") == 3 and reread.uses("smash") == 1 and reread.path.begins_with(_game.storage_dir),
		"a profile read back from %s holds harpoon %d, smash %d" % [reread.path, reread.uses("harpoon"), reread.uses("smash")])
	print("ui_key_glyph_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
	return true
