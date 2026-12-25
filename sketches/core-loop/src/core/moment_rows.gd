extends RefCounted

# A new moment is one row below and one emit by whoever sees it happen. Nothing else changes:
#   "barrel_rolled": {"rank": 25, "wait": 1.5},                              (a row in ROWS)
#   events.moment_seen.emit("barrel_rolled", {"by": "hooker"})               (the deed's owner)
#   moment "barrel_rolled" in a line sheet, then node scripts/import-lines.mjs
# (A cage is the one exception: its owner calls ctx.lines.freed(who), which answers with the
# line's id.) A line's needs may name what the emit carries, such as "by=hooker". trace_seen carries
# "by" (the kind of mark), "beside" (a thing next to it, or "") and "id" (the one place).
#
# rank settles a tie between moments that are equally specific. wait: seconds a moment holds
# out for a free instant before it is gone. in_fight: whoever answers it may speak in a fight.
# per_act: lines it gets in each act. every: seconds between two lines of it.
# after_fight: warning marks and whatever is still coming do not stop it, and a fight does not
# take it down. It is never said late: cut off, it is not said again. fight_over carries "count",
# "hit", "move" and what a sheet's "special" names (fight_watch.gd).
# boss: the boss's own word. It does not sit out the rest after another line, and any two such
# lines are 20 s apart. boss_cue carries "who" (waking, mind) and "what" (hit_big, piece_off,
# missed, hit_landed).
# also: it may be answered with that moment's rows as well.
# after_hush: a scene's quiet does not drop it. It is held, and its wait starts when the quiet
# ends. A new run, park or retry still drops it.
# quiet: a line of its own accord. set_piece: not an answer either, it comes when it comes. Two
# lines of the others, the answers to something the player did, never follow each other.
# first_call: beats every other moment, plays its rows in sheet order, one after the other
# within a run, and wherever it is asked for. first: beats every other moment too, and no other
# line throws it away while it waits. fixed: no mark holds its lines back. odds: certain on a
# pilot's first run, later in one run out of three. words: the longest line it takes, 12 where
# it says nothing. earlier_park: crews and neighbours answer only what happened in another park.
# hush: speaker -> seconds of rest after their line of it. must_read: a line of it that is taken
# down before it could be read counts as not said, and comes again. alone: it is owed its line as
# it happens, so the rest after another line does not hold it back, and nothing else is picked
# while it waits. named_only: only the speaker the emit names as "by" answers it, and may be a
# pilot who is not driving. after_arrival: said no sooner than this many seconds into a park, so
# that it does not tread on the park's own gate. greeting: not said while the pilot still owes an
# opening. before_greetings: when both may be said, this one goes first, and a greeting takes a later
# turn. patient: seconds a fight, an opening still owed or a line on air may hold it before its wait
# starts; another line does not throw it away. gap: the quiet it needs after another line, in place of the whole rest. plainest_first: the first of its rows is the only
# one offered until it has been heard. carries: its line is chosen as the deed happens, is kept
# into the next park and no further, and is not checked against where the ball is when it is said.
# to_end: once up it stays for its whole time. No card, warning or ride takes it down, and with
# through_fight no fight either. until_heard: its odds count only once a line of it was heard in an
# earlier run; before that it is certain. asked_for: whoever raises it goes on until it was heard, so
# a line of it that was cut does not come again by itself. own_calm: whoever raises it has judged that
# nothing is near, and the screen's reckoning of a fight does not count, before it and while it is up: only one
# with a machine at the ball ends it. danger: it takes down a line with own_calm, which comes again once.

# look_back: the pilot looks back over the shoulder LOOK_LEAD_S before the line goes up, and forward again on its
# last words (moment_watch.gd looking_back()).
# last_call: carried by a notice that will not come again in this run. It waits for nothing but a fight and whoever
# else is speaking.

# Where the turn is due: the room in that zone, or anywhere past it. Once the beacon of the zone "door" is open,
# the way to the boss is the last chance for it. "by_the_room" holds as far from the middle of the room as near_m,
# and for after_s once the ball has left it.
const TURN := {"zone": "2-2", "at": Vector2(0.0, -20.0), "within": 45.0, "door": "3-2",
	"near_m": 80.0, "after_s": 15.0}

const ROWS := {
	"turn": {"rank": 99, "wait": 60.0, "first": true, "set_piece": true, "fixed": true, "odds": true, "until_heard": true,
		"must_read": true, "to_end": true, "through_fight": true, "own_calm": true, "asked_for": true, "look_back": true, "gap": 8.0, "hush": {"tally": 60.0}},
	"opening": {"rank": 98, "wait": 2.0, "first_call": true, "set_piece": true, "fixed": true, "must_read": true, "to_end": true,
		"through_fight": true, "after_arrival": 15.0},
	"low_health": {"rank": 95, "wait": 10.0, "in_fight": true, "danger": true, "per_act": 1, "set_piece": true, "words": 8},
	"boss_beat": {"rank": 90, "wait": 12.0, "set_piece": true, "boss": true, "after_hush": true},
	"boss_farewell": {"rank": 91, "wait": 90.0, "set_piece": true, "boss": true, "after_hush": true,
		"must_read": true, "carries": true, "also": "boss_beat"},
	"boss_cue": {"rank": 89, "wait": 1.5, "in_fight": true, "set_piece": true, "boss": true, "also": "boss_beat"},
	"warden_dry": {"rank": 88, "wait": 2.0, "in_fight": true, "set_piece": true, "words": 8, "plainest_first": true},
	"pair_setup": {"rank": 85, "wait": 8.0, "set_piece": true, "fixed": true, "odds": true, "must_read": true},
	"first_words": {"rank": 80, "wait": 80.0, "after_arrival": 15.0, "greeting": true},
	"back_again": {"rank": 70, "wait": 20.0},
	"same_hole": {"rank": 65, "wait": 4.0},
	"odd_win": {"rank": 60, "wait": 4.0, "words": 8},
	"gave_away": {"rank": 55, "wait": 20.0, "earlier_park": true},
	"cage_thanks": {"rank": 75, "wait": 8.0, "set_piece": true, "alone": true, "named_only": true},
	"bell_answer": {"rank": 72, "wait": 8.0, "set_piece": true},
	"supper": {"rank": 71, "wait": 30.0, "set_piece": true},
	"radio_back": {"rank": 76, "wait": 4.0, "set_piece": true},
	"present_used": {"rank": 56, "wait": 4.0, "set_piece": true},
	"stepped_aside": {"rank": 42, "wait": 2.0, "set_piece": true},
	"pack_offshift": {"rank": 58, "wait": 4.0, "set_piece": true, "words": 8},
	"rogue_towed": {"rank": 57, "wait": 3.0, "in_fight": true},
	"rogue_left": {"rank": 59, "wait": 4.0},
	"rolled_past": {"rank": 50, "wait": 10.0},
	"crew_brought_down": {"rank": 52, "wait": 12.0, "words": 8, "after_arrival": 15.0, "before_greetings": true,
		"patient": 45.0, "gap": 8.0},
	"crew_rolled_past": {"rank": 51, "wait": 12.0, "words": 8, "after_arrival": 15.0, "before_greetings": true,
		"patient": 45.0, "gap": 8.0},
	"trick_repeated": {"rank": 48, "wait": 4.0, "words": 8},
	"beat_felt": {"rank": 45, "wait": 2.5, "per_act": 1},
	"trace_seen": {"rank": 40, "wait": 2.5, "quiet": true},
	"pack_idle": {"rank": 39, "wait": 2.5, "set_piece": true, "words": 8},
	"pack_work": {"rank": 38, "wait": 2.0, "every": 45.0, "set_piece": true, "words": 8},
	"floats_back": {"rank": 37, "wait": 3.0, "every": 60.0},
	"floats_joined": {"rank": 36, "wait": 3.0, "every": 60.0},
	"barrow_beaten": {"rank": 33, "wait": 3.0},
	"barrow_wins": {"rank": 33, "wait": 3.0},
	"judges_score": {"rank": 31, "wait": 3.0},
	"crew_scored": {"rank": 32, "wait": 3.0, "every": 20.0},
	"crew_rammed": {"rank": 33, "wait": 3.0},
	"floats_left": {"rank": 34, "wait": 4.0, "every": 60.0},
	"flight_stupid": {"rank": 35, "wait": 2.0, "words": 8},
	"flight_long": {"rank": 30, "wait": 2.0, "words": 8},
	"fight_over": {"rank": 36, "wait": 2.0, "every": 75.0, "after_fight": true, "words": 8},
	"near_miss": {"rank": 20, "wait": 1.5, "every": 60.0, "words": 8},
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
	"patch": {"waits": ["roll", "quiet", "quiet", "long_quiet"]},
}

# Speakers of the other side who also have words outside their fight, where their thing stands.
const ROAMING := ["brindle"]

# What a line may still owe with "not_yet=", in the order it is owed, one an evening.
const QUESTIONS := ["where", "cages", "knock", "horn", "runner"]

# A rescue quest whose name is not the pilot it lets out.
const RESCUES := {"dig": "kest", "isles": "tally"}

# What a moment's own detail may carry, for a line's needs to name.
const CARRIED := ["count", "move", "step", "phase", "pilot_moment", "place", "by", "into", "things", "cause", "trick", "seconds",
	"neighbour_freed", "beside", "id", "who", "what", "hit", "untouched", "hit_hard", "hook", "slam", "by_the_room"]

# Speakers who have words while there is a fight on, by their id up to the first "_". A new
# voice from outside goes here.
const OTHER_SIDE := ["brindle", "waking", "mind", "fleet"]
