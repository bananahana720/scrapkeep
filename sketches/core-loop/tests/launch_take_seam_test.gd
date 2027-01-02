extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const T := preload("res://tests/support/t.gd")

# The launch take (launch_take.gd) over a launch from one stage to the next. Only the old maps have that launch: a park
# is left on its own ride out (flow.gd riding_exit), which plays no take.

var _t := T.new("launch_take_seam_test")
var _game
var _take


func _initialize() -> void:
	# old map: a park's way out never plays the take between two stages
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_take = _game.launch_take
	_take.set_process(false)
	await _seam_tests()
	quit(_t.verdict())


# --- The stage seams (flow.gd, dam to flume and flume to the Slag Bowl) ---

const SEAM_LIMIT_S := 2.5
const SEAM_STEPS := 400


# One launch seen frame by frame: a hand on the controls (the take is live), the take stepped by hand beside the
# physics ticks, every frame noted. `early` plants a cut before the cover is full.
func _seam_run(early := false) -> Dictionary:
	var flow = _game.flow
	var from_stage: int = _game.run.stage
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var frames := []
	_take.force_live = true
	flow._set_state(flow.GATES)
	_game.events.reward_chosen.emit("seam")
	_take.set_process(false)
	var started: bool = _take.busy() and _take.phase == LaunchTake.WIND and flow.state_name() == "launch"
	var lines := float(_take._material.get_shader_parameter("lines"))
	var steps := 0
	var cut_step := -1
	while steps < SEAM_STEPS:
		_take.advance(dt)
		await physics_frame
		steps += 1
		if early and steps == 4 and flow.state_name() == "launch":
			flow._finish_stage()
		var cut: bool = _game.run.stage != from_stage or flow.state_name() == "boss"
		if cut and cut_step < 0:
			cut_step = steps
		frames.append({"phase": _take.phase, "progress": _take.progress(), "cut": cut, "word": _take._word.visible})
		if not _take.busy():
			break
	return {"started": started, "frames": frames, "steps": steps, "dt": dt, "cut_step": cut_step,
		"lines": lines, "ended": not _take.busy(), "state": flow.state_name(), "stage": _game.run.stage}


# True when no frame shows the new place before the cover is full or the old place once the reveal has started.
func _seam_clean(run: Dictionary) -> bool:
	var revealing := false
	var saw_cut := false
	for f in run["frames"]:
		if f["phase"] == LaunchTake.REVEAL:
			revealing = true
		if f["cut"] and not saw_cut:
			saw_cut = true
			if f["progress"] < 1.0 or f["phase"] != LaunchTake.HOLD:
				return false
		if revealing and not f["cut"]:
			return false
	return saw_cut


func _seam_checks(label: String, run: Dictionary, reduced: bool) -> void:
	var seconds: float = float(run["steps"]) * float(run["dt"])
	_t.check("%s: the take starts on the launch" % label, run["started"], str(run["started"]))
	if not reduced:
		_t.check("%s: the lines turn in a full-motion take" % label, run["lines"] == 1.0, str(run["lines"]))
	_t.check("%s: the map changes under a full cover, never before or after" % label, _seam_clean(run), str(run["cut_step"]))
	_t.check("%s: at most %.1f s without control" % [label, SEAM_LIMIT_S], run["ended"] and seconds <= SEAM_LIMIT_S, "%.2f s" % seconds)
	if reduced:
		_t.check("%s: reduced motion keeps the lines still, as the camp swipe does" % label, run["lines"] == 0.0, str(run["lines"]))
	var full := -1
	var reveal := -1
	for i in run["frames"].size():
		var f: Dictionary = run["frames"][i]
		if full < 0 and f["progress"] >= 1.0:
			full = i + 1
		if reveal < 0 and f["phase"] == LaunchTake.REVEAL:
			reveal = i + 1
	var tick: float = run["dt"]
	var closing := -1
	var worded := 0
	for i in run["frames"].size():
		var f: Dictionary = run["frames"][i]
		if closing < 0 and f["progress"] > 0.0:
			closing = i + 1
		if f["word"]:
			worded += 1
	var flight: float = _game.flow.LAUNCH_FLIGHT
	_t.check("%s: the shot is on screen until the flight's last %.2f s" % [label, LaunchTake.COVER_S],
		closing * tick >= flight - LaunchTake.COVER_S - 0.001, "%.2f s" % (closing * tick))
	_t.check("%s: the cover is full as the flight ends" % label, full * tick >= flight - tick and full * tick <= flight + 3.0 * tick, "%.2f s" % (full * tick))
	_t.check("%s: the take stamps no second word over the launch's own" % label, worded == 0, str(worded))
	print("seam %s: %.2f s launch to the reveal's end; full cover at %.2f s, cut at %.2f s, reveal opens at %.2f s" % [label, seconds,
		full * tick, run["cut_step"] * tick, reveal * tick])


# A fresh run on stage 1 with the take not live (the pick starts the run at once).
func _fresh_run() -> void:
	var flow = _game.flow
	HighdraftFx.preferred = false
	_take.force_live = false
	flow.show_title()
	await _frames(2)
	flow.press_start()
	await _frames(2)
	_game.screen_key(KEY_1)
	await _frames(2)
	_game.ctx.calm = true


func _seam_tests() -> void:
	var flow = _game.flow
	await _fresh_run()
	_t.check("the seam test starts on stage 1", flow.in_stage() and _game.run.stage == 1, flow.state_name())

	# A bot (not live): no take, the cut falls on the flight's last tick, the events fall as they always did.
	var order := []
	var on_launched := func(_v): order.append("launched")
	var on_cleared := func(_s): order.append("cleared")
	var on_entered := func(_s, _r): order.append("entered")
	_game.events.launched.connect(on_launched)
	_game.events.stage_cleared.connect(on_cleared)
	_game.events.stage_entered.connect(on_entered)
	flow._set_state(flow.GATES)
	_game.events.reward_chosen.emit("bot")
	var ticks := 0
	var busy_seen := false
	var on_the_way := false
	while _game.run.stage == 1 and ticks < 200:
		@warning_ignore("unsafe_method_access")
		on_the_way = on_the_way or flow.on_the_way()
		await physics_frame
		ticks += 1
		busy_seen = busy_seen or _take.busy()
	var expect := 0
	var flown := 0.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	while flown < flow.LAUNCH_FLIGHT:
		flown += dt
		expect += 1
	_t.check("a bot's launch plays no take", not busy_seen and not _take.busy(), "")
	_t.check("a bot's launch cuts on the flight's last tick as on the base", absi(ticks - expect) <= 1, "%d ticks, base %d" % [ticks, expect])
	@warning_ignore("return_value_discarded")
	_t.check("a launch without a high throw leaves no time to speak", not on_the_way)
	_t.check("a bot's events keep their order", order == ["launched", "cleared", "entered"], str(order))
	_game.events.launched.disconnect(on_launched)
	_game.events.stage_cleared.disconnect(on_cleared)
	_game.events.stage_entered.disconnect(on_entered)

	# Dam to flume with a hand on the controls.
	await _fresh_run()
	var first: Dictionary = await _seam_run()
	_seam_checks("dam to flume", first, false)
	_t.check("dam to flume lands on stage 2", _game.run.stage == 2 and flow.in_stage(), flow.state_name())

	# The planted case: a cut fired four steps in, under a half-closed cover, must be caught by the same check.
	await _fresh_run()
	var planted: Dictionary = await _seam_run(true)
	_t.check("planted: a cut before the cover is full is caught", not _seam_clean(planted), str(planted["cut_step"]))

	# Reduced motion, same seam.
	await _fresh_run()
	HighdraftFx.preferred = true
	var reduced: Dictionary = await _seam_run()
	_seam_checks("reduced motion", reduced, true)

	# Flume to the Slag Bowl, when the table ends this world with its boss.
	await _fresh_run()
	await _seam_run()
	await _frames(2)
	var bowl: Dictionary = await _seam_run()
	_t.check("the second launch reaches the Slag Bowl", flow.state_name() == "boss", flow.state_name())
	_seam_checks("flume to the Slag Bowl", bowl, false)
	HighdraftFx.preferred = false
