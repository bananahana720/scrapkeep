extends RefCounted
# A machine in the middle of its work, in its own park and with the player's ball in front of it.
# A shot: {"id", "act": {"stage", "kind", "ball": metres to the ball, "after": "windup" | "strike" | "spawn", "wait": seconds,
# "every": ticks, "count": pictures, "on": [x, z], "turn": degrees, "with": [kinds beside it], "loose": bool,
# "until": [property, above]}, "fov", "fill", "rise", "tall": metres kept free above the machine}.
# From the moment named by "after" it takes "count" pictures, "id"-00 and on, each from a lens that holds the whole
# outline of the machine and the ball. The lens stands where the sun shines from, so the side it sees is lit.
# The ball is held in its place until the pictures are taken, unless "loose". "until" waits for a value of the machine
# where it has no attack of its own to tell of.
# Without "on" it looks for open level ground near the way in. "turn" moves the lens round the machine from its own choice.

const Cams := preload("res://tools/capture_cameras.gd")
const Rogue := preload("res://src/combat/rogue.gd")

const DRAW_FRAMES := 14
const READY_FRAMES := 3000
const SIGNS := ["grapple_mark.gd", "grapple_sockets.gd", "site_markers.gd", "kill_mark.gd", "landmark_beam.gd", "status_marks.gd", "armour_marks.gd",
	"way_out_paint.gd", "stop_warning.gd"]
const RINGS := [6.0, 12.0, 20.0, 30.0]
const LOOK_FROM := 40
const EYE_M := 2.5

var _stage := 1
var _spots := {}
var _began := ""


func shoot(shot: Dictionary, host: Object, folder: String) -> Dictionary:
	var act: Dictionary = shot["act"]
	var tree := host as SceneTree
	var camera: Camera3D = await host.park_camera()
	var game: Node = host.game
	tree.paused = false
	var stage := int(act.get("stage", 1))
	if stage != _stage:
		_stage = stage
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in READY_FRAMES:
			await tree.process_frame
			if i > 120 and game.ctx.terrain.rows_ready(stage) and game.ctx.terrain.is_ready(stage) and game.flow.in_play():
				break
	_send_home(tree, [])
	var spot: Vector2 = Vector2(act["on"][0], act["on"][1]) if act.has("on") else _open_ground(stage, game)
	var terrain = game.ctx.terrain
	var sun := _sun(tree)
	var way := Vector2(sun.x, sun.z).normalized().orthogonal()
	var stand := spot + way * float(act.get("ball", 14.0))
	game.player.reset_to(terrain.drop_point(stand.x, stand.y, 1.05))
	game.camera.snap(Vector3(-way.x, 0.0, -way.y))
	for i in 60:
		await tree.physics_frame
	game.player.body().freeze = not bool(act.get("loose", false))
	game.ctx.calm = false
	var unit: Node3D = game.combat.spawn_enemy(act["kind"], terrain.drop_point(spot.x, spot.y, 0.6))
	var company := [unit]
	for kind: String in act.get("with", []):
		var beside := spot - way * 5.0 + Vector2(sun.x, sun.z).normalized() * 5.0 * (1.0 if company.size() % 2 else -1.0)
		company.append(game.combat.spawn_enemy(kind, terrain.drop_point(beside.x, beside.y, 0.6)))
	_began = ""
	if unit.has_signal("attack_phase"):
		unit.attack_phase.connect(func(facts: Dictionary) -> void: _began = String(facts["phase"]))
	var after := String(act.get("after", "windup"))
	var waited := 0
	var limit := int(float(act.get("wait", 20.0)) * Engine.physics_ticks_per_second)
	while waited < limit and is_instance_valid(unit) and not _ready_for(unit, act, after):
		if waited == 30 and unit.has_method("prime_attack"):
			unit.prime_attack()
		await tree.physics_frame
		waited += 1
	var taken := []
	for i in int(act.get("count", 8)):
		if not is_instance_valid(unit) or not unit.is_inside_tree():
			break
		tree.paused = true
		_send_home(tree, company)
		host.put_signs_away()
		_hide_signs(tree.root)
		var ball: Vector3 = game.player.shown_position()
		var place := _aim(camera, unit, ball, sun, shot, terrain)
		for frame in DRAW_FRAMES:
			await RenderingServer.frame_post_draw
		var file := "%s-%02d.webp" % [shot["id"], i]
		tree.root.get_texture().get_image().save_webp(folder.path_join(file), true, 0.96)
		taken.append({"file": file, "phase": _began, "state": unit.state_name() if unit.has_method("state_name") else ""}.merged(place))
		tree.paused = false
		for tick in int(act.get("every", 12)):
			await tree.physics_frame
	tree.paused = true
	var met := is_instance_valid(unit)
	_send_home(tree, [])
	game.player.body().freeze = false
	game.ctx.calm = true
	return {"spot": [spot.x, spot.y], "waited_s": waited / float(Engine.physics_ticks_per_second), "reached": _began, "alive": met,
		"sun": [sun.x, sun.y, sun.z], "taken": taken}


func _ready_for(unit: Node3D, act: Dictionary, after: String) -> bool:
	if act.has("until"):
		return float(unit.get(act["until"][0])) > float(act["until"][1])
	return after == "spawn" or _began == after


func _send_home(tree: SceneTree, but: Array) -> void:
	for enemy: Node in tree.get_nodes_in_group("enemy"):
		if enemy not in but and enemy is Node3D:
			enemy.queue_free()


func _hide_signs(root: Node) -> void:
	for node in root.find_children("*", "Node3D", true, false):
		var script := node.get_script() as Script
		if script != null and script.resource_path.get_file() in SIGNS:
			node.visible = false


# Points to where the light comes from.
func _sun(tree: SceneTree) -> Vector3:
	var best: DirectionalLight3D = null
	for light: DirectionalLight3D in tree.root.find_children("*", "DirectionalLight3D", true, false):
		if light.is_visible_in_tree() and (best == null or light.light_energy > best.light_energy):
			best = light
	return best.global_basis.z.normalized() if best != null else Vector3(0.5, 0.7, 0.5)


# The flattest places near the way in, then the one of them with the freest view all round.
func _open_ground(stage: int, game: Node) -> Vector2:
	if _spots.has(stage):
		return _spots[stage]
	var terrain = game.ctx.terrain
	var from: Vector3 = terrain.spawn_point(stage)
	var found := []
	for x in range(-240, 241, 12):
		for z in range(-240, 241, 12):
			var at := Vector2(from.x + x, from.z + z)
			var middle: float = terrain.height(at.x, at.y)
			if absf(middle - from.y) > 40.0:
				continue
			var rough := 0.0
			for ring: float in RINGS:
				for k in 8:
					var edge := at + Vector2.from_angle(TAU * k / 8.0) * ring
					rough += absf(float(terrain.height(edge.x, edge.y)) - middle) / ring
			found.append([rough, at])
	found.sort_custom(func(a, b) -> bool: return a[0] < b[0])
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	var best := Vector2(from.x, from.z)
	var best_score := INF
	for row in found.slice(0, LOOK_FROM):
		var at: Vector2 = row[1]
		var eye := Vector3(at.x, float(terrain.height(at.x, at.y)) + EYE_M, at.y)
		var score := float(row[0])
		for k in 16:
			var reach := Vector2.from_angle(TAU * k / 16.0) * 32.0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + Vector3(reach.x, 0.0, reach.y)))
			if not hit.is_empty():
				score += 1.0
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye + Vector3.UP * 60.0, eye + Vector3.DOWN * 0.5)).is_empty():
			score += 6.0
		if score < best_score:
			best_score = score
			best = at
	_spots[stage] = best
	print("STUDIO open ground, stage ", stage, " ", best, " ", best_score)
	return best


# Steps back until the machine and the ball are whole in the picture.
func _aim(camera: Camera3D, unit: Node3D, ball: Vector3, sun: Vector3, shot: Dictionary, terrain) -> Dictionary:
	var points := PackedVector3Array()
	for part: Node in unit.figure() if unit.has_method("figure") else [unit]:
		for view: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			if view.is_visible_in_tree() and view.layers != 0 and view.mesh != null:
				for corner in 8:
					points.append(view.global_transform * view.get_aabb().get_endpoint(corner))
	if points.is_empty():
		points.append(unit.global_position + Vector3.UP * 3.0)
	if shot.has("tall"):
		points.append(unit.global_position + Vector3.UP * float(shot["tall"]))
	for way in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		points.append(ball + way * 1.1)
	var flat := Vector3(sun.x, 0.0, sun.z).normalized().rotated(Vector3.UP, deg_to_rad(float(shot["act"].get("turn", 25.0))))
	var rise := deg_to_rad(float(shot.get("rise", 9.0)))
	var back := flat * cos(rise) + Vector3.UP * sin(rise)
	var fov := float(shot.get("fov", 36.0))
	var half := tan(deg_to_rad(fov) * 0.5)
	var wide := 1920.0 / 1200.0
	var target := Vector3.ZERO
	for point in points:
		target += point / points.size()
	var distance := 30.0
	for step in 10:
		var view := Transform3D(Basis.looking_at(-back), target + back * distance).affine_inverse()
		var low := Vector2.INF
		var high := -Vector2.INF
		for point in points:
			var seen := view * point
			var film := Vector2(seen.x / wide, seen.y) / (maxf(-seen.z, 0.5) * half)
			low = low.min(film)
			high = high.max(film)
		var middle := (low + high) * 0.5
		var basis := Basis.looking_at(-back)
		target += (basis.x * middle.x * wide + basis.y * middle.y) * half * distance
		distance *= clampf(maxf(high.x - low.x, high.y - low.y) * 0.5 / float(shot.get("fill", 0.72)), 0.4, 2.5)
	var eye := target + back * distance
	eye.y = maxf(eye.y, float(terrain.height(eye.x, eye.z)) + 0.9)
	Cams.aim(camera, eye, target, fov)
	return {"eye": [eye.x, eye.y, eye.z], "target": [target.x, target.y, target.z], "distance": distance, "ball": [ball.x, ball.y, ball.z]}
