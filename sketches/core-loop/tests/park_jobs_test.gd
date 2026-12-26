extends SceneTree

const T := preload("res://tests/support/t.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const Objectives := preload("res://src/core/objectives.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const LaunchCard := preload("res://src/ui/launch_card.gd")
const Modifier := preload("res://src/world/events/stage_modifier.gd")
const FIRST_SEED := -4
const LAST_SEED := 15

var t := T.new("park_jobs_test")


class Approach extends Node:
	var title := ""
	var events := GameEvents.new()
	var run := RunState.new()
	var stages = ParkDefs
	var terrain = self
	var flow = self
	var warden := Node3D.new()
	var sealed := true
	var calm := false
	var gate: StageLocks
	var offers := 0
	var opened := 0
	var awards := []

	func _ready() -> void:
		add_child(events)
		add_child(warden)
		var locks := StageLocks.new()
		add_child(locks)
		locks.setup(self)
		locks.set_physics_process(false)
		events.world_fact.connect(func(id, _at):
			if id == "yard_won":
				opened += 1)
		events.beacon_unsealed.connect(func(_stage): awards.append("beacon"))
		events.enemy_killed.connect(func(kind, _at, _value): awards.append(kind))
		events.stage_cleared.connect(func(_stage): awards.append("stage"))

	func map():
		return self

	func in_stage() -> bool:
		return true

	func woke_early() -> bool:
		return false

	func show_start_card() -> void:
		offers += 1

	func enter(stage: int, seed_n: int, retry := false) -> void:
		title = ParkDefs.of(stage).map
		run.stage = stage
		run.run_seed = seed_n
		opened = 0
		offers = 0
		events.stage_entered.emit(stage, retry)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_cards()
	_rotation()
	_saved_beat()
	var yard := Approach.new()
	root.add_child(yard)
	t.eq("park count and parts table", [ParkDefs.COUNT, AlphaDefs.PARTS.size()], [6, 71])
	for stage in range(1, ParkDefs.COUNT + 1):
		var map: String = ParkDefs.of(stage).map
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map))
		var guaranteed := []
		for site in park.activity_rows:
			if site.get("alts", []).all(func(alt): return alt.get("activity", site.activity) == site.activity):
				guaranteed.append(site.activity)
		var choices := {}
		for seed_n in 64:
			var job := LockRows.job(map, seed_n)
			var memo: String = job.get("memo", "")
			if choices.has(memo):
				continue
			choices[memo] = true
			yard.enter(stage, seed_n)
			var tag := "%s seed %d" % [map, seed_n]
			var needs: Array = job.get("needs", [])
			t.eq(tag + " arms its own route", yard.gate.job_remaining(), needs)
			if needs.is_empty():
				yard.events.activity_done.emit("hold_the_relay", Vector3.ZERO)
				t.check(tag + " direct breach still has a yard", yard.gate.yard_ahead())
				continue
			t.check(tag + " every layout contains the job sites", needs.all(func(id): return id in guaranteed), str(needs))
			t.eq(tag + " the Foreman names the rolled job", Modifier.memo(seed_n, stage, {}), memo)
			t.check(tag + " each step has a short objective", needs.all(func(id):
				return Objectives.ACTIVITY_WORDS.has(id) and Objectives.activity_words(id).split(" ").size() <= Objectives.MAX_WORDS))
			_try_route(yard, tag, needs)
			yard.enter(stage, seed_n, true)
			t.eq(tag + " retry restores the whole job", yard.gate.job_remaining(), needs)
			yard.events.warden_engaged.emit(stage)
			for id in needs:
				yard.events.activity_done.emit(id, Vector3.ZERO)
			t.check(tag + " already fighting, no late stand-down", yard.opened == 0 and yard.gate.job_remaining().is_empty())
		t.eq(map + " all routes reachable", choices.size(), LockRows.row(map).jobs.size())
		var offered := choices.size() - int(choices.has(""))
		var one: bool = LockRows.row(map).get("single_job", false)
		t.check(map + (" offers its one job" if one else " offers multiple jobs"), _offers_enough(offered, LockRows.row(map)), "%d offered" % offered)
	t.check("planted control: a park without the single-job field that loses a job is red", not _offers_enough(1, {}))
	t.check("planted control: a single-job park passes with its job and is red with none",
		_offers_enough(1, {"single_job": true}) and not _offers_enough(0, {"single_job": true}))
	yard.calm = true
	yard.enter(6, 7)
	t.check("calm play carries no defensive job", yard.gate.job_remaining().is_empty() and not yard.run.get_meta("yard_jobs_enabled"))
	t.eq("no yard shortcut pays a Warden kill or gate", yard.awards, [])
	yard.calm = false
	yard.title = ParkDefs.of(2).map
	yard.run = null
	yard.events.stage_entered.emit(2, false)
	t.eq("without a run there is no seeded job", yard.gate.job_remaining(), [])
	yard.free()
	quit(t.verdict())


func _offers_enough(offered: int, park: Dictionary) -> bool:
	return offered >= (1 if park.get("single_job", false) else 2)


func _try_route(yard: Approach, tag: String, needs: Array) -> void:
	var at := Vector3(3.0, 4.0, 5.0)
	for state in ["armed", "fighting", "spent", "armed"]:
		yard.gate.lock_state = state
		t.check(tag + " all named jobs pay with the crew %s" % state,
			yard.gate.job_remaining() == needs and needs.all(func(id): return yard.gate.job_pays(id)))
	yard.events.event_ended.emit(needs[0], "lost")
	yard.events.activity_done.emit("cracked_cache", at)
	t.eq(tag + " losses and unrelated sites do not count", yard.gate.job_remaining(), needs)
	if needs.size() > 1:
		yard.events.activity_done.emit(needs[1], at)
		yard.events.activity_done.emit(needs[1], at)
		t.check(tag + " only the first success pays double", not yard.gate.job_pays(needs[1]) and yard.gate.job_pays(needs[0]))
		t.eq(tag + " repeat credit cannot replace a different site", yard.gate.job_remaining(), [needs[0]])
		t.check(tag + " remaining step updates", Objectives.yard_job(yard.gate.job_remaining()).contains(Objectives.activity_words(needs[0]).to_lower()))
		yard.enter(yard.run.stage, yard.run.run_seed, true)
		t.eq(tag + " partial progress resets on retry", yard.gate.job_remaining(), needs)
		yard.events.activity_done.emit(needs[1], at)
	t.check(tag + " waits for the last success", yard.gate.yard_ahead() and yard.opened == 0)
	yard.events.activity_done.emit(needs[0], at)
	yard.events.activity_done.emit(needs[0], at)
	t.check(tag + " sends the crew home", not yard.gate.yard_ahead() and not yard.gate.job_pays(needs[0]))
	t.eq(tag + " releases the pick once without a victory cue", [yard.opened, yard.offers], [0, 1])
	t.check(tag + " no yard prize or overtime", not yard.gate.lock_won and yard.gate.overtime.state == "")
	t.check(tag + " no stale cue", Objectives.yard_job(yard.gate.job_remaining()).is_empty())


func _rotation() -> void:
	for seed_n in range(FIRST_SEED, LAST_SEED + 1):
		var previous := ""
		for stage in range(1, ParkDefs.COUNT + 1):
			var map: String = ParkDefs.of(stage).map
			var first := _lead(LockRows.row(map), seed_n)
			var next := _lead(LockRows.row(map), seed_n + 1)
			t.check("%s seed %d changes the lead between parks and runs" % [map, seed_n], first != previous and first != next)
			previous = first

	var parks := {}
	for stage in range(1, ParkDefs.COUNT + 1):
		parks[ParkDefs.of(stage).map] = LockRows.row(ParkDefs.of(stage).map)
	var choosing := parks.keys().filter(func(map: String) -> bool:
		return parks[map].has("breach_bit") and not parks[map].get("single_job", false))
	# Every odd beat gives one line-up; on even beats each choosing park goes its own way.
	var wanted := 1 + (1 << choosing.size())
	t.check("some parks choose between a breach and a job", choosing.size() >= 2, str(choosing))
	var seen := _line_ups(parks)
	t.check("breach choices vary independently across worlds", seen.size() >= wanted, "%d line-ups, want %d from %s" % [seen.size(), wanted, choosing])
	for map: String in choosing:
		var leads := {}
		for seed_n in range(FIRST_SEED, LAST_SEED + 1):
			if posmod(seed_n, 2) == 0:
				leads[_lead(parks[map], seed_n)] = true
		t.check("%s both breaches and offers its job" % map, leads.has("breach") and leads.size() == 2, str(leads.keys()))
	if choosing.size() >= 2:
		var tied := parks.duplicate()
		var second: Dictionary = parks[choosing[1]].duplicate()
		second["breach_bit"] = parks[choosing[0]]["breach_bit"]
		tied[choosing[1]] = second
		t.check("planted control: two parks whose choices change together are red", _line_ups(tied).size() < wanted,
			"%d line-ups, want %d" % [_line_ups(tied).size(), wanted])


func _lead(park: Dictionary, seed_n: int) -> String:
	return LockRows.job_in(park, seed_n).get("needs", ["breach"])[0]


# What leads every park offers, run by run: the distinct line-ups.
func _line_ups(parks: Dictionary) -> Dictionary:
	var seen := {}
	for seed_n in range(FIRST_SEED, LAST_SEED + 1):
		seen[",".join(PackedStringArray(parks.values().map(func(park: Dictionary) -> String: return _lead(park, seed_n))))] = true
	return seen


func _saved_beat() -> void:
	var run := RunState.new()
	run.begin(ClassDef.by_id("pylon_engineer"))
	run.enter_stage(1)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	run.run_seed = 42
	ParkDefs.rotate_opening(run, 0)
	var rotated := ParkDefs.rotation_seed(run)
	t.check("back-to-back random draws switch work without reseeding the run", rotated % 2 == 1 and run.run_seed == 42)
	var doc = JSON.parse_string(JSON.stringify(run.to_entrance_doc()))
	var restored := RunState.new()
	t.check("the shift survives a save", restored.from_entrance_doc(doc) and ParkDefs.rotation_seed(restored) == rotated)
	doc.erase("flip_park_beat")
	t.check("legacy saves read the original seed", restored.from_entrance_doc(doc) and ParkDefs.rotation_seed(restored) == 42)
	restored.route_seed = 1
	ParkDefs.rotate_opening(restored, 0)
	t.eq("fixed routes ignore the previous park", ParkDefs.rotation_seed(restored), 42)
	restored.route_seed = 0
	restored.run_seed_override = 7
	ParkDefs.rotate_opening(restored, 0)
	t.eq("replays ignore the previous park", ParkDefs.rotation_seed(restored), 42)


func _cards() -> void:
	var pairs := {}
	var fits := true
	var every_effect := {}
	var matching := true
	for stage in range(1, ParkDefs.COUNT + 1):
		for seed_n in 256:
			var job := LockRows.job(ParkDefs.of(stage).map, seed_n)
			var row := Modifier.pick(seed_n, stage, 3)
			if row.is_empty() or job.is_empty() or pairs.has(row.line):
				continue
			pairs[row.line] = true
			every_effect[row.id] = true
			var plain := Modifier.pick(seed_n, stage, 3, false)
			matching = matching and row.line.begins_with(job.memo) and not plain.line.contains(job.memo)
			var caption := Modifier.caption(Modifier.CURSE) + "  /  " + Modifier.caption(row)
			fits = fits and row.line.split(" ", false).size() <= 8 and UiDraw.width(caption, LaunchCard.LINE_FONT) <= 1600.0 * 0.85
			row.line = plain.line
			matching = matching and row == plain
	t.eq("all rolled effects share the card with real jobs", every_effect.size(), Modifier.ROWS.size())
	t.check("the job changes only the caption", matching)
	t.check("combined cards fit beside a curse", fits, "%d pairs" % pairs.size())
