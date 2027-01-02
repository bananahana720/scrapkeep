extends RefCounted

const PHASE_STARTUP := "windup"
const PHASE_ACTIVE := "strike"
const PHASE_RECOVERY := "recover"
const PHASE_CANCELLED := "cancelled"
const PHASES := [PHASE_STARTUP, PHASE_ACTIVE, PHASE_RECOVERY, PHASE_CANCELLED]
enum WindowPhase { STARTUP, ACTIVE, RECOVERY }

const CLIP_FPS := 30.0
const CLIP_ATTACK_CAP := 0.6
const CLIP_IDLE_LENGTH := 3.7333
const CLIP_MOVE_LENGTH := 0.4667
const CLIP_HIT_LENGTH := 0.3
const CLIP_DEATH_LENGTH := 0.5
const CLIP_KIND_ALIASES := {"reactor": "reactor_relic"}
const CLIP_SPECIAL_WINDOWS := {
	"foreman": {"startup": 0.9, "active": 0.0, "recovery": 0.0},
	"linker": {"startup": 0.8, "active": 0.0, "recovery": 0.0},
	"splitter": {"startup": 0.4, "active": 0.0, "recovery": 0.0},
	"vault": {"startup": 0.6, "active": 0.0, "recovery": 0.0},
}
# Clips whose length is not the attack's own. A longer attack clip is follow-through: the body still swings out when
# the mark is gone and nothing hurts any more.
const CLIP_TIMING_OVERRIDES := {
	"lobber": {"windup": 1.3, "attack": 0.45},
	"plated_brute": {"attack": 0.35},
	"ballast_heavy": {"attack": 0.35},
	"prop_crew": {"attack": 0.3},
	"dispatcher": {"attack": CLIP_ATTACK_CAP},
	"splitter_pod": {"attack": 0.35},
	"warden": {"attack": CLIP_ATTACK_CAP},
	"winch_drone": {"attack": CLIP_ATTACK_CAP},
	"hooker": {"attack": CLIP_ATTACK_CAP},
	"boom_tender": {"attack": CLIP_ATTACK_CAP},
	"pit_jaw": {"attack": CLIP_ATTACK_CAP},
	"anchor_crew": {"attack": CLIP_ATTACK_CAP},
}

const RECOVERY := 0.75
const REACTION_FLOOR := 0.4
const OVERLAP_FLOOR := 0.95
const BANDS := {
	"area_burst": [0.25, 0.5],
	"projectile": [0.75, 0.75],
	"ray": [1.0, 2.5],
}
const MARKERS := ["circle", "line", "text"]

const HOLD_REASON := "A hold, not a burst: the catch takes the ball, so the warning buys the escape read (BIBLE.md:491, an achievable response)."

const ROWS := {
	"E01": {"kind": "chaser", "pre_shoot": 0.6, "slow_ball": 0.9, "cooldown": 0.8, "radius": 1.4, "length": 11.0, "marker": "line", "band": "ray",
		"recovery_before": 0.9, "reason": "A lunge, not a beam: the lane is the whole danger and one roll leaves it, so fodder stays snappy at 0.6 s. A ball at 12 m/s or slower gets 0.9 s, to get going first."},
	"E02": {"kind": "lobber", "pre_shoot": 1.9, "cooldown": 2.3, "radius": 3.6, "length": 0.0, "marker": "circle", "band": "projectile",
		"recovery_before": 0.0, "reason": "A mortar shell: the floor ring stands for the whole 1.9 s arc, after a 1.3 s charge on the body."},
	"E05": {"kind": "mag_trapper", "pre_shoot": 1.1, "cooldown": 2.75, "radius": 4.5, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "The disc flies for 1.1 s and gathers a pile for 1.9 s. Only the reversal hurts, after a warning of its own of 0.9 s."},
	"E06": {"kind": "hooker", "pre_shoot": 1.0, "cooldown": 3.25, "radius": 1.2, "length": 24.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": ""},
	"E07": {"kind": "netcaster", "pre_shoot": 1.2, "cooldown": 2.75, "radius": 5.5, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": HOLD_REASON},
	"E08": {"kind": "bola_thrower", "pre_shoot": 0.6, "cooldown": 2.45, "radius": 3.2, "length": 0.0, "marker": "circle", "band": "projectile",
		"recovery_before": 0.0, "reason": "A thrown hold: after the 0.6 s whirl the bola still flies 1.3 s to its committed ring, so the ring stands 1.9 s before a wrap."},
	"E09": {"kind": "plated_brute", "pre_shoot": 1.1, "cooldown": 2.05, "radius": 6.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A 6 m slam that no knock interrupts: the longer read stands in for the interrupt."},
	"E10": {"kind": "deflector", "pre_shoot": 0.9, "cooldown": 1.75, "radius": 2.5, "length": 6.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": "A brace, not a ray: a 6 m face lane that turns the ball rather than burning it; 0.9 s is the dish swing."},
	"E11": {"kind": "winch_drone", "pre_shoot": 1.0, "cooldown": 2.75, "radius": 1.1, "length": 20.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": ""},
	"E12": {"kind": "gyro_jammer", "pre_shoot": 1.0, "cooldown": 3.05, "radius": 7.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": HOLD_REASON},
	"E13": {"kind": "swatter", "pre_shoot": 0.8, "cooldown": 1.65, "radius": 7.5, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": HOLD_REASON},
	"E14": {"kind": "ramp_flipper", "pre_shoot": 1.0, "cooldown": 2.25, "radius": 3.6, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": HOLD_REASON},
	"E15": {"kind": "catch_trap", "pre_shoot": 1.0, "cooldown": 3.25, "radius": 2.6, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": HOLD_REASON},
	"E16": {"kind": "reactor_relic", "pre_shoot": 2.4, "cooldown": 1.25, "radius": 5.5, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "An ancient eruption that no knock interrupts and that leaves a 5 s crater: the charge is the whole answer window."},
	"E17": {"kind": "swarm_remnant", "pre_shoot": 1.2, "cooldown": 2.0, "radius": 2.5, "length": 0.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": ""},
	"E18": {"kind": "mind_hand", "pre_shoot": 1.4, "cooldown": 2.25, "radius": 1.3, "length": 18.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": ""},
	"E19": {"kind": "burrower", "pre_shoot": 1.0, "cooldown": 2.25, "radius": 2.6, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A burst from under the floor: the ring swells 1.0 s first, and a ball that reaches a bank, a wall or the air is already out of it."},
	"E20": {"kind": "drill_crew", "pre_shoot": 1.2, "cooldown": 2.25, "radius": 3.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A breach that no knock interrupts: the lowering bit is the only answer window."},
	"E21": {"kind": "lamp_swarm", "pre_shoot": 0.9, "cooldown": 2.75, "radius": 9.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A wave, not a burst: the front leaves after 0.9 s and runs outward, so a ball farther out has longer still."},
	"E22": {"kind": "line_cutter", "pre_shoot": 0.9, "cooldown": 2.25, "radius": 2.6, "length": 0.0, "marker": "circle", "band": "projectile",
		"recovery_before": 0.0, "reason": "A thrown cutter: after the 0.9 s cock it still flies 1.1 s to its committed ring, so the ring stands 2.0 s before a cut."},
	"E23": {"kind": "anchor_crew", "pre_shoot": 1.0, "cooldown": 2.75, "radius": 1.2, "length": 18.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": ""},
	"E24": {"kind": "kite_drone", "pre_shoot": 0.9, "cooldown": 2.25, "radius": 2.4, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A dive that no knock interrupts: the mark lamp paints the spot 0.9 s before the 0.7 s dive."},
	"E25": {"kind": "splitter_pod", "pre_shoot": 1.0, "cooldown": 1.85, "radius": 4.5, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A fuse, not a burst: the full second is the time to roll out of the ring; the spent husk sits out its recovery and crumbles, so the cooldown never runs."},
	"E26": {"kind": "dispatcher", "pre_shoot": 1.2, "cooldown": 6.0, "radius": 4.0, "length": 0.0, "marker": "circle", "band": "projectile",
		"recovery_before": 0.0, "reason": "A tube drop: the ring stands through the 0.45 s suck-up and the pod's 0.75 s flight, the lobber's grammar on a shorter arc. Cooldown is escalation step 0; unanswered drops climb to 2.5 s (step 1) and 1.0 s (step 2)."},
	"E27": {"kind": "jolt_layer", "pre_shoot": 1.0, "cooldown": 3.25, "radius": 6.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A field, not a burst: the mat's first jolt lands a full pulse after it goes live, each pulse read over its own 0.5 s lead (FIELDS-AND-CASTS section 2.3)."},
	"E30": {"kind": "pit_jaw", "pre_shoot": 1.0, "cooldown": 3.25, "radius": 2.4, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "It digs to the mark and snaps once: a full second to roll on, jump, or stand still on purpose and be spat up."},
	"E31": {"kind": "prop_crew", "pre_shoot": 1.0, "cooldown": 0.0, "radius": 3.3, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "The player starts it: ramming the prop drops the roof, which warns 1.0 s before it lands. It never repeats, so it has no cooldown."},
	"E32": {"kind": "ballast_heavy", "pre_shoot": 1.1, "cooldown": 2.45, "radius": 5.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "The brace is the answer window: 1.1 s with the slab up, light enough that a cruise ram throws it off the rim."},
	"E33": {"kind": "gap_net", "pre_shoot": 1.0, "cooldown": 1.25, "radius": 0.6, "length": 14.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": "A net that charges for 1.0 s and holds 3.5 s, then hangs slack for 2.0 s: cross in the slack or faster than it holds."},
	"E40": {"kind": "boom_tender", "pre_shoot": 1.1, "cooldown": 3.25, "radius": 1.5, "length": 8.4, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": "The lamps light out along the boom for 1.1 s, then it comes down along the lane and sticks: roll on, or roll back through it and pop the floats."},
	"E41": {"kind": "tail_loader", "pre_shoot": 1.25, "cooldown": 0.4, "recovery": 1.8, "radius": 11.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "The rock runs up the tail for 0.9 s and flies for 0.35 s: long enough to leave the fan sideways, or to get round to the nose and stop the belt."},
	"E42": {"kind": "toller", "pre_shoot": 1.0, "cooldown": 0.0, "recovery": 2.6, "radius": 20.0, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "A low wave: the bell is at the bottom 1.0 s after its stay cracks, and the front then runs out at 17 m/s. A jump clears it."},
	"E43": {"kind": "pourer", "pre_shoot": 1.2, "cooldown": 1.7, "recovery": 1.7, "radius": 1.5, "length": 11.0, "marker": "line", "band": "ray",
		"recovery_before": 0.0, "reason": "The lip glows as the pot tips: 1.2 s to leave a strip three metres wide. It lies for 4 s and cools from its edges."},
	"E44": {"kind": "powder_car", "pre_shoot": 1.7, "cooldown": 0.1, "recovery": 1.4, "radius": 4.6, "length": 0.0, "marker": "circle", "band": "area_burst",
		"recovery_before": 0.0, "reason": "The keg rolls for 0.8 s and lies for 0.7 s: long enough to leave the ring, or to take a run at the keg."},
}

const ACTIVE_SECONDS := {
	"E01": 0.34,
	"E02": 0.45,
	"E05": 3.0,
	"E06": 0.4,
	"E07": 2.6,
	"E08": 2.6,
	"E09": 0.15,
	"E10": 2.6,
	"E11": 0.4,
	"E12": 3.0,
	"E13": 0.4,
	"E14": 0.4,
	"E15": 2.0,
	"E16": 5.0,
	"E17": 1.1,
	"E18": 5.0,
	"E19": 1.2,
	"E20": 0.2,
	"E21": 3.0,
	"E22": 1.3,
	"E23": 0.4,
	"E24": 1.0,
	"E25": 0.05,
	"E26": 0.05,
	"E27": 3.7,
	"E30": 0.5,
	"E31": 0.0,
	"E32": 0.2,
	"E33": 3.5,
	"E40": 0.35,
	"E41": 0.15,
	"E42": 1.38,
	"E43": 0.8,
	"E44": 0.12,
}

const SPECIAL_WINDOWS := {
	"E03": {"kind": "miniboss", "startup": 1.4, "active": 0.0, "recovery": 2.4, "cooldown": 0.0},
	"E04": {"kind": "miniboss", "startup": 1.0, "active": 0.9, "recovery": 2.4, "cooldown": 0.0},
	"E34": {"kind": "rogue_crane", "startup": 1.7143, "active": 0.8571, "recovery": 2.5714, "cooldown": 0.0},
	"E35": {"kind": "rogue_crane", "startup": 2.1429, "active": 0.4286, "recovery": 2.5714, "cooldown": 0.0},
	"E36": {"kind": "rogue_skip", "startup": 1.6552, "active": 1.6552, "recovery": 2.4828, "cooldown": 0.0},
	"E37": {"kind": "rogue_skip", "startup": 2.0690, "active": 0.4138, "recovery": 2.4828, "cooldown": 0.0},
	"E38": {"kind": "rogue_tender", "startup": 1.2, "active": 0.4, "recovery": 2.4, "cooldown": 0.0},
	"E39": {"kind": "rogue_tender", "startup": 2.0, "active": 0.4, "recovery": 2.4, "cooldown": 0.0},
	"W01": {"kind": "warden", "startup": 2.0, "active": 0.0, "recovery": 0.0, "cooldown": 6.0},
	"W02": {"kind": "warden", "startup": 2.0, "active": 0.0, "recovery": 0.0, "cooldown": 6.0},
	"W03": {"kind": "warden", "startup": 1.2, "active": 1.1, "recovery": 0.0, "cooldown": 2.0},
	"W04": {"kind": "warden", "startup": 2.0, "active": 0.0, "recovery": 0.0, "cooldown": 6.0},
	"W06": {"kind": "warden", "startup": 0.0, "active": 8.0, "recovery": 0.0, "cooldown": 8.0},
	"W07": {"kind": "warden", "startup": 0.0, "active": 0.0, "recovery": 0.0, "cooldown": 0.0},
	"W08": {"kind": "warden", "startup": 1.0, "active": 0.0, "recovery": 0.0, "cooldown": 2.5},
	"W09": {"kind": "warden", "startup": 2.2, "active": 0.0, "recovery": 0.0, "cooldown": 2.5},
	"W10": {"kind": "warden", "startup": 2.2, "active": 1.4, "recovery": 5.0, "cooldown": 18.0},
	"W11": {"kind": "warden", "startup": 1.2, "active": 5.9, "recovery": 2.6, "cooldown": 18.0},
	"W12": {"kind": "warden", "startup": 1.0, "active": 0.2, "recovery": 0.6, "cooldown": 18.0},
	"W13": {"kind": "warden", "startup": 1.6, "active": 0.0, "recovery": 3.0, "cooldown": 18.0},
}

const PLAYER_STARTED := {
	"E31": "Prop crew roof drop: a ram on the prop starts it once; the crew has no attack of its own (design-v3/WORLD-ROSTERS.md).",
}

const WARDEN_EXCEPTIONS := {
	"W01": "Reactor Warden pulse: the posture chassis' own cycle (telegraph_timing_reactor_test).",
	"W02": "Hive Warden pulse: the posture chassis' own cycle (telegraph_timing_swarm_test).",
	"W03": "Hive guard dive: the guard rack belongs to the Hive Warden's fight (telegraph_timing_swarm_test).",
	"W04": "Mind Warden pulse: the posture chassis' own cycle (telegraph_timing_mind_test).",
	"W06": "Mind Warden adaptation: a neutral field, no hit (telegraph_timing_mind_test).",
	"W07": "Caught-pulse crater: the reactor pulse's own aftermath (telegraph_timing_reactor_test).",
	"W08": "Whipping rope: the Islands' Warden's own rhythm, measured by island_moorings_test.",
	"W09": "Ballast stone: the Islands' Warden's own rhythm, measured by island_moorings_test.",
	"W10": "Fan of fire: the Glazed Warden's own phrase, measured by glaze_warden_test.",
	"W11": "Rolling wheel: the Glazed Warden's own phrase, measured by glaze_warden_test.",
	"W12": "Tail: the Glazed Warden's own phrase, measured by glaze_warden_test.",
	"W13": "Landing: the Glazed Warden's own phrase, measured by glaze_warden_test.",
	"reactor:slag_lane": "Reactor slag lane: burns for its fill, reported by telegraph_timing_reactor_test.",
	"swarm:hoist_drop": "Hive hoist drop: one per stagger, reported by telegraph_timing_swarm_test.",
	"swarm:pool_swell": "Sinkhole pool swell: one per chunk lost, reported by telegraph_timing_swarm_test.",
	"mind:tilt": "Mind Warden tilt: the driver's own row, reported by telegraph_timing_mind_test.",
	"mind:knock_down": "Mind Warden knock-down: the driver's own row, reported by telegraph_timing_mind_test.",
}


static func id_of(kind: String) -> String:
	for id in ROWS:
		if String(ROWS[id]["kind"]) == kind:
			return id
	return ""


static func row_of(kind: String) -> Dictionary:
	return ROWS.get(id_of(kind), {})


# A row names its own only where the machine rests longer, to ready its tool again.
static func recovery(kind: String) -> float:
	return float(row_of(kind).get("recovery", RECOVERY))


static func cooldown(kind: String) -> float:
	return float(row_of(kind).get("cooldown", 0.0))


# Matches Threat.Type.PROJECTILE (2) and Threat.Type.LANE (3) without preloading threat_grammar.gd (avoids L11a cycle via enemy_motion -> windup_rows).
static func band_of(threat_type: int) -> String:
	match threat_type:
		2:
			return "projectile"
		3:
			return "ray"
	return "area_burst"


static func marker_of(descriptor: Dictionary) -> String:
	return "line" if String(descriptor.get("form", "")) == "lane" else "circle"


static func size_of(descriptor: Dictionary) -> float:
	if String(descriptor.get("form", "")) == "lane":
		return float(descriptor.get("half_width", 0.0))
	return float(descriptor.get("r_out", 0.0))


static func in_band(id: String) -> bool:
	var row: Dictionary = ROWS.get(id, {})
	var band: Array = BANDS.get(String(row.get("band", "")), [])
	if band.is_empty():
		return false
	var pre := float(row.get("pre_shoot", 0.0))
	return pre >= float(band[0]) - 0.0001 and pre <= float(band[1]) + 0.0001


static func resolve_id(id_or_kind: String) -> String:
	if ROWS.has(id_or_kind) or SPECIAL_WINDOWS.has(id_or_kind):
		return id_or_kind
	var pack_id := id_of(id_or_kind)
	if pack_id != "":
		return pack_id
	for id in SPECIAL_WINDOWS:
		if String(SPECIAL_WINDOWS[id]["kind"]) == id_or_kind:
			return id
	return ""


static func active_seconds(id_or_kind: String) -> float:
	var id := resolve_id(id_or_kind)
	if ACTIVE_SECONDS.has(id):
		return float(ACTIVE_SECONDS[id])
	if SPECIAL_WINDOWS.has(id):
		return float(SPECIAL_WINDOWS[id].get("active", 0.0))
	return 0.0


static func window_of(id_or_kind: String, startup_override := -1.0, active_override := -1.0, recovery_override := -1.0) -> Dictionary:
	var id := resolve_id(id_or_kind)
	var kind := ""
	var startup := 0.0
	var active := 0.0
	var rec := RECOVERY
	var cd := 0.0
	if ROWS.has(id):
		var row: Dictionary = ROWS[id]
		kind = String(row.get("kind", ""))
		startup = float(row.get("pre_shoot", 0.0))
		active = float(ACTIVE_SECONDS.get(id, 0.0))
		rec = recovery(kind)
		cd = float(row.get("cooldown", 0.0))
	elif SPECIAL_WINDOWS.has(id):
		var row: Dictionary = SPECIAL_WINDOWS[id]
		kind = String(row.get("kind", ""))
		startup = float(row.get("startup", 0.0))
		active = float(row.get("active", 0.0))
		rec = float(row.get("recovery", 0.0))
		cd = float(row.get("cooldown", 0.0))
	if startup_override >= 0.0:
		startup = startup_override
	if active_override >= 0.0:
		active = active_override
	if recovery_override >= 0.0:
		rec = recovery_override
	startup = maxf(0.0, startup)
	active = maxf(0.0, active)
	rec = maxf(0.0, rec)
	return {
		"id": id,
		"kind": kind,
		"startup": startup,
		"active": active,
		"recovery": rec,
		"total": startup + active + rec,
		"cooldown": maxf(0.0, cd),
	}


static func phase_progress(elapsed: float, duration: float) -> float:
	if duration <= 0.0:
		return 1.0 if elapsed > 0.0 else 0.0
	return clampf(elapsed / duration, 0.0, 1.0)


static func remaining_seconds(duration: float, progress: float) -> float:
	return maxf(0.0, duration * (1.0 - clampf(progress, 0.0, 1.0)))


static func sample_window(elapsed: float, startup: float, active: float, rec: float) -> Dictionary:
	var t := maxf(0.0, elapsed)
	var s := maxf(0.0, startup)
	var a := maxf(0.0, active)
	var r := maxf(0.0, rec)
	var total := s + a + r
	var total_progress := phase_progress(t, total)
	if s > 0.0 and t < s:
		return {
			"phase": PHASE_STARTUP,
			"window_phase": WindowPhase.STARTUP,
			"progress": phase_progress(t, s),
			"total_progress": total_progress,
			"elapsed": t,
			"remaining": maxf(0.0, s - t),
		}
	var after_startup := t - s
	if a > 0.0 and after_startup < a:
		return {
			"phase": PHASE_ACTIVE,
			"window_phase": WindowPhase.ACTIVE,
			"progress": phase_progress(after_startup, a),
			"total_progress": total_progress,
			"elapsed": after_startup,
			"remaining": maxf(0.0, a - after_startup),
		}
	var after_active := after_startup - a
	return {
		"phase": PHASE_RECOVERY,
		"window_phase": WindowPhase.RECOVERY,
		"progress": 1.0 if r <= 0.0 else phase_progress(after_active, r),
		"total_progress": total_progress,
		"elapsed": maxf(0.0, after_active),
		"remaining": maxf(0.0, r - after_active),
	}


static func snap_frames(seconds: float, fps := CLIP_FPS) -> int:
	return maxi(0, roundi(maxf(0.0, seconds) * maxf(fps, 1.0)))


static func snap_seconds(seconds: float, fps := CLIP_FPS) -> float:
	var rate := maxf(fps, 1.0)
	return float(snap_frames(seconds, rate)) / rate


static func clip_window(kind_name: String) -> Dictionary:
	var canonical := String(CLIP_KIND_ALIASES.get(kind_name, kind_name))
	var windup := 0.0
	var active := 0.0
	var rec := RECOVERY
	if CLIP_SPECIAL_WINDOWS.has(canonical):
		var spec: Dictionary = CLIP_SPECIAL_WINDOWS[canonical]
		windup = float(spec.get("startup", 0.0))
		active = float(spec.get("active", 0.0))
		rec = float(spec.get("recovery", 0.0))
	else:
		var win := window_of(canonical)
		windup = float(win.get("startup", 0.0))
		active = float(win.get("active", 0.0))
		rec = float(win.get("recovery", RECOVERY))
	var over: Dictionary = CLIP_TIMING_OVERRIDES.get(canonical, {})
	if over.has("windup"):
		windup = float(over["windup"])
	var attack := float(over["attack"]) if over.has("attack") else (CLIP_ATTACK_CAP if active <= 0.0 else minf(active, CLIP_ATTACK_CAP))
	return {
		"kind": canonical,
		"windup": maxf(0.0, windup),
		"attack": maxf(0.0, attack),
		"recovery": maxf(0.0, rec),
		"snapped_windup": snap_seconds(windup, CLIP_FPS),
		"snapped_attack": snap_seconds(attack, CLIP_FPS),
		"idle": CLIP_IDLE_LENGTH,
		"move": CLIP_MOVE_LENGTH,
		"hit": CLIP_HIT_LENGTH,
		"death": CLIP_DEATH_LENGTH,
	}


static func within_one_frame(clip_seconds: float, gameplay_seconds: float, tick_hz := 60.0) -> bool:
	var frame_window := maxf(1.0 / CLIP_FPS, 1.0 / maxf(tick_hz, 1.0))
	return absf(clip_seconds - gameplay_seconds) <= frame_window + 0.0001
