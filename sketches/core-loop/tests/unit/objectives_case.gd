extends RefCounted
# F6 2026-10-04: the lesson rows are gone; every Warden fights on posture.

const Objectives := preload("res://src/core/objectives.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Hud := preload("res://src/ui/hud.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Activities := preload("res://src/world/activities.gd")
const WardenReactor := preload("res://src/combat/warden_flume.gd")
const T := preload("res://tests/support/t.gd")
# PLANT --plant-line-comes-straight-back -> [cut off before it could be read, it comes back 3 s later]

# The objective table (design-v3/LEGIBILITY.md, "A goal exists") and its chooser, walked on
# bare readings with no scene: every row is reached by one reading, every row has a glyph
# and one to five words, a posture Warden never shows a lesson and a plating Warden never
# shows the posture rows; the crew holds its row; a mounted
# reactor changes only the guard row (and the flume the stagger's too) and Brindle's phases show
# only in the arena. A side site takes the row only while the ball is at it; the done row; the
# marks' tags. Then the struggle tally on fed gains and simulated seconds.

const DT := 0.1

# The reading that reaches each row, and nothing else does.
const CASES := {
	"find_activity": {"state": "stage", "sealed": true, "engaged": false, "site_at_hand": true, "fight": "posture"},
	"park_first": {"state": "stage", "sealed": true, "engaged": false, "lead": true, "fight": "posture"},
	"find_warden": {"state": "stage", "sealed": true, "fight": "posture", "engaged": false},
	"break_guard": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true},
	"smash_core": {"state": "beacon", "sealed": true, "fight": "posture", "engaged": true, "staggered": true},
	"grow_return": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "struggling": true},
	"break_warden": {"state": "stage", "sealed": true, "fight": "plating", "distance": 90.0},
	"charge_beacon": {"state": "stage", "sealed": false},
	"roll_gate": {"state": "gates"},
	"hold_line": {"state": "launch"},
	"break_brindle": {"state": "boss"},
	"break_yard_crew": {"state": "stage", "sealed": true, "yard_locked": true, "site_at_hand": true, "fight": "posture"},
	"ride_sheet": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "mount": "dam_face", "open": true},
	"line_fight": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "mount": "flume"},
	"slam_skip": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "job": "slam_skip"},
	"clear_skip": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "job": "clear_skip"},
	"ram_warden": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "staggered": true, "job": "ram_warden"},
	"knock_prop": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "job": "knock_prop"},
	"cut_rope": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "mount": "under_island", "job": "cut_rope"},
	"knock_caisson": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "job": "knock_caisson"},
	"hear_tube": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "job": "hear_tube"},
	"ride_tube": {"state": "stage", "sealed": true, "fight": "posture", "engaged": true, "job": "ride_tube"},
	"mind_dodge": {"state": "boss", "job": "mind_dodge"},
	"mind_strike": {"state": "boss", "job": "mind_strike"},
	"mind_run_up": {"state": "boss", "job": "mind_run_up"},
	"mind_over": {"state": "boss", "job": "mind_over"},
	"mind_side": {"state": "boss", "job": "mind_side"},
	"mind_weight": {"state": "boss", "job": "mind_weight"},
	"mind_behind": {"state": "boss", "job": "mind_behind"},
	"shoot_magnets": {"state": "boss", "phase": 1},
	"slam_caps": {"state": "boss", "phase": 2},
	"bait_charge": {"state": "boss", "phase": 3},
	"ram_scooter": {"state": "boss", "phase": 4},
	"bait_twice": {"state": "boss", "phase": 3, "job": "bait_twice"},
	"leave_wall": {"state": "boss", "phase": 3, "job": "leave_wall"},
}

# The mounted reactor's road and Brindle's phase, each as one axis of the walk.
const MOUNTS := [{}, {"mount": "dam_face", "open": true}, {"mount": "flume"}, {"mount": "plain"}]
const PHASES := [{}, {"phase": 1}, {"phase": 2}, {"phase": 3}, {"phase": 1, "open": true}, {"phase": 3, "open": true}, {"phase": 4}, {"phase": 9}, {"open": true}]
const MOUNT_ROWS := ["ride_sheet", "line_fight"]
const JOBS := [{"job": "slam_skip"}, {"job": "clear_skip"}, {"job": "ram_warden"}, {"job": "knock_prop"}, {"job": "cut_rope"},
	{"job": "knock_caisson"}, {"job": "hear_tube"}, {"job": "ride_tube"},
	{"job": "mind_dodge"}, {"job": "mind_strike"}, {"job": "mind_run_up"}, {"job": "mind_over"}, {"job": "mind_side"},
	{"job": "mind_weight"}, {"job": "mind_behind"}, {"job": "leave_wall"}, {"job": "bait_twice"}]
const PHASE_ROWS := ["shoot_magnets", "slam_caps", "bait_charge", "ram_scooter"]


# Stand-ins for what the reactor's mounting reads off a Warden: its spec, family and
# mounting, where it hangs, whether it is staggered, and through its target the ball's line
# and place.
class FakeKit extends RefCounted:
	var hooked := false
	var on_body := false
	var anchor_body = null


class FakeBall extends RefCounted:
	var kit := FakeKit.new()

	func shown_position() -> Vector3:
		return Vector3(10.0, 2.0, -80.0)


class FakeWarden extends RefCounted:
	var spec := {"park_landmark": true}
	var family := "reactor"
	var mounting := ""
	var target = FakeBall.new()
	var home := Vector3(10.0, 4.0, -20.0)
	var global_position := Vector3(10.0, 16.0, -20.0)
	var terrain = null
	var open := false
	var harpoon_anchor := true

	func staggered() -> bool:
		return open


func run(t) -> void:
	_rows(t)
	_done(t)
	_reached_once(t)
	_fights(t)
	_mount_reading(t)
	_struggle(t)
	_stuck_line(t)


class FlatYard extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


# The dry bay marks the approach before its first count.
func _mount_reading(t) -> void:
	var driver = preload("res://src/combat/warden_dam.gd").new()
	var warden := FakeWarden.new()
	warden.terrain = FlatYard.new()
	warden.mounting = "dam_face"
	t.eq("the dam's mounting names the dam", driver.plate_reading(warden), {"mount": "dam_face", "open": false})
	t.eq("no water instruction during countdown", Objectives.choose(CASES["ride_sheet"].merged({"open": false}, true)), "")
	var foot := Vector3(10.0, 0.0, -66.0)
	t.eq("before first count", driver.foot(warden), foot)
	driver.count.lose_chunk()
	t.eq("next gate is on the player's left", driver.foot(warden), foot + Vector3.RIGHT * 22.0)
	driver = WardenReactor.new()
	warden.mounting = "flume"
	t.eq("the flume's mounting names the flume", driver.plate_reading(warden), {"mount": "flume"})
	t.eq("line off: the relic is the thing to latch", driver.plate_targets(warden), [{"at": warden.global_position, "what": "latch"}])
	warden.target.kit.hooked = true
	warden.target.kit.on_body = true
	warden.target.kit.anchor_body = FakeWarden.new()
	t.eq("a line on another body is not a latch", driver.plate_targets(warden)[0]["what"], "latch")
	warden.target.kit.anchor_body = warden
	t.eq("the line bitten into the flume Warden: nothing left to mark", driver.plate_targets(warden), [])
	warden.open = true
	t.eq("staggered: the core, line on or off", driver.plate_targets(warden)[0]["what"], "core")
	warden.open = false
	warden.target.kit.hooked = false
	warden.harpoon_anchor = false
	t.eq("no wheel to hook: no mark", driver.plate_targets(warden), [])
	warden.harpoon_anchor = true
	warden.spec = {}
	t.eq("a reactor off the park landmark keeps the guard row", [driver.plate_reading(warden), driver.plate_targets(warden)], [{}, []])
	warden.spec = {"park_landmark": true}
	warden.mounting = "head_house"
	t.eq("another mounting keeps the guard row", [driver.plate_reading(warden), driver.plate_targets(warden)], [{}, []])


# The done row (Objectives.Done): up for SECONDS of stepped time from the first step after the
# note, gone at once when the goal under it changes again, and never up for an empty note.
func _done(t) -> void:
	var done := Objectives.Done.new()
	t.eq("nothing finished, nothing shown", done.showing(), false)
	done.note("Camp cleared")
	t.eq("a finished goal shows at once, as won", [done.showing(), done.words, done.won], [true, "Camp cleared", true])
	var steps := 0
	while done.showing() and steps < 1000:
		done.step(DT, "Find the Warden")
		steps += 1
	t.near("it stays up for SECONDS under one goal", steps * DT, Objectives.Done.SECONDS, DT + 0.001)
	done.note("Crew beaten")
	done.step(DT, "Find the Warden")
	done.step(DT, "Find the Warden")
	t.eq("still up while the goal under it holds", done.showing(), true)
	done.step(DT, "Break the guard")
	t.eq("the goal under it changes again: it gives way at once", done.showing(), false)
	done.note("Relay lost", false)
	t.eq("a lost goal shows as lost", [done.showing(), done.won], [true, false])
	done.clear()
	t.eq("clear() takes it down", done.showing(), false)
	done.note("")
	t.eq("an empty note shows nothing", done.showing(), false)
	done.note("Camp cleared")
	done.note("Clamp open", true, true)
	t.eq("a note that yields leaves the one showing", done.words, "Camp cleared")
	done.clear()
	done.note("Clamp open", true, true)
	t.eq("and shows on a plate with no tick on it", [done.showing(), done.words], [true, "Clamp open"])


func _rows(t) -> void:
	var bad := []
	for id in Objectives.ROWS:
		var n := WordBudget.words_in(Objectives.words(id))
		if n < 1 or n > Objectives.MAX_WORDS or Objectives.glyph(id) == "":
			bad.append(id)
	t.eq("every row has a glyph and one to five words", bad, [])
	var long_sites := []
	for kind in EventKinds.ACTIVITY_ROWS:
		var n := WordBudget.words_in(Objectives.activity_words(kind))
		if not Objectives.ACTIVITY_WORDS.has(kind) or n < 1 or n > Objectives.MAX_WORDS:
			long_sites.append(kind)
	t.eq("every activity kind names its site in one to five words", long_sites, [])
	t.eq("every named site is a site kind", Objectives.ACTIVITY_WORDS.keys().filter(func(kind): return not Activities.RULES.has(kind)), [])
	t.eq("every named site keeps to five words", Objectives.ACTIVITY_WORDS.keys().filter(func(kind):
		return WordBudget.words_in(Objectives.ACTIVITY_WORDS[kind]) > Objectives.MAX_WORDS), [])
	t.eq("a kind with no words of its own keeps the row's", Objectives.activity_words("no_such_kind"), Objectives.words("find_activity"))
	t.eq("what the lamp shows of a park keeps to five words", Objectives.LEAD_WORDS.values().filter(func(w):
		return WordBudget.words_in(w) < 1 or WordBudget.words_in(w) > Objectives.MAX_WORDS), [])
	t.eq("a site the lamp shows goes by its own words", Objectives.lead_words("enemy_camp"), Objectives.activity_words("enemy_camp"))
	@warning_ignore("unsafe_method_access")
	t.eq("a second place of a kind keeps to five words and is not the first one's line", Objectives.OTHER_WORDS.keys().filter(func(kind: Variant) -> Variant:
		var w := Objectives.activity_words(kind, "", true)
		return WordBudget.words_in(w) > Objectives.MAX_WORDS or w == Objectives.activity_words(kind) or w != Objectives.lead_words(kind, true)), [])
	@warning_ignore("unsafe_method_access")
	t.eq("a kind without such words keeps its own", Objectives.activity_words("enemy_camp", "", true), Objectives.activity_words("enemy_camp"))
	# Trade spots go by their ruled names (ruling ci); a drawn pocket by what its marker calls it.
	t.eq("the risky trade spots are the keeper's gamble", ["trade_risk", "curse", "sacrifice"].map(func(kind): return Objectives.activity_words(kind)).filter(func(w): return w != "The keeper's gamble"), [])
	t.eq("the safe trade spot is the foreman's kindness", Objectives.activity_words("trade_safe"), "The foreman's kindness")
	t.eq("a drawn pocket is named by its marker's word", Objectives.activity_words("arena", Activities.called("arena")), "Arena")
	# The done row: every site kind has its own finished words, and every kind the plate can meet has some.
	t.eq("every named site has its done words", Objectives.ACTIVITY_WORDS.keys().filter(func(kind): return not Objectives.DONE_WORDS.has(kind)), [])
	t.eq("every done and lost row keeps to five words", (Objectives.DONE_WORDS.values() + Objectives.LOST_WORDS.values()).filter(func(w):
		return WordBudget.words_in(w) < 1 or WordBudget.words_in(w) > Objectives.MAX_WORDS), [])
	t.eq("every site kind's done row keeps to five words", Activities.RULES.keys().filter(func(kind):
		return WordBudget.words_in(Objectives.done_words(kind, Activities.called(kind))) > Objectives.MAX_WORDS), [])
	t.eq("a drawn pocket's done row is its marker's word, done", Objectives.done_words("arena", Activities.called("arena")), "Arena done")
	# A site is lost by a loss that re-arms it (`retry_s`), by a forfeit clock (`out_s`), or a timer (`limit_ticks`).
	t.eq("only a site that can be lost has lost words", Objectives.LOST_WORDS.keys().filter(func(kind):
		return not (Activities.RULES[kind].has("retry_s") or Activities.RULES[kind].has("out_s") or Activities.RULES[kind].has("limit_ticks"))), [])
	t.eq("a kind that cannot be lost has none", Objectives.lost_words("enemy_camp"), "")
	# A mark's tag is one or two words in capitals, and names every thing a fight can mark.
	t.eq("every tag is one or two words in capitals", Objectives.TAGS.values().filter(func(w):
		return WordBudget.words_in(w) < 1 or WordBudget.words_in(w) > 2 or w != w.to_upper()), [])
	t.eq("a thing with no tag wears none", Objectives.tag("no_such_thing"), "")
	var unnamed := []
	for kind in Activities.RULES:
		var words := Objectives.activity_words(kind, Activities.called(kind))
		if words == Objectives.words("find_activity") or WordBudget.words_in(words) > Objectives.MAX_WORDS:
			unnamed.append(kind)
	t.eq("every site kind the plate can meet has a name in five words", unnamed, [])
	t.eq("the chooser has a case for every row", CASES.keys().size(), Objectives.ROWS.size())
	var lessons := []
	for stage in StageDefs.COUNT:
		var row: Dictionary = StageDefs.of(stage + 1)
		lessons.append(not row.has("warden_fight") and row.get("warden_lesson", "") == "")
	t.eq("no stage row picks a fight or a lesson", lessons.all(func(ok): return ok), true)
	t.eq("the HUD colours every row from an event row that exists", Objectives.ROWS.keys().filter(func(id): return not Hud.ROW_COLOR.has(id) or EventKinds.row(Hud.ROW_COLOR[id]).is_empty()), [])
	t.eq("the HUD rings only rows the table has", Hud.RING_ROWS.filter(func(id): return not Objectives.ROWS.has(id)), [])


func _reached_once(t) -> void:
	for id in CASES:
		t.eq("reading reaches " + id, Objectives.choose(CASES[id]), id)
	var reached := {}
	var extras := MOUNTS + PHASES + JOBS + [{"lead": true}]
	var reading := {"state": "", "sealed": false, "fight": "", "engaged": false,
		"staggered": false, "struggling": false, "lesson": "", "distance": 0.0,
		"site_at_hand": false, "yard_locked": false}
	for state in ["", "stage", "beacon", "gates", "launch", "boss"]:
		reading["state"] = state
		for sealed in [false, true]:
			reading["sealed"] = sealed
			for fight in ["plating", "posture"]:
				reading["fight"] = fight
				for engaged in [false, true]:
					reading["engaged"] = engaged
					for staggered in [false, true]:
						reading["staggered"] = staggered
						for struggling in [false, true]:
							reading["struggling"] = struggling
							for lesson in [""]:
								reading["lesson"] = lesson
								for distance in [5.0, 39.9, 40.0, 200.0]:
									reading["distance"] = distance
									for site_at_hand in [false, true]:
										reading["site_at_hand"] = site_at_hand
										for locks in 2:
											reading["yard_locked"] = bool(locks & 1)
											for extra: Dictionary in extras:
												for k in extra:
													reading[k] = extra[k]
												reached[Objectives.choose(reading)] = true
												for k in extra:
													reading.erase(k)
	var missing := Objectives.ROWS.keys().filter(func(id): return not reached.has(id))
	var stray := reached.keys().filter(func(id): return id != "" and not Objectives.ROWS.has(id))
	t.eq("the walk reaches every row", missing, [])
	t.eq("the walk reaches no row the table lacks", stray, [])
	t.eq("the stage card holds the launch row back", Objectives.choose({"state": "launch", "card": true}), "")
	t.eq("a menu state shows no row", Objectives.choose({"state": "dead"}), "")


func _fights(t) -> void:
	var lesson_on_posture := []
	var posture_on_plating := []
	for sealed in [true]:
		for engaged in [false, true]:
			for staggered in [false, true]:
				for struggling in [false, true]:
					for lesson in [""]:
						for distance in [5.0, 200.0]:
							var posture := Objectives.choose({"state": "stage", "sealed": sealed, "fight": "posture", "engaged": engaged,
								"staggered": staggered, "struggling": struggling, "lesson": lesson, "distance": distance})
							if posture.begins_with("lesson") or posture == "break_warden":
								lesson_on_posture.append(posture)
							var plating := Objectives.choose({"state": "stage", "sealed": sealed, "fight": "plating", "engaged": engaged,
								"staggered": staggered, "struggling": struggling, "lesson": lesson, "distance": distance})
							if plating in ["break_guard", "smash_core", "find_warden", "grow_return"]:
								posture_on_plating.append(plating)
	t.eq("a posture Warden never shows a lesson row", lesson_on_posture, [])
	t.eq("a plating Warden never shows a posture row", posture_on_plating, [])
	t.eq("a stagger beats the struggle", Objectives.choose(CASES["smash_core"].merged({"struggling": true}, true)), "smash_core")
	t.eq("the yard lock holds the plate over the beacon and the activities",
		[Objectives.choose(CASES["charge_beacon"].merged({"yard_locked": true}, true)), Objectives.choose(CASES["find_activity"].merged({"yard_locked": true}, true))],
		["break_yard_crew", "break_yard_crew"])
	t.eq("the yard lock outside a stage shows nothing of it", Objectives.choose({"state": "gates", "yard_locked": true}), "roll_gate")
	_mounts(t)
	_phases(t)


# The Dam has no stagger or clamp. The Flume retains its line cue through stagger.
func _mounts(t) -> void:
	var changed := []
	var reading := {"state": "", "sealed": false, "fight": "", "engaged": false,
		"staggered": false, "struggling": false, "site_at_hand": false,
		"yard_locked": false}
	for state in ["stage", "beacon", "gates", "launch", "boss"]:
		reading["state"] = state
		for mask in 128:
			reading["sealed"] = bool(mask & 1)
			reading["fight"] = "posture" if mask & 2 else "plating"
			reading["engaged"] = bool(mask & 4)
			reading["staggered"] = bool(mask & 8)
			reading["struggling"] = bool(mask & 16)
			reading["site_at_hand"] = bool(mask & 32)
			reading["yard_locked"] = bool(mask & 64)
			var plain := Objectives.choose(reading)
			for mount: Dictionary in MOUNTS:
				for k in mount:
					reading[k] = mount[k]
				var mounted := Objectives.choose(reading)
				for k in mount:
					reading.erase(k)
				var flume_stagger: bool = plain == "smash_core" and mounted == "line_fight" and mount.get("mount", "") == "flume"
				if mount.get("mount", "") == "dam_face" and plain in ["break_guard", "break_clamp_crews", "smash_core", "grow_return"]:
					if mounted != "ride_sheet":
						changed.append([mount, reading.duplicate(), plain, mounted])
				elif mounted != plain and not (plain == "break_guard" and mounted in MOUNT_ROWS) and not flume_stagger:
					changed.append([mount, reading.duplicate(), plain, mounted])
	t.eq("the Dam keeps the water cue and the Flume its line", changed, [])
	t.eq("an unknown mounting keeps the guard row", Objectives.choose(CASES["break_guard"].merged({"mount": "plain"}, true)), "break_guard")
	t.eq("the Dam still points to the water with struggling", Objectives.choose(CASES["ride_sheet"].merged({"struggling": true}, true)), "ride_sheet")
	t.eq("the Dam still points to the water with staggered", Objectives.choose(CASES["ride_sheet"].merged({"staggered": true}, true)), "ride_sheet")
	t.eq("a machine's job shows before its Warden wakes", Objectives.choose(CASES["slam_skip"].merged({"engaged": false}, true)), "slam_skip")
	t.eq("a machine's job holds through a struggle", Objectives.choose(CASES["slam_skip"].merged({"struggling": true}, true)), "slam_skip")
	t.eq("the Warden under the island never asks for its guard", Objectives.choose(CASES["break_guard"].merged({"mount": "under_island"}, true)), "")
	t.eq("a job nobody wrote a row for keeps the guard row", Objectives.choose(CASES["break_guard"].merged({"job": "dance"}, true)), "break_guard")
	t.eq("the flume's stagger keeps the line fight's row", Objectives.choose(CASES["line_fight"].merged({"staggered": true}, true)), "line_fight")
	t.eq("the flume's struggle still says to grow", Objectives.choose(CASES["line_fight"].merged({"struggling": true}, true)), "grow_return")
	t.eq("and a stagger beats the struggle there too", Objectives.choose(CASES["line_fight"].merged({"struggling": true, "staggered": true}, true)), "line_fight")
	t.eq("a site at hand still stands before an unengaged dam Warden", Objectives.choose(CASES["find_activity"].merged({"mount": "dam_face", "open": true}, true)), "find_activity")
	t.eq("with no site at hand the Warden is the goal from the drop", Objectives.choose(CASES["find_activity"].merged({"site_at_hand": false}, true)), "find_warden")
	t.eq("a site at hand never takes the row from a fight", Objectives.choose(CASES["break_guard"].merged({"site_at_hand": true}, true)), "break_guard")


# Brindle's phase rows stand only in the arena, and a fight that names no phase keeps the standing row.
func _phases(t) -> void:
	var outside := []
	for phase in PHASES:
		for state in ["stage", "beacon", "gates", "launch"]:
			for engaged in [false, true]:
				var id := Objectives.choose({"state": state, "sealed": true, "fight": "posture", "engaged": engaged}.merged(phase, true))
				if id in PHASE_ROWS:
					outside.append([state, phase, id])
	t.eq("a phase row never shows outside the arena", outside, [])
	t.eq("an arena with no phase keeps the standing row", [Objectives.choose({"state": "boss", "phase": 0}), Objectives.choose({"state": "boss", "phase": 9})],
		["break_brindle", "break_brindle"])
	t.eq("an open cockpit never takes the row: every phase holds its loop's row",
		[1, 2, 3].map(func(phase): return Objectives.choose({"state": "boss", "phase": phase, "open": true})), ["shoot_magnets", "slam_caps", "bait_charge"])
	# A loop row has a step for each part of its words, and the live one is the one the fight asks for.
	var uneven := []
	for id in Objectives.STEPS:
		if Objectives.words(id).split(", ").size() != Objectives.STEPS[id].size():
			uneven.append(id)
	t.eq("every loop row has one step for each part of its words", uneven, [])
	t.eq("the live step is the one the fight asks for, and the first when it asks for nothing",
		[Objectives.live_step("line_fight", "latch"), Objectives.live_step("line_fight", "shoot"), Objectives.live_step("line_fight", "core"),
			Objectives.live_step("bait_charge", ""), Objectives.live_step("ride_sheet", "sheet")],
		[0, 1, 2, 0, 0])
	# Each of Brindle's lines names one thing to do. The open cockpit is no second step in any of them.
	t.eq("Brindle's lines name one move each, and none of them the cockpit",
		PHASE_ROWS.map(func(id): return [Objectives.STEPS.has(id), Objectives.live_step(id, "cockpit"), Objectives.words(id)]),
		[[false, 0, "Swing loads into the furnace"], [false, 0, "Roll over the valves"], [false, 0, "Lure him into the wall"], [false, 0, "Ram the Admiral's scooter"]])
	t.eq("the scooter and a fight with no phase have no cockpit row",
		[Objectives.choose(CASES["ram_scooter"].merged({"open": true}, true)), Objectives.choose({"state": "boss", "open": true})], ["ram_scooter", "break_brindle"])


# One gain every `gap` seconds for `seconds`, in DT steps: posture drains to 10 between gains
# and climbs 8 on each, so it never nears 50.
func _feed(tally, seconds: float, gap := 1.0) -> void:
	var elapsed := 0.0
	var until_gain := 0.0
	while elapsed < seconds:
		if until_gain <= 0.0:
			tally.note_posture(10.0, false)
			tally.note_posture(18.0, false)
			until_gain = gap
		tally.step(DT)
		until_gain -= DT
		elapsed += DT


# The planted fault: a line that is back the moment the mark is gone.
class HastyLine:
	extends Objectives.StuckLine

	func step(delta: float, stuck: bool, marked: bool, ask := "", lines := 1) -> void:
		_away = 0.0
		super.step(delta, stuck, marked, ask, lines)


func _stuck_line(t) -> void:
	for hz in [60, 90, 120]:
		var line := Objectives.StuckLine.new()
		var up := 0.0
		for i in hz * 20:
			line.step(1.0 / hz, true, false)
			up += 1.0 / hz if line.saying else 0.0
		t.near("the stuck line is up once, for its seconds, at %d Hz" % hz, up, Objectives.StuckLine.SECONDS, 1.5 / hz)
	var line: Objectives.StuckLine = HastyLine.new() if T.plant_active("--plant-line-comes-straight-back") else Objectives.StuckLine.new()
	line.step(DT, true, true)
	t.eq("never while a mark on the ground holds it back", line.saying, false)
	line.step(DT, true, false)
	t.eq("it comes when none does", line.saying, true)
	line.step(DT, true, true)
	t.eq("and leaves with the next mark", line.saying, false)
	var away := 0.0
	while not line.saying and away < 10.0:
		line.step(DT, true, false)
		away += DT
	t.near("cut off before it could be read, it comes back 3 s later", away, Objectives.StuckLine.AWAY_SECONDS, DT * 1.5)
	for i in ceili(Objectives.StuckLine.READ_SECONDS / DT) + 1:
		line.step(DT, true, false)
	line.step(DT, true, true)
	for i in ceili(Objectives.StuckLine.AWAY_SECONDS / DT) + 2:
		line.step(DT, true, false)
	t.eq("once read, not again in this fight", line.saying, false)
	line.begin()
	line.step(DT, true, false)
	t.eq("a new fight may say it again", line.saying, true)
	line.step(DT, false, false)
	t.eq("a player who gets on has no line", line.saying, false)
	# Four asks one after the other, each stuck for 20 s: how often each is written.
	for lines in [1, 4]:
		line = Objectives.StuckLine.new()
		var said := {}
		for ask in ["1", "2", "3", "4", "2"]:
			for i in roundi(20.0 / DT):
				var was := line.saying
				line.step(DT, true, false, ask, lines)
				if line.saying and (not was or i == 0):
					said[ask] = said.get(ask, 0) + 1
		t.eq("a fight that may write %d writes that many, each once" % lines, said, {"1": 1} if lines == 1 else {"1": 1, "2": 1, "3": 1, "4": 1})
	line = Objectives.StuckLine.new()
	line.step(DT, true, false, "1", 4)
	t.eq("a line is up in the first phase", line.saying, true)
	line.step(DT, false, false, "2", 4)
	t.eq("and goes when that phase ends", line.saying, false)
	line.step(DT, true, false, "1", 4)
	t.eq("for good", line.saying, false)


func _struggle(t) -> void:
	var tally := Objectives.Struggle.new()
	_feed(tally, 9.5)
	t.eq("9.5 s of gains that never reach 50 is not yet struggling", tally.struggling, false)
	_feed(tally, 1.0)
	t.eq("10 s of gains that never reach 50 is struggling", tally.struggling, true)

	tally = Objectives.Struggle.new()
	_feed(tally, 8.5)
	tally.note_posture(52.0, false)
	_feed(tally, 6.0)
	t.eq("posture reaching 50 at second 9 never struggles", tally.struggling, false)

	tally = Objectives.Struggle.new()
	_feed(tally, 120.0, 4.0)
	t.eq("gains with 4 s gaps never count up", [tally.struggling, tally.tally <= Objectives.Struggle.GAIN_WINDOW + DT], [false, true])

	tally = Objectives.Struggle.new()
	_feed(tally, 12.0)
	tally.note_posture(0.0, true)
	t.eq("a stagger clears it", tally.struggling, false)
	_feed(tally, 12.0)
	t.eq("and it stays clear for the engagement", tally.struggling, false)
	tally.begin()
	_feed(tally, 10.5)
	t.eq("a new engagement counts again", tally.struggling, true)

	tally = Objectives.Struggle.new()
	var posture := 0.0
	var struggled := false
	for second in 60:
		posture += BossPosture.BASE["ram"]
		tally.note_posture(posture, posture >= 100.0)
		for i in 10:
			tally.step(DT)
		struggled = struggled or tally.struggling
		if posture >= 100.0:
			posture = 0.0
	t.eq("a matched build (30 a hit, a hit a second) never sees it", struggled, false)

	tally = Objectives.Struggle.new()
	_feed(tally, 12.0)
	t.eq("a build that has been struggling reads it", tally.struggling, true)
	for i in 100:
		tally.step(DT)
	tally.note_posture(30.0, false)
	t.eq("a gain after leaving for 10 s clears the struggle and the tally", [tally.struggling, tally.tally], [false, 0.0])
	_feed(tally, 6.0)
	t.eq("and it counts afresh from the return", tally.struggling, false)

	tally = Objectives.Struggle.new()
	for i in 200:
		tally.step(DT)
	t.eq("seconds with no gain at all never count", [tally.struggling, tally.tally], [false, 0.0])
	tally.begin()
	t.eq("a retry clears a standing struggle", tally.struggling, false)
