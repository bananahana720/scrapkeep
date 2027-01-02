extends SceneTree

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/core/line_director.gd")
const Hush := preload("res://src/core/hush.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const ThingRows := preload("res://src/core/thing_rows.gd")

# Who speaks, and when (line_director.gd), with no game around it.
#
#   --plant-saves-moments   a moment passed over is kept for later
#   --plant-never-expires   a moment waits until it can be answered
#   --plant-no-rest         one line follows another at once
#   --plant-forgets         what was said is not remembered
#   --plant-deaf-to-hits    a blow does not hold the line back
#   --plant-loose-draw      ties are settled by chance
#   --plant-answers-back    one answer follows another
#   --plant-drops-farewell  a new park throws away a fallen boss's last word
#   --plant-keeps-farewell  a boss's last word follows the ball from park to park
#   --plant-no-patience     a crew's word runs out during the fight that felled them
#   --plant-spent-patience  a word whose patience a fight used up runs out in the quiet after the first words
#   --plant-no-late-word    after a long quiet a flight or a card still costs a remark its turn
#   --plant-any-late-word   every remark waits for the landing, whatever it is and whatever happens meanwhile
#   --plant-any-thing       a line points at a thing that is not there
#   --plant-any-order       the opening is told in any order
#   --plant-nobody-first    a pilot's first words wait behind a find like any other line
#   --plant-wrong-thing     a shipped line names a thing that stands nowhere
#   --plant-wrong-fact      a shipped line asks for a fact nobody sets
#   --plant-no-marks        marks hold no line back
#   --plant-all-at-once     the evening's lines come in any number and order
#   --plant-any-park        a crew remarks on a choice made where it stands
#   --plant-no-lead         a leading line waits its turn like any other
#   --plant-old-ties        a line changed by the turn is no more specific for it
#   --plant-driver-only     whoever drives may speak at a cage, and a freed pilot may not
#   --plant-rests-at-cage   the rest after a line holds back the freed one too
#   --plant-picks-again     the line said is not the one the cage was told
#   --plant-keeps-waiting   what waited before a scene is said after it
#   --plant-never-ends      a death in mid-scene leaves everybody dumb
#   --plant-no-boss-gap     the boss talks as often as it is hit
#   --plant-late-look       the whole scene is asked for one step after a line may be said
#   --plant-old-count       the count of lines told is taken once and kept
#   --plant-drops-the-beat  a scene's quiet swallows the boss's phase line too

const WhyCallout := preload("res://src/ui/why_callout.gd")
const HZ := [60.0, 90.0, 120.0]
const RUNS := 200
const RUN_S := 900.0
const STEP := 0.5

var _t := T.new("line_director_test")


class SavesMoments extends Director:
	func _pick(scene: Dictionary, alone: Array) -> Dictionary:
		var kept := _waiting.duplicate(true)
		var row := super(scene, alone)
		if not row.is_empty():
			_waiting = kept
			_waiting.erase(row.moment)
			_rest = 0.0
		return row


class LateLook extends Director:
	var _was := {"aloft": true}

	func step(delta: float, scene: Dictionary = {}) -> Dictionary:
		var before := _was
		_was = scene
		return super(delta, before if scene.has("whole") else scene)


class OldCount extends Director:
	var _kept := {}

	func told_of(moment: String, speaker: String) -> int:
		return _kept.get_or_add([moment, speaker], super(moment, speaker))


class NeverExpires extends Director:
	func step(delta: float, scene: Dictionary = {}) -> Dictionary:
		for moment in _waiting:
			_waiting[moment].age = 0.0
		return super(delta, scene)


class NoRest extends Director:
	func _draw_rest(_act: int) -> float:
		return 0.0


class Forgets extends Director:
	func _fits(row: Dictionary, rule: Dictionary, facts: Dictionary, scene: Dictionary) -> bool:
		heard.erase(row.id)
		return super(row, rule, facts, scene)


class DeafToHits extends Director:
	func hit() -> void:
		pass


class LooseDraw extends Director:
	func _ranked(row: Dictionary, moment: String, rule: Dictionary) -> Dictionary:
		var out := super(row, moment, rule)
		out.draw = randi()
		return out


class AnswersBack extends Director:
	func _spent(moment: String, rule: Dictionary, scene: Dictionary) -> bool:
		_answered = false
		return super(moment, rule, scene)


class AnyThing extends Director:
	func _fits(row: Dictionary, rule: Dictionary, facts: Dictionary, scene: Dictionary) -> bool:
		var bare := row.duplicate()
		bare.erase("thing")
		return super(bare, rule, facts, scene)


class AnyOrder extends Director:
	func _in_turn(moment: String, _rule: Dictionary, _scene: Dictionary) -> Array:
		var rows: Array = _rows_by_moment.get(moment, []).duplicate()
		rows.reverse()
		return rows


class NoMarks extends Director:
	func _marked_out(_speaker: String, _family: String) -> bool:
		return false


class AllAtOnce extends Director:
	func _out_of_turn(_asked: String, _facts: Dictionary) -> bool:
		return false


class AnyPark extends Director:
	func _fits(row: Dictionary, rule: Dictionary, facts: Dictionary, scene: Dictionary) -> bool:
		return super(row, rule, facts, scene.merged({"here": []}, true))


class NobodyFirst extends Director:
	func _pick(scene: Dictionary, alone: Array) -> Dictionary:
		return super(scene.merged({"free_first": scene.free}, true), alone)


class NoLead extends Director:
	func _let_lead(_candidates: Array) -> void:
		pass


class OldTies extends Director:
	func _ranked(row: Dictionary, moment: String, rule: Dictionary) -> Dictionary:
		var out := super(row, moment, rule)
		if "after:turn" in String(row.get("family", "")):
			out.specific -= 1
		return out


class DriverOnly extends Director:
	func _fits(row: Dictionary, rule: Dictionary, facts: Dictionary, scene: Dictionary) -> bool:
		var plain := rule.duplicate()
		plain.erase("named_only")
		return super(row, plain, facts, scene)


class RestsAtCage extends Director:
	func _blocker(scene: Dictionary, _past_rest: bool) -> String:
		return super(scene, false)


class PicksAgain extends Director:
	func choose(moment: String, detail: Dictionary, scene: Dictionary) -> Dictionary:
		var row := super(moment, detail, scene)
		if not row.is_empty():
			_waiting[moment].erase("row")
		return row


class KeepsWaiting extends Director:
	func drop_all(_why: String) -> void:
		pass


class NoBossGap extends Director:
	func _spent(moment: String, rule: Dictionary, scene: Dictionary) -> bool:
		_since_boss = INF
		return super(moment, rule, scene)


class NeverEnds extends Hush:
	func end() -> void:
		pass


class DropsTheBeat extends Director:
	func notice(moment: String, detail: Dictionary = {}) -> void:
		if not (quiet.is_valid() and quiet.call()):
			super(moment, detail)


func _initialize() -> void:
	_one_moment_one_line()
	_late_is_gone()
	_a_glance_will_do()
	_told_counts_on()
	_many_runs()
	_same_run_same_lines()
	_specific_and_rested()
	_who_may_speak()
	_cage()
	_boss()
	_arrival()
	_spent_patience()
	_late_words()
	_first_words()
	_farewell()
	_scenes()
	_after_a_scene()
	_gates()
	_turns()
	_why_dropped()
	_jokes_and_things()
	_marks()
	_turn()
	_changed_for_good()
	_on_the_ride()
	_evenings()
	_opening()
	_first_call()
	_facts()
	_shipped_rows()
	quit(_t.verdict())


class DropsFarewell extends Director:
	func enter_place() -> void:
		super()
		_waiting.clear()


class KeepsFarewell extends Director:
	func enter_place() -> void:
		for moment in _waiting:
			_waiting[moment].erase("carried")
		super()


class NoPatience extends Director:
	func _held_back(_moment: String, _scene: Dictionary) -> bool:
		return false


class SpentPatience extends Director:
	func _first_words_hold(_moment: String) -> bool:
		return false

	func _held_back(moment: String, scene: Dictionary) -> bool:
		return super(moment, scene) or _since_said < _quiet_after_last() \
			and float(_waiting[moment].held) < float(_row_of(moment).get("patient", 0.0))


class NoLateWord extends Director:
	func _long_quiet() -> bool:
		return false


class AnyLateWord extends Director:
	func _waits_for_landing(moment: String) -> bool:
		var kept: Dictionary = _waiting[moment]
		return kept["why"] in ["air", "screen"]

	func _overtaken(_moment: String, _scene: Dictionary) -> bool:
		return false


func _director(rows: Array, seed_of_run := 7, heard := {}, run_no := 1) -> Director:
	var script = Director
	var plants := {"--plant-late-look": LateLook, "--plant-old-count": OldCount, "--plant-saves-moments": SavesMoments, "--plant-never-expires": NeverExpires,
		"--plant-no-rest": NoRest, "--plant-forgets": Forgets, "--plant-deaf-to-hits": DeafToHits,
		"--plant-loose-draw": LooseDraw, "--plant-answers-back": AnswersBack, "--plant-any-thing": AnyThing,
		"--plant-any-order": AnyOrder, "--plant-nobody-first": NobodyFirst, "--plant-no-marks": NoMarks, "--plant-all-at-once": AllAtOnce,
		"--plant-any-park": AnyPark, "--plant-no-lead": NoLead, "--plant-old-ties": OldTies,
		"--plant-driver-only": DriverOnly, "--plant-rests-at-cage": RestsAtCage,
		"--plant-picks-again": PicksAgain, "--plant-no-patience": NoPatience, "--plant-spent-patience": SpentPatience,
		"--plant-no-late-word": NoLateWord, "--plant-any-late-word": AnyLateWord, "--plant-drops-farewell": DropsFarewell,
		"--plant-keeps-farewell": KeepsFarewell, "--plant-keeps-waiting": KeepsWaiting, "--plant-no-boss-gap": NoBossGap, "--plant-drops-the-beat": DropsTheBeat}
	for plant in plants:
		if T.plant_active(plant):
			script = plants[plant]
	var director: Director = script.new(rows)
	director.start_run(seed_of_run, run_no, heard.duplicate())
	return director


static func _row(id: String, moment: String, speaker := "moss", extra := {}) -> Dictionary:
	var row := {"id": id, "speaker": speaker, "moment": moment, "text": "Line.", "words": 1}
	row.merge(extra, true)
	return row


static func _scene(extra := {}) -> Dictionary:
	var scene := {"free": true, "free_fight": true, "free_urgent": true, "free_first": true, "machines": [], "speaking": false, "fighting": false, "aloft": false,
		"act": 1, "pilot": "sable", "pilot_runs": 1, "crew": "pump_crew", "boss": "",
		"place": "park_dam", "facts": {}}
	scene.merge(extra, true)
	return scene


# Steps for `seconds` and returns every row said, in order.
func _play(director: Director, seconds: float, scene := _scene(), delta := 0.1) -> Array:
	var said: Array = []
	for i in int(round(seconds / delta)):
		var row := director.step(delta, scene)
		if not row.is_empty():
			said.append(row.id)
	return said


func _one_moment_one_line() -> void:
	var director := _director([_row("a", "flight_long"), _row("b", "near_miss")])
	director.notice("flight_long")
	director.notice("near_miss")
	var said := _play(director, 0.1)
	_t.eq("two moments in one frame give one line", said, ["a"])
	said = _play(director, 120.0)
	_t.eq("the one passed over is never said later", said, [])


# A glance is enough until a line may be said. The whole scene is asked for in that step, not one later.
func _a_glance_will_do() -> void:
	for hz in HZ:
		var asked: Array[int] = []
		var steps: Array[int] = [0]
		var director := _director([_row("a", "flight_long")])
		var whole := func() -> Dictionary:
			asked.append(steps[0])
			return _scene()
		director.notice("flight_long")
		var said := {}
		for air: bool in [true, false]:
			for i in int(hz * 0.5):
				steps[0] += 1
				if not director.step(1.0 / hz, {"speaking": false, "fighting": false, "aloft": air, "pilot": "sable", "whole": whole}).is_empty():
					said[steps[0]] = true
		var lands := int(hz * 0.5) + 1
		_t.eq("nobody looks round while no line may be said at %d Hz" % int(hz), asked, [lands] as Array[int])
		_t.eq("and the line comes in the very step it may at %d Hz" % int(hz), said.keys(), [lands])


func _late_is_gone() -> void:
	for hz in HZ:
		var director := _director([_row("a", "flight_long")])
		var let_go: Array = []
		director.dropped.connect(func(moment: String, why: String) -> void: let_go.append("%s: %s" % [moment, why]))
		director.notice("flight_long")
		var said := _play(director, 3.0, _scene({"aloft": true}), 1.0 / hz)
		said.append_array(_play(director, 60.0, _scene(), 1.0 / hz))
		_t.eq("a line that waited too long is dropped at %d Hz" % int(hz), said, [])
		_t.eq("and it says why at %d Hz" % int(hz), let_go, ["flight_long: air"])
		director.notice("flight_long")
		said = _play(director, 1.5, _scene({"aloft": true}), 1.0 / hz)
		said.append_array(_play(director, 0.2, _scene(), 1.0 / hz))
		_t.eq("a moment still fresh is answered on landing at %d Hz" % int(hz), said, ["a"])


# The count of what a speaker has said goes on with every line, back with one cut, and to another run's with that run.
func _told_counts_on() -> void:
	var director := _director([_row("a", "flight_long"), _row("b", "flight_long")])
	var speaker := String(_row("a", "flight_long").speaker)
	var counts := [director.told_of("flight_long", speaker)]
	director.notice("flight_long")
	_play(director, 0.1)
	counts.append(director.told_of("flight_long", speaker))
	director.cut()
	counts.append(director.told_of("flight_long", speaker))
	director.start_run(1, 5, {"a": 1, "b": 2})
	counts.append(director.told_of("flight_long", speaker))
	_t.eq("the count of lines told follows each change", counts, [0, 1, 0, 2])


func _many_runs() -> void:
	var rows: Array = []
	var moments := ["flight_long", "near_miss", "quiet_long", "low_health"]
	for moment in moments:
		for i in 40:
			rows.append(_row("%s.%d" % [moment, i], moment))
	var repeats := 0
	var soon_after_hit := 0
	var gaps: Array[float] = []
	var shortest := INF
	for run in RUNS:
		var rng := RandomNumberGenerator.new()
		rng.seed = run
		var director := _director(rows, run)
		var said := {}
		var last_line := -INF
		var last_hit := -INF
		var clock := 0.0
		while clock < RUN_S:
			clock += STEP
			if rng.randf() < STEP / 20.0:
				director.hit()
				last_hit = clock - STEP
				director.notice("low_health")
			if rng.randf() < STEP / 8.0:
				director.notice(moments[rng.randi_range(0, 2)])
			var row := director.step(STEP, _scene({"act": 1 + int(clock / (RUN_S / 3.0))}))
			if row.is_empty():
				continue
			if said.has(row.id):
				repeats += 1
			said[row.id] = true
			if clock - last_hit < Director.HIT_QUIET:
				soon_after_hit += 1
			if last_line > -INF:
				gaps.append(clock - last_line)
				shortest = minf(shortest, clock - last_line)
			last_line = clock
	var total := 0.0
	for gap in gaps:
		total += gap
	var mean := total / maxf(1.0, gaps.size())
	_t.eq("%d runs: no line twice in a run" % RUNS, repeats, 0)
	_t.eq("%d runs: no line within a second of a hit" % RUNS, soon_after_hit, 0)
	_t.check("%d runs: an average rest of 30 to 60 s" % RUNS, mean >= 30.0 and mean <= 60.0, "%.1f s over %d gaps" % [mean, gaps.size()])
	_t.check("%d runs: never under 30 s of rest" % RUNS, shortest >= Director.REST_MIN, "%.1f s" % shortest)


func _same_run_same_lines() -> void:
	var rows: Array = []
	for i in 12:
		rows.append(_row("near.%d" % i, "quiet_long"))
	var lines := func(seed_of_run: int) -> Array:
		var director := _director(rows, seed_of_run)
		var said: Array = []
		for i in 6:
			director.notice("quiet_long")
			said.append_array(_play(director, 90.0))
		return said
	_t.eq("the same run number gives the same lines", lines.call(41), lines.call(41))
	var differ := false
	for seed_of_run in [42, 43, 44, 45]:
		differ = differ or lines.call(seed_of_run) != lines.call(41)
	_t.check("another run number gives other lines", differ)


func _specific_and_rested() -> void:
	var rows := [_row("plain", "same_hole"), _row("third", "same_hole", "moss", {"needs": ["count>=3"]})]
	var director := _director(rows)
	director.notice("same_hole", {"count": 3})
	_t.eq("the line that needs more wins", _play(director, 0.1), ["third"])
	director = _director(rows)
	director.notice("same_hole", {"count": 2})
	_t.eq("a need that is not met shuts its line out", _play(director, 0.1), ["plain"])

	rows = [_row("old", "near_miss"), _row("new", "near_miss")]
	director = _director(rows, 7, {"old": 2, "new": 4}, 6)
	director.notice("near_miss")
	_t.eq("a rested line comes before one still resting", _play(director, 0.1), ["old"])
	director = _director(rows, 7, {"old": 5, "new": 5}, 6)
	director.notice("near_miss")
	var resting := _play(director, 0.1).size()
	rows = [_row("plain", "same_hole"), _row("third", "same_hole", "moss", {"needs": ["count>=3"]})]
	director = _director(rows, 7, {"plain": 4, "third": 5}, 6)
	director.notice("same_hole", {"count": 3})
	_t.eq("a resting line comes when nothing else fits, the one heard longest ago first",
			[resting, _play(director, 0.1)], [1, ["plain"]])

	rows = [_row("first", "back_again"), _row("second", "back_again", "moss", {"follows": "first"})]
	director = _director(rows)
	director.notice("back_again")
	_t.eq("a line that follows waits for the run after", _play(director, 0.1), ["first"])
	director = _director(rows, 7, {"first": 1}, 2)
	director.notice("back_again")
	_t.eq("and then it is the more specific one", _play(director, 0.1), ["second"])


func _who_may_speak() -> void:
	var said := func(row: Dictionary, moment: String, scene: Dictionary) -> int:
		var director := _director([row])
		director.notice(moment)
		return _play(director, 0.2, scene).size()
	var sable := _row("s", "flight_long", "sable")
	_t.eq("a pilot speaks from the ball", said.call(sable, "flight_long", _scene()), 1)
	_t.eq("and from nowhere else", said.call(sable, "flight_long", _scene({"pilot": "kest"})), 0)
	var crew := _row("c", "flight_long", "flume_crew")
	_t.eq("a crew speaks only in its own park", said.call(crew, "flight_long", _scene()), 0)
	_t.eq("and there it does", said.call(crew, "flight_long", _scene({"crew": "flume_crew"})), 1)
	_t.eq("no pilot talks in a fight", said.call(sable, "flight_long", _scene({"fighting": true})), 0)
	_t.eq("a boss does", said.call(_row("b", "boss_beat", "brindle"), "boss_beat", _scene({"fighting": true, "boss": "brindle"})), 1)
	_t.eq("low health speaks in a fight", said.call(_row("m", "low_health"), "low_health", _scene({"fighting": true})), 1)
	_t.eq("a quiet stretch takes a long line",
		said.call(_row("l", "quiet_long", "moss", {"words": 12}), "quiet_long", _scene()), 1)
	_t.eq("something that just happened takes eight words",
		said.call(_row("l", "flight_long", "moss", {"words": 9}), "flight_long", _scene()), 0)
	_t.eq("Brindle is heard where his thing stands",
		said.call(_row("b", "quiet_long", "brindle", {"thing": "pylon"}), "quiet_long", _scene({"place": "park_flume"})), 1)
	_t.eq("and otherwise only in his fight",
		said.call(_row("b", "quiet_long", "brindle"), "quiet_long", _scene()), 0)
	var bell := _row("g", "gave_away", "flume_crew", {"needs": ["bell_rung"]})
	var rung := _scene({"crew": "flume_crew", "facts": {"bell_rung": true}})
	_t.eq("a crew speaks of a choice from another park", said.call(bell, "gave_away", rung), 1)
	_t.eq("not of one made here", said.call(bell, "gave_away", rung.merged({"here": ["bell_rung"]}, true)), 0)
	_t.eq("Moss may", said.call(_row("m", "gave_away", "moss", {"needs": ["bell_rung"]}), "gave_away",
		rung.merged({"here": ["bell_rung"]}, true)), 1)
	_t.eq("a line for another act stays out", said.call(_row("a", "quiet_long", "moss", {"act": [2]}), "quiet_long", _scene()), 0)


# Whoever is let out of a cage speaks, though somebody else drives, and nobody else does.
func _cage() -> void:
	var rows := [_row("any", "cage_thanks", "rivet", {"needs": ["by=rivet"]}),
		_row("to_tarn", "cage_thanks", "rivet", {"needs": ["by=rivet"], "pilot": "tarn"}),
		_row("judge", "cage_thanks", "dam_judge"), _row("other", "near_miss")]
	var said_to := func(pilot: String, by: String) -> Array:
		var director := _director(rows)
		director.notice("cage_thanks", {"by": by})
		return _play(director, 0.2, _scene({"pilot": pilot}))
	_t.eq("the freed one has a line for this driver", said_to.call("tarn", "rivet"), ["to_tarn"])
	_t.eq("and one for any other", said_to.call("cannon", "rivet"), ["any"])
	_t.eq("a neighbour's cage is the neighbour's", said_to.call("rivet", "dam_judge"), ["judge"])
	_t.eq("and nobody speaks for one with no line", said_to.call("rivet", "rope_hand"), [])

	var director := _director(rows)
	director.spoke()
	director.notice("cage_thanks", {"by": "rivet"})
	_t.eq("a cage is not held back by the rest", _play(director, 0.1), ["any"])
	director = _director(rows)
	director.notice("cage_thanks", {"by": "rivet"})
	director.notice("near_miss")
	var busy := _play(director, 5.5, _scene({"speaking": true}))
	busy.append_array(_play(director, 0.2))
	_t.eq("it waits out the cutaway and nothing else comes with it", busy, ["any"])

	director = _director(rows + [_row("later", "cage_thanks", "dam_judge", {"needs": ["runs>=1"]})])
	var told := director.choose("cage_thanks", {"by": "dam_judge"}, _scene({"speaking": true, "facts": {"runs": 0}}))
	_t.eq("the cage is told its line at once", told.get("id", ""), "judge")
	_t.eq("and that line is the one said", _play(director, 0.2, _scene({"facts": {"runs": 3}})), ["judge"])
	_t.eq("a cage with no line is told so", director.choose("cage_thanks", {"by": "rope_hand"}, _scene()), {})
	_t.check("and nothing waits for it", not director.waiting())


# A boss speaks in its fight, does not sit out the rest, and leaves 20 s between its lines.
func _boss() -> void:
	var rows := [_row("beat", "boss_beat", "waking", {"needs": ["phase=2"]}),
		_row("hit", "boss_cue", "waking", {"needs": ["phase=1", "what=hit_big"]}),
		_row("any", "boss_cue", "waking", {"needs": ["phase=1"]}),
		_row("missed", "boss_cue", "waking", {"needs": ["phase=1", "what=missed"]}),
		_row("crew", "near_miss")]
	var fight := _scene({"boss": "waking", "fighting": true, "free": false, "free_fight": false})
	var hit := {"who": "waking", "what": "hit_big", "phase": 1}
	var director := _director(rows)
	director.spoke()
	director.notice("boss_cue", hit)
	_t.eq("a cue is answered in a fight, rest or no rest", _play(director, 0.1, fight), ["hit"])
	director.notice("boss_cue", hit)
	director.notice("boss_beat", {"phase": 2})
	_t.eq("a second line of the boss waits out its gap, of either kind", _play(director, 19.0, fight), [])
	_play(director, 2.0, fight)
	director.notice("boss_cue", hit)
	_t.eq("and after it a cue may be any of its phase", _play(director, 0.1, fight), ["any"])
	director.notice("near_miss")
	_t.eq("nobody else skips the rest for it", _play(director, 2.0), [])
	director = _director(rows)
	director.notice("boss_cue", {"who": "waking", "what": "missed", "phase": 2})
	director.notice("boss_beat", {"phase": 2})
	_t.eq("the phase line comes before a cue", _play(director, 0.1, fight), ["beat"])
	director = _director(rows)
	director.notice("boss_cue", hit)
	var late := _play(director, 1.7, fight.merged({"speaking": true}, true))
	late.append_array(_play(director, 0.2, fight))
	_t.eq("a cue a second and a half late is gone", late, [])
	director = _director([_row("beat", "boss_beat", "waking", {"needs": ["phase=3"]})])
	director.notice("boss_cue", {"who": "waking", "what": "piece_off", "phase": 3})
	_t.eq("a cue may use a line that needs nothing but the phase", _play(director, 0.1, fight), ["beat"])


# A park's first seconds: its gate has spoken, and the crew just passed goes before the opening.
func _arrival() -> void:
	var rows := [_row("open", "opening", "sable"), _row("down", "crew_brought_down")]
	var scene := _scene({"pilot": "sable"})
	var director := _director(rows)
	director.enter_place()
	director.notice("opening")
	var said: Array = []
	for i in 140:
		director.notice("opening")
		said.append_array(_play(director, 0.1, scene))
	_t.eq("the opening keeps off the gate's line", said, [])
	_t.eq("and comes soon after", _play(director, 1.5, scene), ["open"])
	director = _director(rows)
	director.enter_place()
	_play(director, 7.0, scene)
	director.notice("crew_brought_down")
	_play(director, 16.0, _scene({"pilot": "sable", "fighting": true}))
	_t.check("a crew's word is not let go for the fight that felled them", director.is_waiting("crew_brought_down"))
	said = []
	for i in 20:
		director.notice("opening")
		said.append_array(_play(director, 0.1, scene))
	_t.eq("the opening is heard before it", said, ["open"])
	@warning_ignore("return_value_discarded")
	_t.eq("which leaves the opening its quiet", _play(director, 13.0, scene), [])
	_t.eq("and then does not sit out the whole rest", _play(director, 3.0, scene), ["down"])
	director = _director(rows)
	director.enter_place()
	_play(director, 20.0, scene)
	director.notice("crew_brought_down")
	_t.eq("an opening that is not ready is waited for a while", _play(director, 40.0, scene), [])
	_t.eq("but not for ever", _play(director, 8.0, scene), ["down"])
	director = _director([_row("morning", "first_words"), _row("open", "opening", "sable")])
	director.enter_place()
	said = []
	director.notice("first_words")
	for i in 170:
		director.notice("opening")
		said.append_array(_play(director, 0.1, scene))
	_t.eq("a greeting stands back for an opening that is owed", said, ["open"])
	director = _director([_row("morning", "first_words"), _row("down", "crew_brought_down")])
	director.enter_place()
	director.notice("first_words")
	_play(director, 9.0, scene)
	director.notice("crew_brought_down")
	_t.eq("and for what the ball just did", _play(director, 8.0, scene), ["down"])
	var hints := [_row("plain", "warden_dry", "pump_crew"), _row("sly", "warden_dry", "pump_crew"), _row("sly2", "warden_dry", "pump_crew")]
	for seed_of_run in 20:
		director = _director(hints, seed_of_run)
		director.notice("warden_dry")
		_t.eq("the plainest hint is heard first (run seed %d)" % seed_of_run, _play(director, 0.1, scene), ["plain"])


# A fight longer than a crew's whole patience, then the pilot's first words: the quiet after those costs the crew nothing.
@warning_ignore_start("return_value_discarded")
func _spent_patience() -> void:
	var scene := _scene()
	for free: bool in [true, false]:
		var director := _director([_row("open", "opening", "sable"), _row("down", "crew_brought_down")])
		director.enter_place()
		director.notice("crew_brought_down")
		_play(director, 53.0, _scene({"fighting": true}))
		director.notice("opening")
		_t.eq("after a long fight the first words come first", _play(director, 0.1, scene), ["open"])
		_t.eq("their quiet stays empty", _play(director, 14.0, scene), [])
		if free:
			_t.eq("and the crew's word still comes after it", _play(director, 3.0, scene), ["down"])
			continue
		var taken := _scene({"free": false, "free_fight": false, "free_urgent": false, "free_first": false})
		_play(director, 11.0, taken)
		_t.check("with the screen taken it waits its usual time from there", director.is_waiting("crew_brought_down"))
		_play(director, 3.0, taken)
		_t.check("and is then let go", not director.is_waiting("crew_brought_down"))
@warning_ignore_restore("return_value_discarded")


# After a long quiet a remark that stays true waits for the landing or for a card to go, a few seconds and no more.
@warning_ignore_start("return_value_discarded")
func _late_words() -> void:
	_t.eq("a fight dies away as long as the screen counts it", Director.FIGHT_LULL, WhyCallout.CALM_SECONDS)
	var air := {"aloft": true}
	var card := {"free": false, "free_fight": false, "free_urgent": false, "free_marks": false}
	_t.eq("after a long quiet a remark waits for the landing", _after_a_wait("fight_over", 50.0, [[7.0, air]]), ["late"])
	_t.eq("and for a card to go", _after_a_wait("fight_over", 50.0, [[7.0, card]]), ["late"])
	_t.eq("but no longer than a few seconds", _after_a_wait("fight_over", 50.0, [[9.0, air]]), [])
	_t.eq("not when somebody spoke a shorter while ago", _after_a_wait("fight_over", 40.0, [[4.0, air]]), [])
	_t.eq("not when nobody has spoken in this run", _after_a_wait("fight_over", 50.0, [[4.0, air]], false), [])
	_t.eq("not a remark that is soon no longer true", _after_a_wait("crew_rammed", 50.0, [[5.0, air]]), [])
	_t.eq("nor one of a flight that another has followed", _after_a_wait("flight_long", 50.0, [[5.0, air]]), [])
	_t.eq("nor one to an attack that is long over", _after_a_wait("near_miss", 50.0, [[5.0, air]]), [])
	var bout_ends := {"aloft": true, "fighting": true}
	_t.eq("the end of the fight it is about does not stop it", _after_a_wait("fight_over", 50.0, [[2.0, bout_ends], [3.0, air]]), ["late"])
	_t.eq("but one that goes on does", _after_a_wait("fight_over", 50.0, [[5.0, bout_ends]]), [])
	_t.eq("and the next one too", _after_a_wait("fight_over", 50.0, [[1.0, bout_ends], [2.0, air], [0.3, bout_ends]]), [])
	_t.eq("not once a fight has begun", _after_a_wait("fight_over", 50.0, [[5.0, air], [0.3, {"aloft": true, "fighting": true}]]), [])
	_t.eq("not once the ball was hit", _after_a_wait("fight_over", 50.0, [[5.0, air], [0.3, air]], true, true), [])
	var bout := {"aloft": true, "fighting": true, "boss": "brindle"}
	_t.eq("a boss's own line waits in its fight too", _after_a_wait("boss_beat", 50.0, [[16.0, bout]], true, false, "brindle"), ["late"])

	var director := _director([_row("one", "near_miss"), _row("two", "flight_long")])
	director.notice("near_miss")
	var said := _play(director, 60.0)
	director.notice("flight_long")
	said.append_array(_play(director, 0.1))
	_t.eq("after a long quiet an answer may follow an answer", said, ["one", "two"])
@warning_ignore_restore("return_value_discarded")


# What is said of one moment that comes after `quiet_s` without a word. `parts` are what the ball goes through meanwhile,
# as [seconds, scene], a blow after the first of them if `blow`; then it has landed and the screen is free.
func _after_a_wait(moment: String, quiet_s: float, parts: Array, spoken := true, blow := false, speaker := "moss") -> Array:
	var director := _director([_row("late", moment, speaker)])
	if spoken:
		director.spoke(1, 1.0)
	var said := _play(director, quiet_s)
	director.notice(moment)
	var landed := _scene({"free_marks": true, "boss": speaker if speaker in Director.BOSSES else ""})
	for i: int in parts.size():
		var part: Array = parts[i]
		var seconds: float = part[0]
		var meanwhile: Dictionary = part[1]
		if blow and i == 1:
			director.hit()
		said.append_array(_play(director, seconds, landed.merged(meanwhile, true)))
	said.append_array(_play(director, 1.5, landed))
	return said


# Owed first words that are still waiting keep a remark back, and say when they are next.
func _first_words() -> void:
	var director := _director([_row("open", "opening", "sable"), _row("far", "flight_long")])
	var let_go: Array = []
	@warning_ignore("return_value_discarded")
	director.dropped.connect(func(moment: String, why: String) -> void: let_go.append("%s: %s" % [moment, why]))
	director.enter_place()
	@warning_ignore("return_value_discarded")
	_play(director, 11.0)
	director.notice("opening")
	director.notice("flight_long")
	@warning_ignore("return_value_discarded")
	_t.check("first words are not next before their time", not director.first_words_next(_scene()))
	@warning_ignore("return_value_discarded")
	_t.eq("a remark is not said ahead of waiting first words", _play(director, 3.0), [])
	@warning_ignore("return_value_discarded")
	_t.check("and it was held for the opening", "flight_long: opening" in let_go, str(let_go))
	@warning_ignore("return_value_discarded")
	_play(director, 6.0)
	@warning_ignore("return_value_discarded")
	_t.check("first words are not next when none wait", not director.first_words_next(_scene()))
	director.notice("opening")
	@warning_ignore("return_value_discarded")
	_t.check("waiting first words are next once their time has come", director.first_words_next(_scene()))
	director.quiet = func() -> bool: return true
	@warning_ignore("return_value_discarded")
	_t.check("but not in a hush", not director.first_words_next(_scene()))
	director.quiet = Callable()
	director.spoke()
	@warning_ignore("return_value_discarded")
	_t.check("nor in the rest after other words", not director.first_words_next(_scene()))

	# Only a pilot's very first words, and only where they fit, are waited for.
	var first := _row("open", "opening", "sable", {"act": [1], "needs": ["pilot_runs=0"]})
	var later := _row("open2", "opening", "sable", {"act": [1], "needs": ["pilot_runs=0"]})
	var fresh := _scene({"facts": {"pilot_runs": 0}})
	director = _director([first, later], 7, {"open": 1})
	director.enter_place()
	@warning_ignore("return_value_discarded")
	_play(director, 16.0, fresh)
	director.notice("opening")
	@warning_ignore("return_value_discarded")
	_t.check("a second opening line is not first words", not director.first_words_next(fresh))
	var again := _scene({"pilot_runs": 1, "facts": {"pilot_runs": 1}})
	director = _director([first, later], 7, {"open": 1}, 2)
	director.enter_place()
	@warning_ignore("return_value_discarded")
	_play(director, 16.0, again)
	director.notice("opening")
	@warning_ignore("return_value_discarded")
	_t.check("nor is it in a later run", not director.first_words_next(again))
	var far_off := _scene({"act": 2, "facts": {"pilot_runs": 0}})
	director = _director([first, _row("far", "flight_long")])
	director.enter_place()
	@warning_ignore("return_value_discarded")
	_play(director, 16.0, far_off)
	director.notice("opening")
	director.notice("flight_long")
	@warning_ignore("return_value_discarded")
	_t.check("words for another act are not next", not director.first_words_next(far_off))
	@warning_ignore("return_value_discarded")
	_t.eq("and they hold no remark back", _play(director, 0.1, far_off), ["far"])
	director = _director([first, later])
	director.enter_place()
	@warning_ignore("return_value_discarded")
	_play(director, 16.0, fresh)
	director.notice("opening")
	@warning_ignore("return_value_discarded")
	_t.check("first words that fit are next", director.first_words_next(fresh))

# A boss's last word is chosen in its arena and said in the next park.
func _farewell() -> void:
	var rows := [_row("bye", "boss_beat", "brindle", {"needs": ["phase=defeat"], "act": [1], "place": "park_slag_bowl"})]
	var director := _director(rows)
	var arena := _scene({"boss": "brindle", "place": "park_slag_bowl"})
	_t.eq("a boss's last word is chosen as it falls",
		director.choose("boss_farewell", {"phase": "defeat"}, arena).get("id", ""), "bye")
	director.enter_place()
	var next := _scene({"act": 2, "place": "park_pit"})
	_t.eq("it keeps off the next park's gate", _play(director, 9.0, next), [])
	_t.eq("and is heard there", _play(director, 3.0, next), ["bye"])
	director = _director(rows)
	director.choose("boss_farewell", {"phase": "defeat"}, arena)
	director.enter_place()
	director.enter_place()
	_t.eq("it does not follow into a second park", _play(director, 20.0, next), [])
	director = _director(rows)
	director.choose("boss_farewell", {"phase": "defeat"}, arena)
	director.enter_place()
	_play(director, 91.0, _scene({"act": 2, "place": "park_pit", "speaking": true}))
	_t.eq("and is let go when the park has no room for it in a minute and a half", _play(director, 20.0, next), [])
	director = _director(rows)
	_t.eq("a boss with no last word leaves nothing waiting",
		director.choose("boss_farewell", {"phase": "defeat"}, _scene({"boss": "waking", "act": 2})), {})


# Everybody quiet for a scene (hush.gd), with the chooser as moment_watch.gd ties them.
func _scenes() -> void:
	for hz in HZ:
		var delta: float = 1.0 / hz
		var events := GameEvents.new()
		var quiet: Hush = NeverEnds.new() if T.plant_active("--plant-never-ends") else Hush.new()
		quiet.setup(events)
		var director := _director([_row("a", "flight_long"), _row("b", "near_miss"), _row("cue", "boss_cue", "waking")])
		director.quiet = quiet.hushed
		quiet.began.connect(func(): director.drop_all("hush"))
		var play := func(seconds: float, scene: Dictionary) -> Array:
			var said: Array = []
			for i in int(round(seconds / delta)):
				quiet.step(delta)
				said.append_array(_play(director, delta, scene, delta))
			return said
		director.notice("flight_long")
		play.call(0.5, _scene({"aloft": true}))
		events.quiet_scene.emit(true)
		var said: Array = play.call(0.2, _scene())
		director.notice("near_miss")
		var arena := _scene({"boss": "waking", "fighting": true})
		director.notice("boss_cue", {"who": "waking", "what": "missed"})
		said.append_array(play.call(30.0, arena))
		_t.eq("nothing sounds while a scene lasts at %d Hz" % int(hz), said, [])
		events.quiet_scene.emit(false)
		said = play.call(3.8, _scene())
		director.notice("near_miss")
		said.append_array(play.call(1.2, _scene()))
		_t.eq("nor for four seconds after it at %d Hz" % int(hz), said, [])
		director.notice("near_miss")
		_t.eq("and five after it somebody speaks at %d Hz" % int(hz), play.call(0.2, _scene()), ["b"])
		quiet.hush(10.0)
		quiet.hush(2.0)
		play.call(9.8, _scene())
		var held := quiet.hushed()
		play.call(0.4, _scene())
		_t.eq("asked twice, the later end holds at %d Hz" % int(hz), [held, quiet.hushed()], [true, false])
		for start in [func(): events.run_ended.emit(false), func(): events.run_started.emit("sable"),
				func(): events.stage_entered.emit(1, true), func(): events.stage_content_cleared.emit("arena_retry")]:
			events.quiet_scene.emit(true)
			start.call()
			_t.check("a new start ends a scene at %d Hz" % int(hz), not quiet.hushed())
		quiet.free()
		events.free()


# A boss's phase line that comes in a scene's quiet is held and said once after it; its cues go.
func _after_a_scene() -> void:
	var rows := [_row("beat", "boss_beat", "waking", {"needs": ["phase=4"]}), _row("cue", "boss_cue", "waking", {"needs": ["phase=4"]})]
	var arena := _scene({"boss": "waking", "fighting": true})
	for hz in HZ:
		var delta: float = 1.0 / hz
		for late in [false, true]:
			var events := GameEvents.new()
			var quiet := Hush.new()
			quiet.setup(events)
			var director := _director(rows)
			director.quiet = quiet.hushed
			quiet.began.connect(func(): director.drop_all("hush"))
			var play := func(seconds: float) -> Array:
				var said: Array = []
				for i in int(round(seconds / delta)):
					quiet.step(delta)
					said.append_array(_play(director, delta, arena, delta))
				return said
			var send := func():
				director.notice("boss_beat", {"phase": 4})
				director.notice("boss_cue", {"who": "waking", "what": "hit_big", "phase": 4})
			events.quiet_scene.emit(true)
			var said: Array = []
			if not late:
				send.call()
				said = play.call(20.0)
			events.quiet_scene.emit(false)
			if late:
				said = play.call(1.0)
				send.call()
			said.append_array(play.call(2.9 if late else 3.9))
			var when := "1 s after a scene" if late else "in mid-scene"
			_t.eq("nothing of the boss's sounds in the quiet, sent %s, %d Hz" % [when, int(hz)], said, [])
			_t.eq("the phase line comes once after it, sent %s, %d Hz" % [when, int(hz)], play.call(30.0), ["beat"])
			events.quiet_scene.emit(true)
			director.notice("boss_beat", {"phase": 4})
			director.drop_held("left")
			events.quiet_scene.emit(false)
			_t.eq("and a retry lets a held one go, sent %s, %d Hz" % [when, int(hz)], play.call(10.0), [])
			quiet.free()
			events.free()


func _gates() -> void:
	var rows := [_row("a", "near_miss"), _row("b", "near_miss"), _row("c", "near_miss")]
	var director := _director(rows)
	director.hit()
	director.notice("near_miss")
	_t.eq("nothing in the second after a hit", _play(director, 0.9), [])
	director = _director(rows)
	director.enter_place()
	director.notice("near_miss")
	_t.eq("nothing in the first ten seconds of a park", _play(director, 9.9), [])
	director = _director(rows)
	director.notice("near_miss")
	_t.eq("nothing over somebody else", _play(director, 0.2, _scene({"speaking": true})), [])
	director = _director(rows)
	director.spoke()
	director.notice("near_miss")
	_t.eq("another voice starts the rest too", _play(director, 1.0), [])

	director = _director(rows + [_row("still", "quiet_long")])
	director.notice("near_miss")
	var said := _play(director, 0.1)
	_play(director, 45.0)
	director.notice("quiet_long")
	_play(director, 0.1)
	_play(director, 5.0)
	director.notice("near_miss")
	said.append_array(_play(director, 0.1))
	_t.eq("one near miss a minute", said.size(), 1)
	_play(director, 45.0)
	director.notice("near_miss")
	_t.eq("and one after it", _play(director, 0.1).size(), 1)

	var low := [_row("x", "low_health"), _row("y", "low_health")]
	director = _director(low)
	director.notice("low_health")
	said = _play(director, 0.1)
	_play(director, 100.0)
	director.notice("low_health")
	said.append_array(_play(director, 0.1))
	_t.eq("low health once an act", said.size(), 1)
	director.notice("low_health")
	_t.eq("and again in the next", _play(director, 0.1, _scene({"act": 2})).size(), 1)

	var gap := func(act: int) -> float:
		var d := _director([_row("q1", "quiet_long"), _row("q2", "quiet_long")])
		d.notice("quiet_long")
		_play(d, 0.1, _scene({"act": act}))
		var waited := 0.0
		while waited < 200.0:
			waited += 0.5
			d.notice("quiet_long")
			if not d.step(0.5, _scene({"act": act})).is_empty():
				break
		return waited
	_t.check("the rest is doubled in the fourth act", gap.call(4) >= 60.0 and gap.call(1) <= 46.0,
		"%.1f s and %.1f s" % [gap.call(4), gap.call(1)])

	director = _director(rows)
	_t.check("a sound may come", director.claim_sound(false))
	director.step(3.9)
	_t.check("not another within four seconds", not director.claim_sound(false))
	director.step(0.2)
	_t.check("none while somebody speaks", not director.claim_sound(true))
	_t.check("then one again", director.claim_sound(false))


# Two answers to what the player did do not follow each other, unless nobody has said anything else for long.
func _turns() -> void:
	var director := _director([_row("a", "near_miss"), _row("b", "flight_long"), _row("low", "low_health")])
	director.notice("near_miss")
	var said := _play(director, 0.1)
	_play(director, 44.0)
	director.notice("flight_long")
	said.append_array(_play(director, 0.1))
	_t.eq("an answer is not followed by an answer", said, ["a"])
	director.notice("low_health")
	_t.eq("but a warning is", _play(director, 0.1), ["low"])
	_play(director, 90.0)
	director.notice("flight_long")
	_t.eq("and after it an answer may come again", _play(director, 0.1), ["b"])


# A moment that was not looked at because another had the turn says why, not that it was never tried.
func _why_dropped() -> void:
	var let_go: Array = []
	var note := func(moment: String, why: String): let_go.append("%s: %s" % [moment, why])
	# The crew's word needs a shorter quiet than the rest, so past it the crew alone is tried.
	var director := _director([_row("a", "flight_long"), _row("crew", "crew_rolled_past"), _row("n", "near_miss")])
	director.dropped.connect(note)
	director.notice("flight_long")
	var said := _play(director, 0.1)
	_play(director, 9.0)
	director.notice("crew_rolled_past")
	director.notice("near_miss")
	said.append_array(_play(director, 3.0, _scene({"free": false})))
	_t.eq("a moment passed over for the crew's turn is dropped for the rest", [said, let_go], [["a"], ["near_miss: resting"]])
	# A line owed as it happens has the turn even with no rest to sit out.
	let_go.clear()
	director = _director([_row("c", "cage_thanks"), _row("n", "near_miss")])
	director.dropped.connect(note)
	director.notice("cage_thanks")
	director.notice("near_miss")
	_play(director, 3.0, _scene({"free": false}))
	_t.eq("and one passed over for an owed line says it stood behind", let_go, ["near_miss: behind"])


func _jokes_and_things() -> void:
	var director := _director([_row("one", "quiet_long", "moss", {"family": "count"}),
		_row("two", "quiet_long", "moss", {"family": "count"})])
	director.notice("quiet_long")
	var said := _play(director, 0.1)
	_play(director, 90.0)
	director.notice("quiet_long")
	said.append_array(_play(director, 0.1))
	_t.eq("a running joke once a run", said.size(), 1)

	var marked := [_row("a1", "quiet_long", "moss", {"family": "near:x"}), _row("a2", "quiet_long", "moss", {"family": "near:x"}),
		_row("p1", "quiet_long"), _row("p2", "quiet_long"), _row("k", "quiet_long", "sable", {"family": "near:x"})]
	director = _director(marked)
	said = []
	for i in 5:
		director.notice("quiet_long")
		said.append_array(_play(director, 90.0))
	var moss: Array = said.filter(func(id): return id != "k")
	var first_at: int = moss.find("a1") if moss.find("a1") >= 0 else moss.find("a2")
	var second_at: int = maxi(moss.find("a1"), moss.find("a2"))
	_t.check("a marked line is not followed closely by its like", second_at - mini(first_at, second_at) > Director.NEAR
		or moss.filter(func(id): return id.begins_with("a")).size() == 1, str(said))
	_t.eq("another speaker's mark is their own", said.count("k"), 1)

	director = _director([_row("first", "quiet_long", "moss", {"needs": ["name_slips=0"]}),
		_row("after", "quiet_long", "moss", {"needs": ["name_slips>=1"]})])
	director.notice("quiet_long")
	said = _play(director, 0.1)
	_play(director, 90.0)
	director.notice("quiet_long")
	said.append_array(_play(director, 0.1))
	_t.eq("counted from what was heard", said, ["first", "after"])

	var heard_in := func(row: Dictionary, detail: Dictionary, scene: Dictionary) -> int:
		var one := _director([row])
		one.notice(row.moment, detail)
		return _play(one, 0.2, scene).size()
	var pylon := _row("p", "quiet_long", "moss", {"thing": "pylon"})
	_t.eq("a thing is pointed at where it stands", heard_in.call(pylon, {}, _scene({"place": "park_flume"})), 1)
	_t.eq("and nowhere else", heard_in.call(pylon, {}, _scene()), 0)
	var net := _row("n", "flight_stupid", "moss", {"thing": "net"})
	_t.eq("the net is where the ball was caught", heard_in.call(net, {"into": "net"}, _scene()), 1)
	_t.eq("not at a wall", heard_in.call(net, {"into": "wall"}, _scene()), 0)
	var chaser := _row("f", "pack_idle", "fleet_chaser")
	_t.eq("a machine that is there speaks", heard_in.call(chaser, {}, _scene({"machines": ["chaser"]})), 1)
	_t.eq("one that is not does not", heard_in.call(chaser, {}, _scene({"machines": ["hooker"]})), 0)
	_t.eq("the one that did it does", heard_in.call(chaser, {"by": "chaser"}, _scene()), 1)
	var glove := _row("g", "trace_seen", "sable", {"thing": "glove"})
	_t.eq("a trace shows what lies there", heard_in.call(glove, {"things": ["glove"]}, _scene()), 1)
	_t.eq("and nothing else", heard_in.call(glove, {"things": []}, _scene()), 0)
	_t.eq("one trace by its name", heard_in.call(_row("d", "trace_seen", "sable", {"thing": "dam_first"}),
		{"things": ["track", "", "dam_first"]}, _scene()), 1)
	var judge := _row("j", "cage_thanks", "dam_judge", {"needs": ["neighbour_freed>=1"]})
	_t.eq("a neighbour freed before says so", heard_in.call(judge, {"by": "dam_judge", "neighbour_freed": 1}, _scene()), 1)
	_t.eq("not the first time", heard_in.call(judge, {"by": "dam_judge", "neighbour_freed": 0}, _scene()), 0)
	_t.eq("and not for another", heard_in.call(judge, {"by": "rope_hand", "neighbour_freed": 1}, _scene()), 0)


func _marks() -> void:
	# How many of `rows` one speaker says when each may come once.
	var heard_of := func(rows: Array) -> Array:
		var director := _director(rows)
		var said: Array = []
		for i in rows.size() + 2:
			director.notice("quiet_long")
			said.append_array(_play(director, 90.0))
		return said
	var themed: Array = range(5).map(func(i): return _row("t%d" % i, "quiet_long", "tarn", {"family": "max3:sun"}))
	_t.eq("three of a theme a run", heard_of.call(themed.map(func(r): return r.merged({"speaker": "moss"}, true))).size(), 3)
	var shaped: Array = range(4).map(func(i): return _row("s%d" % i, "quiet_long", "moss", {"family": "not3:i_first"}))
	_t.eq("two of a shape in a row", heard_of.call(shaped).size(), 2)
	var said: Array = heard_of.call(shaped + [_row("other", "quiet_long")])
	_t.check("and a third after another shape", said.size() >= 3 and said.has("other"), str(said))
	var two: Array = range(4).map(func(i): return _row("m%d" % i, "quiet_long", "moss", {"family": "max2:sun"}))
	_t.eq("any number of a theme", heard_of.call(two).size(), 2)
	_t.eq("one from everybody together", heard_of.call([_row("p1", "quiet_long", "moss", {"family": "all1:thanks"}),
		_row("p2", "quiet_long", "sable", {"family": "all1:thanks"})]).size(), 1)
	# The place makes these the first pick, so the other speaker comes between.
	var own: Array = range(3).map(func(i): return _row("g%d" % i, "quiet_long", "moss", {"family": "gap:self", "place": "park_dam"}))
	_t.eq("not twice in a row from one speaker", heard_of.call(own).size(), 1)
	_t.eq("again after another", heard_of.call(own + [_row("between", "quiet_long", "sable")]).size(), 3)

	var numbers: Array = range(3).map(func(i): return _row("n%d" % i, "quiet_long", "moss", {"family": "not2:number"}))
	_t.eq("one of a shape, then another", heard_of.call(numbers).size(), 1)

	var passing := [_row("plain", "quiet_long", "moss", {"needs": ["runs=0"]}), _row("small", "quiet_long", "moss", {"family": "lead:small"}),
		_row("small.2", "quiet_long", "moss", {"family": "lead:small"})]
	var went := _director(passing)
	var lines: Array = []
	for i in 3:
		went.notice("quiet_long")
		lines.append_array(_play(went, 90.0, _scene({"facts": {"runs": 0}})))
	_t.check("a leading line comes first, and only one of them", lines.size() == 2 and String(lines[0]).begins_with("small")
		and lines[1] == "plain", str(lines))

	var newer := [_row("old", "quiet_long", "newcomer", {"needs": ["runs=0"]}), _row("new", "quiet_long", "newcomer", {"family": "after:turn"}),
		_row("t", "turn", "newcomer")]
	var changed := _director(newer)
	changed.notice("turn")
	_play(changed, 0.1, _scene({"pilot": "newcomer", "facts": {"runs": 0}}))
	_play(changed, 90.0, _scene({"pilot": "newcomer", "facts": {"runs": 0}}))
	changed.notice("quiet_long")
	_t.eq("after the turn the changed line ties with a line that has a need",
		changed._ranked(newer[1], "quiet_long", Director.MOMENTS.quiet_long).specific,
		changed._ranked(newer[0], "quiet_long", Director.MOMENTS.quiet_long).specific)

	var turning := [_row("t", "turn", "newcomer"), _row("sorry", "quiet_long", "newcomer", {"family": "before:turn"}),
		_row("half", "quiet_long", "newcomer", {"family": "after:turn"})]
	var after_turn := func(director: Director) -> Array:
		director.notice("turn")
		var spoken := _play(director, 0.1, _scene({"pilot": "newcomer"}))
		for i in 2:
			_play(director, 90.0, _scene({"pilot": "newcomer"}))
			director.notice("quiet_long")
			spoken.append_array(_play(director, 0.1, _scene({"pilot": "newcomer"})))
		return spoken
	_t.eq("before and after the turn", after_turn.call(_director(turning)), ["t", "half"])
	# Asked once before the turn, once after it, and once more when the turn was cut short.
	var asked := _director(turning)
	var in_order := []
	for moment in ["quiet_long", "turn", "quiet_long"]:
		asked.notice(moment)
		in_order.append_array(_play(asked, 0.1, _scene({"pilot": "newcomer"})))
		_play(asked, 90.0, _scene({"pilot": "newcomer"}))
	_t.eq("what was said between two questions counts", in_order, ["sorry", "t", "half"])
	var short := _director(turning)
	short.notice("turn")
	_play(short, 0.1, _scene({"pilot": "newcomer"}))
	_t.check("the turn counts once it is said", short._marked_out("newcomer", "before:turn"))
	short.cut()
	_t.check("and no longer when it is cut short", not short._marked_out("newcomer", "before:turn"))
	var next := _director(turning, 7, {"t": 1, "half": 1}, 2)
	next.notice("quiet_long")
	_t.eq("and free again in the next run", _play(next, 0.1, _scene({"pilot": "newcomer"})), ["sorry"])


# One line a pilot says at the knocked wall: before everything else, and not thrown away.
func _turn() -> void:
	var rows := [_row("turn", "turn", "tally", {"thing": "knocks", "place": "park_sinkhole"}),
		_row("trace", "trace_seen", "tally"), _row("moss", "quiet_long"), _row("moss.2", "quiet_long")]
	var scene := _scene({"pilot": "tally", "place": "park_sinkhole"})
	var director := _director(rows)
	director.notice("trace_seen")
	director.notice("turn", {"things": ["knocks"]})
	_t.eq("it comes before everything else", _play(director, 0.1, scene), ["turn"])
	director.notice("quiet_long")
	_t.eq("and after Tally's nobody speaks for a minute", _play(director, 59.0, scene), [])
	director = _director(rows)
	director.notice("turn", {"things": ["knocks"]})
	director.notice("quiet_long")
	var said := _play(director, 0.1, scene.merged({"aloft": true}, true))
	said.append_array(_play(director, 20.0, scene))
	_t.eq("it waits for a quiet instant", said.slice(0, 1), ["turn"])
	var played := 0
	for seed_of_run in 90:
		var later := _director(rows, seed_of_run, {}, 3)
		later.notice("turn", {"things": ["knocks"]})
		played += _play(later, 0.1, scene.merged({"pilot_runs": 2}, true)).size()
	_t.check("from the second run about one run in three", played >= 18 and played <= 42, "%d of 90" % played)


# What a pilot kept to themselves, once told, changes them in every later run. It is told once and has to be read.
func _changed_for_good() -> void:
	@warning_ignore("return_value_discarded")
	_t.check("some pilot has a line that changes them for good", not MomentRows.CHANGED_BY.is_empty())
	# A pilot who tells a story of their own needs a row, or the change would be lost with every run.
	for row: Dictionary in LineRows.ROWS:
		if row.moment == "own_story" and row.speaker == row.get("pilot", "") and not row.has("follows"):
			@warning_ignore("return_value_discarded")
			_t.check("%s tells a story and has a line that changes them" % row.speaker, MomentRows.CHANGED_BY.has(row.speaker))
	for pilot: String in MomentRows.CHANGED_BY:
		var id := String(MomentRows.CHANGED_BY[pilot])
		var found: Array[Dictionary] = []
		found.assign(LineRows.ROWS.filter(func(row: Dictionary) -> bool: return String(row.id) == id))
		@warning_ignore("return_value_discarded")
		_t.check("%s is a shipped line of %s, said once ever" % [id, pilot], found.size() == 1 and found[0].speaker == pilot
			and int(found[0].get("rests", Director.RESTS)) >= Director.ONCE)
		@warning_ignore("return_value_discarded")
		_t.check("%s has lines for after the change" % pilot, LineRows.ROWS.any(func(row: Dictionary) -> bool:
			return row.speaker == pilot and "after:turn" in String(row.get("family", "")).split(";", false)))

	var turning := [_row("sorry", "quiet_long", "sable", {"family": "before:turn"}),
		_row("half", "quiet_long", "sable", {"family": "after:turn"}), _row("sable.turn.1", "turn", "sable")]
	var told: String = MomentRows.CHANGED_BY.get("sable", "")
	for case: Array in [[{}, ["sorry"], "until it is told, only the lines from before"],
			[{told: 1}, ["half"], "told in an earlier run, only the lines from after"],
			[{"sable.turn.1": 2}, ["sorry"], "the wall that knocks changes nobody who has such a line"]]:
		var director := _director(turning, 7, case[0], 2)
		var said: Array = []
		for i in 2:
			director.notice("quiet_long")
			said.append_array(_play(director, 90.0))
		@warning_ignore("return_value_discarded")
		_t.eq(case[2], said, case[1])


	# A mark may name one line, of any speaker: two pilots who made up do not start their quarrel again.
	var sulk := [_row("sulk", "quiet_long", "sable", {"family": "before:rivet.made_up"}), _row("fine", "quiet_long", "sable", {"family": "after:rivet.made_up"})]
	for case: Array in [[{}, ["sulk"], "before the named line"], [{"rivet.made_up": 1}, ["fine"], "after it, also in a later run"]]:
		var marked := _director(sulk, 7, case[0], 2)
		marked.notice("quiet_long")
		@warning_ignore("return_value_discarded")
		_t.eq(case[2], _play(marked, 90.0), case[1])
	var ids := LineRows.ROWS.map(func(row: Dictionary) -> String: return row.id)
	var unknown := []
	for row: Dictionary in LineRows.ROWS:
		for mark: String in String(row.get("family", "")).split(";", false):
			if "." in mark and not ids.has(mark.get_slice(":", 1)):
				unknown.append("%s %s" % [row.id, mark])
	@warning_ignore("return_value_discarded")
	_t.eq("a mark names only shipped lines", unknown, [])


# A pilot's story is told on the way to the next park, and nowhere else.
func _on_the_ride() -> void:
	var rows := [_row("story", "own_story", "sable"), _row("more", "own_story", "sable"), _row("last", "own_story", "sable")]
	var ride := _scene({"leaving": true, "free_ride": true, "fighting": true, "aloft": true})
	var director := _director(rows)
	director.spoke()
	director.notice("own_story")
	@warning_ignore("return_value_discarded")
	_t.eq("on a ride the story waits out whoever is speaking", _play(director, 2.0, ride.merged({"speaking": true}, true)), [])
	var said := _play(director, 0.1, ride)
	@warning_ignore("return_value_discarded")
	_t.eq("on a ride it is said right after a line, in a fight and aloft", said.size(), 1)
	director.notice("own_story")
	@warning_ignore("return_value_discarded")
	_t.eq("a second ride of the act brings a second step", _play(director, 3.0, ride).size(), 1)
	director.notice("own_story")
	@warning_ignore("return_value_discarded")
	_t.eq("and no third", _play(director, 3.0, ride), [])

	director = _director(rows)
	director.notice("own_story")
	@warning_ignore("return_value_discarded")
	_t.eq("off a ride the story is never said", _play(director, 60.0), [])

	director = _director(rows.slice(0, 2))
	director.notice("own_story")
	var first := _play(director, 0.1, ride)
	director.notice("own_story")
	var second := _play(director, 0.1, ride)
	director.cut()
	@warning_ignore("return_value_discarded")
	_t.check("a story cut off unread is unsaid", director.heard.has(first[0]) and not director.heard.has(second[0]))
	@warning_ignore("return_value_discarded")
	_t.eq("and does not come back in a quiet moment", _play(director, 120.0), [])
	director.notice("own_story")
	@warning_ignore("return_value_discarded")
	_t.eq("it comes on the next ride of the same act", _play(director, 0.1, ride), second)

	director = _director([rows[0], _row("pair", "pair_setup", "sable")])
	director.notice("pair_setup")
	director.notice("own_story")
	@warning_ignore("return_value_discarded")
	_t.eq("a pilot's waiting set-up does not hold the story back", _play(director, 0.1, ride), ["story"])
	_too_long_for_the_ride(ride)


# A throw is over at a known time, and a line too long to be read by then does not begin.
@warning_ignore_start("return_value_discarded")
func _too_long_for_the_ride(ride: Dictionary) -> void:
	var rows := [_row("long", "own_story", "sable", {"words": 10}), _row("short", "own_story", "sable", {"words": 9})]
	var brief := ride.merged({"ride_words": 9})
	var director := _director(rows.slice(0, 1))
	director.notice("own_story")
	_t.eq("a line too long for the throw is not said", _play(director, 3.0, brief), [])
	_t.check("and is not marked as heard", not director.heard.has("long"))
	director.notice("own_story")
	_t.eq("it comes on the next throw that has room", _play(director, 3.0, ride.merged({"ride_words": 10})), ["long"])
	# Which of two goes first hangs on the run, so more than one is asked.
	for seed_of_run in 8:
		director = _director(rows, seed_of_run)
		director.notice("own_story")
		_t.eq("run %d: one that fits is said in its place" % seed_of_run, _play(director, 3.0, brief), ["short"])
		director.notice("own_story")
		_t.eq("run %d: and the long one on the water, which names no length" % seed_of_run, _play(director, 3.0, ride), ["long"])
@warning_ignore_restore("return_value_discarded")


# What the player has not seen is told, one answer an evening, the earliest first, once ever.
func _evenings() -> void:
	var rows := [_row("e.2", "quiet_long", "moss", {"needs": ["evening>=2", "not_yet=cages"], "rests": 99}),
		_row("e.1", "quiet_long", "moss", {"needs": ["evening>=1", "not_yet=where"], "rests": 99})]
	var tell := func(director: Director, facts: Dictionary) -> Array:
		director.notice("quiet_long")
		return _play(director, 90.0, _scene({"facts": facts}))
	var second := {"evening": 2, "not_yet": ["where", "cages"]}
	_t.eq("the earliest answer still owed", tell.call(_director(rows), second), ["e.1"])
	_t.eq("one an evening", tell.call(_director(rows), second.merged({"told_tonight": true}, true)), [])
	_t.eq("the next on a later one", tell.call(_director(rows, 7, {"e.1": 1}, 9), second), ["e.2"])
	_t.eq("never one the player has seen", tell.call(_director(rows), {"evening": 2, "not_yet": ["cages"]}), ["e.2"])
	_t.eq("and never twice", tell.call(_director(rows, 7, {"e.1": 1, "e.2": 2}, 9), second), [])


func _opening() -> void:
	var rows := [_row("o.1", "opening", "sable", {"needs": ["runs=0"], "place": "park_dam", "words": 9}),
		_row("o.2", "opening", "sable", {"needs": ["runs=0"]}), _row("o.3", "opening", "sable", {"needs": ["runs=0"]}),
		_row("plain", "flight_long", "sable", {"needs": ["runs=0"]}), _row("moss", "first_words"),
		_row("pair", "pair_setup", "sable", {"needs": ["pilot_moment=long_landing"]})]
	var director := _director(rows)
	var fresh := _scene({"facts": {"runs": 0}, "place": "park_flume"})
	director.notice("pair_setup", {"pilot_moment": "long_landing"})
	_t.eq("her other first line waits for the opening", _play(director, 0.1, fresh), [])
	director.notice("first_words")
	director.notice("opening")
	var said := _play(director, 0.1, fresh)
	var waited := 0.0
	while said.size() < 3 and waited < 200.0:
		director.notice("opening")
		said.append_array(_play(director, 0.5, fresh, 0.5))
		waited += 0.5
	_t.eq("it comes first, whole and in order", said, ["o.1", "o.2", "o.3"])
	_t.check("with its silences", waited >= Director.REST_MIN * 2.0, "%.1f s" % waited)
	var second := _scene({"facts": {"runs": 1}})
	var later := _director(rows, 7, {}, 2)
	later.notice("opening")
	_t.eq("a run that ended before it was heard still owes it", _play(later, 0.1, second), ["o.1"])
	var more: Array = []
	for i in 400:
		later.notice("opening")
		more.append_array(_play(later, 0.5, second, 0.5))
	_t.eq("and goes on with it", more, ["o.2", "o.3"])
	# A find waits for the screen: only what a pilot says first goes before it.
	var find_waits := _scene({"facts": {"runs": 0}, "free": false})
	var passing := _director(rows + [_row("crew", "crew_brought_down", "pump_crew")])
	passing.enter_place()
	_play(passing, 20.0, fresh)
	passing.notice("crew_brought_down")
	_play(passing, 45.0, _scene({"facts": {"runs": 0}, "fighting": true}))
	_t.eq("with the first words owed no crew line passes a waiting find", _play(passing, 1.0, find_waits), [])
	passing.notice("opening")
	_t.eq("the first words do", _play(passing, 0.1, find_waits), ["o.1"])
	var second_line: Array = []
	for i in 80:
		passing.notice("opening")
		second_line.append_array(_play(passing, 0.5, find_waits, 0.5))
	_t.eq("and what follows them does not", second_line, [])
	var heard := _director(rows, 7, {"o.1": 1}, 2)
	heard.notice("opening")
	_t.eq("once it was heard, a later run has none of it", _play(heard, 0.1, second), [])
	var up := _director(rows)
	up.notice("opening")
	_play(up, 0.1, fresh)
	_t.eq("a line nobody has read yet is not kept as heard", up.heard_but_last(), {})


func _first_call() -> void:
	var rows := [_row("first", "pair_setup", "sable", {"needs": ["pilot_moment=long_landing"]}),
		_row("other", "flight_long", "sable")]
	var director := _director(rows)
	director.notice("flight_long")
	_t.eq("a pilot says nothing before their first line", _play(director, 0.1), [])
	director.notice("pair_setup", {"pilot_moment": "long_landing"})
	_t.eq("which comes at its own moment", _play(director, 0.1), ["first"])
	_play(director, 60.0)
	director.notice("flight_long")
	_t.eq("and then they are free", _play(director, 0.1), ["other"])
	var played := 0
	for seed_of_run in 90:
		var later := _director(rows, seed_of_run, {"first": 1}, 3)
		later.notice("pair_setup", {"pilot_moment": "long_landing"})
		played += _play(later, 0.1, _scene({"pilot_runs": 2})).size()
	_t.check("from the second run it comes about one run in three", played >= 18 and played <= 42, "%d of 90" % played)


func _facts() -> void:
	var facts := {"freed": ["rivet"], "kindness": 2.0, "bell_rung": true, "rival_1": "spared"}
	for need in ["bell_rung", "freed", "freed=rivet", "kindness>=2", "kindness=2", "rival_1=spared", "freed>=1"]:
		_t.check("fact holds: %s" % need, RunFacts.holds(facts, need))
	for need in ["lunch_eaten", "freed=kest", "kindness>=3", "rival_1=finished", "lamp_taken=true"]:
		_t.check("fact does not hold: %s" % need, not RunFacts.holds(facts, need))


# Where each crew works: its park and the act.
const HOMES := {"pump_crew": ["park_dam", 1], "flume_crew": ["park_flume", 1], "dig_crew": ["park_pit", 2],
	"caisson_crew": ["park_sinkhole", 2], "roost_crew": ["park_islands", 3], "crown_watch": ["park_crown", 3]}


# Play almost never gives 40 quiet seconds: a crew's own rows must get said about what the ball does.
func _crews_answer() -> void:
	var cases: Array = [["near_miss", {}], ["flight_long", {}], ["flight_stupid", {"into": "wall"}],
		["odd_win", {"cause": "hazard"}], ["same_hole", {"count": 3}], ["beat_felt", {}]]
	for flag: String in ["untouched", "hit_hard", "slam", "hook"]:
		var detail := {"count": 3, "untouched": false, "hit_hard": false, "slam": false, "hook": false}
		detail[flag] = true
		cases.append(["fight_over", detail])
	for crew: String in Director.CREWS:
		var mine: Array = LineRows.ROWS.filter(func(row: Dictionary) -> bool: return row.speaker == crew)
		var home: Array = HOMES[crew]
		var scene := _scene({"crew": crew, "act": home[1], "free_marks": true})
		for case: Array in cases:
			for boss: String in ["", "waking"]:
				var director := _director(mine)
				director.notice(case[0], case[1])
				@warning_ignore("return_value_discarded")
				_t.eq("%s lines for %s %s, boss '%s'" % [crew, case[0], case[1], boss],
					_play(director, 0.1, scene.merged({"boss": boss}, true)).size(), 1 if boss == "" else 0)
		var quiet := mine.filter(func(row: Dictionary) -> bool: return row.moment == "quiet_long").size()
		@warning_ignore("return_value_discarded")
		_t.check("%s keeps under half its lines for quiet_long" % crew, quiet * 2 < mine.size(), "%d of %d" % [quiet, mine.size()])


# Among all the shipped rows, with nothing heard but the pilot's set-up (until then the pilot says nothing else), a crew has a share of what the ball does and not the most of it,
# and in a quiet stretch its line about the runner comes first.
func _crews_share() -> void:
	var cases: Array = [["near_miss", {}], ["flight_long", {}], ["flight_stupid", {"into": "wall"}],
		["odd_win", {"cause": "hazard"}], ["same_hole", {"count": 3}], ["fight_over", {"count": 3}], ["quiet_long", {}]]
	var director := _director(LineRows.ROWS)
	for crew: String in Director.CREWS:
		var home: Array = HOMES[crew]
		var leads: Array = LineRows.ROWS.filter(func(row: Dictionary) -> bool: return row.speaker == crew and row.get("family", "") == "lead:runner") \
				.map(func(row: Dictionary) -> String: return row.id)
		for case: Array in cases:
			var theirs := 0
			var others := 0
			var said := {}
			for pilot: String in ["sable", "rivet", "cannon"]:
				var scene := _scene({"pilot": pilot, "crew": crew, "place": home[0], "act": home[1], "free_marks": true})
				for seed_of_run in 16:
					director.start_run(seed_of_run, 1, {"%s.pair_setup.1" % pilot: 1})
					director.notice(case[0], case[1])
					for id: String in _play(director, 0.1, scene):
						said[id] = true
						if id.begins_with(crew + "."):
							theirs += 1
						else:
							others += 1
			if case[0] == "quiet_long":
				@warning_ignore("return_value_discarded")
				_t.eq("%s says its line about the runner first" % crew, said.keys(), leads)
				continue
			@warning_ignore("return_value_discarded")
			_t.check("%s has a share of %s and not the most" % [crew, case[0]], theirs >= 3 and others > theirs,
				"crew %d, others %d" % [theirs, others])


func _shipped_rows() -> void:
	_crews_answer()
	_crews_share()
	var rows: Array = LineRows.ROWS.duplicate()
	if T.plant_active("--plant-wrong-thing"):
		rows.append(_row("wrong.thing", "quiet_long", "moss", {"thing": "hen", "text": "Line."}))
	if T.plant_active("--plant-wrong-fact"):
		rows.append(_row("wrong.fact", "quiet_long", "moss", {"needs": ["brindle_hookt"], "text": "Line."}))
	var ids := {}
	var bad: Array = []
	var nowhere: Array = []
	var unset: Array = []
	for row in rows:
		if ids.has(row.id) or not Director.MOMENTS.has(row.moment) \
				or int(row.words) > int(Director.MOMENTS[row.moment].get("words", Director.WORDS)) \
				or String(row.text).split(" ", false).size() != int(row.words):
			bad.append(row.id)
		ids[row.id] = true
		var thing := String(row.get("thing", ""))
		if thing != "" and not thing in ThingRows.SHOWN_BY_MOMENT:
			var parks: Dictionary = ThingRows.THINGS.get(thing, {})
			var place := String(row.get("place", ""))
			if parks.is_empty() or (place != "" and not parks.has(place)):
				nowhere.append("%s: %s" % [row.id, thing])
		for need in row.get("needs", []):
			var fact := String(need).get_slice(">", 0).get_slice("=", 0)
			if not RunFacts.known(fact) and not fact in MomentRows.CARRIED:
				unset.append("%s: %s" % [row.id, fact])
	_t.check("there are lines", not LineRows.ROWS.is_empty())
	_t.eq("every shipped row is whole and fits", bad, [])
	_t.eq("every thing a line points at stands where it says", nowhere, [])
	_t.eq("every fact a line asks for is one somebody sets", unset, [])
	for thing in ThingRows.THINGS:
		for park in ThingRows.THINGS[thing]:
			var layout := FileAccess.get_file_as_string("res://src/world/park/%s.json" % park)
			_t.check("%s has its %s" % [park, thing], layout.contains(ThingRows.THINGS[thing][park]))
