extends Node3D

const LoosePaint := preload("res://src/core/loose_paint.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const SurveyPosts := preload("res://src/world/survey_posts.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const RoadsideRows := preload("res://src/world/roadside_rows.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")


const GANTRY := "res://assets/models/world_one/poi_weighbridge_gantry.glb"
const RACK := "res://assets/models/world_one/poi_tag_rack.glb"
const CRATE := "res://assets/models/world_one/poi_tagged_crate.glb"
const STACKS := "res://assets/models/world_one/poi_furnace_stacks.glb"
const PIECES := "res://assets/models/world_one/poi_tagged_crate_piece_%s.glb"

const LAST_M := 720.0
const STEP_M := 5.0
const ANCHOR_CLEAR_M := 4.0
const RACKS := 3
const RACK_EVERY_M := 50.0
const CRATES := 3
const CRATE_STEP_M := 8.0
const CRATE_SIDE_M := 3.0
const RACK_SIDE_M := 7.0
# A loose thing stands only where the ground across its own feet is this level.
const STAND_M := 1.5
const STAND_SLOPE := 0.2
const CRATE_M := 1.2
const CRATE_SCRAP := 1
const CLUSTER_SCRAP := 4
const THROW_M := 24.0
const BURST_S := 0.2
const PIECE_S := 0.7
const PIECE_FLY_M := 4.0
const PLATE_HALF_M := 4.0
const PLATE_DEEP_M := 2.0
const GANTRY_WIDE_M := 12.0
const GANTRY_TALL_M := 7.0
const GANTRY_NEAR_M := 7.0
const PLATE_TOP_M := 0.24
const WEIGH_SCRAP := 3
const WEIGH_PER_HEFT := 2
const WEIGH_SCRAP_MAX := 12
const STACK_M := 60.0
const SMOKE_PUFFS := 10
const SMOKE_RISE_M := 260.0
const SMOKE_S := 40.0
const FAR_SHARE := 0.8
const FURNACE_REACH_M := 420.0

var ctx
var racks: Array = []
var bridge := {}
var furnace: Node3D
const BRIDGE_ID := "weigh_bridge"
var clusters_paid := 0
var weighed := 0.0

var _rng := RandomNumberGenerator.new()
var _puffs: Array = []
var _smoke_clock := 0.0
var _furnace_home := Vector3.ZERO
var _piece_models: Array = []
var _kit := {}


func setup(context) -> void:
	ctx = context
	name = "BowlApproach"
	ctx.events.stage_content_cleared.connect(func(_reason: String): _clear())
	set_physics_process(false)
	set_process(false)


static func plan(points: PackedVector2Array, gaps: Array, clear_of: Array, ground: Callable, anchors := {}, kit := {}) -> Dictionary:
	var out := {"racks": [], "bridge": {}}
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	var floor_m := maxf(STEP_M, total - float(kit.get("last_m", LAST_M)))
	var d := total - STEP_M
	while d >= floor_m and out["bridge"].is_empty():
		if _suits(points, d - PLATE_DEEP_M, d + PLATE_DEEP_M, GANTRY_WIDE_M * 0.5, gaps, clear_of, ground, anchors):
			var here := SurveyPosts.along(points, d)
			var plate := _on_ground(here["at"], ground)
			if _level(plate, ground):
				out["bridge"] = {"at": plate, "heading": here["heading"], "along": d}
		d -= STEP_M
	var run := CRATE_STEP_M * (CRATES - 1)
	var next: float = (float(out["bridge"]["along"]) if not out["bridge"].is_empty() else total) - RACK_EVERY_M * 0.5
	while out["racks"].size() < int(kit.get("racks", RACKS)) and next - run >= floor_m:
		var from := next - run
		if _suits(points, from, next, RACK_SIDE_M, gaps, clear_of, ground, anchors):
			var first := SurveyPosts.along(points, from)
			var crates := []
			for i in CRATES:
				var here := SurveyPosts.along(points, from + CRATE_STEP_M * i)
				var side: Vector2 = here["heading"].orthogonal() * CRATE_SIDE_M * float(i - (CRATES >> 1))
				crates.append(_on_ground(here["at"] + side, ground))
			var mid := SurveyPosts.along(points, from + run * 0.5)
			var beside: Vector2 = mid["heading"].orthogonal() * RACK_SIDE_M * (1.0 if out["racks"].size() % 2 == 0 else -1.0)
			var rack := _on_ground(mid["at"] + beside, ground)
			if not _level(rack, ground):
				rack = _on_ground(mid["at"] - beside, ground)
			if (crates + [rack]).any(func(at: Vector3) -> bool: return not _level(at, ground)):
				next -= STEP_M
				continue
			out["racks"].append({"crates": crates, "rack": rack, "heading": first["heading"], "along": from})
			next = from - RACK_EVERY_M + run
		else:
			next -= STEP_M
	return out


static func taken(planned: Dictionary) -> Array:
	var out := []
	if not planned["bridge"].is_empty():
		var at: Vector3 = planned["bridge"]["at"]
		out.append({"at": Vector2(at.x, at.z), "r": GANTRY_WIDE_M})
	for rack in planned["racks"]:
		var mid: Vector3 = rack["crates"][CRATES >> 1]
		out.append({"at": Vector2(mid.x, mid.z), "r": CRATE_STEP_M * (CRATES >> 1) + RACK_SIDE_M})
	return out


static func _on_ground(at: Vector2, ground: Callable) -> Vector3:
	return Vector3(at.x, ground.call(at.x, at.y), at.y)


static func _level(at: Vector3, ground: Callable) -> bool:
	for off: Vector2 in [Vector2(STAND_M, 0), Vector2(-STAND_M, 0), Vector2(0, STAND_M), Vector2(0, -STAND_M)]:
		if absf(float(ground.call(at.x + off.x, at.z + off.y)) - at.y) > STAND_M * STAND_SLOPE:
			return false
	return true


static func _suits(points: PackedVector2Array, from: float, to: float, half: float, gaps: Array, clear_of: Array, ground: Callable, anchors: Dictionary) -> bool:
	if from < 0.0 or gaps.any(func(g: Array) -> bool: return from <= g[1] and to >= g[0]):
		return false
	var first := SurveyPosts.along(points, from)
	if absf(first["heading"].angle_to(SurveyPosts.along(points, to)["heading"])) > SurveyPosts.TURN:
		return false
	var height: float = ground.call(first["at"].x, first["at"].y)
	var d := from
	while d <= to:
		var here: Dictionary = SurveyPosts.along(points, d)
		var y: float = ground.call(here["at"].x, here["at"].y)
		if absf(y - height) > SurveyPosts.SLOPE:
			return false
		for side in [-half, half]:
			var off: Vector2 = here["at"] + here["heading"].orthogonal() * side
			if absf(float(ground.call(off.x, off.y)) - y) > half * SurveyPosts.SLOPE:
				return false
			if _blocked(off, clear_of, anchors):
				return false
		if _blocked(here["at"], clear_of, anchors):
			return false
		height = y
		d += 1.0
	return true


static func _blocked(point: Vector2, clear_of: Array, anchors: Dictionary) -> bool:
	for zone: Dictionary in clear_of:
		if SurveyPosts.near(zone, point):
			return true
	return not ParkRecipes.has_post_room(anchors, point, ANCHOR_CLEAR_M)


static func plan_for(map, ground: Callable, placer: ParkRecipes.Placer = null) -> Dictionary:
	if not "approach" in map or map.approach.is_empty() or map.scrap_trail.is_empty():
		return {}
	var trail: Dictionary = map.scrap_trail
	var clear_of: Array = SurveyPosts.keep_clear(map) + SurveyPosts.machine_lanes(map.park)
	var anchors := {}
	var fields: Dictionary = placer.anchor_fields() if placer != null else ParkRecipes.field_posts(map.park["park_rows"], ParkRecipes.clear_zones(map.park))
	for i in fields:
		for post: Vector2 in fields[i]:
			var cell := Vector2i((post / ANCHOR_CLEAR_M).floor())
			if not anchors.has(cell):
				anchors[cell] = []
			anchors[cell].append(post)
	return plan(trail["points"], trail.get("gaps", []), clear_of, ground, anchors, RoadsideRows.of(trail))


static func stand_in(home: Vector3, radius: float, eye: Vector3, far: float) -> Transform3D:
	var reach := far * FAR_SHARE
	var span := home.distance_to(eye) + radius
	var k := 1.0 if span <= reach else reach / span
	return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), eye + (home - eye) * k)


static func on(context) -> bool:
	var tuning = context.get("tuning")
	return tuning != null and tuning.option("approach") == "on" and not context.calm


func furnace_home() -> Vector3:
	return _furnace_home


func build(stage: int, planned: Dictionary) -> void:
	_clear()
	var map = ctx.terrain.map_for(stage)
	if planned.is_empty():
		return
	_kit = RoadsideRows.of(map.scrap_trail)
	_rng.seed = hash([ctx.rng.seed, ctx.run.run_seed, stage, "bowl_approach"])
	_piece_models = piece_paths(_kit).filter(func(path: String) -> bool: return ResourceLoader.exists(path)).map(func(path: String) -> Resource: return load(path))
	for row in planned["racks"]:
		var yaw: float = atan2(row["heading"].x, row["heading"].y)
		var rack := _rack()
		add_child(rack)
		rack.global_position = row["rack"]
		rack.rotation.y = yaw
		var nodes := [rack]
		var crates := []
		for at in row["crates"]:
			var crate := _crate()
			add_child(crate)
			crate.global_position = at
			crate.rotation.y = yaw + _rng.randf_range(-0.4, 0.4)
			crates.append(crate)
			nodes.append(crate)
		var down := []
		down.resize(CRATES)
		down.fill(false)
		var id := SurveyPosts.row_id(row["rack"])
		racks.append({"id": id, "crates": crates, "nodes": nodes, "down": down, "hit": 0, "paid": ctx.given.taken(id)})
	if not planned["bridge"].is_empty():
		var heading: Vector2 = planned["bridge"]["heading"]
		var node := _gantry()
		add_child(node)
		node.global_position = planned["bridge"]["at"]
		node.rotation.y = atan2(heading.x, heading.y)
		bridge = {"node": node, "at": planned["bridge"]["at"], "heading": heading, "side": 0.0, "weighed": ctx.given.taken(BRIDGE_ID),
			"board": node.get_meta("board")}
	set_physics_process(true)
	if not _kit.is_empty():
		return
	var smoke: Vector2 = map.approach["smoke"]
	furnace = _furnace()
	add_child(furnace)
	var edge := ParkTerrain.HALF - 10.0
	_furnace_home = Vector3(smoke.x, ctx.terrain.height(clampf(smoke.x, -edge, edge), clampf(smoke.y, -edge, edge)), smoke.y)
	furnace.global_position = _furnace_home
	set_process(true)


func _clear() -> void:
	for child in get_children():
		child.queue_free()
	racks.clear()
	bridge = {}
	furnace = null
	_puffs.clear()
	set_physics_process(false)
	set_process(false)


func _physics_process(_delta: float) -> void:
	if ctx.player == null:
		return
	var ball: Vector3 = ctx.player.ball_position()
	var velocity: Vector3 = ctx.player.planar_velocity()
	var fast := velocity.length() >= SurveyPosts.MIN_SPEED
	for row in racks:
		if row["paid"] or not fast:
			continue
		for i in CRATES:
			if row["down"][i]:
				continue
			var to: Vector3 = ball - row["crates"][i].global_position
			if Vector2(to.x, to.z).length() <= SurveyPosts.TOUCH_M and absf(to.y) <= SurveyPosts.TOUCH_UP_M:
				_burst(row, i, ball, velocity)
		if row["hit"] == CRATES:
			row["paid"] = true
			ctx.given.take(row["id"])
			clusters_paid += 1
			_throw(ball, velocity.normalized(), CLUSTER_SCRAP)
	if not bridge.is_empty() and not bridge["weighed"]:
		_weigh(ball, velocity, fast)


func _weigh(ball: Vector3, velocity: Vector3, fast: bool) -> void:
	var to: Vector3 = ball - bridge["at"]
	var heading: Vector2 = bridge["heading"]
	var along := Vector2(to.x, to.z).dot(heading)
	var across := absf(Vector2(to.x, to.z).dot(heading.orthogonal()))
	var before: float = bridge["side"]
	bridge["side"] = signf(along) if across <= PLATE_HALF_M and absf(to.y) <= SurveyPosts.TOUCH_UP_M and absf(along) <= PLATE_DEEP_M * 4.0 else 0.0
	if not fast or before == 0.0 or bridge["side"] == 0.0 or before == bridge["side"]:
		return
	bridge["weighed"] = true
	ctx.given.take(BRIDGE_ID)
	weighed = ctx.player.heft()
	var board = bridge["board"]
	if board != null:
		board.text = str(roundi(weighed))
		board.modulate = Palette.AMBER if _kit.is_empty() else Palette.LEDGER
	_throw(ball, velocity.normalized(), pay(weighed))


# The models a crate of this roadside bursts into.
static func piece_paths(kit: Dictionary) -> Array:
	return kit.get("pieces", ["a", "b", "c", "d"].map(func(k: String) -> String: return PIECES % k))


static func pay(heft: float) -> int:
	return mini(WEIGH_SCRAP_MAX, WEIGH_SCRAP + int(maxf(0.0, heft - 1.0) * WEIGH_PER_HEFT))


func _throw(from: Vector3, heading: Vector3, pieces: int) -> void:
	for i in pieces:
		var spot := from + heading * THROW_M * (i + 0.5) / pieces
		ctx.build.scrap.drop(ctx.terrain.drop_point(spot.x, spot.z, 0.0), 1, _rng)


func _burst(row: Dictionary, index: int, ball: Vector3, velocity: Vector3) -> void:
	row["down"][index] = true
	row["hit"] += 1
	_throw(ball, velocity.normalized(), CRATE_SCRAP)
	var crate: Node3D = row["crates"][index]
	var way := velocity.normalized()
	if not _piece_models.is_empty():
		crate.hide()
		for k in _piece_models.size():
			var piece := Node3D.new()
			add_child(piece)
			if _kit.is_empty():
				ModelKit.whole(_piece_models[k].resource_path, piece)
			else:
				var _model := SurveyPosts.stand({"model": _piece_models[k].resource_path, "scale": 1.0}, _kit["world"], piece)
			LoosePaint.wear(piece)
			piece.global_position = crate.global_position + Vector3.UP * CRATE_M * 0.5
			var out := (way + Vector3.UP.cross(way) * (float(k) - 1.5) * 0.5 + Vector3.UP * (0.4 + 0.2 * (k % 2))).normalized()
			var fly := piece.create_tween()
			fly.set_parallel(true)
			fly.tween_property(piece, "global_position", piece.global_position + out * PIECE_FLY_M, PIECE_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fly.tween_property(piece, "rotation", Vector3(TAU * (k + 1) * 0.3, TAU * 0.5, TAU * (4 - k) * 0.2), PIECE_S)
			fly.tween_property(piece, "scale", Vector3.ONE * 0.05, PIECE_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fly.chain().tween_callback(piece.queue_free)
		return
	var tween := crate.create_tween()
	tween.set_parallel(true)
	tween.tween_property(crate, "global_position", crate.global_position + way * 3.0 + Vector3.UP * 1.5, BURST_S)
	tween.tween_property(crate, "scale", Vector3.ONE * 0.05, BURST_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(crate.hide)


func _process(delta: float) -> void:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	if camera != null and furnace != null:
		furnace.global_transform = stand_in(_furnace_home, FURNACE_REACH_M, camera.global_position, camera.far)
	_smoke_clock = fmod(_smoke_clock + delta / SMOKE_S, 1.0)
	for i in _puffs.size():
		var t := fmod(_smoke_clock + float(i) / _puffs.size(), 1.0)
		var puff: MeshInstance3D = _puffs[i]
		puff.position = Vector3(t * t * 80.0, STACK_M + t * SMOKE_RISE_M, 0.0)
		puff.scale = Vector3.ONE * (24.0 + 70.0 * t)


func _box(size: Vector3, at: Vector3, color: Color, parent: Node3D, glow := 0.0, _grain := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = PropMeshes.bevel_prop_box(size)
	mesh.material_override = PropMeshes.weathered_material(color, 0.74, 0.26, glow, "bowl_app_" + color.to_html(false))
	mesh.position = at
	parent.add_child(mesh)
	return mesh


func _crate() -> Node3D:
	var crate := Node3D.new()
	if not _kit.is_empty():
		var _model := SurveyPosts.stand(_kit["crate"], _kit["world"], crate)
		return crate
	if ModelKit.whole(CRATE, crate) != null:
		PropMeshes.weather_node_materials(crate, 2.2)
		return crate
	_box(Vector3.ONE * CRATE_M, Vector3.UP * CRATE_M * 0.5, Palette.RUST, crate)
	_box(Vector3(0.35, 0.5, 0.06), Vector3(0.0, CRATE_M * 0.6, CRATE_M * 0.5 + 0.04), Palette.AMBER, crate, 1.2)
	return crate


func _rack() -> Node3D:
	var rack := Node3D.new()
	if not _kit.is_empty():
		var _model := SurveyPosts.stand(_kit["rack"], _kit["world"], rack)
		return rack
	if ModelKit.whole(RACK, rack) != null:
		PropMeshes.weather_node_materials(rack, 2.8)
		return rack
	for x in [-1.4, 1.4]:
		_box(Vector3(0.2, 3.0, 2.0), Vector3(x, 1.5, 0.0), Palette.CHARCOAL, rack)
	for y in [0.2, 1.6]:
		_box(Vector3(3.0, 0.15, 2.0), Vector3(0.0, y, 0.0), Palette.CHARCOAL, rack)
		for x in [-0.8, 0.8]:
			_box(Vector3.ONE * CRATE_M, Vector3(x, y + 0.1 + CRATE_M * 0.5, 0.0), Palette.RUST, rack)
			_box(Vector3(0.06, 0.5, 0.35), Vector3(x, y + 0.7, 1.0), Palette.AMBER, rack, 1.2)
	return rack


func _gantry() -> Node3D:
	var gantry := Node3D.new()
	if not _kit.is_empty():
		var _model := SurveyPosts.stand(_kit["gate"], _kit["world"], gantry)
	elif ModelKit.whole(GANTRY, gantry) == null:
		for x in [-GANTRY_WIDE_M * 0.5, GANTRY_WIDE_M * 0.5]:
			_box(Vector3(1.0, GANTRY_TALL_M, 1.6), Vector3(x, GANTRY_TALL_M * 0.5, 0.0), Palette.RUST, gantry)
		_box(Vector3(GANTRY_WIDE_M + 1.0, 1.6, 1.6), Vector3(0.0, GANTRY_TALL_M - 0.8, 0.0), Palette.RUST, gantry)
	else:
		PropMeshes.weather_node_materials(gantry, 3.6)
	for view in gantry.find_children("*", "MeshInstance3D", true, false):
		if view.visibility_range_begin <= 0.0:
			view.visibility_range_begin = GANTRY_NEAR_M
			view.visibility_range_begin_margin = 2.0
			view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var plate_node := MeshInstance3D.new()
	plate_node.mesh = PropMeshes.weighbridge_plate(Vector3(PLATE_HALF_M * 2.0, 0.12, PLATE_DEEP_M * 2.0))
	plate_node.material_override = PropMeshes.weathered_material(Palette.AMBER.lerp(Palette.COPPER, 0.25), 0.66, 0.38, 0.0, "weigh_plate") if _kit.is_empty() \
		else PropMeshes.weathered_material(Palette.LEDGER, 0.66, 0.38, 0.0, "weigh_plate_cream")
	plate_node.position = Vector3(0.0, PLATE_TOP_M, 0.0)
	gantry.add_child(plate_node)
	var board := Label3D.new()
	board.name = "Board"
	board.text = "0"
	board.font_size = 256
	board.pixel_size = 0.012
	board.outline_size = 48
	board.modulate = Palette.CHARCOAL
	board.outline_modulate = Color.BLACK
	board.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	board.position = Vector3(0.0, GANTRY_TALL_M + 1.4, 0.0)
	gantry.add_child(board)
	gantry.set_meta("board", board)
	return gantry


func _furnace() -> Node3D:
	var works := Node3D.new()
	if ModelKit.whole(STACKS, works) == null:
		for i in 3:
			var tall: float = STACK_M * [1.0, 0.8, 0.65][i]
			_box(Vector3(9.0, tall, 9.0), Vector3(0.0, tall * 0.5, (i - 1) * 22.0), Palette.CHARCOAL, works)
			_box(Vector3(9.6, 3.0, 9.6), Vector3(0.0, tall - 4.0, (i - 1) * 22.0), Palette.AMBER, works, 1.6)
	else:
		PropMeshes.weather_node_materials(works, 6.0)
	var glow := _box(Vector3(30.0, 14.0, 70.0), Vector3(0.0, 7.0, 0.0), Palette.AMBER, works, 2.4)
	var glow_mat := (glow.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	glow_mat.disable_fog = true
	glow.material_override = glow_mat
	var cloud := PropMeshes.furnace_smoke_wisp()
	var soot := PropMeshes.furnace_smoke_material()
	for i in SMOKE_PUFFS:
		var puff := MeshInstance3D.new()
		puff.mesh = cloud
		puff.material_override = soot
		puff.rotation.y = float(i) * 1.17
		works.add_child(puff)
		_puffs.append(puff)
	return works
