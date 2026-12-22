extends SceneTree

const T := preload("res://tests/support/t.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Director := preload("res://src/world/event_director.gd")
const FAR := Vector3(3000, 1, 3000)
const OPENERS := ["plunge_pool_flood", "wasteway_flash_flood", "tailings_slump", "cenote_drain", "fin_rim_collapse", "needle_strikes"]

var t := T.new("park_event_rhythm_test")


class Map:
	var park: Dictionary


func _initialize() -> void:
	_route_key()
	for stage in range(1, ParkDefs.COUNT + 1):
		var def := ParkDefs.of(stage)
		var map := Map.new()
		map.park = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % def.map))
		var first_s: Vector2i = ParkDefs.EVENT_RHYTHMS[def.map].first_s
		var firsts := {}
		for seed_n in [7, 24, 81, 99]:
			var warning := _first(seed_n, def, map)
			firsts[warning] = true
			t.check("%s gives a seeded opening before tier one" % def.map, warning >= first_s.x and warning <= first_s.y, str(warning))
		t.check("%s opening varies" % def.map, firsts.size() > 1, str(firsts))
		for alt in [true, false]:
			# Use the opposite director seed so a dropped run choice cannot pass.
			var selected := _director(7 if alt else 8, def.merged({"alternate_opening": alt}), map)
			var expected: String = ParkDefs.EVENT_RHYTHMS[def.map]["alternate" if alt else "opening"]
			selected.advance(1.0, FAR, Vector3.ZERO)
			var facts := selected.advance(28.0, FAR, Vector3.ZERO)
			t.check("%s honours the run's opening %s" % [def.map, expected], facts.any(func(f): return f.id == expected and f.kind == "announced"), str(facts.size()))
		var reference := []
		var other := []
		for hz in [60, 90, 120]:
			var observed := _timeline(stage, def, map, hz)
			if reference.is_empty():
				reference = observed
			t.eq("%s warnings keep their order and second at %d Hz" % [def.map, hz], observed, reference)
			var second := _timeline(stage, def, map, hz, 8)
			if other.is_empty():
				other = second
			t.eq("%s alternate order and times at %d Hz" % [def.map, hz], second, other)
			_reaction(def, map, hz)
			_rising_threat(stage, def, map, hz)
			_active_entry(def, map, hz)
			_warden_fight(def, map, hz)
	quit(t.verdict())


func _route_key() -> void:
	var flow := Flow.new()
	var run := RunState.new()
	flow.ctx = {"run": run, "root": {"test_mode": true}, "stages": ParkDefs}
	run.stage = 2
	for value in [8, 9]:
		run.run_seed = value
		t.check("an unseeded route ignores generated run id %d" % value, not flow.stage_def().alternate_opening)
	run.run_seed_override = 7
	t.check("a fixed route uses the chosen beat", flow.stage_def().alternate_opening)
	flow.free()


func _director(seed_n: int, def: Dictionary, map: Map) -> Director:
	return Director.new(seed_n, def, map, 14.0, func(_x, _z): return 0.0)


func _first(seed_n: int, def: Dictionary, map: Map) -> int:
	var director := _director(seed_n, def, map)
	for _second in 30:
		for fact in director.advance(1.0, FAR, Vector3.ZERO):
			if fact.kind == "announced" and fact.family != "weather":
				return roundi(fact.time_s)
	return -1


func _timeline(stage: int, def: Dictionary, map: Map, hz: int, seed_n := 7) -> Array:
	var label := "%s seed %d at %d Hz" % [def.map, seed_n, hz]
	var director := _director(seed_n, def, map)
	var warnings := []
	var started := {}
	var gap_s: Vector2i = ParkDefs.EVENT_RHYTHMS[def.map].gap_s
	var last := -INF
	var spaced := true
	var lead_ok := true
	var opening: String = OPENERS[stage - 1]
	if seed_n == 8:
		var primary := opening
		opening = ParkDefs.EVENT_RHYTHMS[def.map].alternate
		var kinds := {}
		for row in map.park.event_rows:
			kinds[row.id] = row.kind
		if opening != primary:
			t.check(label + "changes the opening hazard", kinds.has(opening) and kinds[opening] != kinds[primary])
		else:
			t.check(label + "uses the sole clock-tier hazard", kinds.has(opening))
	var front: String = map.park.weather_rows[1].id
	var dt := 1.0 / hz
	for frame in 100 * hz:
		var tier := 0 if frame < 30 * hz else 3
		for fact in director.advance(dt, FAR, Vector3.ZERO, {"clock_tier": tier, "pilot_lines": []}):
			if fact.kind == "announced" and fact.row.trigger.on == "clock_tier":
				spaced = spaced and fact.time_s - last >= gap_s.x - 0.000001
				last = fact.time_s
				var lead: float = fact.row.lead_s if fact.family == "weather" else fact.row.telegraph.lead_s
				lead_ok = lead_ok and fact.seconds >= lead - 0.000001
				warnings.append([fact.id, roundi(fact.time_s * 1000.0)])
			elif fact.kind == "started":
				started[fact.id] = true
	t.check(label + " opens with the park's own warning", not warnings.is_empty() and warnings[0][0] == opening and started.has(opening), str(warnings))
	var clock_rows := 0
	for row in map.park.event_rows:
		if row.trigger.on == "clock_tier":
			clock_rows += 1
	for row in map.park.weather_rows:
		if row.trigger.on == "clock_tier":
			clock_rows += 1
	t.check(label + " clock warnings are spaced and keep full lead", warnings.size() >= mini(3, clock_rows) and spaced and lead_ok)
	t.check(label + " the passing front lands over the local sky", started.has(front), str(started.keys()))
	return warnings


func _reaction(def: Dictionary, map: Map, hz: int) -> void:
	var director := _director(7, def, map)
	var dt := 1.0 / hz
	var label := "%s at %d Hz" % [def.map, hz]
	director.advance(dt, FAR, Vector3.ZERO)
	for row in map.park.event_rows:
		if row.trigger.on == "activity":
			director.notify_activity(row.trigger.value)
		elif row.trigger.on == "warden_phase":
			director.notify_warden_phase(row.trigger.value)
		else:
			continue
		var facts := director.advance(dt, FAR, Vector3.ZERO)
		t.check(label + " answers " + row.id + " without waiting for the clock", facts.any(func(f): return f.kind == "announced" and f.id == row.id))
	director.notify_warden_phase("broken")
	var quiet := true
	for frame in 20 * hz - 1:
		for fact in director.advance(dt, FAR, Vector3.ZERO, {"clock_tier": 4}):
			quiet = quiet and fact.kind not in ["announced", "started"]
	t.check(label + " stays quiet at the open gate", quiet)


func _rising_threat(stage: int, def: Dictionary, map: Map, hz: int) -> void:
	var director := _director(7, def, map)
	var dt := 1.0 / hz
	director.advance(dt, FAR, Vector3.ZERO)
	var facts := director.advance(dt, FAR, Vector3.ZERO, {"clock_tier": 3})
	var opening: String = OPENERS[stage - 1]
	t.check("%s at %d Hz warns immediately when the opening tier is already live" % [def.map, hz],
		facts.any(func(f): return f.kind == "announced" and f.id == opening))
	var spaced := true
	for frame in ParkDefs.EVENT_RHYTHMS[def.map].gap_s.x * hz - 1:
		for fact in director.advance(dt, FAR, Vector3.ZERO):
			if fact.kind == "announced" and fact.row.trigger.on == "clock_tier":
				spaced = false
	t.check("%s at %d Hz keeps the gap after an early warning" % [def.map, hz], spaced)


func _active_entry(def: Dictionary, map: Map, hz: int) -> void:
	var director := _director(7, def, map)
	director.set_clock_tier(1)
	var due := []
	for row in map.park.event_rows:
		if row.trigger.on == "clock_tier" and row.trigger.value == 1:
			due.append(row.id)
	# The ambient sky takes one slot alongside the cues already due on entry.
	for frame in due.size() + 1:
		for fact in director.advance(1.0 / hz, FAR, Vector3.ZERO):
			if fact.kind == "announced":
				due.erase(fact.id)
	t.check("%s at %d Hz keeps the first tier's cues together on a hot start" % [def.map, hz], due.is_empty(), str(due))


# A fight normally reserves its yard. A long ride can reserve the entire park.
func _warden_fight(def: Dictionary, map: Map, hz: int) -> void:
	var director := _director(7, def, map)
	var dt := 1.0 / hz
	var label := "%s at %d Hz" % [def.map, hz]
	director.advance(dt, FAR, Vector3.ZERO)
	var facts := director.advance(dt, FAR, Vector3.ZERO, {"clock_tier": 3})
	t.check(label + " has a warning up when the Warden wakes", _clock_facts(facts, ["announced"]) > 0)
	var reserve: bool = map.park.landmark.warden.get("quiet_park", false)
	var near := {"clock_tier": 4, "warden_at": FAR + Vector3(Director.PARK_FIGHT_M - 1.0, 0, 0)}
	var far := {"clock_tier": 4, "warden_at": FAR + Vector3(Director.PARK_FIGHT_M + 1.0, 0, 0)}
	facts = director.advance(dt, FAR, Vector3.ZERO, near)
	t.check(label + " takes that warning back", _clock_facts(facts, ["ended"]) > 0)
	var clock := 0
	for frame in 60 * hz:
		clock += _clock_facts(director.advance(dt, FAR, Vector3.ZERO, near), ["announced", "started"])
	t.eq(label + " starts nothing by the clock during the fight", clock, 0)
	for row in map.park.event_rows:
		if row.trigger.on != "warden_phase":
			continue
		director.notify_warden_phase(row.trigger.value)
		facts = director.advance(dt, FAR, Vector3.ZERO, near)
		var announced := facts.any(func(f): return f.kind == "announced" and f.id == row.id)
		t.eq(label + " observes the fight rule for " + row.id, announced, not reserve)
	clock = 0
	for frame in 30 * hz:
		clock += _clock_facts(director.advance(dt, FAR, Vector3.ZERO, far), ["announced"])
	if reserve:
		_live_front(def, map, hz, far)
		t.eq(label + " rides outside the yard stay quiet", clock, 0)
		director.notify_warden_phase("broken")
		for frame in 50 * hz:
			clock += _clock_facts(director.advance(dt, FAR, Vector3.ZERO, {"clock_tier": 4}), ["announced"])
		t.check(label + " resumes after the gate clears", clock > 0)
	else:
		t.check(label + " comes back for a player who ran off", clock > 0)


func _live_front(def: Dictionary, map: Map, hz: int, fight: Dictionary) -> void:
	var director := _director(7, def, map)
	var front: String = map.park.weather_rows[1].id
	var dt := 1.0 / hz
	for frame in 100 * hz:
		var tier := 0 if frame < 30 * hz else 3
		for fact in director.advance(dt, FAR, Vector3.ZERO, {"clock_tier": tier}):
			if fact.kind == "started" and fact.id == front:
				var facts := director.advance(dt, FAR, Vector3.ZERO, fight)
				t.check("%s clears as the fight starts at %d Hz" % [front, hz], facts.any(func(f): return f.id == front and f.kind == "ended"))
				return
	t.check("front reached the fight", false)


func _clock_facts(facts: Array, kinds: Array) -> int:
	return facts.filter(func(f): return f.kind in kinds and f.row.trigger.on == "clock_tier").size()
