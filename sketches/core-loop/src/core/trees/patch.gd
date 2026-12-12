extends RefCounted

const Sable := preload("res://src/core/trees/sable.gd")

const VAULT := {"id": "p_splice_vault", "name": "Splice Vault", "effect": "Kick off walls to restore a discharge", "key": "movement",
	"icon": "ab_patch_move", "tags": ["air", "burst"], "knob": {"mass_launch": true},
	"proc": [{"on": "vault_kicked", "do": "grant_special", "scale": 1.0, "gap": 2.0}]}
const CLAMP := {"id": "p_lead_clamp", "name": "Lead Clamp", "effect": "Wires catch machines twice as far away", "key": "line",
	"icon": "ab_patch_line", "tags": ["traps", "ranged"], "knob": {"mass_launch": true, "splice_width": 2.0}}
const GROUND := {"id": "p_ground_bus", "name": "Ground Bus", "effect": "Both ends electrify water they touch", "key": "line",
	"icon": "ab_patch_line", "tags": ["traps", "burst"], "knob": {"splice_ground": true}}

const LATE := [
	{"id": "p_hook_tap", "name": "Hook Tap", "effect": "First catch cuts two seconds off the wait", "key": "line",
		"icon": "ab_patch_line", "tags": ["air", "sustain"], "knob": {"splice_refund": 2.0}, "swap": {"ultimate": "ball_lightning"}},
	{"id": "p_drop_arc", "name": "Drop Arc", "effect": "Slam to fire a second shockwave", "key": "smash",
		"icon": "ab_patch_smash", "tags": ["air", "burst"], "proc": [{"on": "slammed", "do": "discharge", "scale": 0.5, "gap": 1.0}], "swap": {"ultimate": "outpost"}},
	{"id": "p_twin_bank", "name": "Twin Bank", "effect": "Carry a second line launch", "key": "line",
		"icon": "ab_patch_line", "tags": ["air", "mobility"], "charges": {"line": 1}, "swap": {"ultimate": "outpost"}},
	{"id": "p_chalk_step", "name": "Chalk Step", "effect": "Wall kicks restore jumps and mark nearby walls", "key": "movement",
		"icon": "ab_patch_move", "tags": ["air", "mobility"], "knob": {"vault_air": true, "vault_tags": true}, "swap": {"ultimate": "ball_lightning"}},
	{"id": "p_split_lead", "name": "Split Lead", "effect": "Twin arcs jump between machines", "key": "weapon",
		"icon": "ab_patch_weapon", "tags": ["ranged"], "swap": {"ultimate": "ball_lightning"},
		"pattern": {"arc_caster": {"add": {"count": 1, "chain_jumps": 1}, "min": {"spread_deg": 8.0}, "mul": {"damage": 0.55}}}},
	{"id": "p_bench_feed", "name": "Bench Feed", "effect": "Catch a machine. Launch two seconds sooner.", "key": "line",
		"icon": "ab_patch_line", "tags": ["traps", "sustain"], "knob": {"splice_refund": 2.0}, "swap": {"ultimate": "outpost"}},
	{"id": "p_winch_tap", "name": "Winch Tap", "effect": "Winch onto walls and bank extra speed", "key": "movement",
		"icon": "ab_patch_move", "tags": ["mounted", "mobility"], "knob": {"winch_mount": true, "winch_bank": 1.6}, "swap": {"ultimate": "ball_lightning"}},
	{"id": "p_bus_flash", "name": "Bus Flash", "effect": "Discharge arcs leap beyond the first crowd", "key": "special",
		"icon": "ab_patch_special", "tags": ["traps", "burst"], "knob": {"discharge_chain": true}, "swap": {"ultimate": "outpost"}},

	{"id": "p_anchor_hum", "name": "Anchor Hum", "effect": "Hooks pulse a discharge every second", "key": "movement",
		"icon": "ab_patch_move", "tags": ["burst", "sustain"], "knob": {"ult_volley": 1, "anchor_pulse": 1.0}},
	{"id": "p_line_ram", "name": "Line Ram", "effect": "Winching doubles the punch of your roll", "key": "movement",
		"icon": "ab_patch_move", "tags": ["close"], "knob": {"ult_encore": true, "winch_punch": 2.0}},
	{"id": "p_fuse_crater", "name": "Fuse Crater", "effect": "Slams refill your next discharge", "key": "smash",
		"icon": "ab_patch_smash", "tags": ["air", "burst"], "knob": {"ult_radius": 2.0}, "proc": [{"on": "slammed", "do": "grant_special", "scale": 1.0, "gap": 2.0}]},
	{"id": "p_kick_cell", "name": "Kick Cell", "effect": "Bounces spark through the crowd", "key": "special",
		"icon": "ab_patch_special", "tags": ["close", "burst"], "knob": {"ult_beats": 2}, "proc": [{"on": "enemy_rebounded", "do": "discharge", "scale": 0.5, "gap": 1.0}]},
	{"id": "p_daisy_chain", "name": "Daisy Chain", "effect": "Wires hold for two full seconds", "key": "line",
		"icon": "ab_patch_line", "tags": ["traps"], "knob": {"ult_volley": 1, "splice_pulses": 4}},
	{"id": "p_echo_splice", "name": "Echo Splice", "effect": "Discharges strike again a beat later", "key": "special",
		"icon": "ab_patch_special", "tags": ["burst"], "knob": {"ult_encore": true, "special_echo": 0.25}},
	{"id": "p_live_vault", "name": "Live Vault", "effect": "Kick off walls into a live discharge", "key": "movement",
		"icon": "ab_patch_move", "tags": ["air", "mobility"], "knob": {"ult_encore": true, "vault_gain": 2.0}, "proc": [{"on": "vault_kicked", "do": "discharge", "scale": 0.5, "gap": 1.0}]},
	{"id": "p_hard_vault", "name": "Hard Vault", "effect": "Vault off heavy machines with extra speed", "key": "movement",
		"icon": "ab_patch_move", "tags": ["air", "close"], "knob": {"ult_radius": 2.0, "vault_enemies": true, "vault_gain": 2.0}},
	{"id": "p_trunk_arc", "name": "Trunk Arc", "effect": "Arc pairs jump across wider gaps", "key": "weapon",
		"icon": "ab_patch_weapon", "tags": ["ranged"], "pattern": {"arc_caster": {"add": {"chain_range": 7.0}}}, "knob": {"ult_volley": 1}},
	{"id": "p_loft_turret", "name": "Loft Turret", "effect": "Airborne turret bolts jump two extra times", "key": "weapon",
		"icon": "ab_patch_weapon", "tags": ["air", "ranged"], "pattern": {"pylon_turret": {"add": {"chain_jumps": 2}}}, "knob": {"ult_beats": 2, "air_turret": true}},
	{"id": "p_auto_splice", "name": "Auto Splice", "effect": "First catch cuts three seconds off the wait", "key": "line",
		"icon": "ab_patch_line", "tags": ["traps", "sustain"], "knob": {"ult_beats": 2, "splice_refund": 3.0}},
	{"id": "p_fan_splice", "name": "Fan Splice", "effect": "Spray three arcs from the rolling ball", "key": "weapon",
		"icon": "ab_patch_weapon", "tags": ["ranged"], "knob": {"ult_volley": 1},
		"pattern": {"arc_caster": {"add": {"count": 2}, "min": {"spread_deg": 14.0}, "mul": {"damage": 0.5}}}},
	{"id": "p_relay_bank", "name": "Relay Bank", "effect": "Bank double speed and fling on release", "key": "movement",
		"icon": "ab_patch_line", "tags": ["mounted", "mobility"], "knob": {"ult_encore": true, "winch_bank": 2.0, "grapple_fling": 8.0}},
	{"id": "p_leave_post", "name": "Leave Post", "effect": "Leave a turret when you launch away", "key": "weapon",
		"icon": "ab_patch_weapon", "tags": ["mounted", "ranged"], "knob": {"ult_beats": 2, "sentry": 5.0}},
	{"id": "p_dead_bus", "name": "Dead Bus", "effect": "Eight pulses run down each wire", "key": "line",
		"icon": "ab_patch_line", "tags": ["traps", "sustain"], "knob": {"ult_radius": 2.0, "splice_pulses": 4}},
	{"id": "p_breach_tap", "name": "Breach Tap", "effect": "Planting hurls every machine in reach", "key": "movement",
		"icon": "ab_patch_line", "tags": ["mounted", "close"], "knob": {"ult_encore": true, "plant_all": true, "plant_repel": 2.0}},
]

const NODES := [
	VAULT, CLAMP,
	{"id": "p_coil_snatch", "name": "Coil Snatch", "effect": "Fling off the hook and launch sooner", "key": "movement",
		"icon": "ab_patch_move", "tags": ["air", "mobility"], "knob": {"grapple_fling": 8.0}, "cooldown": {"line": 0.8}},
	{"id": "p_hot_tap", "name": "Hot Tap", "effect": "Store two discharges and charge faster airborne", "key": "special",
		"icon": "ab_patch_special", "tags": ["air", "burst"], "knob": {"air_charge": 1.5}, "charges": {"special": 1}},
	{"id": "p_bridge_nest", "name": "Bridge Nest", "effect": "Wires pulse twice more before burning out", "key": "line",
		"icon": "ab_patch_line", "tags": ["traps", "sustain"], "knob": {"splice_pulses": 2}},
	GROUND,
] + LATE

const NODES_WORLD_ONE := [
	{"id": "p_static_flutter", "name": "Static Flutter", "effect": "Tap for three sparks. Hold for six.", "key": "weapon",
		"icon": "ab_patch_weapon", "tags": ["air", "burst"], "knob": {"mass_launch": true}, "pattern": Sable.STATIC_FLUTTER.pattern},
	{"id": "p_rail_lance", "name": "Rail Lance", "effect": "Hold for one piercing bolt.", "key": "weapon",
		"icon": "ab_patch_weapon", "tags": ["mounted", "ranged"], "knob": {"mass_launch": true}, "pattern": Sable.RAIL_LANCE.pattern},
	VAULT,
	{"id": "p_chalk_step", "name": "Chalk Step", "effect": "Kick off walls to restore your jump", "key": "movement",
		"icon": "ab_patch_move", "tags": ["air", "mobility"], "knob": {"vault_air": true}},
	CLAMP, GROUND,
] + LATE
