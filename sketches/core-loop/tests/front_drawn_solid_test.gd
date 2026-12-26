# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# What a walled front draws is solid: no drawn point of its room is farther than NEAR_M from a solid or the ground, before
# and after the wall gives way. Asked of every front with the room it builds itself. The six natural shells draw rock far
# outside their solid, and so does the ring of one front: known faults, each held to its measured gap so that it does not grow.
# Loose pieces and the swung door leaf, which only lie or hang there once the wall has given way, are not asked.
# Then in two parks, at three physics rates: a ball thrown at the room from every side stays outside, one that breaks the
# wall stays inside the room, and it takes the prize and leaves by the stick alone, with its speed.
# `-- --rate=60 --stage=4` asks one park at one rate, `--stage=0` only the drawings.
# PLANT --plant-hollow -> [what it draws is solid], [a ball from outside stays outside], [the back wall holds the ball]: the room's slabs lose their solids

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Secrets := preload("res://src/core/secrets.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const T := preload("res://tests/support/t.gd")

const NEAR_M := 0.4
const STEP_M := 0.5
const RATES := [60, 90, 120]
# The parks in which a front stands with a room of its own.
const STAGES := [1, 4]
# How far each natural shell draws rock from its solid, in metres.
const SHELL_GAPS := {
	"w1_fin_cave": 23.48,
	"w1_pump_hut": 2.28,
	"w1_pier": 2.36,
	"w2_adit": 8.33,
	"w2_column_nook": 3.73,
	"w3_hollow_stone": 8.52,
}
# The rock drawn round this mouth has no solid. No park has this front without a shell, which leaves the rock away.
const RING_GAPS := {"crust_wall": 2.13}
const GAP_SLACK_M := 0.05
const THROWS := [12.0, 45.0]
const SPEEDS := [3.0, 20.0, 45.0]
const OUT_S := 4.0
const KEEP := 0.95

var _t := T.new("front_drawn_solid_test")
var _game
var _player
var _source := Intent.Scripted.new()
var _hz := 90


func _initialize() -> void:
	var stage := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			_hz = int(arg.trim_prefix("--rate="))
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
	if stage > 0:
		Engine.physics_ticks_per_second = _hz
		_run.call_deferred(stage)
		return
	_drawings()
	if stage < 0:
		_children()
	quit(_t.verdict())


func _children() -> void:
	var jobs := []
	for stage: int in STAGES:
		for rate: int in RATES:
			jobs.append(["--stage=%d" % stage, "--rate=%d" % rate])
	var results := ChildRuns.run(jobs.map(func(args: Array) -> Dictionary:
		return {"script": "res://tests/front_drawn_solid_test.gd", "args": args + Array(OS.get_cmdline_user_args())}), 400.0, 3)
	for i in jobs.size():
		for line in String(results[i]["log"]).split("\n"):
			if line.begins_with("FRONT") or "-> " in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("%s: the room is solid to a ball" % " ".join(jobs[i]), results[i]["code"] == 0 and not results[i]["timed_out"])


func _drawings() -> void:
	for id: String in SecretFronts.FRONTS:
		var site := Node3D.new()
		root.add_child(site)
		var state := SecretFronts.build(site, SecretFronts.from_spec({"front": id}), _wall)
		_hollow(site)
		_t.check("%s: it has a room" % id, site.has_node("FrontRecess"))
		_ask("%s shut" % id, site, RING_GAPS.get(id, 0.0))
		(state["wall"] as Node3D).position += Vector3.DOWN * 400.0
		(state["wall"] as Node3D).visible = false
		SecretFronts.break_open(site, state)
		for piece: String in ["FrontSwungDoor", "FrontBroken", "FrontLoose"]:
			for node in site.find_children(piece, "", true, false):
				node.free()
		_ask("%s open" % id, site, RING_GAPS.get(id, 0.0))
		site.free()
	for id: String in SecretFronts.HOUSINGS:
		var site := Node3D.new()
		root.add_child(site)
		var built := SecretFronts._build_housing(site, id, Callable())
		var gap := _worst(site, [], built["solid_tris"])
		print("FRONT shell %s draws up to %.2f m from its solid" % [id, gap["m"]])
		_t.check("%s: the shell draws no farther from its solid than before" % id,
			gap["points"] > 0 and gap["m"] <= maxf(NEAR_M, SHELL_GAPS[id] + GAP_SLACK_M), "%.2f m, was %.2f" % [gap["m"], SHELL_GAPS[id]])
		site.free()


func _ask(label: String, site: Node3D, known: float) -> void:
	var gap := _worst(site, _boxes(site), PackedVector3Array())
	print("FRONT %s: %d points, farthest %.2f m (%s)" % [label, gap["points"], gap["m"], gap["of"]])
	if known > 0.0:
		_t.check("%s: its ring is drawn no farther from a solid than before" % label, gap["m"] <= known + GAP_SLACK_M, "%.2f m, %s" % [gap["m"], gap["of"]])
		var ring: Node3D = site.get_node_or_null("FrontRing")
		if ring != null:
			site.remove_child(ring)
			gap = _worst(site, _boxes(site), PackedVector3Array())
			site.add_child(ring)
	_t.check("%s: what it draws is solid" % label, gap["points"] > 0 and gap["m"] <= NEAR_M, "%.2f m, %s" % [gap["m"], gap["of"]])


func _wall(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


func _hollow(site: Node) -> void:
	if T.plant_active("--plant-hollow"):
		for shape in site.get_node("FrontRecess").find_children("*", "CollisionShape3D", true, false):
			shape.disabled = true


func _boxes(site: Node3D) -> Array:
	return site.find_children("*", "CollisionShape3D", true, false).filter(func(shape) -> bool:
		return not shape.disabled and shape.shape is BoxShape3D).map(func(shape) -> Array:
			return [_from_site(site, shape).affine_inverse(), shape.shape.size * 0.5])


func _from_site(site: Node3D, node: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	var at: Node = node
	while at != site:
		out = (at as Node3D).transform * out
		at = at.get_parent()
	return out


# The drawn point farthest from every solid. The ground is at height 0.
func _worst(site: Node3D, boxes: Array, tris: PackedVector3Array) -> Dictionary:
	var worst := {"m": 0.0, "points": 0, "of": ""}
	for view: MeshInstance3D in site.find_children("*", "MeshInstance3D", true, false):
		# Of a shell only the near picture, and no glow or stain on the wall.
		if not view.is_visible_in_tree() or view.visibility_range_begin > 0.0:
			continue
		for p in _points(view.mesh.get_faces(), _from_site(site, view)):
			worst["points"] += 1
			if p.y <= NEAR_M:
				continue
			var gap := 1e9
			for box: Array in boxes:
				var over: Vector3 = ((box[0] as Transform3D) * p).abs() - (box[1] as Vector3)
				gap = minf(gap, over.max(Vector3.ZERO).length())
			if not tris.is_empty() and gap > NEAR_M:
				gap = 0.0 if _inside(p, tris) else _to_tris(p, tris)
			if gap > worst["m"]:
				worst["m"] = gap
				worst["of"] = "%s at %s" % [view.name, p.snappedf(0.1)]
	return worst


func _points(faces: PackedVector3Array, x: Transform3D) -> Array:
	var seen := {}
	for i in range(0, faces.size(), 3):
		var a := x * faces[i]
		var b := x * faces[i + 1]
		var c := x * faces[i + 2]
		var n := maxi(1, ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / STEP_M))
		for u in n + 1:
			for w in n + 1 - u:
				var p := a + (b - a) * u / n + (c - a) * w / n
				seen[Vector3i((p / STEP_M).round())] = p
	return seen.values()


# By the walls over the point: more left than entered means that it is in one of the closed bodies.
func _inside(p: Vector3, tris: PackedVector3Array) -> bool:
	var left := 0
	for i in range(0, tris.size(), 3):
		if Geometry3D.ray_intersects_triangle(p, Vector3(0.001, 1.0, 0.0007), tris[i], tris[i + 1], tris[i + 2]) != null:
			# Godot's faces turn clockwise.
			left += 1 if (tris[i + 2] - tris[i]).cross(tris[i + 1] - tris[i]).y > 0.0 else -1
	return left > 0


func _to_tris(p: Vector3, tris: PackedVector3Array) -> float:
	var least := 1e9
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-9:
			continue
		n = n.normalized()
		var on := p - n * n.dot(p - a)
		if (b - a).cross(on - a).dot(n) >= 0.0 and (c - b).cross(on - b).dot(n) >= 0.0 and (a - c).cross(on - c).dot(n) >= 0.0:
			least = minf(least, on.distance_to(p))
		for edge: Array in [[a, b], [b, c], [c, a]]:
			least = minf(least, Geometry3D.get_closest_point_to_segment(p, edge[0], edge[1]).distance_to(p))
	return least


func _run(stage: int) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	Secrets.note_rout(_game.ctx.profile, "brindle", 300.0)
	Secrets.roll_door(_game.ctx.profile)
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 6000:
		if i > 40 and _game.ctx.terrain.is_ready(_game.run.stage):
			break
		await physics_frame
	_game.world.activities.finish_build()
	await _ticks(5)
	var rooms: Array = _game.world.activities.sites.filter(func(s) -> bool: return s.has_node("FrontRecess") and not s.done)
	_t.eq("park %d has its front with a room" % stage, rooms.size(), 1)
	for s in rooms:
		_hollow(s)
		await _from_outside(s)
		await _break_in(s)
		await _prize(s)
		for speed: float in SPEEDS:
			await _costs_nothing(s, speed)
	_game.queue_free()
	quit(_t.verdict())


# Half the room's outer width, and how far its back stands behind the front.
func _outer(s) -> Vector2:
	var back: MeshInstance3D = s.get_node("FrontRecess/RecessBack")
	var size := back.mesh.get_aabb().size
	return Vector2(size.x * 0.5, -back.position.z + size.z * 0.5)


func _in_room(s) -> bool:
	var at := _local(s)
	var outer := _outer(s)
	return absf(at.x) < outer.x and at.z < 0.0 and at.z > -outer.y and at.y < 3.5


func _from_outside(s) -> void:
	var outer := _outer(s)
	for speed: float in THROWS:
		for way: Array in [["left", Vector3(-1.0, 0.0, 0.0)], ["right", Vector3(1.0, 0.0, 0.0)], ["behind", Vector3(0.0, 0.0, -1.0)], ["above", Vector3.UP]]:
			var side: Vector3 = way[1]
			var from := Vector3(side.x * (outer.x + 4.0), 0.0, -outer.y * 0.5 if side.z == 0.0 else -outer.y - 4.0)
			var at: Vector3 = s.to_global(from)
			at.y = _ground(at) + (1.1 if side.y == 0.0 else 12.0)
			_player.reset_to(at, -(s.global_basis * side) * speed)
			var came_in := false
			for i in roundi(_hz * 0.8):
				await physics_frame
				came_in = came_in or _in_room(s)
			_t.check("%.0f m/s from %s: a ball from outside stays outside" % [speed, way[0]], not came_in, str(_local(s).snappedf(0.1)))


func _break_in(s) -> void:
	var bar: float = _game.world.activities.ram_bar(s) * 1.15
	_put(s, 9.0, -bar)
	var deepest := 0.0
	for i in roundi(_hz * 1.5):
		if not s.done:
			_player.set_velocity_now(-s.global_basis.z * bar)
		await physics_frame
		deepest = minf(deepest, _local(s).z)
	_t.check("a hit over the bar opens it", s.done and not s.wall.visible)
	_t.check("the ball comes into the room", deepest < -1.0, "%.2f" % deepest)
	_t.check("the back wall holds the ball", deepest > -_outer(s).y + 0.6, "%.2f of %.2f" % [deepest, -_outer(s).y])
	print("FRONT %d Hz, %s: in at %.1f m/s, deepest at %.2f m, the back at %.2f m" % [_hz, s.get_meta("front"), bar, -deepest, _outer(s).y])


func _prize(s) -> void:
	if s.pickup == null:
		# The ball that broke in rolled over it already.
		_t.check("the prize was in the ball's way", s.pickup_taken)
	else:
		_put(s, 6.0, 0.0)
		_source.hold = {"move": _stick(-s.global_basis.z)}
		for i in roundi(_hz * OUT_S):
			await physics_frame
			if s.pickup_taken:
				break
		_source.hold = {}
		_t.check("the stick alone takes the prize", s.pickup_taken, str(_local(s).snappedf(0.1)))
	_put(s, -2.0, 0.0)
	_source.hold = {"move": _stick(s.global_basis.z)}
	var after := -1.0
	for i in roundi(_hz * OUT_S):
		await physics_frame
		if _local(s).z > 3.0:
			after = float(i) / _hz
			break
	_source.hold = {}
	print("FRONT %d Hz, %s: out by the stick in %.2f s" % [_hz, s.get_meta("front"), after])
	_t.check("the stick alone brings it out", after >= 0.0 and after < 2.0, "%.2f s" % after)


# The same roll with the room's solids taken away is what it is held against.
func _costs_nothing(s, speed: float) -> void:
	var ends := []
	var shapes: Array = s.get_node("FrontRecess").find_children("*", "CollisionShape3D", true, false).filter(func(shape) -> bool: return not shape.disabled)
	for solid: bool in [false, true]:
		for shape in shapes:
			shape.disabled = not solid
		_put(s, -2.0, speed)
		var speeds := []
		for i in roundi(_hz * minf(1.5, 8.0 / speed)):
			await physics_frame
			speeds.append(_player.state.velocity.length())
		ends.append(speeds)
	var least := 1.0
	for i in ends[0].size():
		if ends[0][i] > 1.0:
			least = minf(least, ends[1][i] / ends[0][i])
	_t.check("out at %.0f m/s the room costs no speed" % speed, least >= KEEP, "%.3f" % least)


func _local(s) -> Vector3:
	return s.to_local(_player.ball_position())


func _ground(at: Vector3) -> float:
	return _game.ctx.terrain.height(at.x, at.z)


# On the ground in the middle, rolling out of the front at `speed`.
func _put(s, z: float, speed: float) -> void:
	var at: Vector3 = s.to_global(Vector3(0.0, 0.0, z))
	_player.reset_to(Vector3(at.x, _ground(at) + 1.03, at.z), s.global_basis.z * speed)


# The stick that rolls the ball that way over the ground, as the camera stands.
func _stick(way: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	return Vector2(way.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), way.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).normalized()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
