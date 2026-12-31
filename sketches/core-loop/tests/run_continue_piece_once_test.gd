extends SceneTree
# guards: src/core/flow.gd resume_run _keep_found_pieces
# guards: src/world/activities.gd _enter_stage
# smoke: timeout=240s

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# A park pays one companion piece, for its first finished job. The piece is in the player's save at once and the park's
# file follows within two seconds: a game killed in between, or left after a new try, pays it no second time.

var _t := T.new("run_continue_piece_once_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_piece_once_test")
	_run.call_deferred()


func _run() -> void:
	for way in ["killed at once", "killed twice", "after a new try", "written"]:
		await _once(way)
	await _c.built()
	_c.close()
	quit(_t.verdict())


func _owned() -> int:
	return _c.game.run.companion.get("owned", []).size()


# A slam at the front of a walled-in cache breaks it open.
func _finish_a_job() -> bool:
	var site = _c.site("cracked_cache")
	if site == null:
		return false
	_c.game.events.slammed.emit(site.to_global(Vector3(0.0, 0.0, 2.0)), 1.0, 1.0)
	return site.done


func _once(way: String) -> void:
	if _c.game != null:
		await _c.anew()
	else:
		await _c.start()
	_c.game.flow.keep_now()
	_t.eq("%s: no piece at first" % way, _owned(), 0)
	_t.check("%s: a job is finished" % way, _finish_a_job())
	_t.eq("%s: it pays a piece" % way, _owned(), 1)
	if way == "after a new try":
		_c.game.flow.retry_stage()
		await _c.frames(3)
	elif way == "written":
		_c.game.flow.keep_now()
	_t.check("%s: Continue goes on" % way, await _c.again())
	if way == "killed twice":
		_t.check("%s: and once more" % way, await _c.again_at_once())
	await _c.built()
	_t.eq("%s: the piece is still there" % way, _owned(), 1)
	if way != "written":
		_t.check("%s: the job can be done again" % way, _finish_a_job())
	_t.eq("%s: and pays no second piece" % way, _owned(), 1)
	_c.game.flow.enter_stage(_c.game.run.stage + 1, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	_t.check("%s: the next park has a piece of its own to pay" % way, not _c.game.ctx.given.taken("companion_piece"))
