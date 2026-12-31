extends Node3D

const ModelKit := preload("res://src/world/model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const RoadsideRows := preload("res://src/world/roadside_rows.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")


const STAKE := "res://assets/models/world_one/poi_survey_stake.glb"
const POSTS := 5
const SIDE_M := 2.4
const FIRST_M := 130.0
const EVERY_M := 260.0
const SLIDES := [0.0, 20.0, -20.0, 40.0, -40.0, 60.0, -60.0, 80.0, -80.0, 100.0, -100.0]
const CLEAR_M := 70.0
const FIGHT_PAD_M := 10.0
const LANE_PAD_M := 1.0
const SLOPE := 0.45
const MARGIN_M := 10.0
const TURN := 0.35
const KEEP_OF := 3
const TOUCH_M := 1.7
const TOUCH_UP_M := 3.0
const MIN_SPEED := 6.0
const SET_S := 8.0
const SET_SCRAP := 10
const THROW_M := 30.0
const HEIGHT_M := 3.2
const FALL_S := 0.25

var ctx
var standing: Array = []
var sets_paid := 0

var _rng := RandomNumberGenerator.new()


func setup(context) -> void:
	ctx = context
	name = "SurveyPosts"
	ctx.events.stage_content_cleared.connect(func(_reason: String): _clear())
	set_physics_process(false)


static func rows(points: PackedVector2Array, spacing: float, gaps: Array, clear_of: Array, ground: Callable, seed_value: int, kit := {}) -> Array:
	var out := []
	if points.size() < 2 or spacing <= 0.0:
		return out
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	var run := spacing * (POSTS - 1)
	var slot := 0
	var centre := FIRST_M
	while centre + run + MARGIN_M + float(SLIDES.max()) < total:
		if kit.get("post_every_run", false) or posmod(hash([seed_value, "survey_posts", slot]), KEEP_OF) != 0:
			for slide in SLIDES:
				var row := _row(points, centre + slide, spacing, gaps, clear_of, ground)
				if not row.is_empty():
					out.append(row)
					break
		slot += 1
		centre += float(kit.get("post_every_m", EVERY_M))
	return out


static func _row(points: PackedVector2Array, from: float, spacing: float, gaps: Array, clear_of: Array, ground: Callable) -> Dictionary:
	var run := spacing * (POSTS - 1)
	if from < MARGIN_M or gaps.any(func(g: Array) -> bool: return from - MARGIN_M <= g[1] and from + run + MARGIN_M >= g[0]):
		return {}
	var first := along(points, from)
	var last := along(points, from + run)
	if absf(first["heading"].angle_to(last["heading"])) > TURN:
		return {}
	var before: Dictionary = along(points, from - MARGIN_M)
	var height: float = ground.call(before["at"].x, before["at"].y)
	var d := from - MARGIN_M + 1.0
	while d <= from + run + MARGIN_M:
		var here: Dictionary = along(points, d)
		var y: float = ground.call(here["at"].x, here["at"].y)
		if absf(y - height) > SLOPE or clear_of.any(func(c: Dictionary) -> bool: return near(c, here["at"])):
			return {}
		height = y
		d += 1.0
	var posts := []
	for i in POSTS:
		var here: Dictionary = along(points, from + spacing * i)
		var side: Vector2 = here["heading"].orthogonal() * (SIDE_M if i % 2 == 0 else -SIDE_M)
		var at: Vector2 = here["at"] + side
		var y: float = ground.call(at.x, at.y)
		var on_line: float = ground.call(here["at"].x, here["at"].y)
		if absf(y - on_line) > SIDE_M * SLOPE * 2.0:
			return {}
		posts.append(Vector3(at.x, y, at.y))
	return {"posts": posts, "heading": first["heading"]}


static func along(points: PackedVector2Array, d: float) -> Dictionary:
	var left := maxf(0.0, d)
	for i in range(1, points.size()):
		var leg := points[i] - points[i - 1]
		var length := leg.length()
		if left <= length or i == points.size() - 1:
			var heading := leg / length if length > 0.001 else Vector2.DOWN
			return {"at": points[i - 1] + heading * minf(left, length), "heading": heading}
		left -= length
	return {"at": points[0], "heading": Vector2.DOWN}


func _on() -> bool:
	var tuning = ctx.get("tuning")
	return tuning != null and tuning.option("posts") == "on" and not ctx.calm


func build(stage: int, reserved: Array) -> void:
	_clear()
	if not _on():
		return
	var trail: Dictionary = ctx.terrain.scrap_trail(stage)
	if trail.is_empty():
		return
	var map = ctx.terrain.map_for(stage)
	_rng.seed = hash([ctx.rng.seed, ctx.run.run_seed, stage, "survey_posts"])
	var ground := func(x: float, z: float) -> float: return ctx.terrain.height(x, z)
	var clear := keep_clear(map)
	clear.append_array(reserved)
	var kit := RoadsideRows.of(trail)
	for row in rows(trail["points"], float(trail["spacing_m"]), trail.get("gaps", []), clear, ground, _rng.seed, kit):
		var nodes := []
		var yaw: float = atan2(row["heading"].x, row["heading"].y)
		for at in row["posts"]:
			var post := _post(kit)
			add_child(post)
			post.global_position = at
			post.rotation.y = yaw
			nodes.append(post)
		var down := []
		down.resize(POSTS)
		down.fill(false)
		var id := row_id(row["posts"][0])
		standing.append({"id": id, "posts": nodes, "down": down, "hit": 0, "clock": 0.0, "paid": ctx.given.taken(id), "heading": row["heading"]})
	set_physics_process(not standing.is_empty())


# Stands one model of a park's roadside row, in its own colours.
static func stand(row: Dictionary, world: int, parent: Node3D) -> Node3D:
	var node := (load(row["model"]) as PackedScene).instantiate() as Node3D
	EnemyCampBodies.dress(node, world)
	parent.add_child(node)
	node.scale = Vector3.ONE * float(row["scale"])
	return node


static func row_id(first: Vector3) -> String:
	return "posts/%d_%d" % [roundi(first.x), roundi(first.z)]


static func keep_clear(map) -> Array:
	var out: Array = [{"at": map.beacon, "r": CLEAR_M}]
	for table in ["activity_sites", "rescue_sites", "survival_sites"]:
		if table in map:
			for site in map.get(table):
				var at = site["at"]
				out.append({"at": at if at is Vector2 else Vector2(float(at[0]), float(at[-1])), "r": CLEAR_M})
	if "park" in map:
		for load_row: Dictionary in ParkMap.standing_loads(map.park):
			out.append({"at": load_row["at"], "r": load_row["r"] + LANE_PAD_M})
	if map.has_method("fight_sites"):
		for fight in map.fight_sites():
			if fight.has("half"):
				out.append({"at": fight["at"], "half": fight["half"], "yaw_deg": float(fight.get("yaw_deg", 0.0)), "r": FIGHT_PAD_M})
			else:
				out.append({"at": fight["at"], "r": float((fight["ring"] as Vector2).y) + FIGHT_PAD_M})
	return out


# The ground a rolling machine or a burst wave runs over, one box per leg of its run of [x, z, width].
static func machine_lanes(park: Dictionary) -> Array:
	var out := []
	for table in ["pig_rows", "tank_rows", "stoplog_rows"]:
		for row in park.get(table, []):
			var run: Array = row["run"]
			for i in range(1, run.size()):
				var from := Vector2(run[i - 1][0], run[i - 1][1])
				var to := Vector2(run[i][0], run[i][1])
				var wide := maxf(float(run[i - 1][2]), float(run[i][2]))
				out.append({"at": (from + to) * 0.5, "half": Vector2(wide, from.distance_to(to)) * 0.5,
					"yaw_deg": rad_to_deg(atan2(to.x - from.x, to.y - from.y)), "r": LANE_PAD_M})
	return out


static func near(row: Dictionary, p: Vector2) -> bool:
	var local: Vector2 = p - row["at"]
	if not row.has("half"):
		return local.length() < float(row["r"])
	local = local.rotated(deg_to_rad(float(row["yaw_deg"])))
	var half: Vector2 = row["half"]
	return Vector2(maxf(0.0, absf(local.x) - half.x), maxf(0.0, absf(local.y) - half.y)).length() < float(row["r"])


func _clear() -> void:
	for row in standing:
		for post in row["posts"]:
			if is_instance_valid(post):
				post.queue_free()
	standing.clear()
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if standing.is_empty() or ctx.player == null:
		return
	var ball: Vector3 = ctx.player.ball_position()
	var velocity: Vector3 = ctx.player.planar_velocity()
	for row in standing:
		if row["paid"]:
			continue
		if row["hit"] > 0:
			row["clock"] += delta
		if velocity.length() < MIN_SPEED:
			continue
		for i in POSTS:
			if row["down"][i]:
				continue
			var post: Node3D = row["posts"][i]
			var to := ball - post.global_position
			if Vector2(to.x, to.z).length() <= TOUCH_M and absf(to.y) <= TOUCH_UP_M:
				_knock(row, i, velocity)
		if row["hit"] == POSTS:
			row["paid"] = true
			ctx.given.take(row["id"])
			if row["clock"] <= SET_S:
				sets_paid += 1
				_throw(ball, velocity.normalized())


func _throw(from: Vector3, heading: Vector3) -> void:
	for i in SET_SCRAP:
		var spot := from + heading * THROW_M * (i + 0.5) / SET_SCRAP
		ctx.build.scrap.drop(ctx.terrain.drop_point(spot.x, spot.z, 0.0), 1, _rng)


func _knock(row: Dictionary, index: int, velocity: Vector3) -> void:
	row["down"][index] = true
	row["hit"] += 1
	var post: Node3D = row["posts"][index]
	# A mine's post has neither a beacon nor a lamp of its own.
	var beacon_mat: StandardMaterial3D = post.get_meta("beacon_mat") if post.has_meta("beacon_mat") else null
	if beacon_mat != null:
		beacon_mat.albedo_color = Palette.CHARCOAL
		beacon_mat.emission_enabled = false
	var lamp: MeshInstance3D = post.get_meta("lamp") if post.has_meta("lamp") else null
	if lamp != null:
		lamp.material_override = Palette.solid(Palette.CHARCOAL)
	var axis := Vector3.UP.cross(velocity.normalized()).normalized()
	var fallen := Basis(axis, PI * 0.47) * post.global_transform.basis
	var tween := post.create_tween()
	tween.tween_property(post, "global_transform:basis", fallen, FALL_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _post(kit: Dictionary) -> Node3D:
	var post := Node3D.new()
	if not kit.is_empty():
		post.set_meta("lamp", stand(kit["post"], kit["world"], post).find_child("Lamp", true, false))
		return post
	var loaded := ModelKit.whole(STAKE, post)
	if loaded != null:
		PropMeshes.weather_node_materials(post, 2.2)
		_attach_post_beacon(post)
		return post
	var pole := MeshInstance3D.new()
	pole.mesh = PropMeshes.survey_stake_pole(HEIGHT_M)
	var pole_mat := PropMeshes.weathered_material(Color.WHITE, 0.74, 0.28, 0.0, "survey_stake_pole", true, 2.2).duplicate() as StandardMaterial3D
	pole_mat.vertex_color_use_as_albedo = true
	pole.material_override = pole_mat
	pole.position = Vector3.UP * HEIGHT_M * 0.5
	post.add_child(pole)
	var pennant := MeshInstance3D.new()
	pennant.mesh = PropMeshes.survey_pennant_plate()
	pennant.material_override = PropMeshes.weathered_material(Palette.AMBER, 0.58, 0.28, 1.1, "survey_pennant", true, 1.8)
	pennant.position = Vector3(0.76, HEIGHT_M - 0.52, 0.0)
	post.add_child(pennant)
	_attach_post_beacon(post)
	return post


func _attach_post_beacon(post: Node3D) -> void:
	var mat := Palette.solid(Palette.AMBER, 1.2)
	var cap := MeshInstance3D.new()
	cap.name = "SurveyBeaconCap"
	cap.mesh = PropMeshes.beacon_cap_dome(0.18, 0.14, 0.24)
	cap.material_override = mat
	cap.position = Vector3.UP * (HEIGHT_M + 0.12)
	post.add_child(cap)
	post.set_meta("beacon_mat", mat)
