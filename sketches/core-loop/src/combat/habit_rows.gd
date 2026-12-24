extends RefCounted

# How the machines learn a pilot's favourite act. Numbers only: habits.gd counts by them.
const HOOK := "hook"
const SLAM := "slam"
const RAM := "ram"
const SHOOT := "shoot"

const NOTICED := 1
const TRIES := 2
const KNOWS := 3
const HOLE := 4

# Three machines make a fight. It is over when nobody of that pack has fallen for `quiet_s`.
const COUNT := {"machines": 3, "quiet_s": 6.0, "fights_to_notice": 3, "fights_per_step": 1, "forgotten_for": 2}

# By world. `from_park` is the first of its parks in which anything is prepared, `groups` how many packs of one park
# do it, `posts` how many things they prepare at each step.
const WORLDS := {
	1: {"acts": [HOOK], "from_park": 2, "groups": 1, "posts": {TRIES: 1, KNOWS: 2, HOLE: 2}},
}

# What a machine fell to, by the source its last blow carried.
const ACT_OF := {
	"ram": RAM, "air_ram": RAM, "rebound": RAM,
	"slam": SLAM, "stomp": SLAM,
	"runner": SHOOT, "arc": SHOOT, "turret": SHOOT, "sticky": SHOOT, "shell": SHOOT, "claw": SHOOT, "ledger": SHOOT, "cannon": SHOOT,
	"line": SHOOT,
}


# A hook that brought the ball there wins over the blow it landed with.
static func act_of(source: String, by_hook: bool) -> String:
	if by_hook and ACT_OF.get(source, "") in [RAM, SLAM]:
		return HOOK
	return ACT_OF.get(source, "")


static func world_row(world: int) -> Dictionary:
	return WORLDS.get(world, {})
