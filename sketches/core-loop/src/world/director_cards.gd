extends RefCounted

# The credit mode's income at the first tier. Set so that it sends about as many machines a minute as the timed
# mode does: a change to the price of the usual packs moves that pace, and director_credit_test says so.
const I0 := 1.10
const K := 0.08
const ELITE_MULTIPLIER := 2.0
const RELAY_STAKE_MAX := 4
const NEAR_FIGHTER_CAP := 24
const HORDE_TOTAL_BASE := 60
const HORDE_TOTAL_MAX := 112
# Where the park's own crowd stops growing. A player who wins never meets it: it holds only for one who falls behind.
# It is also the most machines alive in a park at once: one costs about half a millisecond of every picture.
const CROWD_STOPS := 24
# How many times that number of machines count as a full crowd. At a sixth more than the number a crowd at its limit
# would no longer count as full without a last push.
const FULL_CROWD := 1.1
const HORDE_STAGE_STEP := 8
const HORDE_BEACON_STEP := 6
const ELAPSED_COEFF_RATE := 0.015
const STAGE_COEFF_STEP := 0.25
const RISK_BEACON_COEFF_STEP := 0.20
const SURGE_BANK_SHARE := 0.14
const ELITE_BANK_SHARE := 0.12
const HOLDOUT_BANK_SHARE := 0.10
const SURGE_MIN_BANK := 8.0
const ELITE_MIN_BANK := 12.0
const HOLDOUT_MIN_BANK := 10.0
const SURGE_MAX_BANK := 16.0
const ELITE_MAX_BANK := 24.0
const HOLDOUT_MAX_BANK := 16.0
const RISK_BEACON_CREDIT_BONUS := 14.0
const RUN_TIERS := {
	0: {"cap_weight": 1.0, "interval_weight": 1.0, "event_core_multiplier": 1.0, "rare_weight": 1.0},
	1: {"cap_weight": 1.25, "interval_weight": 0.8, "event_core_multiplier": 1.25, "rare_weight": 1.25,
		"elite_stats": {"plating": 30.0}},
	2: {"cap_weight": 1.3, "interval_weight": 0.77, "event_core_multiplier": 1.3, "rare_weight": 1.3,
		"elite_stats": {"plating": 30.0}},
	3: {"cap_weight": 1.35, "interval_weight": 0.74, "event_core_multiplier": 1.35, "rare_weight": 1.35,
		"elite_stats": {"plating": 30.0}},
	4: {"cap_weight": 1.4, "interval_weight": 0.71, "event_core_multiplier": 1.4, "rare_weight": 1.4,
		"elite_stats": {"plating": 30.0}},
	5: {"cap_weight": 1.45, "interval_weight": 0.68, "event_core_multiplier": 1.5, "rare_weight": 1.5,
		"elite_stats": {"plating": 30.0}},
}
const CARDS := {
	"chaser": {"cost": 1, "weight": 1.0, "stage_cap": 4},
	"lobber": {"cost": 2, "weight": 1.0, "stage_cap": 3},
	"mag_trapper": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"bola_thrower": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"hooker": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"plated_brute": {"cost": 5, "weight": 1.0, "stage_cap": 2},
	"netcaster": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"deflector": {"cost": 4, "weight": 1.0, "stage_cap": 2},
	"winch_drone": {"cost": 4, "weight": 1.0, "stage_cap": 2},
	"gyro_jammer": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"swatter": {"cost": 4, "weight": 1.0, "stage_cap": 2},
	"ramp_flipper": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"catch_trap": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"reactor_relic": {"cost": 8, "weight": 1.0, "stage_cap": 1},
	"swarm_remnant": {"cost": 8, "weight": 1.0, "stage_cap": 1},
	"mind_hand": {"cost": 8, "weight": 1.0, "stage_cap": 1},
	"burrower": {"cost": 3, "weight": 1.0, "stage_cap": 3},
	"drill_crew": {"cost": 4, "weight": 1.0, "stage_cap": 2},
	"toller": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"pourer": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"powder_car": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"tail_loader": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"lamp_swarm": {"cost": 2, "weight": 1.0, "stage_cap": 3},
	"line_cutter": {"cost": 3, "weight": 1.0, "stage_cap": 3},
	"anchor_crew": {"cost": 4, "weight": 1.0, "stage_cap": 2},
	"kite_drone": {"cost": 2, "weight": 1.0, "stage_cap": 3},
	"linker": {"cost": 4, "weight": 1.0, "stage_cap": 2},
	"foreman": {"cost": 3, "weight": 1.0, "stage_cap": 1},
	"prop_crew": {"cost": 3, "weight": 1.0, "stage_cap": 1},
	"pit_jaw": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"splitter": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"ballast_heavy": {"cost": 5, "weight": 1.0, "stage_cap": 2},
	"gap_net": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"jolt_layer": {"cost": 3, "weight": 1.0, "stage_cap": 2},
	"boom_tender": {"cost": 4, "weight": 1.0, "stage_cap": 2},
	"dispatcher": {"cost": 4, "weight": 1.0, "stage_cap": 1},
}


static func cost(kinds: Array, elite := false) -> float:
	var total := 0.0
	var counts := {}
	for kind in kinds:
		if not CARDS.has(kind):
			push_warning("director credit: no card for %s" % kind)
			return INF
		counts[kind] = int(counts.get(kind, 0)) + 1
		if counts[kind] > CARDS[kind].stage_cap:
			return INF
		total += CARDS[kind].cost
	return total * (ELITE_MULTIPLIER if elite else 1.0)


static func weight(kinds: Array) -> float:
	if kinds.is_empty() or not is_finite(cost(kinds)):
		return 0.0
	var total := 0.0
	for kind in kinds:
		total += CARDS[kind].weight
	return total / kinds.size()


static func staked(base: float, stakes: int) -> float:
	return base * (1 + clampi(stakes, 0, RELAY_STAKE_MAX))


static func difficulty_coefficient(elapsed_s: float, stage_num := 1, spike := false, risk_beacons := 0) -> float:
	var time_factor := 1.0 + maxf(0.0, elapsed_s) * ELAPSED_COEFF_RATE
	var stage_factor := 1.0 + float(maxi(1, stage_num) - 1) * STAGE_COEFF_STEP
	var spike_factor := 1.25 if spike else 1.0
	var beacon_factor := 1.0 + float(maxi(0, risk_beacons)) * RISK_BEACON_COEFF_STEP
	return time_factor * stage_factor * spike_factor * beacon_factor


static func continuous_tier(elapsed_s: float, tier_seconds := 45.0) -> int:
	return maxi(0, int(floor(maxf(0.0, elapsed_s) / maxf(1.0, tier_seconds))))


static func near_cap_for(base_cap: int, near_limit := NEAR_FIGHTER_CAP) -> int:
	return clampi(base_cap, 1, maxi(1, near_limit))


static func horde_cap_for(stage_num := 1, coeff := 1.0, risk_beacons := 0, scale_mult := 1.0) -> int:
	var extra_stage := maxi(0, stage_num - 1) * HORDE_STAGE_STEP
	var extra_coeff := int(floor(maxf(0.0, coeff - 1.0) * 10.0))
	var extra_beacons := maxi(0, risk_beacons) * HORDE_BEACON_STEP
	var raw := int(round(float(HORDE_TOTAL_BASE + extra_stage + extra_coeff + extra_beacons) * maxf(0.5, scale_mult)))
	return clampi(raw, HORDE_TOTAL_BASE, int(round(float(HORDE_TOTAL_MAX) * maxf(1.0, scale_mult))))


static func bank_earmark(income: float, has_elite := true) -> Dictionary:
	var gain := maxf(0.0, income)
	return {
		"surge": gain * SURGE_BANK_SHARE,
		"elite": gain * ELITE_BANK_SHARE if has_elite else 0.0,
		"holdout": gain * HOLDOUT_BANK_SHARE,
	}


static func bank_cap(kind: String) -> float:
	match kind:
		"surge":
			return SURGE_MAX_BANK
		"elite":
			return ELITE_MAX_BANK
		"holdout":
			return HOLDOUT_MAX_BANK
		_:
			return 0.0


static func bank_threshold(kind: String) -> float:
	match kind:
		"surge":
			return SURGE_MIN_BANK
		"elite":
			return ELITE_MIN_BANK
		"holdout":
			return HOLDOUT_MIN_BANK
		_:
			return INF


# Data-driven spawn ecology: each enemy maps to its natural arrival role so
# waves compose around choke points, curving bowling lanes, flank wings, and
# high-ground perches without per-map switches.
const ROLE_ECOLOGY := {
	"chaser": "ribbon",
	"pit_jaw": "ribbon",
	"splitter": "ribbon",
	"burrower": "ribbon",
	"line_cutter": "ribbon",
	"swarm_remnant": "wing",
	"lamp_swarm": "wing",
	"kite_drone": "wing",
	"plated_brute": "vanguard",
	"ballast_heavy": "vanguard",
	"hooker": "vanguard",
	"deflector": "vanguard",
	"anchor_crew": "vanguard",
	"drill_crew": "vanguard",
	"tail_loader": "ribbon",
	"powder_car": "ribbon",
	"toller": "overlook",
	"pourer": "ribbon",
	"swatter": "vanguard",
	"ramp_flipper": "vanguard",
	"prop_crew": "vanguard",
	"boom_tender": "vanguard",
	"lobber": "overlook",
	"bola_thrower": "overlook",
	"netcaster": "overlook",
	"mag_trapper": "overlook",
	"winch_drone": "overlook",
	"gyro_jammer": "overlook",
	"catch_trap": "overlook",
	"linker": "overlook",
	"dispatcher": "overlook",
	"foreman": "overlook",
	"jolt_layer": "overlook",
	"gap_net": "overlook",
	"reactor_relic": "overlook",
	"mind_hand": "overlook",
}

const VIGNETTE_ORDER := ["sluice_ribbon", "anchor_ambush", "pincer_arc", "gantry_echelon"]
const VIGNETTES := {
	"sluice_ribbon": {"ribbon_arc": 2.45, "ribbon_curve": 0.22, "lane_gap": 0.04, "vanguard_lead": -0.45, "overlook_back": 1.85, "wing_side": 1.25, "wing_angle": 0.72},
	"anchor_ambush": {"ribbon_arc": 2.65, "ribbon_curve": 0.18, "lane_gap": 0.06, "vanguard_lead": -0.65, "overlook_back": 2.05, "wing_side": 1.35, "wing_angle": 0.86},
	"pincer_arc": {"ribbon_arc": 2.85, "ribbon_curve": 0.26, "lane_gap": 0.08, "vanguard_lead": -0.35, "overlook_back": 1.95, "wing_side": -1.3, "wing_angle": 0.78},
	"gantry_echelon": {"ribbon_arc": 2.35, "ribbon_curve": 0.16, "lane_gap": 0.02, "vanguard_lead": -0.5, "overlook_back": 2.15, "wing_side": -1.2, "wing_angle": 0.64},
}


static func role_of(kind_name: String) -> String:
	return String(ROLE_ECOLOGY.get(kind_name, "ribbon"))


static func role_prefers_high_ground(kind_name: String) -> bool:
	var role := role_of(kind_name)
	return role == "overlook" or role == "wing"


static func pick_vignette(kinds: Array, seq: int) -> String:
	var has_vanguard := false
	var has_overlook := false
	for kind in kinds:
		var r := role_of(String(kind))
		if r == "vanguard":
			has_vanguard = true
		elif r == "overlook":
			has_overlook = true
	if has_vanguard and has_overlook and posmod(seq, 2) == 0:
		return "anchor_ambush"
	return VIGNETTE_ORDER[posmod(seq, VIGNETTE_ORDER.size())]


static func _organic_jitter(index: int, salt: int) -> float:
	var raw := posmod((index + 1) * 37 + salt * 17, 29)
	return (float(raw) / 14.0) - 1.0


static func wave_slot(role: String, index: int, count: int, heading: Vector2, side: Vector2,
		min_gap: float, spread: float, vignette: String) -> Vector2:
	var cfg: Dictionary = VIGNETTES.get(vignette, VIGNETTES["sluice_ribbon"])
	var dir := heading.normalized() if heading.length_squared() > 0.0001 else Vector2.UP
	var lat := side.normalized() if side.length_squared() > 0.0001 else Vector2(-dir.y, dir.x)
	var denom := float(maxi(1, count - 1))
	var t := float(index) / denom if count > 1 else 0.5
	match role:
		"vanguard":
			var arc := lerpf(-0.46, 0.46, t)
			var row := index % 2
			var dist := min_gap + spread * (0.25 + float(row) * 1.05)
			return (dir * cos(arc) + lat * sin(arc)) * dist
		"overlook":
			# Elevated artillery & elite owls framed inside the active midground
			# on flat benches/floor so their towering silhouettes read clearly at 1.8s-4.2s.
			var arc := lerpf(-0.68, 0.68, t)
			var row := index % 2
			var dist := min_gap + spread * (1.85 + float(row) * 1.05)
			return (dir * cos(arc) + lat * sin(arc)) * dist
		"wing":
			# Compact flanking chevron right inside the active brawl sightline so
			# drone/swarm squads read as one cohesive silhouette clump.
			var wing_sign := 1.0 if float(cfg["wing_side"]) >= 0.0 else -1.0
			var base_angle := float(cfg["wing_angle"]) * wing_sign
			var cluster_row := float(index / 3)
			var cluster_col := float(index % 3) - 1.0
			var angle := base_angle + cluster_col * 0.18 + _organic_jitter(index, 11) * 0.03
			var dist := min_gap + spread * (1.85 + cluster_row * 1.15 + _organic_jitter(index, 13) * 0.1)
			return (dir * cos(angle) + lat * sin(angle)) * dist
		_:
			# Tight 4-quadrant converging pincer ribbons keeping dense 40-50+
			# close-quarters crowd pressure across every turn.
			var ribbon_sign := 1.0 if (index % 2) == 0 else -1.0
			var arm_index := index / 2
			var arm_count := maxi(1, int(ceil(float(count) * 0.5)))
			var row_size := maxi(6, mini(10, int(ceil(float(arm_count) / 2.0))))
			var row := arm_index / row_size
			var col := arm_index % row_size
			var u := float(col) / float(maxi(1, row_size - 1)) if row_size > 1 else 0.0
			var lane_gap := float(cfg["lane_gap"])
			var arc_span := float(cfg["ribbon_arc"])
			var angle := ribbon_sign * (lane_gap + u * arc_span + float(row) * 0.08)
			var curve := float(cfg["ribbon_curve"])
			var dist := min_gap + spread * (0.15 + float(row) * 1.08 + u * curve * 1.1)
			return (dir * cos(angle) + lat * sin(angle)) * dist


static func pack_slot_offset(role: String, index: int, total: int, heading: Vector2, side: Vector2,
		spread: float, vignette: String) -> Vector2:
	var cfg: Dictionary = VIGNETTES.get(vignette, VIGNETTES["sluice_ribbon"])
	var dir := heading.normalized() if heading.length_squared() > 0.0001 else Vector2.RIGHT
	var lat := side.normalized() if side.length_squared() > 0.0001 else Vector2(-dir.y, dir.x)
	var centered := float(index) - float(total - 1) * 0.5
	var norm := centered / maxf(1.0, float(total - 1) * 0.5) if total > 1 else 0.0
	match role:
		"vanguard":
			# Adjacent vanguards need the full pack gap or the director drops every second one.
			return dir * (spread * float(cfg["vanguard_lead"])) + lat * (spread * centered)
		"overlook":
			return dir * (spread * float(cfg["overlook_back"])) + lat * (spread * 1.1 * centered)
		"wing":
			var wing_sign := 1.0 if float(cfg["wing_side"]) >= 0.0 else -1.0
			return dir * (spread * 0.65) + lat * (spread * (absf(float(cfg["wing_side"])) * wing_sign + 0.55 * centered))
		_:
			var curve_depth := absf(norm) * absf(norm) * float(cfg["ribbon_curve"]) * spread
			return dir * curve_depth + lat * (spread * centered)
