extends Node3D

const LoosePaint := preload("res://src/core/loose_paint.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const Heavy := preload("res://src/core/heavy.gd")
const Interact := preload("res://src/world/interact.gd")
const WorkStrokes := preload("res://src/world/work_strokes.gd")
const PropKicks := preload("res://src/presentation/prop_kicks.gd")
const Kit := preload("res://src/presentation/destructible_kit.gd")
const Consumables := preload("res://src/build/consumables.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const BREAK_DUST_SHADER := preload("res://assets/shaders/break_dust.gdshader")


signal piece_shattered(bounds: AABB)
signal jar_smashed(at: Vector3)

const CELL_M := 12.0
const BUILD_SLICE_USEC := 3000
const WORLD_LAYER := 1
const BALL_RADIUS := 1.0
const WALL_REACH := 3.0
const WALL_SPEED := 8.0
const RAM_MIN_PER_CRUISE := 0.85
const REFUSED_FLOOR := 0.4
const REFUSED_GAP_S := 3.0
const CONTACT_M := BALL_RADIUS + 0.5
const DROP_GAP_M := 0.35
## A floor gives way this long before the drawn ball would touch it. The drawn ball trails the physics ball, and a
## slam that touches the floor is anchored there, above the hole. In seconds, not ticks: the slam ends as the floor
## opens, and one that ended a metre earlier on a slow clock fell slower and missed the slide below.
const DROP_LEAD_S := 0.07
const HEADING_COS := 0.5
const JUMP_RESET_M := 20.0
const CAMP_BASE_HIT := 90.0
const CAMP_OTHER_MULT := 0.5
const CAMP_HIT_GAP_S := 0.28
const CAMP_DAMAGE_GAP_S := 0.05
const BOLT_CAMP_MULT := 2.0
const CAMP_DEBRIS_CAP := 24
const CAMP_DEBRIS_LIFE := 2.4
# What a blast throws, plates about PLATE_M from middle to edge: the lid straight up, tumbling end over end, the torn strip low and to the side.
const PLATE_M := 0.75
const BLOWN := {
	"Lid": {"lift": 17.0, "fwd": 0.1, "side": 1.6, "spin": Vector3(9.0, 1.2, 3.0), "half_h": 0.1, "flat": true, "life": 4.0},
	"Strip": {"lift": 7.0, "fwd": 0.3, "side": -6.0, "spin": Vector3(-6.0, 3.0, 5.0), "half_h": 0.12, "flat": true, "rest": PI * 0.5, "life": 3.4},
}
const CAMP_DUST_POOL := 14
const CAMP_DUST_LIFE := 1.35
const CAMP_DOOR_MAX_RAD := 1.55
const CAMP_SPIN_RAD_S := 1.6
const CAMP_SPIN_STOP_S := 2.0
# Past this a machine at work is a few pixels.
const WORK_SEEN_M := 220.0
const DUST_TINTS := {
	"concrete": Color("dfd6c4"),
	"iron": Color("9b6043"),
	"rock": Color("a49078"),
	"coal": Color("32302d"),
	"timber": Color("b98f5a"),
}

const MODEL_PATH := "res://assets/models/%s.glb"
const TIER_MIN := 1
const TIER_MAX := 5
const SHARDS_LIGHT := 4
const SHARDS_HEAVY := 6
const CHIPS_MIN := 2
const CHIPS_MAX := 3
const SHARD_POOL := PropKicks.LIVE_CAP
const PUFF_POOL := 8
const NODE_CEILING := 32
const SPECK := 0.01
const SHARD_LIFE := Vector2(0.7, 1.2)
const SHARD_CARRY := 0.5
const SHARD_LIFT := 3.0
const PUFF_LIFE := 0.6
# A fuel drum: two of them bring down a common machine, one does not.
const DRUM_DAMAGE := 40.0
const DRUM_TOSS := 12.0

# The source of a break by an automatic shot. Its shrapnel is nobody's hand.
const BY_ITSELF := "item_proc"
# Blasts of a gun, a charge or a device. Everything else that breaks a piece is the ball's work, the park's or a machine's.
const GUN_BLASTS := ["weapon", "rapid_laser", "forked_lead", "arc_caster", "pylon_turret", "sticky_charge", "claw_sweep", "ledger_reader",
	"cannon_lane", "cannon_rail", "cannon_mortar", "sticky", "slag_mortar", "scrap_rocket", "silo_battery", "gyro_foundry", "det_cord", "cap_charge",
	"quake_knock", "second_bell"]
const SHRAPNEL_M := 2.5
const SHRAPNEL_MAX := 3
const SHRAPNEL_COS := 0.7071
const HEAVY_SHRAPNEL_M := 4.0
const HEAVY_SHRAPNEL_MULT := 1.25
const CHAIN_MIN_SPEED_PER_CRUISE := 1.25
const CHAIN_MIN_HEFT := 3
const CHAIN_SHATTER_M := 3.6
const CHAIN_MAX_TIER := 2
const CHAIN_MAX_PIECES := 2
const CHAIN_MAX_DEPTH := 1
const BASE_FORCE := 12.0
const TIER_SCALE := [0.5, 0.7, 1.0, 1.3, 1.6]

const SCRAP_CAP := 35
const COG_CAP := 20
const CONSUMABLE_CAP := 3
const LOOT := {1: [1, 0], 2: [2, 1], 3: [3, 2], 4: [4, 2], 5: [4, 2]}
const TIER1_CHANCE := 0.5

const FORBIDDEN_ELEMENTS := ["kicker", "drop", "half_pipe", "rail", "grind_line", "elevated_line", "flow_line",
	"ledge", "bowl", "tunnel", "anchor_field", "ground", "bank", "terrace"]
const TERRAIN_KINDS := ["terrain", "heightfield", "landform", "ground", "bank", "terrace"]
const FOOTING_PREFIXES := ["flume_bent_", "flume_ride_pier_"]
const FOOTING_KINDS := ["world_anchor", "hoodoo", "saguaro"]
const SOFT_TAGS := ["plant", "soft", "foliage"]
const GUARDED_SOCIETIES := ["hohokam", "ancestral_puebloan"]

const FAMILY_BY_TIER := Kit.FAMILY_BY_TIER
const STUFF := {"wood": "wood", "timber": "wood", "masonry": "rock", "brick": "rock", "rock": "rock", "glass": "rock",
	"cloth": "wood", "bale": "wood", "dials": "wood"}
# What flies off by stuff: the numbers of ImpactLook.Form. Only metal throws riveted plates and sparks.
const SPRAY_FORM := {"metal": 1, "wood": 6, "rock": 7}
const SPARK_COLOUR := Color("ffd27a")
const SHARD_SIZE := 0.35
const VIEW_END_M := 320.0
const VIEW_MARGIN_M := 30.0
const BIG_EXTENT_M := 20.0

var scrap_cap := SCRAP_CAP
var cog_cap := COG_CAP
var consumable_cap := CONSUMABLE_CAP

var _pieces := {}
var _order: Array[String] = []
var cells_searched := 0  # the most that one search looked at
var _grid := {}
var _refused: Array[Dictionary] = []
var _breaks: Array[String] = []
var _paid_before := {}
var _scrap_paid := 0
var _cogs_paid := 0
var _consumables_paid := 0
var _shrapnel_hits := 0
var _chain_breaks := 0
var _clock := 0.0
var _fuses: Array[Dictionary] = []
var _prev := Vector3.ZERO
var _have_prev := false
var _floor_gave := false
var _last_heft := 1
var _swing_heft_bonus := 0
var _cruise := 14.0
var _cruise_override := false
var _ctx: Object = null
var _tuning: Object = null
var _build: Object = null
var _seed := 0
var _run_id := ""
var _stage := 0
var _scrap: Object = null
var _combat: Object = null
var _cue: Callable = Callable()
var _sfx: Callable = Callable()
var _weight: Callable = Callable()
# While a gun breaks something, and whatever that sets off.
var _by_gun := false
var _spray: Callable = Callable()
var _events: Object = null
var _enemies: Callable = Callable()
var _no_visuals := false
var _exiting := false

var _queue: Array[Callable] = []
var _entry_skip_until := -1
var _material: StandardMaterial3D = null
var _flying_material: StandardMaterial3D = null
var _iron_mat: StandardMaterial3D = null
var plain_iron_tint: Variant = null
var _shard_meshes := {}
var _piece_meshes := {}
var _puff_mesh: Mesh = null
var _shards: Array = []
var _puffs: Array = []
var _camp_debris: Array = []
# The ground's height at (x, z), where whoever builds the pieces knows it.
var _height := Callable()
var _dust_clouds: Array = []
var _active_dust: Array[Shard] = []
var _active_shards: Array[Shard] = []
var _moving: Array[Piece] = []
var _dust_mat: ShaderMaterial = null
# The same dust with the view kept clear round the ball.
var _clear_dust_mat: ShaderMaterial = null
var _dust_mesh: ArrayMesh = null
var _spray_calls := 0
var _camp_fx_ready := false
var _break_gaps := {}
var _last_ball_pos := Vector3.INF
var _live_serial := 0
var _fx := RandomNumberGenerator.new()


class Piece extends RefCounted:
	var id := ""
	var tier := 1
	var centre := Vector3.ZERO
	var half := Vector3.ONE * 0.5
	var basis := Basis.IDENTITY
	var bounds := AABB()
	var family := ""
	var order := 0
	var intact := true
	# Loose, it breaks at any pace.
	var loose := false
	# No body: it is broken through, never run into.
	var passable := false
	var refused_at := -1000.0
	var tint := ""
	var torn := false
	var drop_mps := 0.0
	var body: StaticBody3D = null
	var shape: CollisionShape3D = null
	var mesh: MeshInstance3D = null
	var visual: Node3D = null
	var remains: Node3D = null
	var max_hp := 0.0
	var hp := 0.0
	var break_by := ""
	# A move name: every other move passes over the piece and leaves it whole.
	var only_by := ""
	var drawn := true
	var solid := true
	var scrap_reward := -1
	var on_break: Callable = Callable()
	var on_hit_fx: Callable = Callable()
	var hit_at := -1000.0
	var damage_at := -1000.0
	var ram_at := -1000.0
	var wobble_t := 0.0
	var wobble_dir := Vector3.ZERO
	var base_visual_pos := Vector3.ZERO
	var fly_parts: Array = []
	var door_axis := "y"
	var door_node: Node3D = null
	var door_t := 0.0
	var door_dur := 0.0
	var spin_axis := Vector3.UP
	var spin_node: Node3D = null
	var spin_home := Basis.IDENTITY
	var spin_angle := 0.0
	var spin_rate := 0.0
	var spin_stopping := false
	var strokes: Array[WorkStrokes.Stroke] = []
	var work_shown := -1.0
	var dust_kind := ""
	var spark_scale := 1.0
	# Pieces that go up with this one.
	var sets_off: Array = []
	var fuse_s := 0.0
	var blast_m := 0.0
	var shot_breaks := false
	var lamp_lit := true


class CampDebris extends RefCounted:
	var node: Node3D = null
	var live := false
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var ground := 0.0
	var t := 0.0
	var life := CAMP_DEBRIS_LIFE
	var base_scale := Vector3.ONE
	var roll := false
	var half_h := 0.45
	# A plate comes to rest on a face, not on its edge.
	var flat := false
	var rest := 0.0
	var settled := false


class Shard extends RefCounted:
	var node: MeshInstance3D = null
	var live := false
	var serial := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var ground := 0.0
	var t := 0.0
	var life := 1.0
	var base := 1.0
	var puff := false


static func validate_row(row: Dictionary, taken: Dictionary = {}) -> String:
	var id := String(row.get("id", ""))
	if id == "":
		return "no id"
	if taken.has(id):
		return "id already taken"
	var tier := int(row.get("tier", 0))
	if tier < TIER_MIN or tier > TIER_MAX:
		return "tier out of range"
	if _vec(row.get("at")) == Vector3.INF:
		return "no position"
	var size := _vec(row.get("size"))
	if size == Vector3.INF or size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
		return "no size"
	var element := String(row.get("element", ""))
	if element != "" and element in FORBIDDEN_ELEMENTS:
		return "ridden or terrain element " + element
	if bool(row.get("terrain", false)) or bool(row.get("heightfield", false)) or String(row.get("landform", "")) != "" \
			or String(row.get("kind", "")) in TERRAIN_KINDS or String(row.get("source", "")) == "park_terrain":
		return "terrain"
	for key in ["parent_element", "under", "ridden_by"]:
		if String(row.get(key, "")) in FORBIDDEN_ELEMENTS:
			return "stands under a ridden element"
	if bool(row.get("world_anchor", false)) or "world_anchor" in (row.get("groups", []) as Array) \
			or String(row.get("kind", "")) in FOOTING_KINDS:
		return "grapple footing"
	for prefix in FOOTING_PREFIXES:
		if id.begins_with(prefix):
			return "grapple footing"
	var asset: Variant = row.get("asset", {})
	var tags: Array = (row.get("tags", []) as Array).duplicate()
	if asset is Dictionary:
		if (asset as Dictionary).has("perch"):
			return "perch asset"
		tags.append_array((asset as Dictionary).get("tags", []) as Array)
	if row.has("perch"):
		return "perch asset"
	if "tall" in tags:
		return "tall asset"
	for tag in tags:
		if String(tag) in SOFT_TAGS:
			return "soft foliage"
	if String(row.get("source", "")) == "park_props" or bool(row.get("foliage", false)):
		return "park prop"
	if String(row.get("society", "")) in GUARDED_SOCIETIES:
		return "guarded society"
	return ""


# A row with `ground_offset` stands that far above the ground under its middle, whatever height its `at` carries.
# `height` is the ground's height at (x, z).
static func on_ground(row: Dictionary, height: Callable) -> Dictionary:
	if not row.has("ground_offset") or not (row.get("at") is Array):
		return row
	var out := row.duplicate(true)
	var p: Array = row["at"]
	out["at"] = [float(p[0]), float(height.call(float(p[0]), float(p[2]))) + float(row["ground_offset"]), float(p[2])]
	return out


func build(map_or_rows: Variant, ctx: Variant) -> void:
	teardown()
	_exiting = false
	_bind(ctx)
	var rows: Array = []
	if map_or_rows is Array:
		rows = map_or_rows
	elif map_or_rows is Dictionary:
		rows = (map_or_rows as Dictionary).get("destructible_rows", (map_or_rows as Dictionary).get("rows", [])) as Array
	var taken := {}
	for id in _ctx_get(ctx, "owned_ids", []) as Array:
		taken[String(id)] = true
	var root: Variant = _ctx_get(ctx, "root", null)
	if not is_inside_tree() and root is Node and is_instance_valid(root):
		(root as Node).add_child(self)
	for row in rows:
		var why := validate_row(row, taken) if row is Dictionary else "not a row"
		if why != "":
			_refused.append({"id": String(row.get("id", "")) if row is Dictionary else "", "reason": why})
			continue
		var piece := _register(row)
		taken[piece.id] = true
	if not _no_visuals:
		_queue_visuals()
		_ensure_camp_fx_pools()
		if bool(_ctx_get(ctx, "defer_skip", false)):
			_entry_skip_until = Engine.get_process_frames() + 1
		else:
			_entry_skip_until = -1
	set_process(true)


func finish_build() -> void:
	while not _queue.is_empty():
		(_queue.pop_front() as Callable).call()


func is_built() -> bool:
	return _queue.is_empty()


func prepare_frame() -> void:
	_slice(BUILD_SLICE_USEC)


func prepare_reap() -> void:
	set_process(false)
	_queue.clear()
	# A row's own models join the tree a slice at a time: free the ones still waiting.
	for piece: Piece in _pieces.values():
		for node in [piece.visual, piece.remains]:
			if node != null and is_instance_valid(node) and node.get_parent() == null:
				node.queue_free()
	_pieces.clear()
	_order.clear()
	_grid.clear()
	_refused.clear()
	_breaks.clear()
	_shards.clear()
	_puffs.clear()
	_camp_debris.clear()
	_dust_clouds.clear()
	_active_dust.clear()
	_active_shards.clear()
	_moving.clear()
	var dust_holder := get_node_or_null("CampDustPool")
	if dust_holder != null and is_instance_valid(dust_holder):
		remove_child(dust_holder)
		dust_holder.queue_free()
	_camp_fx_ready = false
	_break_gaps.clear()
	_fuses.clear()
	_last_ball_pos = Vector3.INF
	_ctx = null
	_tuning = null
	_build = null


static func _clear_mesh_overrides(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = null
		for s in mi.get_surface_override_material_count():
			mi.set_surface_override_material(s, null)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var cmi := child as MeshInstance3D
		cmi.material_override = null
		for s in cmi.get_surface_override_material_count():
			cmi.set_surface_override_material(s, null)


func teardown() -> void:
	for piece in _pieces.values():
		var p := piece as Piece
		for node in [p.body, p.mesh, p.visual, p.remains]:
			if node != null and is_instance_valid(node):
				_clear_mesh_overrides(node)
				if not _exiting and node.get_parent() == self:
					remove_child(node)
				node.queue_free()
	for list in [_shards, _puffs, _dust_clouds]:
		for entry in list:
			var node: Node = (entry as Shard).node
			if node != null and is_instance_valid(node):
				_clear_mesh_overrides(node)
				if not _exiting and node.get_parent() == self:
					remove_child(node)
				node.queue_free()
	for entry in _camp_debris:
		var cd := entry as CampDebris
		if cd != null and cd.node != null and is_instance_valid(cd.node):
			_clear_mesh_overrides(cd.node)
			if not _exiting and cd.node.get_parent() == self:
				remove_child(cd.node)
			cd.node.queue_free()
	_pieces.clear()
	_order.clear()
	_grid.clear()
	_refused.clear()
	_breaks.clear()
	_shards.clear()
	_puffs.clear()
	_camp_debris.clear()
	_dust_clouds.clear()
	_active_dust.clear()
	_active_shards.clear()
	_moving.clear()
	var dust_holder := get_node_or_null("CampDustPool")
	if dust_holder != null and is_instance_valid(dust_holder):
		remove_child(dust_holder)
		dust_holder.queue_free()
	_camp_fx_ready = false
	_spray_calls = 0
	_break_gaps.clear()
	_fuses.clear()
	_last_ball_pos = Vector3.INF
	_queue.clear()
	_shard_meshes.clear()
	_piece_meshes.clear()
	_puff_mesh = null
	_dust_mesh = null
	_dust_mat = null
	_clear_dust_mat = null
	_material = null
	_flying_material = null
	_paid_before = {}
	_scrap_paid = 0
	_cogs_paid = 0
	_consumables_paid = 0
	_shrapnel_hits = 0
	_chain_breaks = 0
	_clock = 0.0
	_have_prev = false
	_swing_heft_bonus = 0
	_live_serial = 0
	_ctx = null
	_tuning = null
	_build = null
	_cruise_override = false


func _exit_tree() -> void:
	_exiting = true
	teardown()


func ids() -> Array[String]:
	return _order.duplicate()


func state_of(id: String) -> String:
	if not _pieces.has(id):
		return ""
	return "intact" if (_pieces[id] as Piece).intact else "shattered"


func advance_clock(dt: float) -> void:
	_clock += dt


func has_piece(id: String) -> bool:
	return _pieces.has(id)


func hp_of(id: String) -> float:
	return (_pieces[id] as Piece).hp if _pieces.has(id) else 0.0


func max_hp_of(id: String) -> float:
	return (_pieces[id] as Piece).max_hp if _pieces.has(id) else 0.0


func break_by_of(id: String) -> String:
	return (_pieces[id] as Piece).break_by if _pieces.has(id) else ""


func add_piece(row: Dictionary) -> bool:
	var why := validate_row(row, _pieces)
	if why != "":
		_refused.append({"id": String(row.get("id", "")), "reason": why})
		return false
	var p := _register(row)
	if not _no_visuals:
		if p.visual != null or p.remains != null:
			_attach_custom_nodes(p)
		elif is_inside_tree():
			if _material == null:
				_make_material()
			_make_mesh(p)
	return true


func hit_piece(id: String, move: String, base_damage: float, at: Vector3, dir: Vector3, speed: float, radial := false, source := "") -> Dictionary:
	if not _pieces.has(id):
		return {"hit": false, "broken": false, "dealt": 0.0, "hp": 0.0}
	var p := _pieces[id] as Piece
	if not p.intact or (p.only_by != "" and move != p.only_by):
		return {"hit": false, "broken": false, "dealt": 0.0, "hp": p.hp}
	if p.max_hp <= 0.0:
		_shatter(p, at, dir, speed, radial, source, _last_heft)
		return {"hit": true, "broken": true, "dealt": 0.0, "hp": 0.0}
	# A bolt or a swing that lands just ahead of the roller must not
	# shield the machine from that ram. Debounce each contact separately.
	var shot := move == "damage"
	var ram := move == "ram"
	var last := p.damage_at if shot else (p.ram_at if ram else p.hit_at)
	if _clock - last < (CAMP_DAMAGE_GAP_S if shot else CAMP_HIT_GAP_S):
		return {"hit": false, "broken": false, "dealt": 0.0, "hp": p.hp}
	if shot:
		p.damage_at = _clock
	elif ram:
		p.ram_at = _clock
	else:
		p.hit_at = _clock
	var mult := 1.0 if (p.break_by == "" or move == p.break_by) else CAMP_OTHER_MULT
	var dealt := maxf(0.0, base_damage * mult)
	p.hp = maxf(0.0, p.hp - dealt)
	if p.hp <= 0.0:
		_shatter(p, at, dir, speed, radial, source if source != "" else move, _last_heft)
		return {"hit": true, "broken": true, "dealt": dealt, "hp": 0.0}
	_damage_feedback(p, at, dir, speed)
	return {"hit": true, "broken": false, "dealt": dealt, "hp": p.hp}


## Marks a piece broken with no sound, debris or pay: it went with something else, or before a retry.
func settle_broken(id: String) -> void:
	var p := _pieces.get(id) as Piece
	if p == null or not p.intact:
		return
	p.intact = false
	_moving.erase(p)
	_disarm(p)
	_show_remains(p)
	_unfile(p)


## `most`: how many of the shared clouds this call may take.
func raise_dust(at: Vector3, half: Vector3, dust_kind: String, dir := Vector3.FORWARD, speed := 10.0, most := 10, clear_ball := false) -> void:
	if _no_visuals or most <= 0:
		return
	_ensure_camp_fx_pools()
	_spawn_camp_dust(at.y - half.y, half, dust_kind, at, dir, speed, most, clear_ball)


func on_damage(at: Vector3, radius: float, amount: float, source := "damage", dir := Vector3.FORWARD) -> String:
	if _pieces.is_empty() or amount <= 0.0:
		return ""
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	var push := flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var cruise := _live_cruise()
	for p in _near(at, at, maxf(radius, 0.5)):
		if not p.intact or p.max_hp <= 0.0 and not (p.shot_breaks and source != BY_ITSELF):
			continue
		var near := _closest(p, at)
		if at.distance_to(near) > maxf(radius, 0.5):
			continue
		var outer := _by_gun
		_by_gun = true
		var res := hit_piece(p.id, "damage", amount * BOLT_CAMP_MULT, near, push, cruise, false, source)
		_by_gun = outer
		if bool(res["hit"]):
			return p.id
	return ""


# What flies off a piece when it is hit: wood, rock or metal.
func stuff_of(id: String) -> String:
	return _stuff(_pieces[id]) if _pieces.has(id) else ""


# The same for whatever whole piece stands closest within reach, or nothing.
func stuff_near(at: Vector3, reach: float) -> String:
	var best := _closest_piece(at, reach)
	return _stuff(best) if best != null else ""


# And the colour of its crumbs.
func colour_near(at: Vector3, reach: float) -> Color:
	var best := _closest_piece(at, reach)
	return _stuff_colour(best) if best != null else SPARK_COLOUR


func _closest_piece(at: Vector3, reach: float) -> Piece:
	var best: Piece = null
	var closest := reach
	for p in _near(at, at, reach):
		var away := at.distance_to(_closest(p, at)) if p.intact else INF
		if away <= closest:
			closest = away
			best = p
	return best


static func _stuff(piece: Piece) -> String:
	return String(STUFF.get(Kit.sfx_id_for(piece.tier, piece.family).trim_prefix(Kit.SFX_PREFIX), "metal"))


static func _shard_family(piece: Piece) -> String:
	return {"wood": "wood", "rock": "masonry"}.get(_stuff(piece), FAMILY_BY_TIER.get(piece.tier, "scrap"))


static func _stuff_colour(piece: Piece) -> Color:
	match _stuff(piece):
		"wood":
			return DUST_TINTS["timber"]
		"rock":
			return DUST_TINTS.get(piece.dust_kind if piece.dust_kind != "iron" else "rock", DUST_TINTS["concrete"])
	return SPARK_COLOUR


func tier_of(id: String) -> int:
	return (_pieces[id] as Piece).tier if _pieces.has(id) else 0


func intact_count() -> int:
	var n := 0
	for piece in _pieces.values():
		if (piece as Piece).intact:
			n += 1
	return n


# Whether the piece's own model is on screen, whole.
func shows_model(id: String) -> bool:
	var view: Node3D = (_pieces[id] as Piece).visual if _pieces.has(id) else null
	return view != null and view.is_visible_in_tree()


# For a piece that something else carries about. A broken piece stays where it broke.
func move_piece(id: String, centre: Vector3) -> void:
	if not _pieces.has(id) or not (_pieces[id] as Piece).intact:
		return
	var p := _pieces[id] as Piece
	_unfile(p)
	p.bounds.position += centre - p.centre
	p.centre = centre
	_file(p)
	p.body.position = centre
	if p.visual != null and is_instance_valid(p.visual):
		p.visual.position = centre
		p.base_visual_pos = centre


func loosen(id: String, loose: bool) -> void:
	if _pieces.has(id):
		(_pieces[id] as Piece).loose = loose


func body_of(id: String) -> StaticBody3D:
	return (_pieces[id] as Piece).body if _pieces.has(id) else null


func bounds_of(id: String) -> AABB:
	return (_pieces[id] as Piece).bounds if _pieces.has(id) else AABB()


func contains_point(id: String, point: Vector3, margin: float = 0.0) -> bool:
	if not _pieces.has(id):
		return false
	var p := _pieces[id] as Piece
	var local := p.basis.inverse() * (point - p.centre)
	var reach := p.half + Vector3.ONE * margin
	return absf(local.x) <= reach.x and absf(local.y) <= reach.y and absf(local.z) <= reach.z


func refusals() -> Array[Dictionary]:
	return _refused.duplicate()


# What this park's pieces have paid. A piece may stand again after Continue, but it never pays a second time.
func paid() -> Dictionary:
	var ids := _paid_before.duplicate()
	for id in _breaks:
		ids[id] = true
	return {"ids": ids.keys(), "scrap": _scrap_paid, "cogs": _cogs_paid, "consumables": _consumables_paid}


func paid_before(left: Variant) -> void:
	if not left is Dictionary or not left.get("ids") is Array:
		return
	for id in left.ids:
		_paid_before[String(id)] = true
	_scrap_paid = int(left.get("scrap", 0))
	_cogs_paid = int(left.get("cogs", 0))
	_consumables_paid = int(left.get("consumables", 0))


func break_order() -> Array[String]:
	return _breaks.duplicate()


func loot() -> Dictionary:
	return {"scrap": _scrap_paid, "cogs": _cogs_paid}


func consumables_paid() -> int:
	return _consumables_paid


func shrapnel_hits() -> int:
	return _shrapnel_hits


func chain_breaks() -> int:
	return _chain_breaks


func live_shards() -> int:
	return _live_of(_shards)


func live_puffs() -> int:
	return _live_of(_puffs)


func live_camp_debris() -> int:
	var n := 0
	for entry in _camp_debris:
		if (entry as CampDebris).live:
			n += 1
	return n


func live_dust_clouds() -> int:
	return _live_of(_dust_clouds)


func live_sparks() -> int:
	return _spray_calls


func spray_calls() -> int:
	return _spray_calls


func camp_fx_prewarmed() -> bool:
	return _camp_fx_ready


func dust_mesh_is_quad() -> bool:
	return _dust_mesh != null and bool(_dust_mesh.get_meta("is_quad", false))


func stop_piece_spin(id: String) -> bool:
	if not _pieces.has(id):
		return false
	var p := _pieces[id] as Piece
	if p.spin_node == null or not is_instance_valid(p.spin_node):
		return false
	p.spin_stopping = true
	p.strokes.clear()
	return true


# The nearest machine that works to the park's tick, or Vector3.INF.
func nearest_at_work(from: Vector3, reach_m: float) -> Vector3:
	var best := Vector3.INF
	var far := reach_m * reach_m
	for p in _moving:
		var gap := p.centre.distance_squared_to(from)
		if gap < far and not p.strokes.is_empty():
			far = gap
			best = p.centre
	return best


# The arms of all machines at work whose middle lies between those distances from there.
func arms_at_work(from: Vector3, near_m: float, far_m: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in _moving:
		var gap := p.centre.distance_to(from)
		if gap >= near_m and gap <= far_m:
			for s in p.strokes:
				if s.move == WorkStrokes.Move.SWAY:
					out.append(WorkStrokes.blade_of(s))
	return out


func parts_at_work(id: String) -> Array:
	return (_pieces[id] as Piece).strokes.map(func(s: WorkStrokes.Stroke) -> Node3D: return s.node) if _pieces.has(id) else []


func _tick() -> Variant:
	return _ctx.get("work_tick") if is_instance_valid(_ctx) else null


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_position if camera != null else Vector3.ZERO


func spin_rate_of(id: String) -> float:
	return (_pieces[id] as Piece).spin_rate if _pieces.has(id) else 0.0


func spin_angle_of(id: String) -> float:
	if not _pieces.has(id):
		return 0.0
	return (_pieces[id] as Piece).spin_angle


func step_fx(dt: float) -> void:
	_run_fx(dt)


func open_piece_door(id: String, duration_s := 1.6) -> bool:
	if not _pieces.has(id):
		return false
	var p := _pieces[id] as Piece
	if not p.intact or p.door_node == null or not is_instance_valid(p.door_node):
		return false
	# A second wave extends an open door instead of slamming it shut.
	_animate(p)
	p.door_t = clampf(p.door_t, 0.001, 0.25)
	p.door_dur = maxf(0.4, duration_s) + p.door_t
	_set_lamp_state(p.visual, true, true)
	if _sfx.is_valid():
		_sfx.call("door_tick", p.centre)
	return true


func door_angle_of(id: String) -> float:
	if not _pieces.has(id):
		return 0.0
	var p := _pieces[id] as Piece
	if p.door_node == null or not is_instance_valid(p.door_node):
		return 0.0
	return absf(p.door_node.rotation.x) if p.door_axis == "x" else absf(p.door_node.rotation.y)


func lamp_lit_of(id: String) -> bool:
	return _pieces.has(id) and (_pieces[id] as Piece).lamp_lit


func break_surface_gap(id: String) -> float:
	return float(_break_gaps.get(id, INF))


func spawn_sparks(at: Vector3, _count := 8, dir := Vector3.UP, speed := 14.0, secondary := true, spread := 1.0, stuff := "metal", colour := SPARK_COLOUR) -> void:
	if _no_visuals or MotionPrefs.reduced_motion:
		return
	_spray_calls += 1
	if _spray.is_valid():
		var power := clampf(speed / 16.0, 0.75, 1.4) * spread
		_spray.call(at, dir, power, {"form": SPRAY_FORM[stuff], "color": colour, "idle_only": secondary})


func pool_nodes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for list in [_shards, _puffs]:
		for entry in list:
			out.append((entry as Shard).node)
	return out


func shard_pool_size() -> int:
	return _shards.size()


func material() -> StandardMaterial3D:
	return _material


# The one all shards and puffs share. It thins close before the lens.
func flying_material() -> StandardMaterial3D:
	if _flying_material == null:
		_flying_material = LoosePaint.of(_material)
	return _flying_material


func on_ball(ball_pos: Vector3, velocity: Vector3, heft_class: int, dt: float = 1.0 / 60.0) -> void:
	_clock += dt
	_burn_fuses()
	_last_heft = heft_class
	_last_ball_pos = ball_pos
	var from := ball_pos
	if _have_prev and _prev.distance_to(ball_pos) <= JUMP_RESET_M:
		from = _prev
	_prev = ball_pos
	_have_prev = true
	if _pieces.is_empty():
		return
	_land_on(ball_pos, velocity, heft_class)
	var flat_v := Vector3(velocity.x, 0.0, velocity.z)
	var flat := flat_v.length()
	if velocity.is_zero_approx():
		return
	var heading := flat_v.normalized()
	var motion := velocity * dt
	var to := ball_pos + flat_v * dt
	var reach := WALL_REACH + flat / 30.0
	var contacts: Array[Dictionary] = []
	var effective_heft := mini(TIER_MAX, heft_class + clampi(_swing_heft_bonus, 0, 1))
	for p in _near(from, ball_pos + motion, reach + BALL_RADIUS):
		if not p.intact or p.drop_mps > 0.0:
			continue
		if p.max_hp > 0.0:
			if p.only_by != "" and p.only_by != _contact_move(p):
				continue
			var fraction := _contact_fraction(p, ball_pos, motion)
			if fraction != INF:
				contacts.append({"piece": p, "fraction": fraction})
			continue
		if flat < 0.01:
			continue
		if p.passable:
			var touch := _sweep(p, from, to)
			if float(touch["dist"]) <= CONTACT_M:
				_shatter(p, touch["at"], heading, flat, false, "", effective_heft)
			continue
		var seen := _sweep(p, from, to)
		var dir: Vector3 = seen["dir"]
		var dist: float = seen["dist"]
		var leaned_on := p.torn and dist <= CONTACT_M
		if dist > reach or (heading.dot(dir) < HEADING_COS and not leaned_on):
			continue
		if _gives_way(p, flat, heft_class):
			_shatter(p, seen["at"], heading, flat, false, "", effective_heft)
		elif dist <= CONTACT_M and flat >= REFUSED_FLOOR * _live_cruise():
			_refuse(p, seen["at"], heading)
	if not contacts.is_empty():
		_resolve_contacts(contacts, ball_pos, motion, velocity.length())


## Whether a ball that rolls at it this fast goes right through the piece.
func gives_way(id: String, speed: float, heft_class: int) -> bool:
	var p := _pieces.get(id) as Piece
	return p != null and p.intact and p.max_hp <= 0.0 and (p.passable or _gives_way(p, speed, heft_class))


func _gives_way(p: Piece, speed: float, heft_class: int) -> bool:
	return p.loose or (mini(TIER_MAX, heft_class + clampi(_swing_heft_bonus, 0, 1)) >= p.tier and speed >= _bar(p.tier))


func _resolve_contacts(contacts: Array[Dictionary], start: Vector3, motion: Vector3, speed: float) -> void:
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.fraction < b.fraction or (a.fraction == b.fraction and a.piece.id < b.piece.id))
	var blocked := INF
	for hit in contacts:
		var p: Piece = hit.piece
		if hit.fraction > blocked:
			break
		var at := _closest(p, start + motion * float(hit.fraction))
		var damage := CAMP_BASE_HIT * minf(speed / maxf(_live_cruise(), 0.01), 1.5)
		hit_piece(p.id, _contact_move(p), damage, at, motion.normalized(), speed)
		if p.intact:
			blocked = hit.fraction


func _contact_move(p: Piece) -> String:
	# A swinging roller still makes direct body contact with a ram lock.
	return "smash" if _swing_heft_bonus > 0 and p.only_by != "ram" else "ram"


# In box space, the nearest feature changes only at a face plane. Within
# each interval the squared distance to that face, edge or corner is quadratic.
static func _contact_fraction(p: Piece, start: Vector3, motion: Vector3) -> float:
	var origin := (start - p.centre) * p.basis
	var travel := motion * p.basis
	var half := p.half
	var offset := origin - origin.clamp(-half, half)
	if offset.dot(travel) >= 0.0 or offset.length() > BALL_RADIUS + travel.length():
		return INF
	var cuts := [0.0, 1.0]
	for axis in 3:
		if travel[axis] == 0.0:
			continue
		for side in [-half[axis], half[axis]]:
			var t := (float(side) - origin[axis]) / travel[axis]
			if t > 0.0 and t < 1.0:
				cuts.append(t)
	cuts.sort()
	for i in cuts.size() - 1:
		var lo: float = cuts[i]
		var hi: float = cuts[i + 1]
		var here := origin + travel * lo
		var away := here - here.clamp(-half, half)
		var c := away.length_squared() - BALL_RADIUS * BALL_RADIUS
		if c <= 0.0:
			return lo
		var mid := origin + travel * ((lo + hi) * 0.5)
		var approach := travel
		for axis in 3:
			if absf(mid[axis]) < half[axis]:
				approach[axis] = 0.0
		var b := -away.dot(approach)
		var disc := b * b - approach.length_squared() * c
		if b > 0.0 and disc >= 0.0:
			var t := lo + c / (b + sqrt(disc))
			if t <= hi:
				return t
	return INF


func set_swing_heft_bonus(bonus: int) -> void:
	_swing_heft_bonus = clampi(bonus, 0, 1)


func on_segment_cut(from: Vector3, to: Vector3, max_tier: int = 2, width: float = 1.6, source: String = "hot_wire") -> Array[String]:
	var broken: Array[String] = []
	if _pieces.is_empty():
		return broken
	var cap_tier := clampi(max_tier, TIER_MIN, 2)
	var cruise := _live_cruise()
	var seg_dir := to - from
	seg_dir.y = 0.0
	var dir := seg_dir.normalized() if seg_dir.length_squared() > 0.0001 else Vector3.FORWARD
	for p in _near(from, to, width):
		if not p.intact or p.tier > cap_tier:
			continue
		var seen := _sweep(p, from, to)
		if float(seen["dist"]) > width:
			continue
		if p.max_hp > 0.0:
			var res := hit_piece(p.id, "smash", CAMP_BASE_HIT, seen["at"], dir, cruise, false, source)
			if bool(res["broken"]):
				broken.append(p.id)
			continue
		_shatter(p, seen["at"], dir, cruise, false, source, 1)
		broken.append(p.id)
	return broken


func on_taut_swing(ball_pos: Vector3, velocity: Vector3, heft_class: int, tier_bonus: int = 1, reach_override: float = -1.0, dt: float = 1.0 / 60.0) -> Array[String]:
	var broken: Array[String] = []
	if _pieces.is_empty():
		return broken
	var flat_v := Vector3(velocity.x, 0.0, velocity.z)
	var flat := flat_v.length()
	if flat < WALL_SPEED:
		return broken
	var heading := flat_v / flat
	var effective := mini(TIER_MAX, heft_class + clampi(tier_bonus, 0, 1))
	var reach := reach_override if reach_override > 0.0 else (WALL_REACH + flat / 30.0)
	var to := ball_pos + flat_v * dt
	for p in _near(ball_pos, to, reach + BALL_RADIUS):
		if not p.intact or p.max_hp > 0.0 or effective < p.tier:
			continue
		var seen := _sweep(p, ball_pos, to)
		if float(seen["dist"]) > reach:
			continue
		_shatter(p, seen["at"], heading, flat, false, "wrecking_flail", effective)
		broken.append(p.id)
	return broken


func on_blast(at: Vector3, radius: float, source: String, tier_bonus: int = 1, heft_class: int = -1) -> void:
	var outer := _by_gun
	_by_gun = source in GUN_BLASTS
	_blast(at, radius, source, tier_bonus, heft_class)
	_by_gun = outer


func _blast(at: Vector3, radius: float, source: String, tier_bonus: int, heft_class: int) -> void:
	var heft := heft_class if heft_class >= 0 else _last_heft
	var effective := TIER_MAX if source == Consumables.CAP_CHARGE else heft + clampi(tier_bonus, 0, 1)
	var cruise := _live_cruise()
	for p in _near(at, at, radius):
		if not p.intact:
			continue
		var near := _closest(p, at)
		if at.distance_to(near) > radius:
			continue
		var away := Vector3(p.centre.x - at.x, 0.0, p.centre.z - at.z)
		var push := away.normalized() if away.length() > 0.01 else Vector3.FORWARD
		if p.max_hp > 0.0:
			var move := "slam" if source == "slam" else ("damage" if source in ["slag_mortar", "cap_charge", "det_cord"] else "smash")
			hit_piece(p.id, move, CAMP_BASE_HIT, near, push, cruise, true, source)
			continue
		if effective < p.tier:
			continue
		_shatter(p, near, push, cruise, true, source, heft)


func on_hurled_enemy(from: Vector3, to: Vector3, heft_class: int, radius: float = 1.8, source: String = "tarn_hurl") -> Array[String]:
	var broken: Array[String] = []
	if _pieces.is_empty():
		return broken
	var heft := heft_class if heft_class >= 0 else _last_heft
	var effective := mini(TIER_MAX, heft + 1)
	var cruise := _live_cruise()
	var seg_dir := to - from
	seg_dir.y = 0.0
	var dir := seg_dir.normalized() if seg_dir.length_squared() > 0.0001 else Vector3.FORWARD
	for p in _near(from, to, radius):
		if not p.intact or effective < p.tier:
			continue
		var seen := _sweep(p, from, to)
		if float(seen["dist"]) > radius:
			continue
		if p.max_hp > 0.0:
			var res := hit_piece(p.id, "smash", CAMP_BASE_HIT, seen["at"], dir, cruise, false, source)
			if bool(res["broken"]):
				broken.append(p.id)
			continue
		_shatter(p, seen["at"], dir, cruise, false, source, effective)
		broken.append(p.id)
	return broken


func on_rail_breach(from: Vector3, to: Vector3, half_width: float, max_tier: int = 3, source: String = "cannon_air_rail") -> Array[String]:
	var outer := _by_gun
	_by_gun = true
	var broken := _breach(from, to, half_width, max_tier, source)
	_by_gun = outer
	return broken


func _breach(from: Vector3, to: Vector3, half_width: float, max_tier: int, source: String) -> Array[String]:
	var broken: Array[String] = []
	if _pieces.is_empty():
		return broken
	var cap_tier := clampi(max_tier, TIER_MIN, 3)
	var cruise := _live_cruise()
	var seg_dir := to - from
	seg_dir.y = 0.0
	var dir := seg_dir.normalized() if seg_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var reach := maxf(half_width, 0.5)
	for p in _near(from, to, reach):
		if not p.intact or p.tier > cap_tier:
			continue
		var seen := _sweep(p, from, to)
		if float(seen["dist"]) > reach:
			continue
		if p.max_hp > 0.0:
			var res := hit_piece(p.id, "smash", CAMP_BASE_HIT, seen["at"], dir, cruise, false, source)
			if bool(res["broken"]):
				broken.append(p.id)
			continue
		_shatter(p, seen["at"], dir, cruise, false, source, _last_heft)
		broken.append(p.id)
	return broken


func on_piton_breach(at: Vector3, radius: float, max_tier: int = 3, source: String = "cannon_piton_breach") -> Array[String]:
	var broken: Array[String] = []
	if _pieces.is_empty():
		return broken
	var cap_tier := clampi(max_tier, TIER_MIN, 3)
	var cruise := _live_cruise()
	for p in _near(at, at, radius):
		if not p.intact or p.tier > cap_tier:
			continue
		var near := _closest(p, at)
		if at.distance_to(near) > radius:
			continue
		var away := Vector3(p.centre.x - at.x, 0.0, p.centre.z - at.z)
		var push := away.normalized() if away.length() > 0.01 else Vector3.FORWARD
		if p.max_hp > 0.0:
			var res := hit_piece(p.id, "smash", CAMP_BASE_HIT, near, push, cruise, true, source)
			if bool(res["broken"]):
				broken.append(p.id)
			continue
		_shatter(p, near, push, cruise, true, source, _last_heft)
		broken.append(p.id)
	return broken


func _live_cruise() -> float:
	if not _cruise_override and is_instance_valid(_tuning):
		return float(_tuning.f("cruise"))
	return _cruise


# A row's `drop_mps` makes its piece a floor: a ball rolls over it, and one that comes down on it at
# that speed or faster goes through. A slam reaches it as any blast does.
func _land_on(ball_pos: Vector3, velocity: Vector3, heft: int) -> void:
	var down := -velocity.y
	var fall := maxf(0.0, down) * DROP_LEAD_S + DROP_GAP_M
	for p in _near(ball_pos, ball_pos, BALL_RADIUS + fall):
		if not p.intact or p.drop_mps <= 0.0 or down < p.drop_mps:
			continue
		var local := p.basis.inverse() * (ball_pos - p.centre)
		var gap := local.y - p.half.y - BALL_RADIUS
		if gap >= -BALL_RADIUS and gap <= fall and absf(local.x) <= p.half.x and absf(local.z) <= p.half.z:
			_shatter(p, _closest(p, ball_pos), Vector3.DOWN, velocity.length(), false, "", heft)
			_floor_gave = true


## True once after a floor gave way under the ball.
func take_floor_gave() -> bool:
	var gave := _floor_gave
	_floor_gave = false
	return gave


func _bar(tier: int) -> float:
	return WALL_SPEED if tier <= 1 else _live_cruise() * RAM_MIN_PER_CRUISE


func _is_high_energy(speed: float, heft: int) -> bool:
	return heft >= CHAIN_MIN_HEFT or speed >= _live_cruise() * CHAIN_MIN_SPEED_PER_CRUISE


func _shatter(p: Piece, at: Vector3, dir: Vector3, speed: float, radial: bool, source: String = "", heft: int = -1, chain_depth: int = 0) -> void:
	if not p.intact:
		return
	# Without hit points there is no half damage: a piece that names its move opens to that move alone.
	if p.max_hp <= 0.0 and p.break_by != "" and source != p.break_by:
		return
	p.intact = false
	if p.max_hp > 0.0:
		_moving.erase(p)
	_breaks.append(p.id)
	if not _break_gaps.has(p.id) and _last_ball_pos != Vector3.INF:
		_break_gaps[p.id] = maxf(0.0, _last_ball_pos.distance_to(_closest(p, _last_ball_pos)) - BALL_RADIUS)
	_disarm(p)
	var is_camp := p.max_hp > 0.0
	var is_heavy := is_camp or p.tier >= 3 or p.dust_kind != ""
	if is_camp:
		p.lamp_lit = false
		p.spin_stopping = true
		p.strokes.clear()
		_set_lamp_state(p.visual, false)
	if not _no_visuals and not p.fly_parts.is_empty():
		_ensure_camp_fx_pools()
		_launch_camp_parts(p, at, dir, speed)
	_show_remains(p)
	_unfile(p)
	var resolved_heft := heft if heft >= 0 else _last_heft
	var high_energy := chain_depth == 0 and _is_high_energy(speed, resolved_heft)
	if not _no_visuals:
		if is_heavy:
			_ensure_camp_fx_pools()
			if p.spark_scale >= 1.0:
				_spawn_camp_dust(p.centre.y - p.half.y, p.half, _dust_kind_of(p), at, dir, speed)
			var flash := p.centre if p.spark_scale < 1.0 else at + Vector3.UP * 0.9
			spawn_sparks(flash, 12, dir, speed, false, p.spark_scale, _stuff(p), _stuff_colour(p))
		var n := SHARDS_LIGHT if p.tier <= 2 else SHARDS_HEAVY
		if p.tint != "":
			var place := Transform3D(p.basis, p.centre)
			Kit.braced_burst(self, place, p.half * 2.0, place.affine_inverse() * at, dir * speed)
			n = 0
		for i in n:
			_throw(_shards, p, at, dir, speed, _shard_family(p))
		_throw(_puffs, p, at, Vector3.UP, 0.0, "puff")
		if _sfx.is_valid():
			var hit_power := clampf((speed / maxf(_live_cruise(), 1.0)) * 0.7 + float(p.tier + maxi(resolved_heft, 1)) * 0.12, 0.25, 1.5)
			var mat_sfx := Kit.sfx_id_for(p.tier, p.family)
			if _sfx.get_argument_count() >= 3:
				_sfx.call(mat_sfx, at, hit_power)
			else:
				_sfx.call(mat_sfx, at)
		if _weight.is_valid():
			if _weight.get_argument_count() >= 3:
				_weight.call(p.tier, at, _by_gun)
			else:
				_weight.call(p.tier, at)
	_shrapnel(p, at, dir, speed, radial, high_energy, source)
	_pay(p)
	if p.on_break.is_valid():
		p.on_break.call(p.id, p.centre)
	if p.family == "charge_jar" and not radial and chain_depth == 0 and source in ["", "smash", "ram"]:
		jar_smashed.emit(p.centre)
	if p.blast_m > 0.0:
		_blow_up(p)
	if p.fuse_s > 0.0:
		_fuses.append({"at": _clock + p.fuse_s, "from": p, "speed": speed})
	else:
		_set_off(p, speed)
	piece_shattered.emit(p.bounds)
	if is_instance_valid(_events) and _events.has_signal("world_fact"):
		_events.emit_signal("world_fact", "piece_shattered", at)
	if high_energy and chain_depth < CHAIN_MAX_DEPTH:
		_propagate_chain(p, at, dir, speed, radial, resolved_heft, chain_depth + 1)


# A fuel drum hurts the machines beside it, never the ball: a shot at the right moment takes a crowd that rolls past a line of them.
func _blow_up(p: Piece) -> void:
	var at := p.centre
	if is_instance_valid(_events) and _events.has_signal("world_fact"):
		var fact: Signal = _events.get(&"world_fact")
		fact.emit("fuel_drum_blew", at)
	if not is_inside_tree():
		return
	var _struck := HazardHits.strike(get_tree(), func(feet: Vector3) -> bool: return feet.distance_to(at) < p.blast_m, "fuel_drum", DRUM_DAMAGE,
		DRUM_TOSS, {}, func(feet: Vector3) -> Vector3: return Vector3(feet.x - at.x, 2.0, feet.z - at.z))


func _set_off(p: Piece, speed: float) -> void:
	for id: String in p.sets_off:
		var _hit := hit_piece(id, "blast", INF, p.centre, (_pieces[id] as Piece).centre - p.centre if _pieces.has(id) else Vector3.UP, speed, false, "blast")


# A row with `fuse_s` sets off its neighbours that much later, so a line of them goes off one after another.
func _burn_fuses() -> void:
	for fuse: Dictionary in _fuses.duplicate():
		if _clock >= float(fuse["at"]):
			_fuses.erase(fuse)
			_set_off(fuse["from"], fuse["speed"])


func _disarm(p: Piece) -> void:
	if p.body != null and is_instance_valid(p.body):
		p.body.collision_layer = 0
		p.body.collision_mask = 0
	if p.shape != null and is_instance_valid(p.shape):
		p.shape.set_deferred("disabled", true)
	if p.mesh != null and is_instance_valid(p.mesh):
		p.mesh.visible = false


func _show_remains(p: Piece) -> void:
	if p.visual != null and is_instance_valid(p.visual):
		p.visual.visible = false
	if p.remains != null and is_instance_valid(p.remains):
		p.remains.visible = true


func _refuse(p: Piece, at: Vector3, dir: Vector3) -> void:
	if _clock - p.refused_at < REFUSED_GAP_S:
		return
	p.refused_at = _clock
	if not _no_visuals:
		var n := CHIPS_MIN + int(_fx.randi() % (CHIPS_MAX - CHIPS_MIN + 1))
		for i in n:
			_throw(_shards, p, at, dir, 0.0, _shard_family(p), true)
	if _cue.is_valid():
		_cue.call(at)


# [how far off, the machine]: the nearer is struck first. Of two equally far, the first in the tree.
static func struck_before(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and (b[1] as Node).is_greater_than(a[1]))


func _shrapnel(p: Piece, at: Vector3, dir: Vector3, speed: float, radial: bool, high_energy: bool = false, source: String = "") -> void:
	var reach := HEAVY_SHRAPNEL_M if high_energy else SHRAPNEL_M
	var found: Array = []
	for enemy in _enemy_list():
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var out: Vector3 = enemy.global_position - at
		var away := Vector3(out.x, 0.0, out.z)
		if out.length() > reach:
			continue
		if not radial and away.length() > 0.01 and dir.dot(away.normalized()) < SHRAPNEL_COS:
			continue
		found.append([out.length(), enemy, away])
	found.sort_custom(struck_before)
	var energy_mult := HEAVY_SHRAPNEL_MULT if high_energy else 1.0
	var force := BASE_FORCE * float(TIER_SCALE[p.tier - 1]) * clampf(speed / maxf(_live_cruise(), 0.01), 0.6, 1.4) * energy_mult
	for i in mini(found.size(), SHRAPNEL_MAX):
		var enemy: Object = found[i][1]
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var was_baited: bool = enemy.has_method("is_player_baited") and bool(enemy.is_player_baited())
		var bait_cause: String = String(enemy.player_bait_cause()) if was_baited and enemy.has_method("player_bait_cause") else ""
		var enemy_pos: Vector3 = enemy.global_position
		var enemy_kind: String = String(enemy.get("kind")) if enemy.get("kind") != null else ""
		var enemy_scrap: int = int(enemy.get("scrap_value")) if enemy.get("scrap_value") != null else 0
		var away: Vector3 = found[i][2]
		var flat_push := away.normalized() if away.length() > 0.01 else dir
		if high_energy and not radial and dir.length_squared() > 0.0001:
			flat_push = flat_push.lerp(dir.normalized(), 0.35).normalized()
		var push := flat_push + Vector3.UP * (0.35 if high_energy else 0.3)
		if enemy.has_method("knock"):
			enemy.knock(push, force)
		if _combat != null and _combat.has_method("strike"):
			_combat.strike(enemy, "debris", force, "", BY_ITSELF if source == BY_ITSELF else "debris:" + p.id)
		var died_now: bool = not is_instance_valid(enemy) or (enemy.has_method("is_dead") and bool(enemy.is_dead()))
		if died_now:
			if was_baited:
				HazardHits.record_baited_kill(enemy_kind, enemy_pos, "debris:" + p.id, bait_cause, enemy_scrap)
		elif source != "brute_charge" and is_instance_valid(enemy) and enemy.has_method("note_player_bait"):
			enemy.note_player_bait("debris")
		_shrapnel_hits += 1


func _propagate_chain(origin: Piece, at: Vector3, dir: Vector3, speed: float, radial: bool, heft: int, next_depth: int) -> void:
	var max_tier := mini(CHAIN_MAX_TIER, heft + 1)
	var candidates: Array = []
	for adj in _near(at, at, CHAIN_SHATTER_M):
		if adj == origin or adj.max_hp > 0.0 or not adj.intact or adj.tier > max_tier:
			continue
		var near := _closest(adj, at)
		var dist := at.distance_to(near)
		if dist > CHAIN_SHATTER_M:
			continue
		var away := Vector3(near.x - at.x, 0.0, near.z - at.z)
		if not radial and away.length() > 0.01 and dir.dot(away.normalized()) < SHRAPNEL_COS:
			continue
		candidates.append([dist, adj.order, adj, near, away])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for i in mini(candidates.size(), CHAIN_MAX_PIECES):
		var adj: Piece = candidates[i][2]
		if not adj.intact:
			continue
		var near: Vector3 = candidates[i][3]
		var away: Vector3 = candidates[i][4]
		var push_dir := away.normalized() if away.length() > 0.01 else dir
		_chain_breaks += 1
		_shatter(adj, near, push_dir, speed * 0.75, false, "shrapnel_chain", heft, next_depth)


func _is_scrapless() -> bool:
	if is_instance_valid(_build) and _build.has_method("scrapless") and bool(_build.call("scrapless")):
		return true
	if is_instance_valid(_ctx):
		var b: Variant = _ctx.get("build")
		if b is Object and is_instance_valid(b) and (b as Object).has_method("scrapless") and bool((b as Object).call("scrapless")):
			return true
	return false


func _damage_feedback(p: Piece, at: Vector3, dir: Vector3, speed: float) -> void:
	if is_instance_valid(p.visual):
		_animate(p)
		p.wobble_t = 0.24
		p.wobble_dir = dir
	if not _no_visuals:
		var n := CHIPS_MIN + int(_fx.randi() % (CHIPS_MAX - CHIPS_MIN + 1))
		for i in n:
			_throw(_shards, p, at, -dir, maxf(speed * 0.45, 4.0), FAMILY_BY_TIER.get(p.tier, "scrap"), true)
		_throw(_puffs, p, at, Vector3.UP, 0.0, "puff")
		if _sfx.is_valid():
			_sfx.call(Kit.sfx_id(maxi(1, p.tier - 1)), at)
	if p.on_hit_fx.is_valid() and p.max_hp > 0.0:
		p.on_hit_fx.call(p.id, p.hp / p.max_hp, at)


func _pay(p: Piece) -> void:
	if _is_scrapless() or _paid_before.has(p.id):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = Interact.luck_seed(_seed, _run_id, _stage, "destructible:" + p.id)
	var spot := Vector3(p.centre.x, p.centre.y - p.half.y, p.centre.z)
	if p.scrap_reward >= 0:
		var reward := p.scrap_reward
		if reward > 0:
			_scrap_paid += reward
			if _scrap != null:
				_scrap.drop(spot, reward, rng)
		return
	var row: Array = LOOT[p.tier]
	var scrap_n := int(row[0])
	if p.tier == 1:
		scrap_n = 1 if rng.randf() < TIER1_CHANCE else 0
	var cogs_n := int(row[1])
	scrap_n = clampi(mini(scrap_n, scrap_cap - _scrap_paid), 0, scrap_n)
	cogs_n = clampi(mini(cogs_n, cog_cap - _cogs_paid), 0, cogs_n)
	if scrap_n > 0:
		_scrap_paid += scrap_n
		if _scrap != null:
			_scrap.drop(spot, scrap_n, rng)
	if cogs_n > 0:
		_cogs_paid += cogs_n
		if _scrap != null:
			_scrap.drop_cogs(spot, cogs_n)
	if p.tier >= 3 and _consumables_paid < consumable_cap:
		var cons_id := Consumables.roll_for_destructible(_seed, _run_id, _stage, p.id, p.tier)
		if cons_id != "":
			_consumables_paid += 1
			if _combat != null and _combat.has_method("drop_consumable"):
				_combat.drop_consumable(cons_id, spot)


func _closest(p: Piece, point: Vector3) -> Vector3:
	var local := p.basis.inverse() * (point - p.centre)
	return p.centre + p.basis * local.clamp(-p.half, p.half)


func _sweep(p: Piece, from: Vector3, to: Vector3) -> Dictionary:
	var steps := maxi(1, ceili(from.distance_to(to) / 0.5))
	var best := {"dist": INF, "at": p.centre, "dir": Vector3.ZERO}
	for i in steps + 1:
		var s := from.lerp(to, float(i) / float(steps))
		var near := _closest(p, s)
		var d := s.distance_to(near)
		if d < float(best["dist"]):
			var flat := Vector3(near.x - s.x, 0.0, near.z - s.z)
			best = {"dist": d, "at": near, "dir": flat.normalized() if flat.length() > 0.01 else Vector3.ZERO}
	if (best["dir"] as Vector3) == Vector3.ZERO:
		best["dir"] = Vector3(p.centre.x - to.x, 0.0, p.centre.z - to.z).normalized()
	return best


func _cells_of(box: AABB) -> Array[Vector3i]:
	var lo := box.position
	var hi := box.end
	var out: Array[Vector3i] = []
	for x in range(floori(lo.x / CELL_M), floori(hi.x / CELL_M) + 1):
		for y in range(floori(lo.y / CELL_M), floori(hi.y / CELL_M) + 1):
			for z in range(floori(lo.z / CELL_M), floori(hi.z / CELL_M) + 1):
				out.append(Vector3i(x, y, z))
	return out


# A reach can grow without end, and the cells of its box with the cube of it. The yard's own cells cannot.
func _filled_cells(box: AABB) -> Array:
	var wide := box.size / CELL_M
	if wide.x * wide.y * wide.z < float(_grid.size()):
		return _cells_of(box)
	var lo := Vector3i((box.position / CELL_M).floor())
	var hi := Vector3i((box.end / CELL_M).floor())
	return _grid.keys().filter(func(cell: Vector3i) -> bool: return cell.clamp(lo, hi) == cell)


func _near(a: Vector3, b: Vector3, reach: float) -> Array[Piece]:
	var box := AABB(a, Vector3.ZERO).expand(b).grow(reach)
	var seen := {}
	var out: Array[Piece] = []
	var cells := _filled_cells(box)
	cells_searched = maxi(cells_searched, cells.size())
	for cell in cells:
		for p in _grid.get(cell, []):
			if not seen.has(p.id):
				seen[p.id] = true
				out.append(p)
	out.sort_custom(func(x: Piece, y: Piece) -> bool: return x.order < y.order)
	return out


func _unfile(p: Piece) -> void:
	for cell in _cells_of(p.bounds):
		if _grid.has(cell):
			(_grid[cell] as Array).erase(p)


func _file(p: Piece) -> void:
	for cell in _cells_of(p.bounds):
		if not _grid.has(cell):
			_grid[cell] = []
		(_grid[cell] as Array).append(p)


# A row's own model, standing so that its box fills the piece's box. The wreck keeps the whole model's foot.
static func _model_view(model: String, foot: Vector3) -> Node3D:
	var root := Node3D.new()
	var view: Node3D = load(MODEL_PATH % model).instantiate()
	PieceSurfaces.dress(view)
	root.add_child(view)
	view.position = foot
	return root


# The same model in the pieces it breaks into, hidden in place until the hit throws them.
static func _hang_parts(visual: Node3D, model: String, foot: Vector3, stays: Array) -> Array:
	var loose := _model_view(model, foot)
	loose.visible = false
	visual.add_child(loose)
	return loose.find_children("*", "MeshInstance3D", true, false).map(func(part: Node) -> Dictionary: return {"node": String(part.name)}).filter(
		func(part: Dictionary) -> bool: return part.node not in stays)


# What of the broken model is left standing.
static func _model_stump(model: String, foot: Vector3, stays: Array) -> Node3D:
	var stump := _model_view(model, foot)
	for part: Node in stump.find_children("*", "MeshInstance3D", true, false):
		if String(part.name) not in stays:
			part.free()
	return stump


static func _model_foot(model: String) -> Vector3:
	var view: Node3D = load(MODEL_PATH % model).instantiate()
	var box := AABB()
	for node: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		var part := node.transform * node.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	view.free()
	return -box.get_center()


func _register(row: Dictionary) -> Piece:
	var p := Piece.new()
	p.id = String(row["id"])
	p.tier = int(row["tier"])
	p.centre = _vec(row["at"])
	p.half = _vec(row["size"]) * 0.5
	p.basis = Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0)))) * Basis(Vector3.RIGHT, deg_to_rad(float(row.get("pitch_deg", 0.0))))
	p.tint = String(row.get("tint", ""))
	p.torn = bool(row.get("torn", false))
	# What stands half open holds no ball, however slow or light. Until then it is cover like any other piece.
	p.loose = p.torn
	p.family = String(row.get("family", "steel" if p.tint != "" else FAMILY_BY_TIER.get(p.tier, "scrap")))
	p.max_hp = maxf(0.0, float(row.get("hp", 0.0)))
	p.hp = p.max_hp
	p.break_by = String(row.get("break_by", ""))
	p.only_by = String(row.get("only_by", ""))
	p.drawn = bool(row.get("drawn", true))
	p.solid = bool(row.get("solid", true))
	p.passable = bool(row.get("passable", false))
	p.scrap_reward = int(row.get("scrap_reward", -1))
	var cb_break: Variant = row.get("on_break", Callable())
	p.on_break = cb_break if cb_break is Callable else Callable()
	var cb_fx: Variant = row.get("on_hit_fx", Callable())
	p.on_hit_fx = cb_fx if cb_fx is Callable else Callable()
	var vis: Variant = row.get("visual", null)
	p.visual = vis as Node3D if vis is Node3D else null
	var rem: Variant = row.get("remains", null)
	p.remains = rem as Node3D if rem is Node3D else null
	if row.has("model") and not _no_visuals:
		var foot := _model_foot(row["model"])
		p.visual = _model_view(row["model"], foot)
		add_child(p.visual)
		if row.has("wreck"):
			p.remains = _model_view(row["wreck"], foot)
		elif row.has("stays"):
			p.remains = _model_stump(row["parts"], foot, row["stays"])
		if p.remains != null:
			LoosePaint.wear_left(p.remains)
			add_child(p.remains)
		_attach_custom_nodes(p)
	var fly: Variant = row.get("fly_parts", [])
	p.fly_parts = (fly as Array).duplicate(true) if fly is Array else []
	if row.has("parts") and p.visual != null:
		p.fly_parts = _hang_parts(p.visual, row["parts"], _model_foot(row["model"]), row.get("stays", []))
	p.blast_m = float(row.get("blast_m", 0.0))
	if p.blast_m > 0.0:
		for part: Dictionary in p.fly_parts:
			part.merge(BLOWN.get(part["node"], {}), true)
	for spec: Variant in p.fly_parts:
		var part: Node = p.visual.find_child(String(spec.get("node", "")), true, false) if spec is Dictionary and is_instance_valid(p.visual) else null
		if part is Node3D:
			LoosePaint.prepare(part, self)
	p.sets_off = row.get("sets_off", [])
	p.fuse_s = float(row.get("fuse_s", 0.0))
	p.door_axis = String(row.get("door_axis", "y"))
	p.spin_axis = (row.get("spin_axis", Vector3.UP) as Vector3).normalized()
	p.dust_kind = String(row.get("dust_kind", ""))
	p.spark_scale = float(row.get("spark_scale", 1.0))
	if p.visual != null and is_instance_valid(p.visual):
		p.door_node = p.visual.find_child("Door", true, false) as Node3D
		p.spin_node = p.visual.find_child("Spin", true, false) as Node3D
		if p.spin_node != null:
			p.spin_home = p.spin_node.basis
			p.spin_rate = CAMP_SPIN_RAD_S
			_animate(p)
		if _tick() != null and _tick().kept():
			p.strokes = WorkStrokes.bind(p.visual, row.get("strokes", []))
			if not p.strokes.is_empty():
				p.spin_rate = 0.0
				WorkStrokes.pose(p.strokes, _tick().work())
				_animate(p)
	p.order = _order.size()
	p.drop_mps = float(row.get("drop_mps", 0.0))
	p.shot_breaks = bool(row.get("shot_breaks", false)) and p.tier == TIER_MIN and p.max_hp <= 0.0 and p.only_by == "" and p.break_by == "" \
			and p.drop_mps <= 0.0
	var box := AABB()
	var first := true
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner: Vector3 = p.centre + p.basis * Vector3(p.half.x * sx, p.half.y * sy, p.half.z * sz)
				box = AABB(corner, Vector3.ZERO) if first else box.expand(corner)
				first = false
	p.bounds = box
	_pieces[p.id] = p
	_order.append(p.id)
	_file(p)
	if p.solid and not p.passable:
		_build_collider(p)
	return p


func _build_collider(p: Piece) -> void:
	var body := StaticBody3D.new()
	body.name = "Destructible_" + p.id
	body.collision_layer = 1 << (WORLD_LAYER - 1)
	body.collision_mask = 0
	body.set_meta("destructible_id", p.id)
	# Its picture hangs beside it. Whoever has to take the piece out of the view finds it here.
	if p.visual != null:
		body.set_meta("picture", p.visual)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = p.half * 2.0
	shape.shape = box
	body.add_child(shape)
	body.transform = Transform3D(p.basis, p.centre)
	add_child(body)
	# One with hit points shows each blow itself. A loose one never stands.
	if p.max_hp <= 0.0 and not p.loose and p.drop_mps <= 0.0:
		var drawn: Array[Node3D] = []
		if p.visual != null:
			drawn.append(p.visual)
		Heavy.mark(body, _stuff(p), p.half.y * 2.0, drawn, p.break_by == "")
	p.body = body
	p.shape = shape


func _queue_visuals() -> void:
	_queue.append(_make_material)
	for id in _order:
		_queue.append(_make_mesh.bind(_pieces[id] as Piece))
	for family in FAMILY_BY_TIER.values():
		if not _shard_meshes.has(family):
			_shard_meshes[family] = null
			_queue.append(_make_shard_mesh.bind(String(family)))
	_queue.append(_make_puff_mesh)
	for i in SHARD_POOL:
		_queue.append(_make_pooled.bind(_shards, false))
	for i in PUFF_POOL:
		_queue.append(_make_pooled.bind(_puffs, true))


func _process(delta: float) -> void:
	if Engine.get_process_frames() <= _entry_skip_until:
		_run_fx(delta)
		return
	_entry_skip_until = -1
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	var horde_on := root != null and bool(root.get_meta("crowd_paced", false))
	_slice(800 if horde_on else BUILD_SLICE_USEC)
	_run_fx(delta)


func _slice(budget_usec: int) -> void:
	var start := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - start < budget_usec:
		(_queue.pop_front() as Callable).call()


func _make_material() -> void:
	_material = Kit.material()
	_flying_material = null
	Palette.surface_grain(_material)
	var plate := Palette.look_texture("rusted-salvaged-plate-worn", true)
	_material.albedo_texture = plate if plate != null else Palette.painted_texture()
	_material.uv1_triplanar = true
	_material.uv1_scale = Vector3.ONE / (2.8 if plate != null else 1.8)


func _world_iron_material() -> StandardMaterial3D:
	if _iron_mat == null:
		var m := _material.duplicate() as StandardMaterial3D
		m.vertex_color_use_as_albedo = false
		m.albedo_texture = Palette.painted_texture()
		m.albedo_color = plain_iron_tint
		m.roughness = 0.88
		m.metallic = 0.16
		_iron_mat = m
	return _iron_mat


func _attach_custom_nodes(p: Piece) -> void:
	if p.visual != null and is_instance_valid(p.visual):
		p.visual.transform = Transform3D(p.basis, p.centre)
		p.base_visual_pos = p.centre
		p.visual.visible = p.intact
		if p.visual.get_parent() != self:
			add_child(p.visual)
	if p.remains != null and is_instance_valid(p.remains):
		p.remains.transform = Transform3D(p.basis, p.centre)
		p.remains.visible = not p.intact
		if p.remains.get_parent() != self:
			add_child(p.remains)


func _make_mesh(p: Piece) -> void:
	if p.visual != null or p.remains != null:
		_attach_custom_nodes(p)
		return
	if p.drawn and p.intact and is_instance_valid(p.body):
		var node := MeshInstance3D.new()
		node.name = "Intact_" + p.id
		var size := p.half * 2.0
		var key := "%d:%.3f:%.3f:%.3f:%s:%s" % [p.tier, size.x, size.y, size.z, p.tint, p.torn]
		if not _piece_meshes.has(key):
			_piece_meshes[key] = Kit.piece_mesh(p.tier, size) if p.tint == "" else Kit.braced_mesh(size, p.torn)
		node.mesh = _piece_meshes[key]
		node.material_override = _world_iron_material() if (plain_iron_tint != null and p.tier == 2 and p.tint == "") else (_material if p.tint == "" else null)
		node.transform = Transform3D(p.basis, p.centre)
		if maxf(size.x, maxf(size.y, size.z)) < BIG_EXTENT_M:
			node.visibility_range_end = VIEW_END_M
			node.visibility_range_end_margin = VIEW_MARGIN_M
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(node)
		p.mesh = node
		p.body.set_meta("picture", node)
		Heavy.draw(p.body, node)
		if p.tint != "":
			var frame := MeshInstance3D.new()
			frame.name = "Frame_" + p.id
			frame.mesh = Kit.braced_frame(size)
			frame.transform = node.transform
			add_child(frame)


func _make_shard_mesh(family: String) -> void:
	_shard_meshes[family] = Kit.shard_mesh(family)


func _make_puff_mesh() -> void:
	_puff_mesh = Kit.puff_mesh()


func _make_pooled(list: Array, puff: bool) -> void:
	var s := Shard.new()
	s.puff = puff
	s.node = MeshInstance3D.new()
	s.node.name = ("Puff%d" if puff else "Shard%d") % list.size()
	s.node.mesh = _puff_mesh if puff else _shard_meshes.get("scrap")
	s.node.material_override = flying_material()
	s.node.visible = false
	s.node.scale = Vector3.ONE * SPECK
	s.node.top_level = true
	add_child(s.node)
	list.append(s)


func _live_of(list: Array) -> int:
	var n := 0
	for entry in list:
		if (entry as Shard).live:
			n += 1
	return n


func _throw(list: Array, p: Piece, at: Vector3, dir: Vector3, speed: float, family: String, chip: bool = false) -> void:
	if list.is_empty():
		return
	var pick: Shard = null
	for entry in list:
		var s := entry as Shard
		if not s.live:
			pick = s
			break
	if pick == null:
		for entry in list:
			var s := entry as Shard
			if pick == null or s.serial < pick.serial:
				pick = s
		_finish(pick)
	else:
		_active_shards.append(pick)
	_live_serial += 1
	pick.serial = _live_serial
	pick.live = true
	pick.t = 0.0
	pick.ground = p.centre.y - p.half.y
	pick.pos = at + Vector3(_fx.randf_range(-0.3, 0.3), _fx.randf_range(0.0, 0.4), _fx.randf_range(-0.3, 0.3))
	var scatter := Vector3(_fx.randf_range(-1.0, 1.0), 0.0, _fx.randf_range(-1.0, 1.0)) * 0.5
	if pick.puff:
		pick.vel = Vector3.ZERO
		pick.life = PUFF_LIFE
		pick.base = 1.0
		pick.pos = Vector3(p.centre.x, pick.ground + 0.3, p.centre.z)
	else:
		var carry := (dir + scatter).normalized() * (maxf(speed, 3.0) * SHARD_CARRY * (0.4 if chip else 1.0))
		pick.vel = carry + Vector3.UP * (SHARD_LIFT * (0.5 if chip else 1.0) + _fx.randf() * 1.5)
		pick.life = clampf(_fx.randf_range(SHARD_LIFE.x, SHARD_LIFE.y), 0.01, PropKicks.FLY_MAX_S)
		pick.base = 1.0
		pick.node.mesh = _shard_meshes.get(family, _shard_meshes.get("scrap"))
	pick.spin = Vector3(_fx.randf_range(-9.0, 9.0), _fx.randf_range(-9.0, 9.0), _fx.randf_range(-9.0, 9.0))
	pick.node.position = pick.pos
	pick.node.scale = Vector3.ONE * pick.base
	pick.node.visible = true


func _finish(s: Shard) -> void:
	s.live = false
	s.node.scale = Vector3.ONE * SPECK
	s.node.visible = false


func _ensure_camp_fx_pools() -> void:
	if _camp_fx_ready or _no_visuals or not is_inside_tree():
		return
	_camp_fx_ready = true
	if _material == null:
		_make_material()
	if _dust_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var half := 1.3
		st.set_normal(Vector3.BACK)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(Vector3(-half, -half, 0.0))
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(Vector3(half, -half, 0.0))
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(Vector3(half, half, 0.0))
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(Vector3(-half, -half, 0.0))
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(Vector3(half, half, 0.0))
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(Vector3(-half, half, 0.0))
		_dust_mesh = st.commit()
		_dust_mesh.set_meta("is_quad", true)
	if _dust_mat == null:
		_dust_mat = ShaderMaterial.new()
		_dust_mat.shader = BREAK_DUST_SHADER
		_clear_dust_mat = _dust_mat.duplicate()
		_clear_dust_mat.set_shader_parameter("clear_ball", true)
	var holder := get_node_or_null("CampDustPool") as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = "CampDustPool"
		add_child(holder)
	for i in CAMP_DUST_POOL:
		var s := Shard.new()
		s.puff = true
		s.node = MeshInstance3D.new()
		s.node.name = "CampDust%d" % i
		s.node.mesh = _dust_mesh
		s.node.material_override = _dust_mat
		s.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.node.set_instance_shader_parameter("seed", float(i) * 0.173)
		s.node.set_instance_shader_parameter("progress", 1.0)
		s.node.visible = false
		s.node.top_level = true
		holder.add_child(s.node)
		_dust_clouds.append(s)


func _dust_kind_of(p: Piece) -> String:
	if p.dust_kind != "":
		return p.dust_kind
	return "concrete" if Kit.family_of(p.tier) in ["masonry", "wood"] else "iron"


func _set_lamp_state(visual_root: Node3D, lit: bool, warning := false) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var lamp := visual_root.find_child("Lamp", true, false)
	if lamp == null:
		return
	var meshes: Array = [lamp] if lamp is MeshInstance3D else lamp.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi := node as MeshInstance3D
		var m: StandardMaterial3D = null
		if mi.material_override is StandardMaterial3D:
			m = mi.material_override as StandardMaterial3D
		elif mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var sm := mi.get_active_material(0)
			if sm is StandardMaterial3D:
				m = (sm as StandardMaterial3D).duplicate()
				mi.material_override = m
		if m == null:
			continue
		if lit:
			m.albedo_color = Color("f5bd5c")
			m.emission_enabled = true
			m.emission = Color("f5bd5c")
			FlashGuard.set_emission(m, 0.98, 2.4 if warning else 0.98)
		else:
			m.albedo_color = Color("2e2a24")
			m.emission_enabled = false
			m.emission_energy_multiplier = 0.0


# An overflow can evict a piece on the very tick it first draws. Release its
# per-surface overrides while its renderer instance still owns the mesh.
static func _retire_debris(cd: CampDebris) -> void:
	if cd == null or not is_instance_valid(cd.node):
		return
	cd.live = false
	_clear_mesh_overrides(cd.node)
	cd.node.queue_free()


func _launch_camp_parts(p: Piece, at: Vector3, dir: Vector3, speed: float) -> void:
	if p.visual == null or not is_instance_valid(p.visual):
		return
	var calm := MotionPrefs.reduced_motion
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	var fwd := flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var launch_speed := maxf(speed, 12.0) * (0.28 if calm else 0.85)
	var ground_y := p.centre.y - p.half.y
	# Collect matching detachable parts (GLB Part_1..Part_5 or fallback Body nodes) and sort nearest-to-impact first.
	var picked: Array = []
	for spec_v in p.fly_parts:
		if not (spec_v is Dictionary):
			continue
		var spec := spec_v as Dictionary
		var part := p.visual.find_child(String(spec.get("node", "")), true, false) as Node3D
		if part == null or not is_instance_valid(part):
			continue
		var dist_to_hit := part.global_position.distance_to(at)
		picked.append({"dist": dist_to_hit, "part": part, "spec": spec})
	picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
	var total := maxi(1, picked.size() - 1)
	for rank in picked.size():
		var entry := picked[rank] as Dictionary
		var part := entry["part"] as Node3D
		var spec := entry["spec"] as Dictionary
		var rank_frac := float(rank) / float(total) if picked.size() > 1 else 0.0
		# What a blast throws goes as far wherever the hit came from.
		var graded := p.blast_m <= 0.0
		var near_boost := lerpf(1.28, 0.62, rank_frac) if graded else 1.0
		while _camp_debris.size() >= CAMP_DEBRIS_CAP:
			_retire_debris(_camp_debris.pop_front())
		var xf := part.global_transform
		var parent := part.get_parent()
		if parent != null:
			parent.remove_child(part)
		add_child(part)
		part.top_level = true
		part.global_transform = xf
		part.visible = true
		LoosePaint.wear(part)
		var cd := CampDebris.new()
		cd.node = part
		cd.live = true
		cd.pos = xf.origin
		cd.base_scale = part.scale
		cd.ground = ground_y
		cd.half_h = float(spec.get("half_h", 0.48))
		cd.flat = bool(spec.get("flat", false))
		cd.rest = float(spec.get("rest", 0.0))
		cd.roll = bool(spec.get("roll", false))
		cd.life = float(spec.get("life", CAMP_DEBRIS_LIFE)) * (0.7 if calm else 1.0)
		var f_mult := float(spec.get("fwd", 0.85)) * near_boost
		var lift := float(spec.get("lift", 4.2)) * (lerpf(1.18, 0.72, rank_frac) if graded else 1.0) * (0.3 if calm else 1.0)
		var side := float(spec.get("side", 0.0)) * (0.3 if calm else 1.0)
		# Throw outward from impact point blended strongly along the ball's path.
		var from_hit := xf.origin - at
		from_hit.y = 0.0
		var spread_dir := from_hit.normalized() if from_hit.length_squared() > 0.04 else fwd
		var push_dir := (fwd * 0.78 + spread_dir * 0.22).normalized()
		cd.vel = push_dir * (launch_speed * f_mult) + right * side + Vector3.UP * lift
		var spin_raw: Variant = spec.get("spin", Vector3(2.5, 1.5, 1.5))
		cd.spin = (spin_raw as Vector3 if spin_raw is Vector3 else Vector3(2.5, 1.5, 1.5)) * (0.2 if calm else near_boost)
		_camp_debris.append(cd)


func _spawn_camp_dust(ground_y: float, half: Vector3, dust_kind: String, at: Vector3, dir: Vector3, speed: float, most := 10, clear_ball := false) -> void:
	if _dust_clouds.is_empty():
		return
	var calm := MotionPrefs.reduced_motion
	var count := mini(4 if calm else 10, most)
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	var fwd := flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var tint := DUST_TINTS.get(dust_kind, DUST_TINTS["iron"]) as Color
	var alpha_scale := 0.52 if calm else 0.78
	for pick: Shard in _dust_clouds:
		if pick.live:
			continue
		_active_dust.append(pick)
		count -= 1
		pick.live = true
		pick.t = 0.0
		pick.life = CAMP_DUST_LIFE * _fx.randf_range(0.75, 1.15)
		pick.base = _fx.randf_range(1.15, 2.05)
		pick.ground = ground_y
		var side_off := _fx.randf_range(-half.x * 0.7, half.x * 0.7)
		var back_off := _fx.randf_range(0.2, half.z * 0.85)
		pick.pos = Vector3(at.x, ground_y + _fx.randf_range(0.85, 2.4), at.z) + right * side_off + fwd * back_off
		# Start fast forward along the ball's path and roll slightly upward while thinning out.
		var push := maxf(speed, 10.0) * (0.12 if calm else _fx.randf_range(0.32, 0.65))
		pick.vel = fwd * push + right * _fx.randf_range(-2.6, 2.6) + Vector3.UP * _fx.randf_range(1.1, 2.5)
		pick.node.material_override = _clear_dust_mat if clear_ball else _dust_mat
		pick.node.position = pick.pos
		pick.node.scale = Vector3.ONE * pick.base
		pick.node.set_instance_shader_parameter("cloud_tint", tint)
		pick.node.set_instance_shader_parameter("progress", 0.0)
		pick.node.set_instance_shader_parameter("alpha_scale", alpha_scale)
		pick.node.visible = true
		if count == 0:
			break


func _animate(p: Piece) -> void:
	if not _moving.has(p):
		_moving.append(p)


func _run_fx(delta: float) -> void:
	var calm := MotionPrefs.reduced_motion
	var tick = _tick()
	var work: float = tick.drawn_work() if tick != null and not calm else -1.0
	var eye := _eye()
	for index in range(_moving.size() - 1, -1, -1):
		var p := _moving[index]
		if p.wobble_t > 0.0 and p.visual != null and is_instance_valid(p.visual):
			p.wobble_t = maxf(0.0, p.wobble_t - delta)
			var amp := sin(p.wobble_t * 48.0) * (p.wobble_t / 0.24) * 0.22
			p.visual.position = p.base_visual_pos + p.wobble_dir * amp
		if p.spin_node != null and is_instance_valid(p.spin_node) and p.intact and not calm:
			if p.spin_stopping:
				p.spin_rate = move_toward(p.spin_rate, 0.0, (CAMP_SPIN_RAD_S / CAMP_SPIN_STOP_S) * delta)
			if p.spin_rate > 0.001:
				p.spin_angle = fposmod(p.spin_angle + p.spin_rate * delta, TAU)
				p.spin_node.basis = p.spin_home * Basis(p.spin_axis, p.spin_angle)
		# Work that has not moved on needs no new pose.
		if work >= 0.0 and work != p.work_shown and not p.strokes.is_empty() and p.centre.distance_squared_to(eye) < WORK_SEEN_M * WORK_SEEN_M:
			WorkStrokes.pose(p.strokes, work)
			p.work_shown = work
		if p.door_t > 0.0 and p.door_node != null and is_instance_valid(p.door_node) and p.intact:
			p.door_t += delta
			var open_s := 0.25
			var hold_end := maxf(open_s, p.door_dur - 0.55)
			var share := 0.0
			if p.door_t < open_s:
				share = smoothstep(0.0, open_s, p.door_t)
			elif p.door_t < hold_end:
				share = 1.0
			elif p.door_t < p.door_dur:
				share = 1.0 - smoothstep(hold_end, p.door_dur, p.door_t)
			else:
				p.door_t = 0.0
				_set_lamp_state(p.visual, true)
			var angle := -share * CAMP_DOOR_MAX_RAD
			if p.door_axis == "x":
				p.door_node.rotation = Vector3(angle, 0.0, 0.0)
			else:
				p.door_node.rotation = Vector3(0.0, angle, 0.0)
		if p.door_t == 0.0 and p.wobble_t == 0.0 and p.spin_rate <= 0.001 and p.strokes.is_empty():
			_moving.remove_at(index)
	for i in range(_camp_debris.size() - 1, -1, -1):
		var cd := _camp_debris[i] as CampDebris
		if cd == null or cd.node == null or not is_instance_valid(cd.node):
			_camp_debris.remove_at(i)
			continue
		cd.t += delta
		if cd.t >= cd.life:
			_retire_debris(cd)
			_camp_debris.remove_at(i)
			continue
		cd.vel.y -= PropKicks.GRAVITY * delta
		cd.pos += cd.vel * delta
		# A plate on its edge stands as high as it is wide, and sinks as it falls over.
		var lies := absf(cos(cd.node.rotation.x - cd.rest) * cos(cd.node.rotation.z)) if cd.flat else 1.0
		var under := cd.half_h + PLATE_M * sqrt(maxf(0.0, 1.0 - lies * lies))
		if cd.flat and _height.is_valid():
			cd.ground = _height.call(cd.pos.x, cd.pos.z)
		if cd.pos.y <= cd.ground + under and cd.vel.y < 0.0:
			cd.pos.y = cd.ground + under
			var skid := 0.82 if cd.roll else 0.52
			var bounce := 0.34 if cd.roll else 0.24
			cd.vel = Vector3(cd.vel.x * skid, -cd.vel.y * bounce, cd.vel.z * skid)
			if absf(cd.vel.y) < 1.2:
				cd.vel.y = 0.0
			cd.spin *= skid
			if cd.flat:
				var settle := 1.0 - pow(0.7, delta * 60.0)
				cd.node.rotation.x = lerp_angle(cd.node.rotation.x, cd.rest + roundf((cd.node.rotation.x - cd.rest) / PI) * PI, settle)
				cd.node.rotation.z = lerp_angle(cd.node.rotation.z, roundf(cd.node.rotation.z / PI) * PI, settle)
		cd.node.position = cd.pos
		cd.node.rotation += cd.spin * delta
		var fade_from := cd.life * 0.65
		if cd.t > fade_from:
			var k := clampf(1.0 - (cd.t - fade_from) / maxf(0.01, cd.life - fade_from), 0.02, 1.0)
			cd.node.scale = cd.base_scale * k
	for i in range(_active_dust.size() - 1, -1, -1):
		var s := _active_dust[i]
		s.t += delta
		if s.t >= s.life:
			s.node.set_instance_shader_parameter("progress", 1.0)
			_finish(s)
			_active_dust.remove_at(i)
			continue
		var u := clampf(s.t / s.life, 0.0, 1.0)
		s.vel *= maxf(0.0, 1.0 - delta * 2.15)
		s.pos += s.vel * delta
		s.node.position = s.pos
		s.node.scale = Vector3.ONE * (s.base * lerpf(0.75, 2.35, u))
		s.node.set_instance_shader_parameter("progress", u)
	for i in range(_active_shards.size() - 1, -1, -1):
		var s := _active_shards[i]
		s.t += delta
		if s.t >= s.life or s.t >= PropKicks.FLY_MAX_S:
			_finish(s)
			_active_shards.remove_at(i)
			continue
		if not s.puff:
			s.vel.y -= PropKicks.GRAVITY * delta
			s.pos += s.vel * delta
			if s.pos.y <= s.ground + SHARD_SIZE * 0.5 and s.vel.y < 0.0:
				s.pos.y = s.ground + SHARD_SIZE * 0.5
				s.vel = Vector3(s.vel.x * PropKicks.FLY_SKID, -s.vel.y * PropKicks.FLY_BOUNCE, s.vel.z * PropKicks.FLY_SKID)
				s.spin *= PropKicks.FLY_SKID
			s.node.rotation += s.spin * delta
		else:
			s.pos.y += 0.6 * delta
		s.node.position = s.pos
		s.node.scale = Vector3.ONE * clampf(1.0 - s.t / s.life, SPECK, 1.0)


func last_shattered_id() -> String:
	return _breaks[-1] if not _breaks.is_empty() else ""


func _bind(ctx: Variant) -> void:
	_no_visuals = bool(_ctx_get(ctx, "no_visuals", false))
	_height = _ctx_get(ctx, "height", Callable())
	scrap_cap = int(_ctx_get(ctx, "scrap_cap", SCRAP_CAP))
	cog_cap = int(_ctx_get(ctx, "cog_cap", COG_CAP))
	var raw_ctx: Variant = (ctx as Dictionary).get("ctx", ctx) if ctx is Dictionary else ctx
	_ctx = raw_ctx as Object if raw_ctx is Object else null
	_cruise_override = ctx is Dictionary and (ctx as Dictionary).has("cruise") and (ctx as Dictionary)["cruise"] != null
	var tuning_val: Variant = _ctx_get(ctx, "tuning", null)
	_tuning = tuning_val as Object if tuning_val is Object and (tuning_val as Object).has_method("f") else null
	_cruise = float(_ctx_get(ctx, "cruise", _tuned_cruise(ctx)))
	_seed = int(_ctx_get(ctx, "run_seed", _chain(ctx, ["rng", "seed"], 0)))
	_run_id = String(_ctx_get(ctx, "run_id", _chain(ctx, ["run", "run_id"], "")))
	_stage = int(_ctx_get(ctx, "stage", _chain(ctx, ["run", "stage"], 0)))
	var build_val: Variant = _ctx_get(ctx, "build", null)
	if build_val == null and _ctx != null and _ctx.has_method("build_module"):
		build_val = _ctx.call("build_module")
	_build = build_val as Object if build_val is Object else null
	_scrap = _ctx_get(ctx, "scrap", _chain(ctx, ["build", "scrap"], null)) as Object
	if _scrap == null and _build != null:
		_scrap = _build.get("scrap") as Object
	_combat = _ctx_get(ctx, "combat", _ctx_get(ctx, "spawner", null)) as Object
	var finder: Variant = _ctx_get(ctx, "enemies", null)
	_enemies = finder if finder is Callable else Callable()
	var cue: Variant = _ctx_get(ctx, "refused", null)
	if cue is Callable:
		_cue = cue
	else:
		var events: Variant = _ctx_get(ctx, "events", null)
		_cue = Callable()
		if events != null and (events as Object).has_signal("verb_failed"):
			_cue = func(at: Vector3) -> void: (events as Object).emit_signal("verb_failed", "roll", "under_bar", at)
	_sfx = _sfx_of(ctx)
	_weight = _weight_of(ctx)
	_spray = _spray_of(ctx)
	var bus: Variant = _ctx_get(ctx, "events", null)
	_events = bus as Object if bus is Object else null
	_fx.seed = hash("destructibles_fx")


func _spray_of(ctx: Variant) -> Callable:
	if _no_visuals:
		return Callable()
	var given: Variant = _ctx_get(ctx, "spray", null)
	if given is Callable:
		return given
	var vfx: Variant = _chain(ctx, ["presentation", "vfx"], null)
	if vfx == null:
		vfx = _chain(ctx, ["root", "presentation", "vfx"], null)
	if vfx is Object and (vfx as Object).has_method("impact_spray"):
		return Callable(vfx as Object, "impact_spray")
	return Callable()


func _sfx_of(ctx: Variant) -> Callable:
	if _no_visuals:
		return Callable()
	var given: Variant = _ctx_get(ctx, "sfx", null)
	if given is Callable:
		return given
	var audio: Variant = _chain(ctx, ["presentation", "audio"], null)
	if audio == null:
		audio = _chain(ctx, ["root", "presentation", "audio"], null)
	if audio is Object and (audio as Object).has_method("play_at"):
		return func(id: String, at: Vector3, power := 0.8) -> void:
			if id == "door_tick":
				(audio as Object).call("play_at", id, at, 0.0, 1.0, "SFX", id)
				return
			var t := clampf((power - 0.25) / 1.25, 0.0, 1.0)
			var gain_db := lerpf(-4.0, 3.5, t)
			var pitch := lerpf(1.12, 0.84, t)
			(audio as Object).call("play_at", "destructible_shatter", at, gain_db, pitch, "SFX", id)
			if t >= 0.55:
				(audio as Object).call("play_at", "destructible_shatter", at, lerpf(-9.0, -2.5, t), lerpf(1.0, 0.78, t), "SFX", "chunk_low")
	if audio is Object and (audio as Object).has_method("play"):
		return func(id: String, _at: Vector3, power := 0.8) -> void:
			var t := clampf((power - 0.25) / 1.25, 0.0, 1.0)
			(audio as Object).call("play", "destructible_shatter", lerpf(-4.0, 3.5, t), lerpf(1.12, 0.84, t), "SFX", id)
	return Callable()


func _weight_of(ctx: Variant) -> Callable:
	if _no_visuals:
		return Callable()
	var given: Variant = _ctx_get(ctx, "weight", null)
	if given is Callable:
		return given
	var juice: Variant = _chain(ctx, ["presentation", "juice"], null)
	if juice == null:
		juice = _chain(ctx, ["root", "presentation", "juice"], null)
	if juice is Object and (juice as Object).has_method("on_piece_shattered"):
		return Callable(juice as Object, "on_piece_shattered")
	return Callable()


func _tuned_cruise(ctx: Variant) -> float:
	var tuning: Variant = _ctx_get(ctx, "tuning", null)
	if tuning != null and (tuning as Object).has_method("f"):
		return float(tuning.f("cruise"))
	return _cruise


static func _ctx_get(ctx: Variant, key: String, fallback: Variant) -> Variant:
	if ctx is Dictionary:
		var d := ctx as Dictionary
		if d.has(key) and d[key] != null:
			return d[key]
		if key != "ctx" and d.has("ctx") and d["ctx"] != null:
			return _ctx_get(d["ctx"], key, fallback)
		return fallback
	if ctx is Object:
		var value: Variant = (ctx as Object).get(key)
		return fallback if value == null else value
	return fallback


static func _chain(ctx: Variant, path: Array, fallback: Variant) -> Variant:
	var at: Variant = ctx
	for key in path:
		at = _ctx_get(at, String(key), null)
		if at == null:
			return fallback
	return at


func _enemy_list() -> Array:
	if _enemies.is_valid():
		return _enemies.call()
	return get_tree().get_nodes_in_group("enemy") if is_inside_tree() else []


static func _vec(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.INF
