extends RefCounted

# Who the many small machines of a park's horde are (horde_crowd.gd), one row a stage. "kind": the machine whose far
# figure they wear, "size": how large against it, so that a light one is never taken for the full machine that strikes,
# "gait": how much they hop and rock as they run, "most": how many come in a horde the player called. The clock's horde is smaller.
const STAGES := [
	{"kind": "chaser", "size": 0.55, "gait": 0.5, "most": 160},
	{"kind": "chaser", "size": 0.55, "gait": 0.5, "most": 200},
	{"kind": "burrower", "size": 0.42, "gait": 0.2, "most": 220},
	{"kind": "burrower", "size": 0.42, "gait": 0.2, "most": 260},
	{"kind": "lamp_swarm", "size": 0.45, "gait": 1.0, "most": 220},
	{"kind": "lamp_swarm", "size": 0.45, "gait": 1.0, "most": 280},
	{"kind": "ramp_flipper", "size": 0.36, "gait": 0.2, "most": 300},
	{"kind": "ramp_flipper", "size": 0.36, "gait": 0.2, "most": 340},
]


static func row(stage: int) -> Dictionary:
	return STAGES[stage - 1] if stage >= 1 and stage <= STAGES.size() else {}
