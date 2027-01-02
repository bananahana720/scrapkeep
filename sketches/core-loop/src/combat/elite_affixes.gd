extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const EliteMaterials := preload("res://src/combat/elite_attachment_materials.gd")
const WordBudget := preload("res://src/core/word_budget.gd")

const FLASH_ALPHA_SHARE := 0.35
const FLASH_SPIKE_SHARE := 0.30
const RIGS := "affix_rig"
# The machine that says its name keeps it until another warning one is this much nearer to the ball.
const NAME_KEEP_M := 3.0
# Only rotating drill tools may turn; bolted attachments stay fixed to the hull.
const SPIN_AFFIXES := ["burrow_ambush"]
# Real roof mount Y in unscaled visual_root space (feet sit at -half_height on MachineBody rigs).
# Audited across all 32 Director enemy kinds; missing kinds fall back to half_height.
const MACHINE_MOUNT_Y := {
	# World 1
	"chaser": 0.52,
	"lobber": 1.10,
	"mag_trapper": 2.25,
	"bola_thrower": 1.95,
	"hooker": 1.52,
	"netcaster": 2.52,
	"deflector": 1.82,
	"winch_drone": 1.86,
	"gyro_jammer": 1.85,
	"swatter": 1.54,
	"catch_trap": 1.20,
	"swarm_remnant": 0.06,
	"linker": 1.52,
	"splitter": 1.54,
	"foreman": 3.60,
	"dispatcher": 0.95,
	"jolt_layer": 2.40,
	"boom_tender": 1.55,
	# World 2
	"drill_crew": 0.50,
	"tail_loader": 0.62,
	"powder_car": 0.75,
	"toller": 2.9,
	"pourer": 1.9,
	"burrower": 2.05,
	"prop_crew": 3.40,
	"lamp_swarm": 2.35,
	"ramp_flipper": 0.20,
	"plated_brute": 1.18,
	"pit_jaw": -0.95,
	# World 3
	"line_cutter": 0.68,
	"anchor_crew": 3.09,
	"kite_drone": 1.42,
	"ballast_heavy": 0.66,
	"gap_net": 3.02,
}
# Kinds whose bolted attachment rides on a moving body bone instead of the static hull.
const MOUNT_BONE := {
	"ramp_flipper": "RampPlate",
	"anchor_crew": "AnchorMast",
	"gap_net": "NetMast",
}


static func reset_for_tests() -> void:
	EliteMaterials.reset_for_tests()


static func _spike(rest: float, peak: float, flash_guarded: bool) -> float:
	return lerpf(rest, peak, FLASH_SPIKE_SHARE) if flash_guarded else peak


static func _alpha(value: float, flash_guarded: bool) -> float:
	return value * FLASH_ALPHA_SHARE if flash_guarded else value

const IDS := ["stamp", "rail", "rearblast"]
const BIOME_AFFIXES := {
	1: ["slag_wake", "arc_fence", "pressure_surge"],
	2: ["cave_tremor", "burrow_ambush", "rubble_shell"],
	3: ["verb_brace", "wind_shear", "line_snare"],
}
const PLATED := "plated"
const RANGE_M := 18.0
# A way out goes on this far behind the edge: as far as the middle of a ball stays off a corner, 1.41 of its radius.
const CLEAR_M := 1.45
# The ways out that a ring may leave, as turns from the way back, the first that is open. Out of a corner one goes along a
# wall and past the machine, before the one straight at it.
const LEAN_WAYS: Array[float] = [0.0, -PI * 0.5, PI * 0.5, -PI * 0.25, PI * 0.25, -PI * 0.75, PI * 0.75, PI]
const ASIDE_WAYS: Array[float] = [PI * 0.5, -PI * 0.5, 0.0, PI * 0.25, -PI * 0.25, PI * 0.75, -PI * 0.75, PI]
# From this speed on the way out lies ahead of the ball, or as near to its roll as one is open: it can't turn back in time.
const ROLLS_MPS := 2.0
const ROLL_WAYS: Array[float] = [0.0, PI * 0.25, -PI * 0.25, PI * 0.5, -PI * 0.5, PI * 0.75, -PI * 0.75, PI]
# A way out that rises by more than this for each metre is a climb: from its brakes a ball is not up it in time.
const CLIMB := 0.05
# So long it takes to see a mark.
const SEEN_S := 0.35
# A way that ends nearer than this to the middle of the machine leads into its body.
const BODY_M := 3.0
const BALL_M := 1.0
const NORMAL_MIN_STAGE := 2
const NORMAL_MIN_TIME := 45.0
const ROWS := {
	"stamp": {"name": "Target-stamp Fast Plated Brute", "behaviour": "target_stamp", "stat": "walk_speed",
		"stats": {"walk_speed": [3.8, 4.4, 5.0]}, "cap": 5.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "klaxon",
		"radius": 2.8, "lean": 0.5, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.COBALT,
		"biome": 1, "shape_carrier": "anvil_bar", "glyph": "square", "caption": "Stamp", "caption_px": WordBudget.CAPTION_MIN_PX},
	"rail": {"name": "Rail-strike Quick-rest Plated Brute", "behaviour": "rail_strike", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.4, 2.1, 1.8]}, "cap": 2.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.7, "mechanic_tag": "build_riser",
		"length": 14.0, "width": 2.4, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.BRASS,
		"biome": 1, "shape_carrier": "twin_rail", "glyph": "arrow", "caption": "Rail", "caption_px": WordBudget.CAPTION_MIN_PX},
	"rearblast": {"name": "Rear-blast Heavy-shove Plated Brute", "behaviour": "rear_blast", "stat": "slam_shove",
		"stats": {"slam_shove": [11.0, 13.0, 15.0]}, "cap": 15.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.9, "mechanic_tag": "shatter",
		"radius": 4.0, "offset": 5.0, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.COPPER,
		"biome": 1, "shape_carrier": "blast_fan", "glyph": "wedge", "caption": "Blast", "caption_px": WordBudget.CAPTION_MIN_PX},
	"arc_fence": {"name": "Arc-fence Spillway Elite", "behaviour": "arc_fence", "stat": "walk_speed",
		"stats": {"walk_speed": [3.6, 4.0, 4.4]}, "cap": 4.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.75, "mechanic_tag": "zap_hum",
		"length": 12.0, "width": 2.6, "lean": 0.5, "reach": 2.4, "damage": 10.0, "spatial": true, "cue_color": Palette.ARC,
		"biome": 1, "shape_carrier": "dipole_pylon", "glyph": "bolt", "caption": "Arc Fence", "caption_px": WordBudget.CAPTION_MIN_PX},
	"slag_wake": {"name": "Slag-wake Spillway Elite", "behaviour": "slag_wake", "stat": "slam_shove",
		"stats": {"slam_shove": [10.5, 12.0, 13.5]}, "cap": 13.5,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "chunk_low",
		"radius": 3.6, "aside": 0.6, "reach": 2.2, "damage": 10.0, "spatial": true, "cue_color": Palette.AMBER,
		"biome": 1, "shape_carrier": "spout_crescent", "glyph": "crescent", "caption": "Slag Wake", "caption_px": WordBudget.CAPTION_MIN_PX},
	"pressure_surge": {"name": "Pressure-surge Spillway Elite", "behaviour": "pressure_surge", "stat": "walk_speed",
		"stats": {"walk_speed": [3.9, 4.5, 5.1]}, "cap": 5.1,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "boiler_burst",
		"radius": 4.4, "lean": 0.65, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.APRICOT,
		"biome": 1, "shape_carrier": "valve_ring", "glyph": "ring", "caption": "Surge", "caption_px": WordBudget.CAPTION_MIN_PX},
	"cave_tremor": {"name": "Cave-tremor Dig Elite", "behaviour": "cave_tremor", "stat": "slam_shove",
		"stats": {"slam_shove": [11.5, 13.5, 15.5]}, "cap": 15.5,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.85, "mechanic_tag": "rockfall_boom",
		"radius": 4.8, "lean": 0.6, "reach": 2.6, "damage": 12.0, "spatial": true, "cue_color": Palette.DAWN_VIOLET,
		"biome": 2, "shape_carrier": "seismic_chevron", "glyph": "chevron", "caption": "Tremor", "caption_px": WordBudget.CAPTION_MIN_PX},
	"burrow_ambush": {"name": "Burrow-ambush Dig Elite", "behaviour": "burrow_ambush", "stat": "walk_speed",
		"stats": {"walk_speed": [4.0, 4.6, 5.2]}, "cap": 5.2,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.75, "mechanic_tag": "warn_burrow",
		"radius": 3.4, "lean": 0.6, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.BRASS,
		"biome": 2, "shape_carrier": "auger_spiral", "glyph": "diamond", "caption": "Ambush", "caption_px": WordBudget.CAPTION_MIN_PX},
	"rubble_shell": {"name": "Rubble-shell Dig Elite", "behaviour": "rubble_shell", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.2, 1.9, 1.6]}, "cap": 2.2,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "armor_crack",
		"radius": 3.8, "lean": 0.6, "reach": 2.5, "damage": 12.0, "spatial": true, "cue_color": Palette.APRICOT,
		"biome": 2, "shape_carrier": "hex_bastion", "glyph": "hex", "caption": "Shell", "caption_px": WordBudget.CAPTION_MIN_PX},
	"verb_brace": {"name": "Verb-brace Highdraft Elite", "behaviour": "verb_brace", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.0, 1.75, 1.5]}, "cap": 2.0,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.75, "mechanic_tag": "hold_riser",
		"length": 13.0, "width": 2.8, "reach": 2.5, "damage": 12.0, "spatial": true, "cue_color": Palette.COBALT,
		"biome": 3, "shape_carrier": "cross_brace", "glyph": "cross", "caption": "Brace", "caption_px": WordBudget.CAPTION_MIN_PX},
	"wind_shear": {"name": "Wind-shear Highdraft Elite", "behaviour": "wind_shear", "stat": "walk_speed",
		"stats": {"walk_speed": [4.2, 4.8, 5.4]}, "cap": 5.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.7, "mechanic_tag": "near_whoosh",
		"length": 15.0, "width": 2.6, "reach": 2.6, "damage": 11.0, "spatial": true, "cue_color": Palette.ICE,
		"biome": 3, "shape_carrier": "shear_wing", "glyph": "wing", "caption": "Shear", "caption_px": WordBudget.CAPTION_MIN_PX},
	"line_snare": {"name": "Line-snare Highdraft Elite", "behaviour": "line_snare", "stat": "slam_shove",
		"stats": {"slam_shove": [10.0, 12.0, 14.0]}, "cap": 14.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "warn_cut",
		"radius": 4.2, "aside": 0.65, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.TURQUOISE,
		"biome": 3, "shape_carrier": "snare_hook", "glyph": "triangle", "caption": "Snare", "caption_px": WordBudget.CAPTION_MIN_PX},
}


static func row(id: String) -> Dictionary:
	return ROWS.get(id, {})


# Where the mark of a trick is laid, as {at, along}. Most carriers fight from ten metres off and further, so a ring round
# their own feet would never reach anybody. It lies on the ball but off its middle, in shares of its radius, so that a ball
# that starts from its brakes has one way out it can make: `lean` towards the machine leaves the way back, `aside` the one
# to the side. For a ball that already rolls it is the way ahead of its `roll`. Where a wall or a drop shuts that way, the
# mark leaves another one: `rolls` says whether the ball can roll that far. `drawn_m` is the radius as it is drawn: a big
# carrier draws a bigger ring. A fence has half its width for a radius and runs `along`, across the way out. Its `at` is
# where it begins.
# `room` tells how many metres of ground more than it needs to stop on a ball has behind a mark's edge. One that stands
# gets a level or falling way before a climb (`ground` is the height at a place), and of those one with no drop in reach,
# else the one with the most room: the arrow over the ball looks for that too, and it would lead across a mark that leaves
# another way. One that rolls at a drop can't turn in time: it is over the edge before its pilot has seen the mark, and only
# has to stop.
static func laid(r: Dictionary, machine: Vector3, ball: Vector3, drawn_m: float, rolls := Callable(), roll := Vector3.ZERO,
		room := Callable(), ground := Callable()) -> Dictionary:
	var back := ((ball - machine) * Vector3(1.0, 0.0, 1.0)).normalized()
	if back == Vector3.ZERO:
		back = Vector3.FORWARD
	var share := float(r.get("lean", r.get("aside", 0.0)))
	var turns: Array = LEAN_WAYS if r.has("lean") else ASIDE_WAYS
	var first := back
	var ahead := roll * Vector3(1.0, 0.0, 1.0)
	if ahead.length() >= ROLLS_MPS:
		first = ahead.normalized()
		turns = ROLL_WAYS
	var out := first.rotated(Vector3.UP, turns[0])
	var rolling := turns == ROLL_WAYS
	var to_go := drawn_m * (1.0 - share)
	var most := -INF
	for turn: float in turns if rolls.is_valid() else []:
		var way := first.rotated(Vector3.UP, turn)
		var end := ball + way * (to_go + CLEAR_M)
		if rolling and Vector2(end.x - machine.x, end.z - machine.z).length() < BODY_M or not rolls.call(ball, end):
			continue
		var metres: float = room.call({"form": "radial", "centre": ball - way * share * drawn_m, "r_out": drawn_m}, way) if room.is_valid() else INF
		if not rolling:
			# Over a drop the middle of the mark is cut off from the ball, and it hits nobody. Any way with ground to stop on that
			# leaves it on the ball's ground is better.
			if not rolls.call(ball, ball - way * (drawn_m - to_go)):
				metres = minf(metres, 0.0)
			# A climb is worse than any way with ground to stop on, the more the steeper it is, and better than one that ends at
			# a drop. A way that brings the ball up against the machine is worse than any climb.
			var climbs: float = (ground.call(end) - ground.call(ball)) / (to_go + CLEAR_M) if ground.is_valid() else 0.0
			if climbs > CLIMB:
				metres = minf(metres, -climbs)
			if Vector2(end.x - machine.x, end.z - machine.z).length() < BODY_M + BALL_M:
				metres = minf(metres, -1.0)
		if metres > most:
			most = metres
			out = way
		if rolling and turn == 0.0 and metres < 0.0:
			to_go = minf(to_go, ahead.length() * SEEN_S)
		if rolling or metres == INF:
			break
	var along := out.cross(Vector3.UP)
	var at := ball - out * (drawn_m - to_go)
	var half := along * float(r.get("length", 0.0)) * 0.5
	# A fence spreads over the ground from where it begins, so it begins on the ball's ground.
	if half != Vector3.ZERO and rolls.is_valid() and not rolls.call(at, at - half):
		half = -half
		along = -along
	return {"at": at - half, "along": along}


# How near the ball has to be for a trick to start. A lane that begins at the machine reaches no further than it is long.
static func range_of(r: Dictionary) -> float:
	return RANGE_M if not r.has("length") or r.behaviour == "arc_fence" else minf(RANGE_M, float(r.length))


static func biome_ids(world_num: int) -> Array:
	return BIOME_AFFIXES.get(clampi(world_num, 1, 3), BIOME_AFFIXES[1])


static func for_world(world_num: int, serial: int) -> String:
	var pool := biome_ids(world_num)
	return String(pool[posmod(serial, pool.size())])


static func shape_carrier(id: String) -> String:
	return String(row(id).get("shape_carrier", ""))


static func caption_px(id: String) -> int:
	return maxi(WordBudget.CAPTION_MIN_PX, int(row(id).get("caption_px", WordBudget.CAPTION_MIN_PX)))


static func is_spatial(id: String) -> bool:
	return bool(row(id).get("spatial", false))


static func cue_color(id: String) -> Color:
	return row(id).get("cue_color", Palette.COBALT)


static func normal_eligible(stage_num: int, elapsed: float) -> bool:
	return stage_num >= NORMAL_MIN_STAGE or elapsed >= NORMAL_MIN_TIME


static func rank_energy(tier: int) -> float:
	var t := clampi(tier, 1, 3)
	return lerpf(1.4, 2.8, float(t - 1) / 2.0)


static func add_blade(st: SurfaceTool, base: Vector3, tip: Vector3, half_w: float, half_d: float) -> void:
	var axis := (tip - base).normalized()
	var up := Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT
	var u := axis.cross(up).normalized() * half_w
	var v := axis.cross(u).normalized() * half_d
	var ring := [base + u, base + v, base - u, base - v]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		var n := (b - a).cross(tip - a).normalized()
		for p in [a, b, tip]:
			st.set_normal(n)
			st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var pts := [a, b, c, a, c, d]
	var uvs := [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for idx in 6:
		st.set_normal(n)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])


static func bevel_box(size: Vector3, bevel := 0.04) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.35)
	var xi := maxf(0.001, h.x - b)
	var yi := maxf(0.001, h.y - b)
	var zi := maxf(0.001, h.z - b)
	_quad(st, Vector3(-xi, -yi, h.z), Vector3(xi, -yi, h.z), Vector3(xi, yi, h.z), Vector3(-xi, yi, h.z), Vector3.BACK)
	_quad(st, Vector3(xi, -yi, -h.z), Vector3(-xi, -yi, -h.z), Vector3(-xi, yi, -h.z), Vector3(xi, yi, -h.z), Vector3.FORWARD)
	_quad(st, Vector3(h.x, -yi, zi), Vector3(h.x, -yi, -zi), Vector3(h.x, yi, -zi), Vector3(h.x, yi, zi), Vector3.RIGHT)
	_quad(st, Vector3(-h.x, -yi, -zi), Vector3(-h.x, -yi, zi), Vector3(-h.x, yi, zi), Vector3(-h.x, yi, -zi), Vector3.LEFT)
	_quad(st, Vector3(-xi, h.y, zi), Vector3(xi, h.y, zi), Vector3(xi, h.y, -zi), Vector3(-xi, h.y, -zi), Vector3.UP)
	_quad(st, Vector3(-xi, -h.y, -zi), Vector3(xi, -h.y, -zi), Vector3(xi, -h.y, zi), Vector3(-xi, -h.y, zi), Vector3.DOWN)
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n := Vector3(0.0, sy, sz).normalized()
			_quad(st, Vector3(-xi, sy * h.y, sz * zi), Vector3(xi, sy * h.y, sz * zi),
				Vector3(xi, sy * yi, sz * h.z), Vector3(-xi, sy * yi, sz * h.z), n)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var n := Vector3(sx, sy, 0.0).normalized()
			_quad(st, Vector3(sx * xi, sy * h.y, -zi), Vector3(sx * xi, sy * h.y, zi),
				Vector3(sx * h.x, sy * yi, zi), Vector3(sx * h.x, sy * yi, -zi), n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n := Vector3(sx, 0.0, sz).normalized()
			_quad(st, Vector3(sx * h.x, -yi, sz * zi), Vector3(sx * h.x, yi, sz * zi),
				Vector3(sx * xi, yi, sz * h.z), Vector3(sx * xi, -yi, sz * h.z), n)
	return st.commit()


static func lathe_mesh(rings: Array, segs := 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var mid := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for r in rings.size() - 1:
			var y0: float = rings[r][0]
			var r0: float = rings[r][1]
			var y1: float = rings[r + 1][0]
			var r1: float = rings[r + 1][1]
			var p00 := Vector3(c0 * r0, y0, s0 * r0)
			var p10 := Vector3(c1 * r0, y0, s1 * r0)
			var p11 := Vector3(c1 * r1, y1, s1 * r1)
			var p01 := Vector3(c0 * r1, y1, s0 * r1)
			var n := (mid * (y1 - y0) + Vector3.UP * (r0 - r1)).normalized()
			if r0 > 0.0005:
				for p in [p00, p10, p11]:
					st.set_normal(n)
					st.add_vertex(p)
			if r1 > 0.0005:
				for p in [p00, p11, p01]:
					st.set_normal(n)
					st.add_vertex(p)
	return st.commit()


static func bevel_cyl(r_bot: float, r_top: float, height: float, segs := 12) -> ArrayMesh:
	var hh := height * 0.5
	var b := minf(0.03, minf(hh * 0.35, minf(r_bot, r_top) * 0.3))
	return lathe_mesh([
		[-hh, 0.0],
		[-hh, maxf(0.002, r_bot - b)],
		[-hh + b, r_bot],
		[hh - b, r_top],
		[hh, maxf(0.002, r_top - b)],
		[hh, 0.0],
	], segs)


static func bevel_ring(radius: float, height: float, thickness := 0.08, segs := 18) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := maxf(0.04, radius - thickness * 0.5)
	var r_out := radius + thickness * 0.5
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var n_out := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		_quad(st, Vector3(c0 * r_out, -hh, s0 * r_out), Vector3(c1 * r_out, -hh, s1 * r_out),
			Vector3(c1 * r_out, hh, s1 * r_out), Vector3(c0 * r_out, hh, s0 * r_out), n_out)
		_quad(st, Vector3(c1 * r_in, -hh, s1 * r_in), Vector3(c0 * r_in, -hh, s0 * r_in),
			Vector3(c0 * r_in, hh, s0 * r_in), Vector3(c1 * r_in, hh, s1 * r_in), -n_out)
		_quad(st, Vector3(c0 * r_in, hh, s0 * r_in), Vector3(c0 * r_out, hh, s0 * r_out),
			Vector3(c1 * r_out, hh, s1 * r_out), Vector3(c1 * r_in, hh, s1 * r_in), Vector3.UP)
		_quad(st, Vector3(c0 * r_out, -hh, s0 * r_out), Vector3(c0 * r_in, -hh, s0 * r_in),
			Vector3(c1 * r_in, -hh, s1 * r_in), Vector3(c1 * r_out, -hh, s1 * r_out), Vector3.DOWN)
	return st.commit()


static func mount_y_for(kind: String, half_height: float) -> float:
	return float(MACHINE_MOUNT_Y.get(kind, half_height))


static func mount_bone_for(kind: String) -> String:
	return String(MOUNT_BONE.get(kind, ""))


static func crown_path(affix_id: String) -> String:
	return "res://assets/models/elite_crests/%s.glb" % affix_id


static func crown_mesh(affix_id: String) -> ArrayMesh:
	var parts := EnemyModelKit.parts(
		crown_path(affix_id),
		affix_id,
		{"finish": EliteMaterials.material_for, "cache_tag": "ea_pbr"},
	)
	return parts[0].mesh as ArrayMesh if not parts.is_empty() else null


static func _crown_scale(tier: int) -> float:
	return 1.0 + 0.10 * float(tier - 1)


static func _rest_energy(tier: int, col: Color) -> float:
	return minf(0.14 + 0.04 * float(tier), 0.25 / maxf(col.get_luminance(), 0.25))


static func aura_ring_mesh(radius := 2.0) -> ArrayMesh:
	var bucket := roundi(radius * 20.0)
	var key := "elite_aura:%d" % bucket
	return EnemyModelKit.cached_mesh(key, func() -> ArrayMesh:
		return _build_aura_ring_mesh(float(bucket) * 0.05))


static func _build_aura_ring_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := maxf(0.4, r - 0.16)
	var outer := r + 0.16
	var segs := 32
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var lug := 0.14 if i % 4 == 0 else 0.0
		var i0 := Vector3(cos(a0) * inner, 0.0, sin(a0) * inner)
		var o0 := Vector3(cos(a0) * (outer + lug), 0.0, sin(a0) * (outer + lug))
		var i1 := Vector3(cos(a1) * inner, 0.0, sin(a1) * inner)
		var o1 := Vector3(cos(a1) * (outer + lug), 0.0, sin(a1) * (outer + lug))
		var pts := [i0, o0, o1, i0, o1, i1]
		var uvs := [Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0)]
		for k in 6:
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	return st.commit()


# The one mark every elite wears, whatever its affix: a tall crown of enamelled plates on a post, over the crest and over
# the machine's outline. Its shape says "this one is special" from a distance at which crest and ring are too small.
const MARK_POINTS := 6
const MARK_RADIUS := 0.62
const MARK_HIGH := 1.05
const MARK_FLARE := deg_to_rad(14.0)
const MARK_RIM := 0.11
const MARK_THICK := 0.05
const MARK_POST := 0.45
# The post goes this far down from the top of the crest, and further on a crest that is open in the middle.
const MARK_ROOT := 0.6
const MARK_ROOTS := {"rail": 0.76, "arc_fence": 1.02, "stamp": 1.08, "rearblast": 0.84}


static func elite_mark_mesh(affix_id := "") -> ArrayMesh:
	var root: float = MARK_ROOTS.get(affix_id, MARK_ROOT)
	return EnemyModelKit.cached_mesh("elite_mark:%.2f" % root, _build_elite_mark.bind(root))


static func _build_elite_mark(root: float) -> ArrayMesh:
	var iron := SurfaceTool.new()
	var paint := SurfaceTool.new()
	var steel := SurfaceTool.new()
	for tool: SurfaceTool in [iron, paint, steel]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	iron.append_from(bevel_cyl(0.09, 0.07, root + MARK_POST), 0, Transform3D(Basis.IDENTITY, Vector3.UP * (MARK_POST - root) * 0.5))
	iron.append_from(bevel_ring(MARK_RADIUS - 0.02, 0.16, 0.12, 20), 0, Transform3D(Basis.IDENTITY, Vector3.UP * MARK_POST))
	iron.append_from(bevel_box(Vector3(MARK_RADIUS * 2.0, 0.08, 0.1)), 0, Transform3D(Basis.IDENTITY, Vector3.UP * MARK_POST))
	iron.append_from(bevel_box(Vector3(0.1, 0.08, MARK_RADIUS * 2.0)), 0, Transform3D(Basis.IDENTITY, Vector3.UP * MARK_POST))
	var wide := MARK_RADIUS * TAU / MARK_POINTS * 0.98
	for i in MARK_POINTS:
		var on := Transform3D(Basis(Vector3.UP, TAU * i / MARK_POINTS), Vector3.UP * MARK_POST) \
			* Transform3D(Basis(Vector3.RIGHT, MARK_FLARE), Vector3.BACK * MARK_RADIUS)
		_point_plate(steel, on, wide, MARK_HIGH, 0.0, MARK_THICK)
		_point_plate(paint, on, wide, MARK_HIGH, MARK_RIM, MARK_THICK + 0.03)
	# Made of the same parts as a crest's mesh, so that it needs no shader of its own.
	var mesh := ArrayMesh.new()
	for part: Array in [[iron, "ea_iron_dark"], [paint, "ea_paint_blue"], [steel, "ea_steel_worn"]]:
		var tool: SurfaceTool = part[0]
		tool.index()
		tool.generate_tangents()
		var arrays := tool.commit_to_arrays()
		var white := PackedColorArray()
		white.resize(arrays[Mesh.ARRAY_VERTEX].size())
		white.fill(Color.WHITE)
		arrays[Mesh.ARRAY_COLOR] = white
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mesh.surface_set_material(mesh.get_surface_count() - 1, EliteMaterials.material_for(part[1]))
	return mesh


# A plate that runs up to a point, `rim` smaller all round than wide and high say.
static func _point_plate(tool: SurfaceTool, on: Transform3D, wide: float, high: float, rim: float, thick: float) -> void:
	var half := wide * 0.5 - rim
	var line := [Vector2(-half, rim), Vector2(half, rim), Vector2(half, high * 0.34), Vector2(0.0, high - rim * 2.2), Vector2(-half, high * 0.34)]
	for side in [1.0, -1.0]:
		for k in [1, 2, 3]:
			for p: Vector2 in [line[0], line[k + 1], line[k]] if side > 0.0 else [line[0], line[k], line[k + 1]]:
				tool.set_normal(on.basis * Vector3(0.0, 0.0, side))
				tool.set_uv(p)
				tool.add_vertex(on * Vector3(p.x, p.y, side * thick * 0.5))
	for k in line.size():
		var a: Vector2 = line[k]
		var b: Vector2 = line[(k + 1) % line.size()]
		var out := Vector3(b.y - a.y, a.x - b.x, 0.0).normalized()
		var z := Vector3.BACK * thick * 0.5
		var corners := [Vector3(a.x, a.y, 0.0) + z, Vector3(b.x, b.y, 0.0) + z, Vector3(b.x, b.y, 0.0) - z, Vector3(a.x, a.y, 0.0) - z]
		for c in [0, 2, 1, 0, 3, 2]:
			tool.set_normal(on.basis * out)
			tool.set_uv(Vector2(corners[c].x + corners[c].z, corners[c].y))
			tool.add_vertex(on * corners[c])


# For one that wears another sign over its head.
static func hide_mark(body: Node3D) -> void:
	var mark := body.find_child("EliteMark", true, false) as Node3D
	if mark != null:
		mark.visible = false


static func attach_affix_rig(parent: Node3D, affix_id: String, tier := 1, radius := 1.8, half_height := 1.6, flash_guarded := false, mount_y := INF) -> Node3D:
	if parent == null or row(affix_id).is_empty():
		return null
	var existing := parent.get_node_or_null("EliteAffixRig") as Node3D
	if existing != null:
		parent.remove_child(existing)
		existing.queue_free()
	var t := clampi(tier, 1, 3)
	var seat_y := mount_y if is_finite(mount_y) else half_height
	var rig := Node3D.new()
	rig.name = "EliteAffixRig"
	rig.set_meta("affix_id", affix_id)
	rig.set_meta("affix_tier", t)
	rig.set_meta("warns", false)
	rig.set_meta("mount_y", seat_y)
	rig.set_meta("spins", affix_id in SPIN_AFFIXES)
	rig.set_meta("spin_yaw", 0.0)
	rig.set_meta("synced_tilt", false)
	rig.add_to_group(RIGS)
	var crown := MeshInstance3D.new()
	crown.name = "AffixCrown"
	crown.mesh = crown_mesh(affix_id)
	crown.position.y = seat_y
	crown.scale = Vector3.ONE * _crown_scale(t)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(crown)
	var mark := MeshInstance3D.new()
	mark.name = "EliteMark"
	mark.mesh = elite_mark_mesh(affix_id)
	mark.position.y = crown.mesh.get_aabb().end.y
	mark.scale = Vector3.ONE / crown.scale.x
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crown.add_child(mark)
	var aura := MeshInstance3D.new()
	aura.name = "AffixAura"
	aura.mesh = aura_ring_mesh(radius + 0.65)
	# Blue like the crown over it, for every affix: amber would say goal and teal would say the player's own.
	var aura_mat := Palette.solid(Palette.COBALT, _spike(0.7, rank_energy(t) * 0.8, flash_guarded), false)
	aura_mat.albedo_texture = Palette.painted_texture()
	aura_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.albedo_color = Color(Palette.COBALT, _alpha(0.68, flash_guarded))
	aura.material_override = aura_mat
	aura.position = Vector3(0.0, -half_height + 0.055, 0.0)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(aura)
	var carrier_id := shape_carrier(affix_id)
	var badge := Label3D.new()
	badge.name = "ShapeCarrier"
	badge.text = String(row(affix_id).caption)
	badge.visible = false
	badge.font_size = 2 * caption_px(affix_id)
	badge.fixed_size = true
	badge.pixel_size = 0.0019
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.modulate = Palette.LEDGER_CREAM
	badge.outline_modulate = Palette.CHARCOAL
	badge.outline_size = 14
	badge.no_depth_test = true
	badge.render_priority = 5
	badge.outline_render_priority = 4
	badge.position.y = seat_y + crown.mesh.get_aabb().end.y * crown.scale.y + MARK_POST + MARK_HIGH + 0.6
	badge.visibility_range_end = 25.0
	badge.visibility_range_end_margin = 4.0
	badge.set_meta("shape_carrier", carrier_id)
	badge.set_meta("caption_px", caption_px(affix_id))
	rig.add_child(badge)
	rig.set_meta("shape_carrier", carrier_id)
	rig.set_meta("caption_px", caption_px(affix_id))
	parent.add_child(rig)
	return rig


static func apply_to_enemy(enemy: Node3D, affix_id: String, affix_world := 1) -> bool:
	var r := row(affix_id)
	if enemy == null or r.is_empty():
		return false
	var step := clampi(affix_world, 1, 3) - 1
	if enemy.has_method("apply_elite_affix"):
		enemy.apply_elite_affix(affix_id, affix_world)
	else:
		enemy.set_meta("enemy_name", r.get("name", affix_id))
		enemy.set_meta("elite_affix", affix_id)
		var stat_name := String(r.get("stat", ""))
		var stats: Array = r.get("stats", {}).get(stat_name, [])
		var stat_val: float = float(stats[step]) if step < stats.size() else 1.0
		enemy.set_meta("elite_stat", {"id": stat_name, "value": stat_val, "world": step + 1})
		if stat_name == "walk_speed":
			if "walk_speed" in enemy:
				enemy.set("walk_speed", maxf(float(enemy.get("walk_speed")), stat_val))
			elif "run_speed" in enemy:
				enemy.set("run_speed", minf(12.0, maxf(float(enemy.get("run_speed")) * maxf(1.0, stat_val / 3.8), stat_val)))
		elif stat_name == "rest_seconds" and "rest_seconds" in enemy:
			enemy.set("rest_seconds", minf(float(enemy.get("rest_seconds")), stat_val))
		elif stat_name == "slam_shove":
			if "slam_shove" in enemy:
				enemy.set("slam_shove", stat_val)
			enemy.set_meta("elite_shove", stat_val)
		if enemy.has_method("apply_elite_cue"):
			enemy.apply_elite_cue(affix_id, step + 1)
		else:
			attach_affix_rig(enemy, affix_id, step + 1)
	enemy.set_meta("affix_world", step + 1)
	enemy.set_meta("affix_biome", int(r.get("biome", step + 1)))
	enemy.set_meta("affix_shape_carrier", shape_carrier(affix_id))
	enemy.set_meta("affix_caption_px", caption_px(affix_id))
	return true


# One name at a time: of all the machines that warn, the one nearest to the ball says what it is.
static func _says_name(rig: Node3D, ball: Vector3) -> bool:
	if not ball.is_finite() or not rig.is_inside_tree():
		return true
	var mine := _name_gap(rig, ball)
	for other: Node3D in rig.get_tree().get_nodes_in_group(RIGS):
		if other == rig or not other.get_meta("warns") or not other.is_visible_in_tree():
			continue
		var gap := _name_gap(other, ball)
		if gap < mine or gap == mine and rig.is_greater_than(other):
			return false
	return true


static func _name_gap(rig: Node3D, ball: Vector3) -> float:
	var says := (rig.get_node("ShapeCarrier") as Label3D).visible
	return rig.global_position.distance_to(ball) - (NAME_KEEP_M if says else 0.0)


static func sync_rig_to_machine(rig: Node3D, machine_tilt: Transform3D, half_height: float) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var crown := rig.get_node_or_null("AffixCrown") as MeshInstance3D
	if crown == null:
		return
	var seat_y := float(rig.get_meta("mount_y", half_height))
	var local_seat := Vector3(0.0, seat_y + half_height, 0.0)
	var tier := int(rig.get_meta("affix_tier", 1))
	var s := _crown_scale(tier)
	var spin_yaw := float(rig.get_meta("spin_yaw", 0.0)) if bool(rig.get_meta("spins", false)) else 0.0
	crown.position = machine_tilt * local_seat
	crown.basis = machine_tilt.basis.orthonormalized() * Basis(Vector3.UP, spin_yaw) * s
	rig.set_meta("synced_tilt", true)


static func step_affix_rig(rig: Node3D, delta: float, warn_progress := 0.0, calm := false, _flash_guarded := false, ball := Vector3.INF) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var reduced := calm or MotionPrefs.reduced_motion
	var crown := rig.get_node("AffixCrown") as MeshInstance3D
	var aura := rig.get_node("AffixAura") as MeshInstance3D
	var badge := rig.get_node("ShapeCarrier") as Label3D
	var tier := int(rig.get_meta("affix_tier", 1))
	var u := clampf(warn_progress, 0.0, 1.0)
	rig.set_meta("warns", u > 0.0)
	badge.visible = u > 0.0 and _says_name(rig, ball)
	var spins := bool(rig.get_meta("spins", false))
	var spin_yaw := float(rig.get_meta("spin_yaw", 0.0))
	if not reduced:
		aura.rotate_y(-delta * lerpf(0.8, 3.0, u))
		if spins:
			spin_yaw += delta * lerpf(1.4, 4.2, u)
			rig.set_meta("spin_yaw", spin_yaw)
	var s := _crown_scale(tier)
	if not bool(rig.get_meta("synced_tilt", false)):
		crown.rotation = Vector3(0.0, spin_yaw if spins else 0.0, 0.0)
		crown.scale = Vector3.ONE * s
	var ring_scale := 1.0 + (0.08 if reduced else 0.18) * u
	aura.scale = Vector3(ring_scale, 1.0, ring_scale)
