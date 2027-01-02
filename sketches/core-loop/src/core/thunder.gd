extends RefCounted

# The ball owns the thunder: a gun, a turret or a spark moves neither camera nor pad and sounds softer,
# and a bomb only shakes the camera a little. The ball's own hits come in three steps:
# it knocks a machine, it wrecks one, it breaks a crowd. Each hit of a chain plays the next note of the pilot's tune.
# Danger, damage and the Warden's own moments are not touched. Every strength of it is a number in this file.
# A start with FLAG, or F2 in a developer's start, brings back the old feel to compare.

const FLAG := "--no-thunder"
const BALL := ["ram", "stomp", "slam"]
# A machine the ball swings on its cable, and one it threw into the next. These blows move nothing by themselves, but
# what they wreck is the ball's work and makes its charge grow. A thrown one counts this long after the ball's own blow.
const SWUNG := "flail"
const THROWN := "pin"
const THROWN_MS := 1000

# Shares of what a heavy hit does with the switch off: camera kick, zoom and shake, and the pad. `dull` is the kick of a
# blow that does nothing. It has its own number, so a harder kick for the blows that count never makes it harder too.
const STEPS := {
	"knock": {"kick": 0.79, "dull": 0.55, "zoom": 0.4, "shake": 0.5, "pad": 0.6},
	"wreck": {"kick": 1.44, "zoom": 1.0, "shake": 1.0, "pad": 1.0},
}
# A charge that wrecks one machine after the other hits harder each time, up to `most`. The view leans in with it,
# one step for each machine: the first is for a swung or thrown machine alone, a ram has its own.
const GROW := {"by": 0.3, "most": 1.9, "zoom": [-2.0, -3.0, -3.75], "zoom_s": 0.3}
# A machine the ball wrecks folds against it: the struck side goes with the blow at once, the far side stands still for the
# length of the contact. `most` is how much of its length it can lose, `stays` how much of that stays bent, `lean` how far
# its top is left behind for each metre lost. Fresh viewers called it the heavier hit nine times out of nine. Letting the
# loose parts go later than the heavy one was tried beside it: five of six found that lighter.
const FOLDS := {"most": 0.36, "stays": 0.85, "lean": 0.3}
# What a bomb or a special's blast keeps of its shake.
const BLAST_SHAKE := 0.5
# A crowd is broken when the ball wrecks this many before `ms` have passed since the first.
const CROWD := {"kills": 4, "ms": 600, "zoom": -4.5, "zoom_s": 0.35, "bass": "chunk_low", "bass_db": 0.0}
# After it the small sounds step back: the row of that name in mix_rows.gd.
const HUSH := "crowd_broken"
# A machine that dies this long after the ball struck it, by falling or against a wall, still counts as the ball's.
const FALL_MS := 3000
const GUN_DB := -6.0
# A shot ticks lightly on the pad, this share of the old one, and only while nothing else is felt there.
const GUN_TICK := 0.5
# The guns open a machine: from then on one ram at cruising speed wrecks it. That wreck kicks as if the charge had
# already wrecked `steps` more.
const SET_UP := {"steps": 1, "sound": "armor_crack", "db": -1.0, "pitch": 1.0, "gap_s": 0.18}
# A chain of ball hits lives this long after its last one. Machines hit within `gap_s` are one hit.
const CHAIN_S := 2.5
const CHAIN_GAP_S := 0.09
# From this many hits on the band plays the rest of the tune when the chain ends.
const ANSWER_FROM := 4
const TUNE_DB := 6.0
const TUNE_WARNED_DB := -8.0
const ANSWER_DB := 4.0
# This long after a warning a note is softer and the answer is left out.
const ANSWER_CLEAR_S := 1.5

static var on := true


static func is_ball(kind: String) -> bool:
	return kind in BALL


# Whether this hit may move the camera and the pad.
static func moves(kind: String) -> bool:
	return not on or is_ball(kind)


static func gun_db() -> float:
	return GUN_DB if on else 0.0


# The share of a heavy hit's feedback. `part` is one of the fields of STEPS.
static func share(wrecked: bool, part: String) -> float:
	return float(STEPS["wreck" if wrecked else "knock"][part]) if on else 1.0


# How much harder the wreck of a charge's `count`-th machine kicks.
static func grown(count: int) -> float:
	return minf(1.0 + float(GROW["by"]) * maxi(count - 1, 0), float(GROW["most"])) if on else 1.0


# How much shorter a struck body of this length is while its near side has gone `near` metres and its far side `far`.
static func fold(near: float, far: float, length: float, was := 0.0) -> float:
	if not on:
		return 0.0
	return maxf(clampf(near - far, 0.0, length * float(FOLDS["most"])), was * float(FOLDS["stays"]))


static func reset_for_tests() -> void:
	on = true
