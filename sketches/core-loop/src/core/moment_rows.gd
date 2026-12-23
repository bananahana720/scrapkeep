extends RefCounted

# A new moment is one row below and one emit by whoever sees it happen. Nothing else changes:
#   "barrel_rolled": {"rank": 25, "wait": 1.5},                              (a row in ROWS)
#   events.moment_seen.emit("barrel_rolled", {"by": "hooker"})               (the deed's owner)
#   moment "barrel_rolled" in a line sheet, then node scripts/import-lines.mjs
# A line's needs may name what the emit carries, such as "by=hooker". trace_seen carries
# "by" (the kind of mark), "beside" (a thing next to it, or "") and "id" (the one place).
#
# rank settles a tie between moments that are equally specific. wait: seconds a moment holds
# out for a free instant before it is gone. in_fight: whoever answers it may speak in a fight.
# per_act: lines it gets in each act. every: seconds between two lines of it.
# quiet: a line of its own accord. set_piece: not an answer either, it comes when it comes. Two
# lines of the others, the answers to something the player did, never follow each other.
# first_call: beats every other moment, plays its rows in sheet order, one after the other
# within a run, wherever it is asked for, and at any speed. fixed: no mark holds its lines back.

const ROWS := {
	"opening": {"rank": 98, "wait": 2.0, "first_call": true, "set_piece": true, "fixed": true},
	"low_health": {"rank": 95, "wait": 4.0, "in_fight": true, "per_act": 1, "set_piece": true},
	"boss_beat": {"rank": 90, "wait": 3.0, "set_piece": true},
	"pair_setup": {"rank": 85, "wait": 8.0, "set_piece": true, "fixed": true},
	"first_words": {"rank": 80, "wait": 80.0},
	"back_again": {"rank": 70, "wait": 20.0},
	"same_hole": {"rank": 65, "wait": 4.0},
	"odd_win": {"rank": 60, "wait": 4.0},
	"gave_away": {"rank": 55, "wait": 20.0},
	"cage_thanks": {"rank": 75, "wait": 3.0, "set_piece": true},
	"radio_back": {"rank": 76, "wait": 4.0, "set_piece": true},
	"present_used": {"rank": 56, "wait": 4.0, "set_piece": true},
	"stepped_aside": {"rank": 42, "wait": 2.0, "set_piece": true},
	"pack_offshift": {"rank": 58, "wait": 4.0, "set_piece": true},
	"rogue_towed": {"rank": 57, "wait": 3.0, "in_fight": true},
	"rogue_left": {"rank": 59, "wait": 4.0},
	"rolled_past": {"rank": 50, "wait": 10.0},
	"trick_repeated": {"rank": 48, "wait": 4.0},
	"beat_felt": {"rank": 45, "wait": 2.5, "per_act": 1},
	"trace_seen": {"rank": 40, "wait": 2.5, "quiet": true},
	"pack_idle": {"rank": 39, "wait": 2.5, "set_piece": true},
	"pack_work": {"rank": 38, "wait": 2.0, "every": 45.0, "set_piece": true},
	"floats_back": {"rank": 37, "wait": 3.0, "every": 60.0},
	"floats_joined": {"rank": 36, "wait": 3.0, "every": 60.0},
	"barrow_beaten": {"rank": 33, "wait": 3.0},
	"barrow_wins": {"rank": 33, "wait": 3.0},
	"judges_score": {"rank": 31, "wait": 3.0},
	"crew_scored": {"rank": 32, "wait": 3.0, "every": 20.0},
	"crew_rammed": {"rank": 33, "wait": 3.0},
	"floats_left": {"rank": 34, "wait": 4.0, "every": 60.0},
	"flight_stupid": {"rank": 35, "wait": 2.0},
	"flight_long": {"rank": 30, "wait": 2.0},
	"near_miss": {"rank": 20, "wait": 1.5, "every": 60.0},
	"quiet_long": {"rank": 10, "wait": 2.0, "quiet": true},
}

# Machines and neighbours that have words, and the name a caption gives each. None has a
# recorded voice. A moment names the one it is about with "by".
const VOICES := {
	"fleet_chaser": "Chaser", "fleet_lobber": "Lobber", "fleet_hooker": "Hooker",
	"fleet_plated_brute": "Plated Brute", "fleet_mag_trapper": "Mag Trapper",
	"fleet_ramp_flipper": "Ramp Flipper",
	"dam_judge": "Railing hand", "pit_diner": "Miner", "rope_hand": "Rope hand",
}

# What each line of a pilot's opening waits for, in order: rolling, a quiet stretch, a trace
# (a quiet stretch where the park has none), a long quiet, a launch. A pilot without
# a row has OPENING's. "zones" keeps an opening to those parks; in them, a "first_trace" waits
# for the trace of the first one until it is behind.
const OPENING := {"waits": ["roll", "quiet", "trace", "quiet", "long_quiet"]}
const OPENINGS := {
	"sable": {"waits": ["roll", "quiet", "first_trace", "quiet", "launch"], "zones": ["1-1", "1-2"]},
}

# A rescue quest whose name is not the pilot it lets out.
const RESCUES := {"dig": "kest", "isles": "tally"}

# What a moment's own detail may carry, for a line's needs to name.
const CARRIED := ["count", "move", "step", "phase", "pilot_moment", "place", "by", "into", "things", "cause", "trick", "seconds",
	"neighbour_freed", "beside", "id"]

# Speakers who have words while there is a fight on, by their id up to the first "_". A new
# voice from outside goes here.
const OTHER_SIDE := ["brindle", "waking", "mind", "fleet"]
