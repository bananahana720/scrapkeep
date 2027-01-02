extends SceneTree

const RunState := preload("res://src/core/run_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Companion := preload("res://src/core/companion.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const Panels := preload("res://src/build/panels.gd")
const T := preload("res://tests/support/t.gd")

# Every field of the run is either brought back by Continue inside a park or stands here with the reason why not. The
# list of fields comes from the script itself, so a new one that nobody thought of turns this red.

const NOT_KEPT := {
	"events": "the wiring of this game",
	"class_def": "found again by the pilot's id, which is written",
	"one_shot_guard": "a rule set by the build and the tier",
	"armor_mode": "a rule set when the run is set up",
	"scrap_per_hp": "a rule set when the run is set up",
	"wear_on": "a rule set when the run is set up",
	"mitigation": "worked out from the parts",
	"armour_share": "worked out from the parts; hotwire_shell_held_test rolls fast with the shell that changes it",
	"brace_hook": "wiring", "deflect_hook": "wiring", "ward_hook": "wiring", "death_save_hook": "wiring", "defend_hook": "wiring",
	"ride_hook": "wiring", "ride_out_hook": "wiring", "fight_scale_hook": "wiring", "fight_body_hook": "wiring", "won_hook": "wiring",
	"_parts_ref": "wiring", "_id_rng": "names new runs, never this one",
	"consumable_grace_left": "seconds of cover, over long before the game is back",
	"_dark_left": "seconds of cover after a fall, over long before the game is back", "_shelter_left": "the same", "_since_return": "a clock since the last fall",
	"escape_window_left": "seconds of an escape, over with the danger it was for",
	"escape_window_active": "worked out from escape_window_left",
	"since_damage": "a clock since the last hit; Continue starts out of a fight",
	"_big_hit_wait": "a clock of one hit",
	"_wound": "open for seconds after a blow; a new park starts whole", "_wound_left": "the clock of _wound", "_wound_by": "who dealt _wound",
	"over": "a finished run is never continued",
	"cleared": "a cleared park has its own document", "landed": "only a cleared park's document has it",
	"bot_driven": "who plays, not what was earned",
	"anomalies": "a report for the log", "metrics": "a report for the log",
	"run_seed_override": "a tool's wish for the next run", "route_seed": "a tool's wish",
	"last_kill_triggerless": "about the kill of this tick", "last_kill_source": "about the kill of this tick",
	"_caught": "about the blow of this tick", "kill_tags": "about the kill of this tick",
	"_stage_entered": "set by entering the park",
	"_snapshot": "what a retry returns to: the entrance", "_stage_starts": "what a retry returns to: the entrance",
	"_pocket_draw_entrance_doc": "a cache of the writer",
}
# Set by the entrance document or by run id and stage having to match.
const SAME := ["run_id", "stage", "_loaded_class_id"]

var _t := T.new("run_progress_fields_test")


class Grown extends "res://src/core/run_state.gd":
	var forgotten := 0


# A value unlike the one a new run has. The drawn pockets have a form of their own and are compared in a real park.
func _samples() -> Dictionary:
	var piece: String = Companion.PIECES[0]["id"]
	return {
		"max_hp": 140.0, "hp": 66.5, "scrap": 41, "mass": 312.5, "bonus_cores": 3, "pocket_draw_cache": null, "part_offers": {"ten_pin": 2},
		"trade_memory": TradePockets.memory().merged({"risk_taken": true, "last_appeared": 1}, true),
		"trade_contracts": {"stage": 1, "overtime_signed": true, "signed_at_s": 12.5, "overtime_settled": false, "auction_spent": true, "auctions_won": 1, "contract_curses": 1},
		"curses": {"slick": {"stacks": 2, "source": "custom", "tier": 1}}, "companion_salvage": {"kills": 4}, "consumable_state": {"overload": 1},
		"loop_tally": {"ram": 3}, "parts": ["boost_coil", "ten_pin"], "panels": [Panels.ROWS.keys()[0]],
		"consumables": ["scrap_dice"], "consumable_slots": 2, "relics": {"a_relic": 1}, "kills": 23, "events_won": ["crane"], "run_time": 412.5,
		"_tallies": {"kills": 23, "deaths": 0, "stages_cleared": 1}, "_seen_wardens": {"1/1": true}, "stage_time": 77.5, "retries": 1,
		"death_save_spent": true, "_wear_accum": 0.25, "run_seed": 9001, "world": 1, "cogs": 1756, "earned_cogs": 1900, "spent_cogs": 144,
		"companion": {"chassis": Companion.CHASSIS, "owned": [piece], "sockets": [piece], "escape_ready": true, "escape_spent": false},
		"start_pick": {"options": StartPicks.draw("rivet", 9001, 0), "rerolls_left": 1, "taken": ""}, "run_tier": 1, "event_core_grants": 2,
		"pick_opened": true, "_tier_closed": true, "settled": ["a_mark"], "retries_spent": {1: 1}, "extra": {"freed": ["rivet"]},
		"tree_picks": ["a1"], "craft_turns": ["a_turn"], "tree_allowed": 2, "tree_late_skipped": true, "sails_out": true,
		"hunts_met": {"a_pair": true}, "hunts_hit": ["a_pair"], "_heft_class": 2, "class_rewarded": 2,
	}


static func _fields(script: Script) -> Array:
	var out := []
	for property in script.get_script_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(String(property.name))
	return out


func _fresh(script):
	var run = script.new(null, 7)
	run.begin(ClassDef.all()[0])
	run.run_id = "1760000000-004242"
	run.stage = 1
	run.world = 1
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	return run


# A whole number and the same number with a point are one value to the run.
static func _as_read(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value, "", true, true)), "", true)


# The fields that are neither brought back nor excused.
func _lost(script) -> PackedStringArray:
	var samples := _samples()
	var out := PackedStringArray()
	var before = _fresh(script)
	for key in _fields(script):
		if NOT_KEPT.has(key) or key in SAME:
			continue
		if not samples.has(key):
			out.append("%s: no sample" % key)
		elif samples[key] != null:
			if samples[key] is Array:
				before.get(key).assign(samples[key])
			else:
				before.set(key, samples[key])
	var parsed: Variant = JSON.parse_string(JSON.stringify(before.to_now_doc(null), "", true, true))
	var after = _fresh(script)
	if not after.take_up_now(parsed):
		out.append("the document is refused: %s" % RunState.validate_now_doc(parsed))
		return out
	for key in samples:
		var was: Variant = before.get(key)
		var now: Variant = after.get(key)
		if _as_read(was) != _as_read(now):
			out.append("%s: %s came back as %s" % [key, was, now])
	return out


func _initialize() -> void:
	_t.eq("nothing is forgotten", "; ".join(_lost(RunState)), "")
	_t.eq("no excuse is out of date", NOT_KEPT.keys().filter(func(key): return not key in _fields(RunState)), [])
	_t.check("a new field that nobody thought of is found", "forgotten: no sample" in _lost(Grown), str(_lost(Grown)))
	# A run saved before the old shop and carrying a core left the game still names them.
	var saved: RunState = _fresh(RunState)
	var old: Dictionary = JSON.parse_string(JSON.stringify(saved.to_now_doc(null), "", true, true))
	var inner: Dictionary = old["run"]
	inner.merge({"scrap_ingots": {"1": 2}, "brew": 2, "brew_stage": 1, "carried_core": "tl_core", "core_seat": "tl_core", "arrived_core": "tl_core"})
	var next: RunState = _fresh(RunState)
	var _taken := _t.eq("a run that names what left the game is still taken up", next.take_up_now(old), true)
	quit(_t.verdict())
