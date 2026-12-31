extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")

# The plating lesson (ui/first_steps.gd "plate", W1-68) on a fresh profile, with a plated brute
# at plating 30 in front of the ball:
#   - a ram that beats the plating before any glance retires nothing, and a weapon bolt's glance
#     teaches nothing (its punch is not the ball's speed);
#   - a slow ram that glances off its slate rim beats the rim (enemy.flare_glance) and stretches three
#     speed lines from the ball, pointing away from the target, with no word on screen;
#   - the lines are longer for a hit that fell further short, and go after PLATE_SHOW seconds;
#   - a deflection off a target with no tint (a Warden's guard) teaches nothing;
#   - a line whose head lies far out of the picture, where its triangle has no area left, is not drawn;
#   - the first ram that beats the plating retires it for good, and a later glance shows nothing.

const AHEAD := 9.0

class Untinted:
	extends Node3D


class Lines extends FirstSteps:
	static func shows(head: Vector2, tail: Vector2) -> bool:
		return _streak_shows(head, tail, Vector2(1280.0, 720.0))


var _game
var _combat
var _failures := 0
var _step := 0
var _prompts: Array[String] = []
var _dummy: Node3D
var _peak := 0.0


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
	_step += 1
	if _step == 1:
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.events.prompt_shown.connect(func(verb: String): _prompts.append(verb))
		_game.flow.press_start()
		_game.flow.choose_class(1)
		_game.run.set_max_hp(99999.0)
		return false
	if _step == 3:
		# Park the ball at rest on the drop-in floor so its drop velocity (ram punch 28.56)
		# neither flips the brute amber once test strikes shred plating below 28.56 nor
		# stomps the brute mid-test when the ball lands a second later.
		var ball_pos: Vector3 = _game.player.ball_position()
		_game.player.reset_to(_game.ctx.terrain.drop_point(ball_pos.x, ball_pos.z, 1.0), Vector3.ZERO)
		_game.camera.snap(_game.ctx.terrain.entry_heading(1))
		_game.camera._process(0.016)
		_combat = _game.ctx.spawner
		_combat.heft_override = 1.0
		var cam: Camera3D = _game.camera.cam
		var forward := -cam.global_basis.z
		forward.y = 0.0
		var at: Vector3 = _game.player.ball_position() + forward.normalized() * AHEAD
		_dummy = _combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(at.x, at.z, 1.6))
		_dummy.plating = 30.0
		_dummy.hp = 1000.0
		_dummy.max_hp = 1000.0
		return false
	if _step < 6:
		return false
	if _step == 6:
		_game.camera._process(0.016)
		_game.hud._process(0.016)
		_check_streaks()
		_check()
		return false
	# The rim's beat runs on the enemy's own physics ticks: let a second of them pass.
	if _step < 6 + Engine.physics_ticks_per_second:
		_peak = maxf(_peak, _dummy._tint_materials[0].emission_energy_multiplier)
		return false
	_check_after()
	print("first_steps_plate_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
	return true


func _check_streaks() -> void:
	var dir := Vector2.from_angle(deg_to_rad(37.0))
	var far := dir * 1e5
	var middle := Vector2(640.0, 360.0)
	_report("a speed line far out has no triangle and does not show", not _has_triangle(far, dir) and not Lines.shows(far, far + dir * 30.0), "head at %s" % far)
	_report("one in the picture has a triangle and shows", _has_triangle(middle, dir) and Lines.shows(middle, middle + dir * 30.0), "head at %s" % middle)
	_report("one with no length does not show", not Lines.shows(middle, middle), "head at %s" % middle)


func _has_triangle(head: Vector2, dir: Vector2) -> bool:
	var side := dir.orthogonal() * 4.0
	return not Geometry2D.triangulate_polygon(PackedVector2Array([head + side, head + dir * 30.0, head - side])).is_empty()


func _streak(lessons) -> Dictionary:
	for placed in lessons._placements():
		if placed.has("dir"):
			return placed
	return {}


func _check() -> void:
	var lessons = _game.hud.first_steps
	var profile = _game.hud.profile
	var cam: Camera3D = _game.camera.cam
	_report("fresh profile, slate target", profile.uses("plate") == 0 and _dummy.tint_state == "slate"
		and cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(_dummy.global_position)),
		"plate uses %d, tint %s at punch %.1f on plating 30, target in view" % [profile.uses("plate"), _dummy.tint_state, _combat.punch_now()])

	lessons.step(0.016)
	var words_before := Array(lessons.drawn_words())
	_report("nothing before a glance", not "plate" in lessons.shown_ids(), "shown %s" % [lessons.shown_ids()])

	var ghost := Untinted.new()
	_game.add_child(ghost)
	_game.events.strike_deflected.emit(ghost, "ram", 5.0, 30.0)
	lessons.step(0.016)
	_report("a guard with no tint teaches nothing", not "plate" in lessons.shown_ids(), "shown %s" % [lessons.shown_ids()])
	ghost.queue_free()

	_combat.strike(_dummy, "ram", 14.0)
	_combat.strike(_dummy, "arc", 14.0)
	lessons.step(0.016)
	_report("no lesson from a full ram first or a weapon's glance", not "plate" in lessons.shown_ids()
		and profile.uses("plate") == 0 and _dummy._glance_left == 0.0,
		"ram punch 32.2 then a 14 bolt on plating 30: shown %s, plate uses %d" % [lessons.shown_ids(), profile.uses("plate")])

	_combat.strike(_dummy, "ram", 2.0)
	var flaring: bool = _dummy._glance_left > 0.0
	lessons.step(0.016)
	var words_now := Array(lessons.drawn_words())
	_report("a glance shows the lesson, with no word", "plate" in lessons.shown_ids() and "plate" in _prompts and words_now == words_before,
		"shown %s, prompts %s, words %s (the drive row's alone: %s)" % [lessons.shown_ids(), _prompts, words_now, words_before])
	_report("the slate rim beat starts", flaring, "glance left %.2f s after the ram" % _dummy._glance_left)
	for i in int(ceil(lessons.STREAK_GROW / 0.05)) + 1:
		lessons.step(0.05)
	var streak := _streak(lessons)
	var ball_world: Vector3 = _game.player.shown_position()
	var ground: Vector3 = ball_world - _dummy.global_position
	ground.y = 0.0
	var away: Vector2 = (cam.unproject_position(ball_world + ground.normalized()) - cam.unproject_position(ball_world)).normalized()
	_report("speed lines stretch from the ball, along the run-up away from the target", not streak.is_empty()
		and streak["dir"].dot(away) > 0.99 and float(streak["length"]) > lessons.STREAK_SHORT,
		"streak %s, away %s" % [streak, away])
	var long_len := float(streak.get("length", 0.0))

	_combat.strike(_dummy, "ram", 10.0)
	for i in int(ceil(lessons.STREAK_GROW / 0.05)) + 1:
		lessons.step(0.05)
	var near_len := float(_streak(lessons).get("length", 0.0))
	_report("a nearer miss draws shorter lines", near_len > 0.0 and near_len < long_len,
		"ram punch 16.6 on plating 30: %.0f px; 27 on plating 30: %.0f px" % [long_len, near_len])

	for i in int(ceil(lessons.PLATE_SHOW / 0.1)) + 1:
		lessons.step(0.1)
	_report("it goes after PLATE_SHOW", not "plate" in lessons.shown_ids() and _streak(lessons).is_empty(),
		"shown %s after %.1f s" % [lessons.shown_ids(), lessons.PLATE_SHOW])


func _check_after() -> void:
	var lessons = _game.hud.first_steps
	var profile = _game.hud.profile
	_report("the slate rim beats brighter", _peak > _dummy.PLATE_GLOW_SLATE * 2.0,
		"rim peak %.2f over its resting %.2f" % [_peak, _dummy.PLATE_GLOW_SLATE])
	_report("the rim holds slate again", _dummy._glance_left == 0.0 and _dummy.tint_state == "slate"
		and is_equal_approx(_dummy._tint_materials[0].emission_energy_multiplier, _dummy.PLATE_GLOW_SLATE),
		"glance left %.2f, tint %s, rim energy %.2f" % [_dummy._glance_left, _dummy.tint_state, _dummy._tint_materials[0].emission_energy_multiplier])

	_combat.strike(_dummy, "ram", 14.0)
	_report("beating the plating retires it", lessons.retired("plate") and profile.uses("plate") == 1,
		"after the lesson showed, ram punch 32.2 on plating 30: plate uses %d" % profile.uses("plate"))
	_combat.strike(_dummy, "ram", 2.0)
	lessons.step(0.016)
	_report("a later glance shows nothing", not "plate" in lessons.shown_ids() and _dummy._glance_left == 0.0,
		"shown %s, glance left %.2f" % [lessons.shown_ids(), _dummy._glance_left])

	var reread := UiProfile.new(_game.storage_dir)
	_report("persisted", reread.uses("plate") == 1, "a profile read back holds plate %d" % reread.uses("plate"))
