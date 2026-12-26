# smoke: fixed-fps=60 timeout=900s (three clock rates; each lets the gates wait out their whole time once)
extends SceneTree

# After Brindle's win two gates open and the win waits for them. While they wait the ball stays the player's,
# the win's clock stands, and no page, trophy or new pilot comes over the arena; drawn edge marks know the gates,
# and the game may be paused. A gate taken gives its part, once, told at once as a gate's part is, with no card
# kept for after the trophy; the chime and the ring on the ball have a beat to themselves before the new pilot or a
# page; then the win goes on to the next world. No gate taken within
# Boss.CHOICE_LIMIT_S: the first part is given, once, as when the gates were only a clock. A quit while the
# gates wait and a Continue give the first part once and offer no second choice.

const Game := preload("res://src/game.gd")
const Boss := preload("res://src/boss/boss.gd")
const Cues := preload("res://src/presentation/flourish_cues.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const DIR := "user://brindle_choice_test/"
const PATH := DIR + "run.json"
# The second gate is taken this long after the win.
const TAKEN_AT_S := 10.0
const RUN_UP_M := 4.0
const RUN_UP_MS := 8.0
const THROUGH_S := 3.0
# From a gate taken, or the choice's end, to the next world.
const ON_S := 40.0
const OPEN_S := 4.0
const SAVED_S := 2.0
# After the taken part's beat the new pilot, when the win brings one, starts within this.
const PILOT_LATE_S := 1.0
# The beat counts drawn frames and the test physics ticks: one frame and a tick apart at most.
const BEAT_SLACK_S := 0.05

var _t := T.new("brindle_choice_test")
var _game
var _stage := 0
# Whether this win earned the new pilot, so the win's telling brings one.
var _signs_on := false
# --only=take, none or continue runs that part alone, at every rate.
var _only := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
	_run.call_deferred()


func _run() -> void:
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		if _only in ["", "take"]:
			await _take_second(rate)
		if _only in ["", "none"]:
			await _take_none(rate)
		if _only in ["", "continue"]:
			await _quit_and_continue(rate)
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


func _clear_store() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)


func _boot():
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	game.run_store_path = PATH
	root.add_child(game)
	Harness.install(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	return game


func _ticks(seconds: float) -> int:
	return int(ceil(seconds * Engine.physics_ticks_per_second))


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, seconds: float) -> bool:
	for i in _ticks(seconds):
		if done.call():
			return true
		await physics_frame
	return done.call()


# A run won at world 1's boss, the ball at rest in the arena's middle. False when the win did not come.
func _win() -> bool:
	_clear_store()
	_game = _boot()
	await _frames(2)
	Harness.start_run(_game)
	await _frames(5)
	_stage = _game.ctx.stages.last_of(1)
	_game.flow.enter_stage(_stage, Vector3.ZERO, false)
	Harness.enter(_game, Vector3(0.0, 0.0, 16.0))
	await _frames(2)
	if _game.flow.state_name() != "boss" or not is_instance_valid(_game.boss.arena):
		return false
	Harness.put_ball(_game, Harness.ground_spot(_game.boss, 0.0, 0.0, 1.0))
	await _frames(1)
	var earned: bool = _game.ctx.profile.earned("brindle_routed")
	# The fight's last frame may leave the marks aiming at it, its spot open.
	_game.hud.edge_markers.engaged = true
	_game.hud.edge_markers.foe_open = true
	Harness.defeat(_game)
	await _frames(1)
	_signs_on = not earned and _game.ctx.profile.earned("brindle_routed")
	return _game.flow.state_name() == "victory" and _game.boss.brindle_cobalt_offers.size() == 2


func _gates() -> Node:
	return _game.boss.arena.get_node_or_null("BrindleCobaltGates") if is_instance_valid(_game.boss.arena) else null


func _count(part_id: String) -> int:
	return Array(_game.run.parts).count(part_id)


func _page_up() -> bool:
	return _game.screens.visible or _game.presentation.ceremony.active()


func _new_pilot() -> bool:
	var player = _game.presentation.flourish
	return player.playing and player.id == "tarn_sign_on"


func _hands_on() -> bool:
	return _game.flow.hands_on() and not _game.player.frozen()


# Watches the win while the gates wait for `seconds`; what went wrong, or "".
func _watch_choice(seconds: float) -> String:
	var flow = _game.flow
	var clock: float = flow.play_out
	for i in _ticks(seconds):
		await physics_frame
		if flow.state_name() != "victory":
			return "the win ended after %.2f s (flow %s)" % [float(i) / Engine.physics_ticks_per_second, flow.state_name()]
		if not _hands_on():
			return "the ball was taken from the player after %.2f s" % [float(i) / Engine.physics_ticks_per_second]
		if _page_up():
			return "a page came over the arena after %.2f s" % [float(i) / Engine.physics_ticks_per_second]
		if _new_pilot():
			return "the new pilot signed on after %.2f s" % [float(i) / Engine.physics_ticks_per_second]
		if not is_equal_approx(flow.play_out, clock):
			return "the win's clock ran (%.2f s left of %.2f s) after %.2f s" % [flow.play_out, clock, float(i) / Engine.physics_ticks_per_second]
	return ""


func _take_second(hz: int) -> void:
	var won: bool = await _win()
	_t.check("%dHz: Brindle's win offers two gates" % hz, won, _game.flow.state_name())
	if not won:
		_game.free()
		return
	var offers: Array = _game.boss.brindle_cobalt_offers.duplicate()
	var opened := await _until(func(): return _gates() != null and _gates().is_open(), OPEN_S)
	var held := await _watch_choice(TAKEN_AT_S)
	_t.check("%dHz: for %.0f s the gates wait with the ball in hand, the clock standing and nothing over the arena" % [hz, TAKEN_AT_S],
		opened and held == "", "gates open %s; %s" % [opened, held])
	var points: Array = _game.flow.choice_points()
	var marks = _game.hud.edge_markers
	var marked: Array = marks.targets().filter(func(target): return target.get("kind", "") == "reward_offered")
	_t.check("%dHz: drawn edge marks know each waiting gate and aim at no fight" % hz, points.size() == 2 and marked.size() == 2 and marks.visible
		and marked.all(func(target): return points.has(target["at"])) and not marks.fighting() and not marks.foe_open,
		"points %s, marked %s, drawn %s, fighting %s, spot open %s" % [points, marked, marks.visible, marks.fighting(), marks.foe_open])
	var menu = _game.find_child("PauseMenu", true, false)
	_t.check("%dHz: the game may be paused while the gates wait" % hz, menu != null and menu.can_open(), "pause menu %s" % [menu != null])
	var gates = _gates()
	if gates == null or not gates.is_open():
		_t.check("%dHz: the second gate is there to take" % hz, false)
		_game.free()
		return
	var offer: Dictionary = gates.offers[1]
	var start: Vector3 = offer["at"] - offer["facing"] * RUN_UP_M
	start.y = _game.boss.arena.ground(start) + 1.0
	Harness.put_ball(_game, start, offer["facing"] * RUN_UP_MS)
	var taken := await _until(func(): return _game.boss.brindle_cobalt_picked != "", THROUGH_S)
	_t.check("%dHz: rolled through after %.0f s, the second gate gives its part once and the first none" % [hz, TAKEN_AT_S],
		taken and _game.boss.brindle_cobalt_picked == offer["part_id"] and offer["part_id"] == offers[1]
		and _count(offers[1]) == 1 and _count(offers[0]) == 0,
		"taken %s: %s; second x%d, first x%d" % [taken, _game.boss.brindle_cobalt_picked, _count(offers[1]), _count(offers[0])])
	var ceremony = _game.presentation.ceremony
	var told: Array = ceremony.presented.filter(func(find: Array): return find[0] == offers[1])
	_t.check("%dHz: the part taken is told at once as a choice, with no card kept for later" % hz,
		told.size() == 1 and told[0][2] == "boss_cobalt" and told[0][1] in ["rare", "common"] and not ceremony.has_card(offers[1]),
		"told %s, card kept %s" % [told, ceremony.has_card(offers[1])])
	var quiet := 0
	while quiet < _ticks(Cues.TAKEN_BEAT_S + PILOT_LATE_S) and not _new_pilot() and not _page_up():
		await physics_frame
		quiet += 1
	var alone := float(quiet) / Engine.physics_ticks_per_second
	var after := "the new pilot" if _new_pilot() else ("a page" if _page_up() else "nothing")
	_t.check("%dHz: the part taken has %.1f s to itself, then the new pilot signs on when the win brings one" % [hz, Cues.TAKEN_BEAT_S],
		alone >= Cues.TAKEN_BEAT_S - BEAT_SLACK_S and not _page_up() and _new_pilot() == _signs_on,
		"%.2f s, then %s; new pilot due %s" % [alone, after, _signs_on])
	var on := await _until(func(): return _game.flow.state_name() == "stage", ON_S)
	_t.check("%dHz: then the win goes on to the next world, the second part held once and the first never" % hz,
		on and _game.run.stage == _stage + 1 and _count(offers[1]) == 1 and _count(offers[0]) == 0
		and not _game.run.extra.has("brindle_cobalt_pending"),
		"flow %s at stage %d; second x%d, first x%d" % [_game.flow.state_name(), _game.run.stage, _count(offers[1]), _count(offers[0])])
	_game.free()
	await _frames(2)


func _take_none(hz: int) -> void:
	var won: bool = await _win()
	if not won:
		_t.check("%dHz: Brindle's win offers two gates (none taken)" % hz, false, _game.flow.state_name())
		_game.free()
		return
	var offers: Array = _game.boss.brindle_cobalt_offers.duplicate()
	var held := await _watch_choice(Boss.CHOICE_LIMIT_S - 1.0)
	_t.check("%dHz: untouched, the gates wait %.0f s with nothing given" % [hz, Boss.CHOICE_LIMIT_S - 1.0],
		held == "" and _count(offers[0]) == 0 and _count(offers[1]) == 0,
		"%s; first x%d, second x%d" % [held, _count(offers[0]), _count(offers[1])])
	var on := await _until(func(): return _game.flow.state_name() == "stage", 1.0 + ON_S)
	_t.check("%dHz: after their time the win goes on and gives the first part once" % hz,
		on and _game.run.stage == _stage + 1 and _count(offers[0]) == 1 and _count(offers[1]) == 0
		and not _game.run.extra.has("brindle_cobalt_pending"),
		"flow %s at stage %d; first x%d, second x%d" % [_game.flow.state_name(), _game.run.stage, _count(offers[0]), _count(offers[1])])
	_game.free()
	await _frames(2)


func _resume() -> bool:
	_game = _boot()
	await _frames(2)
	var resumed: bool = _game.flow.resume_run()
	await _frames(5)
	return resumed


func _quit_and_continue(hz: int) -> void:
	var won: bool = await _win()
	if not won:
		_t.check("%dHz: Brindle's win offers two gates (Continue)" % hz, false, _game.flow.state_name())
		_game.free()
		return
	var offers: Array = _game.boss.brindle_cobalt_offers.duplicate()
	await _frames(_ticks(SAVED_S))
	var waiting: bool = _game.flow.choice_open()
	_game.free()
	await _frames(2)
	var counts: Array = []
	var again := false
	for i in 2:
		var resumed: bool = await _resume()
		counts.append([resumed, _game.flow.state_name(), _game.run.stage, _count(offers[0]), _count(offers[1])])
		again = again or _game.flow.choice_open() or root.find_child("BrindleCobaltGates", true, false) != null
		_game.free()
		await _frames(2)
	var once: Array = [true, "stage", _stage + 1, 1, 0]
	_t.check("%dHz: quit while the gates wait, Continue gives the first part once, twice over, and no second choice" % hz,
		waiting and counts == [once, once] and not again,
		"waiting %s; each Continue [resumed, flow, stage, first, second] %s; a second choice %s" % [waiting, counts, again])
