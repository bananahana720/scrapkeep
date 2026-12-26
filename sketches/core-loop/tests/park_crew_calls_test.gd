extends SceneTree

const T := preload("res://tests/support/t.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Bubble := preload("res://src/ui/moss_bubble.gd")

const CREWS := ["pump_crew", "flume_crew", "dig_crew", "caisson_crew", "roost_crew", "crown_watch"]
const EVENTS := ["plunge_pool_flood", "wasteway_flash_flood", "tailings_slump", "cenote_drain", "fin_rim_collapse", "needle_strikes"]

const FRONTS := {2: "dust_squall", 4: "afternoon_monsoon", 6: "cloudburst"}
const CLIMBS := {2: ["dam", "Brindle"], 4: ["pit", "Waking"], 6: ["islands", "Foreman"]}

var t := T.new("park_crew_calls_test")


class Ground:
	var park := {}

	func map() -> Ground:
		return self


# Use the game's bus and the actual bubble, without an opening, raid or other speech on screen.
class Workshop extends Node:
	var game = self
	var events := GameEvents.new()
	var flow := Flow.new()
	var run := RunState.new()
	var terrain := Ground.new()
	var ctx := {"stages": ParkDefs, "profile": null, "terrain": terrain}
	var player = null
	var codex = null
	var stop := {}
	var opening = self
	var live := false

	func waits(_who: String) -> bool:
		return live

	func job_target() -> Dictionary:
		return stop

	func _ready() -> void:
		add_child(events)
		add_child(flow)
		flow.state = Flow.STAGE
		flow.gate = self


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rows := LoreRows.WORLD_CALLS.duplicate()
	for handoff in LoreRows.YARD_HANDOFFS:
		rows.append(handoff.merged({"on": "activity_done"}))
	t.eq("all crew calls meet the story and word limits", PilotStory.validate_tables(
		PilotStory.CHAPTERS, PilotStory.PAIRS, PilotStory.PATCH_TRAIL, PilotStory.FOREMAN_AXES,
		rows, LoreRows.CAMP_EXCHANGES, LoreRows.CAMP_QUIPS_BY_CHAPTER,
		ClassDef.all().map(func(c): return c.id), Array(GameEvents.signal_names()), LoreRows.SPEAKERS.keys()), [])
	var host := Workshop.new()
	root.add_child(host)
	var bubble := Bubble.new()
	host.add_child(bubble)
	for i in CREWS.size():
		var stage := i + 1
		host.run.stage = stage
		host.run.run_seed = 7
		host.events.run_started.emit("")
		host.events.beacon_unsealed.emit(0)
		t.check("no crew claims a missing gate on stage %d" % stage, not bubble.visible)
		host.events.beacon_unsealed.emit(stage)
		_silent(bubble, "gate %d" % stage)
		host.events.run_started.emit("")
		host.events.event_announced.emit(EVENTS[i], 5.0, Vector3.ZERO)
		t.check("crew waits for %s to land" % EVENTS[i], not bubble.visible)
		host.events.event_started.emit(EVENTS[i])
		_silent(bubble, EVENTS[i])
		host.events.run_started.emit("")
		var alternate: String = ParkDefs.EVENT_RHYTHMS[ParkDefs.of(stage).map].alternate
		host.events.event_started.emit(alternate)
		_silent(bubble, alternate)
	host.events.run_started.emit("")
	host.run.stage = 3
	host.events.world_fact.emit("wall_crumbled", Vector3.ZERO)
	_silent(bubble, "a Dig wall gives way")
	for job in [[2, "ambush_altar", "flume_crew"], [3, "ambush_altar", "dig_crew"],
			[4, "hauler_bounty", "moss"], [5, "surge_run", "roost_crew"], [6, "hauler_bounty", "mind"]]:
		host.run.stage = job[0]
		host.events.run_started.emit("")
		host.events.activity_done.emit(job[1], Vector3.ZERO)
		_silent(bubble, "%s on stage %d" % [job[1], job[0]])
	for stage in FRONTS:
		host.run.stage = stage
		host.events.run_started.emit("")
		host.events.event_started.emit(FRONTS[stage])
		_silent(bubble, FRONTS[stage])
		var zone := "%d-2" % ParkDefs.world_of(stage)
		var lines := LoreRows.ROWS.filter(func(r): return r.zone == zone and r.kind == "exchange")
		var intro := LoreRows.ROWS.filter(func(r): return r.zone == zone and r.get("subject") == "warden")
		t.check(zone + " carries the previous park into the first line", lines[0].text.to_lower().contains(CLIMBS[stage][0]))
		t.check(zone + " the local crew answers", lines.any(func(r): return LoreRows.voice_of(r) == CREWS[stage - 1]))
		t.check(zone + " the Warden sighting names the boss ahead", intro[0].text.contains(CLIMBS[stage][1]))
	await _reward(host, bubble)
	await _park_lines(host, bubble)
	var before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _handoffs(host, bubble, hz)
	Engine.physics_ticks_per_second = before
	host.free()
	quit(t.verdict())


# What a job has won at the Warden waits for the line that is up and for the next job's directions, and is not said once he is beaten.
func _reward(host: Workshop, bubble: Bubble) -> void:
	host.run.stage = 2
	host.flow.sealed = true
	host.events.run_started.emit("")
	host.events.world_fact.emit("trestle_landed", Vector3.ZERO)
	_heard(bubble, "flume_crew", "the trestle")
	var before := bubble.text
	host.events.activity_done.emit("surge_run", Vector3.ZERO)
	t.eq("a reward waits for the line that is up", bubble.text, before)
	await _spoken(bubble)
	await _frames(3)
	_heard(bubble, "flume_crew", "the reward, right after another line")
	t.check("and it is another line", bubble.text != before, bubble.text)
	await _spoken(bubble)
	host.events.run_started.emit("")
	host.events.world_fact.emit("trestle_landed", Vector3.ZERO)
	host.events.activity_done.emit("surge_run", Vector3.ZERO)
	host.flow.sealed = false
	await _spoken(bubble)
	await _frames(3)
	t.check("the Warden is beaten: nobody says it any more", not bubble.visible, bubble.text)
	# In the Pit each job has its own words. The next park of that world has none for them.
	for job: String in ["enemy_camp", "hold_the_relay"]:
		for stage: int in [3, 4]:
			host.run.stage = stage
			host.flow.sealed = true
			host.events.run_started.emit("")
			host.events.activity_done.emit(job, Vector3.ZERO)
			await _frames(3)
			var row: Dictionary = LoreRows.WORLD_CALLS.filter(func(line: Dictionary) -> bool: return line.get("stage", 0) == 3 and line.arg[1] == job)[0]
			t.check("%s in park %d: what it has won is %s" % [job, stage, "said" if stage == 3 else "not said"],
					row.text.any(func(line: String) -> bool: return bubble.visible and bubble.text.contains(line)) == (stage == 3), bubble.text)
			await _spoken(bubble)
	host.flow.sealed = false
	host.events.run_started.emit("")


# A park's own first line is said once, after the crew's hello and in the same bubble.
func _park_lines(host: Workshop, bubble: Bubble) -> void:
	for row in [[3, "headframe"], [4, "sinkhole"], [5, "sky_island"], [6, "spire"]]:
		host.run.stage = row[0]
		host.terrain.park = {"landmark": {"kind": row[1]}}
		var line: String = "Moss: " + LoreRows.arrival_line(row[1])["line"]
		host.events.run_started.emit("")
		host.events.stage_entered.emit(row[0], false)
		await _frames(2)
		t.check("the hello comes first at the %s" % row[1], bubble.visible and bubble.mood == "exchange", bubble.text)
		bubble.dismiss_exchange()
		await _frames(2)
		t.eq("then Moss's line at the %s" % row[1], [bubble.visible, bubble.text], [true, line])
		await _spoken(bubble)
		host.events.stage_entered.emit(row[0], true)
		await _frames(3)
		t.check("a second try at the %s starts without it" % row[1], not bubble.visible, bubble.text)
	host.terrain.park = {}
	host.events.run_started.emit("")
	await _frames(2)
	t.check("nothing is said twice", not bubble.visible, bubble.text)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


# The line that is up goes, and its fade is over.
func _spoken(bubble: Bubble) -> void:
	bubble.hush()
	while bubble.visible:
		await process_frame


func _handoffs(host: Workshop, bubble: Bubble, hz: int) -> void:
	for route in [[4, "hold_the_relay", "enemy_camp"], [6, "hauler_bounty", "enemy_camp"], [6, "hold_the_relay", "hauler_bounty"]]:
		host.run.stage = route[0]
		for i in [1, 2]:
			var done: String = route[i]
			var other: String = route[3 - i]
			var tag := "%d Hz %s to %s " % [hz, done, other]
			var stop := {"step": 2, "kind": other, "after": done}
			host.stop = stop
			host.events.run_started.emit("")
			host.events.activity_done.emit("cracked_cache", Vector3.ZERO)
			t.check(tag + "unrelated work gives no directions", not bubble.visible)
			host.events.activity_done.emit(done, Vector3.ZERO)
			_heard(bubble, CREWS[host.run.stage - 1], tag)
			var action: String = {"hauler_bounty": "hauler", "hold_the_relay": "relay", "enemy_camp": "outpost"}[other]
			t.check(tag + "names the live stop", bubble.text.to_lower().contains(action), bubble.text)
			if i == 1 and host.run.stage == 4:
				host.stop = {}
				for frame in ceili((Bubble.FADE + 0.1) * hz):
					await physics_frame
				t.check(tag + "a finished job leaves the air", not bubble.visible)
				host.stop = stop
			host.events.run_started.emit("")
			host.live = true
			host.events.activity_done.emit(done, Vector3.ZERO)
			t.check(tag + "respects the opening hold", not bubble.visible)
			host.stop = {}
			host.live = false
			await process_frame
			await process_frame
			t.check(tag + "drops a queued direction if the job ended", not bubble.visible, bubble.text)


# The radio keeps only what a player needs there and then: these happenings have rows it no longer says.
func _silent(bubble: Bubble, cause: String) -> void:
	t.check("the radio says nothing for %s" % cause, not bubble.visible, bubble.text)


func _heard(bubble: Bubble, who: String, cause: String) -> void:
	t.check("radio answers %s" % cause, bubble.visible and bubble.mood == "call" \
		and bubble.text.begins_with(String(LoreRows.SPEAKERS[who]) + ": "), bubble.text)
