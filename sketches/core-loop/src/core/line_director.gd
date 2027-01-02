extends RefCounted

# Who speaks, and when. It is told what happened and what this instant is like, and answers
# with one line row or nothing. It draws nothing and plays nothing: whoever asks shows and
# voices the row. A moment waits a few seconds for a free instant and is then gone, so no
# line is ever saved up. Silence is the normal state.

# A moment that was let go without a line, and in one word what stood in its way last: resting,
# hit, arrived, speaking, air, share, answered, opening, odds, nofit, screen, fight, outranked,
# hush, cut, left (the park, before anything had stood in its way) or what its owner gave forget().
signal dropped(moment: String, why: String)
# A line was chosen to be shown now.
signal picked(id: String, moment: String)

# What a waiting moment says of itself before anything has stood in its way.
const UNTRIED := "busy"

const RunFacts := preload("res://src/core/run_facts.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const ThingRows := preload("res://src/core/thing_rows.gd")

const MOMENTS := MomentRows.ROWS

const PILOTS := ["sable", "rivet", "kest", "tarn", "tally", "cannon", "patch"]
const CREWS := ["pump_crew", "flume_crew", "dig_crew", "caisson_crew", "roost_crew", "crown_watch"]
const BOSSES := ["brindle", "waking", "mind"]
const OTHER_SIDE := MomentRows.OTHER_SIDE

const REST_MIN := 30.0
# Once the rest after a line is over, what just happened may wait out a flight or a card, this much longer.
const LATE_S := 6.0
# After this long without a word a second remark about the ball may follow the first.
const LONG_QUIET := 45.0
# A fight still counts as one for a moment after its last blow, and its own end is told of in that time.
const FIGHT_LULL := 3.0
const REST_SPREAD := 16
const QUIET_ACT := 4
const HIT_QUIET := 1.0
const PLACE_QUIET := 10.0
const WORDS := 12
const RESTS := 2
# A line that rests this many runs is said once ever.
const ONCE := 99
const SOUND_GAP := 4.0
# Two lines of a boss are at least this far apart.
const BOSS_APART := 20.0
# The rest after a line that was taken down before it could be read.
const CUT_REST := 3.0
const PAIR_ODDS := 3
# Where a crew and somebody else could both answer, the crew has the word one time in this many.
const CREW_SHARE := 3
# How a row says that it belongs to a first run.
const FIRST_RUN := ["runs=0", "pilot_runs=0"]
# Facts counted here, from what this run has heard: the lines that asked for each.
const COUNTED := ["name_slips", "packed"]
# A row's "family" holds its marks, with ";" between them, all about this run. For one speaker:
# "once:x" (or a bare name) one such line, "max<n>:x" n of them, "near:x" the next NEAR lines do
# not carry it, "not<n>:x" after n-1 lines in a row with it the next is without it, "lead:x" one
# such line, and until it is heard it goes before the speaker's other quiet lines, "before:m" not
# once a line of the moment m was heard and "after:m" only then. For a pilot in
# MomentRows.CHANGED_BY "turn" is that line alone, from run to run. The id of a line may
# stand for m ("before:rivet.cross.2"): it counts from run to run, whoever says it. "gap:self": not if
# the last line was this speaker's. "all<n>:x": n such lines from everybody together. A moment that is
# "fixed" counts for the marks and is never held back by them.
const NEAR := 2
# How many of a speaker's last lines are kept for the marks: "not<n>" reaches n-1 back.
const KEPT := 8

# The run each line was last heard in, by id. The caller keeps it from run to run.
var heard := {}
# The rows heard in this run, gathered once until `heard` changes. Null is not gathered.
var _heard_now = null
# What told_of has counted, until `heard` changes.
var _told := {}
var _told_heard := -1
# speaker -> the marks of the last NEAR lines of theirs heard in this run. The caller may keep it.
var recent := {}
# What the last row was picked over, for a written record of a run.
var last_pick := {}
# Says whether a scene has asked for quiet; a moment that comes then is let go at once.
var quiet := Callable()

var _rows_by_moment := {}
# The moments among them that a pilot's first line answers.
var _first_moments: Array[String] = []
var _run_seed := 0
var _run_no := 1
var _waiting := {}
# Who was last told why their words had to wait, so that it is said once.
var _refused := {}
var _rest := 0.0
var _said := 0
var _since_hit := INF
var _since_said := INF
var _since_sound := INF
var _place_age := INF
var _since := {}
var _since_boss := INF
var _used_in_act := {}
var _last_speaker := ""
# The last line said, and the lines that have to come again.
var _last := {}
var _again: Array = []
var _answered := false
var _all_rows: Array = []
# The rows that ask each question, by its name.
var _asks: Dictionary[String, Array] = {}
# The rows that ask for something COUNTED: [row, those facts].
var _counting: Array = []


func _init(rows: Array = []) -> void:
	_all_rows = rows
	_asks.clear()
	for row: Dictionary in rows:
		var asked := question(row)
		if asked != "":
			var rows_of: Array = _asks.get_or_add(asked, [])
			rows_of.append(row.get("id", ""))
	for row in rows:
		var moment := String(row.get("moment", ""))
		if not _rows_by_moment.has(moment):
			_rows_by_moment[moment] = []
			if MOMENTS.get(moment, {}).get("first_call", false):
				_first_moments.append(moment)
		(_rows_by_moment[moment] as Array).append(row)
		var facts := []
		for need in row.get("needs", []):
			var fact := String(need).get_slice(">", 0).get_slice("=", 0)
			if fact in COUNTED:
				facts.append(fact)
		if not facts.is_empty():
			_counting.append([row, facts])


# run_seed decides between equals; run_no counts runs, for lines that rest between them.
func start_run(run_seed: int, run_no: int, heard_so_far: Dictionary) -> void:
	_run_seed = run_seed
	_run_no = run_no
	heard = heard_so_far
	_heard_now = null
	_told.clear()
	recent = {}
	last_pick = {}
	_waiting.clear()
	_refused.clear()
	_rest = 0.0
	_said = 0
	_since_hit = INF
	_since_said = INF
	_since_sound = INF
	_place_age = INF
	_since.clear()
	_since_boss = INF
	_used_in_act.clear()
	_last_speaker = ""
	_last = {}
	_again.clear()
	_answered = false


# A new park, or the same one again: what happened before it is over.
func enter_place() -> void:
	for moment in _waiting.keys():
		var kept: Dictionary = _waiting[moment]
		if MOMENTS[moment].get("carries", false) and kept.has("row") and not kept.get("carried", false):
			kept.carried = true
			kept.age = 0.0
			continue
		var why := String(_waiting[moment].why)
		dropped.emit(moment, "left" if why == UNTRIED else why)
		_waiting.erase(moment)
	_place_age = 0.0


func notice(moment: String, detail: Dictionary = {}) -> void:
	if _hushed() and not _held(moment):
		dropped.emit(moment, "hush")
	elif MOMENTS.has(moment):
		_waiting[moment] = {"age": 0.0, "held": 0.0, "late": 0.0, "calm": false, "fought": 0.0, "detail": detail, "why": UNTRIED}


# Chooses a moment's line as it happens, for an owner that has to act on it, and keeps it for the
# first free instant. An empty row when nobody has one.
func choose(moment: String, detail: Dictionary, scene: Dictionary) -> Dictionary:
	notice(moment, detail)
	if not _waiting.has(moment):
		return {}
	var rule: Dictionary = MOMENTS[moment]
	var facts := _facts_of(moment, scene)
	var fitting := _in_turn(moment, rule, scene).filter(func(row): return _fits(row, rule, facts, scene)) \
		.map(func(row): return _ranked(row, moment, rule))
	if fitting.is_empty():
		dropped.emit(moment, "nofit")
		_waiting.erase(moment)
		return {}
	fitting.sort_custom(_before)
	_waiting[moment].row = fitting[0].row
	return fitting[0].row


# A scene has begun: what waits, a cut line among it, is let go and not kept for later, save
# what is held through a quiet.
func drop_all(why: String) -> void:
	for moment in _waiting.keys():
		if not _held(moment):
			dropped.emit(moment, why)
			_waiting.erase(moment)
	_again.clear()
	_last = {}


# Lets a moment go, with the word for why if it is one that was owed an answer.
func forget(moment: String, why := "") -> void:
	if why != "" and _waiting.has(moment):
		dropped.emit(moment, why)
	_waiting.erase(moment)


func waiting() -> bool:
	return not (_waiting.is_empty() and _again.is_empty())


func is_waiting(moment: String) -> bool:
	return _waiting.has(moment)


# Whether the line just said is one that has to be read.
func must_be_read(row: Dictionary, moment: String) -> bool:
	return MOMENTS[moment].get("must_read", false) or question(row) != ""


# The line just said was taken down before it could be read: it was not said, and it comes
# again at the next quiet moment.
func cut() -> void:
	if _last.is_empty():
		return
	var row: Dictionary = _last.row
	_heard_now = null
	if _last.was < 0:
		heard.erase(row.id)
	else:
		heard[row.id] = _last.was
	_told.clear()
	(recent.get(row.speaker, []) as Array).pop_back()
	_last_speaker = ""
	_used_in_act[_last.used] = int(_used_in_act[_last.used]) - 1
	if not (MOMENTS[_last.moment].get("after_fight", false) or MOMENTS[_last.moment].get("on_ride", false)):
		_again.append({"row": row, "moment": _last.moment})
	_rest = minf(_rest, CUT_REST)
	dropped.emit(_last.moment, "cut")
	_last = {}


# How many of a speaker's lines for a moment have ever been heard.
func told_of(moment: String, speaker: String) -> int:
	if heard.size() != _told_heard:
		_told.clear()
		_told_heard = heard.size()
	var key := moment + "/" + speaker
	if not _told.has(key):
		_told[key] = _count_told(moment, speaker)
	return _told[key]


func _count_told(moment: String, speaker: String) -> int:
	return _rows_by_moment.get(moment, []).filter(func(row): return row.speaker == speaker and heard.has(row.id)).size()


# A retry: what was held through a quiet belongs to the try that is over.
func drop_held(why: String) -> void:
	for moment in _waiting.keys():
		if _held(moment):
			forget(moment, why)


func _hushed() -> bool:
	return quiet.is_valid() and quiet.call()


func _held(moment: String) -> bool:
	return MOMENTS.get(moment, {}).get("after_hush", false)


static func is_other_side(speaker: String) -> bool:
	return speaker.get_slice("_", 0) in OTHER_SIDE


func hit() -> void:
	_since_hit = 0.0


# Somebody else put words up: the rest starts from those too.
func spoke(act := 1, rest := 0.0) -> void:
	_rest = maxf(_rest, rest if rest > 0.0 else _draw_rest(act))
	_since_said = 0.0


# Words picked elsewhere (a find's line, a job's next step) ask before they go up. `needed`
# ones do not sit out the rest after another line. A refusal is not the end: the owner asks again.
func claim_words(id: String, needed: bool, scene: Dictionary) -> bool:
	var why := "hush" if _hushed() else _blocker(scene, needed)
	if why == "":
		_refused.erase(id)
		picked.emit(id, "call")
		return true
	if not _refused.has(id):
		_refused[id] = why
		dropped.emit(id, why)
	return false


# A sound without words has its own, faster rule.
func claim_sound(speaking: bool) -> bool:
	if speaking or _since_sound < SOUND_GAP:
		return false
	_since_sound = 0.0
	return true


# `scene` says what this instant is like, see moment_watch.gd. Clocks always run; the scene is
# only read while a moment is waiting. A `scene` may be a glance: fighting, speaking and aloft, with
# `whole` to call for all of it in the step in which it matters.
func step(delta: float, scene: Dictionary = {}) -> Dictionary:
	_rest = maxf(0.0, _rest - delta)
	_since_hit += delta
	_since_said += delta
	_since_sound += delta
	_place_age += delta
	_since_boss += delta
	for moment in _since:
		_since[moment] += delta
	var hushed := _hushed()
	for moment in _waiting.keys():
		_count_fight(moment, delta, scene)
		# Only what is held waits through a quiet, and its wait has not started. Nor has a patient one's while the first
		# words are still fresh: nothing may be said then, however long a fight had held it before.
		if hushed or _first_words_hold(moment):
			_waiting[moment].age = 0.0
		elif _held_back(moment, scene):
			_waiting[moment].held += delta
		elif _waits_for_landing(moment):
			_waiting[moment].late += delta
		else:
			_waiting[moment].age += delta
		if _waiting[moment].age > float(MOMENTS[moment].wait) or _overtaken(moment, scene):
			dropped.emit(moment, _waiting[moment].why)
			_waiting.erase(moment)
	if hushed or not waiting():
		return {}
	var alone := _waiting.keys().filter(func(m): return MOMENTS[m].get("alone", false))
	var blocker := _blocker(scene, not alone.is_empty())
	# A boss does not sit out the rest after somebody's line, only its own gap, and neither does
	# a moment that names the quiet it needs.
	if blocker == "resting":
		alone = _waiting.keys().filter(func(m): return MOMENTS[m].get("boss", false) \
			or (MOMENTS[m].has("gap") and _since_said >= _gap_after_last(m)))
		if not alone.is_empty():
			blocker = _blocker(scene, true)
	# On the way to the next park the story goes on, whoever spoke last.
	var on_ride := _waiting.keys().filter(_on_ride) if scene.get("leaving", false) else []
	if not on_ride.is_empty() and not scene.get("speaking", false):
		alone = on_ride
		blocker = ""
	if blocker == "":
		_look_round(scene)
		var again := _come_again(scene) if alone.is_empty() else {}
		if not again.is_empty():
			return again
		return _pick(scene, alone) if not _waiting.is_empty() else {}
	for moment in _waiting:
		_waiting[moment].why = blocker
	return {}


func _on_ride(moment: String) -> bool:
	var rule: Dictionary = MOMENTS[moment]
	return rule.get("on_ride", false)


func _look_round(scene: Dictionary) -> void:
	if scene.has("whole"):
		scene.merge(scene.whole.call(), true)
		scene.erase("whole")


# A patient moment's wait does not run while a fight, an opening still owed or a line on air holds it.
func _held_back(moment: String, scene: Dictionary) -> bool:
	return float(_waiting[moment].held) < float(MOMENTS[moment].get("patient", 0.0)) \
		and (scene.get("fighting", false) or scene.get("speaking", false) or first_call_due(scene))


# A run's first words are nobody's silence yet.
func _quiet_for(seconds: float) -> bool:
	return _since_said >= seconds and _since_said < INF


# Once the rest is over, a flight or a card that is up no longer costs a remark its turn. Only what is over and stays
# true waits so (`keeps`).
func _waits_for_landing(moment: String) -> bool:
	var kept: Dictionary = _waiting[moment]
	var late: float = kept["late"]
	return _row_of(moment).has("keeps") and _quiet_for(REST_MIN) and late < LATE_S and kept["why"] in ["air", "screen"]


# The fight that a remark is about dies away while it waits. One that begins after a calm, or goes on past the lull, is
# another.
func _count_fight(moment: String, delta: float, scene: Dictionary) -> void:
	if scene.get("fighting", false):
		_waiting[moment].fought += delta
	else:
		_waiting[moment].calm = true


# Who waited for the landing and met the next fight or a blow on the way has nothing true left to say. A boss does.
func _overtaken(moment: String, scene: Dictionary) -> bool:
	var kept: Dictionary = _waiting[moment]
	var late: float = kept["late"]
	var age: float = kept["age"]
	var fought: float = kept["fought"]
	if late <= 0.0 or _row_of(moment).has("boss"):
		return false
	return _since_hit < age + late or scene.get("fighting", false) and (kept["calm"] or fought > FIGHT_LULL)


# The quiet that follows a pilot's first words.
func _first_words_hold(moment: String) -> bool:
	return _row_of(moment).has("patient") and _since_said < _quiet_after_last()


# What stands in the way of any line at all, or "".
func _blocker(scene: Dictionary, past_rest: bool) -> String:
	if _rest > 0.0 and not past_rest:
		return "resting"
	if _since_hit < HIT_QUIET:
		return "hit"
	if _place_age < PLACE_QUIET:
		return "arrived"
	if scene.get("speaking", false):
		return "speaking"
	return "air" if scene.get("aloft", false) else ""


# A line that was cut comes before anything new, once the screen is its own and no fight is on.
func _come_again(scene: Dictionary) -> Dictionary:
	if not scene.get("free", false) or scene.get("fighting", false):
		return {}
	for kept in _again:
		var speaker := String(kept.row.speaker)
		if speaker in PILOTS and speaker != scene.get("pilot", ""):
			continue
		last_pick = {"row": kept.row, "moment": kept.moment, "detail": {}, "over": [], "also_waiting": _waiting.keys()}
		_said_now(kept.row, kept.moment, scene)
		return kept.row
	return {}


# What saying a line changes.
func _said_now(row: Dictionary, moment: String, scene: Dictionary) -> void:
	var used := "%s/%d" % [moment, int(scene.get("act", 1))]
	_last = {"row": row, "moment": moment, "was": int(heard.get(row.id, -1)), "used": used}
	_again = _again.filter(func(kept): return kept.row.id != row.id)
	heard[row.id] = _run_no
	_heard_now = null
	_told.clear()
	picked.emit(String(row.id), moment)
	var marks: Array = recent.get(row.speaker, [])
	marks.append(String(row.get("family", "")).split(";", false))
	recent[row.speaker] = marks.slice(-KEPT)
	_last_speaker = row.speaker
	_said += 1
	_since_said = 0.0
	_rest = maxf(_draw_rest(int(scene.get("act", 1))), MOMENTS[moment].get("hush", {}).get(row.speaker, 0.0))
	_used_in_act[used] = int(_used_in_act.get(used, 0)) + 1
	_since[moment] = 0.0
	if MOMENTS[moment].get("boss", false):
		_since_boss = 0.0
	_answered = _is_answer(MOMENTS[moment])


# `alone` names the only waiting moments that may be answered now, if not all of them may.
func _pick(scene: Dictionary, alone: Array) -> Dictionary:
	var pair_waits := _pair_waits(scene)
	var owed := first_call_due(scene)
	var first_waits := _first_words_wait(scene)
	var candidates: Array = []
	# Whoever is passed over for another's turn says so, should their wait run out.
	for moment in _waiting:
		if not (alone.is_empty() or moment in alone):
			_waiting[moment].why = "resting" if _rest > 0.0 else "behind"
	for moment in (alone if not alone.is_empty() else _waiting.keys()):
		var rule: Dictionary = MOMENTS[moment]
		var why := ""
		if _spent(moment, rule, scene):
			why = "share"
		elif _answered and _is_answer(rule) and not _quiet_for(LONG_QUIET):
			why = "answered"
		elif owed and (moment == "pair_setup" or rule.get("greeting", false) \
				or float(_waiting[moment].held) < float(rule.get("patient", 0.0))) \
				or first_waits and not _before_first_words(rule):
			why = "opening"
		elif _place_age < float(rule.get("after_arrival", 0.0)):
			why = "arrived"
		elif rule.get("odds", false) and not _odds(moment, scene):
			why = "odds"
		_waiting[moment].why = why if why != "" else "nofit"
		if why != "":
			continue
		var chosen = _waiting[moment].get("row")
		var facts := _facts_of(moment, scene)
		for row in ([chosen] if chosen != null else _in_turn(moment, rule, scene)):
			var speaker := String(row.speaker)
			if pair_waits and moment != "pair_setup" and not rule.get("on_ride", false) and not _leads(rule) and speaker == scene.get("pilot", ""):
				continue
			if not (rule.get("carries", false) or _fits(row, rule, facts, scene)):
				continue
			var other_side := is_other_side(speaker)
			var past: bool = rule.get("after_fight", false)
			var room := "free_urgent" if rule.get("in_fight", false) else ("free_marks" if past else ("free_fight" if other_side else "free"))
			if owed and rule.get("first_call", false):
				room = "free_first"
			if rule.get("on_ride", false):
				room = "free_ride"
			if not scene.get(room, false):
				_waiting[moment].why = "screen"
			elif scene.get("fighting", false) and not (rule.get("in_fight", false) or rule.get("on_ride", false) or other_side or past):
				_waiting[moment].why = "fight"
			else:
				candidates.append(_ranked(row, moment, rule))
	if candidates.is_empty():
		return {}
	if candidates.any(func(c): return MOMENTS[c.moment].get("before_greetings", false)):
		candidates = candidates.filter(func(c): return not MOMENTS[c.moment].get("greeting", false))
	_let_lead(candidates)
	_share_with_crew(candidates)
	candidates.sort_custom(_before)
	var best: Dictionary = candidates[0]
	var row: Dictionary = best.row
	last_pick = {"row": row, "moment": best.moment, "detail": _waiting[best.moment].detail,
		"over": candidates.slice(1).map(func(c): return c.row.id),
		"also_waiting": _waiting.keys().filter(func(m): return m != best.moment)}
	_said_now(row, best.moment, scene)
	# Whatever else happened in the same breath is not saved for later, save what is first or patient.
	for moment in _waiting.keys():
		if moment == best.moment or not (MOMENTS[moment].get("first", false) or MOMENTS[moment].has("patient")):
			if moment != best.moment:
				var fitted := candidates.any(func(c): return c.moment == moment)
				dropped.emit(moment, "outranked" if fitted else String(_waiting[moment].why))
			_waiting.erase(moment)
	return row


# A pilot's first words wait for room on the screen. A remark meanwhile would put a whole rest before them, so only
# what cannot wait goes first: a warning, a boss, a line owed as it happens, or a crew that has waited long enough.
static func _before_first_words(rule: Dictionary) -> bool:
	return _leads(rule) or rule.has("patient") or rule.get("in_fight", false) or rule.get("boss", false) or rule.get("alone", false)


# The quiet a moment that names its own needs after the last line.
func _gap_after_last(moment: String) -> float:
	return maxf(float(MOMENTS[moment].gap), _quiet_after_last())


func _quiet_after_last() -> float:
	return float(_row_of(String(_last.get("moment", ""))).get("quiet_after", 0.0))


static func _leads(rule: Dictionary) -> bool:
	return rule.get("first_call", false) or rule.get("first", false)


# What a row still owes an answer to, or "".
static func question(row: Dictionary) -> String:
	for need in row.get("needs", []):
		if String(need).begins_with("not_yet="):
			return String(need).trim_prefix("not_yet=")
	return ""


func _heard_answer(asked: String) -> bool:
	var ids: Array = _asks.get(asked, [])
	return ids.any(func(id: String) -> bool: return heard.has(id))


# One answer an evening, and the earliest one still owed goes first.
func _out_of_turn(asked: String, facts: Dictionary) -> bool:
	if facts.get("told_tonight", false):
		return true
	for earlier in MomentRows.QUESTIONS:
		if earlier == asked:
			return false
		if earlier in facts.get("not_yet", []) and not _heard_answer(String(earlier)):
			return true
	return false


# A speaker with a quiet line that leads says it before their other quiet lines.
func _let_lead(candidates: Array) -> void:
	var leading := {}
	for c in candidates:
		if MOMENTS[c.moment].get("quiet", false) and _leads_quiet(c.row):
			leading[c.row.speaker] = true
	for i in range(candidates.size() - 1, -1, -1):
		var c: Dictionary = candidates[i]
		if leading.has(c.row.speaker) and MOMENTS[c.moment].get("quiet", false) and not _leads_quiet(c.row):
			candidates.remove_at(i)


# Who speaks comes before what is said: of a moment that a crew and others could answer, only one side's lines stay,
# so neither wins by having more of them. A side with nothing new gives way, and a leading line nobody ever heard is not put off.
func _share_with_crew(candidates: Array) -> void:
	for moment: String in _waiting:
		var crew := candidates.filter(func(c: Dictionary) -> bool: return c.moment == moment and c.row.speaker in CREWS)
		var others := candidates.filter(func(c: Dictionary) -> bool: return c.moment == moment and not c.row.speaker in CREWS)
		if crew.is_empty() or others.is_empty():
			continue
		var fresh := func(c: Dictionary) -> bool: return c.fresh
		var crews_turn := posmod(hash([_run_seed, moment, _said]), CREW_SHARE) == 0
		if crew.any(fresh) != others.any(fresh):
			crews_turn = crew.any(fresh)
		elif crew.any(func(c: Dictionary) -> bool: return c.last < 0 and _leads_quiet(c.row)):
			crews_turn = true
		for c: Dictionary in others if crews_turn else crew:
			candidates.erase(c)


static func _leads_quiet(row: Dictionary) -> bool:
	return Array(String(row.get("family", "")).split(";", false)).any(func(mark): return mark.begins_with("lead:"))


static func _is_answer(rule: Dictionary) -> bool:
	return not (rule.get("quiet", false) or rule.get("set_piece", false))


# The rows that may be looked at now: of a moment told in order, only the next one.
func _in_turn(moment: String, rule: Dictionary, scene: Dictionary) -> Array:
	var rows: Array = _rows_by_moment.get(moment, [])
	if rule.has("also"):
		rows = rows + _rows_by_moment.get(rule.also, [])
	if rule.get("plainest_first", false) and not rows.is_empty() and not heard.has(rows[0].id):
		return [rows[0]]
	if not rule.get("first_call", false):
		return rows
	for row in rows:
		if row.speaker == scene.get("pilot", "") and not heard.has(row.id):
			return [row]
	return []


# What a waiting moment's rows are checked against.
func _facts_of(moment: String, scene: Dictionary) -> Dictionary:
	var facts: Dictionary = (scene.get("facts", {}) as Dictionary).merged(_waiting[moment].detail, true)
	facts.merge(_counts(), true)
	return facts


func _counts() -> Dictionary:
	var counts := {}
	for fact in COUNTED:
		counts[fact] = 0
	for entry in _counting:
		if int(heard.get(entry[0].id, -1)) == _run_no:
			for fact in entry[1]:
				counts[fact] += 1
	return counts


# Whether one of the line's marks shuts it out for now.
func _marked_out(speaker: String, family: String) -> bool:
	var lately: Array = recent.get(speaker, [])
	for mark in family.split(";", false):
		var kind := mark.get_slice(":", 0) if ":" in mark else "once"
		var about := mark.get_slice(":", 1)
		var shut := false
		if kind == "near":
			shut = lately.slice(-NEAR).any(func(marks): return mark in marks)
		elif kind.begins_with("not"):
			var back := int(kind.trim_prefix("not")) - 1
			shut = lately.size() >= back and lately.slice(-back).all(func(marks): return mark in marks)
		elif kind == "gap":
			shut = speaker == _last_speaker
		elif kind == "before" or kind == "after":
			shut = _has_been(speaker, about) != (kind == "after")
		elif kind.begins_with("all"):
			shut = _carrying(_this_run(), mark) >= int(kind.trim_prefix("all"))
		else:
			var own := _this_run().filter(func(row): return row.speaker == speaker)
			shut = _carrying(own, mark) >= (int(kind.trim_prefix("max")) if kind.begins_with("max") else 1)
		if shut:
			return true
	return false


func _has_been(speaker: String, moment: String) -> bool:
	if "." in moment:
		return heard.has(moment)
	if moment == "turn" and MomentRows.CHANGED_BY.has(speaker):
		return heard.has(MomentRows.CHANGED_BY[speaker])
	return _this_run().any(func(row): return row.speaker == speaker and row.moment == moment)


func _this_run() -> Array:
	if _heard_now == null:
		_heard_now = _all_rows.filter(func(row): return int(heard.get(row.id, -1)) == _run_no)
	return _heard_now


static func _carrying(rows: Array, mark: String) -> int:
	return rows.filter(func(row): return mark in String(row.get("family", "")).split(";", false)).size()


func _spent(moment: String, rule: Dictionary, scene: Dictionary) -> bool:
	if rule.has("every") and float(_since.get(moment, INF)) < float(rule.every):
		return true
	if rule.get("boss", false) and _since_boss < BOSS_APART:
		return true
	return rule.has("per_act") and int(_used_in_act.get("%s/%d" % [moment, int(scene.get("act", 1))], 0)) >= int(rule.per_act)


func _fits(row: Dictionary, rule: Dictionary, facts: Dictionary, scene: Dictionary) -> bool:
	if int(heard.get(row.id, -1)) == _run_no or (heard.has(row.id) and int(row.get("rests", RESTS)) >= ONCE):
		return false
	var asked := question(row)
	if asked != "" and _out_of_turn(asked, facts):
		return false
	var acts: Array = row.get("act", [])
	if not acts.is_empty() and not acts.has(int(scene.get("act", 1))):
		return false
	var speaker := String(row.speaker)
	var pilot := String(scene.get("pilot", ""))
	if rule.get("named_only", false):
		if speaker != String(facts.get("by", "")):
			return false
	elif speaker in PILOTS and speaker != pilot:
		return false
	# A crew is at work in its park, never in the arena behind it.
	if speaker in CREWS and (speaker != scene.get("crew", "") or scene.get("boss", "") != ""):
		return false
	if speaker in BOSSES and speaker != scene.get("boss", "") and not (speaker in MomentRows.ROAMING and row.has("thing")):
		return false
	# A machine or a neighbour speaks when the moment is theirs, or when such a machine is near.
	if MomentRows.VOICES.has(speaker):
		var kind := speaker.trim_prefix("fleet_")
		var by := String(facts.get("by", ""))
		if by != kind if by != "" else not kind in scene.get("machines", []):
			return false
	if String(row.get("pilot", "")) not in ["", pilot]:
		return false
	if rule.get("earlier_park", false) and (speaker in CREWS or (MomentRows.VOICES.has(speaker) and not speaker.begins_with("fleet_"))):
		var here: Array = scene.get("here", [])
		if (row.get("needs", []) as Array).any(func(need): return String(need).get_slice(">", 0).get_slice("=", 0) in here):
			return false
	var place := String(scene.get("place", ""))
	if not rule.get("first_call", false) and String(row.get("place", "")) not in ["", place]:
		return false
	var thing := String(row.get("thing", ""))
	if thing != "" and not ThingRows.stands(thing, place, facts):
		return false
	if not rule.get("fixed", false) and _marked_out(speaker, String(row.get("family", ""))):
		return false
	if int(row.get("words", 0)) > int(rule.get("words", WORDS)) and not rule.get("first_call", false):
		return false
	if rule.get("on_ride", false) and int(row.get("words", 0)) > int(scene.get("ride_words", WORDS)):
		return false
	var follows := String(row.get("follows", ""))
	if follows != "" and int(heard.get(follows, _run_no)) >= _run_no:
		return false
	return _needs_hold(row, rule, facts)


# An opening asks for a pilot's first run. Until a line of it was heard in an earlier one, every run is that.
func _needs_hold(row: Dictionary, rule: Dictionary, facts: Dictionary) -> bool:
	var needs: Array = row.get("needs", [])
	if rule.get("first_call", false) and not _rows_by_moment.get(row.moment, []).any(func(other):
			return other.speaker == row.speaker and int(heard.get(other.id, _run_no)) != _run_no):
		needs = needs.filter(func(need): return not need in FIRST_RUN)
	return needs.all(func(need): return RunFacts.holds(facts, need))


# What has been heard, without the line just said, which nobody has read yet.
func heard_but_last() -> Dictionary:
	var out := heard.duplicate()
	if not _last.is_empty():
		out.erase(_last.row.id)
		if _last.was >= 0:
			out[_last.row.id] = _last.was
	return out


# Whether this pilot still owes the line that opens a new game.
func first_call_due(scene: Dictionary) -> bool:
	_look_round(scene)
	var facts: Dictionary = scene.get("facts", {})
	for moment in _first_calls(String(scene.get("pilot", ""))):
		for row in _in_turn(moment, MOMENTS[moment], scene):
			if _needs_hold(row, MOMENTS[moment], facts):
				return true
	return false


# A pilot's first words are next: nothing but a fight, a jump or the screen keeps them now. Only words that can be said
# here count, and none after the first: a card that made way for those would never see them go.
func first_words_next(scene: Dictionary) -> bool:
	return _rest <= 0.0 and not _hushed() and _first_words_wait(scene, true)


# Whether a pilot who has said nothing yet has words waiting that fit. `in_time`: and may be said this long after arrival.
func _first_words_wait(scene: Dictionary, in_time := false) -> bool:
	for moment: String in _first_calls(String(scene.get("pilot", ""))):
		var rule := _row_of(moment)
		if not _waiting.has(moment) or in_time and _place_age < float(rule.get("after_arrival", 0.0)):
			continue
		_look_round(scene)
		var facts := _facts_of(moment, scene)
		for row: Dictionary in _in_turn(moment, rule, scene):
			if _fits(row, rule, facts, scene):
				return true
	return false


static func _row_of(moment: String) -> Dictionary:
	return MOMENTS.get(moment, {})


func _first_calls(pilot: String) -> Array:
	return _first_moments.filter(func(moment): return told_of(moment, pilot) == 0)


# A pilot's first line in the game has first call: until it is said, that pilot says nothing else.
func _pair_waits(scene: Dictionary) -> bool:
	if not _pair_due(scene):
		return false
	var pilot := String(scene.get("pilot", ""))
	return _rows_by_moment.get("pair_setup", []).any(func(row):
		return row.speaker == pilot and int(heard.get(row.id, -1)) != _run_no \
			and ((row.get("act", []) as Array).is_empty() or row.act.has(int(scene.get("act", 1)))))


func _pair_due(scene: Dictionary) -> bool:
	return _odds("pair_setup", scene)


# Certain on a pilot's first run, later in one run out of PAIR_ODDS.
func _odds(moment: String, scene: Dictionary) -> bool:
	return int(scene.get("pilot_runs", 1)) < 2 or posmod(hash([_run_seed, moment]), PAIR_ODDS) == 0


func _ranked(row: Dictionary, moment: String, rule: Dictionary) -> Dictionary:
	var last := int(heard.get(row.id, -1))
	var specific: int = (row.get("needs", []) as Array).size()
	if "after:turn" in String(row.get("family", "")).split(";", false):
		specific += 1
	for key in ["place", "pilot", "follows", "thing"]:
		# A pilot's own name in the pilot column says nothing more than who speaks.
		if String(row.get(key, "")) != "" and not (key == "pilot" and row.pilot == row.speaker):
			specific += 1
	return {"row": row, "moment": moment, "first": _leads(rule), "specific": specific, "rank": int(rule.rank), "last": last,
		"fresh": last < 0 or _run_no - last > int(row.get("rests", RESTS)),
		"draw": hash([_run_seed, String(row.id)])}


# A line still resting from an earlier run comes only if nothing else fits; then the one heard
# longest ago.
static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.first != b.first:
		return a.first
	if a.fresh != b.fresh:
		return a.fresh
	for key in ["specific", "rank"] if a.fresh else ["rank"]:
		if a[key] != b[key]:
			return a[key] > b[key]
	for key in ["last", "draw"]:
		if a[key] != b[key]:
			return a[key] < b[key]
	return String(a.row.id) < String(b.row.id)


# 30 to 45 seconds, about 45 between lines with the wait for a moment.
func _draw_rest(act: int) -> float:
	var rest := REST_MIN + posmod(hash([_run_seed, _said, "rest"]), REST_SPREAD)
	return rest * 2.0 if act >= QUIET_ACT else rest
