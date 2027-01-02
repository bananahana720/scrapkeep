extends Node3D

# The bell of a won yard: an optional fight for a pot. Every ring sends a crew with one elite, and only that elite's fall
# fills the pot by a step. While an elite stands the bell takes the next ring and the pot is shut; once none stands the
# bell is done and the pot can be taken. One ring is safe: a hit costs its health and no more. From the second ring on
# everything is at stake until the last elite falls: one hit that lands spills the whole pot and ends the bell.
# One brass hoop is one ring, and in it stands what that ring adds to the pot. It hangs over the bell, rides over the
# elite it sent, and flies over the pot when that one falls. A cord ties every hoop that was rung to the pot. The hoops still on the bell are gone as soon as it takes no more. A steel lid shuts the pot, and the line on the
# ground leads to it only while it pays. A red, tipped hoop is one that a hit can cost: those left on the bell after the first
# ring, and every hoop from the second on. A spill drops them all to the ground.

const Activities := preload("res://src/world/activities.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const DamageFamilies := preload("res://src/combat/damage_families.gd")
const Palette := preload("res://src/core/palette.gd")
const LoopTally := preload("res://src/core/loop_tally.gd")
const WaveCross := preload("res://src/world/wave_cross.gd")
const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SluiceWheel := preload("res://src/world/sluice_wheel.gd")
const EventDirector := preload("res://src/world/event_director.gd")

const BELL_GLB := "res://assets/models/world_one/overtime_bell.glb"
const POT_GLB := "res://assets/models/world_one/overtime_pot.glb"
const SLUICE_GLB := "res://assets/models/world_one/overtime_sluice_wheel.glb"
const GUIDE_ARC_SEGS := 20
const BELL_SWING_DECAY := 3.4
const BELL_SWING_FREQ := 11.0
const POT_POP_DECAY := 5.5
const WHEEL_SPIN_WARN := 1.4
const WHEEL_SPIN_FLOOD := 5.2


const MAX_RINGS := 3
const PROP_SIDE_M := 9.0
const SLUICE_UP_M := 14.0
const TOUCH_M := 2.9
const TOUCH_GAP_S := 0.8
# How far the ball has to be from the bell before it takes another ring, so that a bounce off it stakes nothing.
const BELL_CLEAR_M := 9.0
const SLUICE_WARN_S := 4.0
const FLOOD_S := [2.0, 3.0, 5.0, 7.0]
const FLOOD_CARRY := 1.4
const FLOOD_ACCEL := 4.0
const FLOOD_KNOCK := 9.0
const FLOOD_KNOCK_GAP_S := 0.25
const WET_S := 8.0
const ARC_JUMP_M := 8.0
const ARC_JUMP_SHARE := 0.6
const ELITE_KIND := "plated_brute"
const WORLD_ELITES := {
	1: "plated_brute",
	2: "pit_jaw",
	3: "ballast_heavy",
}
# Without it the elite falls to the first ram, before it has used what it brings.
const ELITE_HEALTH := 3.0
const SPILL_OUT_M_S := 5.0
const SPILL_UP_M_S := 6.0
const SPILL_FALL := 22.0
const SPILL_REST_M := 0.2
const SPILL_LIES_S := 2.5
const SPILL_SINKS := 1.5
const SPILL_GONE_M := 4.5
const OVERTIME_SEQ := 910000
const WAVE_CROSS_HOLD_S := 1.5
const HOOP_INNER_M := 0.62
const HOOP_OUTER_M := 0.80
# The row of hoops over the bell and over the pot, side by side as the player sees them.
const ROW_OVER_BELL_M := 5.8
const ROW_OVER_LID_M := 1.1
const ROW_GAP := 0.3
# Every prize is drawn this wide, times its share.
const PRIZE_WIDE_M := 4.4
const PRIZE_SIZE := 0.38
const CORD_M := 0.28
# A dark edge, so that it stands out from sand and haze as from rock.
const CORD_EDGE_M := 0.46
# Its foot over the middle of the hoop, so that from below the near rim passes under it.
const PRIZE_FOOT_M := 0.72
# So often the hoops are held against what the pot pays now.
const PRIZE_LOOK_S := 0.25
const SECOND_SIZE := 0.17
# The dark edge round the third prize, which can be as pale as the wall behind it.
const PRIZE_EDGE_M := 0.08
# So far apart are the outlines of two prizes of one hoop.
const PRIZE_GAP_M := 0.16
# The ball looks up at them this steeply from near by: the rise over the way.
const LOOK_UP := 0.65
const HOOP_ON_BELL := 1.7
const HOOP_ON_ELITE := 2.2
const HOOP_OVER_M := 0.9
# A wide one hangs higher over an elite, by this share of what it is wider.
const WIDE_HIGHER := 0.35
# What is drawn of a hoop under its middle, with a tipped side.
const HOOP_UNDER_M := 0.5
# Where a hoop or its prizes would be in the rock, the row goes up or along to the nearest place where all of it has room.
const ROOM_UPS: Array[float] = [0.0, 1.5, 3.0, 4.5, 6.0, 8.0]
const ROOM_ASIDES: Array[float] = [-10.0, -8.0, -6.0, -4.0, -2.0, 0.0, 2.0, 4.0, 6.0, 8.0, 10.0]
# More than all hoops of a row can go together.
const REACH_MOST_M := 1000.0
# A new place has this much to spare, so that a row at the edge of one does not go to and fro.
const ROOM_SPARE_M := 0.5
# The player and the row have not moved as long as they are so near to where they were.
const SAME_PLACE_M := 0.5
const SOLID_MASK := 1
# What counts as a post: so tall, no wider, and so far before a row it can hide it.
const POST_TALL_M := 4.0
const POST_WIDE_M := 7.0
const POST_BEFORE_M := 16.0
# A place is this much worse for a hoop that is stuck than for a part of a prize that a post hides.
const STUCK_COSTS := 100
# The parts of a prize's width that are looked at for that.
const SEEN_PARTS: Array[float] = [-0.3, 0.0, 0.3]
const EDGE := preload("res://assets/shaders/prize_edge.gdshader")
const EDGE_COPIES := 16
const ELITE_WIDE_M := 3.0
const HOOP_ON_POT := 2.2
const HOOP_RATE := 9.0
# A hoop that a hit can cost is tipped and sways; a safe one lies level.
const HOOP_TIPS := 0.5
const HOOP_SWAYS := 4.0
# Farther, and a prize would show its end and cover the one beside it.
const HOOP_TURNS := 0.15
const POT_GROWS := 0.12
const LID_UP_M := 4.25
const LID_RADIUS_M := 1.1
const WATER_ALPHA := 0.45
const WARN_ALPHA := 0.15
const ACTIVE_STATES := ["offered"]
const ACTIVE_SLUICE_STATES := ["warning", "flooding"]


# Hoops that look for room together: the row of the bell, that of the pot, or the one over an elite.
class Room:
	var hoops: Array[MeshInstance3D] = []
	var size := 1.0
	var over_elite := false
	# How far each hangs from its usual place: along the row and up.
	var shift: Array[Vector2] = []
	var looked := -INF
	# What the last search began with. As long as it is the same, the answer is.
	var eye := Vector3.INF
	var middle := Vector3.INF
	var saw: Array[float] = []
	# The search: one hoop at one height each tick.
	var nth := 0
	var level := 0
	var highest := 0.0
	var near: Array[AABB] = []
	var before: Array[AABB] = []
	var costs: Array[PackedFloat64Array] = []
	var froms: Array[PackedInt32Array] = []
	var best: Array[Vector2] = []
	var worst := 0
	var reach := 0.0

	static func of(these: Array[MeshInstance3D], scale: float, elite := false) -> Room:
		var room := Room.new()
		room.hoops = these
		room.size = scale
		room.over_elite = elite
		return room


class Elite:
	var ref: WeakRef
	var hoop: MeshInstance3D
	# From its middle up to its hoop.
	var up := 0.0
	var room: Room

	func body() -> Node3D:
		var held: Variant = ref.get_ref()
		return held if held is Node3D else null


var ctx
var state := ""
var rings := 0
# How many elites have fallen: what the pot holds.
var filled := 0
var centre := Vector3.ZERO
var radius := 26.0
var flow_dir := Vector3.FORWARD
var sluice := ""
var sluice_left := 0.0
var flood_left := 0.0
var cashed := false
var _row := {}
var _facing := 0.0
var _touched := {}
var _bell_clear := true
# True from the second ring on, also when an elite gives its ring back, until none is left.
var _staked := false
var _clock := 0.0
var _knock_wait := 0.0
var _crew: Array = []
# The elite of each ring that still stands.
var _elites: Array[Elite] = []
var _soaked: Array = []
var _conducting := false
var _props: Node3D
var _bell: Node3D
var _bell_head: Node3D
var _pot: MeshInstance3D
var _pot_post: Node3D
var _pot_glow: MeshInstance3D
var _pot_glow_mat: StandardMaterial3D
var _wheel: Node3D
var _wheel_spin_node: Node3D
var _water: MeshInstance3D
var _water_mat: StandardMaterial3D
var _water_rim: MeshInstance3D
var _water_rim_mat: StandardMaterial3D
var _pot_next: MeshInstance3D
# What each ring adds to the pot, as meshes.
var _prizes: Array[Array] = []
# Which ring's prize hangs in which hoop.
var _prize_of: Dictionary[MeshInstance3D, int] = {}
var _wide_of: Dictionary[MeshInstance3D, float] = {}
var _high_of: Dictionary[MeshInstance3D, float] = {}
# How far up and along each row hangs from its usual place.
var _bell_room: Room
var _pot_room: Room
var _searching: Room
var _cords: Array[MeshInstance3D] = []
var _bell_hoops: Array[MeshInstance3D] = []
var _pot_hoops: Array[MeshInstance3D] = []
var _spilled_at := 0.0
var _prizes_looked := 0.0
# The hoops of a spilled pot, each with its speed.
var _spilled: Dictionary[MeshInstance3D, Vector3] = {}
var _lid: MeshInstance3D
var _tier_rings: Array[MeshInstance3D] = []
var _tier_ring_mats: Array[StandardMaterial3D] = []
var _guide_arc: MeshInstance3D
var _bell_swing := 0.0
var _bell_swing_t := 0.0
var _pot_pop := 0.0
var _mesh_cache := {}

signal changed(state: String, rings: int)


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Overtime"
	ctx.events.enemy_struck.connect(_on_enemy_struck)
	var events: GameEvents = ctx.events
	var _wired := events.player_blow.connect(_on_player_blow)
	set_physics_process(false)


func enabled() -> bool:
	return ctx != null and ctx.player != null and ctx.player.get("tuning") != null \
		and ctx.player.tuning.option("overtime") == "on"


func offer(at: Vector3, facing: float, lock: Dictionary) -> void:
	clear()
	_row = lock.get("overtime", {}).duplicate()
	if _row.is_empty() or not enabled():
		return
	_row["waves"] = lock.get("waves", [])
	centre = at
	_facing = facing
	radius = float(lock.get("radius_m", 26.0))
	var flow: Array = _row.get("flow", [])
	flow_dir = Vector3(float(flow[0]), 0.0, float(flow[2])).normalized() if flow.size() == 3 \
		else Vector3(cos(facing), 0.0, sin(facing))
	state = "offered"
	rings = 0
	filled = 0
	sluice = "ready"
	set_physics_process(true)
	_build_props()
	ctx.events.world_fact.emit("overtime_offered", _bell.global_position)
	changed.emit(state, rings)


func clear() -> void:
	state = ""
	rings = 0
	filled = 0
	sluice = ""
	sluice_left = 0.0
	flood_left = 0.0
	cashed = false
	_touched.clear()
	_bell_clear = true
	_staked = false
	_crew.clear()
	_elites.clear()
	_soaked.clear()
	if _props != null:
		_props.queue_free()
	_props = null
	_bell = null
	_bell_head = null
	_pot = null
	_pot_post = null
	_pot_glow = null
	_pot_glow_mat = null
	_wheel = null
	_wheel_spin_node = null
	_water = null
	_water_mat = null
	_water_rim = null
	_water_rim_mat = null
	_pot_next = null
	_guide_arc = null
	_bell_swing = 0.0
	_bell_swing_t = 0.0
	_pot_pop = 0.0
	_bell_hoops.clear()
	_cords.clear()
	_prize_of.clear()
	_wide_of.clear()
	_high_of.clear()
	_bell_room = Room.of(_bell_hoops, HOOP_ON_BELL)
	_pot_room = Room.of(_pot_hoops, HOOP_ON_POT)
	_searching = null
	_pot_hoops.clear()
	_spilled.clear()
	_lid = null
	_tier_rings.clear()
	_tier_ring_mats.clear()
	set_physics_process(false)


func takes_rings() -> bool:
	return state == "offered" and rings < MAX_RINGS and (rings == 0 or not _elites.is_empty())


func pays() -> bool:
	return state == "offered" and filled > 0 and _elites.is_empty()


# Whether a hit on the ball would spill the pot now.
func at_stake() -> bool:
	return state == "offered" and _staked and not _elites.is_empty()


func ring() -> bool:
	if not takes_rings():
		return false
	rings += 1
	var elite := _land_wave() as EnemyBase
	if elite == null:
		rings -= 1
		return false
	_send_elite(elite)
	_staked = _staked or rings > 1
	_bell_swing = 0.55
	_bell_swing_t = 0.0
	LoopTally.note(ctx.run, "overtime")
	ctx.events.world_fact.emit("overtime_rung", _bell.global_position)
	_dress_pot()
	changed.emit(state, rings)
	return true


func _send_elite(body: EnemyBase) -> void:
	var elite := Elite.new()
	elite.ref = weakref(body)
	elite.hoop = _bell_hoops.pop_back()
	elite.room = Room.of([elite.hoop], HOOP_ON_ELITE, true)
	# The hoop takes the place of the mark that every elite wears.
	EliteAffixes.hide_mark(body)
	elite.up = _top_of(body) + HOOP_OVER_M
	_elites.append(elite)
	var _wired := body.died.connect(func(_at: Vector3, _scrap: int) -> void: _elite_fell(body), CONNECT_ONE_SHOT)


func _elite_fell(body: Node3D) -> void:
	var nth := _elites.find_custom(func(elite: Elite) -> bool: return elite.body() == body)
	if state != "offered" or nth < 0:
		return
	_pot_hoops.append(_elites[nth].hoop)
	_elites.remove_at(nth)
	filled += 1
	_pot_pop = 0.42
	var events: GameEvents = ctx.events
	events.world_fact.emit("overtime_filled", _pot.global_position)
	_dress_pot()
	changed.emit(state, rings)


func _on_player_blow(blow: Dictionary) -> void:
	if at_stake() and float(blow.get("lost", 0.0)) > 0.0 and blow.get("source", "") not in DamageRule.ITS_OWN:
		_spill()


func _spill() -> void:
	_spilled_at = _clock
	var loose := _pot_hoops.duplicate()
	for elite in _elites:
		loose.append(elite.hoop)
	for i in loose.size():
		_tint(loose[i], Palette.STEEL)
		var way := TAU * (float(i) + 0.5) / float(loose.size())
		_spilled[loose[i]] = Vector3(cos(way) * SPILL_OUT_M_S, SPILL_UP_M_S, sin(way) * SPILL_OUT_M_S)
	_pot_hoops.clear()
	_elites.clear()
	filled = 0
	state = "spent"
	var events: GameEvents = ctx.events
	events.world_fact.emit("overtime_spilled", _pot.global_position)
	_dress_pot()
	changed.emit(state, rings)


# An elite that left the park without falling gives its ring back.
func _step_elites() -> void:
	for i in range(_elites.size() - 1, -1, -1):
		if _alive(_elites[i].body()):
			continue
		_bell_hoops.append(_elites[i].hoop)
		_elites.remove_at(i)
		rings -= 1
		_staked = _staked and rings > 0
		_lay_prizes()
		_dress_pot()
		changed.emit(state, rings)


# How far all that is seen of it reaches over its middle, what it wears on its head too.
static func _top_of(elite: Node3D) -> float:
	var top := 1.0
	for node in elite.find_children("*", "CollisionShape3D", true, false):
		var body := node as CollisionShape3D
		if body.shape != null:
			top = maxf(top, (body.global_transform * body.shape.get_debug_mesh().get_aabb()).end.y - elite.global_position.y)
	for node in elite.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh != null and part.is_visible_in_tree():
			top = maxf(top, (part.global_transform * part.mesh.get_aabb()).end.y - elite.global_position.y)
	return top


func cash() -> bool:
	if not pays():
		return false
	_keep_promise()
	state = "spent"
	cashed = true
	var build := _build()
	if build != null and build.has_method("overtime_paid"):
		var _paid: Variant = build.call("overtime_paid", _pot.global_position, filled)
	ctx.events.world_fact.emit("overtime_paid", _pot.global_position)
	if _pot != null:
		_pot.visible = false
	if _pot_next != null:
		_pot_next.visible = false
	_dress_pot()
	changed.emit(state, rings)
	return true


func _build() -> Object:
	return ctx.get("build")


func open_sluice() -> bool:
	if sluice != "ready" or _wheel == null:
		return false
	sluice = "warning"
	sluice_left = SLUICE_WARN_S
	ctx.events.world_fact.emit("sluice_warning", _wheel.global_position)
	_show_water(true)
	return true


func prop_at(id: String) -> Vector3:
	var node: Node3D = {"bell": _bell, "pot": _pot, "sluice": _wheel}.get(id)
	return node.global_position if _props != null and node != null and is_instance_valid(node) else Vector3.INF


func water_shown() -> String:
	if _water == null or not _water.visible:
		return ""
	return "flooding" if sluice == "flooding" else "warning"


func crew_alive() -> Array:
	return _crew.filter(_alive)


func is_active() -> bool:
	return state in ACTIVE_STATES or sluice in ACTIVE_SLUICE_STATES or not crew_alive().is_empty()


func _physics_process(delta: float) -> void:
	if state == "" or ctx == null or ctx.player == null:
		return
	_clock += delta
	_step_touches()
	if state == "offered":
		_step_elites()
		if _clock - _prizes_looked >= PRIZE_LOOK_S:
			_keep_promise()
	_step_sluice(delta)
	_animate_props(delta)


func _step_touches() -> void:
	var ball: Vector3 = ctx.player.ball_position()
	if _flat(ball, _bell.global_position) > BELL_CLEAR_M:
		_bell_clear = true
	var speed: float = ctx.player.planar_velocity().length()
	if speed < Activities.RAM_MIN_PER_CRUISE * float(ctx.player.tuning.tier_cruise()):
		return
	for prop in [_bell, _pot, _wheel]:
		if prop == null or not prop.visible or _flat(ball, prop.global_position) > TOUCH_M:
			continue
		if _clock - float(_touched.get(prop.name, -INF)) < TOUCH_GAP_S:
			continue
		_touched[prop.name] = _clock
		if prop == _bell:
			if _bell_clear and ring():
				_bell_clear = false
		elif prop == _pot:
			cash()
		else:
			open_sluice()


func _step_sluice(delta: float) -> void:
	match sluice:
		"warning":
			sluice_left -= delta
			if sluice_left <= 0.0:
				sluice = "flooding"
				flood_left = float(FLOOD_S[clampi(rings, 0, FLOOD_S.size() - 1)])
				_knock_wait = 0.0
				ctx.events.world_fact.emit("sluice_open", centre)
				_show_water(true)
		"flooding":
			flood_left -= delta
			_carry(delta)
			if flood_left <= 0.0:
				sluice = "spent"
				_show_water(false)


func _carry(delta: float) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	if _flat(ball, centre) <= radius:
		var along: float = ctx.player.planar_velocity().dot(flow_dir)
		var want: float = FLOOD_CARRY * float(ctx.player.tuning.tier_cruise())
		if along < want:
			ctx.player.add_external_accel(EventDirector.never_brake(flow_dir * (want - along) * FLOOD_ACCEL, ctx.player.planar_velocity()))
	_knock_wait -= delta
	if _knock_wait > 0.0:
		return
	_knock_wait = FLOOD_KNOCK_GAP_S
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not _alive(enemy) or _flat(enemy.global_position, centre) > radius:
			continue
		enemy.knock(flow_dir, FLOOD_KNOCK)
		if enemy.has_method("soak"):
			enemy.soak(WET_S)
			if not _soaked.any(func(ref: WeakRef): return ref.get_ref() == enemy):
				_soaked.append(weakref(enemy))


func _on_enemy_struck(enemy: Node3D, kind: String, force: float) -> void:
	if _conducting or state == "" or DamageFamilies.family(kind) != DamageFamilies.ARC:
		return
	if not is_instance_valid(enemy) or not enemy.has_method("wet") or not enemy.wet():
		return
	var targets: Array = []
	for ref in _soaked:
		var other = ref.get_ref()
		if other != enemy and _alive(other) and other.wet() and other.global_position.distance_to(enemy.global_position) <= ARC_JUMP_M:
			targets.append(other)
	if targets.is_empty():
		return
	_conducting = true
	for other in targets:
		ctx.spawner.strike(other, kind, force * ARC_JUMP_SHARE)
	_conducting = false


# Lands an overtime crew now, from a lock row, around a point.
func call_wave(row: Dictionary, at: Vector3) -> void:
	var kept := _row
	_row = row
	centre = at
	var _elite := _land_wave()
	_row = kept


# Gives back its elite, or whoever leads in its place.
func _land_wave() -> Node3D:
	if not ctx.can_spawn():
		return null
	var waves: Array = _row_waves()
	var kinds: Array = (waves[waves.size() - 1] as Array).duplicate() if not waves.is_empty() else []
	var world := 1
	if ctx != null and ctx.get("stages") != null and ctx.get("terrain") != null:
		world = int(ctx.stages.world_of(int(ctx.terrain.stage)))
	var heavy := PackMuster.stand_in(elite_kind_for(_row, world), world, int(ctx.run.stage))
	kinds.append(heavy)
	var crew := PackMuster.form(kinds, world, int(ctx.run.stage))
	var ball: Vector3 = ctx.player.ball_position()
	var away := atan2(centre.z - ball.z, centre.x - ball.x)
	var drops: Array[Vector3] = []
	var elite: Node3D = null
	var heavy_at := crew.rfind_custom(func(rank: Dictionary) -> bool: return rank.kind == heavy)
	var heavy_place := _heavy_place(heavy_at)
	for i in crew.size():
		var place := i
		if i == heavy_at:
			place = heavy_place
		elif i == heavy_place:
			place = heavy_at
		var a := away + (float(place) - (crew.size() - 1) * 0.5) * 0.5
		var spot := centre + Vector3(cos(a), 0.0, sin(a)) * radius * 0.6
		drops.append(ctx.terrain.drop_point(spot.x, spot.z, 2.4))
		var affix := EliteAffixes.for_world(world, int(ctx.run.run_seed) + rings) if i == heavy_at else ""
		var enemy = PackMuster.send(ctx.spawner, crew[i], drops[i], ELITE_HEALTH if i == heavy_at else 1.0, affix, world if affix != "" else 0)
		if enemy is Node3D:
			enemy.set_meta("pack_seq", OVERTIME_SEQ + rings)
			enemy.set_meta("yard_crew", true)
			_crew.append(enemy)
			if i == heavy_at:
				enemy.set_meta("elite_pack", true)
			if elite == null or i == heavy_at:
				elite = enemy
			enemy.died.connect(func(_at, _scrap): _crew.erase(enemy), CONNECT_ONE_SHOT)
	WaveCross.mark(self, drops, 0.0, WAVE_CROSS_HOLD_S)
	ctx.events.world_fact.emit("arena_wave", centre)
	return elite


# Each further elite of a yard lands one place nearer the middle of the row, clear of the one before. It trades places
# with one of its crew, so that a wave lands on the same spots as ever.
func _heavy_place(own: int) -> int:
	return maxi(own - maxi(rings - 1, 0), 0) if own >= 0 else own


func _row_waves() -> Array:
	return _row.get("waves", [])


static func elite_kind_for(row: Dictionary, world := 1) -> String:
	var explicit := String(row.get("elite", ""))
	if explicit != "":
		return explicit
	return String(WORLD_ELITES.get(world, ELITE_KIND))


func _alive(enemy) -> bool:
	return enemy != null and is_instance_valid(enemy) and not (enemy.has_method("is_dead") and enemy.is_dead())


func _ground(at: Vector3) -> float:
	return ctx.terrain.height(at.x, at.z)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _build_props() -> void:
	_props = Node3D.new()
	_props.name = "OvertimeProps"
	add_child(_props)
	var side := Vector3(cos(_facing + PI * 0.5), 0.0, sin(_facing + PI * 0.5))
	var iron_mat := CraftMeshes.weathered_material(Palette.CHARCOAL.lerp(Palette.STEEL, 0.28), 0.68, 0.55, 0.0, "ot_iron", true)
	var brass_mat := CraftMeshes.weathered_material(Palette.BRASS, 0.32, 0.84, FlashGuard.emit(0.32), "ot_brass", true)
	var oxide_mat := CraftMeshes.weathered_material(Palette.HAZARD.lerp(Palette.RUST, 0.35), 0.48, 0.24, FlashGuard.emit(0.18), "ot_oxide", true)
	var steel_mat := CraftMeshes.weathered_material(Palette.STEEL.lerp(Palette.SAND, 0.18), 0.48, 0.45, 0.0, "ot_steel", true)

	_bell = Node3D.new()
	_bell.name = "Bell"
	_props.add_child(_bell)
	_bell.global_position = ctx.terrain.drop_point((centre + side * PROP_SIDE_M).x, (centre + side * PROP_SIDE_M).z, 0.0)
	_bell.add_child(_ao_pad(1.55))
	var bell_glb := _try_glb(BELL_GLB)
	if bell_glb != null:
		_bell.add_child(bell_glb)
		var sub_bell := bell_glb.find_child("Bell", true, false) as Node3D
		_bell_head = sub_bell if sub_bell != null else bell_glb
	else:
		var b_post := MeshInstance3D.new()
		b_post.mesh = _bell_stand_mesh()
		b_post.material_override = iron_mat
		_bell.add_child(b_post)
		_bell_head = Node3D.new()
		_bell_head.position = Vector3(0.0, 4.15, 0.0)
		_bell.add_child(_bell_head)
		var dome := MeshInstance3D.new()
		dome.mesh = _bell_dome_mesh()
		dome.material_override = brass_mat
		dome.position = Vector3(0.0, -0.55, 0.0)
		_bell_head.add_child(dome)
		var clapper := MeshInstance3D.new()
		clapper.mesh = _clapper_mesh()
		clapper.material_override = steel_mat
		clapper.position = Vector3(0.0, -1.25, 0.0)
		_bell_head.add_child(clapper)
	for i in MAX_RINGS:
		var hoop := MeshInstance3D.new()
		hoop.name = "OvertimeHoop%d" % (i + 1)
		hoop.mesh = _oval(0.0)
		var b_mat := Palette.solid(Palette.BRASS, FlashGuard.emit(0.4))
		b_mat.roughness = 0.30
		b_mat.metallic = 0.78
		hoop.material_override = b_mat
		_props.add_child(hoop)
		hoop.scale = Vector3.ONE * HOOP_ON_BELL
		_bell_hoops.append(hoop)

	for i in MAX_RINGS:
		var cord := MeshInstance3D.new()
		cord.name = "OvertimeCord%d" % (i + 1)
		var strip := BoxMesh.new()
		strip.size = Vector3(CORD_M, CORD_M, 1.0)
		cord.mesh = strip
		cord.material_override = Palette.solid(Palette.BRASS, FlashGuard.emit(0.4))
		cord.visible = false
		var edge := MeshInstance3D.new()
		edge.name = "Edge"
		var sleeve := BoxMesh.new()
		sleeve.size = Vector3(CORD_EDGE_M, CORD_EDGE_M, 1.0)
		edge.mesh = sleeve
		var dark := Palette.unshaded(Palette.CHARCOAL)
		dark.cull_mode = BaseMaterial3D.CULL_FRONT
		edge.material_override = dark
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cord.add_child(edge)
		_props.add_child(cord)
		_cords.append(cord)
	_prizes = []
	var build := _build()
	if build != null and build.has_method("overtime_shapes"):
		_prizes = build.call("overtime_shapes")
	_lay_prizes()
	for i in _bell_hoops.size():
		_bell_hoops[i].global_position = _row_spot(_bell_hook(), i, _bell_hoops, HOOP_ON_BELL)

	_pot_post = Node3D.new()
	_pot_post.name = "PotPost"
	_props.add_child(_pot_post)
	_pot_post.global_position = ctx.terrain.drop_point((centre - side * PROP_SIDE_M).x, (centre - side * PROP_SIDE_M).z, 0.0)
	_pot_post.add_child(_ao_pad(1.65))
	var pot_glb := _try_glb(POT_GLB)
	var pot_net := _pot_basket_mesh()
	if pot_glb != null:
		_pot_post.add_child(pot_glb)
		var sub_pot := pot_glb.find_child("Pot", true, false) as MeshInstance3D
		if sub_pot != null:
			_pot = sub_pot
			_pot.name = "Pot"
		else:
			_pot = MeshInstance3D.new()
			_pot.name = "Pot"
			_pot.mesh = pot_net
			_pot.position = Vector3.UP * 3.1
			_pot.visible = false
			_pot_post.add_child(_pot)
	else:
		var stand := MeshInstance3D.new()
		stand.mesh = _pot_stand_mesh()
		stand.material_override = iron_mat
		_pot_post.add_child(stand)
		_pot = MeshInstance3D.new()
		_pot.name = "Pot"
		_pot.mesh = pot_net
		_pot.material_override = CraftMeshes.weathered_material(Palette.SAND.lerp(Palette.BRASS, 0.45), 0.36, 0.65, FlashGuard.emit(0.55), "ot_pot", true)
		_pot.position = Vector3.UP * 3.1
		_pot_post.add_child(_pot)
	_pot_glow = MeshInstance3D.new()
	_pot_glow.mesh = _cached_mesh("ot_pot_glow", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.52, 0.62, 0.24, 12, 0.03, 0.6))
	_pot_glow_mat = Palette.solid(Palette.AMBER, FlashGuard.emit(1.2))
	_pot_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pot_glow_mat.albedo_color.a = 0.72
	_pot_glow.material_override = _pot_glow_mat
	_pot_glow.position = Vector3.UP * 3.85
	_pot_post.add_child(_pot_glow)
	_pot_next = MeshInstance3D.new()
	_pot_next.mesh = pot_net
	var ghost := Palette.unshaded(Color(Palette.BRASS, 0.16))
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pot_next.material_override = ghost
	_pot_next.position = _pot.position
	_pot_post.add_child(_pot_next)

	_lid = MeshInstance3D.new()
	_lid.name = "PotLid"
	_lid.mesh = _cached_mesh("ot_pot_lid", func(st: SurfaceTool) -> void:
		CraftMeshes.bevel_cyl(st, Vector3.ZERO, LID_RADIUS_M, LID_RADIUS_M * 0.82, 0.18, 12, 0.04, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.2, 0.0), 0.2, 0.26, 0.26, 8, 0.04, 0.6))
	_lid.material_override = steel_mat
	_pot_post.add_child(_lid)

	_wheel = Node3D.new()
	_wheel.name = "Sluice"
	_props.add_child(_wheel)
	_wheel.global_position = ctx.terrain.drop_point((centre - flow_dir * SLUICE_UP_M).x, (centre - flow_dir * SLUICE_UP_M).z, 0.0)
	if flow_dir.length_squared() > 0.01:
		_wheel.global_basis = Basis.looking_at(flow_dir, Vector3.UP)
	_wheel.add_child(_ao_pad(1.45))
	var wheel_glb := _try_glb(SLUICE_GLB)
	if wheel_glb != null:
		_wheel.add_child(wheel_glb)
		_wheel_spin_node = SluiceWheel.take_off(wheel_glb.find_child("Wheel", true, false) as MeshInstance3D)
	else:
		var w_stand := MeshInstance3D.new()
		w_stand.mesh = _sluice_stand_mesh()
		w_stand.material_override = iron_mat
		_wheel.add_child(w_stand)
		_wheel_spin_node = Node3D.new()
		_wheel_spin_node.position = Vector3(0.0, 3.0, 0.35)
		_wheel.add_child(_wheel_spin_node)
		var wheel := MeshInstance3D.new()
		wheel.mesh = _sluice_wheel_mesh()
		wheel.material_override = oxide_mat
		_wheel_spin_node.add_child(wheel)
		var hub := MeshInstance3D.new()
		hub.mesh = _cached_mesh("ot_wheel_hub", func(st: SurfaceTool):
			CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.28, 0.24, 0.32, 8, 0.04, 0.6, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)))
		hub.material_override = brass_mat
		_wheel_spin_node.add_child(hub)
	_prompt(_wheel, Vector3(0.0, 4.75, 0.0), "SLUICE", Palette.HAZARD)

	_build_floor_signifiers()

	_water = MeshInstance3D.new()
	_water.name = "SluiceWater"
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.08
	_water.mesh = disc
	_water_mat = Palette.unshaded(Color(Palette.water_tone(), WATER_ALPHA))
	_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water.material_override = _water_mat
	_water.position = Vector3(centre.x, ctx.terrain.height(centre.x, centre.z) + 0.55, centre.z)
	_water.visible = false
	_props.add_child(_water)
	_water_rim = MeshInstance3D.new()
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = radius - 0.55
	rim_mesh.outer_radius = radius + 0.15
	_water_rim.mesh = rim_mesh
	_water_rim_mat = Palette.unshaded(Color(Color.WHITE, 0.65))
	_water_rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water_rim.material_override = _water_rim_mat
	_water_rim.position = _water.position + Vector3.UP * 0.06
	_water_rim.visible = false
	_props.add_child(_water_rim)
	_dress_pot()


func _build_floor_signifiers() -> void:
	var yard_y := _ground(centre) + 0.18
	for i in MAX_RINGS:
		var r := 6.0 + float(i) * 3.1
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = r - 0.16
		ring_mesh.outer_radius = r + 0.16
		var ring := MeshInstance3D.new()
		ring.name = "OvertimeRing%d" % (i + 1)
		ring.mesh = ring_mesh
		var rmat := Palette.solid(Palette.BRASS, FlashGuard.emit(0.5))
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color.a = 0.22
		ring.material_override = rmat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(centre.x, yard_y, centre.z)
		_props.add_child(ring)
		_tier_rings.append(ring)
		_tier_ring_mats.append(rmat)
	if _bell != null and _pot_post != null:
		var a := _bell.global_position
		var b := _pot_post.global_position
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in GUIDE_ARC_SEGS:
			var t0 := float(k) / float(GUIDE_ARC_SEGS)
			var t1 := float(k + 1) / float(GUIDE_ARC_SEGS)
			var p0 := a.lerp(b, t0) + Vector3.FORWARD * 0.0
			var p1 := a.lerp(b, t1)
			p0.y = ctx.terrain.height(p0.x, p0.z) + 0.26 + sin(t0 * PI) * 0.12
			p1.y = ctx.terrain.height(p1.x, p1.z) + 0.26 + sin(t1 * PI) * 0.12
			var seg_dir := (p1 - p0)
			if seg_dir.length_squared() < 0.0001:
				continue
			var side := seg_dir.cross(Vector3.UP).normalized() * 0.4
			st.set_normal(Vector3.UP)
			st.add_vertex(p0 - side)
			st.add_vertex(p0 + side)
			st.add_vertex(p1 + side)
			st.add_vertex(p0 - side)
			st.add_vertex(p1 + side)
			st.add_vertex(p1 - side)
		_guide_arc = MeshInstance3D.new()
		_guide_arc.name = "BellPotGuide"
		_guide_arc.mesh = st.commit()
		var gmat := Palette.solid(Palette.BRASS, FlashGuard.emit(0.95))
		gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gmat.albedo_color.a = 0.52
		gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_guide_arc.material_override = gmat
		_guide_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_props.add_child(_guide_arc)


func _ao_pad(rad: float) -> MeshInstance3D:
	var pad := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = rad
	disc.bottom_radius = rad
	disc.height = 0.05
	pad.mesh = disc
	var mat := Palette.unshaded(Color(0.05, 0.04, 0.04, 0.42))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad.material_override = mat
	pad.position = Vector3.UP * 0.04
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pad


func _prompt(parent: Node3D, offset: Vector3, words: String, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.shaded = false
	label.no_depth_test = true
	label.font_size = 42
	label.outline_size = 14
	label.pixel_size = 0.0085
	label.modulate = tint
	label.outline_modulate = Color(0.06, 0.05, 0.05, 0.96)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = offset
	parent.add_child(label)
	return label


func _try_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene = load(path)
	if scene is PackedScene:
		var inst = (scene as PackedScene).instantiate()
		if inst is Node3D:
			_enable_vc_albedo(inst)
			return inst
	return null


func _enable_vc_albedo(root_node: Node3D) -> void:
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not (mi.mesh is ArrayMesh):
			continue
		var am := mi.mesh as ArrayMesh
		for s in am.get_surface_count():
			if (am.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) == 0:
				continue
			var active := mi.get_active_material(s)
			if active is StandardMaterial3D and not (active as StandardMaterial3D).vertex_color_use_as_albedo:
				var copy := (active as StandardMaterial3D).duplicate() as StandardMaterial3D
				copy.vertex_color_use_as_albedo = true
				mi.set_surface_override_material(s, copy)


func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


func _bell_stand_mesh() -> ArrayMesh:
	return _cached_mesh("ot_bell_stand", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.18, 0.0), Vector3(1.32, 0.36, 1.32), 0.06, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.46, 0.0), Vector3(0.92, 0.24, 0.92), 0.04, 0.5)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 2.35, 0.0), 0.28, 0.22, 3.85, 8, 0.04, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 4.35, 0.28), Vector3(0.32, 0.28, 1.15), 0.04, 0.6)
		CraftMeshes.bevel_box(st, Vector3(0.0, 3.88, 0.0), Vector3(0.64, 0.26, 0.64), 0.04, 0.6))


func _bell_dome_mesh() -> ArrayMesh:
	return _cached_mesh("ot_bell_dome", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 1.08, 0.48, 1.32, 12, 0.05, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, -0.58, 0.0), 1.18, 1.08, 0.22, 12, 0.03, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.68, 0.0), 0.44, 0.28, 0.28, 10, 0.03, 0.6))


func _clapper_mesh() -> ArrayMesh:
	return _cached_mesh("ot_clapper", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.24, 0.0), 0.07, 0.07, 0.48, 6, 0.01, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 0.24, 0.22, 0.28, 8, 0.05, 0.6))


func _pot_stand_mesh() -> ArrayMesh:
	return _cached_mesh("ot_pot_stand", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.16, 0.0), Vector3(1.52, 0.32, 1.52), 0.06, 0.5)
		for i in 3:
			var a := TAU * float(i) / 3.0
			var leg_pos := Vector3(cos(a) * 0.58, 1.35, sin(a) * 0.58)
			var xf := Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.22), leg_pos)
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.18, 2.55, 0.22), 0.03, 0.6, xf)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 2.55, 0.0), 0.78, 0.72, 0.24, 12, 0.04, 0.6))


func _pot_basket_mesh() -> ArrayMesh:
	return _cached_mesh("ot_pot_basket", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 0.58, 0.86, 1.24, 10, 0.05, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.62, 0.0), 0.94, 0.90, 0.22, 10, 0.04, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, -0.54, 0.0), 0.66, 0.62, 0.18, 10, 0.03, 0.6))


func _sluice_stand_mesh() -> ArrayMesh:
	return _cached_mesh("ot_sluice_stand", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.18, 0.0), Vector3(1.24, 0.36, 1.24), 0.06, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 1.65, 0.0), Vector3(0.56, 2.75, 0.56), 0.05, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 3.0, 0.0), Vector3(0.88, 0.82, 0.66), 0.06, 0.55))


func _sluice_wheel_mesh() -> ArrayMesh:
	return _cached_mesh("ot_sluice_wheel", func(st: SurfaceTool):
		for i in 12:
			var a := TAU * float(i) / 12.0
			var pos := Vector3(cos(a) * 1.05, sin(a) * 1.05, 0.0)
			var xf := Transform3D(Basis(Vector3.BACK, a), pos)
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.24, 0.62, 0.24), 0.035, 0.6, xf)
		for s in 6:
			var a := TAU * float(s) / 6.0
			var pos := Vector3(cos(a) * 0.52, sin(a) * 0.52, 0.0)
			var xf := Transform3D(Basis(Vector3.BACK, a), pos)
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.95, 0.14, 0.14), 0.025, 0.6, xf))


func _animate_props(delta: float) -> void:
	_move_hoops(delta)
	var motion_on := not MotionPrefs.reduced_motion
	if _bell_head != null:
		if motion_on and _bell_swing > 0.002:
			_bell_swing_t += delta
			_bell_swing = maxf(0.0, _bell_swing - delta * BELL_SWING_DECAY * 0.28)
			_bell_head.rotation.z = sin(_bell_swing_t * BELL_SWING_FREQ) * _bell_swing
		else:
			_bell_head.rotation.z = 0.0
	if _pot_pop > 0.0:
		_pot_pop = maxf(0.0, _pot_pop - delta * POT_POP_DECAY)
		if _pot != null and _pot.visible:
			var base_s := _pot_size()
			_pot.scale = Vector3.ONE * (base_s + (0.28 * _pot_pop if motion_on else 0.0))
	if _wheel_spin_node != null and motion_on:
		var rate := 0.0
		if sluice == "warning":
			rate = WHEEL_SPIN_WARN
		elif sluice == "flooding":
			rate = WHEEL_SPIN_FLOOD
		if rate > 0.0:
			_wheel_spin_node.rotate_z(delta * rate)
	if _pot_glow_mat != null:
		var pulse := 0.5 + 0.5 * sin(_clock * (2.6 + float(filled) * 1.1)) if motion_on else 0.5
		var base_e := 0.65 + 0.45 * float(filled)
		_pot_glow_mat.emission_energy_multiplier = FlashGuard.spike(base_e, base_e + 0.55 * pulse)


func _bell_hook() -> Vector3:
	return _bell.global_position + Vector3.UP * ROW_OVER_BELL_M


func _pot_hook() -> Vector3:
	return _pot_post.global_position + Vector3.UP * (LID_UP_M * _pot_size() + ROW_OVER_LID_M)


func _row_spot(middle: Vector3, nth: int, row: Array[MeshInstance3D], size: float) -> Vector3:
	var wide := 0.0
	var at := 0.0
	for i in row.size():
		# The tip of a hoop brings the prizes of two neighbours closer.
		var room := 2.0 * _half_m(row[i]) / cos(HOOP_TIPS) + ROW_GAP
		if i == nth:
			at = wide + room * 0.5
		wide += room
	return middle + _along(middle) * (at - wide * 0.5) * size


# Square to where the player looks from, as the prizes are, wherever the camera points.
func _along(middle: Vector3) -> Vector3:
	var eye := get_viewport().get_camera_3d()
	var along := Vector3.UP.cross(eye.global_position - middle) if eye != null else Vector3.RIGHT
	return Vector3(along.x, 0.0, along.z).normalized()


func _moved(middle: Vector3, room: Room, nth: int) -> Vector3:
	return _along(middle) * room.shift[nth].x + Vector3.UP * room.shift[nth].y if nth < room.shift.size() else Vector3.ZERO


# From the first prize on: what is in the pot, then what the standing elites carry, then what the bell keeps.
func _lay_prizes() -> void:
	var hoops: Array[MeshInstance3D] = _pot_hoops.duplicate()
	for elite in _elites:
		hoops.append(elite.hoop)
	var left: Array[MeshInstance3D] = _bell_hoops.duplicate()
	left.reverse()
	hoops.append_array(left)
	_prize_of.clear()
	for i in mini(hoops.size(), _prizes.size()):
		_prize_of[hoops[i]] = i
		_fill_hoop(hoops[i], i)


# The first and the third prize of a ring stand side by side, the second over the first. The hoop is as wide as they need.
func _fill_hoop(hoop: MeshInstance3D, which: int) -> void:
	for old: Node in hoop.get_children():
		old.free()
	var hung: Array[MeshInstance3D] = [null, null, null]
	for nth in mini(_prizes[which].size(), hung.size()):
		if _prizes[which][nth] == null:
			continue
		var prize := MeshInstance3D.new()
		prize.name = "Prize%d" % (nth + 1)
		prize.mesh = _prizes[which][nth]
		var box := prize.mesh.get_aabb()
		prize.basis = _broad_side(box.size).scaled(Vector3.ONE * (SECOND_SIZE if nth == 1 else PRIZE_SIZE) * PRIZE_WIDE_M / maxf(box.get_longest_axis_size(), 0.01))
		if nth == 2:
			prize.add_child(_edge_round(prize))
		hoop.add_child(prize)
		hung[nth] = prize
	var wide := 0.0
	for prize: MeshInstance3D in [hung[2], hung[0]]:
		if prize != null:
			wide += _outline_m(prize) + (PRIZE_GAP_M if wide > 0.0 else 0.0)
	var left := -wide * 0.5
	for prize: MeshInstance3D in [hung[2], hung[0]]:
		if prize != null:
			_stand(prize, left + _outline_m(prize) * 0.5, PRIZE_FOOT_M, _deep_m(prize) * 0.5)
			left += _outline_m(prize) + PRIZE_GAP_M
	if hung[1] != null:
		var x := 0.0
		var foot := PRIZE_FOOT_M
		var front := _deep_m(hung[1]) * 0.5
		if hung[0] != null:
			var under := hung[0].transform * hung[0].mesh.get_aabb()
			x = under.get_center().x
			foot = under.end.y + PRIZE_GAP_M + LOOK_UP * _deep_m(hung[1])
			# Farther back, a deep one under it would hide its foot from below.
			front = under.end.z
		_stand(hung[1], x, foot, front)
	_wide_of[hoop] = wide
	_high_of[hoop] = 0.0
	for prize in hung:
		if prize != null:
			_high_of[hoop] = maxf(_high_of[hoop], (prize.transform * prize.mesh.get_aabb()).end.y)
	hoop.mesh = _oval(maxf(wide * 0.5 - HOOP_OUTER_M, 0.0))


func _half_m(hoop: MeshInstance3D) -> float:
	return maxf(_wide_of.get(hoop, 0.0) * 0.5, HOOP_OUTER_M)


# A ring drawn out to both sides, no deeper than a round one: its near rim would cut through what hangs in it.
func _oval(longer: float) -> ArrayMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = HOOP_INNER_M
	torus.outer_radius = HOOP_OUTER_M
	var arrays := torus.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		if absf(points[i].x) > 0.001:
			points[i].x += signf(points[i].x) * longer
	arrays[Mesh.ARRAY_VERTEX] = points
	var oval := ArrayMesh.new()
	oval.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return oval


# The thinnest way through it points at the player. Then a flat one stands on its edge, and a long one shows its side.
func _broad_side(size: Vector3) -> Basis:
	match size.min_axis_index():
		Vector3.AXIS_X:
			return Basis(Vector3.UP, PI * 0.5)
		Vector3.AXIS_Y:
			var up := Basis(Vector3.RIGHT, PI * 0.5)
			return Basis(Vector3.BACK, PI * 0.5) * up if size.z > size.x else up
	return Basis.IDENTITY


# How wide it is to the player at the farthest turn of its hoop.
func _outline_m(prize: MeshInstance3D) -> float:
	var size := (Transform3D(prize.basis) * prize.mesh.get_aabb()).size
	return size.x * cos(HOOP_TURNS) + size.z * sin(HOOP_TURNS)


func _deep_m(prize: MeshInstance3D) -> float:
	return (Transform3D(prize.basis) * prize.mesh.get_aabb()).size.z


# By its middle, its foot and its front, wherever its own origin is.
func _stand(prize: MeshInstance3D, x: float, foot: float, front: float) -> void:
	var box := Transform3D(prize.basis) * prize.mesh.get_aabb()
	prize.position = Vector3(x - box.get_center().x, foot - box.position.y, front - box.end.z)


# The same shape in the dark, many times around it and behind it. A grown shell falls apart: its faces share no corners.
func _edge_round(prize: MeshInstance3D) -> MultiMeshInstance3D:
	var dark := ShaderMaterial.new()
	dark.shader = EDGE
	dark.set_shader_parameter("tint", Palette.CHARCOAL)
	dark.set_shader_parameter("wide", PRIZE_EDGE_M / prize.scale.x)
	dark.set_shader_parameter("behind", _deep_m(prize) / prize.scale.x)
	dark.set_shader_parameter("copies", float(EDGE_COPIES))
	var copies := MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = prize.mesh
	copies.instance_count = EDGE_COPIES
	for i in EDGE_COPIES:
		copies.set_instance_transform(i, Transform3D.IDENTITY)
	var edge := MultiMeshInstance3D.new()
	edge.name = "Edge"
	edge.multimesh = copies
	edge.material_override = dark
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return edge


# What the pilot got elsewhere since the offer can change what the pot pays. Then the hoops show that.
func _keep_promise() -> void:
	_prizes_looked = _clock
	var build := _build()
	if build == null or not build.has_method("overtime_changed"):
		return
	var now: Array[Array] = build.call("overtime_changed")
	if not now.is_empty():
		_prizes = now
		for hoop: MeshInstance3D in _prize_of:
			_fill_hoop(hoop, _prize_of[hoop])
		_dress_pot()


func _pot_size() -> float:
	return 1.0 + POT_GROWS * filled


func _move_hoops(delta: float) -> void:
	_find_room()
	for i in _bell_hoops.size():
		var at := _row_spot(_bell_hook(), i, _bell_hoops, HOOP_ON_BELL)
		_move_hoop(_bell_hoops[i], at + _moved(_bell_hook(), _bell_room, i), HOOP_ON_BELL, delta)
	for elite in _elites:
		var body := elite.body()
		if body != null:
			_move_hoop(elite.hoop, _over_elite(elite) + _moved(_over_elite(elite), elite.room, 0), HOOP_ON_ELITE, delta)
	for i in _pot_hoops.size():
		var at := _row_spot(_pot_hook(), i, _pot_hoops, HOOP_ON_POT)
		_move_hoop(_pot_hoops[i], at + _moved(_pot_hook(), _pot_room, i), HOOP_ON_POT, delta)
	_tie_cords()
	for hoop: MeshInstance3D in _spilled:
		_drop_hoop(hoop, delta)


func _over_elite(elite: Elite) -> Vector3:
	var wider := (_half_m(elite.hoop) - HOOP_OUTER_M) * HOOP_ON_ELITE
	return elite.body().global_position + Vector3.UP * (elite.up + wider * WIDE_HIGHER)


func looks_for_room() -> bool:
	return _searching != null


# One short step a tick, for one of them at a time, so that no frame waits for it.
func _find_room() -> void:
	if looks_for_room():
		_search_on(_searching)
		return
	var rooms: Array[Room] = [_bell_room, _pot_room]
	for elite in _elites:
		rooms.append(elite.room)
	var next := rooms[0]
	for room in rooms:
		if room.looked < next.looked:
			next = room
	if _clock - next.looked >= PRIZE_LOOK_S:
		next.looked = _clock
		if _wants_room(next):
			_searching = next


# Nobody, when it has left or has no body any more.
func _elite_under(room: Room) -> Elite:
	for elite in _elites:
		if elite.room == room and elite.body() != null:
			return elite
	return null


func _middle_of(room: Room) -> Vector3:
	if room.over_elite:
		return _over_elite(_elite_under(room))
	return _bell_hook() if room == _bell_room else _pot_hook()


func _usual_spot(room: Room, nth: int) -> Vector3:
	return _middle_of(room) if room.over_elite else _row_spot(_middle_of(room), nth, room.hoops, room.size)


func _bad_at(room: Room, nth: int, way: Vector2, spare: float) -> int:
	return _stuck(room.hoops[nth], _usual_spot(room, nth) + _along(_middle_of(room)) * way.x + Vector3.UP * way.y, room.size, spare, room.near, room.before)


# Is one of them not clear or away from its usual place, and has anything changed since the last search?
func _wants_room(room: Room) -> bool:
	var hidden := room.hoops.is_empty() or not room.hoops[0].visible
	if hidden:
		room.shift.clear()
	if room.hoops.size() != room.shift.size():
		# Those that stay keep their places until the search is done. A new one joins them as the
		# last one hangs, or it would stand inside it.
		var last := room.shift[-1] if not room.shift.is_empty() else Vector2.ZERO
		var had := room.shift.size()
		var _sized := room.shift.resize(room.hoops.size())
		for nth in range(had, room.hoops.size()):
			room.shift[nth] = last
		room.eye = Vector3.INF
	if hidden or (room.over_elite and _elite_under(room) == null):
		return false
	var spots: Array[Vector3] = []
	for nth in room.hoops.size():
		spots.append(_usual_spot(room, nth))
	room.near = _posts_by(spots, _half_m(room.hoops[0]) * room.size)
	room.before.clear()
	if not room.over_elite:
		room.before.assign(room.near)
	else:
		for elite in _elites:
			var body := elite.body()
			if body != null and elite.room != room:
				room.near.append(AABB(body.global_position, Vector3.ZERO).grow(ELITE_WIDE_M * 0.5).expand(body.global_position + Vector3.UP * elite.up))
	var worst := 0
	var reach := 0.0
	for nth in room.hoops.size():
		worst += _bad_at(room, nth, room.shift[nth], 0.0)
		reach += room.shift[nth].length()
	if worst == 0 and reach < 0.01:
		room.eye = Vector3.INF
		return false
	var saw: Array[float] = [worst, reach]
	for nth in room.hoops.size():
		saw.append_array([_bad_at(room, nth, Vector2.ZERO, ROOM_SPARE_M), _half_m(room.hoops[nth]), room.hoops[nth].rotation.z])
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else Vector3.ZERO
	var middle := _middle_of(room)
	if saw == room.saw and eye.distance_to(room.eye) < SAME_PLACE_M and middle.distance_to(room.middle) < SAME_PLACE_M:
		return false
	room.saw = saw
	room.eye = eye
	room.middle = middle
	room.worst = worst
	room.reach = reach
	room.best = room.shift.duplicate()
	# It goes up for room only. To look past a post it goes along.
	room.highest = INF if worst >= STUCK_COSTS else room.shift[0].y
	room.level = 0
	room.nth = 0
	return true


# The nearest places to the usual ones where these hoops and what they hold are clear of the rock and no post hides them from the
# player, or the ones where most are. They go up together. Along the row each goes for itself, so that the row parts round
# a post, but never past its neighbour. For each hoop and each place of it: the best that it and those before it can do.
func _search_on(room: Room) -> void:
	if room.hoops.size() != room.shift.size() or (room.over_elite and _elite_under(room) == null):
		_searching = null
		return
	if room.nth == 0:
		room.costs.clear()
		room.froms.clear()
	var up := ROOM_UPS[room.level]
	var cost := PackedFloat64Array()
	var from := PackedInt32Array()
	var least := 0
	for place in ROOM_ASIDES.size():
		var sum := 0.0
		if room.nth > 0:
			if room.costs[-1][place] < room.costs[-1][least]:
				least = place
			sum = room.costs[-1][least]
		var way := Vector2(ROOM_ASIDES[place], up)
		var _full := cost.append(sum + _bad_at(room, room.nth, way, ROOM_SPARE_M) * REACH_MOST_M + way.length())
		_full = from.append(least)
	room.costs.append(cost)
	room.froms.append(from)
	room.nth += 1
	if room.nth < room.hoops.size():
		return
	_weigh(room, up)
	room.nth = 0
	room.level += 1
	if room.level == ROOM_UPS.size() or ROOM_UPS[room.level] > room.highest or (room.worst == 0 and ROOM_UPS[room.level] * room.hoops.size() >= room.reach):
		room.shift = room.best
		_searching = null


# Is the best of this height better than what it has?
func _weigh(room: Room, up: float) -> void:
	var at := 0
	for place in ROOM_ASIDES.size():
		if room.costs[-1][place] < room.costs[-1][at]:
			at = place
	var stuck := floori(room.costs[-1][at] / REACH_MOST_M)
	var far := fmod(room.costs[-1][at], REACH_MOST_M)
	if stuck > room.worst or (stuck == room.worst and (stuck > 0 or far >= room.reach - 0.01)):
		return
	room.worst = stuck
	room.reach = far
	for nth in range(room.hoops.size() - 1, -1, -1):
		room.best[nth] = Vector2(ROOM_ASIDES[at], up)
		at = room.froms[nth][at]
	# There is room here, so it goes no higher to look past a post.
	if stuck > 0 and stuck < STUCK_COSTS:
		room.highest = up


# The masts and piers that are drawn near these spots or between them and the player. Most have no body to find them by.
func _posts_by(spots: Array[Vector3], half: float) -> Array[AABB]:
	var room := AABB(spots[0], Vector3.ZERO)
	for spot in spots:
		room = room.expand(spot)
	var eye := get_viewport().get_camera_3d()
	if eye != null:
		var middle := room.get_center()
		room = room.expand(middle + (eye.global_position - middle).limit_length(POST_BEFORE_M))
	room = room.grow(half + ROOM_ASIDES.max())
	var posts: Array[AABB] = []
	for id in RenderingServer.instances_cull_aabb(room, get_world_3d().scenario):
		var drawn := instance_from_id(id) as MeshInstance3D
		# A mesh that is drawn anew each frame is a cable or a trail.
		if drawn == null or drawn.mesh == null or drawn.mesh is ImmediateMesh or _props.is_ancestor_of(drawn):
			continue
		# A puff of steam has a roomy box of its own round a small mesh, so the mesh counts first.
		var own := drawn.mesh.get_aabb()
		var box := drawn.global_transform * (own if own.has_volume() else drawn.custom_aabb)
		if box.size.y >= POST_TALL_M and maxf(box.size.x, box.size.z) <= POST_WIDE_M and not _walks(drawn):
			posts.append(box)
	return posts


func _walks(part: Node) -> bool:
	while part != null:
		if part is CharacterBody3D or part is RigidBody3D or part is AnimatableBody3D:
			return true
		part = part.get_parent()
	return false


# How far this hoop is from clear at such a place: of anything solid, of the ground under it, of another elite or a post, and,
# far less bad, of a post before its prizes.
func _stuck(hoop: MeshInstance3D, place: Vector3, size: float, spare: float, taken: Array[AABB], before: Array[AABB]) -> int:
	var eye := get_viewport().get_camera_3d()
	var half := _half_m(hoop)
	var high: float = _high_of.get(hoop, 0.0)
	var box := BoxShape3D.new()
	# As deep as it sways. Were the box to sway with it, the row would go to and fro at a slanted rock.
	box.size = Vector3(half * 2.0, high + HOOP_UNDER_M, 2.0 * (HOOP_OUTER_M + half * sin(HOOP_TURNS))) * size + Vector3.ONE * spare * 2.0
	# A tipped hoop leans with all it holds.
	var stands := Basis(Vector3.UP, _yaw_to_player(place)) * Basis(Vector3.BACK, hoop.rotation.z)
	var at := Transform3D(stands, place + stands.y * (high - HOOP_UNDER_M) * 0.5 * size)
	if taken.any((at * AABB(-box.size * 0.5, box.size)).intersects):
		return STUCK_COSTS
	# The edge that leans out reaches farther, above or below.
	var tipped := absf(hoop.rotation.z) > 0.01
	for side: float in [-0.5, 0.5, 0.0]:
		for deep: float in [-0.5, 0.5]:
			for up: float in ([-0.5, 0.5] if tipped and side != 0.0 else [-0.5]):
				var corner := at * (Vector3(side, up, deep) * box.size)
				if _ground(corner) >= corner.y:
					return STUCK_COSTS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = at
	query.collision_mask = SOLID_MASK
	if not _props.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return STUCK_COSTS
	var stuck := 0
	if eye != null and not before.is_empty():
		for prize: Node in hoop.get_children():
			var thing := (prize as MeshInstance3D).transform * (prize as MeshInstance3D).mesh.get_aabb()
			for side in SEEN_PARTS:
				var part := place + stands * (thing.get_center() + Vector3.RIGHT * side * thing.size.x) * size
				stuck += int(before.any(func(post: AABB) -> bool: return post.grow(spare).intersects_segment(eye.global_position, part) != null))
	return stuck


# From the mouth of the pot to every hoop that belongs to it. Never red: a red line over the yard reads as an attack.
func _tie_cords() -> void:
	var tied: Array[MeshInstance3D] = []
	if state == "offered":
		tied.assign(_pot_hoops)
		for elite in _elites:
			tied.append(elite.hoop)
	var mouth := _pot_post.global_position + Vector3.UP * LID_UP_M * _pot_size()
	for i in _cords.size():
		var cord := _cords[i]
		cord.visible = i < tied.size()
		if not cord.visible:
			continue
		var way := tied[i].global_position - mouth
		cord.global_position = mouth + way * 0.5
		if way.length() > 0.1:
			cord.look_at(tied[i].global_position, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.RIGHT)
		cord.scale = Vector3(1.0, 1.0, maxf(way.length(), 0.1))


func _drop_hoop(hoop: MeshInstance3D, delta: float) -> void:
	var at := hoop.global_position
	# What is lost lies there for a moment and sinks, so that nobody runs after it.
	var ground := _ground(at) - maxf(0.0, _clock - _spilled_at - SPILL_LIES_S) * SPILL_SINKS
	if at.y <= ground + SPILL_REST_M:
		hoop.global_position.y = ground + SPILL_REST_M
		hoop.rotation.z = 0.0
		hoop.visible = _ground(at) - ground < SPILL_GONE_M
		return
	_spilled[hoop].y -= SPILL_FALL * delta
	hoop.global_position = at + _spilled[hoop] * delta


func _dye(hoop: MeshInstance3D, risky: bool) -> void:
	# danger: a hit that lands on the ball now costs this hoop
	_tint(hoop, Palette.HAZARD if risky else Palette.BRASS)
	# A wide one tips less, so that its low side comes no nearer to the head under it.
	hoop.rotation.z = asin(sin(HOOP_TIPS) * HOOP_OUTER_M / _half_m(hoop)) if risky else 0.0


func _tint(hoop: MeshInstance3D, color: Color) -> void:
	var mat: StandardMaterial3D = hoop.material_override
	mat.albedo_color = color
	mat.emission = mat.albedo_color


func _move_hoop(hoop: MeshInstance3D, to: Vector3, size: float, delta: float) -> void:
	var share := 1.0 if MotionPrefs.reduced_motion else 1.0 - exp(-HOOP_RATE * delta)
	hoop.global_position = hoop.global_position.lerp(to, share)
	hoop.scale = hoop.scale.lerp(Vector3.ONE * size, share)
	hoop.rotation.y = _yaw_to_player(hoop.global_position) + (0.0 if MotionPrefs.reduced_motion else sin(_clock * HOOP_SWAYS) * HOOP_TURNS)


func _yaw_to_player(at: Vector3) -> float:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return 0.0
	var way := eye.global_position - at
	return atan2(way.x, way.z)


func _dress_pot() -> void:
	if _pot != null:
		_pot.scale = Vector3.ONE * _pot_size()
	if _pot != null and _pot_post != null:
		var use_glb := _pot.get_parent() != _pot_post
		if _pot_glow != null:
			_pot_glow.visible = filled > 0 and state == "offered" and not use_glb
			_pot_glow.position.y = _pot.position.y + 0.68 * _pot_size()
			_pot_glow.scale = Vector3.ONE * (0.8 + 0.36 * filled)
		if _pot_next != null:
			_pot_next.visible = filled < MAX_RINGS and state == "offered" and not use_glb
			_pot_next.position = _pot.position
			_pot_next.scale = Vector3.ONE * (_pot_size() + POT_GROWS)
	if _lid != null:
		_lid.visible = state == "offered" and not pays()
		_lid.position = Vector3.UP * LID_UP_M * _pot_size()
		_lid.scale = Vector3.ONE * _pot_size()
	for hoop in _bell_hoops:
		hoop.visible = takes_rings()
		_dye(hoop, rings > 0)
	for hoop in _pot_hoops:
		hoop.visible = state == "offered"
		_dye(hoop, at_stake())
	for elite in _elites:
		elite.hoop.visible = state == "offered"
		_dye(elite.hoop, at_stake())
	for i in _tier_ring_mats.size():
		var lit := i < filled
		var owed := not lit and i < rings
		_tier_rings[i].visible = state == "offered"
		var mat := _tier_ring_mats[i]
		mat.albedo_color = Color(Palette.BRASS if lit or owed else Palette.STEEL, 0.72 if lit else 0.36 if owed else 0.16)
		mat.emission = Palette.AMBER if lit else Palette.STEEL
		mat.emission_energy_multiplier = FlashGuard.emit(1.65 if lit else 0.12)
	if _guide_arc != null:
		_guide_arc.visible = pays()


func _show_water(on: bool) -> void:
	if _water == null:
		return
	_water.visible = on
	_water_mat.albedo_color.a = WATER_ALPHA if sluice == "flooding" else WARN_ALPHA
	if _water_rim != null:
		_water_rim.visible = on
		_water_rim_mat.albedo_color.a = 0.75 if sluice == "flooding" else 0.35
