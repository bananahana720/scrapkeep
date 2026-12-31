extends RefCounted

const EventKinds := preload("res://src/core/event_kinds.gd")
const PackRat := preload("res://src/combat/pack_rat.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")

const LATE_S := 0.12

# `general` names the attacks that keep the general warning of their mark: a charge is an engine that winds up.
const ROWS := {
	"chaser": {"color_role": "hazard", "shape": "bar", "sound": "none", "attacks": {"E01": ["wind_s"]},
		"idle": {"style": "bob", "amplitude": 0.06, "beats": 3.0}, "death": {"style": "scatter", "parts": 4, "seconds": 0.5,
			"shell": {"kit": "Rat", "split": 0.12, "size": 1.0, "paint": PackRat.PAINT[PackRat.BLUE]}}},
	"lobber": {"color_role": "hazard", "shape": "cross", "sound": "lob_draw", "ends_with_windup": true, "attacks": {"E02": ["TELEGRAPH"]},
		"idle": {"style": "breathe", "amplitude": 0.03, "beats": 2.5}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Mortar", "split": 0.12, "size": 1.14, "paint": Color("ab5641")}}},
	"miniboss": {"color_role": "hazard", "shape": "burst", "sound": "warn_hammer", "general": ["E04"], "ends_with_windup": true, "attacks": {"E03": ["slam_crouch", "SLAM_LEAP"], "E04": ["charge_brace"]},
		"idle": {"style": "breathe", "amplitude": 0.025, "beats": 2.5}, "death": {"style": "scatter", "parts": 8, "seconds": 0.7,
			"shell": {"kit": "Plated", "split": 0.11, "size": 1.58, "paint": Color("a9422d")}}},
	"vault": {"color_role": "neutral", "shape": "none", "sound": "none", "attacks": {"none": []},
		"idle": {"style": "tick", "amplitude": 0.02, "beats": 2.0}, "death": {"style": "collapse", "parts": 8, "seconds": 0.7,
			"shell": {"kit": "Safe", "split": 0.13, "size": 1.18, "paint": Color("52749a")}}},
	"warden": {"color_role": "hazard", "shape": "ring", "sound": "none", "attacks": {"W01": ["PULSE_TELEGRAPH"], "W02": ["PULSE_TELEGRAPH"], "W04": ["PULSE_TELEGRAPH"]},
		"idle": {"style": "breathe", "amplitude": 0.02, "beats": 2.0}, "death": {"style": "spin_down", "parts": 8, "seconds": 0.7}},
	"mag_trapper": {"color_role": "hazard", "shape": "ring", "sound": "warn_disc", "ends_with_windup": true, "attacks": {"E05": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.05, "beats": 2.5}, "death": {"style": "scatter", "parts": 5, "seconds": 0.5,
			"shell": {"kit": "Winch", "split": 0.1, "size": 0.93, "paint": Color("4a718e")}}},
	"hooker": {"color_role": "hazard", "shape": "bar", "sound": "warn_tether", "attacks": {"E06": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.05, "beats": 2.5}, "death": {"style": "scatter", "parts": 5, "seconds": 0.5,
			"shell": {"kit": "Winch", "split": 0.11, "size": 1.0, "paint": Color("4a718e")}}},
	"netcaster": {"color_role": "hazard", "shape": "star", "sound": "none", "attacks": {"E07": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.05, "beats": 2.0}, "death": {"style": "scatter", "parts": 4, "seconds": 0.5,
			"shell": {"kit": "Winch", "split": 0.095, "size": 0.96, "paint": Color("4a718e")}}},
	"bola_thrower": {"color_role": "hazard", "shape": "cross", "sound": "none", "attacks": {"E08": ["warn_seconds"]},
		"idle": {"style": "bob", "amplitude": 0.06, "beats": 4.0}, "death": {"style": "scatter", "parts": 4, "seconds": 0.45,
			"shell": {"kit": "Rotor", "split": 0.125, "size": 0.93, "paint": Color("4a718e")}}},
	"plated_brute": {"color_role": "hazard", "shape": "burst", "sound": "warn_slab", "ends_with_windup": true, "attacks": {"E09": ["warn_seconds"]},
		"idle": {"style": "breathe", "amplitude": 0.03, "beats": 3.0}, "death": {"style": "collapse", "parts": 7, "seconds": 0.65,
			"shell": {"kit": "Plated", "split": 0.135, "size": 1.32, "paint": Color("a9422d")}}},
	"deflector": {"color_role": "hazard", "shape": "bar", "sound": "none", "attacks": {"E10": ["warn_seconds"]},
		"idle": {"style": "breathe", "amplitude": 0.04, "beats": 3.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Shield", "split": 0.11, "size": 1.14, "paint": Color("4879aa")}}},
	"winch_drone": {"color_role": "hazard", "shape": "bar", "sound": "warn_hook", "ends_with_windup": true, "attacks": {"E11": ["warn_seconds"]},
		"idle": {"style": "hover", "amplitude": 0.07, "beats": 2.0}, "death": {"style": "spin_down", "parts": 3, "seconds": 0.45,
			"shell": {"kit": "SkyWinch", "split": 0.12, "size": 0.94, "paint": Color("53989b")}}},
	"gyro_jammer": {"color_role": "hazard", "shape": "ring", "sound": "none", "attacks": {"E12": ["warn_seconds"]},
		"idle": {"style": "hover", "amplitude": 0.06, "beats": 2.0}, "death": {"style": "spin_down", "parts": 4, "seconds": 0.5,
			"shell": {"kit": "Rotor", "split": 0.105, "size": 0.94, "paint": Color("53989b")}}},
	"swatter": {"color_role": "hazard", "shape": "chevron", "sound": "none", "attacks": {"E13": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.05, "beats": 3.0}, "death": {"style": "scatter", "parts": 5, "seconds": 0.55,
			"shell": {"kit": "Plated", "split": 0.095, "size": 1.06, "paint": Color("a9422d")}}},
	"ramp_flipper": {"color_role": "hazard", "shape": "ring", "sound": "warn_flap", "attacks": {"E14": ["warn_seconds"]},
		"idle": {"style": "bob", "amplitude": 0.05, "beats": 2.5}, "death": {"style": "scatter", "parts": 5, "seconds": 0.5,
			"shell": {"kit": "Shield", "split": 0.14, "size": 1.1, "paint": Color("52749a")}}},
	"linker": {"color_role": "neutral", "shape": "none", "sound": "none", "attacks": {"none": []},
		"idle": {"style": "sway", "amplitude": 0.04, "beats": 3.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Beacon", "split": 0.105, "size": 0.96, "paint": Color("4a718e")}}},
	"foreman": {"color_role": "neutral", "shape": "none", "sound": "none", "attacks": {"none": []},
		"idle": {"style": "tick", "amplitude": 0.03, "beats": 2.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Mortar", "split": 0.115, "size": 1.04, "paint": Color("b77731")}}},
	"catch_trap": {"color_role": "hazard", "shape": "ring", "sound": "none", "attacks": {"E15": ["warn_seconds"]},
		"idle": {"style": "tick", "amplitude": 0.05, "beats": 2.0}, "death": {"style": "scatter", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Jaws", "split": 0.13, "size": 0.95, "paint": Color("a9422d")}}},
	"reactor_relic": {"color_role": "hazard", "shape": "burst", "sound": "warn_vent", "ends_with_windup": true, "attacks": {"E16": ["warn_seconds"]},
		"idle": {"style": "breathe", "amplitude": 0.025, "beats": 1.5}, "death": {"style": "collapse", "parts": 7, "seconds": 0.7,
			"shell": {"kit": "Reactor", "split": 0.13, "size": 1.36, "paint": Color("318987")}}},
	"swarm_remnant": {"color_role": "hazard", "shape": "arrow", "sound": "warn_rack", "ends_with_windup": true, "attacks": {"E17": ["LOCK_WARN"]},
		"idle": {"style": "hover", "amplitude": 0.08, "beats": 1.5}, "death": {"style": "pop", "parts": 3, "seconds": 0.4,
			"shell": {"kit": "Drone", "split": 0.145, "size": 0.78, "paint": Color("318987")}}, "pose": {"style": "dip", "degrees": 14.0}},
	"mind_hand": {"color_role": "hazard", "shape": "bar", "sound": "warn_lens", "ends_with_windup": true, "attacks": {"E18": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.035, "beats": 2.0}, "death": {"style": "spin_down", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Beacon", "split": 0.11, "size": 1.18, "paint": Color("318987")}}},
	"burrower": {"color_role": "hazard", "shape": "ring", "sound": "warn_burrow", "attacks": {"E19": ["warn_seconds"]},
		"idle": {"style": "breathe", "amplitude": 0.055, "beats": 2.5}, "death": {"style": "collapse", "parts": 5, "seconds": 0.55,
			"shell": {"kit": "Bore", "split": 0.095, "size": 1.07, "paint": Color("c76c31")}}},
	"drill_crew": {"color_role": "hazard", "shape": "square", "sound": "warn_bore", "attacks": {"E20": ["warn_seconds"]},
		"idle": {"style": "tick", "amplitude": 0.045, "beats": 2.5}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Bore", "split": 0.11, "size": 1.24, "paint": Color("df922f")}}},
	"powder_car": {"color_role": "hazard", "shape": "ring", "sound": "warn_keg", "attacks": {"E44": ["warn_seconds"]},
		"idle": {"style": "tick", "amplitude": 0.03, "beats": 2.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Bore", "split": 0.1, "size": 1.1, "paint": Color("8a5a24")}}},
	"tail_loader": {"color_role": "hazard", "shape": "chevron", "sound": "warn_belt", "attacks": {"E41": ["warn_seconds"]},
		"idle": {"style": "tick", "amplitude": 0.03, "beats": 2.5}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Bore", "split": 0.1, "size": 1.1, "paint": Color("5f6f78")}}},
	"toller": {"color_role": "hazard", "shape": "wave", "sound": "warn_stay", "attacks": {"E42": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.03, "beats": 2.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.7,
			"shell": {"kit": "Bore", "split": 0.1, "size": 1.2, "paint": Color("7d6a45")}}},
	"big_drum": {"color_role": "hazard", "shape": "bar", "sound": "warn_drum", "attacks": {"E46": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.03, "beats": 2.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.7,
			"shell": {"kit": "Bore", "split": 0.1, "size": 1.2, "paint": Color("3f5674")}}},
	"pourer": {"color_role": "hazard", "shape": "bar", "sound": "warn_pour", "attacks": {"E43": ["warn_seconds"]},
		"idle": {"style": "tick", "amplitude": 0.03, "beats": 2.5}, "death": {"style": "collapse", "parts": 6, "seconds": 0.7,
			"shell": {"kit": "Bore", "split": 0.1, "size": 1.2, "paint": Color("4a4f52")}}},
	"lamp_swarm": {"color_role": "hazard", "shape": "wave", "sound": "warn_lure", "attacks": {"E21": ["warn_seconds"]},
		"idle": {"style": "hover", "amplitude": 0.065, "beats": 2.0}, "death": {"style": "pop", "parts": 4, "seconds": 0.45,
			"shell": {"kit": "Lantern", "split": 0.13, "size": 0.82, "paint": Color("df922f")}}},
	"line_cutter": {"color_role": "hazard", "shape": "cross", "sound": "warn_cut", "attacks": {"E22": ["warn_seconds"]},
		"idle": {"style": "bob", "amplitude": 0.06, "beats": 3.0}, "death": {"style": "scatter", "parts": 4, "seconds": 0.45,
			"shell": {"kit": "Rotor", "split": 0.12, "size": 1.0, "paint": Color("53989b")}}},
	"anchor_crew": {"color_role": "hazard", "shape": "arrow", "sound": "warn_winch", "attacks": {"E23": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.05, "beats": 3.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Winch", "split": 0.115, "size": 1.06, "paint": Color("53989b")}}},
	"kite_drone": {"color_role": "hazard", "shape": "diamond", "sound": "warn_dive", "attacks": {"E24": ["warn_seconds"]},
		"idle": {"style": "hover", "amplitude": 0.075, "beats": 2.5}, "death": {"style": "spin_down", "parts": 3, "seconds": 0.45,
			"shell": {"kit": "Drone", "split": 0.125, "size": 1.06, "paint": Color("53989b")}}},
	"dispatcher": {"color_role": "hazard", "shape": "cross", "sound": "warn_tube", "ends_with_windup": true, "attacks": {"E26": ["warn_seconds"]},
		"idle": {"style": "tick", "amplitude": 0.035, "beats": 2.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Mortar", "split": 0.1, "size": 1.02, "paint": Color("b77731")}}},
	"prop_crew": {"color_role": "hazard", "shape": "burst", "sound": "none", "attacks": {"E31": ["ROOF_WARN"]},
		"idle": {"style": "sway", "amplitude": 0.045, "beats": 3.0}, "death": {"style": "collapse", "parts": 6, "seconds": 0.6,
			"shell": {"kit": "Roof", "split": 0.11, "size": 1.04, "paint": Color("c76c31")}}},
	"pit_jaw": {"color_role": "hazard", "shape": "ring", "sound": "warn_jaw", "ends_with_windup": true, "attacks": {"E30": ["warn_seconds"]},
		"idle": {"style": "tick", "amplitude": 0.05, "beats": 2.0}, "death": {"style": "pop", "parts": 4, "seconds": 0.4,
			"shell": {"kit": "Jaws", "split": 0.145, "size": 1.08, "paint": Color("df922f")}}},
	"splitter": {"color_role": "hazard", "shape": "ring", "sound": "none", "attacks": {},
		"idle": {"style": "breathe", "amplitude": 0.05, "beats": 2.0}, "death": {"style": "pop", "parts": 3, "seconds": 0.4,
			"shell": {"kit": "Pods", "split": 0.14, "size": 0.91, "paint": Color("a9422d")}}},
	"splitter_pod": {"color_role": "hazard", "shape": "ring", "sound": "none", "attacks": {"E25": ["warn_seconds"]},
		"idle": {"style": "bob", "amplitude": 0.05, "beats": 1.5}, "death": {"style": "pop", "parts": 1, "seconds": 0.3,
			"shell": {"kit": "Pods", "split": 0.07, "size": 0.59, "paint": Color("a9422d")}}},
	"jolt_layer": {"color_role": "hazard", "shape": "ring", "sound": "jolt_layer_tell", "attacks": {"E27": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.04, "beats": 3.0}, "death": {"style": "scatter", "parts": 5, "seconds": 0.5,
			"shell": {"kit": "Reactor", "split": 0.115, "size": 0.99, "paint": Color("4879aa")}}},
	"boom_tender": {"color_role": "hazard", "shape": "bar", "sound": "warn_reel", "attacks": {"E40": ["warn_seconds"]},
		"idle": {"style": "bob", "amplitude": 0.04, "beats": 3.0}, "death": {"style": "scatter", "parts": 7, "seconds": 0.6,
			"shell": {"kit": "Beacon", "split": 0.11, "size": 1.03, "paint": Color("53989b")}}},
	"ballast_heavy": {"color_role": "hazard", "shape": "burst", "sound": "warn_ballast", "ends_with_windup": true, "attacks": {"E32": ["warn_seconds"]},
		"idle": {"style": "breathe", "amplitude": 0.035, "beats": 3.0}, "death": {"style": "collapse", "parts": 8, "seconds": 0.7,
			"shell": {"kit": "Plated", "split": 0.12, "size": 1.42, "paint": Color("53989b")}}},
	"gap_net": {"color_role": "hazard", "shape": "star", "sound": "warn_net", "ends_with_windup": true, "attacks": {"E33": ["warn_seconds"]},
		"idle": {"style": "sway", "amplitude": 0.05, "beats": 3.0}, "death": {"style": "scatter", "parts": 5, "seconds": 0.5,
			"shell": {"kit": "Winch", "split": 0.11, "size": 1.03, "paint": Color("53989b")}}},
	"rogue_crane": {"color_role": "hazard", "shape": "wave", "sound": "warn_winch", "heard_from_body": true, "attacks": {"E34": ["wind_lane"], "E35": ["wind_ring"]},
		"idle": {"style": "tick", "amplitude": 0.02, "beats": 4.0}, "death": {"style": "spin_down", "parts": 8, "seconds": 0.7,
			"shell": {"kit": "Winch", "split": 0.13, "size": 1.61, "paint": Color("b77731")}}},
	"rogue_skip": {"color_role": "hazard", "shape": "arrow", "sound": "none", "attacks": {"E36": ["wind_lane"], "E37": ["wind_ring"]},
		"idle": {"style": "tick", "amplitude": 0.02, "beats": 4.0}, "death": {"style": "collapse", "parts": 8, "seconds": 0.7,
			"shell": {"kit": "Bore", "split": 0.13, "size": 1.61, "paint": Color("c76c31")}}},
	"rogue_tender": {"color_role": "hazard", "shape": "bar", "sound": "none", "attacks": {"E38": ["wind_lane"], "E39": ["wind_ring"]},
		"idle": {"style": "tick", "amplitude": 0.02, "beats": 4.0}, "death": {"style": "spin_down", "parts": 8, "seconds": 0.7,
			"shell": {"kit": "Reactor", "split": 0.13, "size": 1.61, "paint": Color("53989b")}}},
}


static func row(kind: String, enemy: Object, attack: String) -> Dictionary:
	var spec: Dictionary = ROWS.get(kind, {})
	if spec.is_empty() or not spec.attacks.has(attack):
		return {}
	var actor: Object = enemy.get("swarm") if kind == "swarm_remnant" else enemy
	if actor == null and attack != EventKinds.NONE:
		return {}
	var lead := 0.0
	for field in spec.attacks[attack]:
		var value = actor.get(field)
		if not (value is float or value is int):
			return {}
		lead += float(value)
	var shape: String = EventKinds.attack_glyph(attack) if spec.attacks.size() > 1 else spec.shape
	return {"attack": attack, "phase": "none" if attack == EventKinds.NONE else "windup",
		"color_role": spec.color_role, "shape": shape, "lead_seconds": lead, "sound": EventKinds.NONE if attack in spec.get("general", []) else spec.sound,
		"heard_from_body": spec.get("heard_from_body", false), "ends_with_windup": spec.get("ends_with_windup", false)}


# How long a sound of this length waits, so that its last hit is the blow. One a little too short starts at once: the ear
# takes its end for the blow.
static func waits_s(cue: Dictionary, remaining: float, sound_s: float) -> float:
	var early := remaining - sound_s
	return early if cue.get("ends_with_windup", false) and early > LATE_S else 0.0


static func remaining_seconds(cue: Dictionary, progress: float) -> float:
	return TelegraphRecord.remaining_seconds(float(cue.get("lead_seconds", 0.0)), progress)


static func has_state_facts(kind: String) -> bool:
	return kind == "warden" or kind == "swarm_remnant"


static func state_facts(enemy: Object) -> Array[Dictionary]:
	var facts: Array[Dictionary] = []
	if enemy == null or not is_instance_valid(enemy):
		return facts
	if enemy.has_method("attack_facts"):
		var live_facts: Dictionary = enemy.attack_facts()
		if not live_facts.is_empty() and String(live_facts.get("phase", "")) == TelegraphRecord.PHASE_STARTUP:
			return facts
	var kind: String = enemy.get("kind")
	if kind == "warden":
		if enemy.get("_charging"):
			var family: String = enemy.get("family")
			var attack := "W01" if family == "reactor" else ("W02" if family == "swarm" else "W04")
			facts.append({"row": attack, "phase": TelegraphRecord.PHASE_STARTUP, "progress": TelegraphRecord.phase_progress(float(enemy.charge_fraction()), 1.0), "at": enemy.global_position})
	elif kind == "swarm_remnant":
		var swarm = enemy.get("swarm")
		if swarm != null and swarm.state == swarm.State.LOCKED and swarm.lane() == enemy.telegraph():
			facts.append({"row": "E17", "phase": TelegraphRecord.PHASE_STARTUP, "progress": TelegraphRecord.phase_progress(float(swarm.t), float(swarm.LOCK_WARN)), "at": enemy.global_position})
	return facts
