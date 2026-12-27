extends SceneTree
# smoke: timeout=240s

const Continued := preload("res://tests/support/continued_run.gd")
const Companion := preload("res://src/core/companion.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")

# A piece found for the companion in the middle of a park stays fitted as the player left it: after an orderly way out
# and after a crash, in the run and in the player's own save, for the stage begun again and for the next run.

var _t := T.new("run_continue_companion_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_companion_test")
	_run.call_deferred()


func _run() -> void:
	for way in ["window", "crash"]:
		await _one_piece(way)
	await _a_save_written_wrong()
	_with_a_core()
	# A park that is still being built leaves things behind when the game goes.
	await _c.built()
	_c.close()
	quit(_t.verdict())


# What a finished job does with the piece it pays (companion_restart_test holds the job to it).
func _find() -> void:
	var run = _c.game.run
	var id := Companion.next_drop(run.companion)
	run.companion = Companion.reseat(Companion.with_piece(run.companion, id), id)
	_c.game.ctx.events.activity_done.emit("a_job", _c.game.player.ball_position())


func _fitted() -> Array:
	return _c.game.run.companion.get("sockets", [])


func _saved() -> Array:
	return _c.game.flow.profile_companion().get("sockets", [])


func _leave(way: String) -> void:
	if way != "crash":
		_c.leave(way)
	_t.check("%s: Continue goes on" % way, await _c.again())


func _one_piece(way: String) -> void:
	if _c.game != null:
		await _c.anew()
	else:
		await _c.start(1)
	_t.eq("%s: nothing is fitted at first" % way, _fitted(), [])
	_find()
	var first: Array = _fitted().duplicate()
	_t.eq("%s: the piece that was found is fitted" % way, first.size(), 1)
	await _leave(way)
	_t.eq("%s: it is fitted after Continue" % way, _fitted(), first)
	_t.eq("%s: the player's save has it fitted" % way, _saved(), first)
	await _c.built()
	_find()
	var both: Array = _fitted().duplicate()
	_t.eq("%s: a second one is fitted beside it" % way, both.size(), 2)
	await _leave(way)
	_t.eq("%s: both are fitted after Continue" % way, _fitted(), both)
	_t.eq("%s: the player's save has both fitted" % way, _saved(), both)
	await _c.built()
	_c.game.flow.retry_stage()
	await _c.frames(3)
	_t.eq("%s: both are fitted when the stage begins again" % way, _fitted(), both)
	_c.game.flow.show_title()
	await _c.frames(2)
	_c.game.flow.press_start()
	_c.game.flow.choose_class(1)
	await _c.frames(3)
	_t.eq("%s: both are fitted in the next run" % way, _fitted(), both)


# Earlier versions wrote the piece into the player's save as owned but not fitted.
func _a_save_written_wrong() -> void:
	await _c.anew()
	_find()
	var first: Array = _fitted().duplicate()
	var wrong: Dictionary = _c.game.flow.profile_companion()
	wrong["sockets"] = []
	_c.game.flow.keep_now()
	_c.game.ctx.profile.set_companion(wrong)
	_c.game.ctx.profile.save()
	_t.eq("the save is wrong to begin with", _saved(), [])
	await _leave("crash")
	_t.eq("Continue puts the save right again", _saved(), first)


# A core that rides along has the last seat: a piece found then is owned and waits.
func _with_a_core() -> void:
	var run := RunState.new()
	run.companion = {"chassis": "spil9", "owned": ["escape_vent", "ram_prow"], "sockets": [], "escape_ready": true, "escape_spent": false}
	run.fit_companion(["ram_prow", "escape_vent"])
	_t.eq("without a core both seats are taken", run.companion.sockets, ["ram_prow", "escape_vent"])
	run.carried_core = 1
	run.fit_companion(["ram_prow", "escape_vent"])
	_t.eq("a core keeps its seat", run.companion.sockets, ["ram_prow"])
	_t.eq("the piece under the core is known", run.core_seat, "escape_vent")
	run.end_ride()
	_t.eq("it is back once the core is gone", run.companion.sockets, ["ram_prow", "escape_vent"])
