extends SceneTree

# guards: src/core/greeting_rows.gd again
# What is told over an evening, by the shipped rows alone: on a first run every pilot has words for every way out of a
# park, also for a short throw, and three runs in a row open no park with the same words.

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/core/line_director.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const GreetingRows := preload("res://src/core/greeting_rows.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const WAYS_OUT := ["park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
# The longest line that can be read on a throw.
const THROW_WORDS := 9
# One throw is over in about three seconds.
const SHORT_THROW_WORDS := {"park_islands": 5}
const AGAIN_WORDS := 12
const RUNS := 3

var _t := T.new("evening_lines_test")


@warning_ignore_start("return_value_discarded")
func _initialize() -> void:
	for pilot: String in Director.PILOTS:
		_t.eq("on a first run %s has words on every throw out of a park" % pilot, _silent_ways(pilot), [])
	for place: String in SHORT_THROW_WORDS:
		var long := LineRows.ROWS.filter(func(row: Dictionary) -> bool:
			return row["moment"] == "own_story" and row.get("place", "") == place and int(row["words"]) > int(SHORT_THROW_WORDS[place]))
		_t.eq("what is told on the short throw out of %s fits into it" % place, long.map(func(row: Dictionary) -> String: return row["id"]), [])
	_greetings()
	print("evening_lines_test: %s" % ("PASS" if _t.verdict() == 0 else "FAIL"))
	quit(_t.verdict())


# The parks a pilot leaves without a word, in one first run through all of them with nobody else joined.
func _silent_ways(pilot: String) -> Array[String]:
	var silent: Array[String] = []
	var director := Director.new(LineRows.ROWS)
	director.start_run(7, 1, {})
	for stage: int in range(1, ParkDefs.DEFS.size() + 1):
		var place := String(ParkDefs.DEFS[stage - 1]["map"])
		if not place in WAYS_OUT:
			continue
		director.enter_place()
		director.notice("own_story")
		var row := director.step(0.1, {"leaving": true, "free_ride": true, "aloft": true, "ride_words": int(SHORT_THROW_WORDS.get(place, THROW_WORDS)),
			"act": ParkDefs.world_of(stage), "pilot": pilot, "pilot_runs": 1, "place": place,
			"facts": {"runs": 0, "pilot_runs": 0, "joined": [], "place": place.trim_prefix("park_")}})
		if row.is_empty():
			silent.append(place)
	return silent


func _greetings() -> void:
	var first := {}
	for row: Dictionary in LoreRows.ROWS:
		if row["kind"] == "exchange" and not first.has(row["zone"]):
			first[row["zone"]] = row
	_t.check("there are parks that greet", not first.is_empty())
	for zone: String in first:
		var heard := {}
		var bad: Array[String] = []
		for visits: int in RUNS:
			var again := GreetingRows.again(zone, visits)
			var row: Dictionary = first[zone] if again.is_empty() else again
			var words := LoreRows.spoken(row)
			heard[words] = true
			# A park's very first greeting has a longer limit of its own.
			var most := LoreRows.EXCHANGE_LINE_WORD_CAP if again.is_empty() else AGAIN_WORDS
			if words.split(" ", false).size() > most or LoreRows.voice_of(row) == "":
				bad.append("after %d visits" % visits)
		_t.eq("%s greets on three visits in a row with different words" % zone, heard.size(), RUNS)
		_t.eq("%s greets in few words and a known voice" % zone, bad, [])
@warning_ignore_restore("return_value_discarded")
