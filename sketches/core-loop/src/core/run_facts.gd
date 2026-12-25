extends RefCounted

# What the player did in this run, saved with the run. A fact that is not there did not happen,
# so a save from before a fact existed still loads. Whoever sees it happen sets it, anybody asks:
#
#   RunFacts.note(ctx.run, "water_on")                   set; a value and a map id may follow
#   RunFacts.happened(ctx.run, "water_on")               ask; "kindness>=2" and "freed=kest" too
#   RunFacts.add(ctx.run, "freed", "kest", map_id)        set one more on a list
#   RunFacts.bump(ctx.run, "kindness", map_id)            set one more of a count
#
# A line may only ask for a name in NAMES, so a new fact gets its row there.
#
# In a need, "fact", "fact=true" and "fact=1" all say it happened. "fact=false" and "fact=0"
# say the player met it and did not do it: whoever owns the place notes false once the ball has
# passed. A fact nobody noted answers neither.

const KEY := "facts"
const WHERE := "fact_places"

# name -> what it holds.
const NAMES := {
	"lunch_eaten": "yes or no",
	"freed": "list",
	"bell_rung": "yes or no",
	"brindle_hooked": "yes or no",
	"lamp_taken": "yes or no",
	"bolt_home": "yes or no",
	"storm_run": "yes or no",
	"cable_kites": "list",
	"rival_1": "finished, spared or missed",
	"rival_2": "finished, spared or missed",
	"rival_3": "finished, spared or missed",
	"rival_4": "finished, spared or missed",
	"rogue_crane": "finished, spared or missed",
	"rogue_skip": "finished, spared or missed",
	"rogue_tender": "finished, spared or missed",
	"rival_1_met": "yes or no",
	"rival_1_mark": "slammed, hooked or rammed",
	"rival_2_met": "yes or no",
	"rival_2_mark": "slammed, hooked or rammed",
	"rival_3_met": "yes or no",
	"rival_3_mark": "slammed, hooked or rammed",
	"rival_finished": "yes or no",
	"rival_spared": "yes or no",
	"rival_back": "yes or no",
	"net_mended": "yes or no",
	"kindness": "count",
	"sat_with": "a name",
	"cage_closed": "yes or no",
	"camp_guest": "yes or no",
	"carrying": "a name",
	"keeps_line": "yes or no",
	"water_on": "yes or no",
	"hoist_on": "yes or no",
	"sails_out": "yes or no",
	"warden_beaten": "yes or no",
	"brindle_beaten": "yes or no",
	"run_died": "yes or no",
	# last_day.gd notes these when a run starts, from what the profile keeps.
	"mornings": "count",
	"last_killer": "a name",
	"last_place": "a map id",
	# The rest are not noted in a run; line_memory.gd and line_director.gd work them out.
	"runs": "count",
	"pilot_runs": "count",
	"first_win": "yes or no",
	"brindle_done": "yes or no",
	"dam_done": "yes or no",
	"flume_done": "yes or no",
	"dam_clears": "count",
	"flume_clears": "count",
	"died_here": "yes or no",
	"scrape_left": "yes or no",
	"joined": "list",
	"name_slips": "count",
	"packed": "count",
	"evening": "count",
	"not_yet": "list",
	"all_home": "yes or no, lasting",
}


# Whether anything ever sets `fact`. "last_fact" asks about the run before.
static func known(fact: String) -> bool:
	return NAMES.has(fact) or (fact.begins_with("last_") and NAMES.has(fact.trim_prefix("last_")))


static func note(run, fact: String, value: Variant = true, place := "") -> void:
	var facts := of(run)
	facts[fact] = value
	run.extra[KEY] = facts
	_mark(run, fact, place)


static func add(run, fact: String, item: String, place := "") -> void:
	var list: Array = (of(run).get(fact, []) as Array).duplicate()
	if not list.has(item):
		list.append(item)
	note(run, fact, list, place)


static func bump(run, fact: String, place := "") -> void:
	note(run, fact, int(of(run).get(fact, 0)) + 1, place)


# What one fact holds, without copying the rest, for whoever asks every frame.
static func value(run, fact: String, otherwise: Variant = null) -> Variant:
	var got: Variant = run.extra.get(KEY)
	return (got as Dictionary).get(fact, otherwise) if got is Dictionary else otherwise


static func happened(run, need: String) -> bool:
	return holds(of(run), need)


static func of(run) -> Dictionary:
	var got: Variant = run.extra.get(KEY)
	return (got as Dictionary).duplicate(true) if got is Dictionary else {}


# fact name -> the map ids it happened in.
static func places(run) -> Dictionary:
	var got: Variant = run.extra.get(WHERE)
	return (got as Dictionary).duplicate(true) if got is Dictionary else {}


# A list counts its items for >= and holds its values for =.
static func holds(facts: Dictionary, need: String) -> bool:
	var at := need.find(">=")
	if at > 0:
		var counted: Variant = facts.get(need.left(at))
		if counted == null:
			return false
		var size := float((counted as Array).size()) if counted is Array else float(counted)
		return size >= float(need.substr(at + 2))
	at = need.find("=")
	if at > 0:
		var got: Variant = facts.get(need.left(at))
		var want := need.substr(at + 1)
		if want == "false" or want == "0":
			return got != null and not _done(got)
		if want == "true" or (want == "1" and got is bool):
			return _done(got)
		if got is Array:
			return (got as Array).has(want)
		# A count read back from a save is a float.
		if got is float and got == floorf(got):
			got = int(got)
		return got != null and str(got) == want
	return _done(facts.get(need))


static func _done(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return value
		TYPE_INT, TYPE_FLOAT:
			return value != 0
		TYPE_STRING:
			return value != ""
		TYPE_ARRAY:
			return not (value as Array).is_empty()
	return true


static func _mark(run, fact: String, place: String) -> void:
	if place == "":
		return
	var where := places(run)
	var list: Array = where.get(fact, [])
	if not list.has(place):
		list.append(place)
	where[fact] = list
	run.extra[WHERE] = where
