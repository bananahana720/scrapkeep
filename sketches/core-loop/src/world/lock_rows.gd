extends RefCounted

# An empty choice offers no bonus. Each other route uses sites present
# in every layout of its park, including when an authored pack rolls an alternate.
# "before_warden" is where Continue puts the ball once the Warden's fight has begun.
const CAMP := {"needs": ["enemy_camp"], "memo": "Clear outpost. Double cogs."}
const RELAY := {"needs": ["hold_the_relay"], "memo": "Hold relay. Double cogs."}
const SURGE := {"needs": ["surge_run"], "memo": "Outrun surge. Double cogs."}
const AMBUSH := {"needs": ["ambush_altar"], "memo": "Survive ambush. Double cogs."}
const HAULER := {"needs": ["hauler_bounty"], "memo": "Stop hauler. Double cogs."}
const SIGNAL := {"needs": ["hold_the_relay", "enemy_camp"], "memo": "Relay + outpost. Double cogs."}
const FREIGHT := {"needs": ["enemy_camp", "hauler_bounty"], "memo": "Outpost + hauler. Double cogs."}
const STORM := {"needs": ["hold_the_relay", "hauler_bounty"], "memo": "Relay + hauler. Double cogs."}

# When a park may write on the screen (src/ui/first_words.gd): the goal comes `goal_s` after the arrival at the latest,
# and `fight_goal_s` after the first smash in a fight that never stops. Two orders start at least `order_gap_s` apart,
# and no second voice begins within `voice_gap_s` of the arrival. The first `view_s` belong to the view and the ball: a
# gift's card, the radio's card and the foreman's note wait for their end. Before the first smash one voice speaks; only
# the pilot's own first words may follow it, and begin within `pilot_s`.
const QUIET_START := {"view_s": 10.0, "goal_s": 25.0, "fight_goal_s": 40.0, "order_gap_s": 6.0, "voice_gap_s": 6.0, "pilot_s": Vector2(15.0, 20.0)}

# What a park shows before its Warden (src/core/park_first.gd says what each limit means).
const PARK_FIRST := {"take_m": 300.0, "leave_m": 360.0, "ahead_m": 20.0, "pass_m": 40.0, "near_m": 30.0, "pass_s": 0.5,
	"aside_m": 250.0, "roll_mps": 8.0, "turn_cost": 0.5, "warden_m": 200.0, "warden_clear_m": 240.0, "most": 3, "passes": 2}
# The Islands' first deck and their outpost lie this far apart, with nothing between them.
const ISLANDS_FIRST := {"take_m": 620.0, "leave_m": 700.0}
# The Pit's Warden stands on the straight road, so its layout has no stops (src/core/goal_stops.gd). Its outpost lies
# round the rock beside that road: the lamp stays on the road until the ball has the bench open before it.
const PIT_FIRST := {"stops": [{"at": [0, -320], "until": [-600, -330, 600, 800]}]}

# The Flume's first stop is the way down past the rock. Its layout lets the lamp go on when the ball is still 13 m short of
# it and what comes next stands 400 m away; here the ball has come to it.
const FLUME_FIRST := {"stops": [{"at": [-365, -587], "until": [-780, -590, 520, 780]}]}

# East of the Dam's long spillway hall the straight way to its Warden runs into the hall. The way out is round its
# north end (src/core/way_round.gd), and the way's first stop lies behind whoever is there.
const DAM_ROUND := [
	{"at": Vector2(156, 572), "from": Rect2(142, 416, 58, 150), "wall": Rect2(96, 418, 52, 148), "past": Vector2(120, 400)},
	{"at": Vector2(66, 594), "from": Rect2(78, 562, 122, 38), "wall": Rect2(78, 556, 30, 22)},
]

const ROWS := {
	"park_dam": {
		"round": DAM_ROUND,
		"quiet_start": QUIET_START, "park_first": PARK_FIRST,
		# One job on purpose: the Dam's first minutes belong to the ride.
		"jobs": [CAMP, {}], "single_job": true,
		"conduits": 5, "solid_edge_kits": true, "before_warden": Vector2(0.0, 498.0),
		"lock": {"id": "apron_crew", "within_m": 200.0, "sentry": {"kind": "lobber", "within_m": 330.0, "ahead_m": 60.0, "side_m": 20.0}, "radius_m": 26.0, "wave_gap_s": 3.5,
			"waves": [["chaser", "chaser", "lobber"], ["lobber", "lobber", "chaser"], ["chaser", "chaser", "chaser", "lobber"], ["lobber", "lobber", "chaser", "chaser"], ["chaser", "chaser", "lobber", "lobber", "ramp_flipper"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "plated_brute"}},
	},
	"park_flume": {
		"quiet_start": QUIET_START, "park_first": PARK_FIRST, "park_first_own": FLUME_FIRST,
		"jobs": [SURGE, CAMP], "solid_edge_kits": true, "before_warden": Vector2(240.0, 415.0),
		"lock": {"id": "forecourt_crew", "within_m": 210.0, "radius_m": 26.0, "wave_gap_s": 3.5,
			"waves": [["chaser", "chaser", "lobber"], ["chaser", "lobber", "lobber"], ["chaser", "chaser", "lobber", "lobber"], ["lobber", "chaser", "chaser"], ["chaser", "lobber", "lobber"], ["lobber", "chaser", "chaser", "lobber"], ["chaser", "chaser", "chaser", "lobber", "ramp_flipper"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "plated_brute"}},
	},
	"park_pit": {
		"quiet_start": QUIET_START, "park_first": PARK_FIRST, "park_first_own": PIT_FIRST,
		"jobs": [RELAY, AMBUSH, {}], "breach_bit": 4, "solid_edge_kits": true, "before_warden": Vector2(0.0, 114.0),
		"lock": {"id": "bench_crew", "walks_off": true, "within_m": 190.0, "sentry": {"kind": "burrower", "within_m": 310.0, "ahead_m": 55.0, "side_m": 18.0}, "radius_m": 26.0, "wave_gap_s": 3.5,
			"waves": [["burrower", "burrower", "lamp_swarm"], ["pit_jaw", "burrower", "lamp_swarm"], ["burrower", "lamp_swarm", "lamp_swarm"], ["prop_crew", "burrower", "burrower"], ["burrower", "burrower", "lamp_swarm", "prop_crew"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "pit_jaw"}},
	},
	"park_sinkhole": {
		"quiet_start": QUIET_START, "park_first": PARK_FIRST,
		"jobs": [HAULER, SIGNAL], "solid_edge_kits": true, "before_warden": Vector2(58.0, 384.0),
		"lock": {"id": "cenote_crew", "within_m": 200.0, "sentry": {"kind": "lamp_swarm", "within_m": 320.0, "ahead_m": 60.0, "side_m": 20.0}, "radius_m": 28.0, "wave_gap_s": 3.5,
			"waves": [["burrower", "burrower", "lamp_swarm"], ["pit_jaw", "lamp_swarm", "burrower"], ["prop_crew", "burrower", "burrower", "lamp_swarm"], ["drill_crew", "burrower", "lamp_swarm"], ["burrower", "burrower", "prop_crew", "lamp_swarm"], ["drill_crew", "prop_crew", "burrower", "lamp_swarm"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "drill_crew"}},
	},
	"park_islands": {
		"quiet_start": QUIET_START, "park_first": PARK_FIRST, "park_first_own": ISLANDS_FIRST,
		"jobs": [CAMP, HAULER, {}], "breach_bit": 8, "before_warden": Vector2(0.0, 390.0),
		"lock": {"id": "mooring_crew", "within_m": 200.0, "sentry": {"kind": "line_cutter", "within_m": 320.0, "ahead_m": 60.0, "side_m": 18.0}, "radius_m": 28.0, "wave_gap_s": 3.5,
			"waves": [["line_cutter", "line_cutter", "kite_drone"], ["anchor_crew", "kite_drone", "line_cutter"], ["line_cutter", "kite_drone", "gap_net"], ["anchor_crew", "line_cutter", "line_cutter", "kite_drone"], ["kite_drone", "kite_drone", "gap_net", "line_cutter"], ["line_cutter", "line_cutter", "kite_drone", "gap_net"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "ballast_heavy"}},
	},
	"park_crown": {
		"quiet_start": QUIET_START, "park_first": PARK_FIRST,
		"jobs": [HAULER, CAMP], "before_warden": Vector2(0.0, 342.0),
		"lock": {"id": "summit_crew", "within_m": 210.0, "sentry": {"kind": "kite_drone", "within_m": 330.0, "ahead_m": 60.0, "side_m": 20.0}, "radius_m": 28.0, "wave_gap_s": 3.5,
			"waves": [["line_cutter", "kite_drone", "kite_drone"], ["line_cutter", "line_cutter", "gap_net"], ["gap_net", "kite_drone", "kite_drone", "line_cutter"], ["anchor_crew", "line_cutter", "kite_drone"], ["line_cutter", "line_cutter", "kite_drone", "gap_net"], ["ballast_heavy", "kite_drone", "kite_drone", "gap_net"], ["line_cutter", "line_cutter", "kite_drone", "kite_drone", "gap_net"]],
			"overtime": {"flow": [0.0, 0.0, 1.0], "elite": "ballast_heavy"}},
	},
	"park_kilns": {"quiet_start": QUIET_START, "jobs": [{}]},
	"park_track": {"quiet_start": QUIET_START, "jobs": [{}]},
}


static func row(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})


# Where a run that was left in the Warden's fight comes back: outside its ring, with a clear way in. INF for a park without one.
static func before_warden(map_id: String) -> Vector2:
	return row(map_id).get("before_warden", Vector2.INF)


# Empty for a place that may write from the first moment.
static func quiet_start(map_id: String) -> Dictionary:
	return row(map_id).get("quiet_start", {})


# Empty for a place whose Warden is the goal from the first moment.
static func park_first(map_id: String) -> Dictionary:
	var park := row(map_id)
	return park.get("park_first", {}).merged(park.get("park_first_own", {}), true)


# The side places whose straight way to the goal runs into a wall.
static func way_round(map_id: String) -> Array:
	return row(map_id).get("round", [])


# Whether the place a run is in, or is just entering, begins quietly.
static func begins_quietly(ctx) -> bool:
	var run = ctx.get("run")
	return run != null and ctx.stages != null and not quiet_start(String(ctx.stages.of(run.stage).get("map", ""))).is_empty()


static func job(map_id: String, run_seed: int) -> Dictionary:
	return job_in(row(map_id), run_seed)


static func job_in(park: Dictionary, run_seed: int) -> Dictionary:
	if park.is_empty():
		return {}
	# Adjacent parks lead with different work on each beat. Separate bits
	# let one crew offer a direct breach without sending every crew home.
	var beat := posmod(run_seed, 2)
	if beat == 0 and (run_seed & int(park.get("breach_bit", 0))) != 0:
		return park.jobs.back()
	return park.jobs[beat % park.jobs.size()]
