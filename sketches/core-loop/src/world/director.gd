extends RefCounted

enum { CHASER, LOBBER }

const Roster := preload("res://src/combat/roster.gd")
const Footing := preload("res://src/combat/footing.gd")
const Nemesis := preload("res://src/combat/nemesis.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Cards := preload("res://src/world/director_cards.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const IslandEdge := preload("res://src/combat/island_edge.gd")
const BallastHeavy := preload("res://src/combat/ballast_heavy.gd")
const DIG_WORLD := 2
const StageDefs := preload("res://src/core/stage_defs.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SideEnds := preload("res://src/world/side_ends.gd")
const BeaconCrowdRows := preload("res://src/world/beacon_crowd_rows.gd")
const HordeShape := preload("res://src/world/horde_shape.gd")
const CrowdRhythm := preload("res://src/world/crowd_rhythm.gd")
const FirstGroupRows := preload("res://src/world/first_group_rows.gd")

const KIND_NAMES := ["chaser", "lobber", "mag_trapper", "bola_thrower", "hooker", "plated_brute", "netcaster",
	"deflector", "winch_drone", "gyro_jammer", "swatter", "ramp_flipper", "catch_trap", "reactor_relic",
	"swarm_remnant", "mind_hand", "burrower", "drill_crew", "lamp_swarm", "line_cutter", "anchor_crew",
	"kite_drone", "linker", "foreman", "prop_crew", "pit_jaw", "splitter", "ballast_heavy", "gap_net",
	"dispatcher", "jolt_layer", "boom_tender", "tail_loader", "toller", "pourer", "powder_car"]
const COUNTERS := ["mag_trapper", "bola_thrower", "hooker", "plated_brute", "netcaster", "deflector", "winch_drone",
	"gyro_jammer", "swatter", "ramp_flipper", "catch_trap"]
const FAMILY_ANCIENT := ["reactor_relic", "swarm_remnant", "mind_hand"]
const PACKS := {
	"grounded": {"controller": "mag_trapper", "punisher": "bola_thrower", "tests": "heft"},
	"strung": {"controller": "hooker", "punisher": "plated_brute", "tests": "speed"},
	"netted": {"controller": "netcaster", "punisher": "bola_thrower", "tests": "air"},
	"rebound": {"controller": "deflector", "punisher": "chaser", "tests": "contact"},
	"reeled": {"controller": "winch_drone", "punisher": "plated_brute", "tests": "weapon"},
	"wobble": {"controller": "gyro_jammer", "punisher": "swatter", "tests": "steer"},
	"flung": {"controller": "ramp_flipper", "punisher": "lobber", "tests": "steer"},
	"cupped": {"controller": "catch_trap", "punisher": "swatter", "tests": "speed"},
}
const PACK_PER_TICK := 0.12
const PAST_BREAK_STEP := 0.08
const PACK_MAX := 0.6
const UNLOCK_BASE := [2, 4, 6]
const UNLOCK_PER_TICK := 2
const ANCIENT_SHARE := 0.25
const BUILD_TILT := 1.0
const PACK_SPREAD := 4.5
const GOLDEN_ANGLE := 2.3999632
const HABIT_AXES := {"ram": ["contact", "speed", "heft"], "rebound": ["contact"], "stomp": ["contact", "air"],
	"smash": ["contact"], "vault": ["air"], "weapon": ["weapon"], "special": ["weapon"], "jump": ["air"],
	"air": ["air"], "boost": ["speed", "steer"], "grapple": ["steer"], "glide": ["air"]}
const CLASS_AXIS := {"pylon_engineer": "steer", "runner_gunner": "speed", "demolitions_caster": "air",
	"tarn": "contact", "tally": "weapon", "remembered_cannon": "heft", "line_splicer": "steer"}
const TAG_AXES := {"air": ["air"], "burst": ["weapon"], "close": ["contact"], "ranged": ["weapon"],
	"mobility": ["steer", "speed"], "mounted": ["weapon"], "sustain": ["heft"], "cc_immune": ["speed"],
	"traps": ["contact"], "stealth": ["weapon"]}
const CLASS_AXIS_SHARE := 0.25
const TIER_SECONDS := 45.0
const SPIKE_TIERS := 2
const BASE_INTERVAL := 6.5
const MIN_INTERVAL := 1.5
const FIRST_SPAWN := 4.0
const HEFT_CAP_STEP := 2
const NEAR_FIGHTER_CAP := Cards.NEAR_FIGHTER_CAP
# A called horde finds room for its full machines up to this many. The clock's own limit is so small early in a park that
# no group of a horde would ever fit. More than this many at once cost a picture too much time: 21 to 25 alive made the
# median picture of a horde half as long again in the first park, and more than twice as long in the second.
const HORDE_ROOM := 14
# A horde is large by who keeps coming, not by who stands there: where machines have fallen or were left behind, the next
# group comes in the ball's way, until so many have come in all. Two groups are never closer than this.
const HORDE_COUNT := 60
const WAVE_S := 1.5
# A horde's group is this large and stands deep along the ball's way, from the first to the last, so that ramming one
# leaves others behind it to be hit by it. It lands this far ahead, and there is a clear way past it.
const HORDE_PACK := Vector2i(5, 7)
# Between hordes the clock stops here, or the next horde would find no room for its first group.
const CLOCK_ROOM := HORDE_ROOM - HORDE_PACK.x
const HORDE_AHEAD := Vector2(50.0, 80.0)
# With no target near the ball the next group lands this close to where the ball will be by then. From farther off some
# never find a way to it, and a machine that would land on the ball does not come.
const BARE_AHEAD := Vector2(36.0, 44.0)
const HORDE_STEP_M := 3.6
const HORDE_ZIGZAG_M := 3.0
const HORDE_BESIDE := Vector2(0.0, 9.0)
# One group of a horde stands before a lit shot, so that one of them can be thrown in: its first machine so far from the
# mouth, for a mouth that is this near. A throw reaches about 24 m.
const SHOT_BEFORE_M := 35.0
const SHOT_NEAR_M := Vector2(60.0, 120.0)
const SHOT_CONE := 1.0
const HOLD_M := 150.0
const CROWD_M := 300.0
const LEAVE_M := 260.0
# With a crowd that no longer grows, a pack this far off and out of the picture makes room for the next one.
const ROOM_M := 120.0
const ROOM_S := 0.25
const NEVER_HOLDS := ["warden"]
# How far a beacon's yard reaches. If nobody within STRIKE_M of the ball has struck for LULL_S while it charges, one more
# group may come than the row allows, so that a charge never goes quiet.
const YARD_M := 110.0
const STRIKE_M := 60.0
# A machine of a pack this close still counts as with the ball: packs land up to 90 m away and drive the rest.
const PACK_NEAR_M := 100.0
# Nearer than this a machine of a pack is a fight. One left further behind drives half as fast as the ball rolls and
# trails it for 250 m: it gives no fight, and must not hold up the next one.
const FIGHT_M := 50.0
# In a horde with nobody that near for so long, those farther off do not hold up the next group: some of them never come.
const BARE_S := 3.0
const LULL_S := 6.0
# A machine that cannot walk counts for the limit only as far as the longest shot of its kind reaches, a lobber's.
const FIXED_REACH_M := 75.0
const HORDE_TOTAL_BASE := Cards.HORDE_TOTAL_BASE
const RISK_BEACON_MAX := 5
const ARRIVAL := 1.0
const EXIT_INTERVAL := 0.22
const AHEAD_SHARE := 0.6
# A ball that rolls as fast as this gets its groups ahead of it, wherever the ground there is in its reach.
const ROLLING_MS := 14.0
const AHEAD_CONE := 0.6108652
const AHEAD_RANGE := Vector2(60.0, 90.0)
const FLANK_RANGE := Vector2(45.0, 70.0)
const MIN_GAP := Footing.MIN_GAP
const RIM_SEEK := 24.0
# Nobody is set down where the way to the ball drops by more than this within WALL_STEPS. The rim of the dam, 24 m over its
# beacon, is a way in.
const FALL_MOST_M := 30.0
const WALL_STEP_M := 1.0
const WALL_STEPS := 8
# A group this far over the ball is out of its reach: a fast ball met one in six of those ahead of it, and every second
# one on its own level, beside or behind it too. Only the first groups of a called horde keep to one side.
const CLIMB_MOST_M := 10.0
const SLOPE_SAMPLE_M := 1.8
const MAX_OVERLOOK_SLOPE_M := 2.0
const MAX_GROUND_SLOPE_M := 2.8
const SLOW := 3.0
const TRIES := 8
const HOME_WINDOW := Vector2(60.0, 250.0)
const HOME_CONE := 0.8726646
const LINE_AHEAD := Vector2(60.0, 100.0)
const LINE_SIDE := Vector2(12.0, 20.0)
const LINE_STEP := 10.0
const ELITE_REPEAT := 0.1
const PRESSURE_KEYS := ["pack_scale", "interval_scale", "elite_rate", "posture_curve", "boss_phase_scale"]
const BREATH_NORMAL := {"pack_scale": 1.0, "interval_scale": 1.0, "elite_rate": 1.0, "posture_curve": 1.0, "boss_phase_scale": 1.0}
const BREATH := {
	"raw": BREATH_NORMAL,
	"hard": BREATH_NORMAL,
	"gentle": {"pack_scale": 0.85, "interval_scale": 1.15, "elite_rate": 0.8, "posture_curve": 1.0, "boss_phase_scale": 0.9},
}

var stage_time := 0.0
var mode := "interval"
var _run_tier_reader := Callable()
var credits := 0.0
var credits_accrued := 0.0
var credits_spent := 0.0
var near_fighter_cap := NEAR_FIGHTER_CAP
var risk_beacons := 0
var credit_bank := {"surge": 0.0, "elite": 0.0, "holdout": 0.0}
var surge_releases := 0
var elite_releases := 0
var holdout_releases := 0
var spike := false
var threat := 1.0
var world := 1
var dial_stage := 0
var extras_placed := 0
var dial_steps := StageDefs.RUN_TIER_DIAL_STEPS
var heft_class := 1
var play_rect := Rect2(-150.0, -150.0, 300.0, 300.0)
var terrain = null
var paused := false
var _held_by := {}
var arrivals: Array[Dictionary] = []
# Steps from one landing to the next. At 0 all whose time has come land at once.
var land_every := 0
var _land_wait := 0
# A fight's own limit on its crowd, from the park's data: "large" names the big machines, "large_max" how many of them
# may be near the ball at once, "attackers" how many machines may strike at once. Empty: no limit of its own.
var crowd := {}
# The Warden's fight is on. His limit on the crowd above is set long before it, on the approach, and stops no horde.
var fighting := false
# Big machines near the ball now, counted by the world.
var large_near := 0
# The park's row in beacon_crowd_rows.gd. Empty: no limit.
var beacon_crowd := {}
# Told by the world: the beacon charges, the packs (by number) that count for the limit, those of them within STRIKE_M
# of the ball, somebody there strikes.
var charging := false
var yard_packs: Array[int] = []
var close_packs: Array[int] = []
var _breathing := false
var strike_near := false
var pack_near := false
var _pack_fights := false
# Null: groups come on the clock alone.
var rhythm: CrowdRhythm = null
## No fight here: the player picks a gate or flies to the next park.
var away := false
## The light half of the horde is still round the ball, or still pours in.
var light_near := false
var _called_to := Vector2.INF
# A called horde comes from one side, not from all of them.
var _one_side := false
# The full machines of a horde are its danger: of two groups drawn the heavier one comes.
var _heavy := false
# The first group of a horde may come out of a camp the ball is near.
var _from_camp := false
var _to_come := 0
var _shape := HordeShape.new()
# Told by the world: so many machines of packs live within PACK_NEAR_M of the ball.
var packs_near := 0
# So long nobody of a pack has been within FIGHT_M or about to land.
var _bare_s := 0.0
# A group leaves so many places free for the one that comes with it.
var _leaves_free := 0
var _shot_pack_due := false
# Every living machine of the park, near or far, without those at a post far from the ball. Told by the world.
var alive_in_all := 0
# So many of them are farther from the ball than a machine that a waiting horde may send away. Told by the world.
var far_off := 0
# Says where the lit shots of the park are, as an Array[Vector2]. Set by the park's table.
var lit_shots := Callable()
var _wave_left := 0.0
var _arrival_s := ARRIVAL
var _last_ball := Vector2.INF
var _horde_spots: Array = []
var stage := 0
var _row := {}
var pressure_row := {}
var breath := ""
var _dev_scales := {}
var build := {}
var packs: Array[Dictionary] = []
var authored: Array = []
var elite := {}
var elite_arrival := 0
var unknown_kinds := {}

var _timer := FIRST_SPAWN
const BREATH_S := 8.0
const RELEASE_GAP := 0.25
# A group that found no room or no place to stand tries again so soon. A whole interval later the ball is far along.
const RETRY_S := 1.0
var breathers: Array = []
var banked := 0
var breath_used := {}
var _release := 0.0
var _rng := RandomNumberGenerator.new()
var _last_tier := 0
var _rises: Array[int] = []
var _spike_time := 0.0
var _pack_seq := 0
var _arrivals_made := 0
var _landed := {}
var _elite_packs_made := 0
var all_packs_elite := false
var _next_pack := {}
# The elite group is due, and nobody of it may come yet.
var _elite_owed := false
var _last_pack_id := ""
var _last_was_elite := false
var homes: Array[Dictionary] = []
var _park_map
var _park_graph
var _graph_path := ""
var _corridors
static var _parks := {}
var _home_sites := {}
var _forward_homes: Array[Dictionary] = []
var _stopped_kinds := {}
var _kept_out := {}
var _home_timers := {}
var _home_doors := {}
# A pack needs room for its twins, and a crew does not move evenly: arrivals stay so much farther off than the crew's distance.
const CREW_SPARE_M := 4.0
const CREW_FASTEST := 40.0
const BEND_SHARE := 0.5
# A group that starts round a beacon that charges has a crew at work there beside it, so near at the least.
const CREW_BESIDE_M := 12.0
# None of it comes down where the cart goes to and fro, nor on one of the crew, wherever that one runs.
const CREW_LINE_M := 5.0
const CREW_FOLK_M := 5.0
var crew_beside_m := CREW_BESIDE_M
# The crews at work and the great balls: no pack is sent while the ball is near one, and none arrives near one. By id: where it
# is, where it is when a warning sent now has run out, its distances, and whether the ball counts as near.
var _crews := {}
# One request from outside that waits until the ball is clear of the crews.
var _held_request := {}
var _pack_ids := {}
var _lull := 0.0
var _limited := false


func author(def: Dictionary, stages) -> void:
	_crews = {}
	_held_request = {}
	authored = _packs_of(def, stages)
	elite = _elite_of(def, stages)
	elite_arrival = int(def["elite_arrival"] if def.has("elite_arrival") else stages.elite_arrival())


static func kinds_sent(def: Dictionary, stages) -> Array:
	var out := []
	for pack: Dictionary in _packs_of(def, stages) + [_elite_of(def, stages)]:
		for kind in pack.get("kinds", []):
			if not out.has(kind):
				out.append(kind)
	return out


static func _packs_of(def: Dictionary, stages) -> Array:
	return def["packs"] if def.has("packs") else stages.packs()


static func _elite_of(def: Dictionary, stages) -> Dictionary:
	return def["elite"] if def.has("elite") else stages.elite()


func _init(seed_value := 20260922) -> void:
	_rng.seed = seed_value


func set_run_tier_reader(reader: Callable) -> void:
	_run_tier_reader = reader


func run_tier() -> int:
	return int(_run_tier_reader.call()) if _run_tier_reader.is_valid() else 0


func current_stage() -> int:
	return dial_stage if dial_stage > 0 else stage


func normal_affix_active() -> bool:
	return EliteAffixes.normal_eligible(current_stage(), stage_time)


func difficulty_coefficient() -> float:
	return Cards.difficulty_coefficient(stage_time, current_stage(), spike, risk_beacons)


func tier() -> int:
	return Cards.continuous_tier(stage_time, TIER_SECONDS)


static func clock_tiers(stage_num: int) -> int:
	return maxi(0, roundi(ChallengeDials.by_stage_or("mobs.clock_tiers_by_stage", stage_num, 2)))


func effective_tier() -> int:
	return tier() + (SPIKE_TIERS if spike else 0)


func hp_scale() -> float:
	return threat


func damage_scale() -> float:
	if run_tier() < RunTier.HARD:
		return 1.0
	return minf(RunTier.DAMAGE_DIAL_CAP, 1.0 + world * float(dial_steps.damage))


func rest_scale() -> float:
	if run_tier() < RunTier.HARD:
		return 1.0
	return maxf(RunTier.REST_DIAL_FLOOR, 1.0 - world * float(dial_steps.aggression))


func near_cap() -> int:
	var raw := int(round((6 + effective_tier() * 2) * threat * scale("pack_scale") * ChallengeDials.stage_mult("mobs.pack_scale", dial_stage)))
	if run_tier() != 0:
		raw = int(round(float(raw) * RunTier.row(run_tier()).cap_weight))
	return Cards.near_cap_for(raw + HEFT_CAP_STEP * maxi(0, heft_class - 1), near_fighter_cap)


func total_cap() -> int:
	return mini(Cards.CROWD_STOPS, _asked_in_all())


func _asked_in_all() -> int:
	var scale_mult := scale("pack_scale") * ChallengeDials.stage_mult("mobs.pack_scale", dial_stage)
	var base := Cards.horde_cap_for(current_stage(), difficulty_coefficient(), risk_beacons, scale_mult)
	if run_tier() != 0:
		base = int(round(float(base) * RunTier.row(run_tier()).cap_weight))
	return maxi(near_fighter_cap, base)


func cap() -> int:
	return mini(crowd_stops(), asked_crowd())


# Where the crowd stops growing. A harder grade promises the player more crowd, so it stops later by the same share.
func crowd_stops() -> int:
	return mini(Cards.CROWD_STOPS, roundi(Cards.CROWD_STOPS * RunTier.row(run_tier()).cap_weight))


# How many the clock asks for. Past crowd_stops() it asks in vain.
func asked_crowd() -> int:
	var coeff_bonus := int(floor(maxf(0.0, difficulty_coefficient() - 1.0) * 6.0))
	var base := int(round((6 + effective_tier() * 2 + coeff_bonus) * threat * scale("pack_scale") * ChallengeDials.stage_mult("mobs.pack_scale", dial_stage)))
	if run_tier() != 0:
		base = int(round((6 + effective_tier() * 2 + coeff_bonus) * threat * scale("pack_scale") * ChallengeDials.stage_mult("mobs.pack_scale", dial_stage) * RunTier.row(run_tier()).cap_weight))
	return mini(_asked_in_all(), base + HEFT_CAP_STEP * maxi(0, heft_class - 1))


func interval() -> float:
	var coeff := maxf(1.0, difficulty_coefficient())
	var raw := (BASE_INTERVAL - effective_tier() * 0.45) / (threat * (0.75 + 0.25 * coeff))
	var mult := scale("interval_scale") * ChallengeDials.stage_mult("mobs.interval_scale", dial_stage)
	if run_tier() != 0:
		mult *= RunTier.row(run_tier()).interval_weight
	return maxf(MIN_INTERVAL, raw * mult)


func lobber_share() -> float:
	return clampf(0.15 + effective_tier() * ChallengeDials.by_stage_or("mobs.lobber_share_step_by_stage", dial_stage, 0.07), 0.0, 0.5)


func pressure(alive_count: int) -> float:
	# This says when the sound mix and the screen count as "in a fight". The music does not listen to it: it follows the
	# machines near the ball. A crowd at its limit is nearly always near it, so against the limit alone the park would
	# count as full nearly all the time.
	var room := mini(asked_crowd(), roundi(crowd_stops() * Cards.FULL_CROWD))
	var crowd := clampf(float(alive_count) / float(maxi(1, room)), 0.0, 1.0)
	return clampf(crowd * 0.7 + (0.3 if spike else 0.0) + minf(0.2, tier() * 0.05), 0.0, 1.0)


func level() -> int:
	return effective_tier()


func take_threat_rises() -> Array[int]:
	var out := _rises
	_rises = []
	return out


# Explicit waves share the normal warning clock and last-moment safety checks.
# Try another sector before moving further out if a pilot route blocks a ray.
func _support_slope(spot: Vector2) -> float:
	if terrain == null:
		return 0.0
	var lo := float(terrain.height(spot.x, spot.y))
	var hi := lo
	for off: Vector2 in [Vector2(SLOPE_SAMPLE_M, 0.0), Vector2(-SLOPE_SAMPLE_M, 0.0),
			Vector2(0.0, SLOPE_SAMPLE_M), Vector2(0.0, -SLOPE_SAMPLE_M)]:
		var h := float(terrain.height(spot.x + off.x, spot.y + off.y))
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return hi - lo


func _spot_supported(spot: Vector2, max_slope: float) -> bool:
	return terrain == null or _support_slope(spot) <= max_slope


# A caller that gives a tag can find its own machines again: here while they are on their way, and as "called_by" on
# the machine once it stands.
func request_arrivals(kind_name: String, count: int, ball: Vector2, forward: Vector2, affix := "", tag := "") -> int:
	if near_a_crew():
		_held_request = {"kind": kind_name, "count": count, "affix": affix, "tag": tag}
		return 0
	if dial_stage > 0:
		kind_name = PackMuster.stand_in(kind_name, world, dial_stage)
	count = mini(count, PackMuster.MAX_PACK)
	var kind := KIND_NAMES.find(kind_name)
	if kind == -1 or _kind_stopped(kind):
		return 0
	if is_large(kind_name):
		count = 1
	var dir := forward.normalized() if forward.length_squared() > 0.0001 else Vector2.UP
	var side := Vector2(-dir.y, dir.x)
	var role := Cards.role_of(kind_name)
	var vignette := Cards.pick_vignette([kind_name], _pack_seq)
	var prefers_high := Cards.role_prefers_high_ground(kind_name) and terrain != null
	var max_slope := MAX_OVERLOOK_SLOPE_M
	var taken: Array[Vector2] = []
	for pending in arrivals:
		taken.append(pending.at)
	var queued := 0
	for i in count:
		var chosen := Vector2.INF
		var ideal_rel := Cards.wave_slot(role, i, count, dir, side, MIN_GAP, PACK_SPREAD, vignette)
		if prefers_high:
			# Score only flat-topped benches/ridges (slope-checked) so overlook
			# enemies never float on vertical mesa cliff faces.
			var best_h := -INF
			var shifts := [0.0, 0.2, -0.2, 0.38, -0.38, 0.56, -0.56] if role == "overlook" else [0.0, 0.1, -0.1, 0.22, -0.22]
			for shift: float in shifts:
				var candidate: Vector2 = ball + ideal_rel.rotated(shift)
				if not play_rect.has_point(candidate) or candidate.distance_to(ball) < MIN_GAP \
						or not _pack_gap(candidate, taken) or (_park_map != null and not _park_safe(candidate, ball)) \
						or not _spot_supported(candidate, max_slope):
					continue
				var h := float(terrain.height(candidate.x, candidate.y))
				if h > best_h:
					best_h = h
					chosen = candidate
		else:
			var candidate := ball + ideal_rel
			if play_rect.has_point(candidate) and candidate.distance_to(ball) >= MIN_GAP \
					and _pack_gap(candidate, taken) and (_park_map == null or _park_safe(candidate, ball)) \
					and _spot_supported(candidate, MAX_GROUND_SLOPE_M):
				chosen = candidate
		if chosen == Vector2.INF:
			# Step outward (and inward for rim units) along the contextual ray onto flat ground.
			var ray_dir := ideal_rel.normalized() if ideal_rel.length_squared() > 0.0001 else dir
			for bump: float in [1.25, -1.35, 2.5, -2.5]:
				var stepped := ball + ideal_rel + ray_dir * (PACK_SPREAD * bump)
				if play_rect.has_point(stepped) and stepped.distance_to(ball) >= MIN_GAP \
						and _pack_gap(stepped, taken) and (_park_map == null or _park_safe(stepped, ball)) \
						and _spot_supported(stepped, max_slope):
					chosen = stepped
					break
		if chosen == Vector2.INF:
			var angle := ideal_rel.angle() if ideal_rel.length_squared() > 0.0001 else dir.angle() + TAU * i / maxi(1, count)
			for pass_idx in 2:
				for attempt in TRIES * 2:
					var ray := Vector2.from_angle(angle + attempt * GOLDEN_ANGLE)
					var ring := 1 + floori(attempt / 4.0)
					var at := ball + ray * (MIN_GAP + PACK_SPREAD * ring)
					if not play_rect.has_point(at) or not _pack_gap(at, taken) or (_park_map != null and not _park_safe(at, ball)):
						continue
					if pass_idx == 0 and not _spot_supported(at, max_slope):
						continue
					chosen = at
					break
				if chosen != Vector2.INF:
					break
		if chosen == Vector2.INF:
			continue
		var arrival := {"kind": kind, "at": chosen, "left": ARRIVAL, "pack": _pack_seq,
			"requested": true, "role": role, "vignette": vignette}
		if affix != "":
			arrival["affix"] = affix
		if tag != "":
			arrival["tag"] = tag
		arrivals.append(arrival)
		taken.append(chosen)
		queued += 1
	if queued > 0:
		_rank_last(queued, ball)
		_pack_seq += 1
	return queued


func on_the_way(tag: String) -> int:
	return arrivals.filter(func(a: Dictionary) -> bool: return a.get("tag", "") == tag).size()


# How many machines called under this tag have come down. One that was broken since counts too: it did come.
func landed(tag: String) -> int:
	return int(_landed.get(tag, 0))


func note_landed(tag: String) -> void:
	_landed[tag] = landed(tag) + 1


# Machines without a tag are the park's own, and nobody calls those off.
func call_off(tag: String) -> void:
	if tag == "":
		return
	arrivals.assign(arrivals.filter(func(a: Dictionary) -> bool: return a.get("tag", "") != tag))


# The first of these kinds that still comes, or else the first of the stage's own packs. A broken camp stops its kind.
# "" when nobody comes any more.
func kind_that_comes(wanted: Array) -> String:
	for kind: String in wanted:
		if not _stopped_kinds.has(kind):
			return kind
	for pack in authored:
		for kind: String in pack.kinds:
			if not _stopped_kinds.has(kind):
				return kind
	return ""


func _rank_last(count: int, ball: Vector2) -> void:
	var pack := arrivals.slice(arrivals.size() - count)
	var ranks := PackMuster.ranks(pack.map(func(a: Dictionary) -> String: return KIND_NAMES[a["kind"]]))
	for i in pack.size():
		# Decide the side once. A second hull just inside the exclusion circle
		# would get a warning but be silently dropped when the wave lands.
		var at: Vector2 = pack[i].at
		if not ranks[i].lead and at.x < ball.x:
			ranks[i]["twin_left"] = true
		pack[i]["rank"] = ranks[i]


# A pack whose leader found the ball on its landing spot still needs a leader.
func _succeed(fallen: Dictionary, due: Array[Dictionary]) -> void:
	if not bool(fallen.get("rank", {}).get("lead", false)):
		return
	var heirs := (due + arrivals).filter(func(a: Dictionary) -> bool: return a.has("rank") and int(a.get("pack", -1)) == int(fallen["pack"]))
	if heirs.is_empty():
		return
	var heir: Dictionary = heirs[PackMuster.leader_of(heirs.map(func(a: Dictionary) -> String: return KIND_NAMES[a["kind"]]))]
	heir["rank"] = PackMuster.promote(heir["rank"], fallen["rank"])


# Whether somebody's time to land has come who does not stand yet.
func still_landing() -> bool:
	return arrivals.any(func(a: Dictionary) -> bool: return a["left"] <= 0.0)


# Those who may land in this step. Making a machine takes a good part of a picture's time, so in the game a group comes
# down one by one and each stays on its way until then. A leader goes first: if it falls out, the others can still inherit.
func _whose_turn() -> Array[Dictionary]:
	if land_every <= 0:
		return arrivals.duplicate()
	_land_wait -= 1
	if _land_wait > 0:
		return []
	var first: Array[Dictionary] = []
	for a in arrivals:
		if a["left"] > 0.0:
			continue
		if bool(a.get("rank", {}).get("lead", false)):
			return [a]
		if first.is_empty():
			first = [a]
	return first


# `rows` is crews.gd whereabouts(), where all of them are now. Nobody has to be told when one is gone. In a `big_fight` packs are
# sent to a ball near a crew too, but still arrive as far off from it.
func mind_the_crews(delta: float, rows: Array, ball: Vector2, big_fight := false) -> void:
	var before := _crews
	_crews = {}
	for row: Dictionary in rows:
		var last: Dictionary = before.get(row.id, {"at": row.at, "near": false})
		var goes: Vector2 = (row.at - last.at) / maxf(delta, 0.0001)
		var folk: Array = row.get("folk", [])
		var stood: Array = last.get("folk", [])
		var at: Vector2 = row.at
		_crews[row.id] = {"at": row.at, "goes": goes.limit_length(CREW_FASTEST), "calm_m": row.calm_m,
			"line": row.get("line", []), "folk": folk, "stood": stood if stood.size() == folk.size() else folk, "over": maxf(delta, 0.0001),
			"near": not big_fight and at.distance_to(ball) < (row.calm_m.out if last.near else row.calm_m.in)}


func near_a_crew() -> bool:
	return _crews.values().any(func(crew: Dictionary) -> bool: return crew.near)


func _clear_of_crews(spot: Vector2) -> bool:
	var beside: bool = charging and beacon_crowd.has("start_m") and spot.distance_to(_park_map.beacon) <= beacon_crowd["start_m"].y + PACK_SPREAD * 2.0
	for id in _crews:
		var crew: Dictionary = _crews[id]
		var room: float = crew_beside_m if beside else crew.calm_m.in + CREW_SPARE_M
		# In a horde's three seconds a great ball rolls round a bend and a cart can turn back.
		var goes: Vector2 = crew.goes
		var way: Array = crew.line
		room += goes.length() * (_arrival_s - ARRIVAL) * BEND_SHARE
		if _off_way(spot, crew.at, crew.at + goes * _arrival_s) < room or (beside and _among(spot, crew)):
			return false
		if _arrival_s > ARRIVAL and way.size() == 2 and _off_way(spot, way[0], way[1]) < room:
			return false
	return true


# Whether a machine that comes down here a second from now has a cart or one of the crew under it.
func _among(spot: Vector2, crew: Dictionary) -> bool:
	if crew.line.size() == 2 and _off_way(spot, crew.line[0], crew.line[1]) < CREW_LINE_M:
		return true
	var folk: Array = crew.folk
	for i: int in folk.size():
		var goes: Vector2 = (crew.folk[i] - crew.stood[i]) / crew.over
		if _off_way(spot, crew.folk[i], crew.folk[i] + goes.limit_length(CREW_FASTEST) * _arrival_s) < CREW_FOLK_M:
			return true
	return false


static func _off_way(spot: Vector2, from: Vector2, to: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(spot, from, to).distance_to(spot)


# The clock runs on near a crew, up to the one pack that is due: that one comes when the ball is clear, and no second with it.
func _hold_one(delta: float) -> void:
	if mode != "credit":
		_timer = maxf(0.0, _timer - delta)
		return
	if _next_pack.is_empty():
		_next_pack = _draw_credit()
	if not _next_pack.is_empty() and spendable_credits() < credit_pack_cost(_next_pack.kinds, _next_pack == elite):
		_accrue(delta)


func advance(delta: float, alive_count: int, ball := Vector2.ZERO, velocity := Vector2.ZERO,
		forward := Vector2(0.0, 1.0), home_alive := {}) -> Array[Dictionary]:
	stage_time += delta
	_spike_time = _spike_time + delta if spike else 0.0
	var now := effective_tier()
	if now > _last_tier:
		for t in range(_last_tier + 1, now + 1):
			_rises.append(t)
	_last_tier = now
	var due: Array[Dictionary] = []
	for a in arrivals:
		a["left"] -= delta
	var fallen: Array[Dictionary] = []
	for a in _whose_turn():
		if a["left"] <= 0.0:
			arrivals.erase(a)
			if a.has("home") and not home_live(a.home):
				fallen.append(a)
				continue
			var at: Vector2 = a.get("exit", a.at)
			if at.distance_to(ball) >= MIN_GAP and not _kind_stopped(a["kind"]):
				var spawn := {"kind": a["kind"], "at": at}
				if a.has("forward"):
					spawn.forward = a.forward
				if a.has("affix"):
					spawn["affix"] = a["affix"]
				spawn["pack"] = int(a.get("pack", -1))
				if a.has("rider"):
					spawn["rider"] = true
				if a.has("elite"):
					spawn["elite"] = true
				if a.has("requested"):
					spawn["requested"] = true
				if a.has("tag"):
					spawn["tag"] = a["tag"]
				if a.has("home"):
					spawn["home"] = a["home"]
				if a.has("rank"):
					spawn["rank"] = a["rank"]
				# INF too: it says that a mast goes up, where the warning stood.
				if a.has("perch"):
					spawn["perch"] = a["perch"]
				due.append(spawn)
				_land_wait = land_every
			else:
				fallen.append(a)
	for a in fallen:
		_succeed(a, due)
	if paused:
		if rhythm != null:
			rhythm.advance(delta, true, 0.0, true)
		return due
	if near_a_crew():
		if rhythm != null:
			rhythm.advance(delta, true, 0.0, true)
		_hold_one(delta)
		return due
	if not _held_request.is_empty():
		var held := _held_request
		_held_request = {}
		var _came := request_arrivals(held.kind, held.count, ball, _heading(velocity, forward), held.affix, held.tag)
	var quiet := _breathe(delta, ball, _heading(velocity, forward))
	_breathing = quiet
	if not quiet and _park_map != null:
		_tick_home_timers(delta, ball, _heading(velocity, forward))
	if mode == "credit":
		if not quiet:
			_credit_advance(delta, alive_count + due.size(), ball, velocity, forward, home_alive)
		else:
			_accrue(delta)
		return due
	_timer -= delta
	if rhythm != null:
		_step_rhythm(delta, alive_count + due.size(), ball, velocity, forward, home_alive, quiet)
	_limited = limits_at(ball)
	_lull = 0.0 if strike_near or not charging or close_packs.size() >= int(beacon_crowd.get("groups", 0)) else _lull + delta
	if not quiet and yard_full():
		# The next group waits at the door. It comes as soon as there is room, the one after it a whole gap later.
		_timer = maxf(_timer, 0.0)
		return due
	var ticks := 0
	while _timer <= 0.0:
		_timer += interval()
		ticks += 1
	if rhythm != null and not _others_rule() and ticks > 0:
		ticks = rhythm.let_through(ticks, quiet)
		if ticks == 0:
			return due
	if rhythm != null and rhythm.phase != CrowdRhythm.Phase.BUILD and not _others_rule():
		return due
	if quiet:
		banked += ticks
		return due
	var coming := arrivals.size()
	for _i in ticks:
		_timer_pack(alive_count + due.size(), ball, velocity, forward, home_alive)
	if ticks > 0 and arrivals.size() == coming:
		_timer = minf(_timer, RETRY_S)
	if banked > 0:
		_release -= delta
		if _release <= 0.0 and _timer_pack(alive_count + due.size(), ball, velocity, forward, home_alive):
			banked -= 1
			_release = RELEASE_GAP
	return due


## A living machine of a pack stands at `spot`.
func tell_pack(spot: Vector2, ball: Vector2) -> void:
	if spot.distance_to(ball) <= PACK_NEAR_M:
		pack_near = true
		packs_near += 1
	_pack_fights = _pack_fights or spot.distance_to(ball) <= FIGHT_M


## The park's table has come to its peak: the horde that is on does too.
func horde_drops() -> void:
	if horde_strikes():
		_shape.drop()


## The next horde comes now, from the side of `at`. False while none can.
func call_horde(at: Vector2) -> bool:
	if rhythm == null or not rhythm.bring_forward():
		return false
	_called_to = at
	return true


## Something else has its own rule for the crowd now: a Warden, a beacon, a gate.
func rhythm_held() -> bool:
	return _rhythm_held()


## The horde that is on has cost the ball so much that nobody new comes.
func horde_spent() -> bool:
	return rhythm != null and rhythm.spent and rhythm.phase in [CrowdRhythm.Phase.HORDE, CrowdRhythm.Phase.FADE]


## A horde waits for room: machines it left far behind may go. Before its peak it asks for both packs' places.
func horde_wants_room() -> bool:
	var waits := rhythm != null and rhythm.waits_for_room() and not _rhythm_held()
	var due := 1 if waits or _limited else _shape.room_for()
	return (waits or _to_come > 0 and horde_strikes()) and HORDE_ROOM - alive_in_all - arrivals.size() < HORDE_PACK.x * due


# How many more may live in all. Between hordes those far off take none of the clock's places: some never find a way to
# the ball, and a ball that stays where the others can reach it would be left in peace.
func _room_in_all() -> int:
	if _heavy:
		return HORDE_ROOM - alive_in_all
	if rhythm == null or _others_rule():
		return Cards.CROWD_STOPS - alive_in_all
	return mini(HORDE_ROOM - alive_in_all, CLOCK_ROOM - (alive_in_all - far_off))


## A horde is on and may send more of itself: nothing else has the floor, and the ball is not badly hurt.
func horde_strikes() -> bool:
	return rhythm != null and rhythm.phase in [CrowdRhythm.Phase.HORDE, CrowdRhythm.Phase.FADE] and not (rhythm.spent or _rhythm_held() or near_a_crew())


## Where the machines on their way under a horde's sign will stand.
func horde_gates() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for a in arrivals:
		if a.has("lead"):
			out.append(a.get("exit", a.at))
	return out


func _rhythm_held() -> bool:
	return away or _others_rule()


# At a gate the rhythm stands still too, but nobody else sends machines there: its rest still keeps them out.
func _others_rule() -> bool:
	return charging or paused or not _held_by.is_empty() or fighting


# There is no target near the ball, and there has been none for a while.
func _bare() -> bool:
	return _bare_s >= BARE_S


# The horde stands at its gates while the sign lasts, set out for where the ball will be by then.
func _step_rhythm(delta: float, alive: int, ball: Vector2, velocity: Vector2, forward: Vector2, home_alive: Dictionary, quiet: bool) -> void:
	var rolled := ball.distance_to(_last_ball) if _last_ball.is_finite() else 0.0
	_last_ball = ball
	if quiet:
		rhythm.rest_here()
	# While groups of it are still to come a horde is not left behind, however fast the ball rolls on.
	var more := to_come() >= HORDE_PACK.x and horde_strikes()
	if _pack_fights or strike_near or light_near or more or not arrivals.is_empty():
		rhythm.clear_s = 0.0
	elif not _rhythm_held():
		rhythm.clear_s += delta
	_bare_s = 0.0 if _pack_fights or not arrivals.is_empty() else _bare_s + delta
	_pack_fights = false
	# A horde that sends no more and was left behind is over.
	var left := rhythm.phase == CrowdRhythm.Phase.FADE and not more and rhythm.clear_s >= CrowdRhythm.LEFT_BEHIND_S
	var rested := rhythm.phase == CrowdRhythm.Phase.REST
	rhythm.advance(delta, strike_near, rolled, _rhythm_held(), (pack_near and not left) or light_near or more or not arrivals.is_empty())
	if rested and rhythm.phase == CrowdRhythm.Phase.BUILD:
		_timer = minf(_timer, 0.0)
	var groups := rhythm.take_call()
	if groups <= 0:
		_send_wave(delta, alive, ball, velocity, forward, home_alive, rolled)
		return
	var before := arrivals.size()
	_shape = HordeShape.new()
	_bare_s = 0.0
	_shot_pack_due = true
	_wave_left = WAVE_S
	var toward := ball + velocity * (CrowdRhythm.SIGN_S - ARRIVAL)
	if _called_to.is_finite() and _called_to.distance_to(toward) > 1.0:
		forward = toward.direction_to(_called_to)
		velocity = forward * maxf(velocity.length(), SLOW + 1.0)
	_one_side = _called_to.is_finite()
	_called_to = Vector2.INF
	_limited = limits_at(ball)
	# It begins with one pack. By a beacon, where the groups are small and few, they still come together.
	var asked := groups if _limited else 1
	_from_camp = true
	var stood := _stand_groups(asked, alive, toward, velocity, forward, home_alive)
	# A camp may hold a crew of one or two. Then a whole pack comes with it, or a called horde would begin with nobody.
	while stood > 0 and stood < groups and not _limited and _shape.waits_for_first():
		var joined := _stand_groups(1, alive, toward, velocity, forward, home_alive)
		if joined == 0:
			break
		stood += joined
	_horde_spots.append_array(arrivals.slice(before).map(func(a: Dictionary) -> Vector2: return a.at))
	_one_side = false
	_to_come = HORDE_COUNT - (arrivals.size() - before)
	if stood == 0:
		rhythm.left_over(groups, true)
	elif stood < asked:
		rhythm.left_over(asked - stood, false)


# Sends up to `groups` at once with a horde's long warning and says how many found a place. Only the first may come out
# of a camp, when `_from_camp` allows it. `ball` is where the ball will be when they land.
func _stand_groups(groups: int, alive: int, ball: Vector2, velocity: Vector2, forward: Vector2, home_alive: Dictionary) -> int:
	_arrival_s = CrowdRhythm.SIGN_S
	_heavy = true
	var stood := 0
	for _try in groups * 3:
		# On the way up to a beacon the horde keeps to the park's own limit, and the rest of it comes later.
		if stood >= groups or yard_full():
			break
		var before := arrivals.size()
		_leaves_free = (groups - stood - 1) * HORDE_PACK.x
		if not _timer_pack(alive, ball, velocity, forward, home_alive):
			break
		if arrivals.size() > before:
			stood += 1
			_from_camp = false
			_shape.sent(arrivals.size() - before)
			for warning: Dictionary in arrivals.slice(before):
				warning["lead"] = CrowdRhythm.SIGN_S
	_arrival_s = ARRIVAL
	_from_camp = false
	_heavy = false
	_leaves_free = 0
	return stood


# How many machines of the called horde have not been sent yet.
func to_come() -> int:
	return _to_come


# More of the horde that is on, ahead of the ball, as its shape asks for and unless the park is full.
func _send_wave(delta: float, alive: int, ball: Vector2, velocity: Vector2, forward: Vector2, home_alive: Dictionary, rolled_m: float) -> void:
	if _to_come <= 0 or not horde_strikes():
		return
	_wave_left -= delta
	_limited = limits_at(ball)
	_shape.rolls(rolled_m)
	# Nobody is counted in the step that it lands in, so the gap also keeps a new group from being sent on an old count.
	if _wave_left > 0.0 or yard_full():
		return
	var room := mini(HORDE_ROOM - alive, HORDE_ROOM - alive_in_all) - arrivals.size()
	@warning_ignore("integer_division")
	var wanted := 1 if _limited else _shape.wanted(0 if _bare() else packs_near, arrivals.size(), maxi(0, room) / HORDE_PACK.x)
	var before := arrivals.size()
	if wanted > 0 and not _limited and _shape.peak_waits():
		# The marks of the peak stand as long as those of a horde's sign.
		_wave_left = CrowdRhythm.SIGN_S - ARRIVAL + WAVE_S
		var _stood := _stand_groups(wanted, alive, ball + velocity * (CrowdRhythm.SIGN_S - ARRIVAL), velocity, forward, home_alive)
		_to_come -= arrivals.size() - before
		return
	if wanted == 0:
		return
	_wave_left = WAVE_S
	_heavy = true
	var _sent := _timer_pack(alive, ball, velocity, forward, home_alive)
	_heavy = false
	_to_come -= arrivals.size() - before
	if arrivals.size() > before and not _limited:
		_shape.sent(arrivals.size() - before)


## Where the nearest machine of a horde that was called since the last question lands, INF for none.
func take_horde(ball: Vector2) -> Vector2:
	var nearest := Vector2.INF
	for spot: Vector2 in _horde_spots:
		if spot.distance_to(ball) < nearest.distance_to(ball):
			nearest = spot
	_horde_spots.clear()
	return nearest


func _timer_pack(alive: int, ball: Vector2, velocity: Vector2, forward: Vector2, home_alive := {}) -> bool:
	var most := HORDE_ROOM if _heavy else cap()
	var room := mini(most - alive, _room_in_all()) - arrivals.size()
	if room <= 0:
		return false
	if (_from_camp or not _heavy) and _try_home_reinforce(room, ball, _heading(velocity, forward), home_alive):
		return true
	if not authored.is_empty():
		return _authored_arrival(room, ball, velocity, forward)
	var at := spawn_spot(ball, velocity, forward)
	if at == Vector2.INF:
		return true
	var weight := reinforcement_weight()
	var pack := compose() if weight > 0.0 and room >= 2 and _rng.randf() < weight else []
	if pack.is_empty():
		var kind := LOBBER if _rng.randf() < lobber_share() else CHASER
		if _park_map == null:
			arrivals.append({"kind": kind, "at": at, "left": _arrival_s})
		else:
			_place_pack(at, [KIND_NAMES[kind]], ball)
		return true
	_place_pack(at, pack, ball, false, room)
	return true


static func holds(kind: String, at: Vector2, ball: Vector2) -> bool:
	return not NEVER_HOLDS.has(kind) and at.distance_to(ball) <= HOLD_M


# Whether the next pack is due and finds no room for all of it, only because the crowd no longer grows. Then a far pack
# may go for it. A crowd the clock itself holds this small keeps every machine, so nobody comes who would not have come
# before.
func needs_room(alive_count: int) -> bool:
	if mode != "interval" or paused or _breathing or _timer > ROOM_S or yard_full():
		return false
	var then: int = alive_count + arrivals.size() + (1 if _next_pack.is_empty() else _next_pack["kinds"].size())
	return then <= asked_crowd() and (then > cap() or then - alive_count > _room_in_all())


static func leaves(at: Vector2, ball: Vector2) -> bool:
	return at.distance_to(ball) > LEAVE_M


static func held_count(held: int, total: int, horde_limit := HORDE_TOTAL_BASE) -> int:
	if total >= horde_limit:
		return horde_limit
	if total >= NEAR_FIGHTER_CAP:
		return total
	return held


func income_per_second() -> float:
	var coeff := maxf(1.0, difficulty_coefficient())
	var raw_interval := maxf(MIN_INTERVAL, (BASE_INTERVAL - float(effective_tier()) * 0.45) / (0.75 + 0.25 * coeff))
	return Cards.I0 * (BASE_INTERVAL / raw_interval)


func credit_pack_cost(kinds: Array, is_elite := false) -> float:
	return Cards.cost(kinds, is_elite)


func total_bank_held() -> float:
	var total := 0.0
	for k in credit_bank:
		total += float(credit_bank[k])
	return total


func spendable_credits() -> float:
	return maxf(0.0, credits - total_bank_held())


func trigger_risk_beacon(count := 1) -> float:
	var add := mini(RISK_BEACON_MAX - risk_beacons, maxi(1, count))
	if add <= 0:
		return 0.0
	risk_beacons += add
	var bonus := Cards.RISK_BEACON_CREDIT_BONUS * float(add)
	credits += bonus
	credits_accrued += bonus
	release_banked_credits("surge", true)
	return bonus


# The stakes end with the Warden. What is already on its way still lands.
func clear_risk_beacons() -> void:
	risk_beacons = 0


func release_banked_credits(kind: String, force := false) -> float:
	if not credit_bank.has(kind):
		return 0.0
	var avail := float(credit_bank.get(kind, 0.0))
	var threshold := Cards.bank_threshold(kind)
	if avail <= 0.0 or (not force and avail < threshold):
		return 0.0
	credit_bank[kind] = 0.0
	match kind:
		"surge":
			surge_releases += 1
		"elite":
			elite_releases += 1
		"holdout":
			holdout_releases += 1
	return avail


func _accrue(delta: float) -> void:
	var income := delta * income_per_second()
	credits += income
	credits_accrued += income
	var earmark := Cards.bank_earmark(income, not elite.is_empty())
	for bucket in earmark:
		var cap_b := Cards.bank_cap(bucket)
		credit_bank[bucket] = minf(cap_b, float(credit_bank.get(bucket, 0.0)) + float(earmark[bucket]))


func _credit_advance(delta: float, alive_count: int, ball: Vector2, velocity: Vector2, forward: Vector2, home_alive := {}) -> void:
	var room := cap() - alive_count - arrivals.size()
	if room <= 0:
		return
	_accrue(delta)
	if spike and float(credit_bank.get("holdout", 0.0)) >= Cards.HOLDOUT_MIN_BANK:
		release_banked_credits("holdout")
	if _next_pack.is_empty():
		_next_pack = _draw_credit()
	if _next_pack == elite and float(credit_bank.get("elite", 0.0)) >= Cards.ELITE_MIN_BANK:
		release_banked_credits("elite")
	if float(credit_bank.get("surge", 0.0)) >= Cards.SURGE_MIN_BANK:
		release_banked_credits("surge")
	var next_kinds: Array = _next_pack.get("kinds", [])
	if _next_pack.is_empty() or next_kinds.size() > room:
		return
	while room > 0:
		if _next_pack.is_empty():
			_next_pack = _draw_credit()
		if _next_pack.is_empty():
			return
		var kinds: Array = _next_pack.kinds
		var is_elite: bool = _next_pack == elite
		var price := credit_pack_cost(kinds, is_elite)
		if kinds.size() > room or price > spendable_credits():
			return
		if _try_home_reinforce(room, ball, _heading(velocity, forward), home_alive):
			credits -= price
			credits_spent += price
			_arrivals_made += 1
			room -= mini(room, 1)
			return
		var at := spawn_spot(ball, velocity, forward)
		if at == Vector2.INF:
			return
		var first := arrivals.size()
		var queued := _place_pack(at, kinds, ball, is_elite, room)
		if queued == 0:
			return
		var placed := []
		for arrival in arrivals.slice(first):
			placed.append(KIND_NAMES[arrival.kind])
		var spent := credit_pack_cost(placed.slice(0, placed.size() - extras_placed), is_elite)
		credits -= spent
		credits_spent += spent
		packs.append({"id": _next_pack.id, "kinds": placed, "tests": _next_pack.get("tests", "")})
		_last_was_elite = is_elite
		if not is_elite:
			_last_pack_id = _next_pack.id
		_next_pack = {}
		_arrivals_made += 1
		room -= queued


func _draw_credit() -> Dictionary:
	if not elite.is_empty() and elite_arrival > 0:
		if _arrivals_made + 1 == elite_arrival:
			return elite
		if _arrivals_made + 1 > elite_arrival and not _last_was_elite and _rng.randf() < ELITE_REPEAT * scale("elite_rate") * ChallengeDials.stage_mult("mobs.elite_rate", dial_stage):
			return elite
	var choices: Array = authored
	var weights := {}
	if choices.is_empty():
		choices = [{"id": "chaser", "kinds": ["chaser"]}, {"id": "lobber", "kinds": ["lobber"]}]
		var share := reinforcement_weight()
		weights = {"chaser": (1.0 - share) * (1.0 - lobber_share()), "lobber": (1.0 - share) * lobber_share()}
		var open := open_packs()
		for id in open:
			var pack: Dictionary = PACKS[id]
			choices.append({"id": id, "kinds": [pack.controller, pack.punisher], "tests": pack.tests})
			weights[id] = share * (1.0 - ANCIENT_SHARE) * pack_weight(id) / open.size()
		if effective_tier() > 0:
			var ancient := _ancient()
			choices.append({"id": ancient, "kinds": [ancient], "tests": "ancient"})
			weights[ancient] = share * ANCIENT_SHARE
	var pool := choices if authored.is_empty() else choices.filter(func(p: Dictionary) -> bool: return p.id != _last_pack_id)
	if pool.is_empty():
		pool = choices
	var lean := _nemesis_weights(pool) if not authored.is_empty() else {}
	for id in lean:
		weights[id] = lean[id]
	var total := 0.0
	for pack in pool:
		total += Cards.weight(pack.kinds) * float(weights.get(pack.id, 1.0))
	if total <= 0.0:
		return {}
	var pick := _rng.randf() * total
	for pack in pool:
		pick -= Cards.weight(pack.kinds) * float(weights.get(pack.id, 1.0))
		if pick < 0.0:
			return pack
	return pool[-1]


func _place_pack(at: Vector2, kinds: Array, ball: Vector2, is_elite := false, room := 0) -> int:
	extras_placed = 0
	var column := _heavy and not _limited
	if dial_stage > 0:
		kinds = PackMuster.cast(kinds, world, dial_stage, HORDE_PACK.y if column else PackMuster.MAX_PACK)
	var extra := 0 if column else mini(PackPressure.crew_extra(dial_stage), mini(room, PackMuster.MAX_PACK) - kinds.size())
	if extra > 0 and kinds.size() >= 2:
		kinds = kinds.duplicate()
		for _i in extra:
			kinds.append(PackMuster.runner(world))
	else:
		extra = 0
	var queued := 0
	# A horde fills the elite row up with others, and only the row's own, at the far end, are elites.
	var own_elites: Array = elite.get("kinds", [])
	var first_elite := kinds.size() - own_elites.size() if column and is_elite and not all_packs_elite else 0
	var elite_pack := is_elite or all_packs_elite
	var affixed := all_packs_elite or (is_elite and (run_tier() >= RunTier.HARD or world >= DIG_WORLD or normal_affix_active()))
	var heading := (at - ball).normalized() if at.distance_to(ball) > 0.1 else Vector2.RIGHT
	var side := Vector2(-heading.y, heading.x)
	var vignette := Cards.pick_vignette(kinds, _pack_seq)
	var riders := {}
	var owners := {}
	var home_spots := _home_pack_spots(kinds, ball, heading, side, vignette, riders, owners) if _park_map != null and not _forward_homes.is_empty() else {}
	var assigned: Array[Vector2] = []
	for i in kinds.size():
		var kind := KIND_NAMES.find(kinds[i])
		if kind == -1:
			if not unknown_kinds.has(kinds[i]):
				unknown_kinds[kinds[i]] = true
				push_warning("director: pack kind %s is not an enemy; skipped" % kinds[i])
			continue
		if not Roster.built(kinds[i]):
			if not unknown_kinds.has(kinds[i]):
				unknown_kinds[kinds[i]] = true
				push_warning("director: pack kind %s is not built yet; skipped" % kinds[i])
			continue
		var role := Cards.role_of(String(kinds[i]))
		var offset := Cards.pack_slot_offset(role, i, kinds.size(), heading, side, PACK_SPREAD, vignette)
		var spot := _column_spot(at, i, heading, ball, assigned) if column else _contextual_pack_spot(at, offset, kinds[i], ball, side, assigned)
		if kinds[i] == "ballast_heavy":
			spot = rim_spot(spot, ball)
		if _park_map != null:
			if _kind_stopped(kind):
				continue
			if not _forward_homes.is_empty():
				spot = home_spots.get(i, Vector2.INF)
			if spot == Vector2.INF or not _park_safe(spot, ball) or spot.distance_to(ball) < MIN_GAP or not _pack_gap(spot, assigned):
				continue
		var arrival := {"kind": kind, "at": spot, "left": _arrival_s, "pack": _pack_seq,
			"role": role, "vignette": vignette}
		if owners.has(i):
			arrival["home"] = owners[i]
		if elite_pack and i >= first_elite:
			arrival["elite"] = true
		if riders.has(i):
			arrival["rider"] = true
		if affixed and i >= first_elite:
			var serial := _elite_packs_made + i
			if all_packs_elite and not is_elite and kinds[i] == "plated_brute":
				arrival["affix"] = EliteAffixes.IDS[serial % EliteAffixes.IDS.size()]
			else:
				arrival["affix"] = EliteAffixes.for_world(world, serial)
		arrivals.append(arrival)
		assigned.append(spot)
		queued += 1
		if extra > 0 and i >= kinds.size() - extra:
			extras_placed += 1
	if queued > 0:
		_rank_last(queued, ball)
	if _park_map == null or queued > 0:
		_pack_seq += 1
	if affixed and queued > 0:
		_elite_packs_made += 1
	return queued


# The place of number `nth` of a horde's group: deeper by a step each, to and fro, and further aside where it can't stand.
func _column_spot(at: Vector2, nth: int, heading: Vector2, ball: Vector2, assigned: Array[Vector2]) -> Vector2:
	var side := heading.orthogonal()
	var turn := 1.0 if nth % 2 == 0 else -1.0
	for aside: float in [0.5, 1.5, -1.5, 2.5, -2.5]:
		var spot := at + heading * HORDE_STEP_M * nth + side * HORDE_ZIGZAG_M * turn * aside
		if play_rect.has_point(spot) and _pack_gap(spot, assigned) and (_park_map == null or _park_safe(spot, ball)):
			return spot
	return at + heading * HORDE_STEP_M * nth


func rim_spot(spot: Vector2, ball: Vector2) -> Vector2:
	if terrain == null:
		return spot
	var at := Vector3(spot.x, terrain.height(spot.x, spot.y), spot.y)
	for rim in IslandEdge.rims(terrain, at, RIM_SEEK, BallastHeavy.RIM_DROP):
		var post: Vector3 = (rim["at"] as Vector3) - (rim["dir"] as Vector3) * BallastHeavy.post_in(terrain, rim)
		var flat := Vector2(post.x, post.z)
		if play_rect.has_point(flat) and flat.distance_to(ball) >= MIN_GAP:
			return flat
	return spot


# Whether the row's limit keeps the next group waiting.
func yard_full() -> bool:
	if not _limited or _lull >= LULL_S:
		return false
	var there := yard_packs.duplicate()
	for a in arrivals:
		if not there.has(a.get("pack", -1)):
			there.append(a.get("pack", -1))
	return there.size() >= int(beacon_crowd["groups"]) or (not authored.is_empty() and _yard_pool(authored).is_empty())


# Whether the limit counts for a ball at this place.
func limits_at(ball: Vector2) -> bool:
	return beacon_crowd.has("groups") and (charging or (_park_map != null
		and ball.distance_to(_park_map.beacon) <= float(beacon_crowd.get("from_m", 0.0))))


# Whether a machine at `spot` counts for it: those the ball has brought along do too, those it has left standing do not.
func counts_at(kind: String, spot: Vector2, ball: Vector2) -> bool:
	if String(Roster.CHASSIS.get(kind, {}).get("move_class", "")) == "fixed":
		return spot.distance_to(ball) <= FIXED_REACH_M
	return in_yard(spot) or spot.distance_to(ball) <= HOLD_M


func in_yard(spot: Vector2) -> bool:
	return _park_map != null and spot.distance_to(_park_map.beacon) <= YARD_M


# The groups of whose kind none stands in the yard or is on its way. All of them where no limit counts.
func _yard_pool(pool: Array) -> Array:
	if not _limited:
		return pool
	var there := {}
	for seq in yard_packs + arrivals.map(func(a: Dictionary) -> int: return int(a.get("pack", -1))):
		there[_pack_ids.get(seq, "")] = true
	return pool.filter(func(p: Dictionary) -> bool: return not p.is_empty() and not there.has(p["id"]))


# On the side of the beacon that the row keeps free.
func on_free_side(spot: Vector2) -> bool:
	if not beacon_crowd.has("free") or not in_yard(spot):
		return false
	var free: Dictionary = beacon_crowd["free"]
	var way: Vector2 = free["dir"] if free.has("dir") else free["toward"] - _park_map.beacon
	return absf(way.angle_to(spot - _park_map.beacon)) <= deg_to_rad(float(free["open_deg"])) * 0.5


func _authored_arrival(room: int, ball: Vector2, velocity: Vector2, forward: Vector2) -> bool:
	if _next_pack.is_empty() or _yard_pool([_next_pack]).is_empty() or not _comes(_next_pack, 1 if _next_pack == elite else 2):
		_elite_owed = _elite_owed or not _next_pack.is_empty() and _next_pack == elite and _comers(elite) == 0
		_next_pack = _draw_authored()
		if _heavy:
			var other := _draw_authored()
			if Cards.cost(other["kinds"]) > Cards.cost(_next_pack["kinds"]):
				_next_pack = other
	var kinds: Array = _next_pack["kinds"]
	if _heavy and not _limited:
		kinds = _horde_pack(kinds, clampi(room - _leaves_free, HORDE_PACK.x, HORDE_PACK.y))
	if room < kinds.size():
		return false
	var by_then := ball + velocity * ARRIVAL if _bare() else ball
	var at := _horde_spot(by_then, _heading(velocity, forward), kinds.size()) if _heavy and not _limited else spawn_spot(ball, velocity, forward)
	if at == Vector2.INF:
		return true
	var queued := _place_pack(at, kinds, by_then, _next_pack == elite, room)
	if _park_map != null and queued == 0:
		return true
	packs.append({"id": _next_pack["id"], "kinds": kinds.duplicate(), "tests": ""})
	_pack_ids[_pack_seq - 1] = _next_pack["id"]
	_lull = 0.0
	_last_was_elite = _next_pack == elite
	_elite_owed = _elite_owed and not _last_was_elite
	if not _last_was_elite:
		_last_pack_id = _next_pack["id"]
	_next_pack = {}
	_arrivals_made += 1
	return true


# Rows of the park joined until they are as many as a group of a horde, `most` at the most, the heavy ones at the far
# end. The machines of the elite row stand behind all others. Nobody whose camp is broken takes a place.
func _horde_pack(kinds: Array, most: int) -> Array:
	var out := kinds.duplicate() if _next_pack == elite else kinds.filter(_may_come)
	var own_many := out.size()
	var pool := _with_comers(authored)
	var can_fill := func(p: Dictionary) -> bool:
		var row: Array = p["kinds"]
		return row.any(_may_come)
	if not pool.any(can_fill):
		return kinds
	while out.size() < HORDE_PACK.x:
		var row: Array = pool[_rng.randi_range(0, pool.size() - 1)]["kinds"]
		out.append_array(row.filter(_may_come))
	out = out.slice(0, most)
	var own: Array = out.slice(0, own_many) if _next_pack == elite else []
	out = out.slice(own.size())
	out.sort_custom(func(a: String, b: String) -> bool: return Cards.cost([a]) < Cards.cost([b]))
	return out + own


# In the ball's way and a little to one side of it, where all `many` of a group can stand. Where the way ahead has no such
# place, at a wall or a rim, the group comes from another side, and as the last resort with those that find a place. INF
# where nobody can stand.
func _horde_spot(ball: Vector2, heading: Vector2, many: int) -> Vector2:
	_forward_homes = []
	if _shot_pack_due and not _bare():
		var before_shot := _spot_before_a_shot(ball, heading)
		if before_shot != Vector2.INF:
			_shot_pack_due = false
			return before_shot
	var best := Vector2.INF
	var most := 0
	var far := BARE_AHEAD if _bare() else HORDE_AHEAD
	for i in TRIES * 12:
		# The first half looks ahead, wider with each try, the second half all round.
		var share := float(i) / (TRIES * 6)
		var way := heading.rotated(_rng.randf_range(-1.0, 1.0) * (AHEAD_CONE * share if share < 1.0 else PI))
		var beside := way.orthogonal() * _rng.randf_range(HORDE_BESIDE.x, HORDE_BESIDE.y) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var spot := ball + way * _rng.randf_range(far.x, far.y) + beside
		if not play_rect.has_point(spot) or _park_map != null and not _park_safe(spot, ball):
			continue
		var stand := _standing(spot, ball, many)
		if stand > most:
			best = spot
			most = stand
		if stand == many:
			break
	return best


# How many of a group of `many` find a place when its first stands at `at`.
func _standing(at: Vector2, ball: Vector2, many: int) -> int:
	if _park_map == null:
		return many
	var places: Array[Vector2] = []
	for nth in many:
		var spot := _column_spot(at, nth, ball.direction_to(at), ball, places)
		if play_rect.has_point(spot) and _park_safe(spot, ball) and spot.distance_to(ball) >= MIN_GAP and _pack_gap(spot, places):
			places.append(spot)
	return places.size()


# On the way from the ball to the nearest lit mouth ahead of it. The group stands on from here towards the mouth.
func _spot_before_a_shot(ball: Vector2, heading: Vector2) -> Vector2:
	var best := Vector2.INF
	var nearest := SHOT_NEAR_M.y
	if not lit_shots.is_valid():
		return best
	for mouth: Vector2 in lit_shots.call():
		var far := ball.distance_to(mouth)
		if far < SHOT_NEAR_M.x or far > nearest or not facing(heading, mouth - ball, SHOT_CONE):
			continue
		var spot := mouth + mouth.direction_to(ball) * SHOT_BEFORE_M
		if play_rect.has_point(spot) and (_park_map == null or _park_safe(spot, ball)):
			best = spot
			nearest = far
	return best


# How many of the group may come now: not those whose camp the player broke, nor more big machines than the fight takes.
func _comers(pack: Dictionary) -> int:
	var kinds: Array = pack["kinds"] if dial_stage <= 0 else PackMuster.cast(pack["kinds"], world, dial_stage)
	var big_room := 0
	var out := 0
	for kind: String in kinds:
		if not Roster.built(kind) or _park_map != null and _kind_stopped(KIND_NAMES.find(kind)):
			continue
		if is_large(kind):
			big_room += 1
			if big_room > 1 and big_room > int(crowd.get("large_max", 0)) - large_near:
				continue
		out += 1
	return out


func _may_come(kind: String) -> bool:
	var comes := kind if dial_stage <= 0 else PackMuster.stand_in(kind, world, dial_stage)
	return Roster.built(comes) and (_park_map == null or not _kind_stopped(KIND_NAMES.find(comes)))


# Whether so many of the group may come, or all of a smaller one.
func _comes(pack: Dictionary, least: int) -> bool:
	var kinds: Array = pack["kinds"]
	return _comers(pack) >= mini(least, kinds.size())


# The groups that still come as a group. Broken camps leave some with one machine, or none: those wait.
func _with_comers(pool: Array) -> Array:
	for least: int in [2, 1]:
		var some := pool.filter(func(p: Dictionary) -> bool: return _comes(p, least))
		if not some.is_empty():
			return some
	return pool


func _draw_authored() -> Dictionary:
	var elite_due := elite_arrival > 0 and not elite.is_empty() and (_elite_owed or _arrivals_made + 1 == elite_arrival)
	var elite_free := not elite.is_empty() and not _yard_pool([elite]).is_empty() and _comers(elite) > 0
	if elite_free and elite_due:
		return elite
	_elite_owed = _elite_owed or elite_due and _comers(elite) == 0
	if elite_free and elite_arrival > 0 and _arrivals_made + 1 > elite_arrival \
			and not _last_was_elite and _rng.randf() < ELITE_REPEAT * scale("elite_rate") * ChallengeDials.stage_mult("mobs.elite_rate", dial_stage):
		return elite
	var pool := _yard_pool(authored.filter(func(p: Dictionary) -> bool: return p["id"] != _last_pack_id))
	if pool.is_empty():
		pool = _yard_pool(authored)
	if pool.is_empty():
		pool = authored
	pool = _with_comers(pool)
	if _comers(pool[0]) == 0 and not _yard_pool(authored).is_empty():
		pool = _with_comers(_yard_pool(authored))
	var lean := _nemesis_weights(pool)
	if lean.is_empty():
		return pool[_rng.randi_range(0, pool.size() - 1)]
	var total := 0.0
	for pack in pool:
		total += float(lean.get(pack["id"], 1.0))
	var pick := _rng.randf() * total
	for pack in pool:
		pick -= float(lean.get(pack["id"], 1.0))
		if pick < 0.0:
			return pack
	return pool[-1]


func _nemesis_weights(pool: Array) -> Dictionary:
	var lean := {}
	if world < Nemesis.FROM_WORLD:
		return lean
	var class_id := String(build.get("class", ""))
	if Nemesis.of(class_id).is_empty():
		return lean
	for pack in pool:
		if Nemesis.pack_presses(class_id, pack.get("kinds", [])):
			lean[pack["id"]] = Nemesis.PACK_WEIGHT
	return lean


func use_row(row: Dictionary, breath_option := "", tier_reader := Callable()) -> void:
	if tier_reader.is_valid():
		set_run_tier_reader(tier_reader)
	row = RunTier.stage_row(row, run_tier())
	world = int(row.get("world", 1))
	dial_stage = int(row.get("stage", 0))
	_row = {}
	if row.has("unlock_base") and row.has("ancient"):
		_row = {"unlock_base": int(row["unlock_base"]), "ancient": String(row["ancient"])}
	pressure_row = row.get("pressure", {})
	crowd = {}
	if stage_time <= 0.0:
		_timer = FirstGroupRows.seconds(String(row.get("map", "")), FIRST_SPAWN)
	if ChallengeDials.f("mobs.rhythm") <= 0.0:
		rhythm = null
	elif rhythm == null or stage_time <= 0.0:
		rhythm = CrowdRhythm.new(_rng.seed + stage)
	beacon_crowd = BeaconCrowdRows.row(String(row.get("map", "")))
	breath = breath_option
	_read_homes(String(row.get("map", "")))


func _read_homes(map_id: String) -> void:
	homes.clear()
	_home_sites.clear()
	_stopped_kinds.clear()
	_kept_out.clear()
	_forward_homes.clear()
	_home_timers.clear()
	_home_doors.clear()
	_park_map = null
	breathers = []
	_park_graph = null
	_corridors = null
	_graph_path = ""
	var park := _park_for(map_id)
	if park.is_empty():
		return
	var map = park.map
	_park_map = map
	breathers = map.breathers()
	for row in map.park.park_rows:
		_home_sites[row.id] = row
	for row in map.park.home_rows:
		var home: Dictionary = row.duplicate(true)
		home.broken = false
		if dial_stage > 0:
			home.enemy = PackMuster.stand_in(String(home.enemy), world, dial_stage)
		homes.append(home)
		var rein: Dictionary = home.get("reinforce", {})
		_home_timers[home.id] = maxf(1.0, float(rein.get("every_s", 30.0)))
	var graph_path := "res://assets/park/%s/graph.bin" % map_id
	if FileAccess.file_exists(graph_path):
		_graph_path = graph_path
	_corridors = park.corridors


static func read_park(map_id: String) -> Dictionary:
	var path := "res://src/world/park/%s.json" % map_id
	if not map_id.begins_with("park_") or not FileAccess.file_exists(path):
		return {}
	var map = load("res://src/world/park/park_map.gd").new(path)
	if not bool(map.ok):
		return {}
	return _park_of(map)


## Hands the director a park built outside the park folder, under a stage's map name.
static func use_park(map_id: String, map: RefCounted) -> void:
	_parks[map_id] = {"park": _park_of(map)}


static func _park_of(map: RefCounted) -> Dictionary:
	return {"map": map, "corridors": load("res://src/world/event_director.gd").new(0, {}, map, 0.0, Callable())}


static func prepare_park(map_id: String) -> void:
	if _parks.has(map_id) or not map_id.begins_with("park_"):
		return
	load("res://src/world/park/park_schema.gd")._registry()
	load("res://src/world/park/park_recipes.gd").origin("")
	var out := {}
	_parks[map_id] = {"task": WorkerThreadPool.add_task(func(): out.merge(read_park(map_id)), false, "director park " + map_id), "out": out}


static func _park_for(map_id: String) -> Dictionary:
	settle_park(map_id)
	if not _parks.has(map_id):
		_parks[map_id] = {"park": read_park(map_id)}
	return _parks[map_id].park


static func settle_park(map_id: String) -> void:
	if _parks.has(map_id) and _parks[map_id].has("task"):
		WorkerThreadPool.wait_for_task_completion(_parks[map_id].task)
		_parks[map_id] = {"park": _parks[map_id].out, "worker": true}


static func settle_parks() -> void:
	for map_id in _parks.keys():
		settle_park(map_id)


static func release_parks() -> void:
	settle_parks()
	_parks.clear()


var _rib_graph = null
var _rib_zones := {}


func _graph() -> Variant:
	if _park_graph == null and _graph_path != "":
		_park_graph = load("res://src/world/activities.gd").shared_graph(_graph_path)
		_graph_path = ""
	return _park_graph


func off_spine(at: Vector3) -> int:
	var graph = _graph()
	if graph == null or graph.zone_count() == 0:
		return -1
	if not is_same(_rib_graph, graph):
		_rib_graph = graph
		_rib_zones = {}
		for anchor in graph.anchors():
			if not anchor["on_route"]:
				_rib_zones[int(anchor["zone"])] = true
		for row in tagged_off_spine(_park_map.park if _park_map != null else {}):
			_rib_zones[graph.zone_of(graph.nearest(Vector2(float(row["at"][0]), float(row["at"][1]))))] = true
	return 1 if _rib_zones.has(graph.zone_of(graph.nearest(at))) else 0


static func tagged_off_spine(park: Dictionary) -> Array:
	return park.get("park_rows", []).filter(func(row): return row.get("off_spine", false) == true)


const RIB_DETOUR_MAX_M := 300.0
const RIB_LANDMARK_CLEAR_M := 120.0
const RIB_APART_M := 60.0
const RIB_SPAWN_CLEAR_M := 120.0


func rib_cache_spots(count: int, seed: int) -> Array[Vector3]:
	var graph = _graph()
	if graph == null or graph.zone_count() == 0:
		return [] as Array[Vector3]
	var spawn := Vector2.INF
	var park := {}
	if _park_map != null:
		park = _park_map.park
		spawn = Vector2(float(park.spawn.at[0]), float(park.spawn.at[1]))
	return rib_spots(graph, spawn, count, seed, grind_rows(park), rib_detour_max(park))


static func rib_detour_max(park: Dictionary) -> float:
	return float(park.get("rib_detour_m", RIB_DETOUR_MAX_M))


static func grind_rows(park: Dictionary) -> Dictionary:
	var out := {}
	for row in park.get("park_rows", []):
		if String(row.get("element", "")) == "grind_line":
			out[String(row.get("id", ""))] = true
	return out


static func rib_spots(graph, spawn: Vector2, count: int, seed: int, grind := {},
		detour_max := RIB_DETOUR_MAX_M) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var direct: float = graph.d_landmark(spawn) if spawn != Vector2.INF else INF
	var pool := []
	var rest := []
	for anchor in graph.anchors():
		if anchor["on_route"] or not anchor["viable"]:
			continue
		var best := -1
		var best_d := -1.0
		for node in graph.zone_door_nodes(int(anchor["zone"])):
			var d: float = graph.d_spawn_node(node)
			if is_finite(d) and d > best_d and not off_ground(graph, node, grind):
				best_d = d
				best = node
		if best < 0:
			continue
		var land: float = graph.d_landmark_node(best)
		var detour: float = best_d + land - direct
		if detour <= detour_max and land >= RIB_LANDMARK_CLEAR_M:
			pool.append(best)
		else:
			rest.append([detour, best])
	# A park has only a few closed-off rooms: two in the Dam. The ends of its side ways hide a cache as well.
	pool.append_array(_side_ends(graph, pool, grind, direct, detour_max))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	while out.size() < count and not pool.is_empty():
		out.append(graph.position(pool.pop_at(rng.randi_range(0, pool.size() - 1))))
	rest.sort_custom(func(a, b): return a[0] < b[0])
	for r in rest:
		if out.size() >= count:
			break
		out.append(graph.position(r[1]))
	return out


static func _side_ends(graph: ParkGraph, rooms: Array, grind: Dictionary, direct: float, detour_max: float) -> Array[int]:
	var out: Array[int] = []
	for node in SideEnds.of(graph):
		var land := graph.d_landmark_node(node)
		var at := graph.position(node)
		var beside := func(room: int) -> bool: return graph.position(room).distance_to(at) < RIB_APART_M
		if graph.d_spawn_node(node) + land - direct <= detour_max and land >= RIB_LANDMARK_CLEAR_M \
				and graph.d_spawn_node(node) >= RIB_SPAWN_CLEAR_M and not off_ground(graph, node, grind) and not rooms.any(beside):
			out.append(node)
	return out


static func off_ground(graph, node: int, grind: Dictionary) -> bool:
	return "line" in graph.flag_names(node) or grind.has(graph.node_row(node))


# Keep the planned site slots for formation selection. The warning and delivery
# share the physical exit, even when the player moves during the countdown.
## The camps whose crews were called since the last question, and the seconds until the last of each is out.
func warn_home_crews() -> Dictionary:
	var waves := {}
	var out_s := {}
	for a in arrivals:
		if not a.has("home") or a.has("exit") or not _home_doors.has(a.home):
			continue
		var door: Dictionary = _home_doors[a.home]
		var slot := int(waves.get(a.home, 0))
		a.exit = door.at
		a.forward = door.dir
		a.left += slot * EXIT_INTERVAL
		waves[a.home] = slot + 1
		out_s[a.home] = maxf(float(out_s.get(a.home, 0.0)), float(a.left))
	return out_s


func set_home_doors(doors: Dictionary) -> void:
	_home_doors = doors.duplicate(true)


func set_home_smoke(smoke_map: Dictionary) -> void:
	set_meta("home_smoke", smoke_map.duplicate(true))


func set_home_timer(id: String, seconds: float) -> void:
	_home_timers[id] = seconds


func home_timer_ids() -> Array:
	return _home_timers.keys()


func home_reinforce_now(room: int, ball: Vector2, heading: Vector2, home_alive: Dictionary) -> bool:
	return _try_home_reinforce(room, ball, heading, home_alive)


func home_post(home: Dictionary) -> Dictionary:
	if home.has("post") and home["post"] is Dictionary:
		var post: Dictionary = home["post"]
		var at_arr: Array = post.get("at", [0.0, 0.0])
		return {"at": Vector2(float(at_arr[0]), float(at_arr[1])),
			"yaw_deg": float(post.get("yaw_deg", 0.0)), "has_post": true}
	var site: Dictionary = _home_sites.get(home.get("site", ""), {})
	if site.is_empty():
		return {"at": Vector2.ZERO, "yaw_deg": 0.0, "has_post": false}
	var at_arr: Array = site.get("at", [0.0, 0.0])
	return {"at": Vector2(float(at_arr[0]), float(at_arr[1])),
		"yaw_deg": float(site.get("yaw_deg", 0.0)), "has_post": false}


func home_row(id: String) -> Dictionary:
	for home in homes:
		if home.id == id:
			var copy: Dictionary = home.duplicate(true)
			var post := home_post(home)
			copy["at"] = post["at"]
			copy["yaw_deg"] = post["yaw_deg"]
			copy["has_post"] = post["has_post"]
			return copy
	return {}


func home_live(id: String) -> bool:
	for home in homes:
		if home.id == id:
			return not home.broken and not home.dormant
	return false


func live_homes() -> Array:
	var out := []
	var smoke_map: Dictionary = get_meta("home_smoke", {})
	for home in homes:
		if not home.broken and not home.dormant:
			var post := home_post(home)
			out.append({"id": home.id, "at": post["at"], "yaw_deg": post["yaw_deg"],
				"has_post": post["has_post"], "enemy": home.enemy, "site": home.site,
				"smoke_at": smoke_map.get(home.id, Vector3.INF),
				"break": home.get("break", {}), "reinforce": home.get("reinforce", {})})
	return out


func break_home(id: String) -> bool:
	for home in homes:
		if home.id != id or home.broken:
			continue
		home.broken = true
		_home_timers.erase(id)
		if home.stops_kind:
			_stopped_kinds[home.enemy] = true
		for i in range(arrivals.size() - 1, -1, -1):
			var arrival := arrivals[i]
			if arrival.get("home", "") == id or _kind_stopped(arrival.kind):
				arrivals.remove_at(i)
		return true
	return false


func activate_home(id: String) -> bool:
	for home in homes:
		if home.id == id and not home.broken:
			home.dormant = false
			var rein: Dictionary = home.get("reinforce", {})
			_home_timers[id] = maxf(1.0, float(rein.get("every_s", 30.0)))
			return true
	return false


func _pending_from_home(id: String) -> int:
	var n := 0
	for arrival in arrivals:
		if String(arrival.get("home", "")) == id:
			n += 1
	return n


func _tick_home_timers(delta: float, ball: Vector2, heading: Vector2) -> void:
	var visible := _window_homes(ball, heading)
	var cur_tier := effective_tier()
	for home in visible:
		var rein: Dictionary = home.get("reinforce", {})
		if rein.is_empty():
			continue
		if cur_tier < int(rein.get("from_tier", 0)):
			continue
		var id := String(home.id)
		var left := float(_home_timers.get(id, float(rein.get("every_s", 30.0))))
		_home_timers[id] = maxf(0.0, left - delta)


func _try_home_reinforce(room: int, ball: Vector2, heading: Vector2, home_alive: Dictionary) -> bool:
	if _park_map == null or room <= 0:
		return false
	var visible := _window_homes(ball, heading)
	if visible.is_empty():
		return false
	var cur_tier := effective_tier()
	for home in visible:
		var id := String(home.id)
		var rein: Dictionary = home.get("reinforce", {})
		if rein.is_empty() or cur_tier < int(rein.get("from_tier", 0)):
			continue
		if float(_home_timers.get(id, 1.0)) > 0.0:
			continue
		var kind_name := String(home.enemy)
		var kind := KIND_NAMES.find(kind_name)
		if kind == -1 or not Roster.built(kind_name) or _kind_stopped(kind):
			continue
		var max_alive := int(rein.get("max_alive", 0))
		var living := int(home_alive.get(id, 0)) + _pending_from_home(id)
		if living >= max_alive:
			continue
		var door_info: Dictionary = _home_doors.get(id, {})
		var spot: Vector2 = door_info.get("at", home_post(home)["at"])
		var out_dir: Vector2 = door_info.get("dir", Vector2.DOWN)
		if not play_rect.has_point(spot) or spot.distance_to(ball) < MIN_GAP or spot.distance_to(ball) > HOLD_M or not _clear_of_crews(spot):
			continue
		var want := 2 if (not authored.is_empty() and cur_tier >= 2) else 1
		var count := mini(mini(room, max_alive - living), 1 if is_large(kind_name) else want)
		var side := Vector2(-out_dir.y, out_dir.x)
		var queued := 0
		for i in count:
			var offset := side * (PACK_SPREAD * 0.55 * (float(i) - float(count - 1) * 0.5)) + out_dir * 0.6
			var at := spot + offset
			if not play_rect.has_point(at) or at.distance_to(ball) < MIN_GAP:
				at = spot
			arrivals.append({"kind": kind, "at": at, "left": _arrival_s, "pack": _pack_seq,
				"home": id, "role": Cards.role_of(kind_name), "vignette": "camp_door"})
			queued += 1
		if queued > 0:
			_rank_last(queued, ball)
			_pack_seq += 1
			_home_timers[id] = maxf(1.0, float(rein.get("every_s", 30.0)))
			_arrivals_made += 1
			return true
	return false


# No crew comes while anybody holds them back, each under its own name: a Warden's fight, the ride home.
func hold_crews(by: String, held: bool) -> void:
	if held:
		_held_by[by] = true
	else:
		_held_by.erase(by)
	paused = not _held_by.is_empty()


# While `out` holds no new machine of this kind arrives.
func keep_out(kind_name: String, out: bool) -> void:
	if out:
		_kept_out[kind_name] = true
	else:
		_kept_out.erase(kind_name)


func _kind_stopped(kind: int) -> bool:
	return _stopped_kinds.has(KIND_NAMES[kind]) or _kept_out.has(KIND_NAMES[kind]) or _too_large(KIND_NAMES[kind])


# A Warden's limit on its crowd counts from the approach on, or the ball would find the crowd already there. It
# outlasts the Warden, until the next stage.
func near_warden(spec: Dictionary, off_m: float) -> void:
	if spec.has("crowd") and off_m <= CROWD_M:
		crowd = spec["crowd"]


func is_large(kind_name: String) -> bool:
	return kind_name in crowd.get("large", [])


func _too_large(kind_name: String) -> bool:
	if not is_large(kind_name):
		return false
	var coming := arrivals.filter(func(a): return is_large(KIND_NAMES[a["kind"]])).size()
	return large_near + coming >= int(crowd.get("large_max", 0))


func _home_at(home: Dictionary) -> Vector2:
	var at: Array = _home_sites[home.site].at
	return Vector2(float(at[0]), float(at[1]))


func _ahead(at: Vector2, ball: Vector2) -> bool:
	var graph = _graph()
	if graph == null:
		return false
	var ahead: float = graph.d_landmark(ball) - graph.d_landmark(at)
	return is_finite(ahead) and ahead >= HOME_WINDOW.x and ahead <= HOME_WINDOW.y


# `_ahead` measures along the roads, so a home far off to the side counts as ahead too. A pack sent
# there is removed as it lands (LEAVE_M): the home must also be close in a straight line.
func _window_homes(ball: Vector2, heading := Vector2.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for home in homes:
		if home.broken or home.dormant or _stopped_kinds.has(home.enemy):
			continue
		var at := _home_at(home)
		if _ahead(at, ball) and at.distance_to(ball) <= HOLD_M and facing(heading, at - ball, HOME_CONE):
			out.append(home)
	return out


static func facing(heading: Vector2, to: Vector2, cone: float) -> bool:
	return heading == Vector2.ZERO or to == Vector2.ZERO or absf(heading.angle_to(to)) <= cone


# Every spot a group may be sent to on these lines, in their order.
static func spots_ahead(lines: Array, ball: Vector2, heading: Vector2) -> Array[Vector2]:
	var ahead: Array[Vector2] = []
	for line: Array in lines:
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			var long := a.distance_to(b)
			# Every spot of this piece is nearer or further than a group may be.
			var gap := Geometry2D.get_closest_point_to_segment(ball, a, b).distance_to(ball)
			if gap > LINE_AHEAD.y + 0.1 or maxf(a.distance_to(ball), b.distance_to(ball)) < LINE_AHEAD.x - 0.1:
				continue
			var steps := maxi(1, int(long / LINE_STEP))
			for k in steps:
				var p := a.lerp(b, float(k + 1) / steps)
				var d := p.distance_to(ball)
				if d >= LINE_AHEAD.x and d <= LINE_AHEAD.y and facing(heading, p - ball, AHEAD_CONE):
					ahead.append(p)
	return ahead


func _line_spot(ball: Vector2, heading: Vector2) -> Vector2:
	var ahead := spots_ahead(_corridors.pilot_lines(), ball, heading)
	if ahead.is_empty():
		return Vector2.INF
	var high := Vector2.INF
	for _i in TRIES:
		var k := _rng.randi_range(0, ahead.size() - 1)
		var along := heading if heading != Vector2.ZERO else (ahead[k] - ball).normalized()
		var side := Vector2(-along.y, along.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var spot: Vector2 = ahead[k] + side * _rng.randf_range(LINE_SIDE.x, LINE_SIDE.y)
		if play_rect.has_point(spot) and spot.distance_to(ball) >= MIN_GAP and _park_safe(spot, ball):
			if not _out_of_reach(spot, ball):
				return spot
			if high == Vector2.INF:
				high = spot
	return high


func _contextual_pack_spot(at: Vector2, offset: Vector2, kind_name: String, ball: Vector2,
		side: Vector2, assigned: Array[Vector2]) -> Vector2:
	var spot := at + offset
	spot.x = clampf(spot.x, play_rect.position.x, play_rect.end.x)
	spot.y = clampf(spot.y, play_rect.position.y, play_rect.end.y)
	if terrain == null or not Cards.role_prefers_high_ground(kind_name):
		return spot
	# Overlook and wing roles probe short lateral shifts and take the highest flat-topped perch.
	var best := spot
	var best_h := float(terrain.height(spot.x, spot.y)) if _spot_supported(spot, MAX_OVERLOOK_SLOPE_M) else -INF
	for shift: float in [-PACK_SPREAD * 1.15, PACK_SPREAD * 1.15, -PACK_SPREAD * 2.2, PACK_SPREAD * 2.2]:
		var probe: Vector2 = at + offset + side * shift
		probe.x = clampf(probe.x, play_rect.position.x, play_rect.end.x)
		probe.y = clampf(probe.y, play_rect.position.y, play_rect.end.y)
		if probe.distance_to(ball) < MIN_GAP or not _pack_gap(probe, assigned) or (_park_map != null and not _park_safe(probe, ball)):
			continue
		if not _spot_supported(probe, MAX_OVERLOOK_SLOPE_M):
			continue
		var h := float(terrain.height(probe.x, probe.y))
		if h > best_h:
			best_h = h
			best = probe
	return best


func _home_pack_spots(kinds: Array, ball: Vector2, heading: Vector2, side: Vector2,
		vignette := "anchor_ambush", riders := {}, owners := {}) -> Dictionary:
	var spots := {}
	var assigned: Array[Vector2] = []
	var crew_home := {}
	for home in _forward_homes:
		var indices: Array[int] = []
		for i in kinds.size():
			var kind := KIND_NAMES.find(kinds[i])
			if not spots.has(i) and kinds[i] == home.enemy and kind >= 0 and Roster.built(kinds[i]) and not _kind_stopped(kind):
				indices.append(i)
		if indices.is_empty():
			continue
		var site: Dictionary = _home_sites[home.site]
		var half: Vector2 = _park_map.footprint_half_extents(site)
		var group := {}
		for attempt in TRIES * 4:
			var offset := Vector2.ZERO if attempt == 0 else Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y))
			var anchor := _home_at(home) + offset.rotated(-deg_to_rad(float(site.yaw_deg)))
			var occupied := assigned.duplicate()
			group.clear()
			for i in indices:
				var spot := anchor + side * PACK_SPREAD * (i - (kinds.size() - 1) * 0.5)
				if not _home_point_safe(site, spot, ball, occupied):
					break
				group[i] = spot
				occupied.append(spot)
			if group.size() == indices.size():
				break
		if group.size() == indices.size():
			for i in indices:
				spots[i] = group[i]
				owners[i] = String(home.id)
				assigned.append(group[i])
		else:
			for i in indices:
				var offset := Cards.pack_slot_offset(Cards.role_of(String(kinds[i])), i, kinds.size(), heading, side, PACK_SPREAD, vignette)
				var spot := _home_spot(home, ball, offset, assigned)
				if spot == Vector2.INF:
					var flat := side * PACK_SPREAD * (i - (kinds.size() - 1) * 0.5)
					spot = _home_spot(home, ball, flat, assigned)
				if spot != Vector2.INF:
					spots[i] = spot
					owners[i] = String(home.id)
					assigned.append(spot)
		if crew_home.is_empty() and indices.any(func(i: int) -> bool: return spots.has(i)):
			crew_home = home
	var housed_crew := not crew_home.is_empty()
	if not housed_crew:
		crew_home = _forward_homes[0]
	var housed := {}
	for home in _forward_homes:
		housed[home.enemy] = true
	for i in kinds.size():
		var kind := KIND_NAMES.find(kinds[i])
		if spots.has(i) or housed.has(kinds[i]) or kind < 0 or not Roster.built(kinds[i]) or _kind_stopped(kind):
			continue
		var offset := Cards.pack_slot_offset(Cards.role_of(String(kinds[i])), i, kinds.size(), heading, side, PACK_SPREAD, vignette)
		var spot := _home_spot(crew_home, ball, offset, assigned)
		if spot == Vector2.INF:
			var flat := side * PACK_SPREAD * (i - (kinds.size() - 1) * 0.5)
			spot = _home_spot(crew_home, ball, flat, assigned)
		if spot != Vector2.INF:
			spots[i] = spot
			owners[i] = String(crew_home.id)
			assigned.append(spot)
			if housed_crew:
				riders[i] = true
	return spots


func _pack_gap(spot: Vector2, assigned: Array[Vector2]) -> bool:
	for other in assigned:
		if spot.distance_to(other) < PACK_SPREAD - 0.0001:
			return false
	return true


func _home_point_safe(site: Dictionary, spot: Vector2, ball: Vector2, assigned: Array[Vector2]) -> bool:
	return play_rect.has_point(spot) and _park_map.footprint_contains(site, spot) and _ahead(spot, ball) \
		and spot.distance_to(ball) >= MIN_GAP and spot.distance_to(ball) <= HOLD_M and _park_safe(spot, ball) and _pack_gap(spot, assigned)


func _home_spot(home: Dictionary, ball: Vector2, preferred := Vector2.ZERO, assigned: Array[Vector2] = []) -> Vector2:
	var site: Dictionary = _home_sites[home.site]
	var half: Vector2 = _park_map.footprint_half_extents(site)
	for i in TRIES * 4:
		var offset := Vector2.ZERO if i == 0 else Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y))
		var spot := _home_at(home) + preferred + offset.rotated(-deg_to_rad(float(site.yaw_deg)))
		if _home_point_safe(site, spot, ball, assigned):
			return spot
	return Vector2.INF


func _breathe(delta: float, ball: Vector2, heading := Vector2.ZERO) -> bool:
	var id := breather_at(ball)
	if id == "" or float(breath_used.get(id, 0.0)) >= BREATH_S:
		return false
	if _park_map != null and not _window_homes(ball, heading).is_empty():
		return false
	breath_used[id] = float(breath_used.get(id, 0.0)) + delta
	return true


func breather_at(p: Vector2) -> String:
	for b in breathers:
		if p.distance_to(b["at"]) <= float(b["radius_m"]):
			return String(b["id"])
	return ""


func in_breather(p: Vector2) -> bool:
	return breather_at(p) != ""


func _over_sky(spot: Vector2) -> bool:
	return _park_map != null and terrain != null and float(terrain.height(spot.x, spot.y)) < _park_map.sky_below()


# A place round the beacon, as near as the row says and on any side but the free one: a ball that stays to fill it
# comes past, wherever it is now.
func _yard_spot(ball: Vector2) -> Vector2:
	var far: Vector2 = beacon_crowd["start_m"]
	_forward_homes = []
	for _i in TRIES * 4:
		var spot: Vector2 = _park_map.beacon + Vector2.RIGHT.rotated(_rng.randf_range(-PI, PI)) * _rng.randf_range(far.x, far.y)
		if spot.distance_to(ball) >= MIN_GAP + PACK_SPREAD and _park_safe(spot, ball):
			return spot
	return Vector2.INF


# A machine walks towards the ball. From the top of a wall it would step over the edge and drop past the player's head,
# and a pit on the way swallows it.
func _over_a_wall(spot: Vector2, ball: Vector2) -> bool:
	if terrain == null:
		return false
	var sky := float(_park_map.sky_below())
	var steps := ceili(spot.distance_to(ball) / WALL_STEP_M)
	var way := PackedFloat32Array()
	var top := -INF
	for i in steps + 1:
		var h := _ground(spot.lerp(ball, float(i) / steps))
		# Machines stop at the edge of the sky.
		if h < sky:
			return false
		# From any of the last WALL_STEPS: a ridge 4 m wide must not fall between two looks.
		if top - h > FALL_MOST_M:
			for back in range(maxi(0, i - WALL_STEPS), i):
				if way[back] - h > FALL_MOST_M:
					return true
		var _full := way.append(h)
		top = maxf(top, h)
	return false


func _park_safe(spot: Vector2, ball: Vector2) -> bool:
	if not _clear_of_crews(spot) or in_breather(spot) or _over_sky(spot) or on_free_side(spot):
		return false
	@warning_ignore("unsafe_method_access")
	var on_a_line: bool = _corridors.on_a_line(spot)
	return not on_a_line and not _over_a_wall(spot, ball)


func scale(key: String) -> float:
	var breath_row: Dictionary = BREATH.get(breath, BREATH_NORMAL)
	var mult := float(pressure_row.get(key, 1.0)) * float(breath_row.get(key, 1.0))
	return mult if _dev_scales.is_empty() else mult * dev_scale(key)


# The sandbox's own factor on top of the park's. With none set, scale() answers as it always did.
func set_dev_scale(key: String, value: float) -> void:
	if value == 1.0:
		_dev_scales.erase(key)
	else:
		_dev_scales[key] = value


func dev_scale(key: String) -> float:
	return float(_dev_scales.get(key, 1.0))


# Sets the park's pressure clock. A jump up is told once, as the step it lands on, not once per step passed.
func set_clock(seconds: float) -> void:
	stage_time = maxf(0.0, seconds)
	_rises.clear()
	var now := effective_tier()
	if now > _last_tier:
		_rises.append(now)
	_last_tier = now
	_timer = minf(_timer, interval())


func _unlock_base() -> int:
	if not _row.is_empty():
		return _row["unlock_base"]
	return UNLOCK_BASE[stage_now() - 1]


func _ancient() -> String:
	if not _row.is_empty():
		return _row["ancient"]
	return FAMILY_ANCIENT[stage_now() - 1]


func stage_now() -> int:
	if stage > 0:
		return clampi(stage, 1, 3)
	if threat <= 1.1:
		return 1
	return 2 if threat <= 1.6 else 3


func past_break_ticks() -> int:
	return int(_spike_time / TIER_SECONDS) + 1 if spike else 0


func reinforcement_weight() -> float:
	var ticks := effective_tier()
	if ticks <= 0:
		return 0.0
	return clampf(PACK_PER_TICK * scale("pack_scale") * ChallengeDials.stage_mult("mobs.pack_scale", dial_stage) * ticks + PAST_BREAK_STEP * past_break_ticks(), 0.0, PACK_MAX)


func unlocked_counters() -> Array:
	var n := clampi(_unlock_base() + UNLOCK_PER_TICK * effective_tier(), 0, COUNTERS.size())
	return COUNTERS.slice(0, n)


func open_packs() -> Array:
	var unlocked := unlocked_counters()
	var out := []
	for id in PACKS:
		var row: Dictionary = PACKS[id]
		var ok := true
		for role in ["controller", "punisher"]:
			var kind: String = row[role]
			ok = ok and (not kind in COUNTERS or kind in unlocked)
		if ok:
			out.append(id)
	return out


func build_axes() -> Dictionary:
	var axes := {}
	var habits: Dictionary = build.get("habits", {})
	for habit in habits:
		for axis in HABIT_AXES.get(habit, []):
			axes[axis] = float(axes.get(axis, 0.0)) + float(habits[habit])
	var class_axis: String = CLASS_AXIS.get(String(build.get("class", "")), "")
	if class_axis != "":
		axes[class_axis] = float(axes.get(class_axis, 0.0)) + CLASS_AXIS_SHARE
	for tag in build.get("branch_tags", []):
		for axis in TAG_AXES.get(String(tag), [String(tag)]):
			axes[axis] = float(axes.get(axis, 0.0)) + CLASS_AXIS_SHARE
	var top := 0.0
	for axis in axes:
		top = maxf(top, float(axes[axis]))
	if top > 0.0:
		for axis in axes:
			axes[axis] = float(axes[axis]) / top
	return axes


func pack_weight(id: String, axes := build_axes()) -> float:
	return 1.0 + BUILD_TILT * float(axes.get(PACKS[id]["tests"], 0.0))


func compose() -> Array:
	var open := open_packs()
	if open.is_empty() and effective_tier() <= 0:
		return []
	if open.is_empty() or _rng.randf() < ANCIENT_SHARE:
		var ancient: String = _ancient()
		packs.append({"id": ancient, "kinds": [ancient], "tests": "ancient"})
		return [ancient]
	var axes := build_axes()
	var total := 0.0
	for id in open:
		total += pack_weight(id, axes)
	var pick := _rng.randf() * total
	var chosen: String = open[-1]
	for id: String in open:
		pick -= pack_weight(id, axes)
		if pick <= 0.0:
			chosen = id
			break
	var row: Dictionary = PACKS[chosen]
	var kinds := [row["controller"], row["punisher"]]
	packs.append({"id": chosen, "kinds": kinds, "tests": row["tests"],
		"vignette": Cards.pick_vignette(kinds, _pack_seq)})
	return kinds


static func _heading(velocity: Vector2, forward: Vector2) -> Vector2:
	return velocity.normalized() if velocity.length() > SLOW else forward.normalized()


func spawn_spot(ball: Vector2, velocity: Vector2, forward: Vector2) -> Vector2:
	var heading := _heading(velocity, forward)
	if charging and beacon_crowd.has("start_m"):
		var by_beacon := _yard_spot(ball)
		if by_beacon != Vector2.INF:
			return by_beacon
	if _park_map != null:
		_forward_homes = _window_homes(ball, heading)
		if not _forward_homes.is_empty():
			for home in _forward_homes:
				var at := _home_spot(home, ball)
				if at != Vector2.INF:
					return at
			return Vector2.INF
	var ahead := _one_side or _rng.randf() < AHEAD_SHARE or _park_map != null and velocity.length() >= ROLLING_MS
	var high := Vector2.INF
	if ahead and _park_map != null and _corridors != null:
		var by_line := _line_spot(ball, heading)
		if by_line != Vector2.INF and not _out_of_reach(by_line, ball):
			return by_line
		high = by_line
	# A ball that looks at the free side, at a wall or at a crew has nowhere ahead for a group: it comes from another side then.
	for i in TRIES * (4 if _park_map != null else 1):
		if i == TRIES:
			if _one_side and high != Vector2.INF:
				return high
			ahead = false
		var angle: float
		var dist: float
		if ahead:
			angle = _rng.randf_range(-AHEAD_CONE, AHEAD_CONE)
			dist = _rng.randf_range(AHEAD_RANGE.x, AHEAD_RANGE.y)
		else:
			angle = _rng.randf_range(AHEAD_CONE, PI) * (1.0 if _rng.randf() < 0.5 else -1.0)
			dist = _rng.randf_range(FLANK_RANGE.x, FLANK_RANGE.y)
		var spot := ball + heading.rotated(angle) * dist
		spot.x = clampf(spot.x, play_rect.position.x, play_rect.end.x)
		spot.y = clampf(spot.y, play_rect.position.y, play_rect.end.y)
		if high != Vector2.INF and _out_of_reach(spot, ball):
			continue
		if spot.distance_to(ball) >= MIN_GAP and (_park_map == null or _park_safe(spot, ball)):
			if not _out_of_reach(spot, ball):
				return spot
			high = spot
	return high


func _out_of_reach(spot: Vector2, ball: Vector2) -> bool:
	return _park_map != null and terrain != null and _ground(spot) - _ground(ball) > CLIMB_MOST_M


func _ground(p: Vector2) -> float:
	return float(terrain.height(p.x, p.y))
