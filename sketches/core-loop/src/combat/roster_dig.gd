extends RefCounted

const Threat := preload("res://src/combat/threat_grammar.gd")

const DIG_KINDS := ["burrower", "drill_crew", "lamp_swarm", "prop_crew", "pit_jaw", "tail_loader", "powder_car"]
const DRAIN_BUDGET_USEC := 8000

const FITTINGS := {
	"burrower": {"style": "Gouges", "hinge": Vector3(0.58, 0.36, 0.66), "open": -0.54, "sweep": 0.86},
	"drill_crew": {"style": "BorerEars", "hinge": Vector3(0.38, 1.35, 0.34), "heel": Vector2(0.57, 0.0), "sweep": -0.83},
	"lamp_swarm": {"style": "Shutters", "hinge": Vector3(0.4, 1.32, 0.12), "flutter": 0.21, "sweep": 0.71, "bank": 0.24},
	"prop_crew": {"style": "Jacks", "hinge": Vector3(0.53, 0.56, 0.58), "open": -0.71, "sweep": 0.82, "heel": Vector2(0.57, 0.12)},
	"pit_jaw": {"style": "Fangs", "hinge": Vector3(0.6, 0.23, 0.59), "open": -0.61, "sweep": 0.98, "heel": Vector2(0.66, 0.05)},
}

const ROWS := {
	"burrower": {"faction": "fleet", "role": "punisher", "mechanic": "burrow_lane", "telegraph": Threat.Type.INSTANT, "holds": false,
		"breaks": ["speed", "smash"], "tag": "", "tests": "speed", "script": "res://src/combat/burrower.gd", "world": 2,
		"secondary": "wall_skim", "secondary_counter": "slam_airborne_pin",
		"line": "Hunts a slow ball on the floor and bursts up under it; carve the wall or take the air, or slam its marker from above."},
	"drill_crew": {"stays": true, "faction": "fleet", "role": "punisher", "mechanic": "bore_breach", "telegraph": Threat.Type.INSTANT, "holds": false,
		"breaks": ["smash"], "tag": "", "tests": "heft", "script": "res://src/combat/drill_crew.gd", "world": 2,
		"secondary": "core_jet", "secondary_counter": "bait_rubble_shortcut",
		"line": "Bores a breach where you will be and the floor caves in; smash the rig mid-bore to stop it."},
	"lamp_swarm": {"faction": "fleet", "role": "controller", "mechanic": "lure_bloom", "telegraph": Threat.Type.WAVE, "holds": false,
		"breaks": ["boost"], "tag": "", "tests": "steer", "script": "res://src/combat/lamp_swarm.gd", "world": 2,
		"secondary": "flash_beam", "secondary_counter": "boost_apex_warden_posture",
		"line": "Blooms a ring of lure lamps that bends your steering toward the light; boost straight through the wave."},
	"prop_crew": {"stays": true, "faction": "fleet", "role": "controller", "mechanic": "roof_drop", "telegraph": Threat.Type.INSTANT, "holds": false,
		"work": {"act": "argue", "sound": "prop_crew_strain", "alert": 30.0},
		"breaks": ["ram"], "tag": "", "tests": "contact", "script": "res://src/combat/prop_crew.gd", "world": 2,
		"secondary": "jack_hammer", "secondary_counter": "wall_ram_2x_collapse",
		"line": "Shores a cracked roof over its pack; ram the prop from the wall side and the roof comes down on them, and on you if you are on the floor."},
	"tail_loader": {"faction": "fleet", "role": "punisher", "mechanic": "belt_throw", "telegraph": Threat.Type.INSTANT, "holds": false,
		"breaks": ["ram"], "tag": "", "tests": "steer", "script": "res://src/combat/tail_loader.gd", "world": 2,
		"job": "Was a belt loader that cleared the rock after a blast.",
		"line": "Turns its back on you, runs rock up its tail and throws it off behind. Get round to its open nose and ram the belt to a stop, or let it bury its own crew."},
	"powder_car": {"faction": "fleet", "role": "punisher", "mechanic": "keg_back", "telegraph": Threat.Type.INSTANT, "holds": false,
		"breaks": ["ram"], "tag": "", "tests": "charge", "script": "res://src/combat/powder_car.gd", "world": 2,
		"job": "Was a blaster's cart that brought powder to the rock face.",
		"line": "Rolls a keg of powder into your way and sets it off with the handle at its back. Ram the keg before the handle goes down and it goes off among its own crew. Break the cart and every keg on it blows."},
	"five_stamp": {"stays": true, "faction": "fleet", "role": "punisher", "mechanic": "five_stamps", "telegraph": Threat.Type.LANE, "holds": false,
		"breaks": ["speed", "smash"], "tag": "", "tests": "steer", "script": "res://src/combat/five_stamp.gd", "world": 2, "event_only": true,
		"job": "Crushed ore for the lower galleries, day and night.",
		"line": "Four stamps fall one after the other, each down a lane of its own, and the fifth hangs and comes late. While it stamps, its big wheel runs open at the back. Ram it there and the whole mill jams."},
	"pit_jaw": {"stays": true, "faction": "fleet", "role": "controller", "mechanic": "floor_jaw", "telegraph": Threat.Type.INSTANT, "holds": false,
		"breaks": ["speed", "smash"], "tag": "", "hold": "", "tests": "steer", "script": "res://src/combat/pit_jaw.gd", "world": 2,
		"secondary": "spring_spit", "secondary_counter": "slam_clenched_cannon",
		# The ground round the Pit's headframe is its Warden's fight.
		"clear_of_landmark": {"park_pit": 90.0}, "stand_in": "burrower",
		"line": "Digs its way under you and spits a slow ball into the air. Roll on and it bites nothing and sticks: hook it out and swing it."},
}

static var _drain_index := 0
static var _shared_capsule: CapsuleShape3D = null


static func reset_drain() -> void:
	_drain_index = 0


static func shared_capsule_shape() -> CapsuleShape3D:
	if _shared_capsule == null:
		_shared_capsule = CapsuleShape3D.new()
		_shared_capsule.radius = 0.8
		_shared_capsule.height = 2.2
	return _shared_capsule


static func drain_complete() -> bool:
	return _drain_index >= DIG_KINDS.size()


static func tile_drain_step(budget_usec := DRAIN_BUDGET_USEC) -> Dictionary:
	var start := Time.get_ticks_usec()
	var warmed: Array[String] = []
	var cap := maxi(500, budget_usec)
	if _shared_capsule == null:
		shared_capsule_shape()
	while _drain_index < DIG_KINDS.size():
		var kind: String = DIG_KINDS[_drain_index]
		_drain_index += 1
		var path := String(ROWS[kind]["script"])
		if ResourceLoader.exists(path):
			var script_res = load(path)
			if script_res != null and script_res.has_method("warm_model"):
				script_res.warm_model()
		warmed.append(kind)
		if Time.get_ticks_usec() - start >= cap:
			break
	return {"warmed": warmed, "done": drain_complete(), "elapsed_ms": (Time.get_ticks_usec() - start) / 1000.0}
