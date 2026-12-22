extends RefCounted

# An empty choice keeps the ordinary breach. Each other route uses sites present
# in every layout of its park, including when an authored pack rolls an alternate.
const CAMP := {"needs": ["enemy_camp"], "memo": "Clear the outpost. Yard opens."}
const RELAY := {"needs": ["hold_the_relay"], "memo": "Hold the relay. Yard opens."}
const SURGE := {"needs": ["surge_run"], "memo": "Outrun the surge. Yard opens."}
const AMBUSH := {"needs": ["ambush_altar"], "memo": "Break the ambush. Yard opens."}
const HAULER := {"needs": ["hauler_bounty"], "memo": "Stop the hauler. Yard opens."}
const SIGNAL := {"needs": ["hold_the_relay", "enemy_camp"], "memo": "Relay and outpost. Yard opens."}
const FREIGHT := {"needs": ["enemy_camp", "hauler_bounty"], "memo": "Outpost and hauler. Yard opens."}
const STORM := {"needs": ["hold_the_relay", "hauler_bounty"], "memo": "Relay and hauler. Yard opens."}

const ROWS := {
	"park_dam": {
		"jobs": [CAMP, RELAY, {}], "breach_bit": 2,
		"gate": {"packs": 5, "also": ["enemy_camp"], "max_s": 75.0},
		"lock": {"id": "apron_crew", "within_m": 200.0, "sentry": {"kind": "lobber", "within_m": 330.0, "ahead_m": 60.0, "side_m": 20.0}, "radius_m": 26.0, "ahead_m": 10.0, "max_s": 60.0, "wave_gap_s": 3.5,
			"waves": [["chaser", "chaser", "lobber"], ["lobber", "lobber", "chaser"], ["chaser", "chaser", "chaser", "lobber"], ["boom_tender", "lobber", "chaser", "chaser"], ["chaser", "chaser", "lobber", "lobber", "ramp_flipper"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "plated_brute"}},
	},
	"park_flume": {
		"jobs": [AMBUSH, SURGE],
		"gate": {"packs": 1, "also": ["enemy_camp"], "max_s": 75.0},
		"lock": {"id": "forecourt_crew", "within_m": 210.0, "radius_m": 26.0, "ahead_m": 10.0, "max_s": 70.0, "wave_gap_s": 3.5,
			"waves": [["chaser", "chaser", "lobber"], ["chaser", "lobber", "lobber"], ["chaser", "chaser", "lobber", "lobber"], ["lobber", "chaser", "chaser"], ["chaser", "lobber", "lobber"], ["hooker", "chaser", "chaser", "lobber"], ["chaser", "chaser", "chaser", "lobber", "ramp_flipper"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "plated_brute"}},
	},
	"park_pit": {
		"jobs": [RELAY, AMBUSH, {}], "breach_bit": 4,
		"lock": {"id": "bench_crew", "within_m": 190.0, "sentry": {"kind": "burrower", "within_m": 310.0, "ahead_m": 55.0, "side_m": 18.0}, "radius_m": 26.0, "ahead_m": 10.0, "max_s": 65.0, "wave_gap_s": 3.5,
			"waves": [["burrower", "burrower", "lamp_swarm"], ["pit_jaw", "burrower", "lamp_swarm"], ["burrower", "lamp_swarm", "lamp_swarm"], ["prop_crew", "burrower", "burrower"], ["burrower", "burrower", "lamp_swarm", "prop_crew"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "pit_jaw"}},
	},
	"park_sinkhole": {
		"jobs": [HAULER, SIGNAL],
		"lock": {"id": "cenote_crew", "within_m": 200.0, "sentry": {"kind": "lamp_swarm", "within_m": 320.0, "ahead_m": 60.0, "side_m": 20.0}, "radius_m": 28.0, "ahead_m": 10.0, "max_s": 70.0, "wave_gap_s": 3.5,
			"waves": [["burrower", "burrower", "lamp_swarm"], ["pit_jaw", "lamp_swarm", "burrower"], ["prop_crew", "burrower", "burrower", "lamp_swarm"], ["drill_crew", "burrower", "lamp_swarm"], ["burrower", "burrower", "prop_crew", "lamp_swarm"], ["drill_crew", "prop_crew", "burrower", "lamp_swarm"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "drill_crew"}},
	},
	"park_islands": {
		"jobs": [SURGE, HAULER, {}], "breach_bit": 8,
		"lock": {"id": "mooring_crew", "within_m": 200.0, "sentry": {"kind": "line_cutter", "within_m": 320.0, "ahead_m": 60.0, "side_m": 18.0}, "radius_m": 28.0, "ahead_m": 10.0, "max_s": 70.0, "wave_gap_s": 3.5,
			"waves": [["line_cutter", "line_cutter", "kite_drone"], ["anchor_crew", "kite_drone", "line_cutter"], ["line_cutter", "kite_drone", "gap_net"], ["anchor_crew", "line_cutter", "line_cutter", "kite_drone"], ["kite_drone", "kite_drone", "gap_net", "line_cutter"], ["line_cutter", "line_cutter", "kite_drone", "gap_net"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "ballast_heavy"}},
	},
	"park_crown": {
		"jobs": [STORM, FREIGHT],
		"lock": {"id": "summit_crew", "within_m": 210.0, "sentry": {"kind": "kite_drone", "within_m": 330.0, "ahead_m": 60.0, "side_m": 20.0}, "radius_m": 28.0, "ahead_m": 10.0, "max_s": 75.0, "wave_gap_s": 3.5,
			"waves": [["line_cutter", "kite_drone", "kite_drone"], ["line_cutter", "line_cutter", "gap_net"], ["gap_net", "kite_drone", "kite_drone", "line_cutter"], ["anchor_crew", "line_cutter", "kite_drone"], ["line_cutter", "line_cutter", "kite_drone", "gap_net"], ["ballast_heavy", "kite_drone", "kite_drone", "gap_net"], ["line_cutter", "line_cutter", "kite_drone", "kite_drone", "gap_net"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "ballast_heavy"}},
	},
}


static func row(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})


static func job(map_id: String, run_seed: int) -> Dictionary:
	var park := row(map_id)
	if park.is_empty():
		return {}
	# Adjacent parks lead with different work on each beat. Separate bits
	# let one crew offer a direct breach without sending every crew home.
	var beat := posmod(run_seed, 2)
	if beat == 0 and (run_seed & int(park.get("breach_bit", 0))) != 0:
		return park.jobs.back()
	return park.jobs[beat]
