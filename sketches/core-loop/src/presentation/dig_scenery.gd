extends RefCounted

const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const DigFx := preload("res://src/presentation/dig_fx.gd")
const MaterialSlots := preload("res://src/presentation/material_slots.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const MineGallery := preload("res://src/presentation/mine_gallery.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const PitProps := preload("res://src/world/pit_props.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")
const LAMP_HALO_SHADER := preload("res://assets/park/lamp_halo.gdshader")
const BASALT_COLUMN_SHADER := preload("res://assets/park/basalt_columns.gdshader")
const MINE_LAMP_GLB := "res://assets/models/world_two/sink_lamp_post.glb"
const LAMP_STUMP_GLB := "res://assets/models/world_two/sink_lamp_post_stump.glb"
const ConduitCable := preload("res://src/presentation/conduit_cable.gd")
const CounterweightDress := preload("res://src/presentation/counterweight_dress.gd")
const Palette := preload("res://src/core/palette.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")


const STONE_DIR := "res://assets/models/dig_stone/"
const MECH_DIR := "res://assets/models/dig_mechanical/"
const CART_DIR := "res://assets/models/"
static var stone_dir := STONE_DIR
static var mech_dir := MECH_DIR
static var cart_dir := CART_DIR


static func reset_for_tests() -> void:
	stone_dir = STONE_DIR
	mech_dir = MECH_DIR
	cart_dir = CART_DIR
	_shaft_shader = null
const SLOTS := {
	"stone": MaterialSlots.SLOTS["stone"]["path"],
	"steel": MaterialSlots.SLOTS["steel"]["path"],
	"enamel": MaterialSlots.SLOTS["enamel"]["path"],
	"elastomer": MaterialSlots.SLOTS["elastomer"]["path"],
	"glass": MaterialSlots.SLOTS["glass"]["path"],
}
const MINT := Color("8bf0d3")
const LAMP_LIGHT := Color.WHITE
const BURY := 0.25
const ASSEMBLY_LIFT := 0.03
const FACE_C := 166.0
const TOE_C := 161.0
const EDGES := [
	{"n": Vector2(0, 1), "yaw": 0.0},
	{"n": Vector2(0, -1), "yaw": PI},
	{"n": Vector2(1, 0), "yaw": PI * 0.5},
	{"n": Vector2(-1, 0), "yaw": -PI * 0.5},
]

var _dir_cache := {}
var _warnings := {}
var _fx: DigFx
var _cart_bodies: Array[Transform3D] = []


static func hook(ctx, connect_stage_entered := true) -> void:
	if connect_stage_entered:
		ctx.events.stage_entered.connect(_on_stage_entered.bind(ctx))
	ctx.terrain.stage_built.connect(_on_stage_built_weak.bind(weakref(ctx)))


static func on_stage_entered(stage: int, retry: bool, ctx) -> void:
	_on_stage_entered(stage, retry, ctx)


static func _on_stage_built_weak(stage: int, ctx_ref: WeakRef) -> void:
	var ctx = ctx_ref.get_ref()
	if ctx != null:
		_on_stage_built(stage, ctx)


static func _on_stage_built(stage: int, ctx) -> void:
	if not ctx.terrain.built_threaded(stage):
		return
	for row in ctx.stages.DEFS:
		if row["stage"] != stage:
			continue
		var root: Node3D = ctx.terrain.geometry_root(stage)
		var map = ctx.terrain.map_for(stage)
		if not ParkSites.is_park(map) or int(row.get("world", 0)) != 2 or root.visible or root.get_node_or_null("DigScenery") != null:
			return
		var builder := new()
		var scenery: Node3D = builder._begin_park(root, map, ctx.terrain.ground_callable(stage), stage)
		var step := ParkBuild.new()
		step.name = "ParkBuild"
		step.builder = builder
		step.flow = ctx.flow
		scenery.add_child(step)
		return


class ParkBuild extends Node:
	var builder
	var flow

	func _process(_delta: float) -> void:
		if flow != null and not flow.calm():
			return
		if not builder._park_step():
			finish()

	func finish() -> void:
		while builder._park_step():
			pass
		queue_free()
		set_process(false)


static func _on_stage_entered(stage: int, _retry: bool, ctx) -> void:
	for row in ctx.stages.DEFS:
		if row["stage"] != stage:
			continue
		var map = ctx.terrain.map_for(stage)
		var park := ParkSites.is_park(map) and int(row.get("world", 0)) == 2
		if row["map"] in ["dig", "dig_deep"] or park:
			var root: Node3D = ctx.terrain.geometry_root(stage)
			var ahead := root.get_node_or_null("DigScenery/ParkBuild")
			if ahead != null and not ahead.is_queued_for_deletion():
				ahead.finish()
			if root.get_node_or_null("DigScenery") == null:
				if park:
					build_park(root, map, ctx.terrain.ground_callable(stage), stage)
				else:
					build(root, map, row["map"])
			var fx := root.get_node("DigScenery/DigFx")
			fx.bind_context(ctx, stage)
			# The rescue sites stand on the same signal: dress theirs once they are all in.
			CounterweightDress.dress.call_deferred(ctx)
		return


static func build(stage_root: Node3D, map: RefCounted, map_id: String) -> Node3D:
	var scenery := Node3D.new()
	scenery.name = "DigScenery"
	stage_root.add_child(scenery)
	var builder := new()
	builder._build(scenery, stage_root, map, map_id)
	return scenery


func _build(scenery: Node3D, stage_root: Node3D, map: RefCounted, map_id: String) -> void:
	_fx = DigFx.new()
	_fx.name = "DigFx"
	scenery.add_child(_fx)
	_fx.prepare(stage_root, map)
	var ground := func(x: float, z: float) -> float: return float(map.sample(x, z)[0])
	var batches := {}
	_ground_beds(scenery, stage_root)
	_edges(batches, ground, map_id, map.scatter["mix"])
	_landmark(batches, ground, map_id)
	_flush(scenery, batches)
	_lamp_lines(batches, ground, map_id)
	_flush(scenery, batches)
	_breach_skins(stage_root, map)
	if map.scatter.has("gallery"):
		var arena := Transform3D(Basis.from_scale(Vector3.ONE * .21), Vector3.UP * 47.0)
		MineGallery.hang(_fx, map.scatter.gallery, arena)
	_fit_volumes(scenery)
	_fx.finish_build()


static func build_park(stage_root: Node3D, map, ground: Callable, stage: int) -> Node3D:
	var builder := new()
	var scenery := builder._begin_park(stage_root, map, ground, stage)
	while builder._park_step():
		pass
	return scenery


var _scenery: Node3D
var _sites: ParkSites
var _landmark_kind := ""
var _vault: CaveVault
var _rng: RandomNumberGenerator
var _batches := {}
var _rim_rows: Array = []
var _faces := 0
var _toes := 0
var _work_groups: Array[Vector2] = []
var _tubes: Array = []
var _tube := 0
var _line := 0
var _phase := 0


func _begin_park(stage_root: Node3D, map, ground: Callable, stage: int) -> Node3D:
	_scenery = Node3D.new()
	_scenery.name = "DigScenery"
	stage_root.add_child(_scenery)
	_fx = DigFx.new()
	_fx.name = "DigFx"
	_scenery.add_child(_fx)
	_fx.prepare(stage_root, map)
	_sites = ParkSites.new(map, ground, stage)
	var stone: ShaderMaterial = MaterialSlots.row("ground").park_surface.rock_material(map.park["map"])
	if stone != null:
		_dir_cache["stone"] = stone
		_dir_cache["basalt_stone"] = stone
	_landmark_kind = String(map.park.get("landmark", {}).get("kind", ""))
	_rng = RandomNumberGenerator.new()
	_rng.seed = ("dig_scenery_" + String(map.park["map"])).hash()
	_rim_rows = _park_rim_rows(_sites, _rng)
	_tubes = _park_lamp_rows(_sites)
	var cave: Dictionary = CaveVault.PARKS.get(map.title, {})
	if not cave.is_empty():
		var slabs: Array = map.park.get("fall_rows", []).filter(func(row: Dictionary) -> bool: return row["kind"] == "roof_slab") \
				.map(func(row: Dictionary) -> Dictionary:
					var at := Vector2(row["at"][0], row["at"][1])
					return {"at": at, "foot": _sites.height(at), "high": float(row.get("top_m", PitProps.ROOF_H))})
		_vault = CaveVault.new(cave, map.park["park_rows"], _sites.height, slabs)
		_vault.start()
		_fx.vault = _vault
	return _scenery


func _park_step() -> bool:
	match _phase:
		0:
			if _rim_rows.is_empty():
				_phase = 1
			else:
				_park_rim_row(_batches, _sites, _rng, _rim_rows.pop_front())
		1:
			_park_carts(_batches, _sites, _rng)
			_park_valley_canon(_batches, _sites, _landmark_kind)
			var floor_patch: Dictionary = ParkDefs.FLOOR_PATCHES.get(_sites.map.title, {})
			if floor_patch.has("cartway"):
				_build_bank_hoist(_scenery, _sites, floor_patch.cartway)
			_phase = 2
		2:
			_flush(_scenery, _batches)
			_phase = 3
		3:
			if _tube >= _tubes.size() or _line >= PARK_LAMPS_MAX:
				_phase = 4
			else:
				_park_lamp_row(_batches, _sites, _tube)
				_tube += 1
		4:
			_flush(_scenery, _batches)
			_phase = 5
		5:
			var patch: Dictionary = ParkDefs.FLOOR_PATCHES.get(_sites.map.title, {})
			if patch.has("gallery"):
				MineGallery.hang(_fx, patch.gallery, Transform3D.IDENTITY, _sites.height)
			_fit_volumes(_scenery)
			_fx.finish_build()
			_phase = 6
		6:
			if _vault == null or not _vault.build_next(_scenery):
				if _vault != null:
					_vault.sun(WorldLook.sun_way(WorldLook.MAP_LIGHT[_sites.map.title]))
				_phase = 7
	return _phase < 7


const PARK_RIM_ROWS := {"bank": ["open_pit", "tailings_bench"], "terrace": ["open_pit", "tailings_bench"],
	"tunnel": ["lava_tube", "adit"], "half_pipe": ["lava_tube"], "drop": ["shaft", "lava_tube"]}
const PARK_RIM_SEATS := 3
const COUPLER_EVERY_M := 44.0
const PARK_FACES_MAX := 48
const PARK_TOE_MAX := 72


func _park_rim_rows(sites: ParkSites, rng: RandomNumberGenerator) -> Array:
	var rows := []
	for element in PARK_RIM_ROWS:
		rows.append_array(sites.rows([element], PARK_RIM_ROWS[element]))
	_shuffle(rows, rng)
	return rows


const RUBBLE_DIR := "res://assets/models/rubble/"
const W2_BLOCKS := ["w2_block_a.glb", "w2_block_b.glb", "w2_block_c.glb"]
const W2_SCREES := ["w2_scree_a.glb", "w2_scree_b.glb", "w2_scree_c.glb"]
const MINE_LEFTOVERS := [
	"ml_timber_crib", "ml_drill_steels", "ml_bent_rail",
	"ml_cable_reel", "ml_ore_bucket", "ml_shovel_dipper",
]
const WORK_GROUP_GAP_M := 85.0


func _park_rim_row(batches: Dictionary, sites: ParkSites, rng: RandomNumberGenerator, row: Dictionary) -> void:
	if absf(float(row.get("size", [0.0, 0.0, 0.0])[1])) < 1.0:
		return
	for seat in sites.flank(row, PARK_RIM_SEATS, rng.randf_range(2.0, 6.0), rng):
		var at: Vector2 = seat["at"]
		var inward: Vector2 = seat["inward"]
		var yaw := ParkSites.yaw_toward(inward)
		var roll := rng.randf()
		if roll < 0.55 and _faces < PARK_FACES_MAX:
			# Blasted pit/tube rock cluster: big block uphill of smaller ones, always a scree skirt below.
			var s_big := rng.randf_range(1.0, 1.3)
			var big_at := at - inward * 1.4
			var foot := _park_seat(sites, big_at, inward, 1.8 * s_big)
			if foot.y <= 3.0:
				var big_path := RUBBLE_DIR + String(W2_BLOCKS[rng.randi() % W2_BLOCKS.size()])
				var big_xf := Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s_big),
					Vector3(big_at.x, foot.x - 0.18 * s_big, big_at.y))
				if sites.clear(big_at, 0.0) and _put(batches, big_path, big_xf):
					_fx.faces.append(big_xf * Vector3(0, 1.8, 0.0))
					_faces += 1
				# Downhill scree skirt always seats below the main block.
				var sc_at := at + inward * 1.6
				var s_sc := rng.randf_range(0.9, 1.25)
				var sc_foot := _park_seat(sites, sc_at, inward, 2.0 * s_sc)
				var sc_path := RUBBLE_DIR + String(W2_SCREES[rng.randi() % W2_SCREES.size()])
				var sc_xf := Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(-0.35, 0.35)).scaled(Vector3.ONE * s_sc),
					Vector3(sc_at.x, sc_foot.x - 0.12 * s_sc, sc_at.y))
				if sites.clear(sc_at, 0.0):
					_put(batches, sc_path, sc_xf)
				# One or two smaller downhill blocks.
				var n_small := 1 if rng.randf() < 0.55 else 2
				var tangent := Vector2(-inward.y, inward.x)
				for k in n_small:
					var sm_at := at + inward * rng.randf_range(0.4, 2.4) + tangent * rng.randf_range(-2.8, 2.8)
					var s_sm := rng.randf_range(0.7, 0.92)
					var sm_foot := _park_seat(sites, sm_at, inward, 1.2 * s_sm)
					var sm_path := RUBBLE_DIR + String(W2_BLOCKS[rng.randi() % W2_BLOCKS.size()])
					var sm_xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s_sm),
						Vector3(sm_at.x, sm_foot.x - 0.16 * s_sm, sm_at.y))
					if sites.clear(sm_at, 0.0):
						_put(batches, sm_path, sm_xf)
			continue
		if _toes >= PARK_TOE_MAX:
			continue
		# Sparse clusters of real mine leftovers: 2-3 pieces where work was done, then nothing for >= 85 m.
		var too_close := false
		for prev in _work_groups:
			if prev.distance_to(at) < WORK_GROUP_GAP_M:
				too_close = true
				break
		if too_close:
			# Fill between work sites with natural blasted scree instead of evenly spread props.
			var sc_s := rng.randf_range(0.75, 1.15)
			var sc_f := _park_seat(sites, at, inward, 1.8 * sc_s)
			if sc_f.y <= 2.5:
				var sc_p := RUBBLE_DIR + String(W2_SCREES[rng.randi() % W2_SCREES.size()])
				_put(batches, sc_p, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc_s),
					Vector3(at.x, sc_f.x - 0.12 * sc_s, at.y)))
				_toes += 1
			continue
		var foot := _park_seat(sites, at, inward, 1.5)
		if foot.y > 2.2:
			continue
		_work_groups.append(at)
		var group_n := 2 if rng.randf() < 0.5 else 3
		var tan_v := Vector2(-inward.y, inward.x)
		for gi in group_n:
			var g_at := at + tan_v * (float(gi) - 0.5 * float(group_n - 1)) * rng.randf_range(2.8, 4.2) + inward * rng.randf_range(-1.0, 1.6)
			var gy := sites.height(g_at)
			var stem: String = MINE_LEFTOVERS[rng.randi() % MINE_LEFTOVERS.size()]
			var gs := rng.randf_range(0.92, 1.12)
			var xf := Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(-0.9, 0.9)).scaled(Vector3.ONE * gs),
				Vector3(g_at.x, gy - 0.06, g_at.y))
			if sites.clear(g_at, 0.0):
				_put_lod(batches, _mech(stem + ".glb"), _mech(stem + "_lod1.glb"), _mech(stem + "_lod2.glb"), xf)
		_toes += group_n


const PARK_CARTS_MAX := 10


func _park_carts(batches: Dictionary, sites: ParkSites, rng: RandomNumberGenerator) -> void:
	var rows := sites.rows(["flow_line", "bank"], ["open_pit", "tailings_bench", "adit"])
	_shuffle(rows, rng)
	var carts := 0
	for row in rows:
		if carts >= PARK_CARTS_MAX:
			return
		for seat in sites.flank(row, 1, rng.randf_range(2.0, 4.0), rng):
			var at: Vector2 = seat["at"]
			var s := 1.2
			var foot := _park_seat(sites, at, seat["inward"], 1.6 * s)
			if foot.y > 1.5:
				continue
			var yaw := ParkSites.yaw_toward(seat["inward"]) + PI * 0.5 + rng.randf_range(-0.2, 0.2)
			var body := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(at.x, foot.x, at.y))
			var body_path := cart_dir + "ore_cart_body.glb"
			var wheels := _sockets(body_path, "socket_wheel_")
			if not _wheels_on_ground(sites, body, wheels):
				continue
			if not _put(batches, body_path, body):
				return
			for socket: Transform3D in wheels:
				_put(batches, cart_dir + "ore_cart_wheel.glb", body * socket)
			_cart_bodies.append(body)
			carts += 1


const WHEEL_GAP_M := 0.25


# A wagon only stands where no wheel is buried in the ground or hangs over it.
static func _wheels_on_ground(sites: ParkSites, body: Transform3D, wheels: Array) -> bool:
	return wheels.all(func(socket: Transform3D) -> bool:
		var under := body * Vector3(socket.origin.x, 0.0, socket.origin.z)
		return absf(sites.height(Vector2(under.x, under.z)) - under.y) <= WHEEL_GAP_M)


const LAMP_WALL_M := 3.0
const PARK_LAMPS_MAX := 32


static func _park_lamp_rows(sites: ParkSites) -> Array:
	return sites.rows(["tunnel", "half_pipe"], ["lava_tube", "adit", "flooded_shaft"]) + sites.rows(["flow_line"], ["open_pit"])


func _park_lamp_row(batches: Dictionary, sites: ParkSites, k: int) -> void:
	var row: Dictionary = _tubes[k]
	var curved := String(row["landform"]) == "lava_tube"
	if curved and k % 2 == 1:
		return
	var f := ParkSites.frame(row)
	var centre: Vector2 = f["at"]
	var floor_y := sites.height(centre)
	var side := 1.0 if _line % 2 == 0 else -1.0
	var c := 0.5
	var reach := float(f["half_width"]) + 8.0
	while c < reach and sites.height(centre + f["cross"] * side * c) < floor_y + LAMP_WALL_M:
		c += 0.5
	if c >= reach:
		return
	var p: Vector2 = centre + f["cross"] * side * (c - 0.4)
	var xf := Transform3D(Basis(Vector3.UP, ParkSites.yaw_toward(-f["cross"] * side)), Vector3(p.x, floor_y, p.y))
	var step := Vector3(3.0, 0, -0.35) if curved else Vector3(2.667, 0, 0)
	var count := 2 if curved else 3
	# Keep each hood above its own patch of bank, including the bend in a curved rail.
	for m in count:
		var hood := xf * (step * m + Vector3.RIGHT * step.x * 0.5)
		xf.origin.y = maxf(xf.origin.y, sites.height(Vector2(hood.x, hood.z)) + 3.8)
	var file := "lamp_curve_module.glb" if curved else "lamp_straight_module.glb"
	for m in count:
		if not _put(batches, _mech(file), xf.translated_local(step * m), _line * 0.73, m == 1):
			return
	for end in [xf.origin, xf * (step * count)]:
		_lamp_support(batches, sites, end, xf.basis)
	_line += 1


func _lamp_support(batches: Dictionary, sites: ParkSites, top: Vector3, basis: Basis) -> void:
	var y := sites.height(Vector2(top.x, top.z)) - 0.4
	if y >= top.y:
		return
	var rise := top.y - y
	var stilt := _mech("dig_lamp_stilt.glb")
	if _put(batches, stilt, Transform3D(basis.scaled_local(Vector3(1.0, rise, 1.0)), top)):
		return
	if not batches.has("lamp_posts"):
		batches["lamp_posts"] = {"name": "lamp_posts", "mesh": BoxMesh.new(), "material": _slot_material("quarry_iron"), "xf": []}
	var posts: Array = batches["lamp_posts"]["xf"]
	posts.append(Transform3D(basis.scaled_local(Vector3(0.18, rise, 0.18)), top - Vector3.UP * rise * 0.5))
	posts.append(Transform3D(basis.scaled_local(Vector3(0.28, 0.3, 0.28)), top))


static func _park_seat(sites: ParkSites, at: Vector2, inward: Vector2, half: float) -> Vector2:
	var along := Vector2(-inward.y, inward.x)
	var low := INF
	var high := -INF
	for k in [-1.0, 0.0, 1.0]:
		var h: float = sites.height(at + along * k * half)
		low = minf(low, h)
		high = maxf(high, h)
	return Vector2(low, high - low)


class GroundBeds extends Node:
	var view: MeshInstance3D
	var material: Material

	func _sync_dressing() -> void:
		if view != null and material != null:
			view.material_override = material


func _ground_beds(scenery: Node3D, stage_root: Node3D) -> void:
	var material := _slot_material("stone")
	var body := stage_root.get_node_or_null("Ground")
	if material == null or body == null:
		push_warning("dig_scenery: stone material or ground missing, the Dig keeps the default ground")
		return
	var views := body.find_children("*", "MeshInstance3D", true, false)
	if views.is_empty():
		return
	var host := GroundBeds.new()
	host.name = "GroundBeds"
	host.view = views[0]
	host.material = material
	scenery.add_child(host)
	GraphicsPreset.register_dressing_host(host)


const NB3_W2_PBR := {
	"moab_stone": {"prefix": "nb3_w2_basalt_strata", "tile": 17.0, "normal": 0.85, "rough": 0.92, "metal": 0.0, "tint": Color(1.16, 1.12, 1.06), "world": true},
	"copper_stone": {"prefix": "nb3_w2_basalt_strata", "tile": 17.0, "normal": 0.92, "rough": 0.86, "metal": 0.04, "tint": Color(1.14, 1.12, 1.08), "world": true},
	"basalt_stone": {"prefix": "nb3_w2_basalt_strata", "tile": 16.0, "normal": 0.96, "rough": 0.90, "metal": 0.02, "tint": Color(1.10, 1.12, 1.16), "world": true},
	"basalt_columns": {"prefix": "w2_basalt_columns", "tile": 2.4, "normal": 1.05, "rough": 0.90, "metal": 0.02, "tint": Color(0.92, 0.96, 1.04), "world": false},
	"basalt_hex": {"prefix": "w2_basalt_hex", "tile": 2.6, "normal": 0.96, "rough": 0.88, "metal": 0.02, "tint": Color(0.92, 0.96, 1.04), "world": false},
	"timber_strut": {"prefix": "nb3_w2_timber_shoring", "tile": 2.4, "normal": 0.92, "rough": 0.86, "metal": 0.16, "tint": Color(1.12, 1.08, 1.04), "world": false, "grain": "plank"},
	"timber_rock_strut": {"prefix": "nb3_w2_timber_shoring", "tile": 2.4, "normal": 0.92, "rough": 0.82, "metal": 0.12, "tint": Color(1.08, 0.96, 0.84), "world": false, "vcol": false, "grain": "plank"},
	"timber_post": {"prefix": "w2_timber_post", "tile": 3.0, "normal": 0.96, "rough": 0.84, "metal": 0.04, "tint": Color(1.08, 1.04, 1.00), "world": false, "grain": "vertical"},
	"timber_beam": {"prefix": "w2_timber_beam", "tile": 3.0, "normal": 0.96, "rough": 0.84, "metal": 0.04, "tint": Color(1.08, 1.04, 1.00), "world": false, "grain": "horizontal"},
	"quarry_iron": {"prefix": "nb3_w2_quarry_iron", "tile": 2.2, "normal": 0.90, "rough": 0.84, "metal": 0.42, "tint": Color(1.06, 1.05, 1.04), "world": false},
}


func _slot_material(slot: String) -> Material:
	if NB3_W2_PBR.has(slot):
		if _dir_cache.has(slot):
			return _dir_cache[slot]
		var cfg: Dictionary = NB3_W2_PBR[slot]
		var vc := StandardMaterial3D.new()
		vc.resource_name = slot
		vc.vertex_color_use_as_albedo = bool(cfg.get("vcol", true))
		vc.albedo_color = cfg["tint"]
		vc.roughness = float(cfg["rough"])
		vc.metallic = float(cfg["metal"])
		var base := "res://assets/textures/pbr/" + String(cfg["prefix"])
		var alb_path := base + "_albedo.png"
		var alb := load(alb_path) as Texture2D if ResourceLoader.exists(alb_path) else null
		if alb != null:
			vc.albedo_texture = alb
			vc.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			vc.uv1_triplanar = true
			vc.uv1_world_triplanar = bool(cfg["world"])
			vc.uv1_scale = Vector3.ONE / float(cfg["tile"])
			var n_path := base + "_normal.png"
			var n_tex := load(n_path) as Texture2D if ResourceLoader.exists(n_path) else null
			if n_tex != null:
				vc.normal_enabled = true
				vc.normal_texture = n_tex
				vc.normal_scale = float(cfg["normal"])
			var r_path := base + "_roughness.png"
			var r_tex := load(r_path) as Texture2D if ResourceLoader.exists(r_path) else null
			if r_tex != null:
				vc.roughness_texture = r_tex
				vc.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		else:
			Palette.surface_grain(vc)
		_dir_cache[slot] = vc
		return vc
	if not SLOTS.has(slot):
		_warn_once("slot_" + slot, "material slot missing or unknown, that piece keeps the fallback")
		return null
	if _dir_cache.has(slot):
		return _dir_cache[slot]
	var path: String = SLOTS[slot]
	var usable := ResourceLoader.exists(path)
	if usable:
		for dependency in ResourceLoader.get_dependencies(path):
			var resource_path: String = dependency.get_slice("::", 2) if dependency.contains("::") else dependency
			if resource_path.begins_with("res://") and not ResourceLoader.exists(resource_path):
				usable = false
	var material := load(path) as Material if usable else null
	if material is ShaderMaterial and material.shader == null:
		material = null
	if material == null:
		_warn_once(path, "%s missing or malformed, that material keeps the fallback" % path)
	_dir_cache[slot] = material
	return material


func _sockets(path: String, prefix: String) -> Array:
	var key := path + "#" + prefix
	if _dir_cache.has(key):
		return _dir_cache[key]
	var out := []
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var scene := packed.instantiate()
			for socket: Node3D in scene.find_children(prefix + "*", "Node3D", true, false):
				out.append(RecipeProps.relative_transform(socket, scene))
			scene.free()
	_dir_cache[key] = out
	return out


func _parts(path: String) -> Array:
	if _dir_cache.has(path):
		return _dir_cache[path]
	var parts := []
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var scene := packed.instantiate()
			for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
				if view.mesh == null or view.mesh.get_surface_count() == 0:
					continue
				if path.ends_with("dig_lamp_stilt.glb"):
					var stilt_mesh := view.mesh.duplicate() as Mesh
					for s_i in stilt_mesh.get_surface_count():
						var mat := stilt_mesh.surface_get_material(s_i)
						if mat is BaseMaterial3D:
							var copy := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
							copy.vertex_color_use_as_albedo = true
							stilt_mesh.surface_set_material(s_i, copy)
					parts.append({"name": String(view.name), "mesh": stilt_mesh,
						"local": RecipeProps.relative_transform(view, scene), "slot": "", "material": null})
					continue
				var slot := ""
				var source := view.mesh.surface_get_material(0)
				if source != null:
					slot = String(source.resource_name)
				var mat: Material = null
				if slot in ["world_rock", "world_rock_loose"]:
					WorldSurface.dress(scene)
					mat = view.get_surface_override_material(0)
				else:
					if path.ends_with("timber_rock_strut.glb"):
						slot = "timber_rock_strut"
					elif (path.ends_with("strut_tall.glb") or path.ends_with("strut_bent.glb")
							or path.ends_with("shell_crescent.glb") or path.ends_with("shell_saddle.glb")) and slot in ["steel", "enamel"]:
						slot = "quarry_iron"
					mat = _slot_material(slot)
				parts.append({"name": String(view.name), "mesh": view.mesh,
					"local": RecipeProps.relative_transform(view, scene), "slot": slot, "material": mat})
			scene.free()
	if parts.is_empty():
		push_warning("dig_scenery: %s missing or empty, that piece stays out" % path)
	_dir_cache[path] = parts
	return parts


func _stone(file: String) -> String:
	return stone_dir + file


func _mech(file: String) -> String:
	return mech_dir + file


func _put_lod(batches: Dictionary, p0: String, p1: String, p2: String, xf: Transform3D) -> void:
	_put(batches, p0, xf, -1.0, false, Vector2(0.0, 85.0))
	_put(batches, p1, xf, -1.0, false, Vector2(85.0, 185.0))
	_put(batches, p2, xf, -1.0, false, Vector2(185.0, 420.0))


func _put(batches: Dictionary, path: String, xf: Transform3D, lamp_phase: float = -1.0, flicker: bool = false, vis_range := Vector2(-1.0, -1.0)) -> bool:
	var parts := _parts(path)
	for part in parts:
		var key: String = path + "#" + part["name"]
		if not batches.has(key):
			batches[key] = {"name": path.get_file().get_basename() + "_" + part["name"],
				"mesh": part["mesh"], "material": part["material"], "xf": []}
			if vis_range.y > 0.0:
				batches[key]["range"] = vis_range
			if lamp_phase >= 0.0 and _fx.available:
				batches[key]["material"] = _fx.lamp_material(part["slot"], part["material"])
				batches[key]["custom"] = []
		var placement: Transform3D = xf * part["local"]
		batches[key]["xf"].append(placement)
		if lamp_phase >= 0.0 and part["slot"] == "glass":
			_fx.lamp_centres.append(placement * (part["mesh"] as Mesh).get_aabb().get_center())
		if batches[key].has("custom"):
			batches[key]["custom"].append(Color(1.0 if flicker else 0.0, lamp_phase, 0.0, 1.0))
	return not parts.is_empty()


func _flush(scenery: Node3D, batches: Dictionary) -> void:
	for key in batches:
		var batch: Dictionary = batches[key]
		var count: int = batch["xf"].size()
		if count == 0:
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = batch.has("custom")
		multi.mesh = batch["mesh"]
		multi.instance_count = count
		var origins := PackedVector3Array()
		for i in count:
			multi.set_instance_transform(i, batch["xf"][i])
			if batch.has("custom"):
				multi.set_instance_custom_data(i, batch["custom"][i])
			origins.append((batch["xf"][i] as Transform3D).origin)
		var view := MultiMeshInstance3D.new()
		view.name = batch["name"]
		view.multimesh = multi
		# Godot headless Dummy renderer keeps no MultiMesh instance buffer for readback.
		view.set_meta("origins", origins)
		if AppShell.headless():
			view.set_meta("placements", batch["xf"])
		view.material_override = batch["material"]
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if batch.has("range"):
			var r: Vector2 = batch["range"]
			view.visibility_range_begin = r.x
			view.visibility_range_begin_margin = 8.0 if r.x > 0.0 else 0.0
			view.visibility_range_end = r.y
			view.visibility_range_end_margin = 12.0
			view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		scenery.add_child(view)
		GraphicsPreset.register_scenery(view)
		if batch.has("custom"):
			_fx.lamp_views.append(view)
		batch["xf"] = []
	batches.clear()
	for body in _cart_bodies:
		var bogie := IndustrialKit.new()
		for side: float in [-1, 1]:
			var low := Vector3(0.82 * side, 0.04, 0)
			IndustrialKit.beam(bogie.steel, low + Vector3.FORWARD * 1.15, low + Vector3.BACK * 1.15, 0.13)
			for z: float in [-0.91, 0.91]:
				bogie.pier(Vector3(low.x, 0.38, z), -0.25, 0.16)
		var underframe := bogie.mount(scenery, "CartRails", "bore")
		underframe.transform = body
		for shell in RecipeProps.shells("ore_cart", underframe, Transform3D.IDENTITY):
			GraphicsPreset.register_scenery(shell)
	_cart_bodies.clear()


static func _at(edge: Dictionary, c: float, a: float) -> Vector2:
	var n: Vector2 = edge["n"]
	var yaw: float = edge["yaw"]
	var t := Vector2(cos(yaw), -sin(yaw))
	return n * c + t * a


static func _tangent(edge: Dictionary) -> Vector2:
	var yaw: float = edge["yaw"]
	return Vector2(cos(yaw), -sin(yaw))


static func _seat(ground: Callable, edge: Dictionary, c: float, a: float, half: float) -> Vector2:
	var low := INF
	var high := -INF
	for k in [-1.0, 0.0, 1.0]:
		var p := _at(edge, c, a + k * half)
		var h: float = ground.call(p.x, p.y)
		low = minf(low, h)
		high = maxf(high, h)
	return Vector2(low, high - low)


func _edges(batches: Dictionary, ground: Callable, map_id: String, mix: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("dig_scenery_" + map_id).hash()
	var kinds := {"long": "cut_face_long.glb", "scoop": "cut_face_scoop.glb"}
	var halves := {"long": 4.0, "scoop": 3.0}
	for edge in EDGES:
		var yaw: float = edge["yaw"]
		var faces := []
		for kind in ["long", "scoop"]:
			for i in int(mix[kind]):
				faces.append(kind)
		_shuffle(faces, rng)
		var a := -138.0 + rng.randf_range(0.0, 6.0)
		for kind in faces:
			var s := rng.randf_range(1.7, 2.5)
			var half: float = halves[kind] * s
			a += half
			if a + half > 140.0:
				break
			var c := FACE_C + rng.randf_range(-1.5, 1.5)
			var seat := _seat(ground, edge, c, a, half)
			if seat.y <= 3.0:
				var p := _at(edge, c, a)
				var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(p.x, seat.x - BURY * s, p.y))
				if _put(batches, _stone(kinds[kind]), xf):
					_fx.faces.append(xf * Vector3(0, 3.0, -0.7))
			a += half + rng.randf_range(2.0, 14.0)
		for i in int(mix["rubble"]):
			_toe(batches, ground, edge, rng, _stone("rubble_cluster.glb"), rng.randf_range(2.2, 3.4), 0.1, true)
		for i in int(mix["strut"]):
			var file := "strut_tall.glb" if rng.randf() < 0.55 else "strut_bent.glb"
			_toe(batches, ground, edge, rng, _mech(file), rng.randf_range(2.0, 3.0), 0.1, false)
		for i in int(mix["shell"]):
			var file := "shell_crescent.glb" if rng.randf() < 0.5 else "shell_saddle.glb"
			_toe(batches, ground, edge, rng, _mech(file), rng.randf_range(2.2, 3.2), 0.05, true)
		for i in int(mix["cart"]):
			_cart(batches, ground, edge, rng)


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = list[i]
		list[i] = list[j]
		list[j] = swap


func _toe(batches: Dictionary, ground: Callable, edge: Dictionary, rng: RandomNumberGenerator,
		path: String, s: float, bury: float, any_yaw: bool) -> void:
	var a := rng.randf_range(-138.0, 138.0)
	var c := TOE_C + rng.randf_range(0.0, 3.5)
	var seat := _seat(ground, edge, c, a, 1.5 * s)
	if seat.y > 2.5:
		return
	var p := _at(edge, c, a)
	var yaw: float = float(edge["yaw"]) + (rng.randf_range(0.0, TAU) if any_yaw else rng.randf_range(-0.25, 0.25))
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(p.x, seat.x - bury * s, p.y))
	_put(batches, path, xf)


func _cart(batches: Dictionary, ground: Callable, edge: Dictionary, rng: RandomNumberGenerator) -> void:
	var a := rng.randf_range(-130.0, 130.0)
	var c := TOE_C + rng.randf_range(0.0, 2.0)
	var s := 2.2
	var seat := _seat(ground, edge, c, a, 1.6 * s)
	if seat.y > 1.5:
		return
	var p := _at(edge, c, a)
	var yaw: float = float(edge["yaw"]) + PI * 0.5 + rng.randf_range(-0.2, 0.2)
	var body := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(p.x, seat.x, p.y))
	var body_path := cart_dir + "ore_cart_body.glb"
	if not _put(batches, body_path, body):
		return
	for socket: Transform3D in _sockets(body_path, "socket_wheel_"):
		_put(batches, cart_dir + "ore_cart_wheel.glb", body * socket)
	_cart_bodies.append(body)


func _landmark(batches: Dictionary, ground: Callable, map_id: String) -> void:
	if map_id == "dig":
		var at := Vector2(-45.0, 178.0)
		var base := Vector3(at.x, float(ground.call(at.x, at.y)) - 0.3 * 24.0, at.y)
		_impeller(batches, Transform3D(Basis.IDENTITY, base))
	else:
		var at := Vector2(45.0, 176.0)
		var base := Vector3(at.x, float(ground.call(at.x, at.y)) - 0.5, at.y)
		_intake(batches, Transform3D(Basis.IDENTITY, base))


func _impeller(batches: Dictionary, root: Transform3D) -> void:
	var axle := root * Transform3D(Basis.IDENTITY, Vector3(0, 12, 0))
	for k in 8:
		_put(batches, _mech("impeller_rim_sector.glb"), axle * Transform3D(Basis(Vector3.BACK, k * PI / 4.0), Vector3.ZERO))
	var hub := axle * Transform3D(Basis.IDENTITY, Vector3(0.8, 0, 0))
	_put(batches, _mech("impeller_hub.glb"), hub)
	for i in 5:
		var angle := -i * TAU / 5.0
		var socket := Vector3(2.5 * sin(-angle), 2.5 * cos(-angle), 0.0)
		var file := "impeller_vane_chipped.glb" if i == 4 else "impeller_vane.glb"
		_put(batches, _mech(file), hub * Transform3D(Basis(Vector3.BACK, angle), socket))


func _intake(batches: Dictionary, root: Transform3D) -> void:
	for k in 4:
		_put(batches, _mech("intake_spine_segment.glb"), root * Transform3D(Basis.IDENTITY, Vector3(0, k * 6.0, 0)))
	_put(batches, _mech("intake_throat.glb"), root * Transform3D(Basis.IDENTITY, Vector3(0, 19.0, 0)))
	for k in 3:
		_put(batches, _mech("intake_petal.glb"), root * Transform3D(Basis(Vector3.UP, k * TAU / 3.0), Vector3(0, 10, 0)))


func _lamp_lines(batches: Dictionary, ground: Callable, map_id: String) -> void:
	var curved := map_id == "dig_deep"
	var line := 0
	for edge in EDGES:
		var yaw: float = edge["yaw"]
		for a in [-90.0, 40.0]:
			var wall_y: float = float(ground.call(_at(edge, FACE_C, a).x, _at(edge, FACE_C, a).y)) + 12.0
			var c := FACE_C
			while c < 198.0 and _height_at(ground, edge, c, a) < wall_y:
				c += 0.5
			if c >= 198.0:
				continue
			var p := _at(edge, c - 0.4, a)
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, wall_y, p.y))
			var modules := 2 if curved else 3
			for m in modules:
				var file := "lamp_curve_module.glb" if curved else "lamp_straight_module.glb"
				if not _put(batches, _mech(file), xf, line * 0.73, m == 1):
					break
				xf = xf * Transform3D(Basis.IDENTITY, Vector3(3.0, 0, -0.35) if curved else Vector3(2.667, 0, 0))
			line += 1


static func _height_at(ground: Callable, edge: Dictionary, c: float, a: float) -> float:
	var p := _at(edge, c, a)
	return ground.call(p.x, p.y)


func _breach_skins(stage_root: Node3D, map: RefCounted) -> void:
	var manifest = null
	if FileAccess.file_exists(_mech("manifest.json")):
		manifest = JSON.parse_string(FileAccess.get_file_as_string(_mech("manifest.json")))
	for plate in map.breach_plates:
		var cover := stage_root.find_child("BreachPlate_%s" % plate["id"], true, false) as StaticBody3D
		if cover == null:
			continue
		var rect: Rect2 = plate["rect"]
		_skin(cover, rect, manifest)


func _skin(cover: StaticBody3D, rect: Rect2, manifest) -> void:
	if not manifest is Dictionary:
		_warn_once("manifest", "dig_mechanical manifest missing, breach covers keep their boxes")
		return
	var key := "breach_assembly_%dx%d" % [int(rect.size.x), int(rect.size.y)]
	if not manifest.get("assemblies", {}).has(key):
		_warn_once(key, "no breach assembly for %s" % key)
		return
	var skin := Node3D.new()
	skin.name = "BreachSkin"
	var box_top := 0.0
	for child in cover.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			box_top = child.shape.size.y * 0.5
	skin.position = Vector3(0, box_top + ASSEMBLY_LIFT, 0)
	for item: Dictionary in manifest["assemblies"][key]["instances"]:
		var parts := _parts(_mech(item["file"]))
		if parts.is_empty() or parts.any(func(part): return part["material"] == null):
			skin.free()
			return
		var rot: Array = item["rotation_degrees"]
		var scale_a: Array = item["scale"]
		var pos: Array = item["position"]
		var basis := Basis.from_euler(Vector3(deg_to_rad(rot[0]), deg_to_rad(rot[1]), deg_to_rad(rot[2])), EULER_ORDER_YXZ)
		basis = basis * Basis.from_scale(Vector3(scale_a[0], scale_a[1], scale_a[2]))
		var xf := Transform3D(basis, Vector3(pos[0], pos[1], pos[2]))
		if item.has("assembly_scale"):
			var whole: Array = item["assembly_scale"]
			xf = Transform3D(Basis.from_scale(Vector3(whole[0], whole[1], whole[2])), Vector3.ZERO) * xf
		for part in parts:
			var view := MeshInstance3D.new()
			view.name = "%s_%s" % [item["name"], part["name"]]
			view.mesh = part["mesh"]
			view.transform = xf * part["local"]
			view.material_override = part["material"]
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if String(item["name"]).begins_with("wedge_"):
				view.set_meta("wedge", true)
			if String(item["file"]) == "breach_tab.glb":
				view.set_instance_shader_parameter("state_tint", MINT)
			skin.add_child(view)
	cover.add_child(skin)
	for child in cover.get_children():
		if child is MeshInstance3D:
			child.visible = false


func _warn_once(key: String, message: String) -> void:
	if not _warnings.has(key):
		_warnings[key] = true
		push_warning("dig_scenery: " + message)


static func _fit_volumes(scenery: Node3D) -> void:
	for label in ["VaultHaze", "ColdAir"]:
		var haze := scenery.find_child(label, true, false) as MeshInstance3D
		if haze != null:
			haze.mesh = PropMeshes.bevel_prop_box(Vector3.ONE * 2)
	for label in ["DustShafts", "LightShafts", "WorkLights", "Headlight", "BucketLight", "GantryLight"]:
		var batch := scenery.find_child(label, true, false) as MultiMeshInstance3D
		if batch == null:
			continue
		var source := batch.multimesh.mesh
		var volume := PropMeshes.bevel_prop_box(Vector3.ONE * 2).duplicate() as ArrayMesh if label.ends_with("Shafts") else _lamp_volume()
		volume.surface_set_material(0, source.surface_get_material(0))
		batch.multimesh.mesh = volume


# The spill shader flattens the upper dome at the equator for upright lamps.
static func _lamp_volume() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(0, -1.08), Vector2(0.65, -0.92), Vector2(1.02, -0.52),
		Vector2(1.1, 0), Vector2(1.02, 0.52), Vector2(0.65, 0.92), Vector2(0, 1.08)]
	for i in 12:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 12.0)
		for j in profile.size() - 1:
			var lo: Vector2 = profile[j]
			var hi: Vector2 = profile[j + 1]
			var p := a * lo.x + Vector3.UP * lo.y
			var q := b * lo.x + Vector3.UP * lo.y
			var r := b * hi.x + Vector3.UP * hi.y
			var s := a * hi.x + Vector3.UP * hi.y
			if j > 0:
				for v in [p, r, q]:
					st.add_vertex(v)
			if j < profile.size() - 2:
				for v in [p, s, r]:
					st.add_vertex(v)
	return st.commit()


func _park_valley_canon(batches: Dictionary, sites: ParkSites, landmark_kind: String) -> void:
	if landmark_kind == "headframe":
		_place_moab_arches(batches, sites)
		_place_copper_benches(batches, sites)
		_place_moab_struts(batches, sites)
		_lay_command_cables(_scenery, sites, [
			[Vector2(-235.0, -320.0), Vector2(-180.0, -240.0), Vector2(-130.0, -140.0), Vector2(-95.0, -30.0),
				Vector2(-75.0, 90.0), Vector2(-42.0, 195.0), Vector2(-12.0, 248.0)],
			[Vector2(175.0, -162.0), Vector2(155.0, -85.0), Vector2(128.0, 15.0), Vector2(100.0, 56.0), Vector2(88.0, 92.0),
				Vector2(76.0, 130.0), Vector2(54.0, 172.0), Vector2(46.0, 210.0), Vector2(18.0, 250.0)],
		])
		_build_pit_waylamps(_scenery, sites)
		_build_pit_swing_frames(_scenery, sites)
		_build_pit_hill3_trace(_scenery, sites)
		_build_pit_secret_clues(_scenery, sites)
	elif landmark_kind == "sinkhole":
		_place_malpais_basalt(sites)
		_build_lamp_string(_scenery, sites)
		_build_command_cables(_scenery, sites, [
			[Vector2(16.0, -345.0), Vector2(68.0, -295.0), Vector2(78.0, -215.0), Vector2(12.0, -168.0),
				Vector2(-32.0, -92.0), Vector2(-6.0, -28.0)],
			[Vector2(-10.0, 18.0), Vector2(-58.0, 95.0), Vector2(-12.0, 148.0), Vector2(62.0, 196.0),
				Vector2(44.0, 272.0), Vector2(12.0, 310.0)],
		])


# Build an additive Fresnel glow volume as an ArrayMesh (avoids SphereMesh in prim_census_test).
static func _halo_sphere_mesh(radius: float, segs := 14, rings := 10) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in range(rings):
		var v0 := float(r) / float(rings) * PI
		var v1 := float(r + 1) / float(rings) * PI
		for s in range(segs):
			var u0 := float(s) / float(segs) * TAU
			var u1 := float(s + 1) / float(segs) * TAU
			var p00 := Vector3(sin(v0) * cos(u0), cos(v0), sin(v0) * sin(u0))
			var p10 := Vector3(sin(v1) * cos(u0), cos(v1), sin(v1) * sin(u0))
			var p11 := Vector3(sin(v1) * cos(u1), cos(v1), sin(v1) * sin(u1))
			var p01 := Vector3(sin(v0) * cos(u1), cos(v0), sin(v0) * sin(u1))
			for pt in [p00, p10, p11, p00, p11, p01]:
				st.set_normal(pt)
				st.add_vertex(pt * radius)
	return st.commit()


# Where the standing lamps of one lip go. The arm (+Z of the model) reaches in over the track unless the kind says so.
static func _lip_lamp_places(kind: String, lip: Vector2, sites: ParkSites) -> Array[Transform3D]:
	# [side of the track, metres further out, size, lean away from the track in degrees, turned outward]
	var posts: Array = {
		"pair": [[-1.0, 0.0, 1.5, 0.0, false], [1.0, 0.0, 1.5, 0.0, false]],
		"leaning": [[-1.0, 0.0, 1.5, 14.0, false]],
		"broken": [[1.0, 0.0, 1.5, 0.0, false]],
		"signal": [[-1.0, 0.0, 1.5, 0.0, false]],
		"twin": [[1.0, 0.0, 1.5, 0.0, false], [1.0, 1.15, 1.15, 0.0, true]],
	}[kind]
	var out: Array[Transform3D] = []
	for post: Array in posts:
		var side: float = post[0]
		var at := lip + Vector2(side * (10.5 + float(post[1])), -1.25)
		var yaw := PI * 0.5 * side * (1.0 if post[4] else -1.0)
		var lean := deg_to_rad(float(post[3]))
		var basis := Basis(Vector3.BACK, -side * lean) * Basis(Vector3.UP, yaw)
		var sink := 0.15 + 0.6 * sin(lean)
		out.append(Transform3D(basis.scaled(Vector3.ONE * float(post[2])), Vector3(at.x, sites.height(at) - sink, at.y)))
	return out


static func _in_own_colours(source: Mesh) -> Mesh:
	var mesh := source.duplicate() as Mesh
	for i in mesh.get_surface_count():
		var material := mesh.surface_get_material(i) as BaseMaterial3D
		if material != null:
			material = material.duplicate()
			material.vertex_color_use_as_albedo = true
			mesh.surface_set_material(i, material)
	return mesh


# The second post of this pair snapped off; its top lies pointing away from the track.
static func _add_lip_stump(scenery: Node3D, at: Vector2, sites: ParkSites) -> void:
	var packed := load(LAMP_STUMP_GLB) as PackedScene
	if packed == null:
		return
	var stump := packed.instantiate() as Node3D
	stump.name = "PitLipStump"
	for part: MeshInstance3D in stump.find_children("*", "MeshInstance3D", true, false):
		part.mesh = _in_own_colours(part.mesh)
	stump.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.5), Vector3(at.x, sites.height(at) - 0.1, at.y))
	scenery.add_child(stump)


# A haulage signal for trucks that no longer come: a mast, a dropped arm, and the lever that worked it.
static func _add_lip_signal(scenery: Node3D, at: Vector2, sites: ParkSites) -> void:
	var kit := IndustrialKit.new()
	var pivot := Vector3(0.0, 6.6, 0.0)
	var along := Vector3(-cos(0.42), -sin(0.42), 0.0)
	IndustrialKit.beam(kit.steel, Vector3(0.0, -0.5, 0.0), Vector3(0.0, 7.4, 0.0), 0.28)
	IndustrialKit.beam(kit.steel, Vector3(1.9, -0.4, 0.0), Vector3(0.1, 4.6, 0.0), 0.12)
	IndustrialKit.beam(kit.steel, Vector3(0.22, 0.6, 0.24), Vector3(0.22, 6.5, 0.24), 0.05)
	IndustrialKit.beam(kit.steel, Vector3(0.22, 0.6, 0.24), Vector3(1.1, 1.3, 0.24), 0.09)
	for part in [[-0.9, 0.7, 0.34], [0.7, 2.1, 0.46], [2.6, 3.3, 0.46]]:
		IndustrialKit.beam(kit.paint, pivot + along * float(part[0]) + Vector3.FORWARD * 0.3, pivot + along * float(part[1]) + Vector3.FORWARD * 0.3, float(part[2]))
	IndustrialKit.beam(kit.steel, pivot + along * 2.1 + Vector3.FORWARD * 0.3, pivot + along * 2.6 + Vector3.FORWARD * 0.3, 0.44)
	kit.mount(scenery, "PitLipSignal", "wind", Vector3(at.x, sites.height(at), at.y))


# Every lip flagged with `lip_lamps` has mine lamps of the kind it names, so no two drops look alike from above;
# a scaled housing from the same kit crowns the headframe with a steady red lamp.
func _build_pit_waylamps(scenery: Node3D, sites: ParkSites) -> void:
	var places: Array[Transform3D] = []
	for row: Dictionary in sites.map.park.get("park_rows", []):
		if not row.has("lip_lamps"):
			continue
		var lip := Vector2(float(row.at[0]), float(row.at[1]) - float(row.size[0]) * 0.5)
		places.append_array(_lip_lamp_places(String(row.lip_lamps), lip, sites))
		if row.lip_lamps == "broken":
			_add_lip_stump(scenery, lip + Vector2(-10.5, -1.25), sites)
		elif row.lip_lamps == "signal":
			_add_lip_signal(scenery, lip + Vector2(10.5, -1.25), sites)
	var base_mesh: Mesh = null
	var lamp_mesh: Mesh = null
	var lamp_local := Transform3D(Basis.IDENTITY, Vector3(0.0, 3.05, 1.04))
	if ResourceLoader.exists(MINE_LAMP_GLB):
		var packed := load(MINE_LAMP_GLB) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			var b_node := inst.find_child("Base", true, false) as MeshInstance3D
			var l_node := inst.find_child("Lamp", true, false) as MeshInstance3D
			if b_node != null and b_node.mesh != null:
				base_mesh = _in_own_colours(b_node.mesh)
			if l_node != null and l_node.mesh != null:
				lamp_mesh = l_node.mesh
				lamp_local = RecipeProps.relative_transform(l_node, inst)
			inst.free()
	var halo_mesh := _halo_sphere_mesh(1.35, 12, 8)
	if not places.is_empty() and base_mesh != null and lamp_mesh != null:
		var warm_core := StandardMaterial3D.new()
		warm_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		warm_core.albedo_color = Color(1.0, 0.88, 0.56)

		var warm_halo := ShaderMaterial.new()
		warm_halo.shader = LAMP_HALO_SHADER
		warm_halo.set_shader_parameter("glow_color", Color(1.0, 0.66, 0.22))
		warm_halo.set_shader_parameter("intensity", 0.95)
		warm_halo.set_shader_parameter("sharpness", 4.6)

		var posts := MultiMesh.new()
		var bulbs := MultiMesh.new()
		var halos := MultiMesh.new()
		for mm in [posts, bulbs, halos]:
			mm.transform_format = MultiMesh.TRANSFORM_3D
		bulbs.use_custom_data = true
		posts.mesh = base_mesh
		posts.instance_count = places.size()
		bulbs.mesh = lamp_mesh
		bulbs.instance_count = places.size()
		halos.mesh = halo_mesh
		halos.instance_count = places.size()

		for idx in places.size():
			var bulb_xf := places[idx] * lamp_local
			posts.set_instance_transform(idx, places[idx])
			bulbs.set_instance_transform(idx, bulb_xf)
			bulbs.set_instance_custom_data(idx, Color(0.0, float(idx) * 0.37, 0.0, 1.0))
			halos.set_instance_transform(idx, Transform3D(Basis.IDENTITY, bulb_xf.origin))
			if _fx != null:
				_fx.lamp_centres.append(bulb_xf.origin)

		var bulb_mat: Material = _fx.lamp_material("glass", warm_core) if _fx != null and _fx.available else warm_core
		if bulb_mat is ShaderMaterial:
			var warm_bulb := (bulb_mat as ShaderMaterial).duplicate() as ShaderMaterial
			warm_bulb.set_shader_parameter("lens_color", Color(1.0, 0.90, 0.58))
			warm_bulb.set_shader_parameter("lens_emission", 2.4)
			bulb_mat = warm_bulb
		for spec in [
			["PitLipPosts", posts, null],
			["PitLipBulbs", bulbs, bulb_mat],
			["PitLipHalos", halos, warm_halo],
		]:
			var mmi := MultiMeshInstance3D.new()
			mmi.name = spec[0]
			mmi.multimesh = spec[1]
			if spec[0] == "PitLipPosts" and AppShell.headless():
				mmi.set_meta("placements", places)
			if spec[2] != null:
				mmi.material_override = spec[2]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			scenery.add_child(mmi)
			if spec[0] == "PitLipBulbs" and _fx != null and _fx.available:
				_fx.lamp_views.append(mmi)

	var st: Array = sites.map.park.get("landmark", {}).get("sight_top", [])
	if st.size() >= 3:
		var top := Vector3(float(st[0]), float(st[1]) + 2.8, float(st[2]))
		if base_mesh != null:
			var housing := MeshInstance3D.new()
			housing.name = "HeadframeLampHousing"
			housing.mesh = base_mesh
			housing.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.45), Vector3(float(st[0]), float(st[1]) - 0.4, float(st[2]) - 1.5))
			housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			scenery.add_child(housing)
		var red_core := MeshInstance3D.new()
		red_core.name = "HeadframeRedLamp"
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(1.0, 0.24, 0.16)
		core_mat.disable_fog = true
		if lamp_mesh != null:
			red_core.mesh = lamp_mesh
			red_core.scale = Vector3.ONE * 8.5
		else:
			var fallback_box := BoxMesh.new()
			fallback_box.size = Vector3.ONE * 3.0
			red_core.mesh = fallback_box
		red_core.material_override = core_mat
		red_core.position = top
		red_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scenery.add_child(red_core)

		var red_halo := MeshInstance3D.new()
		red_halo.name = "HeadframeRedHalo"
		var h_mesh := _halo_sphere_mesh(11.5, 14, 10)
		var h_mat := ShaderMaterial.new()
		h_mat.shader = LAMP_HALO_SHADER
		h_mat.set_shader_parameter("glow_color", Color(1.0, 0.18, 0.12))
		h_mat.set_shader_parameter("intensity", 1.25)
		h_mat.set_shader_parameter("sharpness", 3.0)
		red_halo.mesh = h_mesh
		red_halo.material_override = h_mat
		red_halo.position = top
		red_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scenery.add_child(red_halo)


# Three kit-built mine gantry swing frames along the east cable run so an open bench offers
# solid overhead beams to grapple-swing under at 20+ m/s. Colliders sit on stage_root so
# DigScenery itself stays collision-free (park_world_scenery_test).
func _build_pit_swing_frames(scenery: Node3D, sites: ParkSites) -> void:
	var timber_path := "res://assets/models/world_two/sink_room_timber.glb"
	var brace_path := "res://assets/models/world_two/sink_shoring_set.glb"
	if not ResourceLoader.exists(timber_path):
		return
	var timber_scene := load(timber_path) as PackedScene
	if timber_scene == null:
		return
	var brace_scene := load(brace_path) as PackedScene if ResourceLoader.exists(brace_path) else null
	var apply_vc := func(node: Node3D) -> void:
		for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if m.mesh == null:
				continue
			var dup := m.mesh.duplicate() as Mesh
			for s_i in dup.get_surface_count():
				var sm := dup.surface_get_material(s_i)
				if sm is BaseMaterial3D:
					var cp := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
					cp.vertex_color_use_as_albedo = true
					dup.surface_set_material(s_i, cp)
			m.mesh = dup

	var frames := [
		{"name": "swing_rim_to_chute", "at": Vector2(139.5, -181.5), "yaw_deg": 39.0, "height_m": 19.0, "span_half": 11.5},
		{"name": "swing_ore_chutes", "at": Vector2(191.5, -70.5), "yaw_deg": 24.5, "height_m": 19.0, "span_half": 11.5},
		{"name": "swing_floor_approach", "at": Vector2(98.0, 108.1), "yaw_deg": 153.5, "height_m": 19.0, "span_half": 11.5},
	]
	var stage_root := scenery.get_parent() as Node3D
	var col_holder := stage_root.get_node_or_null("PitSwingFrames") as Node3D if stage_root != null else null
	if col_holder == null and stage_root != null:
		col_holder = Node3D.new()
		col_holder.name = "PitSwingFrames"
		stage_root.add_child(col_holder)
	var vis_holder := Node3D.new()
	vis_holder.name = "PitSwingGantries"
	scenery.add_child(vis_holder)

	var marker_mat := StandardMaterial3D.new()
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_mat.albedo_color = Color(1.0, 0.78, 0.34)
	var marker_mesh: Mesh = null
	if ResourceLoader.exists(MINE_LAMP_GLB):
		var lp := load(MINE_LAMP_GLB) as PackedScene
		if lp != null:
			var l_inst := lp.instantiate() as Node3D
			var l_node := l_inst.find_child("Lamp", true, false) as MeshInstance3D
			if l_node != null and l_node.mesh != null:
				marker_mesh = l_node.mesh
			l_inst.free()

	for spec: Dictionary in frames:
		var at: Vector2 = spec["at"]
		var gy: float = sites.height(at)
		var h: float = float(spec["height_m"])
		var half: float = float(spec["span_half"])
		var yaw := deg_to_rad(float(spec["yaw_deg"]))
		var basis := Basis(Vector3.UP, yaw)
		var base_pos := Vector3(at.x, gy, at.y)
		var g_vis := Node3D.new()
		g_vis.name = String(spec["name"])
		g_vis.transform = Transform3D(basis, base_pos)
		vis_holder.add_child(g_vis)
		for side: float in [-1.0, 1.0]:
			var post := timber_scene.instantiate() as Node3D
			apply_vc.call(post)
			post.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1.15, (h + 1.5) / 18.0, 1.15)), Vector3(side * half, -0.5, 0.0))
			g_vis.add_child(post)
			if brace_scene != null:
				var brace := brace_scene.instantiate() as Node3D
				apply_vc.call(brace)
				brace.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(0.55, 0.65, 1.15)), Vector3(side * (half - 2.3), h - 4.4, 0.0))
				g_vis.add_child(brace)
		var beam := timber_scene.instantiate() as Node3D
		apply_vc.call(beam)
		var beam_len := (half + 1.5) * 2.0
		beam.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5).scaled(Vector3(1.25, beam_len / 18.0, 1.25)), Vector3(half + 1.5, h, 0.0))
		g_vis.add_child(beam)
		if marker_mesh != null:
			var beacon := MeshInstance3D.new()
			beacon.mesh = marker_mesh
			beacon.material_override = marker_mat
			beacon.scale = Vector3.ONE * 3.0
			beacon.position = Vector3(0.0, h - 1.55, 0.0)
			beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_vis.add_child(beacon)
		if col_holder != null and col_holder.get_node_or_null(String(spec["name"])) == null:
			var body := StaticBody3D.new()
			body.name = String(spec["name"])
			body.collision_layer = 1
			body.transform = Transform3D(basis, base_pos)
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(beam_len, 2.3, 2.3)
			cs.shape = bx
			cs.position = Vector3(0.0, h, 0.0)
			body.add_child(cs)
			col_holder.add_child(body)


# One deep compacted ball track on the steep half of the third hill only (z = -104.5..-82.0).
# Reads at speed without words: someone slammed the third lip and rode out faster.
func _build_pit_hill3_trace(scenery: Node3D, sites: ParkSites) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_start := -104.5
	var z_end := -82.0
	var steps := 24
	var offsets: Array[float] = [-2.3, -1.35, -0.7, 0.0, 0.7, 1.35, 2.3]
	var lifts: Array[float] = [0.02, 0.34, 0.14, 0.07, 0.14, 0.34, 0.02]
	var cols: Array[Color] = [
		Color(0.38, 0.24, 0.15, 0.0),
		Color(0.56, 0.34, 0.20, 0.92),
		Color(0.24, 0.16, 0.11, 0.95),
		Color(0.14, 0.10, 0.08, 0.98),
		Color(0.24, 0.16, 0.11, 0.95),
		Color(0.56, 0.34, 0.20, 0.92),
		Color(0.38, 0.24, 0.15, 0.0),
	]
	var prev := -1
	var cursor := 0
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var z := lerpf(z_start, z_end, t)
		var cx := 0.35 + sin(t * PI) * 0.45
		var end_fade := smoothstep(0.0, 0.09, t) * smoothstep(0.0, 0.14, 1.0 - t)
		var impact_flare := 1.0 + 0.55 * exp(-pow((t - 0.08) / 0.07, 2.0))
		var first := cursor
		cursor += offsets.size()
		for j in offsets.size():
			var px: float = cx + offsets[j] * impact_flare
			var py: float = sites.height(Vector2(px, z)) + lifts[j] * end_fade
			var c: Color = cols[j]
			c.a *= end_fade
			st.set_color(c)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(j) / float(offsets.size() - 1), t * 6.0))
			st.add_vertex(Vector3(px, py, z))
		if prev >= 0:
			for j in range(offsets.size() - 1):
				for idx in [prev + j, first + j, first + j + 1, prev + j, first + j + 1, prev + j + 1]:
					st.add_index(idx)
		prev = first
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.94
	var trace := MeshInstance3D.new()
	trace.name = "PitHill3Trace"
	trace.mesh = st.commit()
	trace.material_override = mat
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trace.visibility_range_end = 420.0
	scenery.add_child(trace)


# Speed-readable visual clues for the Pit's three secrets:
# 1) wet mineral streak left of lip 4 behind the shored brow (-138, -12),
# 2) warm radio wink behind the ore bins (236, -98),
# 3) cart tracks running straight into solid rock with an overhead mine lamp at barge_apron (-336, 248).
func _build_pit_secret_clues(scenery: Node3D, sites: ParkSites) -> void:
	var holder := Node3D.new()
	holder.name = "PitSecretClues"
	scenery.add_child(holder)

	# 1. Wet seam puddle + runoff strip hugging the bench floor right outside the shored brow.
	var seep_st := SurfaceTool.new()
	seep_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seep_pts := 12
	var seep_prev := -1
	for i in range(seep_pts + 1):
		var t := float(i) / float(seep_pts)
		var sx := lerpf(-138.0, -118.0, t)
		var w := lerpf(3.2, 1.2, t)
		var alpha := smoothstep(0.0, 0.12, t) * smoothstep(0.0, 0.25, 1.0 - t) * 0.78
		var sz_base := -12.0 + sin(t * PI * 2.0) * 0.65
		var first := i * 3
		for j in 3:
			var sz := sz_base + (float(j) - 1.0) * w
			var sy := sites.height(Vector2(sx, sz)) + 0.09
			var col := Color(0.06, 0.13, 0.16, alpha if j == 1 else 0.0)
			seep_st.set_color(col)
			seep_st.set_normal(Vector3.UP)
			seep_st.add_vertex(Vector3(sx, sy, sz))
		if seep_prev >= 0:
			for j in 2:
				for idx in [seep_prev + j, first + j, first + j + 1, seep_prev + j, first + j + 1, seep_prev + j + 1]:
					seep_st.add_index(idx)
		seep_prev = first
	var seep := MeshInstance3D.new()
	seep.name = "PitSeepStreak"
	var s_mat := StandardMaterial3D.new()
	s_mat.vertex_color_use_as_albedo = true
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	s_mat.roughness = 0.16
	s_mat.metallic = 0.18
	seep.mesh = seep_st.commit()
	seep.material_override = s_mat
	seep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(seep)

	# 2. Small steady amber wireless lantern behind the ore bins (uses modelled Lamp mesh).
	var radio_at := Vector2(236.0, -98.0)
	var radio_gy := sites.height(radio_at)
	if ResourceLoader.exists(MINE_LAMP_GLB):
		var rlp := load(MINE_LAMP_GLB) as PackedScene
		if rlp != null:
			var r_inst := rlp.instantiate() as Node3D
			var r_node := r_inst.find_child("Lamp", true, false) as MeshInstance3D
			if r_node != null and r_node.mesh != null:
				var radio := MeshInstance3D.new()
				radio.name = "PitRadioClue"
				var r_mat := StandardMaterial3D.new()
				r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				r_mat.albedo_color = Color(1.0, 0.72, 0.28)
				radio.mesh = r_node.mesh
				radio.material_override = r_mat
				radio.scale = Vector3.ONE * 2.6
				radio.position = Vector3(radio_at.x, radio_gy + 5.2, radio_at.y)
				radio.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(radio)
			r_inst.free()

	# 3. Off-book adit cart tracks running straight into the rock wall at barge_apron (-336, 248).
	var track_st := SurfaceTool.new()
	track_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.24, 0.21, 0.19)
	iron.metallic = 0.65
	iron.roughness = 0.55
	var rail_box := BoxMesh.new()
	rail_box.size = Vector3(28.0, 0.24, 0.24)
	var tie_box := BoxMesh.new()
	tie_box.size = Vector3(0.35, 0.14, 2.5)
	var adit_z := 248.0
	var adit_x_mid := -334.0
	var adit_y := sites.height(Vector2(adit_x_mid, adit_z))
	for dz: float in [-0.82, 0.82]:
		track_st.append_from(rail_box, 0, Transform3D(Basis.IDENTITY, Vector3(adit_x_mid, adit_y + 0.18, adit_z + dz)))
	for k in range(14):
		var tx := adit_x_mid - 13.0 + float(k) * 2.0
		track_st.append_from(tie_box, 0, Transform3D(Basis.IDENTITY, Vector3(tx, adit_y + 0.08, adit_z)))
	var tracks := MeshInstance3D.new()
	tracks.name = "PitAditTracks"
	tracks.mesh = track_st.commit()
	tracks.material_override = iron
	tracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(tracks)
	if ResourceLoader.exists(MINE_LAMP_GLB):
		var packed := load(MINE_LAMP_GLB) as PackedScene
		if packed != null:
			var lamp := packed.instantiate() as Node3D
			lamp.name = "PitAditLamp"
			var l_at := Vector2(-328.0, 244.0)
			lamp.transform = Transform3D(Basis(Vector3.UP, -PI * 0.25).scaled(Vector3.ONE * 1.6), Vector3(l_at.x, sites.height(l_at) - 0.15, l_at.y))
			for m: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(lamp)


# The ridge hides the relay until the rider has already turned. A quarry hoist
# carries its coil over the high bank. The downhill chute stays open on the right.
func _build_bank_hoist(scenery: Node3D, sites: ParkSites, cartway: Dictionary) -> void:
	var foot: Vector2 = cartway.foot
	if not sites.clear(foot, 1.0):
		return
	var hoist := MeshInstance3D.new()
	hoist.name = "RidgeHoist"
	var rig := RidgeHoist.new()
	hoist.mesh = PropMeshes.cached_mesh("ridge_hoist", rig.build)
	hoist.position = Vector3(foot.x, sites.height(foot) - 0.45, foot.y)
	hoist.rotation.y = deg_to_rad(cartway.yaw_deg)
	scenery.add_child(hoist)
	GraphicsPreset.register_scenery(hoist)
	_bank_ruts(scenery, sites, cartway.bends)


# Wheel wear follows the cut between the two basalt piers, then fades on the bench.
func _bank_ruts(scenery: Node3D, sites: ParkSites, bends: Array) -> void:
	var path := Curve3D.new()
	for i in bends.size():
		var tangent: Vector3 = (bends[mini(i + 1, bends.size() - 1)] - bends[maxi(0, i - 1)]) / 6.0
		path.add_point(bends[i], -tangent, tangent)
	path.bake_interval = 0.5
	var length := path.get_baked_length()
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cursor := 0
	for side in [-1.0, 1.0]:
		var previous := -1
		for sample in range(ceili(length) + 1):
			var d := minf(float(sample), length)
			var mid := path.sample_baked(d)
			var along := (path.sample_baked(minf(d + 0.5, length)) - path.sample_baked(maxf(0.0, d - 0.5))).normalized()
			var normal := along.cross(Vector3.UP).normalized()
			var fade := smoothstep(0.0, 13.0, d) * smoothstep(0.0, 18.0, length - d)
			var rubbed := fade * (0.39 + 0.13 * sin(d * 0.57 + side) + 0.1 * cos(d * 1.39 + 2.0 * side) + 0.08 * cos(d * 2.69))
			var first := cursor
			cursor += 5
			for band in range(5):
				var shift: float = float(side) * (1.28 + 0.14 * sin(d * 0.32)) + [-0.87, -0.43, -0.08, 0.31, 0.74][band]
				var point := mid + normal * shift
				var p := Vector2(point.x, point.z)
				point.y += sites.height(p)
				var tint := Color("eab271") if band != 2 else Color("bd8151")
				tint.a = rubbed * [0.0, 0.86, 0.55, 1.0, 0.0][band]
				mesh.set_color(tint)
				mesh.set_normal(Vector3.UP)
				mesh.set_uv(p / 9.0)
				mesh.add_vertex(point)
			if previous >= 0:
				for j in 4:
					for vertex in [previous + j, first + j, first + j + 1, previous + j, first + j + 1, previous + j + 1]:
						mesh.add_index(vertex)
			previous = first
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = load("res://assets/textures/pbr/nb3_w2_cinder_slag_albedo.png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# Keep the polished ore dust distinct where the cliff shadows the bench.
	mat.emission_enabled = true
	mat.emission = Color("946236")
	mat.emission_texture = mat.albedo_texture
	var view := MeshInstance3D.new()
	view.name = "RidgeCartWear"
	view.mesh = mesh.commit()
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scenery.add_child(view)
	GraphicsPreset.register_scenery(view)


class RidgeHoist extends RefCounted:
	enum {IRON, PAINT, BRASS, TRIM, COIL}
	var layers: Array[SurfaceTool] = []

	func build() -> ArrayMesh:
		var finishes := [
			PropMeshes.weathered_material(Palette.CHARCOAL, 0.74, 0.35, 0.0, "hoist_iron"),
			PropMeshes.weathered_material(Color("48827e"), 0.68, 0.25, 0.10, "hoist_enamel"),
			PropMeshes.weathered_material(Color("de8b47"), 0.64, 0.36, 0.14, "hoist_brass"),
			PropMeshes.weathered_material(Color("f7d693"), 0.77, 0.2, 0.36, "hoist_trim"),
			PropMeshes.weathered_material(Palette.ARC, 0.82, 0.1, 1.5, "hoist_coil", false),
		]
		for finish in finishes:
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface.set_material(finish)
			layers.append(surface)
		# Flared feet, X braces, a counterweight and a stayed boom.
		for side in [-1.0, 1.0]:
			var x: float = side * 1.5
			box(IRON, Vector3(x, 0.50, 0), Vector3(1.42, 1.55, 2.55))
			box(TRIM, Vector3(x, 1.18, 0), Vector3(1.52, 0.28, 2.65))
			for face in [-0.77, 0.77]:
				beam(PAINT, Vector3(x, 1.1, face), Vector3(side * 0.74, 6.38, face), 0.58, 0.52)
				beam(BRASS, Vector3(x, 1.6, face), Vector3(-side * 0.95, 5.96, face), 0.19, 0.26)
			beam(IRON, Vector3(-2.55, 6.41, side * 0.47), Vector3(0, 9.84, side * 0.47), 0.16, 0.16)
			beam(IRON, Vector3(0, 9.84, side * 0.47), Vector3(6.52, 8.0, side * 0.47), 0.14, 0.14)
		box(IRON, Vector3(0, 5.97, 0), Vector3(3.55, 0.56, 2.5))
		box(BRASS, Vector3(0, 7.9, 0), Vector3(0.63, 4.42, 1.22))
		box(PAINT, Vector3(-2.25, 5.8, 0), Vector3(1.4, 1.64, 2.1))
		beam(BRASS, Vector3(-3.05, 6.42, 0), Vector3(6.94, 8.08, 0), 0.89, 1.52)
		beam(TRIM, Vector3(-3.03, 6.86, 0), Vector3(6.95, 8.52, 0), 0.18, 1.62)
		var pulley := PropMeshes.sluice_wheel()
		for side in [-1.0, 1.0]:
			var front := Basis(Vector3.RIGHT, side * PI * 0.5)
			layers[TRIM].append_from(pulley, 0, Transform3D(front, Vector3(0, 6.6, side * 1.32)))
			layers[IRON].append_from(pulley, 0, Transform3D(front.scaled(Vector3.ONE * 0.67), Vector3(6.35, 8.08, side * 0.86)))
			box(IRON, Vector3(6.05 + side * 0.56, 7.11, 0), Vector3(0.13, 2.15, 0.13))
		var ring := PropMeshes.relay_beacon_collar()
		box(IRON, Vector3(6.05, 5.4, 0), Vector3(1.75, 1.87, 1.75))
		for i in 5:
			var metal := i == 0 or i == 4
			var scale := 0.94 if metal else 0.85
			var at := Vector3(6.05, 4.49 + float(i) * 0.455, 0)
			layers[BRASS if metal else COIL].append_from(ring, 0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale), at))
		var mesh := ArrayMesh.new()
		for layer in layers:
			layer.commit(mesh)
		return mesh

	func box(slot: int, at: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
		layers[slot].append_from(PropMeshes.bevel_prop_box(size), 0, Transform3D(basis, at))

	func beam(slot: int, start: Vector3, end: Vector3, width: float, depth: float) -> void:
		var axis := end - start
		box(slot, (start + end) * 0.5, Vector3(width, axis.length(), depth), Basis(Quaternion(Vector3.UP, axis.normalized())))


static func moab_arch_specs() -> Array:
	# Old timbered underground workings uncovered by the open pit bench cut at (-315, -455) and (115, -250).
	# The former third sandstone arch at (265, -245) is dropped (nothing lands there).
	return [
		{"at": Vector2(-315.0, -455.0), "yaw": deg_to_rad(45.0), "scale": 1.0},
		{"at": Vector2(115.0, -250.0), "yaw": deg_to_rad(-22.0), "scale": 1.0},
	]


static func moab_arch_transform(spec: Dictionary, sites: ParkSites) -> Transform3D:
	var at: Vector2 = spec["at"]
	var yaw: float = spec["yaw"]
	var s: float = spec["scale"]
	var basis := Basis(Vector3.UP, yaw)
	var min_y: float = sites.height(at)
	for lx: float in [-18.0, -12.0, -6.5, 6.5, 12.0, 18.0]:
		for lz: float in [-4.5, 0.0, 4.5]:
			var off := basis * Vector3(lx * s, 0.0, lz * s)
			min_y = minf(min_y, sites.height(at + Vector2(off.x, off.z)))
	# Roots reach -6.0 m in old_workings.glb, so seat the drift floor cleanly on the slope.
	var y: float = sites.height(at) - 0.12
	if y - 6.0 > min_y - 0.3:
		y = min_y + 5.7
	return Transform3D(basis.scaled(Vector3.ONE * s), Vector3(at.x, y, at.y))


func _place_moab_arches(batches: Dictionary, sites: ParkSites) -> void:
	var workings_path := "res://assets/models/park/old_workings.glb"
	for spec in moab_arch_specs():
		var at: Vector2 = spec["at"]
		if not sites.clear(at, 0.0):
			continue
		_put(batches, workings_path, moab_arch_transform(spec, sites))


func _place_copper_benches(batches: Dictionary, sites: ParkSites) -> void:
	var face_path := _stone("copper_vein_face.glb")
	# Keep only the recessed sump west wall panel; standalone bench slabs read as masonry walls.
	var benches := [
		# The sump's west wall is straight. Sample the toe, then recess the panel
		# behind it with the patinated (+Z) face looking into the wash.
		{"center": Vector2(-150.0, 140.0), "r": 0.0, "angles": [0.0], "scale": 1.75, "inset": 1.5},
	]
	for b in benches:
		var c: Vector2 = b["center"]
		var r: float = b["r"]
		var s: float = b["scale"]
		for deg in b["angles"]:
			var rad := deg_to_rad(float(deg))
			var dir := Vector2(cos(rad), sin(rad))
			var at := c + dir * r
			if not sites.clear(at, 0.0):
				continue
			var inward := -dir
			var yaw := ParkSites.yaw_toward(inward)
			var y: float = sites.height(at) - 0.6 * s
			at -= dir * float(b.get("inset", 0.0))
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(at.x, y, at.y))
			_put(batches, face_path, xf)


func _place_moab_struts(batches: Dictionary, sites: ParkSites) -> void:
	var strut_path := _mech("timber_rock_strut.glb")
	var specs := [
		{"at": Vector2(-360.0, -345.0), "yaw": deg_to_rad(32.0), "scale": 1.3},
		{"at": Vector2(-35.0, -295.0), "yaw": deg_to_rad(8.0), "scale": 1.25},
		{"at": Vector2(265.0, -205.0), "yaw": deg_to_rad(-38.0), "scale": 1.25},
		{"at": Vector2(355.0, -10.0), "yaw": deg_to_rad(-72.0), "scale": 1.25},
		{"at": Vector2(-345.0, 145.0), "yaw": deg_to_rad(78.0), "scale": 1.25},
		{"at": Vector2(265.0, 240.0), "yaw": deg_to_rad(-118.0), "scale": 1.2},
		{"at": Vector2(-165.0, 315.0), "yaw": deg_to_rad(142.0), "scale": 1.2},
		{"at": Vector2(135.0, 315.0), "yaw": deg_to_rad(-148.0), "scale": 1.2},
	]
	for spec in specs:
		var at: Vector2 = spec["at"]
		if not sites.clear(at, 0.0):
			continue
		var s: float = spec["scale"]
		var y: float = sites.height(at) - 0.15 * s
		var xf := Transform3D(Basis(Vector3.UP, float(spec["yaw"])).scaled(Vector3.ONE * s), Vector3(at.x, y, at.y))
		_put(batches, strut_path, xf)


const BASALT_COLUMN_DIR := "res://assets/models/park/"
const BASALT_COLUMN_BOUNDS := {
	"wall_a": {"size": Vector3(32.33, 11.47, 9.65), "offset": Vector3(0.17, 3.74, -0.94)},
	"wall_b": {"size": Vector3(39.37, 12.68, 11.83), "offset": Vector3(-0.17, 4.34, -1.24)},
	"wall_c": {"size": Vector3(31.65, 10.87, 9.09), "offset": Vector3(-0.08, 3.44, -0.66)},
	"corner_a": {"size": Vector3(34.50, 11.85, 13.39), "offset": Vector3(-0.04, 3.93, -2.57)},
	"end_a": {"size": Vector3(24.17, 11.17, 8.68), "offset": Vector3(-0.15, 3.59, -0.51)},
	"end_b": {"size": Vector3(29.39, 11.75, 10.16), "offset": Vector3(-0.05, 3.88, -1.05)},
}


static func malpais_basalt_specs() -> Array:
	# 22 packed columnar basalt wall/corner/end sections arranged in 7 cohesive lava-flow stands
	# (drop_west, drop_east, bend_mouth, west_outer, lower_bend_west, lower_bend_east, tube_exit).
	# Every stand leans one way with the cooling flow, faces its stepped front (+Z local) toward the road,
	# and clears every driving line, corkscrew hill, mouth, great-room landing, curved catch wall, lift, zip, and crosscut.
	return [
		# Stand A (3): skylight drop west cliff face, facing east toward spawn channel, leaning SE
		{"stand": "drop_west", "kind": "end_a", "at": Vector2(-262.0, -578.0), "yaw": 1.24, "scale": 1.0,
			"lean_axis": Vector3(0.62, 0.0, -0.78), "lean_rad": 0.08,
			"fallen": [[Vector2(4.2, 1.5), 0.7, "fallen_a"], [Vector2(5.1, -3.6), 2.1, "fallen_c"]]},
		{"stand": "drop_west", "kind": "wall_b", "at": Vector2(-249.0, -552.0), "yaw": 1.20, "scale": 1.0,
			"lean_axis": Vector3(0.62, 0.0, -0.78), "lean_rad": 0.08,
			"fallen": [[Vector2(4.6, 2.2), 1.4, "fallen_b"], [Vector2(4.8, -5.0), 0.3, "fallen_a"]]},
		{"stand": "drop_west", "kind": "wall_a", "at": Vector2(-239.0, -526.0), "yaw": 1.26, "scale": 1.0,
			"lean_axis": Vector3(0.62, 0.0, -0.78), "lean_rad": 0.08,
			"fallen": [[Vector2(4.4, -1.2), 2.6, "fallen_c"]]},
		# Stand B (3): skylight drop east shoulder, facing west across the channel, matching SE lean
		{"stand": "drop_east", "kind": "wall_c", "at": Vector2(-144.0, -562.0), "yaw": -1.48, "scale": 1.0,
			"lean_axis": Vector3(0.62, 0.0, -0.78), "lean_rad": 0.08,
			"fallen": [[Vector2(-4.5, 1.2), 1.1, "fallen_b"]]},
		{"stand": "drop_east", "kind": "wall_b", "at": Vector2(-141.0, -534.0), "yaw": -1.62, "scale": 1.0,
			"lean_axis": Vector3(0.62, 0.0, -0.78), "lean_rad": 0.08,
			"fallen": [[Vector2(-4.8, -2.5), 0.5, "fallen_a"], [Vector2(-4.4, 4.1), 2.3, "fallen_c"]]},
		{"stand": "drop_east", "kind": "end_b", "at": Vector2(-146.0, -506.0), "yaw": -1.80, "scale": 1.0,
			"lean_axis": Vector3(0.62, 0.0, -0.78), "lean_rad": 0.08,
			"fallen": [[Vector2(-4.2, 2.0), 1.9, "fallen_c"]]},
		# Stand C (3): lamp road north bend toward mouth (strictly x < -45, z < -385), facing south
		{"stand": "bend_mouth", "kind": "end_a", "at": Vector2(-146.0, -393.0), "yaw": 0.05, "scale": 1.0,
			"lean_axis": Vector3(0.0, 0.0, -1.0), "lean_rad": 0.07,
			"fallen": [[Vector2(1.0, 4.5), 0.9, "fallen_a"]]},
		{"stand": "bend_mouth", "kind": "wall_b", "at": Vector2(-118.0, -392.0), "yaw": -0.06, "scale": 1.0,
			"lean_axis": Vector3(0.0, 0.0, -1.0), "lean_rad": 0.07,
			"fallen": [[Vector2(-3.2, 4.6), 1.7, "fallen_b"], [Vector2(4.0, 4.4), 0.2, "fallen_c"]]},
		{"stand": "bend_mouth", "kind": "wall_c", "at": Vector2(-86.0, -394.0), "yaw": -0.14, "scale": 1.0,
			"lean_axis": Vector3(0.0, 0.0, -1.0), "lean_rad": 0.07,
			"fallen": [[Vector2(0.4, 4.3), 2.4, "fallen_c"]]},
		# Stand D (3): west outer rock flank (clear of great room landing x -45..62, z -96..75 & west_gallery)
		{"stand": "west_outer", "kind": "wall_b", "at": Vector2(-118.0, -22.0), "yaw": 1.48, "scale": 1.0,
			"lean_axis": Vector3(1.0, 0.0, 0.0), "lean_rad": 0.06,
			"fallen": [[Vector2(4.6, 1.0), 0.6, "fallen_b"]]},
		{"stand": "west_outer", "kind": "corner_a", "at": Vector2(-110.0, 6.0), "yaw": 0.92, "scale": 1.0,
			"lean_axis": Vector3(1.0, 0.0, 0.0), "lean_rad": 0.06,
			"fallen": [[Vector2(5.2, 3.0), 1.8, "fallen_a"]]},
		{"stand": "west_outer", "kind": "end_a", "at": Vector2(-118.0, 28.0), "yaw": 1.54, "scale": 1.0,
			"lean_axis": Vector3(1.0, 0.0, 0.0), "lean_rad": 0.06,
			"fallen": [[Vector2(4.2, -1.4), 2.2, "fallen_c"]]},
		# Stand E (3): lower bend west outer wall (clear of main_tube_lower & crosscut_drift)
		{"stand": "lower_bend_west", "kind": "wall_a", "at": Vector2(-114.0, 62.0), "yaw": 1.65, "scale": 1.0,
			"lean_axis": Vector3(0.92, 0.0, 0.39), "lean_rad": 0.07,
			"fallen": [[Vector2(4.5, 0.8), 1.2, "fallen_a"]]},
		{"stand": "lower_bend_west", "kind": "wall_b", "at": Vector2(-111.0, 90.0), "yaw": 1.45, "scale": 1.0,
			"lean_axis": Vector3(0.92, 0.0, 0.39), "lean_rad": 0.07,
			"fallen": [[Vector2(4.8, -2.2), 2.5, "fallen_b"]]},
		{"stand": "lower_bend_west", "kind": "end_b", "at": Vector2(-107.0, 118.0), "yaw": 1.32, "scale": 1.0,
			"lean_axis": Vector3(0.92, 0.0, 0.39), "lean_rad": 0.07,
			"fallen": [[Vector2(4.2, 1.4), 0.4, "fallen_c"]]},
		# Stand F (3): lower bend east outer wall (clear of main_tube_lower_8/9, lift, and zip corridor)
		{"stand": "lower_bend_east", "kind": "wall_a", "at": Vector2(112.0, 184.0), "yaw": -1.52, "scale": 1.0,
			"lean_axis": Vector3(0.92, 0.0, 0.39), "lean_rad": 0.07,
			"fallen": [[Vector2(-4.5, 1.2), 1.6, "fallen_a"]]},
		{"stand": "lower_bend_east", "kind": "wall_b", "at": Vector2(115.0, 212.0), "yaw": -1.60, "scale": 1.0,
			"lean_axis": Vector3(0.92, 0.0, 0.39), "lean_rad": 0.07,
			"fallen": [[Vector2(-4.8, -1.6), 0.8, "fallen_b"]]},
		{"stand": "lower_bend_east", "kind": "end_a", "at": Vector2(110.0, 238.0), "yaw": -1.80, "scale": 1.0,
			"lean_axis": Vector3(0.92, 0.0, 0.39), "lean_rad": 0.07,
			"fallen": [[Vector2(-4.2, 0.8), 2.1, "fallen_c"]]},
		# Stand G (4): the cut face of the corkscrew's hill, two either side of the way out, leaning back on the hill
		{"stand": "tube_exit", "kind": "wall_b", "at": Vector2(-35.5, -99.5), "yaw": 0.08, "scale": 1.0,
			"lean_axis": Vector3(-1.0, 0.0, 0.0), "lean_rad": 0.07,
			"fallen": [[Vector2(-3.0, 4.6), 0.8, "fallen_a"]]},
		{"stand": "tube_exit", "kind": "end_a", "at": Vector2(-53.0, -102.5), "yaw": 0.22, "scale": 1.0,
			"lean_axis": Vector3(-1.0, 0.0, 0.0), "lean_rad": 0.07,
			"fallen": [[Vector2(-1.0, 4.4), 1.9, "fallen_c"]]},
		{"stand": "tube_exit", "kind": "wall_a", "at": Vector2(33.5, -99.5), "yaw": -0.08, "scale": 1.0,
			"lean_axis": Vector3(-1.0, 0.0, 0.0), "lean_rad": 0.07,
			"fallen": [[Vector2(3.2, 4.5), 2.4, "fallen_b"]]},
		{"stand": "tube_exit", "kind": "end_b", "at": Vector2(49.5, -102.0), "yaw": -0.2, "scale": 1.0,
			"lean_axis": Vector3(-1.0, 0.0, 0.0), "lean_rad": 0.07,
			"fallen": [[Vector2(1.5, 4.4), 0.5, "fallen_c"]]},
	]


static func basalt_column_transform(spec: Dictionary, ground_y: float) -> Transform3D:
	var at: Vector2 = spec["at"]
	var s: float = float(spec["scale"])
	var axis: Vector3 = (spec["lean_axis"] as Vector3).normalized()
	var basis := Basis(axis, float(spec["lean_rad"])) * Basis(Vector3.UP, float(spec["yaw"]))
	return Transform3D(basis.scaled(Vector3.ONE * s), Vector3(at.x, ground_y - 0.15 * s, at.y))


static func basalt_column_collider_spec(spec: Dictionary) -> Dictionary:
	var kind := String(spec.get("kind", "wall_a"))
	var bounds: Dictionary = BASALT_COLUMN_BOUNDS.get(kind, BASALT_COLUMN_BOUNDS["wall_a"])
	return bounds


func _place_malpais_basalt(sites: ParkSites) -> void:
	var specs := malpais_basalt_specs()
	var wall_holder := Node3D.new()
	wall_holder.name = "BasaltColumnWalls"
	_scenery.add_child(wall_holder)

	var fallen_holder := Node3D.new()
	fallen_holder.name = "BasaltFootRubble"
	_scenery.add_child(fallen_holder)

	var col_holder := Node3D.new()
	col_holder.name = "BasaltColumnColliders"
	_scenery.add_child(col_holder)

	var glance_mat := basalt_glance_material()
	var col_mat := ShaderMaterial.new()
	col_mat.shader = BASALT_COLUMN_SHADER
	col_mat.set_shader_parameter("loose", false)
	var fallen_mat := ShaderMaterial.new()
	fallen_mat.shader = BASALT_COLUMN_SHADER
	fallen_mat.set_shader_parameter("loose", true)
	var packed_cache := {}
	var load_col := func(kind: String) -> PackedScene:
		if not packed_cache.has(kind):
			var p := BASALT_COLUMN_DIR + "sk_columns_" + kind + ".glb"
			packed_cache[kind] = load(p) as PackedScene if ResourceLoader.exists(p) else null
		return packed_cache[kind]

	for i in specs.size():
		var spec: Dictionary = specs[i]
		var at: Vector2 = spec["at"]
		var s: float = float(spec["scale"])
		var kind := String(spec["kind"])
		var gy: float = sites.height(at)
		var xf := basalt_column_transform(spec, gy)

		var scene: PackedScene = load_col.call(kind)
		if scene != null:
			var inst := scene.instantiate() as Node3D
			inst.name = "BasaltWall_%d_%s" % [i, kind]
			inst.transform = xf
			for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = col_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 560.0
				mi.visibility_range_end_margin = 40.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				GraphicsPreset.register_scenery(mi)
			wall_holder.add_child(inst)

		# Fallen basalt prisms seated tightly at the wall foot (visual only, neutral basalt shader).
		var fallen_list: Array = spec.get("fallen", [])
		for fi in fallen_list.size():
			var f_entry: Array = fallen_list[fi]
			var off: Vector2 = f_entry[0]
			var f_yaw: float = float(f_entry[1])
			var f_kind := String(f_entry[2])
			var f_scene: PackedScene = load_col.call(f_kind)
			if f_scene == null:
				continue
			var f_at := at + off * s
			var f_inst := f_scene.instantiate() as Node3D
			f_inst.name = "BasaltFallen_%d_%d" % [i, fi]
			f_inst.transform = Transform3D(Basis(Vector3.UP, f_yaw).scaled(Vector3.ONE * s), Vector3(f_at.x, sites.height(f_at) - 0.12, f_at.y))
			for mi: MeshInstance3D in f_inst.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = fallen_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 340.0
				mi.visibility_range_end_margin = 25.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				GraphicsPreset.register_scenery(mi)
			fallen_holder.add_child(f_inst)

		# Closed box collider(s) matching the drawn column wall within 0.3 m (low friction/moderate bounce to glance cleanly).
		var body := StaticBody3D.new()
		body.name = "BasaltCol_%d" % i
		body.collision_layer = 1
		body.physics_material_override = glance_mat
		var axis: Vector3 = (spec["lean_axis"] as Vector3).normalized()
		var col_basis := Basis(axis, float(spec["lean_rad"])) * Basis(Vector3.UP, float(spec["yaw"]))
		body.transform = Transform3D(col_basis, xf.origin)
		if kind == "corner_a":
			for arm in [
				{"size": Vector3(16.0, 11.4, 5.8) * s, "pos": Vector3(-7.6, 4.1, -1.95) * s, "yaw": -0.329},
				{"size": Vector3(16.0, 11.4, 5.8) * s, "pos": Vector3(7.6, 4.1, -1.95) * s, "yaw": 0.329},
			]:
				var sh := CollisionShape3D.new()
				var bx := BoxShape3D.new()
				bx.size = arm["size"]
				sh.shape = bx
				sh.transform = Transform3D(Basis(Vector3.UP, float(arm["yaw"])), arm["pos"])
				body.add_child(sh)
		else:
			var bounds := basalt_column_collider_spec(spec)
			var sh := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			# Slightly inset by 0.15 m so glancing never hits empty air between stepped ends.
			var sz: Vector3 = bounds["size"]
			bx.size = Vector3(maxf(1.0, sz.x - 0.3), sz.y, maxf(1.0, sz.z - 0.3)) * s
			sh.shape = bx
			sh.position = (bounds["offset"] as Vector3) * s
			body.add_child(sh)
		col_holder.add_child(body)


static func _push_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	st.set_color(ca); st.set_normal(na); st.add_vertex(a)
	st.set_color(cb); st.set_normal(nb); st.add_vertex(b)
	st.set_color(cc); st.set_normal(nc); st.add_vertex(c)
	st.set_color(ca); st.set_normal(na); st.add_vertex(a)
	st.set_color(cc); st.set_normal(nc); st.add_vertex(c)
	st.set_color(cd); st.set_normal(nd); st.add_vertex(d)


static func basalt_glance_material() -> PhysicsMaterial:
	var mat := PhysicsMaterial.new()
	mat.friction = 0.05
	mat.bounce = 0.35
	return mat


static var _shaft_shader: Shader


## A shaft of light in the dusty air: additive, soft at the foot, the head and the sides.
static func shaft_material(colour: Color, alpha: float) -> ShaderMaterial:
	if _shaft_shader == null:
		_shaft_shader = Shader.new()
		_shaft_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 beam_color : source_color;
uniform float alpha_scale = 0.20;
void fragment() {
	float v_fade = smoothstep(0.0, 0.28, UV.y) * smoothstep(1.0, 0.16, UV.y);
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.55);
	float rays = 0.78 + 0.22 * sin(UV.x * 37.6991) * sin(UV.x * 18.8495 + 1.1);
	ALBEDO = beam_color.rgb;
	ALPHA = v_fade * edge * rays * alpha_scale;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _shaft_shader
	mat.set_shader_parameter("beam_color", colour)
	mat.set_shader_parameter("alpha_scale", alpha)
	return mat


func _build_lamp_string(scenery: Node3D, sites: ParkSites) -> void:
	# One warm string of crew lamps curving left from the skylight drop toward the water mouth.
	# Batched into 2 MultiMesh draw calls (iron posts + warm amber globes) plus 1 warm drop light
	# and 1 cold-blue water glow at the mouth.
	var pts: Array[Vector2] = [
		Vector2(-224.0, -582.0), Vector2(-206.0, -562.0), Vector2(-198.0, -536.0),
		Vector2(-202.0, -504.0), Vector2(-203.0, -470.0), Vector2(-180.0, -442.0),
		Vector2(-148.0, -438.0), Vector2(-114.0, -439.0), Vector2(-78.0, -442.0),
		Vector2(-44.0, -428.0), Vector2(-18.0, -396.0),
	]
	var holder := Node3D.new()
	holder.name = "LampRoadString"
	scenery.add_child(holder)

	var post_mm := MultiMesh.new()
	post_mm.transform_format = MultiMesh.TRANSFORM_3D
	post_mm.instance_count = pts.size()
	var post_st := SurfaceTool.new()
	post_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.14
	pole.bottom_radius = 0.22
	pole.height = 4.6
	pole.radial_segments = 8
	post_st.append_from(pole, 0, Transform3D.IDENTITY)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.28
	cap.bottom_radius = 0.96
	cap.height = 0.42
	cap.radial_segments = 8
	post_st.append_from(cap, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.05, 0.0)))
	var collar := CylinderMesh.new()
	collar.top_radius = 0.56
	collar.bottom_radius = 0.42
	collar.height = 0.22
	collar.radial_segments = 8
	post_st.append_from(collar, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.02, 0.0)))
	post_mm.mesh = post_st.commit()

	var bulb_mm := MultiMesh.new()
	bulb_mm.transform_format = MultiMesh.TRANSFORM_3D
	bulb_mm.instance_count = pts.size()
	var bulb_mesh := CylinderMesh.new()
	bulb_mesh.top_radius = 0.46
	bulb_mesh.bottom_radius = 0.50
	bulb_mesh.height = 0.88
	bulb_mesh.radial_segments = 8
	bulb_mm.mesh = bulb_mesh

	var post_xfs: Array[Transform3D] = []
	for i in pts.size():
		var p: Vector2 = pts[i]
		var gy: float = sites.height(p)
		var pxf := Transform3D(Basis.IDENTITY, Vector3(p.x, gy + 2.1, p.y))
		post_xfs.append(pxf)
		post_mm.set_instance_transform(i, pxf)
		bulb_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, gy + 4.62, p.y)))

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.18, 0.16, 0.15)
	post_mat.roughness = 0.85
	post_mat.metallic = 0.45

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(1.0, 0.82, 0.42)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.72, 0.30)
	bulb_mat.emission_energy_multiplier = 1.0

	var posts := MultiMeshInstance3D.new()
	posts.name = "LampPosts"
	posts.multimesh = post_mm
	if AppShell.headless():
		posts.set_meta("placements", post_xfs)
	posts.material_override = post_mat
	posts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	posts.visibility_range_end = 360.0
	holder.add_child(posts)
	GraphicsPreset.register_scenery(posts)

	var bulbs := MultiMeshInstance3D.new()
	bulbs.name = "LampGlobes"
	bulbs.multimesh = bulb_mm
	bulbs.material_override = bulb_mat
	bulbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulbs.visibility_range_end = 420.0
	holder.add_child(bulbs)
	GraphicsPreset.register_scenery(bulbs)

	# Sagging catenary wire built directly along the exact span tangent (1 draw call, zero rotation drift).
	var wire_st := SurfaceTool.new()
	wire_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wire_r := 0.08
	for i in pts.size() - 1:
		var a2: Vector2 = pts[i]
		var b2: Vector2 = pts[i + 1]
		var pa := Vector3(a2.x, sites.height(a2) + 4.42, a2.y)
		var pb := Vector3(b2.x, sites.height(b2) + 4.42, b2.y)
		var segs := 6
		for s in segs:
			var t0 := float(s) / float(segs)
			var t1 := float(s + 1) / float(segs)
			var p0 := pa.lerp(pb, t0) - Vector3(0.0, 1.35 * 4.0 * t0 * (1.0 - t0), 0.0)
			var p1 := pa.lerp(pb, t1) - Vector3(0.0, 1.35 * 4.0 * t1 * (1.0 - t1), 0.0)
			var dir := (p1 - p0).normalized()
			var right := dir.cross(Vector3.UP).normalized() * wire_r
			var up := right.normalized().cross(dir).normalized() * wire_r
			for side in 4:
				var ang0 := float(side) * PI * 0.5
				var ang1 := float(side + 1) * PI * 0.5
				var o0 := right * cos(ang0) + up * sin(ang0)
				var o1 := right * cos(ang1) + up * sin(ang1)
				var n0 := o0.normalized()
				var n1 := o1.normalized()
				_push_quad(wire_st, p0 + o0, p0 + o1, p1 + o1, p1 + o0, n0, n1, n1, n0, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE)
	var wire := MeshInstance3D.new()
	wire.name = "LampStringWire"
	wire.mesh = wire_st.commit()
	wire.material_override = post_mat
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire.visibility_range_end = 380.0
	holder.add_child(wire)

	# Soft warm ground pools under each lamp post, oriented to the local ground slope (1 MultiMesh draw call).
	var pool_shader := Shader.new()
	pool_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float fall = pow(max(0.0, 1.0 - dot(d, d)), 2.5);
	ALBEDO = vec3(1.0, 0.64, 0.22) * fall * 0.34;
	ALPHA = fall * 0.36;
}
"""
	var pool_mat := ShaderMaterial.new()
	pool_mat.shader = pool_shader
	var pool_plane := PlaneMesh.new()
	pool_plane.size = Vector2(11.0, 11.0)
	var pool_mm := MultiMesh.new()
	pool_mm.transform_format = MultiMesh.TRANSFORM_3D
	pool_mm.instance_count = pts.size()
	pool_mm.mesh = pool_plane
	for i in pts.size():
		var p: Vector2 = pts[i]
		var gx := sites.height(p + Vector2(1.0, 0.0)) - sites.height(p - Vector2(1.0, 0.0))
		var gz := sites.height(p + Vector2(0.0, 1.0)) - sites.height(p - Vector2(0.0, 1.0))
		var n := Vector3(-gx, 2.0, -gz).normalized()
		var t_vec := n.cross(Vector3.FORWARD).normalized()
		var b_vec := t_vec.cross(n).normalized()
		pool_mm.set_instance_transform(i, Transform3D(Basis(t_vec, n, b_vec), Vector3(p.x, sites.height(p) + 0.18, p.y)))
	var pools := MultiMeshInstance3D.new()
	pools.name = "LampGroundPools"
	pools.multimesh = pool_mm
	pools.material_override = pool_mat
	pools.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pools.visibility_range_end = 380.0
	holder.add_child(pools)


# A round cable that lies on the ground all the way, with a coupler every COUPLER_EVERY_M. It has no body: a ball rolls over it.
func _lay_command_cables(scenery: Node3D, sites: ParkSites, paths: Array) -> void:
	var holder := Node3D.new()
	holder.name = "OldWorksCommandCables"
	scenery.add_child(holder)
	var jacket := StandardMaterial3D.new()
	jacket.vertex_color_use_as_albedo = true
	jacket.vertex_color_is_srgb = true
	jacket.roughness = 0.9
	jacket.uv1_triplanar = true
	jacket.normal_enabled = true
	jacket.normal_texture = load("res://assets/textures/pbr/nb3_w2_quarry_iron_normal.png")
	jacket.roughness_texture = load("res://assets/textures/pbr/nb3_w2_quarry_iron_roughness.png")
	var coupler := EnemyBossCraft.dig_cable_coupler(0.34)
	var ground := func(x: float, z: float) -> float: return sites.height(Vector2(x, z))
	var count := 0
	for route_i in paths.size():
		var line := PackedVector2Array(paths[route_i])
		var cable := MeshInstance3D.new()
		cable.name = "CommandConduitMesh"
		cable.mesh = ConduitCable.cable_mesh(line, ground, -1.0, false)
		cable.material_override = jacket
		holder.add_child(cable)
		var path := ConduitCable.lay(line, ground)
		var due := COUPLER_EVERY_M * 0.5
		for i in range(1, path.size()):
			due -= path[i - 1].distance_to(path[i])
			if due > 0.0:
				continue
			due += COUPLER_EVERY_M
			var round_it := Basis.looking_at((path[i] - path[i - 1]).normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			_add_cable_pulse(holder, coupler, Transform3D(round_it, path[i]), route_i, count)
			count += 1


func _add_cable_pulse(holder: Node3D, mesh: Mesh, xf: Transform3D, route_i: int, index: int) -> void:
	var bead := MeshInstance3D.new()
	bead.name = "CablePulse_%d_%d" % [route_i, index]
	bead.mesh = mesh
	bead.material_override = EnemyBossCraft.dig_cable_coupler_material()
	bead.transform = xf
	bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bead.visibility_range_end = 220.0
	bead.visibility_range_end_margin = 0.0
	holder.add_child(bead)
	_fx.cable_pulses.append({"node": bead, "phase": float(index) * 0.65, "base_scale": 1.0})


func _build_command_cables(scenery: Node3D, sites: ParkSites, paths: Array) -> void:
	var holder := Node3D.new()
	holder.name = "OldWorksCommandCables"
	scenery.add_child(holder)
	var conduit_mat := EnemyBossCraft.dig_conduit_material()
	var bead_mesh := EnemyBossCraft.dig_cable_coupler(0.48)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg_mesh := EnemyBossCraft.dig_cable_segment(0.42, 0.24, 1.0)
	var bead_idx := 0
	for route_i in paths.size():
		var pts: Array = paths[route_i]
		for k in range(pts.size() - 1):
			var a2: Vector2 = pts[k]
			var b2: Vector2 = pts[k + 1]
			var steps := maxi(2, int(ceil(a2.distance_to(b2) / 22.0)))
			for s in steps:
				var t0 := float(s) / float(steps)
				var t1 := float(s + 1) / float(steps)
				var p0_2 := a2.lerp(b2, t0)
				var p1_2 := a2.lerp(b2, t1)
				var p0 := Vector3(p0_2.x, sites.height(p0_2) + 0.22, p0_2.y)
				var p1 := Vector3(p1_2.x, sites.height(p1_2) + 0.22, p1_2.y)
				var seg := p1 - p0
				var length := seg.length()
				if length < 0.25:
					continue
				var mid := (p0 + p1) * 0.5
				var basis := Basis.looking_at(seg.normalized(), Vector3.UP).scaled(Vector3(1.0, 1.0, length))
				st.append_from(seg_mesh, 0, Transform3D(basis, mid))
				if s % 2 == 0:
					_add_cable_pulse(holder, bead_mesh, Transform3D(Basis.looking_at(seg.normalized(), Vector3.UP), mid + Vector3(0.0, 0.14, 0.0)), route_i, bead_idx)
					bead_idx += 1
	st.generate_tangents()
	var conduit := MeshInstance3D.new()
	conduit.name = "CommandConduitMesh"
	conduit.mesh = st.commit()
	conduit.material_override = conduit_mat
	conduit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	conduit.visibility_range_end = 0.0
	conduit.visibility_range_end_margin = 0.0
	holder.add_child(conduit)
