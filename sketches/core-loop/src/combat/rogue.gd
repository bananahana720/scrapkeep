extends "res://src/combat/enemy.gd"

const Hitscan := preload("res://src/combat/hitscan.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const RogueLamp := preload("res://src/combat/rogue_lamp.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Augments := preload("res://src/movement/augments.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Projectile := preload("res://src/combat/projectile.gd")

const SCRAP := 30
const WEIGHT := 5.0
const STALK_BEATS := 4.0
const WEAK_BEATS := 6.0
const WALK := 5.0
const SITE_FULL_M := 40.0
const SCALE_MIN := 0.6
const SCALE_MAX := 1.25

# "drawn_whole": it moves in full and is drawn as itself at every distance, never in the crowd's batch.
# The simpler motion far from the ball would undo a leap halfway.
# "hits_by_parts": it never goes white as a whole. A hit that counts shows by what comes off.
const ROWS := {
	"rogue_crane": {"world": 1, "name": "Gate Crane No. 14", "crew": "14", "anthem": "anthem-gate-crane", "anthem_heavy": "anthem-gate-crane-heavy", "bpm": 140.0,
		"hp": 640.0, "radius": 2.4, "half_height": 3.6, "attacks": ["sweep", "drop"], "fact": "rival_1", "script": "res://src/combat/rogue_fisher.gd", "drawn_whole": true, "hits_by_parts": true},
	"rogue_skip": {"world": 2, "name": "Haul Skip No. 31", "crew": "31", "anthem": "anthem-haul-skip", "anthem_heavy": "anthem-haul-skip-heavy", "bpm": 145.0,
		"hp": 700.0, "radius": 2.6, "half_height": 2.4, "attacks": ["haul", "dump"], "fact": "rival_2"},
	"rogue_tender": {"world": 3, "name": "Cable Tender No. 7", "crew": "7", "anthem": "anthem-cable-tender", "anthem_heavy": "anthem-cable-tender-heavy", "bpm": 150.0,
		"hp": 660.0, "radius": 2.3, "half_height": 3.0, "attacks": ["harpoon", "whip"], "fact": "rival_3"},
}

const ATTACKS := {
	"sweep": {"wind": 4.0, "strike": 2.0, "shape": "lane", "length": 26.0, "width": 4.0, "reach": 2.2, "damage": 20.0, "shove": 12.0},
	"drop": {"wind": 4.0, "strike": 1.0, "shape": "ring", "radius": 6.0, "damage": 24.0, "shove": 9.0},
	"haul": {"wind": 4.0, "strike": 4.0, "shape": "lane", "length": 28.0, "width": 4.4, "damage": 20.0, "shove": 10.0},
	"dump": {"wind": 4.0, "strike": 1.0, "shape": "ring", "radius": 7.0, "ahead": 8.0, "damage": 22.0, "shove": 8.0},
	"harpoon": {"wind": 3.0, "strike": 1.0, "shape": "lane", "length": 24.0, "width": 3.0, "damage": 10.0, "shove": 16.0},
	"whip": {"wind": 4.0, "strike": 1.0, "shape": "ring", "radius": 9.0, "damage": 22.0, "shove": 11.0},
}

const MODELS := {
	"rogue_crane": {"path": "res://assets/models/rogues/gate_crane.glb", "prefix": "GateCrane", "bone": "Crane",
		"moving": ["Hook", "Leaf", "Jib"], "reach": 6.9,
		"cracks": {"PlateLeft": Vector3(0.36, 0.0, 0.15), "PlateRight": Vector3(-0.36, 0.0, 0.15), "out": Vector3.BACK, "size": 0.75}},
	"rogue_skip": {"path": "res://assets/models/rogues/haul_skip.glb", "prefix": "HaulSkip", "bone": "Skip",
		"moving": ["Bucket", "Wheel0", "Wheel1", "Wheel2", "Wheel3"], "reach": 0.0,
		"cracks": {"PlateLeft": Vector3(0.32, 0.0, 0.1), "PlateRight": Vector3(-0.32, 0.0, 0.1), "out": Vector3.BACK, "size": 0.62}},
	"rogue_tender": {"path": "res://assets/models/rogues/cable_tender.glb", "prefix": "CableTender", "bone": "Tender",
		"moving": ["Spool", "Boom", "Harpoon"], "reach": 6.0,
		"cracks": {"PlateLeft": Vector3(-0.09, 0.0, 0.32), "PlateRight": Vector3(-0.09, 0.0, -0.32), "out": Vector3.LEFT, "size": 0.62},
		"lamp": {"path": "res://assets/models/rogues/tender_lamp.glb", "bulb": Vector3(0.0, 3.68, 0.0), "foot": 3.30}},
}
const MODEL_PARTS := {"Hull": "fleet_paint", "Armour": "part_state", "Core": "core_state"}
const MODEL_BONES := ["Body", "Governor", "PlateLeft", "PlateRight"]
const PLATE_OPEN := 1.0
const WHEEL_RADIUS := 0.63
const GOVERNOR_SPIN := 7.0

const PHASE_TWO_AT := 0.5
const PHASE_TWO_WIND := 0.75
const TURN_SECONDS := 2.0
const CUE_LEAD := 0.5
const CUED_TOTAL := CUE_LEAD + ChallengeDials.TELL_FLOOR
const RIGHT_UNDER := 1.5
# Slower than this a ball counts as standing.
const STANDS := 0.5
const HEAD_ON := 0.1
const ROOM_M := 15.0
# Going home: how fast it walks, how far off it is let go, and how much room it leaves the ball on its way.
const HOMEWARD_MPS := 9.0
const OUT_OF_SIGHT_M := 260.0
const AT_HOME_M := 8.0
const BEHIND_M := 45.0
const LEAVES_ROOM_M := 16.0
const KEEPS_OFF_M := 1.5
const BLOCKED_S := 0.5
# In a corner it looks round for the way that goes on longest, step by step over the ground.
const HEADINGS := 16
const LOOK_M := 60.0
const LOOK_STEP_M := 3.0
const CLIMBS := 0.8
const HIDDEN_WORTH := 30.0
# How much faster than the pace of its charge it may go while it catches up.
const HAUL_HURRIES := 1.25
# Below SolidWatch.LIMIT_MPS.
const PUSHED_MPS := 45.0
const SET_DOWN_TICKS := 3
# A ball this near its reach is the one that rammed it.
const THROWN_FROM_M := 3.0
# Rammed on its way home it is thrown out of the ball's line: at least this far to the side, most of it in a quarter of
# a second, and ahead of the ball until the line is clear. The blow takes its feet, so it leans back and rocks upright.
const THROWN_M := 4.0
const THROWN_MOST_M := 7.0
const THROWN_CLEAR_M := 0.5
const THROWN_RATE := 9.0
const THROWN_S := 0.55
# A ball that is still beside it when the throw is over is let by, this long at the most while it comes on, or it is hit twice.
const LETS_BY_S := 1.0
const THROWN_MIDDLE_M := 0.25
const THROWN_STEP_M := 1.2
# Where the ball is deeper in it than this it hurries out ahead of the ball, so much faster for each metre, up to a most.
const THROWN_DEEP_M := 0.1
const THROWN_OUT_RATE := 30.0
const THROWN_OUT_MPS := 14.0
const LEANS := 0.3
const LEANS_IN_S := 0.09
const ROCKS_S := 1.1
const TRIED_COSTS := 40.0
const WAYS_ROUND := [0.0, 35.0, -35.0, 70.0, -70.0, 105.0, -105.0]
# On its way home it is locked down: the skip turns its bucket over like a lid, the tender stands its boom up.
const FOLD_S := 0.8
const LID_UP := 1.35
const LID_SWING := 1.0
const BOOM_UP := 1.5
const BOOM_PART := 1
const BOOM_CLEAR_M := 2.0
const ATTACK_IDS := {"sweep": "E34", "drop": "E35", "haul": "E36", "dump": "E37", "harpoon": "E38", "whip": "E39"}
const CARVE_COLLAPSE_REACH := 12.0

signal biome_synergy(rogue_kind: String, verb: String, at: Vector3)
signal left(at: Vector3, wound: String)
signal arrived
# Something of its own that lies about was rolled through.
signal clanked(at: Vector3)

enum State { STALK, WIND, STRIKE, WEAK, TURN, CUE }

var row := {}
var phase := 1
var _attack_wind := 1.0
var site_scale := 1.0
var state := State.STALK
var attack := ""
var attacks := 0
var carve_collapse_count := 0
var wall_carve_active := false
var last_carve_at := Vector3.INF
var verb_braced := false
var perch_drop_active := false
var perch_drop_count := 0
var landed_attack := ""
var weak_windows := 0
var hits_landed := 0
var place := {}
var leaving := false
# It left because a Warden comes next: what it has lost stays lost, and it is met again at its place.
var sent_home := false
var _detour := Vector3.ZERO
var _detour_s := 0.0
var _tried: Array[Vector3] = []
var _blocked_s := 0.0
# Since when it was thrown, INF when it was not, which way the ball came, to which side it goes and how far.
var _set_down := 0
var _thrown_s := INF
var _thrown_way := Vector3.ZERO
var _thrown_side := Vector3.ZERO
var _thrown_left := 0.0
var _lets_by := -INF

var _clock := 0.0
var _next := 0
var _home := Vector3.ZERO
var _hits_this_strike := 0
var _feet: Array[int] = []
var _gate := -1
var _shape: CollisionShape3D
var _body: Node3D
var _hook: Node3D
var _hook_rest := Vector3.ZERO
var _core: MeshInstance3D
var _core_material: StandardMaterial3D
var _lamp: RogueLamp
var _plates: Array = []
var _rig: Skeleton3D
var _bones := {}
var _governor_fallback: Node3D
var _out := 0.0
var _open := 0.0
var _spin := 0.0
var _roll := 0.0
var _tip := 0.0
var _lift := 0.0
var _fold := 0.0
var _last := Vector3.INF
var wind_lane := 0.0
var wind_ring := 0.0

static var _model_warned := {}


# The body for a kind: a row with a script of its own gets that one.
static func make(rogue_kind: String) -> Node3D:
	return load(String(ROWS[rogue_kind].get("script", "res://src/combat/rogue.gd"))).new()


# Which meeting of the run this is, the first or the second.
func meet(_which: int) -> void:
	pass


# The row of the place it is met at: when it may start and who keeps out.
func take_place(row_of_place: Dictionary) -> void:
	place = row_of_place


# The scrap it leaves for whoever beats it.
func pays() -> int:
	return scrap_value


func keep_beside(_beside: Callable) -> void:
	pass


# Something bigger begins: a rogue that can leave does.
func break_off() -> void:
	pass


# A Warden comes next, and his is the only fight there: it lets the ball be and goes home. False if it already goes.
func go_home() -> bool:
	if leaving or is_dead():
		return false
	leaving = true
	sent_home = true
	set_diegetic_statuses({})
	_refuse_hook(true)
	_start_leaving()
	return true


# The ball has followed it home, away from the Warden: there it fights on. False until it can.
func fight_on() -> bool:
	if not sent_home or is_dead():
		return false
	end_throw()
	leaving = false
	sent_home = false
	_refuse_hook(false)
	# It opens up first, and then it may strike.
	_enter(State.STALK)
	return true


# What it is met with again after it went home.
func keeps() -> Dictionary:
	return {"health": hp / max_hp, "phase": phase}


func take_up(kept: Dictionary) -> void:
	if kept.is_empty():
		return
	hp = max_hp * float(kept.get("health", 1.0))
	phase = int(kept.get("phase", 1))
	_set_leads()
	soa_dirty = true


func _start_leaving() -> void:
	_drop_attack()
	_enter(State.STALK)


# It walks, and is let go once nobody sees it go.
func _step_home(delta: float) -> void:
	var before := global_position
	if is_home():
		_move(delta, _out_of_the_way())
		return
	_detour_s -= delta
	if _detour_s <= 0.0:
		_detour = Vector3.ZERO
	_move(delta, (_detour if _detour != Vector3.ZERO and _leaves_room(global_position + _detour * HOMEWARD_MPS) else way_home(HOMEWARD_MPS)) * HOMEWARD_MPS)
	_blocked_s = _blocked_s + delta if before.distance_to(global_position) < HOMEWARD_MPS * 0.3 * delta else 0.0
	if _blocked_s >= BLOCKED_S:
		_blocked_s = 0.0
		_look_round()
	if _unwatched():
		gone()


# A wall in the way: it takes the way that goes on longest, best to where the player does not see it, and not one
# it has just tried.
func _look_round() -> void:
	var cam := get_viewport().get_camera_3d()
	var home := way_home(HOMEWARD_MPS)
	var most := -INF
	var free_m := 0.0
	for k in HEADINGS:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * k / HEADINGS)
		var end := _goes_on(way)
		var metres := Vector2(end.x - global_position.x, end.z - global_position.z).length()
		var worth := metres + way.dot(home) * LOOK_STEP_M
		if metres > LOOK_STEP_M and cam != null and _hidden_from(cam, end):
			worth += HIDDEN_WORTH
		for old in _tried:
			worth -= TRIED_COSTS * maxf(0.0, old.dot(way) * 4.0 - 3.0)
		if worth > most:
			most = worth
			free_m = metres
			_detour = way
	_detour_s = maxf(free_m, LOOK_STEP_M) / HOMEWARD_MPS
	_tried.append(_detour)
	@warning_ignore("integer_division")
	if _tried.size() > HEADINGS / 2:
		_tried.pop_front()


# How far it can walk that way: up to a wall, a climb it does not take, or the ball's room.
func _goes_on(way: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var at := global_position
	var low: float = at.y - terrain.height(at.x, at.z)
	for k in range(1, int(LOOK_M / LOOK_STEP_M) + 1):
		var next := at + way * LOOK_STEP_M
		next.y = terrain.height(next.x, next.z) + low
		if next.y - at.y > CLIMBS * LOOK_STEP_M or not _leaves_room(next) \
				or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at, next + way * radius, Hitscan.WORLD)).is_empty():
			break
		at = next
	return at


func _hidden_from(cam: Camera3D, at: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, at, Hitscan.WORLD)).is_empty()


func _unwatched() -> bool:
	var far := _flat_to_ball().length()
	# Whole under the net it is out of the game, as one that is rung out, whoever looks after it.
	if far > OUT_OF_SIGHT_M or global_position.y + half_height < _sky_line:
		return true
	var cam := get_viewport().get_camera_3d()
	if far < BEHIND_M or cam == null:
		return false
	var aside := cam.global_basis.x * radius
	for spot: Vector3 in [Vector3.ZERO, Vector3.UP * half_height, aside, -aside]:
		var at := global_position + spot
		if cam.is_position_in_frustum(at) and not _hidden_from(cam, at):
			return false
	return true


# On its way home it looks round for itself. Skirting what stands before it, as the crowd does, takes that way from it again.
func _round_block(way: Vector3, delta: float) -> Vector3:
	return way if leaving else super._round_block(way, delta)


# Its place can lie on another island. No bridge has to lead there: it goes over the rim, and under the net it is gone.
func _short_of_sky(way: Vector3, delta: float) -> Vector3:
	return way if leaving else super._short_of_sky(way, delta)


func _back_on_deck() -> bool:
	return false if leaving else super._back_on_deck()


# A ball that comes to where it waits does not have to go round it.
func _out_of_the_way() -> Vector3:
	var to_ball := _flat_to_ball()
	return -to_ball.normalized() * HOMEWARD_MPS if to_ball.length() < radius + Tuning.RADIUS + KEEPS_OFF_M else Vector3.ZERO


# It waits there for the ball, as long as the Warden has it.
func is_home() -> bool:
	return place.has("at") and Vector2(global_position.x - float(place.at[0]), global_position.z - float(place.at[1])).length() <= AT_HOME_M


# The straight way to its place, or past the ball where the next `metres` of it would come too near.
func way_home(metres: float) -> Vector3:
	var out := -_flat_to_ball()
	if place.has("at"):
		out = Vector3(float(place.at[0]), 0.0, float(place.at[1])) - global_position
		out.y = 0.0
	out = out.normalized() if out.length() > 1.0 else global_basis.z
	var best := out
	var most := -1.0
	for degrees in WAYS_ROUND:
		var way := out.rotated(Vector3.UP, deg_to_rad(degrees))
		var room := _room_at(global_position + way * metres)
		if room >= LEAVES_ROOM_M:
			return way
		if room > most:
			most = room
			best = way
	return best


# How far a spot is from the ball and from where it rolls next.
func _room_at(spot: Vector3) -> float:
	var ball := _ball()
	var rolls: Vector3 = target.planar_velocity()
	var near := Geometry2D.get_closest_point_to_segment(Vector2(spot.x, spot.z), Vector2(ball.x, ball.z), Vector2(ball.x + rolls.x * 3.0, ball.z + rolls.z * 3.0))
	return near.distance_to(Vector2(spot.x, spot.z))


# Whether it may go there: with room for the ball, or at least not nearer to it than it is.
func _leaves_room(spot: Vector3) -> bool:
	var room := _room_at(spot)
	return room >= LEAVES_ROOM_M or room >= _room_at(global_position)


func gone() -> void:
	left.emit(global_position, wound())
	remove_from_group("enemy")
	queue_free()


# How it was hurt most. Only a rival keeps count (rival.gd).
func wound() -> String:
	return ""


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	_setup_common(target_ref, terrain_ref, root_ref, live_ref, spec_ref)
	kind = String(spec.get("kind", "rogue_crane"))
	if not ROWS.has(kind):
		push_warning("rogue: unknown kind '%s', using rogue_crane" % kind)
		kind = "rogue_crane"
	row = ROWS[kind]
	_refresh_priority()
	_set_health(float(row.hp) * threat)
	plating = spec.get("plating", Miniboss.DEFAULT_PLATING)
	scrap_value = SCRAP
	weight = WEIGHT
	_set_leads()
	_build_body()
	_fit(1.0)


func _may_stand_afar() -> bool:
	return false


func _refresh_priority() -> void:
	super._refresh_priority()
	_is_priority = _is_priority or bool(row.get("drawn_whole", false))


# It fights alone with the ball. In the crowd's batch it would turn once in ten steps, by up to 100 degrees at once, and
# swing its side into the ball.
func _needs_active_physics() -> bool:
	return lod_tier == LodTier.NEAR


func flash() -> void:
	if not row.get("hits_by_parts", false):
		super.flash()
		return
	soa_dirty = true


func _set_leads() -> void:
	for name in row.attacks:
		var beats: Dictionary = ATTACKS[name]
		var wind := float(beats.wind) * beat()
		if phase >= 2:
			wind = maxf(ChallengeDials.TELL_FLOOR, wind * PHASE_TWO_WIND)
		if String(beats.shape) == "ring":
			wind_ring = wind + float(beats.strike) * beat()
		else:
			wind_lane = wind


func enter_phase(next: int) -> void:
	if next <= phase:
		return
	phase = next
	_set_leads()
	_drop_attack()
	_enter(State.TURN)
	if is_instance_valid(_reaction_bus) and _reaction_bus.has_signal("fight_phase_changed"):
		_reaction_bus.fight_phase_changed.emit(kind, phase, 2)


func _drop_attack() -> void:
	_facts_end(true)
	_clear_telegraph()
	_out = 0.0
	wall_carve_active = false
	verb_braced = false
	perch_drop_active = false
	set_meta("verb_braced", false)
	if _hook != null:
		_hook.position = _hook_rest


func _biome_verb() -> String:
	if kind == "rogue_skip" and attack == "dump":
		return "wall_carve_collapse"
	if kind == "rogue_tender" and attack == "harpoon":
		return "verb_brace"
	if kind == "rogue_tender" and attack == "whip":
		return "perch_drop"
	return ""


func _facts_dict(phase_name: String) -> Dictionary:
	var out := super._facts_dict(phase_name)
	var verb := _biome_verb()
	if verb != "":
		out["biome_synergy"] = verb
	return out


func take_damage(amount: float) -> float:
	if state == State.TURN or leaving:
		return 0.0
	var removed := super.take_damage(amount)
	if not _dead and phase == 1 and hp <= max_hp * PHASE_TWO_AT:
		enter_phase(2)
	return removed


# On its way home nothing reaches it, and a hit is answered like that.
func absorbs_hit(result: Dictionary) -> bool:
	return leaving or super.absorbs_hit(result)


# A ball that runs into it rolls on, and shoves it aside.
func gives_way() -> bool:
	return leaving


# Near the lens it is drawn as long as it does not cover the ball.
func stays_in_sight() -> bool:
	return gives_way()


# Its wide multi-box feet stay solid to Jolt up to SolidWatch.LIMIT_MPS instead of being lent as a small body.
func is_big_body() -> bool:
	return true


# Nor does the hook hold it: nothing marks it for the hook, and a hook thrown at it all the same is answered like a hit.
func _refuse_hook(on: bool) -> void:
	var bus := _reaction_bus if is_instance_valid(_reaction_bus) and _reaction_bus.has_signal("hook_thrown_empty") else null
	if on:
		OnTheHook.let_off(self)
		set_meta(Augments.HANDLES, [])
	else:
		remove_meta(Augments.HANDLES)
	if bus != null and bus.hook_thrown_empty.is_connected(_hook_thrown) != on:
		if on:
			bus.hook_thrown_empty.connect(_hook_thrown)
		else:
			bus.hook_thrown_empty.disconnect(_hook_thrown)


# Whether one of its solids stands on the line from the ball to the lens.
func covers_line(from: Vector3, to: Vector3) -> bool:
	var trunk := Vector3.UP * maxf(0.0, half_height - radius)
	var near := Geometry3D.get_closest_points_between_segments(from, to, global_position - trunk, global_position + trunk)
	return near[0].distance_to(near[1]) < radius or Footprint.line_hit(self, from, to, 0.0).is_finite()


# Whether it still flies from the blow, and does not go by itself.
func is_flung() -> bool:
	return _thrown_s < THROWN_S


func _throw_aside(direction: Vector3) -> void:
	var rolls: Vector3 = target.planar_velocity()
	var flat_to_ball := _flat_to_ball()
	var flat_dir := Vector3(direction.x, 0.0, direction.z)
	_thrown_way = Vector3(rolls.x, 0.0, rolls.z).normalized() if rolls.length() > STANDS else (
		-flat_to_ball.normalized() if flat_to_ball.length_squared() > 1e-6 else (
			-flat_dir.normalized() if flat_dir.length_squared() > 1e-6 else Vector3.BACK))
	_thrown_side = Vector3(-_thrown_way.z, 0.0, _thrown_way.x)
	# To the side it stands on with all of its solids, so an arm does not sweep the ball's line. The blow says which only
	# when the ball meets the middle: off the middle it can point across.
	var across := _covers_beside(_thrown_side) - _covers_beside(-_thrown_side)
	if (across if absf(across) > THROWN_MIDDLE_M else -direction.dot(_thrown_side)) > 0.0:
		_thrown_side = -_thrown_side
	# To the other side only where rock stands in its way on this one.
	if not _room_beside(_thrown_side) and _room_beside(-_thrown_side):
		_thrown_side = -_thrown_side
	_thrown_left = clampf(_covers_beside(_thrown_side) + THROWN_CLEAR_M, THROWN_M, THROWN_MOST_M)
	_thrown_s = 0.0
	_lets_by = 0.0
	_detour_s = 0.0
	# What hangs from its arm swings along. As a solid it would catch on rising ground and hold the machine in the ball's way.
	if _gate >= 0:
		shape_owner_set_disabled(_gate, true)


# Whether no rock stands on the way that takes it out of the ball's line. Rock further off is no reason to cross that line.
func _room_beside(side: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position,
		global_position + side * (maxf(0.0, _covers_beside(side)) + THROWN_CLEAR_M + radius), Hitscan.WORLD)).is_empty()


# How far it still has to go to that side until the ball rolls past all of its solids.
func _covers_beside(side: Vector3) -> float:
	var reach := radius
	for id in _feet:
		var box := shape_owner_get_shape(id, 0) as BoxShape3D
		if box == null:
			continue
		var at := global_transform.orthonormalized() * shape_owner_get_transform(id)
		var turned := at.basis.transposed() * side
		reach = maxf(reach, turned.abs().dot(box.size * 0.5) - (at.origin - global_position).dot(side))
	return reach + Tuning.RADIUS - (global_position - _ball()).dot(side)


# Wedged in the ground it is pushed out, but no faster than the ball may be met.
func _slide_body() -> void:
	var before := global_position
	super._slide_body()
	if not is_flung():
		global_position = before + (global_position - before).limit_length(PUSHED_MPS * get_physics_process_delta_time())


# It fell through the world and is set down again. For the ball it is solid only once it stands there: the
# physics take the way it was moved for speed.
func _rescue() -> void:
	var before := global_position
	super._rescue()
	if global_position.distance_to(before) > PUSHED_MPS * get_physics_process_delta_time() and target.get("exceptions") != null:
		target.exceptions.hold(self)
		_set_down = SET_DOWN_TICKS


func _let_it_be_solid() -> void:
	if _set_down <= 0:
		return
	_set_down -= 1
	if _set_down > 0:
		return
	if is_on_floor():
		target.exceptions.release(self)
	else:
		_set_down = 1


# Whether the ball that threw it has not rolled past all of its solids yet. One that comes close beside it still hits it,
# so for a while it is enough that the ball rolls on and is not past. After that only a ball in the middle of them is let by.
func _ball_passes() -> bool:
	if _covers_beside(-_thrown_way) <= 0.0:
		return false
	return _lets_by > 0.0 and target.planar_velocity().dot(_thrown_way) > STANDS or (_covers_beside(_thrown_side) > 0.0 and _covers_beside(-_thrown_side) > 0.0 and _covers_beside(_thrown_way) > 0.0)


func _let_ball_by(delta: float) -> void:
	if _thrown_s == INF or is_flung() or _lets_by == -INF:
		return
	_lets_by -= delta
	if not _ball_passes():
		_solid_again()


func _solid_again() -> void:
	_lets_by = -INF
	_let_leaf_down()
	if is_instance_valid(target) and target.get("exceptions") != null:
		target.exceptions.release(self)


func _move(delta: float, desired: Vector3) -> void:
	_let_it_be_solid()
	_let_ball_by(delta)
	if not is_flung():
		super._move(delta, desired)
		return
	# One blow throws it once, however long the ball is beside it.
	target.exceptions.hold(self)
	var pace := maxf(0.0, _thrown_left) * (1.0 - exp(-THROWN_RATE * delta))
	var ahead := _covers_beside(_thrown_side) > 0.0 and (global_position - _ball()).dot(_thrown_way) > 0.0
	# On its first tick it makes up for the one in which the ball met it.
	var push: float = target.planar_velocity().length() * (2.0 if _thrown_s <= delta else 1.0) if ahead else velocity.dot(_thrown_way) * exp(-THROWN_RATE * delta)
	if ahead:
		push += clampf((Tuning.RADIUS - THROWN_DEEP_M - Footprint.gap(self, _ball())) * THROWN_OUT_RATE, 0.0, THROWN_OUT_MPS)
	var flat := _thrown_side * pace / delta + _thrown_way * maxf(0.0, push)
	velocity = Vector3(flat.x, velocity.y - GRAVITY * delta, flat.z)
	var before := global_position
	_fly_aside(delta)
	# A slope takes part of the blow, so what counts is how far it has come.
	_thrown_left -= (global_position - before).dot(_thrown_side)
	if _thrown_s + delta >= THROWN_S:
		_lets_by = LETS_BY_S


# Its feet are wide and flat: slid along rising ground they catch, and it stays in the ball. So it is carried over the
# ground there, and only what stands higher than a step stops it.
func _fly_aside(delta: float) -> void:
	var step := Vector3(velocity.x, 0.0, velocity.z) * delta
	var to := global_position + step
	to.y = _ground_below(to) + half_height
	var trunk := PhysicsShapeQueryParameters3D.new()
	trunk.shape = _shape.shape
	trunk.transform = _shape.global_transform.translated(Vector3.UP * THROWN_STEP_M)
	trunk.motion = step
	trunk.collision_mask = Hitscan.WORLD
	if absf(to.y - global_position.y) > THROWN_STEP_M or get_world_3d().direct_space_state.cast_motion(trunk)[0] < 1.0:
		_slide_body()
	else:
		global_position = to


func _let_leaf_down() -> void:
	if _gate >= 0:
		shape_owner_set_disabled(_gate, false)


func end_throw() -> void:
	super.end_throw()
	var was := is_flung()
	_thrown_s = INF
	if was or _lets_by != -INF:
		_solid_again()


# The blow takes its feet first, then it rocks back upright. It stands on the edge it leans on.
func _rock(delta: float) -> void:
	if _thrown_s >= ROCKS_S:
		return
	_thrown_s += delta
	var back := _thrown_s - LEANS_IN_S
	var share := smoothstep(0.0, LEANS_IN_S, _thrown_s) if back < 0.0 else exp(-4.0 * back) * (cos(9.0 * back) if not MotionPrefs.reduced_motion else 1.0)
	var angle := LEANS * share * (1.0 - smoothstep(ROCKS_S * 0.7, ROCKS_S, _thrown_s))
	var axis := global_basis.inverse() * _thrown_side.cross(Vector3.UP)
	if axis.length_squared() <= 1e-6:
		return
	var lean := Basis(axis.normalized(), angle)
	var foot := Vector3.DOWN * half_height
	_body.basis = lean * _body.basis
	_body.position = foot - lean * foot + Vector3.UP * radius * 0.8 * sin(absf(angle)) if _thrown_s < ROCKS_S else Vector3.ZERO


func _hook_thrown() -> void:
	if OnTheHook.bounces_off(self).is_finite():
		_reaction_bus.strike_deflected.emit(self, "harpoon", 0.0, plating)


func hit_is_futile(result: Dictionary) -> bool:
	return leaving or super.hit_is_futile(result)


# Nor does a hit bend it: what is locked down stands as it stood.
func set_diegetic_statuses(statuses: Dictionary, dense := false) -> void:
	super.set_diegetic_statuses({} if leaving else statuses, dense)


func _wind_scale() -> float:
	return PHASE_TWO_WIND if phase >= 2 else 1.0


func fit_site(radius_m: float) -> void:
	_fit(clampf(radius_m / SITE_FULL_M, SCALE_MIN, SCALE_MAX))
	# A crowded spawn can already be on screen when the site fits its rig.
	if is_proxy_rendered():
		_proxy.follow(self)


func proxy_transform() -> Transform3D:
	return global_transform.scaled_local(Vector3.ONE * site_scale)


func _fit(value: float) -> void:
	site_scale = value
	radius = float(row.radius) * value
	half_height = float(row.half_height) * value
	var capsule := _shape.shape as CapsuleShape3D
	capsule.radius = radius
	capsule.height = maxf(half_height * 2.0, radius * 2.0 + 0.01)
	_body.scale = Vector3.ONE * value
	if _rig == null:
		return
	for id in _feet:
		remove_shape_owner(id)
	_feet = Footprint.attach(self, kind, half_height, value)
	if kind == "rogue_crane":
		_gate = Footprint.box(self, _gate_at(), Vector3(2.54, 2.42, 0.34) * value)
		_feet.append(_gate)


func _gate_at() -> Vector3:
	return Vector3(0, maxf(-2.35, -2.22 + _lift), -6.9) * site_scale


func beat() -> float:
	return 60.0 / float(row.bpm)


func anthem() -> String:
	return String(row.anthem_heavy if phase >= 2 else row.anthem)


func state_name() -> String:
	return ["stalk", "wind", "strike", "weak", "turn", "cue"][state]


func _is_open() -> bool:
	return is_weak()


func is_weak() -> bool:
	return state == State.WEAK


func plating_now() -> float:
	return 0.0 if state == State.WEAK else plating


func knock(direction: Vector3, force: float) -> void:
	# Only the ball that is right there throws it aside. A shot or a blast from afar moves it as it moves any other.
	if leaving and _flat_to_ball().length() <= hull_reach() + THROWN_FROM_M:
		notice("hit")
		_throw_aside(direction)
		return
	if (attack == "haul" or verb_braced) and (state == State.WIND or state == State.STRIKE):
		return
	super.knock(direction, force)


func step_sim(delta: float) -> void:
	_physics_process(delta)


func begin_attack_seq(to_ball: Vector3, seq := -1) -> void:
	if seq >= 0:
		_next = seq % row.attacks.size()
	_begin_attack(to_ball)


func finish_attack_cleanup() -> void:
	_clear_telegraph()


func _physics_process(delta: float) -> void:
	_update_flash(delta)
	_pose(delta)
	if not _in_play() or not is_instance_valid(target):
		_move(delta, Vector3.ZERO)
		return
	_clock += delta
	if leaving:
		_step_home(delta)
		return
	var to_ball := _flat_to_ball()
	match state:
		State.STALK:
			_move(delta, to_ball.normalized() * WALK if to_ball.length() > radius + 4.0 else Vector3.ZERO)
			if _clock >= STALK_BEATS * beat() and is_on_floor():
				_begin_attack(to_ball)
		State.WIND:
			_move(delta, Vector3.ZERO)
			_fill(_clock / (_seconds("wind") + (_seconds("strike") if _is_ring() else 0.0)))
			if _clock >= _seconds("wind"):
				_enter(State.STRIKE)
				_facts_phase(PHASE_STRIKE)
				_hits_this_strike = 0
		State.STRIKE:
			if _is_ring():
				_fill((_seconds("wind") + _clock) / (_seconds("wind") + _seconds("strike")))
			_strike(delta)
			if _clock >= _seconds("strike"):
				_finish_strike()
		State.WEAK:
			_move(delta, Vector3.ZERO)
			if _clock >= WEAK_BEATS * beat():
				_enter(State.STALK)
		State.TURN:
			_move(delta, Vector3.ZERO)
			if _clock >= TURN_SECONDS:
				_enter(State.STALK)
		State.CUE:
			_move(delta, Vector3.ZERO)
			if _clock >= CUE_LEAD:
				_begin_attack(to_ball)


func _is_ring() -> bool:
	return String(ATTACKS[attack].shape) == "ring"


func _seconds(part: String) -> float:
	var seconds := float(ATTACKS[attack][part]) * beat()
	if part == "wind" and _attack_wind < 1.0:
		seconds = maxf(ChallengeDials.TELL_FLOOR, seconds * _attack_wind)
	return seconds


func _finish_strike() -> void:
	if phase >= 2 and attack == String(row.attacks[0]):
		_clear_telegraph()
		_out = 0.0
		if _hook != null:
			_hook.position = _hook_rest
		var next := String(row.attacks[_next])
		if is_instance_valid(_reaction_bus) and _reaction_bus.has_signal("attack_cued"):
			_reaction_bus.attack_cued.emit(kind, ATTACK_IDS[next], CUED_TOTAL)
		_enter(State.CUE)
		if _core != null:
			_show_core()
		return
	_open_weak_window()


func _size(key: String) -> float:
	return float(ATTACKS[attack][key]) * site_scale


func _enter(next: int) -> void:
	state = next
	_clock = 0.0


# Whether it fights now, for whoever points at it.
func in_the_fight() -> bool:
	return not is_dead() and not leaving


func break_attack() -> void:
	if state in [State.WIND, State.STRIKE, State.CUE]:
		_open_weak_window()


func _begin_attack(to_ball: Vector3) -> void:
	if OnTheHook.holds(self) or AttackBudget.at_peace():
		return
	attacks += 1
	attack = String(row.attacks[_next])
	_next = (_next + 1) % row.attacks.size()
	var heading := to_ball if to_ball.length() > 0.5 else -global_basis.z
	heading = heading.normalized()
	_home = global_position
	_attack_wind = _wind_scale()
	AttackBudget.claim(self, _seconds("wind") + (_seconds("strike") if attack in ["drop", "dump"] else 0.0))
	var reach := 4.0
	match attack:
		"sweep":
			var swing := 2.0 * _size("length") / _seconds("strike")
			var aim := PackPressure.lead_aim(target, global_position, _seconds("wind"), swing, _size("reach") + 1.0, radius + Tuning.RADIUS) - global_position
			aim.y = 0.0
			_commit_lane(Threat.Type.LANE, global_position, aim if aim.length() > 0.5 else heading, _size("length"), _size("width"), reach)
		"haul", "harpoon":
			_commit_lane(Threat.Type.LANE, global_position, heading, _size("length"), _size("width"), reach)
		"drop":
			var at := PackPressure.lead_aim(target, global_position, _seconds("wind") + _seconds("strike"), 0.0, 0.0, radius + Tuning.RADIUS)
			_commit_ring(Threat.Type.PROJECTILE, at, _size("radius"), reach)
		"dump":
			var ahead := minf(_size("ahead"), to_ball.length())
			_commit_ring(Threat.Type.PROJECTILE, global_position + heading * ahead, _size("radius"), reach)
		"whip":
			_commit_ring(Threat.Type.INSTANT, global_position, _size("radius"), reach)
	_facts_manage(telegraph())
	if not _atk.is_empty():
		_atk["row"] = String(ATTACK_IDS.get(attack, _atk.get("row", "")))
	wall_carve_active = kind == "rogue_skip" and attack == "dump"
	verb_braced = kind == "rogue_tender" and attack == "harpoon"
	perch_drop_active = kind == "rogue_tender" and attack == "whip"
	set_meta("verb_braced", verb_braced)
	_enter(State.WIND)


func _strike(delta: float) -> void:
	var shape := telegraph()
	if shape == null:
		_open_weak_window()
		return
	var t := clampf(_clock / _seconds("strike"), 0.0, 1.0)
	match attack:
		"sweep":
			_move(delta, Vector3.ZERO)
			var out := 1.0 - absf(1.0 - 2.0 * t)
			_out = out
			var hook: Vector3 = _home + shape.dir * shape.length * out
			if _hook != null:
				_hook.global_position = Vector3(hook.x, _hook.global_position.y, hook.z)
			var flat := _ball() - hook
			flat.y = 0.0
			if _hits_this_strike == 0 and flat.length() <= _size("reach") + 1.0 and shape.contains(_ball()):
				var side: Vector3 = shape.dir.cross(Vector3.UP).normalized()
				_land(side * signf(side.dot(flat) if absf(side.dot(flat)) > 0.01 else 1.0))
		"haul":
			var out := 1.0 - absf(1.0 - 2.0 * t)
			var want: Vector3 = _home + shape.dir * shape.length * out
			var step := want - global_position
			step.y = 0.0
			# Held back on its way, it goes on at the pace of its charge and never makes up for it at one stroke.
			var pace: float = shape.length * 2.0 / _seconds("strike")
			_move(delta, (step / maxf(delta, 0.0001)).limit_length(pace * HAUL_HURRIES))
			var leg := 0 if t < 0.5 else 1
			if _hits_this_strike <= leg and _flat_to_ball().length() <= radius + 1.6 and shape.contains(_ball()):
				_hits_this_strike = leg
				_land(shape.dir * (1.0 if leg == 0 else -1.0))
		"harpoon":
			_move(delta, Vector3.ZERO)
			_out = 1.0 - absf(1.0 - 2.0 * t)
			if _hits_this_strike == 0 and shape.contains(_ball()):
				var home := -_flat_to_ball()
				_land(home.normalized() if home.length() > 0.1 else Vector3.ZERO)
		_:
			_move(delta, Vector3.ZERO)
			if _hits_this_strike == 0 and t >= 1.0 - delta / maxf(_seconds("strike"), 0.0001):
				_hits_this_strike = 1
				if kind == "rogue_skip" and attack == "dump":
					_trigger_carve_collapse(shape.global_position)
				elif kind == "rogue_tender" and attack == "whip":
					_trigger_perch_drop(shape.global_position)
				if shape.contains(_ball()):
					_land(way_off(shape.global_position))


func _trigger_carve_collapse(at: Vector3) -> void:
	carve_collapse_count += 1
	last_carve_at = at
	biome_synergy.emit(kind, "wall_carve_collapse", at)
	if world_root != null:
		var world_node = world_root.get_node_or_null("World")
		if world_node != null:
			if world_node.get("activities") != null and world_node.activities.has_method("carve_near"):
				world_node.activities.carve_near(at, CARVE_COLLAPSE_REACH)
			if world_node.get("ctx") != null and world_node.ctx.get("events") != null:
				world_node.ctx.events.world_fact.emit("wall_carve_collapse", at)


func _trigger_perch_drop(at: Vector3) -> void:
	perch_drop_count += 1
	verb_braced = false
	set_meta("verb_braced", false)
	biome_synergy.emit(kind, "verb_brace_perch_drop", at)
	if world_root != null:
		var world_node = world_root.get_node_or_null("World")
		if world_node != null and world_node.get("ctx") != null and world_node.ctx.get("events") != null:
			world_node.ctx.events.world_fact.emit("perch_dropped", at)


# The push a landed `id` attack asks for, pointing along `direction`.
static func strike_push(id: String, direction: Vector3) -> Vector3:
	return direction * float(ATTACKS[id].shove) + Vector3.UP * 4.0


# Which way a blow with its middle here throws the ball: out of it. A ball right under it has no way
# out of its own, so it goes away from the machine that dealt the blow.
func way_off(middle: Vector3) -> Vector3:
	var out := _ball() - middle
	out.y = 0.0
	if out.length() < RIGHT_UNDER:
		out = _flat_to_ball()
	return out.normalized() if out.length() > 0.1 else -global_basis.z


# No blow of theirs stops a rolling ball: what would point against its way goes to the side instead,
# to the side it already points to. Straight against it, that is the side with more room.
func past_the_ball(direction: Vector3) -> Vector3:
	var way: Vector3 = target.planar_velocity()
	if direction == Vector3.ZERO or way.length() < STANDS or direction.dot(way) >= 0.0:
		return direction
	way = way.normalized()
	var side := direction - way * direction.dot(way)
	if side.length() < HEAD_ON:
		var right := way.cross(Vector3.UP)
		side = right if _room(right) >= _room(-right) else -right
	return side.normalized()


func _room(way: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(_ball(), _ball() + way * ROOM_M, Hitscan.WORLD))
	return ROOM_M if hit.is_empty() else _ball().distance_to(hit.position)


func _land(direction: Vector3) -> void:
	direction = past_the_ball(direction)
	if not attack in ["drop", "dump", "whip"]:
		_hits_this_strike += 1
	hits_landed += 1
	landed_attack = String(ATTACK_IDS.get(attack, ""))
	deal_big_hit(strike_push(attack, direction))


func _open_weak_window() -> void:
	_clear_telegraph()
	if _hook != null:
		_hook.position = _hook_rest
	_out = 0.0
	wall_carve_active = false
	verb_braced = false
	perch_drop_active = false
	set_meta("verb_braced", false)
	weak_windows += 1
	_enter(State.WEAK)


func _fill(value: float) -> void:
	var shown := telegraph()
	if shown != null:
		shown.set_progress(value)


static func _dress_painted(mat: StandardMaterial3D, tile := 2.0) -> StandardMaterial3D:
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / maxf(tile, 0.25)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _build_body() -> void:
	_shape = CollisionShape3D.new()
	_shape.shape = CapsuleShape3D.new()
	add_child(_shape)
	_base_color = Palette.BRASS
	_material = _dress_painted(Palette.solid(_base_color), 2.2)
	_body = Node3D.new()
	_body.name = "RogueBody"
	_visual_parent().add_child(_body)
	_core_material = _dress_painted(Palette.solid(Palette.VERDIGRIS), 1.6)
	if _build_model():
		return
	var plate_material := _dress_painted(_plate_material(), 2.0)
	var h := float(row.half_height)
	var r := float(row.radius)
	match kind:
		"rogue_crane":
			_box(Vector3(r * 1.6, 0.8, r * 1.6), Vector3(0.0, -h + 0.4, 0.0), _material)
			_cylinder(0.45, h * 1.8, Vector3(0.0, 0.0, 0.0), _material)
			_box(Vector3(0.7, 0.6, 7.0), Vector3(0.0, h - 0.3, -2.6), _material)
			_hook = _box(Vector3(1.4, 1.2, 1.4), Vector3(0.0, h - 2.6, -5.6), _dress_painted(Palette.solid(Palette.CHARCOAL), 1.8))
			_hook_rest = _hook.position
			_cylinder(0.06, 1.8, Vector3(0.0, h - 1.3, -5.6), _dress_painted(Palette.solid(Palette.CABLE), 1.4))
			_core = _sphere(0.9, Vector3(0.0, h - 0.6, 1.6))
		"rogue_skip":
			_box(Vector3(r * 1.7, h * 1.1, r * 1.9), Vector3(0.0, 0.1, 0.0), _material)
			for side in [-1.0, 1.0]:
				for end in [-1.0, 1.0]:
					var wheel := _cylinder(0.55, 0.4, Vector3(side * r * 0.9, -h + 0.55, end * r * 0.6), _dress_painted(Palette.solid(Palette.CHARCOAL), 1.8))
					wheel.rotation.z = PI * 0.5
			_core = _sphere(0.8, Vector3(0.0, 0.3, r * 1.0))
		_:
			var drum := _cylinder(r * 0.8, r * 1.5, Vector3(0.0, 0.2, 0.0), _material)
			drum.rotation.z = PI * 0.5
			for side in [-1.0, 1.0]:
				_box(Vector3(0.4, h * 1.2, 0.4), Vector3(side * r * 0.7, -h * 0.5, 0.0), _material)
			_box(Vector3(0.4, 0.4, 5.0), Vector3(0.0, h * 0.6, -2.4), _material)
			_core = _sphere(0.7, Vector3(0.0, 0.2, -r * 0.85))
	for side in [-1.0, 1.0]:
		var plate := _box(Vector3(r * 0.9, h * 0.9, 0.3), _core.position + Vector3(side * 0.7, 0.0, -0.6 if kind != "rogue_crane" else 0.6), plate_material)
		_plates.append({"node": plate, "side": side, "rest": plate.position})
	var brass := _dress_painted(Palette.solid(Palette.BRASS), 1.6)
	var hazard := _dress_painted(Palette.solid(Palette.HAZARD, FlashGuard.spike(0.7, 1.8)), 1.6)
	_governor_fallback = Node3D.new()
	_governor_fallback.name = "GovernorFallback"
	_governor_fallback.position = Vector3(0.0, h + 0.3, 0.6)
	_body.add_child(_governor_fallback)
	var flyball_mesh := _counterweight_mesh(0.3)
	for side in [-1.0, 1.0]:
		var weight_mi := MeshInstance3D.new()
		weight_mi.name = "Flyball%s" % ("L" if side < 0.0 else "R")
		weight_mi.mesh = flyball_mesh
		weight_mi.position = Vector3(side * 0.45, 0.2, 0.0)
		weight_mi.set_surface_override_material(0, brass)
		if flyball_mesh.get_surface_count() > 1:
			weight_mi.set_surface_override_material(1, hazard)
		_governor_fallback.add_child(weight_mi)
	var spindle := MeshInstance3D.new()
	spindle.name = "GovernorSpindle"
	spindle.mesh = _cylinder_mesh(0.08, 0.9)
	spindle.material_override = brass
	_governor_fallback.add_child(spindle)
	_cylinder(0.12, 1.4, Vector3(r * 0.6, h - 0.3, 0.9), _dress_painted(Palette.solid(Palette.RUST), 1.8))
	_stamp("No. " + String(row.crew), Vector3(r * 0.9 + 0.05, 0.4, 0.0), 64)
	_stamp("HIRED", Vector3(r * 0.9 + 0.05, -0.4, 0.0), 40)


func _build_model() -> bool:
	var scene := _model_scene(kind)
	if scene == null:
		return false
	var model: Dictionary = MODELS[kind]
	_base_color = Color.WHITE
	_material = _dress_painted(Palette.solid(Color.WHITE), 2.4)
	_material.vertex_color_use_as_albedo = true
	if kind == "rogue_tender":
		_material.rim_enabled = true
		_material.rim = 0.7
	var plate_material := _dress_painted(_plate_material(mask_texture([Color.BLACK], 1)), 1.8)
	plate_material.vertex_color_use_as_albedo = true
	_body.add_child(scene)
	_rig = scene.find_child("Skeleton3D", true, false) as Skeleton3D
	for part in MODEL_BONES + model.moving:
		_bones[part] = _rig.find_bone(String(model.bone) + part)
	for part in MODEL_PARTS:
		var mi := scene.find_child(String(model.prefix) + part, true, false) as MeshInstance3D
		match part:
			"Hull": mi.material_override = _material
			"Armour": mi.material_override = plate_material
			"Core":
				_core = mi
				mi.material_override = _core_material
	for leaf: String in ["PlateLeft", "PlateRight"]:
		_crack_leaf(_rig, String(model.bone) + leaf, model.cracks[leaf], model.cracks.out, model.cracks.size)
	if model.has("lamp"):
		_lamp = RogueLamp.fit(model.lamp)
		_body.add_child(_lamp)
	return true


static func _model_scene(model_kind: String) -> Node3D:
	var model: Dictionary = MODELS[model_kind]
	var path := String(model.path)
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	var scene := packed.instantiate() as Node3D if packed != null else null
	if scene != null and _model_ok(scene, model):
		return scene
	if scene != null:
		scene.free()
	if not _model_warned.has(model_kind):
		push_warning("rogue: missing or malformed " + path + "; using primitive fallback")
		_model_warned[model_kind] = true
	return null


static func _model_ok(scene: Node3D, model: Dictionary) -> bool:
	var rig := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		return false
	for part in MODEL_BONES + model.moving:
		if rig.find_bone(String(model.bone) + part) < 0:
			return false
	for part in MODEL_PARTS:
		var mi := scene.find_child(String(model.prefix) + part, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() != 1:
			return false
		var material := mi.mesh.surface_get_material(0)
		if material == null or material.resource_name != MODEL_PARTS[part] or (part != "Core" and mi.skin == null):
			return false
	return true


func _bone(part: String, offset: Vector3, turn := Quaternion.IDENTITY) -> void:
	var index: int = _bones[part]
	_rig.set_bone_pose_position(index, _rig.get_bone_rest(index).origin + offset)
	_rig.set_bone_pose_rotation(index, turn)


func _pose_model(delta: float, blend: float) -> void:
	var weak := state == State.WEAK
	_open = lerpf(_open, PLATE_OPEN if weak else 0.0, blend)
	_bone("PlateLeft", Vector3.ZERO, Quaternion(Vector3.UP, -_open))
	_bone("PlateRight", Vector3.ZERO, Quaternion(Vector3.UP, _open))
	var turning := state == State.TURN
	if turning:
		var turn_hz := FlashGuard.rate(40.0 / TAU) * TAU
		_open = 0.25 if MotionPrefs.reduced_motion else (0.25 + 0.15 * sin(_clock * turn_hz))
		_bone("PlateLeft", Vector3.ZERO, Quaternion(Vector3.UP, -_open))
		_bone("PlateRight", Vector3.ZERO, Quaternion(Vector3.UP, _open))
	_fold = move_toward(_fold, 1.0 if leaving else 0.0, delta / FOLD_S)
	var fold := smoothstep(0.0, 1.0, _fold)
	if not MotionPrefs.reduced_motion and not leaving:
		_spin = fmod(_spin + GOVERNOR_SPIN * delta * (0.3 if weak else (4.0 if turning else 1.0)), TAU)
	_bone("Governor", Vector3.ZERO, Quaternion(Vector3.UP, _spin))
	var shown := telegraph()
	var length: float = shown.length if shown != null and shown.shape == Telegraph.Shape.LANE else 0.0
	var reach := -maxf(0.0, _out * length / site_scale - float(MODELS[kind].reach))
	var fill := clampf(_clock / maxf(_seconds("wind"), 0.0001), 0.0, 1.0) if state == State.WIND else 0.0
	match kind:
		"rogue_crane":
			_bone("Hook", Vector3(0.0, 0.0, reach))
			var lift := 0.0
			if attack == "drop":
				lift = 1.2 * fill if state == State.WIND else (-1.4 if state == State.STRIKE else 0.0)
			_lift = lerpf(_lift, lift, blend)
			_bone("Leaf", Vector3(0.0, _lift, 0.0))
			if _gate >= 0 and not is_equal_approx(shape_owner_get_transform(_gate).origin.y, _gate_at().y):
				shape_owner_set_transform(_gate, Transform3D(Basis.IDENTITY, _gate_at()))
		"rogue_skip":
			var moved := global_position - _last if _last.is_finite() else Vector3.ZERO
			moved.y = 0.0
			_roll = fmod(_roll + moved.dot(-global_basis.z) / (WHEEL_RADIUS * site_scale), TAU)
			for wheel in ["Wheel0", "Wheel1", "Wheel2", "Wheel3"]:
				_bone(wheel, Vector3.ZERO, Quaternion(Vector3.RIGHT, -_roll))
			var tipped := attack == "dump" and state != State.STALK
			_tip = lerpf(_tip, (-0.7 * (fill if state == State.WIND else 1.0)) if tipped else 0.0, blend)
			_bone("Bucket", Vector3.UP * (LID_UP * fold + LID_SWING * sin(PI * fold)), Quaternion(Vector3.BACK, PI * fold) * Quaternion(Vector3.RIGHT, _tip))
		"rogue_tender":
			var up := Quaternion(Vector3.RIGHT, BOOM_UP * fold)
			var pivot := _rig.get_bone_rest(_bones["Boom"]).origin
			var tip := _rig.get_bone_rest(_bones["Harpoon"]).origin
			_bone("Boom", Vector3.ZERO, up)
			_bone("Harpoon", pivot + up * (tip + Vector3(0.0, 0.0, reach) - pivot) - tip, up)
			_move_boom(up, pivot * site_scale)
			var reel := 3.0 if attack == "harpoon" and state == State.STRIKE else 1.0
			if attack == "whip" and state != State.STALK and state != State.WEAK:
				reel = 1.0 + 3.0 * (fill if state == State.WIND else 1.0)
			_roll = fmod(_roll + GOVERNOR_SPIN * 0.4 * (0.0 if leaving else reel) * delta, TAU)
			_bone("Spool", Vector3.ZERO, Quaternion(Vector3.RIGHT, _roll))
	_last = global_position


# What the ball meets of the boom goes where it is drawn. In between, and while the ball is right there, it meets nothing,
# so the boom never swings into it.
func _move_boom(up: Quaternion, pivot: Vector3) -> void:
	var id: int = _feet[BOOM_PART]
	if _fold > 0.0 and _fold < 1.0:
		shape_owner_set_disabled(id, true)
	elif is_shape_owner_disabled(id) and is_instance_valid(target):
		Footprint.turn_part(self, id, BOOM_PART, up, pivot, site_scale)
		shape_owner_set_disabled(id, Footprint.gap(self, _ball()) < BOOM_CLEAR_M)


func _box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	return _part(_box_mesh(size), at, material)


func _cylinder(cylinder_radius: float, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	return _part(_cylinder_mesh(cylinder_radius, height), at, material)


func _sphere(sphere_radius: float, at: Vector3) -> MeshInstance3D:
	return _part(_core_mesh(sphere_radius), at, _core_material)


static func _box_mesh(size: Vector3) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bevel := minf(0.08, minf(size.x, minf(size.y, size.z)) * 0.18)
	Projectile.add_bevel_box(st, Vector3.ZERO, size, bevel)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_name(0, "rogue_plate")
	return mesh


static func _cylinder_mesh(cylinder_radius: float, height: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bevel := minf(0.05, minf(cylinder_radius * 0.25, height * 0.20))
	Projectile.add_bevel_cyl(st, Vector3.ZERO, cylinder_radius, cylinder_radius, height, 12, bevel)
	if height >= 0.4 and cylinder_radius >= 0.12:
		var lip := minf(height * 0.16, 0.14)
		Projectile.add_bevel_ring(st, Vector3(0.0, height * 0.34, 0.0), cylinder_radius * 0.84, cylinder_radius, lip, 12, bevel * 0.5)
		Projectile.add_bevel_ring(st, Vector3(0.0, -height * 0.34, 0.0), cylinder_radius * 0.84, cylinder_radius, lip, 12, bevel * 0.5)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_name(0, "rogue_drum")
	return mesh


static func _core_mesh(sphere_radius: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := sphere_radius
	Projectile.add_bevel_cyl(st, Vector3.ZERO, r * 0.88, r * 0.88, r * 1.12, 10, r * 0.12)
	Projectile.add_bevel_cyl(st, Vector3(0.0, r * 0.72, 0.0), r * 0.76, r * 0.42, r * 0.44, 10, r * 0.06)
	Projectile.add_bevel_cyl(st, Vector3(0.0, -r * 0.72, 0.0), r * 0.42, r * 0.76, r * 0.44, 10, r * 0.06)
	Projectile.add_bevel_ring(st, Vector3.ZERO, r * 0.78, r, r * 0.28, 10, r * 0.04)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_name(0, "rogue_core")
	return mesh


static func _counterweight_mesh(weight_radius: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_band := SurfaceTool.new()
	st_band.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := weight_radius
	Projectile.add_bevel_cyl(st_body, Vector3.ZERO, r * 0.84, r * 0.84, r * 1.36, 8, r * 0.14)
	Projectile.add_bevel_ring(st_band, Vector3.ZERO, r * 0.78, r, r * 0.42, 8, r * 0.06)
	st_body.generate_tangents()
	st_body.commit(mesh)
	mesh.surface_set_name(0, "flyball_body")
	st_band.generate_tangents()
	st_band.commit(mesh)
	mesh.surface_set_name(1, "flyball_band")
	return mesh


func _part(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	_body.add_child(instance)
	return instance


func _stamp(text: String, at: Vector3, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.01
	label.modulate = Palette.LEDGER
	label.outline_modulate = Palette.CHARCOAL
	label.position = at
	label.rotation.y = PI * 0.5
	_body.add_child(label)


func _pose(delta: float) -> void:
	if _core == null:
		return
	var weak := state == State.WEAK
	var blend := 1.0 - exp(-14.0 * delta)
	if _rig != null:
		_body.basis = Basis.from_scale(Vector3.ONE * site_scale)
		_pose_model(delta, blend)
		_rock(delta)
	elif is_instance_valid(_governor_fallback) and not MotionPrefs.reduced_motion:
		var rate := 0.3 if weak else (4.0 if state == State.TURN else (2.2 if state == State.WIND else 1.0))
		_spin = fmod(_spin + GOVERNOR_SPIN * delta * rate, TAU)
		_governor_fallback.rotation.y = _spin
	for entry in _plates:
		var plate: MeshInstance3D = entry["node"]
		var side: float = entry["side"]
		var rest: Vector3 = entry["rest"]
		plate.position = plate.position.lerp(rest + Vector3(side * (0.9 if weak else 0.0), 0.0, 0.0), blend)
		plate.rotation.y = lerpf(plate.rotation.y, side * (0.9 if weak else 0.0), blend)
	_show_core()
	if _lamp != null:
		_lamp.burn(lamp_burns(), delta)
	if not is_instance_valid(target):
		return
	if state == State.STALK or (state == State.WIND and attack != "whip"):
		var to := _flat_to_ball()
		var shown := telegraph()
		if state == State.WIND and shown != null:
			to = shown.dir if shown.shape == Telegraph.Shape.LANE else shown.global_position - global_position
			to.y = 0.0
		if to.length() > 0.5:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-8.0 * delta))


# Its lamp burns from the first of the mark until the blow is over.
func lamp_burns() -> bool:
	return telegraph() != null and state in [State.WIND, State.STRIKE]


# What has a lamp warns with it, and its core stays dark until the plates open on it.
func _show_core() -> void:
	var weak := state == State.WEAK
	var winding := state == State.WIND and _lamp == null
	var hz := FlashGuard.rate(18.0 / TAU) * TAU
	var pulse := 1.0 if MotionPrefs.reduced_motion else (1.0 + 0.12 * sin(SimClock.display_msec() * 0.001 * hz))
	var wind_fill := clampf(_clock / maxf(_seconds("wind"), 0.0001), 0.0, 1.0) if winding and not attack.is_empty() else 0.0
	var wind_scale := lerpf(1.0, 1.15, wind_fill) if winding else 1.0
	_core.scale = Vector3.ONE * (1.5 * pulse if weak else (1.3 if state == State.CUE else wind_scale))
	_core.material_override = _weak_material() if weak else (_cue_material() if state == State.CUE else (_wind_material(wind_fill) if winding else _core_material))


var _weak: StandardMaterial3D
var _cue: StandardMaterial3D
var _wind: StandardMaterial3D


func _wind_material(fill: float) -> StandardMaterial3D:
	if _wind == null:
		_wind = _dress_painted(Palette.solid(Palette.HAZARD, 0.8), 1.6)
	var tint := Palette.VERDIGRIS.lerp(Palette.HAZARD, clampf(fill, 0.3, 1.0))
	_wind.albedo_color = tint
	_wind.emission = tint
	_wind.emission_energy_multiplier = FlashGuard.spike(0.45, lerpf(0.5, 1.35, fill))
	return _wind


func _cue_material() -> StandardMaterial3D:
	if _cue == null:
		_cue = _dress_painted(Palette.solid(Palette.BRASS, 1.0), 1.6)
	_cue.emission_energy_multiplier = FlashGuard.spike(1.2, 4.0)
	return _cue


func cue_showing() -> bool:
	return state == State.CUE and _core != null and _core.material_override == _cue


func _weak_material() -> StandardMaterial3D:
	if _weak == null:
		_weak = _dress_painted(Palette.solid(Palette.live(), 1.0), 1.6)
	_weak.emission_energy_multiplier = FlashGuard.spike(1.2, 4.0)
	return _weak
