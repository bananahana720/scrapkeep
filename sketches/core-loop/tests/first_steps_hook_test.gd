extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

# The slam lesson (ui/first_steps.gd) at an open core never names a key that would not slam:
# a standing line owns Ctrl (player_ball._read_ctrl), so with one the lesson shows nothing,
# does not retire, and returns the moment the line drops.

class OpenCore:
	extends Node3D

	func staggered() -> bool:
		return true


var _game
var _failures := 0
var _wait := 0
var _started := false
var _prompts: Array[String] = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


# The slam's key after the first slam that hit: what stands at the thing, what stands on the ball, and whether the ball
# is asked for a slam at all. On a held line the same key reels, so the ball's words count only with the asking.
func _slam_keys() -> Dictionary:
	var display = _game.hud.instrument_display
	for i in 3:
		display._physics_process(0.1)
		_game.hud.ability_bar._physics_process(0.1)
	for i in 10:
		_game.hud._process(0.05)
		display._process(0.05)
	var asked: bool = display.reading.asked == "smash"
	return {"thing": Array(_game.hud.first_steps.drawn_words()), "ball": Array(display.drawn_words()) if asked else [], "asked": asked}


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	if not _started:
		_started = true
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.events.prompt_shown.connect(func(verb: String): _prompts.append(verb))
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	_wait += 1
	if _wait < 3:
		return false
	# Ensure HUD play-piece visibility catches up to flow.in_play() when choose_class()
	# causes consecutive physics ticks before the next frame's _process().
	_game.hud._process(0.016)
	var lessons = _game.hud.first_steps
	var profile = _game.hud.profile
	var player = _game.player
	var core := OpenCore.new()
	_game.add_child(core)
	core.global_position = player.shown_position() - lessons.CORE_LIFT
	_game.flow.warden = core
	profile.add_use("roll")
	profile.add_use("roll")
	profile.add_use("roll")

	var free := {}
	for grounded in [true, false]:
		player.state.grounded = grounded
		player.kit.hooked = false
		lessons.step(lessons.SLAM_SETTLE + 0.05)
		free[grounded] = Array(lessons.drawn_words())
	_check("a free ball", free[true].is_empty() and free[false] == ["Ctrl"],
		"grounded %s, airborne %s" % [free[true], free[false]])
	_prompts.clear()

	var hooked_words := {}
	for on_body in [true, false]:
		for grounded in [true, false]:
			player.state.grounded = grounded
			player.kit.hooked = true
			player.kit.on_body = on_body
			lessons.step(lessons.SLAM_SETTLE + 0.05)
			hooked_words["%s %s" % [on_body, grounded]] = Array(lessons.drawn_words())
	_check("a line to the Warden or to scenery shows no slam key",
		hooked_words.values().all(func(w): return w.is_empty()) and not "slam" in _prompts,
		"words %s, prompts %s" % [hooked_words, _prompts])
	_check("a hidden lesson does not retire", not lessons.retired("slam") and profile.uses("slam") == 0,
		"slam uses %d" % profile.uses("slam"))

	player.state.grounded = false
	player.kit.hooked = false
	lessons.step(lessons.SLAM_SETTLE + 0.05)
	_check("the lesson returns when the line drops", Array(lessons.drawn_words()) == ["Ctrl"],
		"words %s" % [Array(lessons.drawn_words())])

	# W1-161 follow-up 1: harpoon smash landing does NOT retire "slam", while real Ctrl slam does.
	var smash_uses_before: int = profile.uses("slam")
	var smashed := []
	_game.events.harpoon_smashed.connect(func(_on, _at, _c): smashed.append(true))
	player.reset_to(core.global_position + lessons.CORE_LIFT)
	player._finish_landing(core, 30.0)
	_check("W1-161: harpoon smash does not retire slam lesson",
		not smashed.is_empty() and profile.uses("slam") == smash_uses_before,
		"smashed=%s uses=%d" % [smashed, profile.uses("slam")])
	player._on_rigid_slammed(core.global_position, 30.0, 1.0)
	_check("W1-161: real rigid slam retires toward slam lesson",
		profile.uses("slam") == smash_uses_before + 1, "uses=%d" % profile.uses("slam"))

	# W1-161 follow-up 2: mounted Ctrl hides lesson, emits haul/busy, disables winching, and does not slam on dismount.
	var fails: Array = []
	_game.events.verb_failed.connect(func(v: String, r: String, _at: Vector3): fails.append([v, r]))
	var source = player.source
	player.kit.brake_from_ground = false
	player.kit.mounted = true
	player.kit.hooked = true
	player.kit.on_body = false
	player.state.grounded = false
	source.hold = {"brake_held": true}
	player.intent.brake_held = true
	player._read_ctrl(0.016)
	lessons.step(lessons.SLAM_SETTLE + 0.05)
	var keys := _slam_keys()
	_check("W1-161: mounted Ctrl hides slam lesson, emits busy, and keeps winching off",
		keys["thing"].is_empty() and not keys["asked"] and fails.has(["haul", "busy"]) and not player.kit.winching,
		"keys=%s fails=%s winching=%s" % [keys, fails, player.kit.winching])

	# W1-161 follow-up 3: held Ctrl across mount/line drop keeps Ctrl claimed and slam lesson hidden until released.
	player.kit.slam_buffer = 0.0
	player.kit.mounted = false
	player.kit.hooked = false
	player.intent.brake_held = true
	player._read_ctrl(0.016)
	lessons.step(lessons.SLAM_SETTLE + 0.05)
	keys = _slam_keys()
	_check("W1-161: held Ctrl past mount drop keeps slam lesson hidden until released",
		player.slam_key_busy() and keys["thing"].is_empty() and not keys["asked"] and not player.intent.brake_held,
		"busy=%s keys=%s brake_held=%s" % [player.slam_key_busy(), keys, player.intent.brake_held])
	source.hold = {}
	player.intent.brake_held = false
	player._read_ctrl(0.016)
	lessons.step(lessons.SLAM_SETTLE + 0.05)
	keys = _slam_keys()
	_check("W1-161: releasing Ctrl asks for the slam again, with its key on the ball and no second one",
		not player.slam_key_busy() and lessons.asking() and keys["ball"] == ["Ctrl"] and keys["thing"].is_empty(),
		"busy=%s asking=%s keys=%s" % [player.slam_key_busy(), lessons.asking(), keys])
	player.state.grounded = true
	player.kit.brake_from_ground = true
	lessons.step(lessons.SLAM_SETTLE + 0.05)
	keys = _slam_keys()
	_check("W1-161: Ctrl held from ground keeps slam lesson hidden",
		player.slam_key_busy() and keys["thing"].is_empty() and not keys["asked"],
		"busy=%s keys=%s" % [player.slam_key_busy(), keys])
	player.kit.brake_from_ground = false

	player.kit.on_body = false
	_game.flow.warden = null
	core.queue_free()
	print("first_steps_hook_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
	return true
