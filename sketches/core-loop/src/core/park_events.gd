extends RefCounted

# Which rows of a park's layout run, keyed by the park. These are kept out of the layout file and
# park_defs.gd on purpose: an edit to either makes a park's baked maps stale.

# Events and weather that do not run: not by clock, Warden phase or activity, and not for anything
# in the world that calls trigger_event().
const OFF := {
	"park_dam": ["plunge_pool_flood", "slot_flash_flood", "rim_lightning", "toe_vents_wake", "powerhouse_boiler", "monsoon_buildup"],
	"park_flume": ["wasteway_flash_flood", "dust_squall"],
	"park_pit": ["tailings_slump", "bench3_drill_barge", "sump_flood", "hoist_boiler", "dust_devils"],
	"park_sinkhole": ["junction_machine_wakes", "cenote_drain", "pump_boiler", "bore_barge", "afternoon_monsoon"],
	"park_islands": ["fin_rim_collapse", "isle_shed", "cloud_rise"],
	"park_crown": ["raft_drop", "collector_burst", "gauntlet_dropship"],
}

# Off rows a player's own machine starts: trigger_event() takes these and no other off row.
const BY_HAND := {
	"park_pit": ["tailings_slump"],
	"park_crown": ["gauntlet_dropship"],
}

# Events that come only once the park's Warden is down, whatever the layout says starts them.
const AFTER_WARDEN := {
	"park_dam": ["east_bench_dropship"],
}


# Whether trigger_event() starts this row in this park.
static func answers(map_id: String, id: String) -> bool:
	return not OFF.get(map_id, []).has(id) or BY_HAND.get(map_id, []).has(id)
