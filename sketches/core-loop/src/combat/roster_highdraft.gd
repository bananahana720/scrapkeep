extends RefCounted

const Threat := preload("res://src/combat/threat_grammar.gd")

const HIGHDRAFT_KINDS := ["line_cutter", "kite_drone", "ballast_heavy", "gap_net", "toller", "big_drum"]

const FITTINGS := {
	"line_cutter": {"style": "Shears", "hinge": Vector3(0.43, 1.31, 0.17), "open": -0.39, "sweep": 0.95},
	"anchor_crew": {"style": "Flukes", "hinge": Vector3(0.52, 1.73, 0.26), "open": -0.5, "sweep": 0.82},
	"kite_drone": {"style": "FlightFeathers", "hinge": Vector3(0.68, 1.47, 0.04), "flutter": 0.39, "sweep": -0.89, "size": 1.17, "bank": 0.41},
	"ballast_heavy": {"style": "BullHorns", "hinge": Vector3(0.71, 0.07, 1.12), "size": 1.22, "sweep": -0.79},
	"gap_net": {"style": "Spurs", "hinge": Vector3(0.54, 0.27, 0.85), "open": -0.84, "sweep": 1.03},
}

const ROWS := {
	"line_cutter": {"faction": "fleet", "role": "punisher", "mechanic": "line_cut", "telegraph": Threat.Type.PROJECTILE, "holds": false,
		"breaks": ["glide"], "tag": "", "tests": "air", "script": "res://src/combat/line_cutter.gd", "world": 3,
		"secondary": "boomerang", "secondary_counter": "rebite_and_bat_ringout",
		"grown": "Every other throw lands on where you will touch down instead of your line.",
		"line": "Throws a spinning cutter that severs your line over a gap. Hook a fresh line within half a second and the swing keeps a kick."},
	"anchor_crew": {"stays": true, "faction": "fleet", "role": "controller", "mechanic": "deck_winch", "telegraph": Threat.Type.LANE, "holds": false,
		"breaks": ["speed"], "tag": "", "tests": "heft", "script": "res://src/combat/anchor_crew.gd", "world": 3,
		"line": "Take an anchor crew's cable at speed and winch and crew come along, over the rim too."},
	"kite_drone": {"faction": "fleet", "role": "punisher", "mechanic": "thermal_dive", "telegraph": Threat.Type.INSTANT, "holds": false,
		"work": {"act": "soar", "sound": "field_mooring_reel_active", "alert": 38.0},
		"breaks": ["glide"], "tag": "", "tests": "air", "script": "res://src/combat/kite_drone.gd", "world": 3,
		"secondary": "slipstream", "secondary_counter": "ride_wake_20m_chasm",
		"grown": "Circles over the gaps instead, and the kill drops you toward the next island.",
		"line": "Circles high in a thermal and dives on the spot it marks; ride the same thermal up and ram it in the air to kill it outright."},
	"ballast_heavy": {"stays": true, "faction": "fleet", "role": "punisher", "mechanic": "ring_out", "telegraph": Threat.Type.INSTANT, "holds": false,
		"breaks": ["speed"], "tag": "", "tests": "contact", "script": "res://src/combat/ballast_heavy.gd", "world": 3,
		"chassis": "heavy", "move_class": "ground", "threat_feature": "Ballast slab hoisted overhead in the brace",
		"secondary": "counter_tug", "secondary_counter": "roll_stake_catapult_heavy",
		"grown": "Stakes a cable behind it that reels it back from one ring-out; roll over the stake from the island side to cut it.",
		"line": "A slab crew posted on the island rim that no damage wears down; ram it off the edge, hardest while it braces to slam."},
	"gap_net": {"stays": true, "faction": "fleet", "role": "controller", "mechanic": "gap_sling", "telegraph": Threat.Type.LANE, "holds": false,
		"breaks": ["speed", "smash"], "tag": "", "tests": "air", "script": "res://src/combat/gap_net.gd", "world": 3, "lead_size": 1.6, "crew_size": 1.1,
		"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Live net crackling across the gap between two posts",
		"secondary": "shock_net", "secondary_counter": "blazing_rip_3s_electric_aura",
		"grown": "Strings a second net behind the first on a long gap.",
		"line": "A slow crossing catches the net and lifts you. Cross fast enough and you tear straight through."},
	"toller": {"faction": "fleet", "role": "controller", "mechanic": "bell_tip", "telegraph": Threat.Type.WAVE, "holds": false,
		"breaks": ["ram"], "tag": "", "tests": "air", "script": "res://src/combat/toller.gd", "world": 3,
		"job": "Rang the changes of shift from the park tower.",
		"line": "Rings itself up until it stands on its head. When the stay cracks, count one second and jump the ring. Or ram the stay, and let the ring lay its own crew flat."},
	"big_drum": {"faction": "fleet", "role": "controller", "mechanic": "skin_throw", "telegraph": Threat.Type.LANE, "holds": false,
		"breaks": ["jump"], "tag": "", "tests": "contact", "script": "res://src/combat/big_drum.gd", "world": 3,
		"job": "Led the processions along the high road.",
		"line": "Its skin throws back whatever comes at it, and a beat on its back clears the road before it. Jump the moment it throws you and you take the throw along. Every hit on the skin booms through its own crew."},
}


const GROWN_STAGE := 6
const GROWN_RUN_TIER := 1
const GROWN_EFFECTIVE_TIER := 2


static func grown(enemy: Node) -> bool:
	if enemy == null:
		return false
	if bool(enemy.get_meta("elite_pack", false)) or enemy.has_meta("elite_affix") or int(enemy.get_meta("affix_world", 0)) >= 1:
		return true
	if enemy.get("world_root") == null:
		return false
	var world = enemy.world_root.get_node_or_null("World")
	if world == null or world.get("director") == null:
		return false
	var director = world.director
	if int(director.run_tier()) >= GROWN_RUN_TIER:
		return true
	if int(director.current_stage()) >= GROWN_STAGE:
		return true
	return int(director.effective_tier()) >= GROWN_EFFECTIVE_TIER
