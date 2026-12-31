extends RefCounted

const Threat := preload("res://src/combat/threat_grammar.gd")
const Paint := preload("res://src/core/palette.gd")

const FITTINGS := {
	"dispatcher": {"style": "Semaphores", "hinge": Vector3(0.78, 1.65, -1.45), "open": -0.98, "sweep": 1.1, "light": Paint.SODIUM},
	"foreman": {"style": "HornBells", "hinge": Vector3(0.87, 2.25, -0.58), "size": 1.42, "sweep": -0.85, "light": Paint.SODIUM},
	"splitter": {"heel": Vector2(0.8, 0.0), "boot": 1.38},
	"splitter_pod": {"style": "FuseEars", "hinge": Vector3(0.4, 0.29, 0.42), "size": 0.84, "heel": Vector2(0.42, 0.07), "boot": 0.87, "light": Paint.SODIUM},
	"mag_trapper": {"style": "Poles", "hinge": Vector3(0.42, 1.37, 0.18), "sweep": 0.67, "light": Paint.SODIUM},
	"hooker": {"style": "Barbs", "hinge": Vector3(0.46, 1.4, 0.21), "open": -0.35, "sweep": 0.73},
	"deflector": {"style": "Bucklers", "hinge": Vector3(0.5, 1.16, 0.3), "open": -0.66, "sweep": 0.78},
	"winch_drone": {"style": "HoistFins", "hinge": Vector3(0.59, 0.92, 0.32), "flutter": 0.28, "bank": 0.32},
	"linker": {"style": "Receiver", "hinge": Vector3(0.48, 1.26, 0.12), "open": -0.66, "sweep": 0.74},
	"jolt_layer": {"style": "Fork", "hinge": Vector3(0.43, 1.08, 0.33), "sweep": 0.48},
	"ramp_flipper": {"style": "Paddles", "size": 0.91, "hinge": Vector3(0.47, 1.22, 0.21), "open": -1.24, "sweep": 1.26, "light": Paint.SODIUM},
	"boom_tender": {"style": "Floats", "hinge": Vector3(0.68, 0.47, 0.32), "open": -0.96, "sweep": 0.94},
}

const ROWS := {
	"dispatcher": {"stays": true, "faction": "fleet", "role": "punisher", "mechanic": "tube_drop", "telegraph": Threat.Type.PROJECTILE, "holds": false,
		"breaks": [], "tag": "", "tests": "air", "script": "res://src/combat/dispatcher.gd", "world": 1, "from_stage": 2, "lead_size": 1.0, "crew_size": 1.0,
		"job": "Was the pig launcher that fed the pipes.",
		"line": "Perches 8 m up and fires a chaser down its tube at you every 8 s; go up and break it or the field fills."},
	"foreman": {"stays": true, "faction": "fleet", "role": "kill_first", "mechanic": "shift_wipe", "telegraph": -1, "holds": false,
		"breaks": [], "tag": "", "tests": "plating", "script": "res://src/combat/foreman.gd", "world": 1, "from_stage": 2,
		"name": "Shift Boss", "job": "Was the shift horn that called the patch crews.",
		"line": "Never attacks: it horns every 5 s and its crew's cracked plating closes up; kill it first and the crew clocks out."},
	"pourer": {"faction": "fleet", "role": "controller", "mechanic": "slag_spill", "telegraph": Threat.Type.LANE, "holds": false,
		"breaks": ["ram"], "tag": "", "tests": "steer", "script": "res://src/combat/pourer.gd", "world": 4,
		"job": "Carried slag from the furnace to the tip.",
		"line": "Tips its pot and closes the ground before it with slag that burns for four seconds. Jump it, or cross at its edge when it has cooled. Ram it from behind while it tips, and it boils itself."},
	"bellows": {"faction": "fleet", "role": "controller", "mechanic": "lung_burst", "telegraph": Threat.Type.LANE, "holds": false,
		"breaks": ["smash"], "tag": "", "tests": "air", "script": "res://src/combat/bellows.gd", "world": 4,
		"job": "Was a smith's bellows that kept a furnace bright.",
		"line": "Fills its upper lung stroke by stroke. When the top board stands high, it falls and drives a fan of fire out of the nose. Come down on the full board and all of that fire goes over its own crew."},
	"splitter": {"faction": "fleet", "role": "punisher", "mechanic": "split_pop", "telegraph": -1, "holds": false,
		"breaks": ["smash"], "tag": "", "tests": "air", "script": "res://src/combat/splitter.gd", "world": 0, "priority": "kill_first",
		"job": "Was a jam breaker that set charges on log jams.",
		"line": "Chases you and keeps budding fuse pods that run at you and blow up; kill it to stop them, by a smash from above or a shot from 15 m, or a ram pops it into three more."},
	"splitter_pod": {"faction": "fleet", "role": "punisher", "mechanic": "fuse_pod", "telegraph": Threat.Type.INSTANT, "holds": false,
		"breaks": ["smash"], "tag": "", "tests": "speed", "script": "res://src/combat/splitter_pod.gd", "world": 0, "priority": "spawned",
		"line": "A torn-off Splitter pod: runs at you, lights a one-second fuse ring and blows up; roll out of the ring."},
}
