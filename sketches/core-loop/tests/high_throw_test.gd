# smoke: solo fixed-fps=60 timeout=180s
extends "res://tests/support/high_throw_rig.gd"

const ParkDefs := preload("res://src/core/park_defs.gd")

# The arches at the end of a park with throw_s (park_defs.gd) throw the ball high for so many seconds. What ends it sooner:
# high_throw_end_test.gd. A launch without such a throw is timed in launch_take_seam_test.gd.
#
# guards: src/core/flow.gd begin_throw
# guards: src/core/flow.gd _way_in
# guards: src/core/flow.gd on_the_way
# guards: src/core/flow.gd on_the_way_for
# guards: src/core/moment_watch.gd _ride_words
# guards: src/world/launch.gd lift_for

const Watch := preload("res://src/core/moment_watch.gd")
const Director := preload("res://src/core/line_director.gd")
const LineRows := preload("res://src/core/line_rows.gd")

# In words: one that takes longer to read than park 4's throw lasts, and one that does not.
const LONG := 11
const SHORT := 8
const THROWN := [3, 4, 5, 6]
# The picture starts to close a little sooner when the ball would end under the height it began at.
const SOONER_S := 0.2
# The pilot's words begin this soon after the launch.
const TELLS_S := 0.5
# What a fast ball says at the launch may fall this short of the time it has.
const SAYS_LESS_S := 0.5
# A ball may end this far under the height it began at.
const UNDER_M := 2.0
const FAST := 44.0
const ROLLS_MPS := 5.0
# The air takes far less than this from the speed along the ground, in m/s in a second.
const BRAKES_MPS2 := 50.0


func _suite() -> String:
	return "high_throw_test"


# Forwards first: a run that has been further on cannot be taken up again in an earlier park.
func _parts() -> Dictionary:
	return {
		"rows": _rows,
		"park3": _by_itself.bind(3, true),
		"park4": _by_itself.bind(4),
		"long": _reads.bind(4, [LONG]),
		"short": _reads.bind(4, [SHORT]),
		"both": _reads.bind(4, [LONG, SHORT]),
		"continue": _continues.bind(5),
		"park6": _by_itself.bind(6),
		"park5": _by_itself.bind(5),
		"edge": _stays_in,
		"fast": _flies_fast,
	}


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
func _rows() -> void:
	var with: Array = []
	for i in ParkDefs.COUNT:
		if float(ParkDefs.of(i + 1).get("throw_s", 0.0)) > 0.0:
			with.append(i + 1)
	_t.check("the parks that throw are the ones without water on the way out", with == THROWN, str(with))


func _by_itself(stage: int, speaks := false) -> void:
	if not await _throw(stage):
		return
	var label := "park %d, nothing pressed" % stage
	var from: float = _game.player.ball_position().y
	var promised: float = _game.flow.on_the_way_for()
	var kept := _saved()
	_t.check(label + ": the run saved at the throw rises as after a short launch", is_equal_approx(kept.y, UP), "%.2v" % kept)
	var out := await _until_out(stage)
	var whole: float = ParkDefs.of(stage).throw_s
	_t.check(label + ": it takes as long as the park says", out.s > whole - SOONER_S and out.s < whole + SLACK_S, "%.2f of %.1f s" % [out.s, whole])
	_t.check(label + ": and as long as it said at the launch", out.s > promised - SOONER_S and out.s < promised + SLACK_S, "%.2f of %.2f s" % [out.s, promised])
	_t.check(label + ": the ball is not under the height it began at", out.low > from - UNDER_M, "%.1f m under it" % (from - out.low))
	_t.check(label + ": the ball is on the way all along", out.always)
	_t.check(label + ": time runs as ever", out.scale)
	_t.check(label + ": and no longer once it is out", not _game.flow.on_the_way())
	_enters_well(label, stage, out.landed)
	if speaks:
		# The lines look around every LOOK_S.
		await _ticks(ceili(0.1 * _hz) + 1)
		_t.check(label + ": the pilot speaks as the throw begins", out.told < TELLS_S, "%.2f s" % out.told)
		_t.check(label + ": and the words go with it", not _pilot_speaks())


# The pilot has only lines of these lengths left to tell. What begins in the throw can be read before it is over.
func _reads(stage: int, lengths: Array) -> void:
	var label := "park %d, lines of %s words left" % [stage, lengths]
	if not _t.check(label + ": there are such lines", _leaves_to_tell(lengths)):
		return
	if not await _throw(stage):
		return
	var out := await _until_out(stage)
	# The lines look around every LOOK_S.
	await _ticks(ceili(0.1 * _hz) + 1)
	var director: Director = _game.ctx.lines.director
	var spoke: bool = out.told < INF
	var words: int = director.last_pick.row.words if spoke else 0
	var up: float = out.s - out.told if spoke else 0.0
	var needs := Watch.READ_S + Watch.READ_WORD_S * words
	_t.check(label + ": what was said could be read", not spoke or up >= needs, "%d words, up %.2f of %.2f s" % [words, up, needs])
	_t.check(label + ": and counts as heard", not spoke or director.heard.has(director.last_pick.row.id))
	_t.check(label + ": a short one is said, a long one is not", words == (SHORT if SHORT in lengths else 0), "%d words" % words)


# One line of each length is still to be told. All else was told runs ago.
func _leaves_to_tell(lengths: Array) -> bool:
	var left := {}
	var heard := {}
	for row: Dictionary in LineRows.ROWS:
		if row.moment != "own_story":
			continue
		if row.speaker == "sable" and row.words in lengths and not left.has(row.words) and not row.has("needs"):
			left[row.words] = row.id
		else:
			heard[row.id] = 1
	# In this run the long one comes first where both may be said.
	_game.ctx.lines.director.start_run(4, 9, heard)
	return left.size() == lengths.size()


# Park 5 ends not far behind its arches. A fast ball is out of it before the end of the land stops it in the air.
func _stays_in() -> void:
	if not await _throw(5, FAST):
		return
	var promised: float = _game.flow.on_the_way_for()
	var out := await _until_out(5)
	_t.check("a fast ball is out of park 5 sooner than others, and not before it said at the launch", out.s < ParkDefs.of(5).throw_s - 1.0 \
		and out.s >= promised and out.s < promised + SAYS_LESS_S, "%.2f of %.2f s" % [out.s, promised])
	_t.check("a fast ball never stops in the air", out.slowest > ROLLS_MPS, "%.1f m/s at the least" % out.slowest)
	_t.check("and nothing brakes it there", out.brakes < BRAKES_MPS2, "%.0f m/s2" % out.brakes)
	_t.check("and never leaves the land", out.inside)
	_enters_well("a fast ball", 5)


func _flies_fast() -> void:
	if not await _throw(3, FAST):
		return
	await _until_out(3)
	_t.check("the fast ball was thrown fast", _thrown > FAST - SLACK_MPS, "%.1f m/s" % _thrown)
	_enters_well("a fast ball out of park 3", 3)


# The run is left in the air and taken up again.
func _continues(stage: int) -> void:
	if not await _throw(stage):
		return
	await _ticks(_hz)
	_game.flow.show_title()
	_nothing_left("the title in the air")
	_t.check("the run is there to go on with", _game.flow.resume_run())
	await _ticks(3)
	_nothing_left("a run taken up again")
	var entered: Vector3 = _game.run.snapshot_value("entry_velocity")
	_t.check("it goes on in the next park, entered as after a short launch", _game.run.stage == stage + 1 and is_equal_approx(entered.y, UP),
		"park %d, %.2v" % [_game.run.stage, entered])
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
