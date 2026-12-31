extends SceneTree
# guards: src/world/park/park_schema.gd _stay_row validate
# guards: src/core/park_events.gd answers

# A row that is off stays in its park. The director never picks it by itself, by clock, by Warden
# phase or by activity, and trigger_event starts it only if the table gives it to a hand. An off or empty opening leaves the park's pace
# alone, and a row that waits for the Warden to be down survives the break.

const Director := preload("res://src/world/event_director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkEvents := preload("res://src/core/park_events.gd")
const Schema := preload("res://src/world/park/park_schema.gd")
const T := preload("res://tests/support/t.gd")
const FAR := Vector3(1000.0, 1.0, 1000.0)
const H := 1.0 / 30.0

# Every row of every park that the director may still pick by itself.
const PICKED := {
	"park_dam": ["dawn_still"],
	"park_flume": ["head_gate_sluice", "morning_clear"],
	"park_pit": ["noon_shimmer"],
	"park_sinkhole": ["west_roof_cave_in", "tube_mist"],
	"park_islands": ["mooring_dropship", "golden_air"],
	"park_crown": ["needle_strikes", "dusk_storm", "cloudburst"],
}

class Map:
	extends RefCounted
	var park := {}

var t := T.new("park_events_off_test")


func _initialize() -> void:
	_never_by_itself()
	_direct_call()
	_callers()
	_opening()
	_broken()
	_warden_wakes()
	_parks()
	quit(t.verdict())


func _row(id: String, on := "clock_tier", value: Variant = 1) -> Dictionary:
	return {"id": id, "kind": "boiler_burst", "family": "industrial", "site": "site", "trigger": {"on": on, "value": value},
		"weight": 1.0, "telegraph": {"lead_s": 1.0, "form": "boiler_pressure", "on_bar": false}, "live_s": 2.0,
		"effect": {}, "route_change": {"closes": [], "opens": []}, "hold_clear_m": 0.0,
		"cooldown_s": 500.0, "once": true, "music_cue": {"telegraph": "riser", "land": "drop"}}


func _off(row: Dictionary) -> Dictionary:
	row.off = true
	return row


func _director(rows: Array, weather: Array = [], def := {}) -> Director:
	var map := Map.new()
	map.park = {"map": "fixture", "event_rows": rows, "weather_rows": weather,
		"park_rows": [{"id": "site", "at": [0, 0], "y": 0.0, "size": [20, 2, 20], "yaw_deg": 0}],
		"routes": [{"id": "main", "from": "drop_in", "to": "landmark", "via": []}]}
	return Director.new(813, def, map, 14.0, func(_x, _z): return 0.0)


# Ids announced over `seconds`, with the time of each first announcement.
func _heard(director: Director, seconds: float, extra := {}) -> Dictionary:
	var out := {}
	var context := {"clock_tier": 4, "grounded": true}
	context.merge(extra, true)
	for i in int(seconds / H):
		for fact in director.advance(H, FAR, Vector3.ZERO, context):
			if fact.kind == "announced" and not out.has(fact.id):
				out[fact.id] = fact.time_s
	return out


func _rows(off: bool) -> Array:
	var rows := [_row("clock"), _row("phase", "warden_phase", "chunk_2"), _row("activity", "activity", "ride")]
	if off:
		rows.map(_off)
	return rows


func _weather(off: bool) -> Dictionary:
	var row := {"id": "front", "kind": "monsoon", "trigger": {"on": "clock_tier", "value": 1}, "lead_s": 1.0,
		"live_s": 2.0, "gap_s": 500.0, "fog": {}, "sky": "", "sound": "", "event_odds": {}, "handling": "none"}
	return _off(row) if off else row


func _never_by_itself() -> void:
	# The same rows without the field are the planted fault: every one of them is heard.
	for off in [false, true]:
		var director := _director(_rows(off), [_weather(off)])
		var heard := _heard(director, 2.0)
		director.notify_warden_phase("chunk_2")
		director.notify_activity("ride")
		heard.merge(_heard(director, 10.0))
		var names := heard.keys()
		names.sort()
		if off:
			t.eq("off rows are never picked by clock, Warden phase or activity", names, [])
		else:
			t.eq("planted: the same rows left on are all heard", names, ["activity", "clock", "front", "phase"])


func _direct_call() -> void:
	for id in ["clock", "phase", "activity"]:
		var rows := _rows(true)
		rows.map(func(row): row.by_hand = true)
		var director := _director(rows)
		t.check("trigger_event takes the off %s row a hand starts" % id, director.trigger_event(id))
		t.eq("and only the %s row is heard" % id, _heard(director, 10.0).keys(), [id])
		var shut := _director(_rows(true))
		t.check("trigger_event refuses the off %s row" % id, not shut.trigger_event(id))
		t.eq("and nothing is heard of %s" % id, _heard(shut, 10.0).keys(), [])
	var rows := _rows(true)
	rows.map(func(row): row.by_hand = true)
	t.eq("planted: with no call the off rows stay silent", _heard(_director(rows), 10.0).keys(), [])
	var held := _director(rows.duplicate(true))
	held.trigger_event("clock")
	held.advance(H, FAR, Vector3.ZERO, {"clock_tier": 4})
	t.eq("an awake Warden holds a called clock row", _heard(held, 10.0, {"warden_at": FAR}).keys(), [])
	t.eq("and the call is answered once the Warden is left", _heard(held, 10.0).keys(), ["clock"])


# What the wasteway's logs, the Gauntlet's crank and a place to stay in the Pit ask for, on their real parks.
func _callers() -> void:
	# (park, the row asked for, whether the call is taken)
	for case in [["park_flume", "wasteway_flash_flood", false], ["park_crown", "gauntlet_dropship", true],
			["park_pit", "tailings_slump", true]]:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % case[0]))
		var map := Map.new()
		map.park = park
		var director := Director.new(813, {"map": case[0]}, map, 14.0, func(_x, _z): return 0.0)
		t.eq("%s: a direct call for %s" % case.slice(0, 2), director.trigger_event(case[1]), case[2])
		park.events_on = [case[1]]
		t.check("%s planted: switched on, %s is taken" % case.slice(0, 2),
			Director.new(813, {"map": case[0]}, map, 14.0, func(_x, _z): return 0.0).trigger_event(case[1]))


# The Crown's rhythm names needle_strikes as its opening and no alternate.
func _opening() -> void:
	var mix: Dictionary = ParkDefs.EVENT_RHYTHMS.park_crown
	for case in [["an opening that is off", false], ["an empty opening", true]]:
		var rows := [_off(_row("needle_strikes")), _row("second"), _row("third")]
		var director := _director(rows, [], {"map": "park_crown", "alternate_opening": case[1]})
		var times := []
		for i in int(45.0 / H):
			# The tier is live one second in, long before the park's first beat.
			for fact in director.advance(H, FAR, Vector3.ZERO, {"clock_tier": 0 if i * H < 1.0 else 1}):
				if fact.kind == "announced":
					times.append(fact.time_s)
		var told: bool = t.eq("%s: both of the others are still heard" % case[0], times.size(), 2)
		if told:
			t.check("%s: the first of them waits for the park's first beat" % case[0],
				times[0] >= mix.first_s.x - 1e-6 and times[0] <= mix.first_s.y + 1.0, str(times))
			t.check("%s: and they stay the park's gap apart" % case[0],
				times[1] - times[0] >= mix.gap_s.x - H and times[1] - times[0] <= mix.gap_s.y + 1.0, str(times))


func _broken() -> void:
	var director := _director([_row("after", "warden_phase", "broken")])
	t.eq("a row that waits for the Warden to be down is silent before", _heard(director, 5.0).keys(), [])
	director.notify_warden_phase("broken")
	var heard := _heard(director, Director.PARK_QUIET_S + 5.0)
	t.eq("and is heard after the break", heard.keys(), ["after"])
	t.check("after the quiet at the open gate", heard.get("after", 0.0) >= Director.PARK_QUIET_S)


# What is warned or running when a Warden wakes stops; ground that has moved stays.
func _warden_wakes() -> void:
	for woken in [true, false]:
		var label := "a waking Warden" if woken else "planted: with no Warden"
		var flood := _row("flood")
		flood.merge({"kind": "flood_fill", "family": "natural", "live_s": 100.0, "effect": {"material": "water", "fill_s": 4.0}}, true)
		var strikes := _row("strikes")
		strikes.live_s = 100.0
		var fallen := _row("fallen")
		fallen.merge({"kind": "collapse", "family": "natural", "live_s": 0.0, "effect": {"fill_s": 1.0}}, true)
		var warned := _row("warned")
		warned.telegraph.lead_s = 30.0
		var front := _weather(false)
		front.live_s = 100.0
		var director := _director([flood, strikes, fallen, warned], [front])
		var depths := []
		director.register_family("industrial", func(_a, _r, _c): pass)
		director.register_family("natural", func(action, row, ctx):
			if action == "step" and row.id == "flood" and ctx.get("draining", false):
				depths.append(ctx.rise_s))
		var ended := {}
		var states := {}
		for i in int(20.0 / H):
			director.advance(H, FAR, Vector3.ZERO, {"clock_tier": 4, "grounded": true})
		for state in director.park_states():
			states[state.row.id] = state
		t.eq("%s: the rows are warned or running first" % label,
			[states.flood.phase, states.strikes.phase, states.fallen.phase, states.warned.phase, states.front.phase],
			[Director.LIVE, Director.LIVE, Director.LIVE, Director.ANNOUNCED, Director.LIVE])
		var near := {"clock_tier": 4, "grounded": true}
		if woken:
			near.warden_at = FAR
		for i in int(8.0 / H):
			for fact in director.advance(H, FAR, Vector3.ZERO, near):
				if fact.kind == "ended":
					ended[fact.id] = i * H
		var names := ended.keys()
		names.sort()
		if not woken:
			t.eq(label + " nothing is stopped", names, [])
			continue
		t.eq(label + " stops the warning, the strikes, the water and the front", names, ["flood", "front", "strikes", "warned"])
		t.eq(label + " leaves the fallen ground", states.fallen.phase, Director.LIVE)
		t.check(label + " drains the water instead of dropping it", depths.size() > 30 and depths[0] > depths[-1]
			and depths[-1] <= 0.000001 and ended.get("flood", 0.0) >= 3.5, "%d steps, ended at %s" % [depths.size(), ended.get("flood")])


# Names in a park's list of the table that no event or weather row of that park has.
func _unknown(park: Dictionary, names: Array) -> Array:
	var ids: Array = (park.event_rows + park.weather_rows).map(func(row): return row.id)
	return names.filter(func(id): return not ids.has(id))


func _parks() -> void:
	for map_id in ParkEvents.BY_HAND:
		var unlisted: Array = ParkEvents.BY_HAND[map_id].filter(func(id): return not ParkEvents.OFF.get(map_id, []).has(id))
		t.eq("%s: a row a hand starts is one that is off" % map_id, unlisted, [])
	for table in [ParkEvents.OFF, ParkEvents.AFTER_WARDEN]:
		for map_id in table:
			t.check("%s is a park of the table" % map_id, PICKED.has(map_id))
	for map_id in PICKED:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		var off: Array = ParkEvents.OFF.get(map_id, [])
		var after: Array = ParkEvents.AFTER_WARDEN.get(map_id, [])
		t.eq("%s: every name in its lists is a row of it" % map_id, _unknown(park, off + after), [])
		t.eq("%s planted: a mistyped name is told" % map_id, _unknown(park, off + ["tailings_slmup"]), ["tailings_slmup"])
		var picked := []
		for row in park.event_rows + park.weather_rows:
			if not off.has(row.id):
				picked.append(row.id)
		var want: Array = PICKED[map_id].duplicate()
		picked.sort()
		want.sort()
		t.eq("%s keeps exactly these on" % map_id, picked, want)
		# The director built for the park, over a long run at the top tier with every phase called.
		var map := Map.new()
		map.park = park
		var director := Director.new(813, {"map": map_id}, map, 14.0, func(_x, _z): return 0.0)
		var heard := {}
		for i in int(600.0 / H):
			if i == int(200.0 / H):
				for phase in Schema.PHASES:
					director.notify_warden_phase(phase)
				for row in park.event_rows:
					if row.trigger.on == "activity":
						director.notify_activity(row.trigger.value)
			for fact in director.advance(H, FAR, Vector3.ZERO, {"clock_tier": 4, "grounded": true, "pilot_lines": []}):
				if fact.kind == "announced":
					heard[fact.id] = true
		var stray := heard.keys().filter(func(id): return not picked.has(id))
		t.eq("%s: its director calls nothing that is off" % map_id, stray, [])
		var mix: Dictionary = ParkDefs.EVENT_RHYTHMS[map_id]
		t.check("%s: its director still calls something" % map_id, not heard.is_empty(), str(mix))
